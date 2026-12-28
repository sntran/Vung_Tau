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
		for k in t._body_count:
			for id: int in now:
				if (now[id].pos as Vector3).distance_to(t._body_base[k].origin) < 0.001:
					ends[id] = t._bodies[k].global_transform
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
