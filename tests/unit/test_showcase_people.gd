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
func _walker(people: ShowcasePeople, at: float, sign_value := 1.0, side := 0.5, room := 0.7) -> Dictionary:
	var model := WorldModel.make("walker_1")
	var line := PackedVector3Array([Vector3(0, 0, 0), Vector3(40, 0, 0)])
	return people.add_walker(model, line, room, side, 1.2, sign_value, at)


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
