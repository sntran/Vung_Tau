extends GutTest
## A two-wheeler of the traffic brakes and turns as a rider can. PT-99, 2026-12-28: a scooter before me went from 34 to 6 km/h in
## 0.5 s, and I rode into it. Each scooter that turned at a junction went from 36 to 20 km/h in one step.

## The junction of Ba Cu and Lê Lợi.
const JUNCTION := Vector3(-39.0, 3.0, -478.0)
const STEP_S := 0.1
const SECONDS := 150.0


func test_a_scooter_brakes_and_turns_as_a_rider_can() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(TrafficRoutes.load_file(), Content.traffic, {"seed": 11, "view": false, "ways": WideWays.load_file(), "standing": Standing.load_file()}))
	t.minute = 1020.0
	t.level = "town"
	t.preset = "low"
	var before := {}
	var steps := 0
	var stops := 0
	var turns := 0
	for i in int(SECONDS / STEP_S):
		t.update(JUNCTION, Vector3.FORWARD, STEP_S)
		t.sim.finish()
		var now := {}
		for id: int in t._cars:
			var v: Traffic._Vehicle = t._cars[id]
			if v.wide != null:
				continue
			now[id] = [v.vel.length(), v.h_now]
			if not before.has(id):
				continue
			steps += 1
			if before[id][0] - v.vel.length() > Traffic.HARD_BRAKE * STEP_S + 0.7:
				stops += 1
			if absf((before[id][1] as Vector2).angle_to(v.h_now)) > deg_to_rad(Traffic.TURN_MOST_DEG_S * STEP_S + 1.0):
				turns += 1
		before = now
	gut.p("%d steps of scooters: %d stops at once (%.2f of 1000), %d turns at once" % [steps, stops, 1000.0 * stops / steps, turns])
	assert_gt(steps, 40000, "scooters in the test")
	# Before, 2.6 of 1000. The curb, and one in the way of another one, still stop a scooter at once.
	assert_lt(1000.0 * stops / steps, 1.0, "stops at once in 1000 steps")
	assert_eq(turns, 0, "turns at once")
