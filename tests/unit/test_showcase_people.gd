extends GutTest
## Plan 0032, D10 and R8: the walkers of the showcase move by boids (follow,
## cruise, separation, dodge, avoid) in the band of their way. A walker does
## not stand in a narrow place and wait: it goes around, or it turns back.
## Report 0031, D-0031-06: in CI the player of PT-74 run 1 was inside the body
## of a walker in a long frame of game time (the run plays 6 times faster). The
## player is a body in the simulation: no walker comes through it.

const DT := 1.0 / 30.0


func _people() -> ShowcasePeople:
	var people := ShowcasePeople.new()
	add_child_autofree(people)
	return people


## A walker on a straight way of 40 m along +x (the right of its walk to +x is +z).
func _walker(people: ShowcasePeople, at: float, sign_value := 1.0, side := 0.5, room := 0.7, speed := 1.2) -> Dictionary:
	var model := WorldModel.make("walker_1")
	var line := PackedVector3Array([Vector3(0, 0, 0), Vector3(40, 0, 0)])
	return people.add_walker(model, line, room, side, speed, sign_value, at)


func _xz(w: Dictionary) -> Vector2:
	var p := (w.model as Node3D).global_position
	return Vector2(p.x, p.z)


func test_a_walker_follows_its_way_and_turns_back_at_its_end() -> void:
	var people := _people()
	var w := _walker(people, 30.0)
	var most_x := 0.0
	var most_side := 0.0
	var back := false
	for f in int(25.0 / DT):
		people.step_walkers(Vector3.INF, DT)
		var p := _xz(w)
		most_x = maxf(most_x, p.x)
		most_side = maxf(most_side, absf(p.y))
		back = back or (most_x > 38.0 and p.x < most_x - 3.0)
	people.close()
	assert_gt(most_x, 38.0, "the walker goes to the end of its way: x %.1f" % most_x)
	assert_true(back, "it turns back at the end of its way")
	assert_lt(most_side, 0.7 + 0.01, "it stays in the band of its way: %.2f m to the side" % most_side)


func test_a_walker_does_not_pass_through_the_player_in_a_long_frame() -> void:
	# I stand in the middle of a narrow way (room 0.7 m), 2 m in front of the
	# walker. With frames of 1.7 s of game time (PT-74 in CI) and of 1/30 s,
	# the walker never comes into my body, and it does not stand in front of
	# me for more than HOLD_S: it goes around me, or it turns back.
	for frame: float in [1.7, DT]:
		var people := _people()
		var w := _walker(people, 5.0, 1.0, 0.0)
		var me := Vector2(7.0, 0.0)
		var nearest := INF
		var still := 0.0
		var most_still := 0.0
		var last := _xz(w)
		var t := 0.0
		while t < 20.0:
			people.step_walkers(Vector3(me.x, 0.0, me.y), frame)
			t += frame
			var p := _xz(w)
			nearest = minf(nearest, p.distance_to(me))
			still = still + frame if p.distance_to(last) < 0.1 * frame else 0.0
			most_still = maxf(most_still, still)
			last = p
		people.close()
		assert_gt(nearest, Player.RADIUS + ShowcasePeople.BODY_RADIUS - 0.02,
				"frames of %.2f s: the walker stays out of my body: %.2f m" % [frame, nearest])
		assert_lt(most_still, ShowcasePeople.HOLD_S + frame + 0.01,
				"frames of %.2f s: the walker does not stand in front of me: %.1f s" % [frame, most_still])
		var p := _xz(w)
		assert_true(p.x > me.x + 1.0 or p.x < 5.0 - 1.0,
				"frames of %.2f s: the walker went around me or turned back: x %.1f" % [frame, p.x])


