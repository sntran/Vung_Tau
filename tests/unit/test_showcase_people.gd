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


## Plan 0033, D2 (PT-96 in CI: frames of 0.1 s to 0.4 s): in each frame a
## walker plays its clip at the speed at which it is shown in that frame, also
## in frames longer than a tick of the simulation, and in frames of changing
## lengths. With the speed of the last step over a tick, the clip played at
## 1.4 times its speed (the feet slid 0.27 m in PT-96); with the speed of the
## last step over its time, the clip played the speed of the next frame (in a
## long frame, the walker is shown at the place before its last step), and the
## feet slid 0.1 m to 0.26 m.
## Plan 0033, R2 (PT-96): a walker at one speed goes on the screen at that
## speed in each frame, also in frames that are shorter than a step of the
## simulation (TownSim.TICK_MS) and are not a part of it. With frames of
## 0.069 s, the walker went 0.06 m, 0.10 m, and 0.15 m in three frames: in a
## frame it went at 2.2 m/s, over the band of its clip, and its foot slid
## 0.04 m on the ground.
func test_a_walker_at_one_speed_goes_the_same_speed_in_each_frame() -> void:
	for frames: Array in [[0.069], [0.045], [0.16], [0.069, 0.045, 0.1, 0.16]]:
		var people := _people()
		var w := _walker(people, 5.0, 1.0, 0.5, 0.7, 1.2)
		var t := 0.0
		var k := 0
		while t < 4.0:
			people.step_walkers(Vector3.INF, float(frames[k % frames.size()]))
			t += float(frames[k % frames.size()])
			k += 1
		var speeds: Array[float] = []
		var before := _xz(w)
		var time := 0.0
		while time < 5.0:
			var frame: float = frames[k % frames.size()]
			people.step_walkers(Vector3.INF, frame)
			time += frame
			k += 1
			speeds.append(_xz(w).distance_to(before) / frame)
			before = _xz(w)
		people.close()
		var mean := 0.0
		for v in speeds:
			mean += v / speeds.size()
		var most := 0.0
		for v in speeds:
			most = maxf(most, absf(v - mean))
		assert_lt(most, 0.1 * mean, "frames of %s s: the speed on the screen in a frame is %.2f m/s at most from its mean %.2f m/s" % [frames, most, mean])


func test_a_walker_plays_its_clip_at_its_speed_in_each_frame() -> void:
	for frames: Array in [[1.0 / 30.0], [0.069], [0.25], [0.12, 0.3, 0.2, 0.4]]:
		var people := _people()
		var w := _walker(people, 5.0, 1.0, 0.5, 0.7, 1.0)
		var model: WorldModel = w.model
		var speeds := WalkerGait.speeds_of(model.clips())
		var t := 0.0
		var k := 0
		while t < 3.0:
			var frame: float = frames[k % frames.size()]
			people.step_walkers(Vector3.INF, frame)
			t += frame
			k += 1
		var shown := 0.0
		var off := 0.0
		var before := _xz(w)
		var time := 0.0
		while time < 6.0:
			var frame: float = frames[k % frames.size()]
			# The walker changes its speed: the steps have speeds of 0.8 to 1.3 m/s.
			people.set_walk_speed(w, 0.8 if int(time / 0.7) % 2 == 0 else 1.3)
			people.step_walkers(Vector3.INF, frame)
			time += frame
			k += 1
			var now := _xz(w)
			var player: AnimationPlayer = model.animation_players()[0]
			var played := float(speeds.get(player.current_animation, 0.0)) * player.speed_scale * frame
			shown += now.distance_to(before)
			off += absf(played - now.distance_to(before))
			before = now
		people.close()
		assert_lt(off, 0.05 * shown, "frames of %s s: the clip plays %.2f m more or less than the walker goes in its frames (%.2f m)" % [frames, off, shown])


## Report 0033, D-0033-01 (PT-96): a walker that turns while the ball of a foot
## is on the ground turns round that ball, not round its middle. The man of
## PT-96 turned 9° to 14° in a step when his boid went to the side of his way,
## and the ball of his foot slid 2.8 cm to 3.7 cm (the limit is 3 cm): the
## clip slides it 1.3 cm on a straight way, and the turn round the middle
## moved it 1.8 cm to 2.6 cm more. On a way with a bend of 40° each 4 m, a step
## with a turn of 14° slid 3.6 cm at 60 frames each second, and 3.3 cm at 30.
## In CI the frames are 0.1 s to 0.4 s, longer than a tick of the simulation
## (TownSim.TICK_MS): in a long frame the walker goes mostly along the front
## of this frame, but the clip moved the foot along the front of the frame
## before. PT-96 measured 3.2 cm in a step with a turn of 13° (CI, the head
## ea48bb53), and a probe with no renderer at 3 frames each second 2.7 cm in
## a step with a turn of 6°. On this way a ball slid 3.1 cm in frames of 0.3
## s, and 5.2 cm in frames of 0.1 s and 0.4 s by turns (ShowcasePeople.
## _front_step()). In frames of 0.4 s each, the walker turns 17° each second
## on this way, and to keep the foot still it must go more than
## ShowcasePeople.FOOT_SHIFT_MOST from its place: a ball slid 6.4 cm (6.7 cm
## before), and that frame rate is not in this test. The measure is that of
## PT-96: the ball of a foot in the contact of its clip, at most BALL_UP_M over
## its lowest height.
func test_a_walker_that_turns_turns_round_the_foot_on_the_ground() -> void:
	for frames: Array in [[1.0 / 60.0], [1.0 / 30.0], [0.1], [0.3], [0.1, 0.4], [0.12, 0.3, 0.2, 0.4]]:
		var people := _people()
		var line := PackedVector3Array([Vector3.ZERO])
		var dir := Vector2.RIGHT
		var corner := Vector2.ZERO
		for i in 40:
			corner += dir * 4.0
			line.append(Vector3(corner.x, 0.0, corner.y))
			dir = dir.rotated(deg_to_rad(40.0) * (1.0 if i % 4 < 2 else -1.0))
		var w := people.add_walker(WorldModel.make("walker_1"), line, 0.7, 0.5, 1.155, 1.0, 3.0)
		var steps := _foot_steps(people, w, frames, 2.0, 20.0)
		people.close()
		var most := {"slide": 0.0, "turn": 0.0}
		var turns := 0
		for s: Dictionary in steps:
			if bool(s.blend) or float(s.turn) > 15.0:
				continue
			if float(s.turn) > 5.0:
				turns += 1
			if float(s.slide) > float(most.slide):
				most = s
		assert_gt(turns, 0, "frames of %s s: the walker turns more than 5° in a step: %d steps" % [frames, turns])
		assert_lt(float(most.slide), 0.03, "frames of %s s: a ball on the ground moves at most 0.03 m in a step: %.3f m (a turn of %.1f°)" % [
				frames, float(most.slide), float(most.turn)])


