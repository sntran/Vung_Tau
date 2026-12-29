extends GutTest
## Between two frames, the body of a vehicle goes where the game shows the vehicle in the next frame. PT-98, CI run 52169614184
## (2026-12-27, frames of 0.27 s): in the junction at Bãi Trước a scooter turned at 10 m/s, its body went straight on for 2.7 m, and
## stopped before my scooter. I rode into it, while the scooter that I saw was 3.4 m away.

## The junction of Quang Trung, Hạ Long, and Trương Công Định.
const JUNCTION := Vector3(78.9, 1.7, 203.4)

var routes: TrafficRoutes


func before_all() -> void:
	routes = TrafficRoutes.load_file()


## The most distance (m) and turn (degrees) from the body of a vehicle at the end of a frame to the vehicle in the next frame.
func _farthest(frame: float, seconds: float) -> Dictionary:
	var t := Traffic.new()
	add_child_autofree(t)
	t.setup(routes, Content.traffic, {"seed": 7, "view": false})
	t.minute = 17 * 60 + 5
	t.level = "town"
	t.preset = "low"
	var out := {"bodies": 0, "far": 0.0, "mean": 0.0, "turn": 0.0}
	var ends := {}
	for i in ceili(seconds / frame):
		t.update(JUNCTION, Vector3.FORWARD, frame)
		var now := {}
		for v: Dictionary in t.vehicles():
			now[v.id] = v
			if ends.has(v.id):
				var at: Transform3D = ends[v.id]
				var far := Vector2(at.origin.x - v.pos.x, at.origin.z - v.pos.z).length()
				out.bodies += 1
				out.mean += far
				out.far = maxf(out.far, far)
				out.turn = maxf(out.turn, rad_to_deg(absf(Vector2(at.basis.z.x, at.basis.z.z).angle_to(v.heading))))
		ends.clear()
		for step in roundi(frame * 60.0):
			t._physics_process(1.0 / 60.0)
		for k in t._bodies.size():
			if t._body_of[k] != Traffic.NOBODY:
				ends[t._body_of[k]] = t._bodies[k].global_transform
	t.close()
	out.mean /= maxf(out.bodies, 1.0)
	return out


func test_the_body_of_a_vehicle_is_where_the_game_shows_it_in_the_next_frame() -> void:
	for frame: float in [16.0 / 60.0, 6.0 / 60.0, 1.0 / 60.0]:
		var found := _farthest(frame, 40.0)
		gut.p("frames of %.3f s: %s" % [frame, found])
		assert_gt(found.bodies, 200, "bodies in the test")
		assert_lt(found.far, 0.3, "frames of %.3f s: a body is far from its vehicle (m)" % frame)
		assert_lt(found.turn, 10.0, "frames of %.3f s: a body is turned from its vehicle (degrees)" % frame)


## The steps know where I am when the game shows them. I ride at 8 m/s past the junction. For each vehicle, the test finds the frame in
## which the game shows the end of a step, and compares my place in that frame with the place that the step used. With one frame less
## the traffic had me 2.1 m behind my scooter in frames of 0.27 s, and 0.5 m in frames of 0.017 s: a scooter that went past me came
## back into my line too early, and I rode into it (my run of PT-98 at 3 frames each second, 2026-12-27).
func test_a_step_knows_my_place_when_the_game_shows_it() -> void:
	const WAY := Vector3(-0.35, 0.0, 0.94)
	const SPEED := 8.0
	for frame: float in [16.0 / 60.0, 6.0 / 60.0, 1.0 / 60.0]:
		var t := Traffic.new()
		add_child_autofree(t)
		t.setup(routes, Content.traffic, {"seed": 7, "view": false})
		t.minute = 17 * 60 + 5
		t.level = "town"
		var way := WAY.normalized()
		var steps: Array = []
		var errors: Array[float] = []
		for i in ceili(4.0 / frame):
			var me := JUNCTION - way * 16.0 + way * SPEED * frame * i
			# The steps of the frames before: does the game show the end of one of them now?
			t.set_player(me, way * SPEED, true, way)
			t.update(me, way, frame)
			for v: Dictionary in t.vehicles():
				for step: Array in steps:
					if step[0].has(v.id) and Vector2(v.pos.x, v.pos.z).distance_to(step[0][v.id]) < 0.02:
						errors.append((me - step[1]).dot(way))
						step[0].erase(v.id)
			t.sim.finish()
			var ends := {}
			for record: Dictionary in t.sim.snapshot():
				if record.vel.length() > 3.0 and is_equal_approx(record.step_time, t.sim.time):
					ends[record.id] = record.pos
			steps.append([ends, Vector3(t._step_player.x, me.y, t._step_player.y)])
			steps = steps.slice(-12)
		t.close()
		errors.sort()
		var middle := errors[errors.size() / 2]
		gut.p("frames of %.3f s: %d steps, I am %.2f m past the place of the step (middle), %.2f to %.2f m" % [frame, errors.size(), middle, errors[0], errors[-1]])
		assert_gt(errors.size(), 50, "steps in the test")
		assert_almost_eq(middle, 0.0, 0.2, "frames of %.3f s: my place in the step (m)" % frame)


## PT-98, 2026-12-28 (day 42 of the traffic): a scooter stood 0.5 m beside my line, a car came nearer than the scooter, and the body of
## the scooter became the body of the car. A body takes a new size at once, and a new place one step of the physics later: for one step,
## the box of the car was at the place of the scooter, and I rode into it.
func test_no_body_has_the_size_of_another_vehicle_at_its_place() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	var bike := [Transform3D(Basis.IDENTITY, Vector3(9000.0, 0.0, 9000.0)), Vector3(0.7, 1.6, 1.9), 7]
	var car := [Transform3D(Basis.IDENTITY, Vector3(9000.0, 0.0, 9020.0)), Vector3(1.8, 1.5, 4.4), 8]
	var third := [Transform3D(Basis.IDENTITY, Vector3(9000.0, 0.0, 9040.0)), Vector3(1.8, 1.5, 4.4), 9]
	var orders := [[bike, car], [car, bike], [bike], [car, bike], [third, car, bike], [bike, third], [car], [bike, car, third]]
	var wrong := PackedStringArray()
	var there := 0
	for i in 40:
		var rows := []
		for one: Array in orders[i % orders.size()]:
			rows.append([float(rows.size()), one[0], Vector3.ZERO, one[1], Vector2(0.0, 1.0), 0.0, one[2]])
		# As in the game: the bodies change in a frame, before the steps of the physics.
		await get_tree().process_frame
		t._set_bodies(rows)
		for tick in 1 + i % 3:
			await get_tree().physics_frame
			var space := get_tree().root.get_viewport().world_3d.direct_space_state
			var at := PhysicsPointQueryParameters3D.new()
			at.collision_mask = Layers.MOVING
			# 0.7 m beside the middle of the scooter: only the box of a car reaches it.
			at.position = Vector3(9000.7, 0.7, 9000.0)
			if not space.intersect_point(at).is_empty():
				wrong.append("frame %d, step %d" % [i, tick])
			at.position = Vector3(9000.0, 0.7, 9000.0)
			there += space.intersect_point(at).size()
	assert_gt(there, 20, "the scooter has a body")
	assert_eq(wrong.size(), 0, "the box of a car is at the place of the scooter: %s" % ", ".join(wrong))