func test_two_walkers_that_meet_pass_each_other() -> void:
	# Two walkers in the middle of one way, the one to +x and the other to -x.
	var people := _people()
	var a := _walker(people, 8.0, 1.0, 0.0)
	var b := _walker(people, 22.0, -1.0, 0.0)
	var nearest := INF
	for f in int(12.0 / DT):
		people.step_walkers(Vector3.INF, DT)
		nearest = minf(nearest, _xz(a).distance_to(_xz(b)))
	people.close()
	assert_gt(_xz(a).x, 17.0, "the first walker goes on: x %.1f" % _xz(a).x)
	assert_lt(_xz(b).x, 13.0, "the second walker goes on: x %.1f" % _xz(b).x)
	assert_gt(nearest, 2.0 * ShowcasePeople.BODY_RADIUS - 0.02, "the two bodies do not go into each other: %.2f m" % nearest)


func test_a_walker_that_goes_around_me_on_its_left_waits_for_one_that_comes() -> void:
	# PT-93: I stand near the right edge of the way of the
	# walker to -x (0.4 m from the middle). It can go around me only on its
	# left: the side of the walker that comes toward it. There is no room for
	# the two at my side. It waits behind me until the other passes, and the
	# two pass each other: no walker turns back. With frames of 1 s of game
	# time, the two went to my side, met there, and both turned back.
	for frame: float in [1.0, DT]:
		var people := _people()
		var a := _walker(people, 14.0, 1.0, 0.6)
		var b := _walker(people, 26.0, -1.0, 0.3)
		var me := Vector3(20.0, 0.0, -0.4)
		var t := 0.0
		var nearest := INF
		while t < 15.0 and _xz(a).x < 24.0:
			people.step_walkers(me, frame)
			t += frame
			nearest = minf(nearest, _xz(a).distance_to(_xz(b)))
		var holds: int = a.walk.holds + b.walk.holds
		people.close()
		assert_gt(_xz(a).x, 24.0, "frames of %.2f s: the walker to +x passes me and the other: x %.1f" % [frame, _xz(a).x])
		assert_eq(holds, 0, "frames of %.2f s: no walker turns back (b at %s)" % [frame, _xz(b)])
		assert_gt(nearest, 2.0 * ShowcasePeople.BODY_RADIUS - 0.02, "frames of %.2f s: the two bodies do not go into each other: %.2f m" % [frame, nearest])


func test_a_walker_that_waits_behind_me_stands_at_most_the_time_of_a_hold() -> void:
	# PT-93 (run 2): a walker that waits behind me for a slow walker that comes
	# stood for 4.2 s (D10: a walker stands at most HOLD_S, and the play test
	# gives one second more). I stand near the right edge of the way of the
	# walker to -x: it goes around me on its left, and waits for the walker
	# to +x, which walks at 0.35 m/s.
	for frame: float in [0.5, DT]:
		var people := _people()
		var a := _walker(people, 17.0, 1.0, 0.6, 0.7, 0.35)
		var b := _walker(people, 26.0, -1.0, 0.3)
		var me := Vector3(20.0, 0.0, -0.4)
		var t := 0.0
		var last := _xz(b)
		var still := 0.0
		var longest := 0.0
		while t < 25.0:
			people.step_walkers(me, frame)
			t += frame
			if _xz(b).distance_to(last) < 0.15 * frame:
				still += frame
				longest = maxf(longest, still)
			else:
				still = 0.0
			last = _xz(b)
		gut.p("frames of %.2f s: a at %s, b at %s, holds %d + %d" % [frame, _xz(a), _xz(b), a.walk.holds, b.walk.holds])
		people.close()
		assert_lte(longest, ShowcasePeople.HOLD_S, "frames of %.2f s: the walker that waits stands at most %.0f s: %.2f s" % [
				frame, ShowcasePeople.HOLD_S, longest])


func test_a_walker_that_goes_around_a_bench_on_its_left_waits_for_one_that_comes() -> void:
	# PT-93 (runs 5 and 6): the narrow place of the spot S2 (a way with a room
	# of 1 m, a bench of radius 0.6 m at 1.14 m to the side of the line). The
	# walker to -x walks at the edge of the way, in the bench: it can go around
	# the bench only on its left, where the walker to +x comes. It waits, and
	# the two pass each other: no walker turns back.
	for frame: float in [1.0, 0.5, DT]:
		var people := _people()
		var a := _walker(people, 13.0, 1.0, 1.0, 1.0, 1.1)
		var b := _walker(people, 25.0, -1.0, 1.0, 1.0, 1.1)
		people.add_keep_out(Vector2(20.0, -1.14), 0.6)
		var t := 0.0
		while t < 20.0 and _xz(a).x < _xz(b).x + 1.0:
			people.step_walkers(Vector3.INF, frame)
			t += frame
		var holds: int = a.walk.holds + b.walk.holds
		people.close()
		assert_gt(_xz(a).x, _xz(b).x + 1.0, "frames of %.2f s: the two pass each other: a at %s, b at %s" % [frame, _xz(a), _xz(b)])
		assert_eq(holds, 0, "frames of %.2f s: no walker turns back" % frame)