## Report 0033, D-0033-01 (PT-96, a probe with no renderer at about 140 frames
## each second): a walker that turns back at the end of its way does not slide
## its feet. Its boid turns back in a step, and its front turned back at once;
## but a walker is shown one tick back in time, so for that tick it went on
## forward with its front to the back, and the clip moved the foot on the
## ground forward too. When a foot came down in that tick, the ball slid 4 cm
## to 17 cm in a step at 60 frames each second, on ways of 10.25 m to 15.75 m
## (the woman of PT-96 at 1.23 m/s: 23 cm).
func test_a_walker_that_turns_back_does_not_slide_its_feet() -> void:
	for fps: float in [140.0, 60.0, 30.0, 10.0]:
		for length: float in [10.25, 14.75]:
			var people := _people()
			var line := PackedVector3Array([Vector3.ZERO, Vector3(length, 0.0, 0.0)])
			var w := people.add_walker(WorldModel.make("walker_4"), line, 0.7, 0.5, 1.23, 1.0, 3.0)
			people.set_walk_speed(w, 1.23)
			var steps := _foot_steps(people, w, [1.0 / fps], 2.0, 20.0)
			var ends := int(w.walk.ends)
			people.close()
			var most := {"slide": 0.0, "turn": 0.0}
			for s: Dictionary in steps:
				if not bool(s.blend) and float(s.turn) <= 15.0 and float(s.slide) > float(most.slide):
					most = s
			assert_gt(ends, 1, "%d frames each second, a way of %.2f m: the walker turns back at its ends: %d" % [fps, length, ends])
			assert_lt(float(most.slide), 0.03, "%d frames each second, a way of %.2f m: a ball on the ground moves at most 0.03 m in a step: %.3f m" % [
					fps, length, float(most.slide)])


## PT-96 in CI (2026-12-25): a foot of a walker slid 3.0 cm, and 4.7 cm in the workspace. The walker gave way to another
## one: it went up to 74° to the side of its way, and its front turned only 30°. In a long frame it also turned round the
## foot that had just come down, and not round the one that was on the ground. Here a walker meets four others, in frames
## of 0.08 s to 0.45 s: 44 of 1 690 steps slid more than 3 cm before, and 7 now.
func test_a_walker_that_gives_way_does_not_slide_its_feet() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var all := 0
	var slides: Array[String] = []
	for k in 24:
		var people := _people()
		var model := WorldModel.make("walker_4")
		var speeds := WalkerGait.speeds_of(model.clips())
		var line := PackedVector3Array([Vector3.ZERO, Vector3(18, 0, 0), Vector3(20, 0, 9)])
		var speed: float = [0.95 * float(speeds.stroll), float(speeds.walk), 1.2 * float(speeds.walk)][k % 3]
		var w := people.add_walker(model, line, 0.7, 0.5, speed, 1.0, 4.0)
		for o in 4:
			people.add_walker(WorldModel.make("walker_1"), line, 0.7, 0.5, rng.randf_range(0.7, 1.3), 1.0 if o % 2 else -1.0, 3.0 + 5.0 * o)
		var most: float = [0.15, 0.3, 0.45][(k / 3) % 3]
		var frames: Array = []
		for i in 97:
			frames.append(rng.randf_range(0.5, 1.0) * most)
		for s: Dictionary in _foot_steps(people, w, frames, 3.0, 40.0):
			if bool(s.blend) or float(s.turn) > 15.0:
				continue
			all += 1
			if float(s.slide) > 0.03:
				slides.append("%.3f m (a turn of %.1f°)" % [s.slide, s.turn])
		people.close()
	gut.p("%d of %d steps slide more than 0.03 m: %s" % [slides.size(), all, slides])
	assert_gt(all, 1000, "the walker makes many steps")
	assert_lt(slides.size(), all / 100, "less than one step in 100 slides more than 0.03 m: %d of %d" % [slides.size(), all])


## The steps of the feet of a walker as PT-96 measures them, in frames of the
## lengths of "frames" (s, in turn): [{"slide", "turn", "blend"}]. In each
## frame as in the game: the
## walkers, then the clip (the animation player of the model, after the
## walkers), then the turns round the feet (turn_round_feet()). "warm": the time
## before the measure (s); "seconds": the time of the measure.
func _foot_steps(people: ShowcasePeople, w: Dictionary, frames: Array, warm: float, seconds: float) -> Array:
	var model: WorldModel = w.model
	var player: AnimationPlayer = model.animation_players()[0]
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var contacts := {}
	for c: Variant in model.clips():
		if c is Dictionary and (c as Dictionary).has("contacts"):
			contacts[str(c.name)] = {"l": [float(c.contacts.l.heel), float(c.contacts.l.toe_off)],
					"r": [float(c.contacts.r.heel), float(c.contacts.r.toe_off)]}
	var floors := {}
	var feet := {}
	var steps: Array = []
	var last_clip := ""
	var changed_at := -INF
	var t := 0.0
	var k := 0
	while t < warm + seconds:
		var frame: float = frames[k % frames.size()]
		k += 1
		people.step_walkers(Vector3.INF, frame)
		player.advance(frame)
		people.turn_round_feet()
		t += frame
		var clip := player.current_animation
		if clip != last_clip:
			changed_at = t
		last_clip = clip
		# As PT-96: a step that starts within a blend of a change of the clip.
		var blending := t - changed_at < WalkerGait.BLEND_S + 0.05
		var front := -model.global_transform.basis.z
		var yaw := atan2(front.x, front.z)
		for side: String in ["l", "r"]:
			var ball := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("ball_" + side)).origin
			var height := (model.global_transform.affine_inverse() * ball).y
			if t > warm / 2.0 and not blending:
				floors[clip] = minf(float(floors.get(clip, INF)), height)
			if t < warm or not contacts.has(clip):
				feet.erase(side)
				continue
			var c: Array = contacts[clip][side]
			var on := _in_contact(player.current_animation_position, c[0], c[1], player.current_animation_length) \
					and height <= float(floors.get(clip, -INF)) + 0.01
			var flat := Vector2(ball.x, ball.z)
			if on and not feet.has(side):
				feet[side] = {"from": flat, "slide": 0.0, "yaw": yaw, "turn": 0.0, "blend": blending, "clip": clip}
			elif on:
				var f: Dictionary = feet[side]
				f.slide = maxf(float(f.slide), flat.distance_to(f.from))
				f.turn = maxf(float(f.turn), absf(rad_to_deg(angle_difference(float(f.yaw), yaw))))
				f.blend = bool(f.blend) or blending or clip != str(f.clip)
			elif feet.has(side):
				steps.append(feet[side])
				feet.erase(side)
	return steps


static func _in_contact(time: float, heel: float, toe_off: float, length: float) -> bool:
	var at := fposmod(time, length)
	if heel <= toe_off:
		return at >= heel and at <= toe_off
	return at >= heel or at <= toe_off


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


func test_no_walker_is_shown_in_my_body_while_i_walk_among_walkers() -> void:
	# Report 0032, D-0032-03 (CI run 533, PT-93 run 2, frames of 0.23 s of
	# game time): a walker came into my body (0.48 m; the two bodies touch at
	# 0.53 m). This is the loop of the game: my body moves and stops at the
	# walkers where they are shown (the physics), then the walkers make their
	# steps and are shown again. I walk at WALK_SPEED along a narrow way and
	# across it, among six walkers. After each frame no walker is shown in my
	# body: the physics of the next frame starts with no walker in me.
	var touch := Player.RADIUS + ShowcasePeople.BODY_RADIUS
	var goals: Array[Vector2] = [Vector2(36, 0.2), Vector2(22, -1.4), Vector2(22, 1.4), Vector2(4, -0.3),
			Vector2(14, 1.4), Vector2(14, -1.4), Vector2(30, 0.5)]
	for frame: float in [0.23, 0.33, 1.12, DT]:
		for seed_value in 3:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 21
			var people := _people()
			var list: Array[Dictionary] = []
			for i in 6:
				list.append(_walker(people, rng.randf_range(2.0, 38.0), 1.0 if i % 2 == 0 else -1.0,
						rng.randf_range(0.2, 0.7), 0.7, rng.randf_range(0.9, 1.4)))
			var me := Vector2(8.0, 0.0)
			var goal := 0
			var nearest := INF
			var t := 0.0
			while t < 120.0:
				var to := goals[goal] - me
				if to.length() < 0.3:
					goal = (goal + 1) % goals.size()
					to = goals[goal] - me
				me = _move_and_stop(me, to.limit_length(Player.WALK_SPEED * frame), list.map(_xz), touch)
				people.step_walkers(Vector3(me.x, 0.0, me.y), frame)
				t += frame
				for w in list:
					nearest = minf(nearest, _xz(w).distance_to(me))
			people.close()
			gut.p("frames of %.2f s, seed %d: the nearest walker %.3f m" % [frame, seed_value, nearest])
			assert_gt(nearest, touch - 0.01, "frames of %.2f s, seed %d: no walker is shown in my body: the nearest %.3f m" % [
					frame, seed_value, nearest])


## PT-74 run 2 (CI run 52703685478, 2026-12-30): a walker was 0.50 m from me for one physics step (the bodies touch at 0.53 m). A walker moves
## in a frame of the picture, and the physics has its new place only after the next step. In that step my body goes on, and only the old
## place of the walker stops it.
func test_a_walker_that_comes_to_me_is_not_in_my_body_after_my_next_step() -> void:
	var touch := Player.RADIUS + ShowcasePeople.BODY_RADIUS
	var step := Player.WALK_SPEED / Engine.physics_ticks_per_second
	var people := _people()
	var w := _walker(people, 10.0, 1.0, 0.0)
	var model := w.model as Node3D
	var nearest := INF
	# I walk to +x. The walker was 1 m to 1.4 m from me, and it comes to my body from each side in one long frame.
	for degrees in range(-180, 180, 15):
		for from_m: float in [1.0, 1.4]:
			var me := Vector2(10.0, 0.0)
			var side := Vector2.RIGHT.rotated(deg_to_rad(degrees))
			var before := me + side * from_m
			model.position = Vector3(before.x, 0.0, before.y)
			people.keep_bodies()
			people._player_pos = me
			people._player_step = step
			var to := me + side.rotated(0.3) * 0.4
			people._show_at(w, model.transform.basis, to, Vector2.ZERO, to, touch)
			me = _move_and_stop(me, Vector2(step, 0.0), [before], touch)
			nearest = minf(nearest, _xz(w).distance_to(me))
	assert_gt(nearest, touch - 0.001, "no walker is in my body after my next step: the nearest %.3f m" % nearest)


## A walker that stands stays where it is when I walk against it: I cannot push it along.
func test_i_do_not_push_a_walker_that_stands() -> void:
	var touch := Player.RADIUS + ShowcasePeople.BODY_RADIUS
	var people := _people()
	var w := _walker(people, 10.0, 1.0, 0.0)
	people.step_walkers(Vector3.INF, DT)
	var p := _xz(w)
	var me := p - Vector2(touch, 0.0)
	people._player_step = Player.WALK_SPEED / 60.0
	for f in 60:
		people.keep_bodies()
		people._player_pos = me
		people._show_at(w, (w.model as Node3D).transform.basis, p, Vector2.ZERO, p, touch)
		me = _move_and_stop(me, Vector2(Player.WALK_SPEED / 60.0, 0.0), [_xz(w)], touch)
	assert_lt(_xz(w).distance_to(p), 0.001, "it stays at its place")


## My body (a circle) moves by "motion" from "me" and stops where it touches a
## walker ("places": where the walkers are shown; "touch": the two radii). From a place in
## a walker, it first goes out of it (the physics does that).
func _move_and_stop(me: Vector2, motion: Vector2, places: Array, touch: float) -> Vector2:
	for s: Vector2 in places:
		var gap := me.distance_to(s)
		if gap < touch:
			me = s + (me - s).normalized() * touch if gap > 0.0 else s + Vector2(touch, 0.0)
	var most := 1.0
	var length := motion.length()
	if length <= 0.0:
		return me
	var dir := motion / length
	for s: Vector2 in places:
		var rel := s - me
		var along := rel.dot(dir)
		if along <= 0.0:
			continue
		var side := rel.length_squared() - along * along
		if side >= touch * touch:
			continue
		var hit := along - sqrt(touch * touch - side)
		most = minf(most, maxf(0.0, hit) / length)
	return me + motion * most


## PT-93 (CI run 52488017480, 2026-12-29): two walkers side by side were 0.46 m apart, less than their two bodies. Each was shown with a
## shift toward the other one, because one foot stays on the ground.
func test_the_shift_of_the_feet_does_not_move_two_walkers_into_each_other() -> void:
	var people := _people()
	var a := _walker(people, 5.0, 1.0, 0.0)
	var b := _walker(people, 5.0, 1.0, 0.0)
	var touch := 2.0 * ShowcasePeople.BODY_RADIUS
	for frame: float in [DT, 0.4]:
		var least := INF
		var least_line := INF
		for k in 60:
			# The two go side by side, and a shift toward the other one comes in each frame.
			var x := 5.0 + 1.2 * frame * k
			people.step_walkers(Vector3.INF, frame)
			for w: Dictionary in [a, b]:
				var z := -0.285 if w == a else 0.285
				people._sim.boid(int(w.id)).pos = Vector2(x, z)
				people._sim.boid(int(w.id)).vel = Vector2(1.2, 0.0)
				w.foot_shift = Vector2(0.0, 0.13 if w == a else -0.13)
			people._show_walkers(frame)
			if k < 10:
				continue
			least = minf(least, _xz(a).distance_to(_xz(b)))
			least_line = minf(least_line, (_xz(a) - (a.foot_shift as Vector2)).distance_to(_xz(b) - (b.foot_shift as Vector2)))
		assert_gt(least, minf(touch, least_line) - 0.001, "frames of %.2f s: %.3f m apart, their lines %.3f m" % [frame, least, least_line])
	# Two whose lines are nearer than that keep the distance of their lines, with no push off the line.
	people._beside = {int(a.id): [int(b.id)], int(b.id): [int(a.id)]}
	people._show_at(b, Basis.IDENTITY, Vector2(10.0, 0.5), Vector2.ZERO, Vector2(10.0, 0.5), 0.5)
	people._show_at(a, Basis.IDENTITY, Vector2(10.0, 0.0), Vector2(0.0, 0.1), Vector2(10.0, 0.0), 0.5)
	assert_almost_eq(_xz(a).distance_to(_xz(b)), 0.5, 0.001, "no push off its line")
	people.close()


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