func test_a_walker_goes_around_me_on_the_side_with_room() -> void:
	# I stand at the right edge of the way of the walker (0.65 m from the
	# middle; the band is 0.7 m), in its line. The side away from me is its
	# right by 0.05 m, but there is no room for its body there: it goes around
	# me on its left, and does not stand behind me and turn back.
	for frame: float in [0.5, DT]:
		var people := _people()
		var w := _walker(people, 14.0, 1.0, 0.7)
		var me := Vector3(18.0, 0.0, 0.65)
		var t := 0.0
		while t < 10.0 and _xz(w).x < 21.0:
			people.step_walkers(me, frame)
			t += frame
		var holds: int = w.walk.holds
		people.close()
		assert_gt(_xz(w).x, 21.0, "frames of %.2f s: the walker goes past me: x %.1f" % [frame, _xz(w).x])
		assert_eq(holds, 0, "frames of %.2f s: it does not turn back" % frame)


func test_a_walker_goes_around_a_thing_on_its_way() -> void:
	# A bench (radius 0.6 m) on a way of 3 m (room 1.5 m), in the lane of the walker.
	var people := _people()
	var w := _walker(people, 5.0, 1.0, 0.5, 1.5)
	var bench := Vector2(15.0, 0.6)
	people.add_keep_out(bench, 0.6)
	var nearest := INF
	for f in int(15.0 / DT):
		people.step_walkers(Vector3.INF, DT)
		nearest = minf(nearest, _xz(w).distance_to(bench))
	people.close()
	assert_gt(nearest, 0.6 + ShowcasePeople.BODY_RADIUS - 0.02, "the walker does not go into the bench: %.2f m" % nearest)
	assert_gt(_xz(w).x, 18.0, "the walker went past the bench: x %.1f" % _xz(w).x)


func test_walkers_on_a_narrow_way_with_a_bench_pass_each_other_in_long_frames() -> void:
	# PT-93 (CI run 531: frames of about 1.1 s of game time, at six times the
	# speed). The way of S2: a room of 1 m to each side, a bench of radius
	# 0.6 m 1.14 m to the side of the line, and walkers to the two ends, as in
	# data/showcase/people.json (sides of 0.6 to 1.1 m, 0.9 to 1.3 m/s). Over
	# 600 s each meeting of two walkers passes. (A walker that does not go on
	# for HOLD_S turns back: three walkers at the bench at one time, or at
	# the end of this short way. PT-93 counts only the meetings.)
	for frame: float in [1.12, 0.5]:
		for seed_value in 4:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 1
			var people := _people()
			var line := PackedVector3Array([Vector3(0, 0, 0), Vector3(14, 0, 3), Vector3(28, 0, 0)])
			people.add_keep_out(Vector2(14.0, 3.0 - 1.14 * (1.0 if seed_value % 2 == 0 else -1.0)), 0.6)
			var list: Array[Dictionary] = []
			for i in 4:
				list.append(people.add_walker(WorldModel.make("walker_1"), line, 1.0, minf(rng.randf_range(0.6, 1.1), 1.0),
						rng.randf_range(0.9, 1.3), 1.0 if i % 2 == 0 else -1.0, rng.randf() * 28.0))
			var result := _meetings(people, list, frame, 600.0)
			people.close()
			assert_gt(result[0], 5, "frames of %.2f s, seed %d: the walkers meet: %d times" % [frame, seed_value, result[0]])
			assert_eq(result[1], [], "frames of %.2f s, seed %d: each meeting of %d passes" % [frame, seed_value, result[0]])
			gut.p("frames of %.2f s, seed %d: %d meetings, %d turns of a walker that did not go on" % [frame, seed_value, result[0], result[2]])