## The line of the spot S5 (data/showcase/people.json): two bends of 20° and
## 13°.
const S5_LINE: Array[Vector2] = [Vector2(-67.5, -272.0), Vector2(-54.0, -256.0), Vector2(-48.0, -240.0),
		Vector2(-46.0, -224.0)]


func test_a_walker_keeps_its_side_around_me_at_a_bend_of_its_way() -> void:
	# Plan 0033 (PT-93 run 5 in CI and here): I stand near a bend of the line
	# of S5. A walker that came to me on the other part of the line chose its
	# side with my place to the side of the line of its part: at
	# (-54.8, -258.5) I am 0.13 m from that line, and 1.0 m from the line of
	# the way at my place. Past the bend it chose the other side. In PT-93 it
	# then waited behind me for a walker that came, stood more than 3 s, and
	# turned back. Alone, the walker keeps one side around me; with a walker
	# that comes, no walker turns back.
	var line := PackedVector3Array()
	for p in S5_LINE:
		line.append(Vector3(p.x, 0.0, p.y))
	for frame: float in [1.0 / 3.0, 0.25, DT]:
		for me: Vector2 in [Vector2(-54.8, -258.5), Vector2(-49.5, -244.0)]:
			for side: float in [0.64, 0.3]:
				for coming in [false, true]:
					var people := _people()
					var me_at := ShowcasePeople._walk_along(_flat_walk(line), me, 0.0)
					var a := people.add_walker(WorldModel.make("walker_1"), line, 1.0, side, 1.2, -1.0, me_at + 8.0)
					var b := people.add_walker(WorldModel.make("walker_1"), line, 1.0, 0.8, 1.0, 1.0, me_at - 10.0) \
							if coming else {}
					var changes := 0
					var last: float = a.walk.lane
					var t := 0.0
					while t < 15.0:
						people.step_walkers(Vector3(me.x, 0.0, me.y), frame)
						t += frame
						var lane: float = a.walk.lane
						if _xz(a).distance_to(me) < 4.0 and absf(lane) > 0.9:
							if absf(last) > 0.9 and signf(lane) != signf(last):
								changes += 1
							last = lane
					var holds: int = a.walk.holds + (int(b.walk.holds) if coming else 0)
					people.close()
					var what := "frames of %.2f s, I at %s, its side %.2f" % [frame, me, side]
					if coming:
						assert_eq(holds, 0, "%s, a walker comes: no walker turns back" % what)
					else:
						assert_eq(changes, 0, "%s: the walker keeps its side around me" % what)
						assert_eq(holds, 0, "%s: it does not turn back" % what)


## A walk on "line" with its places and distances only (for _walk_along()).
static func _flat_walk(line: PackedVector3Array) -> ShowcasePeople._Walk:
	var walk := ShowcasePeople._Walk.new()
	var total := 0.0
	for i in line.size():
		if i > 0:
			total += Vector2(line[i].x - line[i - 1].x, line[i].z - line[i - 1].z).length()
		walk.flat.append(Vector2(line[i].x, line[i].z))
		walk.dist.append(total)
	return walk


func test_a_walker_does_not_go_around_me_when_i_am_far_to_the_side_of_its_way() -> void:
	# Report 0032, D-0032-03 (PT-93 run 6, 2026-12-10): I walked 40 m to the
	# side of a way, 2 m in front of a walker along its way. The walker went to
	# the edge of its way away from me, and a walker that came kept right, to
	# the same edge: the two stood and turned back. I walk along the way 20 m
	# to the right of the first walker, 2 m in front of it.
	for frame: float in [1.12, 0.5, DT]:
		var people := _people()
		var a := _walker(people, 8.0, 1.0)
		var b := _walker(people, 22.0, -1.0)
		var off_side := 0
		var t := 0.0
		while t < 10.0:
			var me := Vector3(_xz(a).x + 2.0, 0.0, 20.0)
			people.step_walkers(me, frame)
			t += frame
			if not is_equal_approx(float(a.walk.lane), float(a.walk.side)) and _xz(a).distance_to(_xz(b)) > 3.0:
				off_side += 1
		var holds: int = int(a.walk.holds) + int(b.walk.holds)
		var ax := _xz(a).x
		var bx := _xz(b).x
		people.close()
		assert_eq(off_side, 0, "frames of %.2f s: the first walker keeps its side when no walker is near it" % frame)
		assert_eq(holds, 0, "frames of %.2f s: no walker turns back" % frame)
		assert_gt(ax, bx + 2.0, "frames of %.2f s: the two walkers pass each other: x %.1f and %.1f" % [frame, ax, bx])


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


## Plan 0037, step 3: the trunks of the street trees are solid. PT-93 found a walker in a trunk
## beside its way: a walker goes around each trunk near its band.
func test_a_walker_knows_the_trunks_beside_its_way() -> void:
	var people := _people()
	var w := _walker(people, 5.0)
	var trees := StreetTrees.new()
	trees._add_trunk(Vector4(12.0, 0.0, 0.7, 0.3))
	trees._add_trunk(Vector4(25.0, 0.0, 0.6, 0.25))
	trees._add_trunk(Vector4(25.0, 0.0, 9.0, 0.25))
	var found := people.trunks_on_ways(trees)
	assert_eq(found.size(), 2, "two of the three trunks are near the way")
	for trunk in found:
		people.add_keep_out(Vector2(trunk.x, trunk.z), trunk.w)
	var least := INF
	for f in int(22.0 / DT):
		people.step_walkers(Vector3.INF, DT)
		for trunk in found:
			least = minf(least, _xz(w).distance_to(Vector2(trunk.x, trunk.z)) - trunk.w)
	people.close()
	assert_gt(_xz(w).x, 27.0, "the walker goes on past the trunks: x %.1f" % _xz(w).x)
	assert_gt(least, ShowcasePeople.BODY_RADIUS - 0.02, "the body of the walker is not in a trunk: %.2f m" % least)