func test_walkers_on_two_ways_side_by_side_pass_each_other_in_long_frames() -> void:
	# PT-93 probe: two footways of the map 0.5 m apart, side by side, with a
	# room of 0.7 m. Each walker keeps to the right of its own way, and the
	# lanes of the two ways are one line. Over 600 s each meeting passes.
	for frame: float in [1.12, 0.5]:
		for seed_value in 4:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 11
			var people := _people()
			var list: Array[Dictionary] = []
			for i in 4:
				var z := 0.5 if i >= 2 else 0.0
				var line := PackedVector3Array([Vector3(0, 0, z), Vector3(30, 0, z)])
				list.append(people.add_walker(WorldModel.make("walker_1"), line, 0.7, minf(rng.randf_range(0.4, 0.7), 0.7),
						rng.randf_range(0.9, 1.3), 1.0 if i % 2 == 0 else -1.0, rng.randf() * 30.0))
			var result := _meetings(people, list, frame, 600.0)
			people.close()
			assert_gt(result[0], 5, "frames of %.2f s, seed %d: the walkers meet: %d times" % [frame, seed_value, result[0]])
			assert_eq(result[1], [], "frames of %.2f s, seed %d: each meeting of %d passes" % [frame, seed_value, result[0]])
			gut.p("frames of %.2f s, seed %d: %d meetings, %d turns of a walker that did not go on" % [frame, seed_value, result[0], result[2]])


## The walkers step for "seconds" s in frames of "frame" s. The meetings as
## PT-93 counts them: two walkers nearer than 2 m from the front, until they
## are 3 m apart (a turn at the end of a way does not count). The result:
## [the meetings, the meetings that did not pass ("a:b at t s"), the turns
## of a walker that did not go on].
func _meetings(people: ShowcasePeople, list: Array[Dictionary], frame: float, seconds: float) -> Array:
	var open := {}
	var met := 0
	var not_passed: Array = []
	var t := 0.0
	while t < seconds:
		people.step_walkers(Vector3.INF, frame)
		t += frame
		for i in list.size():
			for j in range(i + 1, list.size()):
				var pa := _xz(list[i])
				var pb := _xz(list[j])
				var key := "%d:%d" % [i, j]
				if open.has(key):
					if pa.distance_to(pb) > 3.0:
						var m: Dictionary = open[key]
						open.erase(key)
						if list[i].walk.ends != m.ends_a or list[j].walk.ends != m.ends_b:
							continue
						met += 1
						if (pb - pa).dot(m.front) >= 0.0:
							not_passed.append("%s at %.0f s" % [key, t])
					continue
				if pa.distance_to(pb) >= 2.0:
					continue
				var fa := _front(list[i])
				if fa.dot(_front(list[j])) < -0.5 and (pb - pa).dot(fa) > 0.0:
					open[key] = {"front": fa, "ends_a": list[i].walk.ends, "ends_b": list[j].walk.ends}
	var holds := 0
	for w in list:
		holds += int(w.walk.holds)
	return [met, not_passed, holds]


func _front(w: Dictionary) -> Vector2:
	var z := (w.model as Node3D).global_transform.basis.z
	return Vector2(z.x, z.z).normalized()


## Plan 0031, D18: when the pack of the people comes after the start (the web),
## the showcase loads their scenes one in each frame. The list has each level
## of each model of the people, one time.
func test_the_scenes_of_the_people_are_each_level_of_each_model_one_time() -> void:
	var scenes := ShowcasePeople.scenes_of()
	assert_gt(scenes.size(), 10)
	assert_has(scenes, ["walker_1", "mid"])
	assert_has(scenes, ["walker_1", "far"])
	assert_has(scenes, ["phao_boi", WorldModel.levels_of("phao_boi")[0]], "the swim ring")
	var keys := {}
	for pair: Array in scenes:
		assert_false(keys.has(str(pair)), "one time: %s" % [pair])
		keys[str(pair)] = true