## PT-93, 2026-12-28: a walker that a meeting put just before a trunk in the middle of its way, out of its lane, goes around the trunk at
## once, on the side where it is. Before, it went to its lane at 0.3 to 0.5 m/s, and it turned back after 3 s.
func test_a_walker_that_stands_before_a_trunk_goes_around_it() -> void:
	for frame: float in [0.1, 0.4]:
		for off: float in [-0.35, -0.2, -0.05, 0.1]:
			var people := _people()
			var w := _walker(people, 14.45, 1.0, 0.9, 1.0)
			var trunk := Vector2(15.0, 0.0)
			people.add_keep_out(trunk, 0.26)
			people._sim.update(int(w.id), {"pos": Vector2(14.45, off), "vel": Vector2(0.0, 0.1)})
			var least := INF
			var t := 0.0
			while _xz(w).x < 15.6 and t < 10.0:
				people.step_walkers(Vector3.INF, frame)
				t += frame
				least = minf(least, _xz(w).distance_to(trunk))
			assert_eq(int(w.walk.holds), 0, "steps of %.1f s, %.2f m to the side: the walker does not turn back" % [frame, off])
			assert_lt(t, 3.5, "steps of %.1f s, %.2f m to the side: it is past the trunk after %.1f s" % [frame, off, t])
			gut.p("steps of %.1f s, %.2f m to the side: past the trunk after %.1f s, %.2f m from its middle" % [frame, off, t, least])
			people.close()


func test_a_walker_close_behind_me_goes_across_its_way_and_past_me() -> void:
	# PT-93 run 6 (step 6 of plan 0037, 2026-12-28): a walker turned at a corner of its way with me 0.7 m in front of it, on its side of
	# the way. It went a little back, across its way, and past me with no stop. It was 0.01 m short of its next mark after HOLD_S, and it
	# turned back.
	var turned: PackedStringArray = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var cases := 0
	while cases < 600:
		var angle := deg_to_rad(rng.randf_range(-70.0, 70.0))
		var corner := Vector2(20.0, 0.0)
		var on := Vector2.from_angle(angle)
		var line := PackedVector3Array([Vector3.ZERO, Vector3(corner.x, 0, 0), Vector3(corner.x + on.x * 20.0, 0, on.y * 20.0)])
		# The walker is at most 1 m before or after the corner, and I stand in front of it.
		var start := 20.0 + rng.randf_range(-1.0, 1.0)
		var ahead := rng.randf_range(0.5, 1.2)
		var its := _of_line(corner, on, start, rng.randf_range(-0.6, 0.8))
		var me := _of_line(corner, on, start + ahead, rng.randf_range(-0.3, 0.9))
		if its.distance_to(me) < 0.6:
			continue
		var frame: float = [1.5, 0.375, 0.1][cases % 3]
		var people := _people()
		var w := people.add_walker(WorldModel.make("walker_1"), line, 1.0, 0.72, 1.0, 1.0, start)
		people._sim.update(int(w.id), {"pos": its, "vel": Vector2.ZERO})
		var t := 0.0
		while float(w.walk.at) < start + ahead + 1.0 and t < 12.0:
			people.step_walkers(Vector3(me.x, 0.0, me.y), frame)
			t += frame
		cases += 1
		if int(w.walk.holds) > 0:
			turned.append("frames of %.3f s, a turn of %.0f°, the walker at %s, me at %s" % [frame, rad_to_deg(angle), its, me])
		people.close()
	gut.p("%d walkers close behind me: %d turn back" % [cases, turned.size()])
	assert_eq(turned, PackedStringArray(), "no walker of %d turns back" % cases)


func test_a_walker_that_goes_on_slowly_or_across_its_way_does_not_turn_back() -> void:
	# PT-93 run 6 (CI run 52749523387, and two of my records of 2026-12-30): more than HOLD_S after its last mark, a walker went on at
	# 0.22 m/s past one that came, and another one went to the other side of its way at 1 m/s to go around me. The two turned back.
	# [the velocity along its way and to its right (m/s), the place to the right of its lane (m), the times that it turns back]
	for case: Array in [[Vector2(0.22, 0.0), 0.0, 0], [Vector2(0.05, -1.0), 0.6, 0], [Vector2(0.05, 1.0), -0.6, 0],
			[Vector2(0.05, 0.0), 0.0, 1], [Vector2(0.05, 1.0), 0.6, 1], [Vector2(-0.3, 0.0), 0.0, 1]]:
		for way: float in [1.0, -1.0]:
			var people := _people()
			var w := _walker(people, 20.0, way, 0.0, 1.0)
			people.step_walkers(Vector3.INF, DT)
			var b: BoidsBoid = people._sim.boid(int(w.id))
			b.pos = Vector2(20.0, float(case[1]) * way)
			b.vel = (case[0] as Vector2) * way
			w.walk.mark = 20.0 * way
			w.walk.mark_time = people._sim.time - ShowcasePeople.HOLD_S - 0.1
			people._after_step(w.id, b)
			assert_eq(int(w.walk.holds), int(case[2]), "the velocity %s, %.1f m to the right of its lane, the way %.0f" % [case[0], case[1], way])
			people.close()


## The place "along" m along a way from the origin along x to "corner" and then in the direction "on", "side" m to the right of it.
func _of_line(corner: Vector2, on: Vector2, along: float, side: float) -> Vector2:
	var past := along - corner.x
	var way := Vector2.RIGHT if past < 0.0 else on
	return corner + way * past + Vector2(-way.y, way.x) * side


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


func test_walkers_that_meet_at_a_bench_at_the_edge_of_their_way_pass_each_other() -> void:
	# Report 0032, D-0032-03: the probe of PT-93 with frames of 2 s of game time
	# (PLAYTEST_MAX_FPS=3 at six times the speed). The way of the map from the
	# spot S2 to the west (a room of 0.7 m), with its bench (radius 0.6 m) 1.5 m
	# to the side of its line at a turn, a lamp on the other side, and its three
	# walkers, with the points of the data. The bench is not in the lane of a
	# walker (0.5 m), but it is at the edge of the way. Two walkers met at the
	# bench, each went to the right edge of its way, the one at the side of the
	# bench went into it and across the line, and the two turned back. Over
	# 1 200 s each meeting passes.
	var line := PackedVector3Array()
	for p: Vector2 in [Vector2(-10.19, -200.81), Vector2(-12.44, -202.69), Vector2(-14.48, -203.79),
			Vector2(-16.53, -204.89), Vector2(-18.57, -205.53), Vector2(-20.61, -206.17), Vector2(-24.32, -206.54),
			Vector2(-28.03, -206.92), Vector2(-31.74, -207.29), Vector2(-34.79, -207.58), Vector2(-37.85, -207.88),
			Vector2(-40.71, -207.94)]:
		line.append(Vector3(p.x, 0.0, p.y))
	for frame: float in [2.0, 1.12]:
		for seed_value in 4:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 41
			var people := _people()
			people.add_keep_out(Vector2(-21.198, -204.765), 0.6)
			people.add_keep_out(Vector2(-19.727, -207.413), ShowcasePeople.LAMP_RADIUS)
			var list: Array[Dictionary] = []
			for i in 3:
				list.append(people.add_walker(WorldModel.make("walker_1"), line, 0.7, 0.5, [0.952, 1.107, 1.288][i],
						1.0 if i != 1 else -1.0, rng.randf() * 30.0))
			var result := _meetings(people, list, frame, 1200.0)
			people.close()
			assert_gt(result[0], 5, "frames of %.2f s, seed %d: the walkers meet: %d times" % [frame, seed_value, result[0]])
			assert_eq(result[1], [], "frames of %.2f s, seed %d: each meeting of %d passes" % [frame, seed_value, result[0]])
			gut.p("frames of %.2f s, seed %d: %d meetings, %d turns of a walker that did not go on" % [frame, seed_value, result[0], result[2]])


func test_walkers_that_meet_at_the_bench_of_s2_pass_each_other() -> void:
	# Report 0032, D-0032-03: run 7 of the 20 runs of PT-93 at 3 frames each
	# second (frames of 1.83 s of game time), and the probe with these frames.
	# The way of the spot S2 (a room of 1 m) with its bench (radius 0.6 m) at
	# the right edge of a walker that goes to +1, a lamp out of the way, and its
	# four walkers, with the points of the data. A walker kept clear of the
	# bench (its lane 0.06 m to the right of the line), and the rule avoid took
	# it past its lane, into the lane of the walker that came. Over 1 200 s
	# each meeting passes (before the change, 1 meeting did not pass: frames
	# of 1.83 s, seed 5).
	var line := PackedVector3Array([Vector3(-7.9, 0, -198.9), Vector3(-3.4, 0, -192.2), Vector3(-0.9, 0, -183.6),
			Vector3(0.7, 0, -175.2)])
	for frame: float in [1.83, 1.6, 2.0, 1.12]:
		for seed_value in 8:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 51
			var people := _people()
			people.add_keep_out(Vector2(-3.296, -187.765), 0.6)
			people.add_keep_out(Vector2(-0.217, -187.333), ShowcasePeople.LAMP_RADIUS)
			var list: Array[Dictionary] = []
			for i in 4:
				list.append(people.add_walker(WorldModel.make("walker_1"), line, 1.0, [1.0, 0.728, 1.0, 0.739][i],
						[1.204, 0.980, 0.932, 0.957][i], 1.0 if i % 2 == 0 else -1.0, rng.randf() * 25.0))
			var result := _meetings(people, list, frame, 1200.0)
			people.close()
			assert_gt(result[0], 5, "frames of %.2f s, seed %d: the walkers meet: %d times" % [frame, seed_value, result[0]])
			assert_eq(result[1], [], "frames of %.2f s, seed %d: each meeting of %d passes" % [frame, seed_value, result[0]])
			gut.p("frames of %.2f s, seed %d: %d meetings, %d turns of a walker that did not go on" % [frame, seed_value, result[0], result[2]])


func test_the_walkers_of_two_ways_that_meet_at_a_corner_pass_each_other() -> void:
	# Report 0032, D-0032-03: run 7 of the 20 runs of PT-93 at 3 frames each
	# second (frames of 1.83 s of game time): walkers 15 and 17 at the corner
	# (85.8, 100.7) did not pass. The parts of the two ways of the map at the
	# corner, with the points of the data: way A (a room of 0.7 m) comes from
	# the north and turns back to the west-south-west there, with its three
	# walkers; way B comes from the east and turns to the south there, with
	# its walker; a lamp at each side of the corner. With the two lines as
	# they are, 64 meetings in the 32 cases did not pass (in 29 of them a
	# walker turned back). The lines go straight through the point
	# (_straight_through(), as in the game). Over 1 200 s each meeting passes.
	var line_a := PackedVector3Array()
	for p: Vector2 in [Vector2(84.14, 118.07), Vector2(84.48, 114.59), Vector2(84.82, 111.11), Vector2(85.16, 107.63),
			Vector2(85.50, 104.15), Vector2(85.84, 100.67), Vector2(82.76, 102.05), Vector2(79.68, 103.43),
			Vector2(76.59, 104.81), Vector2(73.51, 106.19)]:
		line_a.append(Vector3(p.x, 0.0, p.y))
	var line_b := PackedVector3Array()
	for p: Vector2 in [Vector2(92.67, 100.65), Vector2(89.25, 100.66), Vector2(85.84, 100.67), Vector2(85.84, 97.39),
			Vector2(85.84, 94.10), Vector2(85.84, 90.82), Vector2(85.84, 87.54)]:
		line_b.append(Vector3(p.x, 0.0, p.y))
	var lines: Array[PackedVector3Array] = [line_a, line_b]
	var widths: Array[float] = [2.4, 2.4]
	ShowcasePeople._straight_through(lines, widths)
	for frame: float in [1.83, 1.6, 2.0, 1.12]:
		for seed_value in 8:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 61
			var people := _people()
			people.add_keep_out(Vector2(87.29, 99.818), ShowcasePeople.LAMP_RADIUS)
			people.add_keep_out(Vector2(84.23, 102.237), ShowcasePeople.LAMP_RADIUS)
			var list: Array[Dictionary] = []
			for i in 3:
				list.append(people.add_walker(WorldModel.make("walker_1"), lines[0], 0.7, 0.5, [1.091, 1.057, 1.295][i],
						1.0 if i != 1 else -1.0, rng.randf() * 30.0))
			list.append(people.add_walker(WorldModel.make("walker_1"), lines[1], 0.7, 0.5, 1.125, -1.0, rng.randf() * 20.0))
			people.mark_crossings()
			var result := _meetings(people, list, frame, 1200.0)
			people.close()
			assert_gt(result[0], 5, "frames of %.2f s, seed %d: the walkers meet: %d times" % [frame, seed_value, result[0]])
			assert_eq(result[1], [], "frames of %.2f s, seed %d: each meeting of %d passes" % [frame, seed_value, result[0]])
			gut.p("frames of %.2f s, seed %d: %d meetings, %d turns of a walker that did not go on" % [frame, seed_value, result[0], result[2]])


func test_two_lines_that_meet_in_their_middles_go_straight_through_the_point() -> void:
	# Report 0032, D-0032-03: the two ways of the map at the corner (85.8,
	# 100.7), with the points of the data. Way A comes from the north and turns
	# back to the west-south-west there (120 degrees); way B comes from the
	# east and turns to the south there (90 degrees). After
	# _straight_through(), the part of A from the north goes on along the part
	# of B to the south, and the part of B from the east goes on along the
	# part of A to the west-south-west: no line turns more than CORNER_TURN at
	# the point.
	var line_a := PackedVector3Array([Vector3(85.16, 0, 107.63), Vector3(85.5, 0, 104.15), Vector3(85.84, 0, 100.67),
			Vector3(82.76, 0, 102.05), Vector3(79.68, 0, 103.43)])
	var line_b := PackedVector3Array([Vector3(92.67, 0, 100.65), Vector3(89.25, 0, 100.66), Vector3(85.84, 0, 100.67),
			Vector3(85.84, 0, 97.39), Vector3(85.84, 0, 94.1)])
	var lines: Array[PackedVector3Array] = [line_a, line_b]
	var widths: Array[float] = [2.4, 3.0]
	ShowcasePeople._straight_through(lines, widths)
	assert_eq(lines[0], PackedVector3Array([Vector3(85.16, 0, 107.63), Vector3(85.5, 0, 104.15), Vector3(85.84, 0, 100.67),
			Vector3(85.84, 0, 97.39), Vector3(85.84, 0, 94.1)]), "A from the north, then B to the south")
	assert_eq(lines[1], PackedVector3Array([Vector3(92.67, 0, 100.65), Vector3(89.25, 0, 100.66), Vector3(85.84, 0, 100.67),
			Vector3(82.76, 0, 102.05), Vector3(79.68, 0, 103.43)]), "B from the east, then A to the west-south-west")
	assert_eq(widths, [2.4, 2.4] as Array[float], "the two new lines have the smaller width")
	for line in lines:
		var at := 2
		var turn := ShowcasePeople._turn(ShowcasePeople._away(line, at, at - 1), ShowcasePeople._away(line, at, at + 1))
		assert_lt(turn, ShowcasePeople.CORNER_TURN, "the line turns %.0f degrees at the point" % rad_to_deg(turn))
	# Two lines that go across each other at a point with small turns (the
	# second point of the two ways of the map, (49.4, -6.1)), and a line that
	# ends on another line: no change.
	var across: Array[PackedVector3Array] = [
			PackedVector3Array([Vector3(46.28, 0, -0.58), Vector3(47.82, 0, -3.32), Vector3(49.36, 0, -6.06),
				Vector3(50.34, 0, -8.5), Vector3(51.33, 0, -10.94)]),
			PackedVector3Array([Vector3(54.19, 0, -0.75), Vector3(51.77, 0, -3.41), Vector3(49.36, 0, -6.06),
				Vector3(45.94, 0, -7.54), Vector3(42.51, 0, -9.02)]),
			PackedVector3Array([Vector3(85.84, 0, 100.67), Vector3(85.84, 0, 97.39), Vector3(85.84, 0, 94.1)])]
	var before := across.duplicate(true)
	var across_widths: Array[float] = [2.4, 2.4, 2.4]
	ShowcasePeople._straight_through(across, across_widths)
	assert_eq(across, before, "lines that go across each other, and a line that ends on another, stay")


func test_a_walker_that_comes_nearer_than_me_comes_first() -> void:
	# Report 0032, D-0032-03: the probe of PT-93 (frames of 1.12 s of game
	# time). A walker turned at the end of its way, and a walker of the way came
	# 1 m behind it. I came from behind the end of the way along its line, at
	# 1.4 m/s, and went past the first. It went around me on its left, to the
	# right edge of the walker that came, and that walker kept right for it:
	# the two stood, and one turned back. The walker that comes is nearer than
	# me: each keeps right for it, and each meeting passes (as PT-93 counts the
	# meetings). My body stops at the body of a walker (the physics does that
	# in the game).
	var touch := Player.RADIUS + ShowcasePeople.BODY_RADIUS
	for frame: float in [2.0, 1.12, 0.5]:
		for shift in range(0, 5):
			var people := _people()
			var b := _walker(people, 38.5, 1.0, 0.85, 1.0, 0.937)
			var a := _walker(people, 37.5, 1.0, 0.84, 1.0, 1.003)
			var list: Array[Dictionary] = [a, b]
			var walk_me := func(me: Vector3, dt: float) -> Vector3:
				var at := _move_and_stop(Vector2(me.x, me.z), Vector2(-1.4 * dt, 0.0), list.map(_xz), touch)
				return Vector3(at.x, 0.0, at.y)
			var result := _meetings(people, list, frame, 40.0, Vector3(40.5 + 0.4 * shift, 0.0, 0.0), walk_me)
			people.close()
			assert_eq(result[1], [], "frames of %.2f s, me from %.1f m: each meeting of %d passes" % [
					frame, 40.5 + 0.4 * shift, result[0]])


func test_walkers_that_come_to_a_corner_from_the_two_sides_go_on() -> void:
	# Report 0032, D-0032-03: the probe of PT-93 (frames of 1.12 s and 2 s of
	# game time). Two ways of the map meet at one point, with the points of the
	# data: the way A comes from the north and turns back to the west-north-west
	# there, the way B comes from the south and turns to the east. Each walker
	# goes across the lane of the other at the corner. Two walkers came to the
	# corner at one time, stood side by side, and turned back. Over the times
	# of arrival from 3 s before to 3 s after the other, each goes on along its
	# way and no walker turns back.
	var line_a := PackedVector3Array([Vector3(84.82, 0, 111.11), Vector3(85.16, 0, 107.63), Vector3(85.5, 0, 104.15),
			Vector3(85.84, 0, 100.67), Vector3(82.76, 0, 102.05), Vector3(79.68, 0, 103.43), Vector3(76.59, 0, 104.81)])
	var line_b := PackedVector3Array([Vector3(92.67, 0, 100.65), Vector3(89.25, 0, 100.66), Vector3(85.84, 0, 100.67),
			Vector3(85.84, 0, 97.39), Vector3(85.84, 0, 94.10), Vector3(85.84, 0, 90.82)])
	for frame: float in [2.0, 1.12, 0.5]:
		for shift in range(-3, 4):
			var people := _people()
			people.add_keep_out(Vector2(87.29, 99.818), ShowcasePeople.LAMP_RADIUS)
			people.add_keep_out(Vector2(84.23, 102.237), ShowcasePeople.LAMP_RADIUS)
			# The corner is 10.5 m along A and 6.8 m along B.
			var a := people.add_walker(WorldModel.make("walker_1"), line_a, 0.7, 0.5, 1.091, 1.0, 10.5 - 1.091 * (6.0 + shift))
			var b := people.add_walker(WorldModel.make("walker_1"), line_b, 0.7, 0.5, 1.125, -1.0, 6.83 + 1.125 * 6.0)
			var a_past := false
			var b_past := false
			var t := 0.0
			while t < 20.0 and not (a_past and b_past) and a.walk.holds + b.walk.holds == 0:
				people.step_walkers(Vector3.INF, frame)
				t += frame
				a_past = a_past or float(a.walk.at) > 13.5
				b_past = b_past or float(b.walk.at) < 3.8
			var holds: int = a.walk.holds + b.walk.holds
			var a_at: float = a.walk.at
			var b_at: float = b.walk.at
			people.close()
			var case := "frames of %.2f s, a %+d s after b" % [frame, shift]
			assert_eq(holds, 0, "%s: no walker turns back (a at %.1f m, b at %.1f m)" % [case, a_at, b_at])
			assert_true(a_past and b_past, "%s: the two go 3 m past the corner: a at %.1f m, b at %.1f m" % [case, a_at, b_at])


func test_a_walker_does_not_wait_at_a_corner_for_a_walker_that_comes_round_it() -> void:
	# Report 0032, D-0032-03: the probe of PT-93 (frames of 1.12 s of game
	# time). Two walkers of the way A of the corner above met at its corner (a
	# turn of 120 degrees). One came round the corner toward the other, and the
	# other, 1.9 m before the corner, waited for it in the middle of the way:
	# the first went into it, and turned back. The walker before the corner
	# does not wait for a walker that goes away from the point of the corner:
	# the two pass each other on the straight part, and no walker turns back.
	var line := PackedVector3Array([Vector3(84.82, 0, 111.11), Vector3(85.16, 0, 107.63), Vector3(85.5, 0, 104.15),
			Vector3(85.84, 0, 100.67), Vector3(82.76, 0, 102.05), Vector3(79.68, 0, 103.43), Vector3(76.59, 0, 104.81)])
	for frame: float in [2.0, 1.12, 0.5]:
		for past: float in [0.3, 0.6, 0.9, 1.2]:
			for before: float in [1.0, 1.45, 1.9]:
				var people := _people()
				people.add_keep_out(Vector2(87.29, 99.818), ShowcasePeople.LAMP_RADIUS)
				people.add_keep_out(Vector2(84.23, 102.237), ShowcasePeople.LAMP_RADIUS)
				# The corner is 10.49 m along the way.
				var a := people.add_walker(WorldModel.make("walker_1"), line, 0.7, 0.5, 1.091, -1.0, 10.49 - past)
				var b := people.add_walker(WorldModel.make("walker_1"), line, 0.7, 0.5, 1.057, 1.0, 10.49 - before)
				var a_past := false
				var b_past := false
				var t := 0.0
				while t < 12.0 and not (a_past and b_past) and a.walk.holds + b.walk.holds == 0:
					people.step_walkers(Vector3.INF, frame)
					t += frame
					a_past = a_past or float(a.walk.at) < 10.49 - before - 2.0
					b_past = b_past or float(b.walk.at) > 12.49
				var holds: int = a.walk.holds + b.walk.holds
				var a_at: float = a.walk.at
				var b_at: float = b.walk.at
				people.close()
				var case := "frames of %.2f s, a %.1f m past the corner, b %.2f m before it" % [frame, past, before]
				assert_eq(holds, 0, "%s: no walker turns back (a at %.1f m, b at %.1f m)" % [case, a_at, b_at])
				assert_true(a_past and b_past, "%s: the two pass each other: a at %.1f m, b at %.1f m" % [case, a_at, b_at])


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


func test_walkers_on_two_ways_on_one_line_pass_each_other_in_long_frames() -> void:
	# Report 0032, D-0032-03: the meetings that did not pass in the probe of
	# PT-93 (frames of 1.12 s and 2 s of game time) were all at one place of
	# the showcase, where a line of the showcase (a room of 1 m) lies on a
	# footway of the map (a room of 0.7 m): the points of the data. The two
	# walkers chose their sides again in each step, went from edge to edge of
	# their band, and one made no progress for HOLD_S and turned back. Over
	# 1 200 s each meeting passes.
	var line_a := PackedVector3Array([Vector3(0.65, 0, -175.25), Vector3(0.22, 0, -177.91), Vector3(-0.20, 0, -180.56),
			Vector3(-0.88, 0, -183.61), Vector3(-1.55, 0, -186.65), Vector3(-2.23, 0, -189.69), Vector3(-3.36, 0, -192.17),
			Vector3(-4.50, 0, -194.64), Vector3(-6.22, 0, -196.79), Vector3(-7.94, 0, -198.94)])
	var line_b := PackedVector3Array([Vector3(-7.90, 0, -198.90), Vector3(-3.40, 0, -192.20), Vector3(-0.90, 0, -183.60),
			Vector3(0.70, 0, -175.20)])
	for frame: float in [1.12, 2.0]:
		for seed_value in 4:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value + 31
			var people := _people()
			var list: Array[Dictionary] = []
			for i in 7:
				var on_a := i < 3
				var line := line_a if on_a else line_b
				var room := 0.7 if on_a else 1.0
				list.append(people.add_walker(WorldModel.make("walker_1"), line, room,
						0.5 if on_a else rng.randf_range(0.73, 1.0), rng.randf_range(0.9, 1.3),
						1.0 if i % 2 == 0 else -1.0, rng.randf() * 25.0))
			var result := _meetings(people, list, frame, 1200.0)
			people.close()
			assert_gt(result[0], 5, "frames of %.2f s, seed %d: the walkers meet: %d times" % [frame, seed_value, result[0]])
			assert_eq(result[1], [], "frames of %.2f s, seed %d: each meeting of %d passes" % [frame, seed_value, result[0]])
			gut.p("frames of %.2f s, seed %d: %d meetings, %d turns of a walker that did not go on" % [frame, seed_value, result[0], result[2]])


func test_a_footway_of_the_map_is_not_a_way_where_it_goes_along_the_line_of_a_spot() -> void:
	# Report 0032, D-0032-03: the footway of the map (the points of the data)
	# along the line of the spot S2. Its parts before and after the line of
	# the spot stay; no part comes nearer than SPOT_NEAR_M to the line.
	var footway := PackedVector3Array([Vector3(3.2, 0, -159.8), Vector3(1.5, 0, -169.9), Vector3(0.65, 0, -175.25),
			Vector3(0.22, 0, -177.91), Vector3(-0.88, 0, -183.61), Vector3(-2.23, 0, -189.69), Vector3(-3.36, 0, -192.17),
			Vector3(-6.22, 0, -196.79), Vector3(-7.94, 0, -198.94), Vector3(-10.4, 0, -201.6), Vector3(-17.7, 0, -204.7)])
	var s2: Array[PackedVector2Array] = [PackedVector2Array([Vector2(-7.9, -198.9), Vector2(-3.4, -192.2),
			Vector2(-0.9, -183.6), Vector2(0.7, -175.2)])]
	var parts := ShowcasePeople._off_spots(footway, s2)
	assert_eq(parts.size(), 2, "the parts before and after the line of the spot: %s" % [parts])
	for part in parts:
		for point in part:
			assert_false(ShowcasePeople._near_spot(Vector2(point.x, point.z), s2), "%s is not on the line of the spot" % point)
	assert_eq(ShowcasePeople._off_spots(footway, [] as Array[PackedVector2Array]), [footway], "with no spot the line stays")


## The walkers step for "seconds" s in frames of "frame" s, with me at "me"
## (Vector3.INF: not there), and after each frame at walk_me.call(me, frame)
## (when it is valid). The meetings as PT-93 counts them (WalkerMeetings).
## The result: [the meetings, the meetings that did not pass, the turns of a
## walker that did not go on].
func _meetings(people: ShowcasePeople, list: Array[Dictionary], frame: float, seconds: float,
		me := Vector3.INF, walk_me := Callable()) -> Array:
	var count := WalkerMeetings.new()
	var t := 0.0
	while t < seconds:
		people.step_walkers(me, frame)
		t += frame
		if walk_me.is_valid():
			me = walk_me.call(me, frame)
		var seen: Array = []
		for i in list.size():
			seen.append({"id": i, "at": _xz(list[i]), "front": _front(list[i]), "ends": int(list[i].walk.ends),
					"holds": int(list[i].walk.holds)})
		count.observe(frame, seen)
	var holds := 0
	for w in list:
		holds += int(w.walk.holds)
	return [count.met, count.not_passed, holds]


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
