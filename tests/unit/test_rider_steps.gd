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


## Ride on Nguyễn An Ninh, 2026-12-28 (PT-99, day 62): a scooter that waited 3 m before me turned a full circle on the spot in 1.3 s.
## My rules pushed it back, and its heading followed its velocity. A rider rolls back with the feet, and looks forward.
## 31 scooters did this less than 20 m from me in 24 rides.
## 2026-12-29: three did it again in the rides of the start 15, in a knot of riders at walking speed.
func test_a_scooter_beside_me_does_not_spin() -> void:
	var spins: Array[String] = []
	var creeps := [0, 0]
	for place: Vector2 in [Vector2(1934.5, -2288.0), Vector2(2611.0, -1800.0), Vector2(1691.7, -1750.5), Vector2(24.2, -500.2)]:
		for way: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			_spins_at(place, way, spins, creeps)
	gut.p("%d spins: %s; a scooter goes on and gives the velocity 0: %d of %d times" % [spins.size(), spins.slice(0, 8), creeps[1], creeps[0]])
	assert_eq(spins.size(), 0, "a slow scooter does not turn round in one second")
	# PT-98, 2026-12-29: one went across before my wheel at 0.6 m/s, and I started to go, because it gave the velocity 0.
	# It was 143 times. One that stops in this frame still shows a part of its last step.
	assert_lt(creeps[1], 5, "a scooter that goes on does not say that it stands")


## I ride to the place in the mouth of a junction at 10 km/h, wait there for 6 s, and ride on. I do this again and again for 100 s.
## I do not ride into a scooter that is in front of me.
func _spins_at(place: Vector2, way: Vector2, spins: Array[String], creeps: Array) -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	t.setup(TrafficRoutes.load_file(), Content.traffic, {"seed": 15, "view": false, "ways": WideWays.load_file(), "standing": Standing.load_file()})
	t.minute = 1020.0
	t.level = "town"
	t.preset = "low"
	var before := {}
	var places := {}
	var part := 0.0
	for i in int(100.0 / STEP_S):
		var clock := i * STEP_S
		var me := place + way * 2.8 * (minf(part, 4.0) - 4.0 + maxf(part - 10.0, 0.0))
		var goes := part < 4.0 or part > 10.0
		for v: Traffic._Vehicle in t._cars.values():
			var rel := v.at - me
			if goes and rel.dot(way) > 0.0 and rel.dot(way) < 3.5 and absf(rel.cross(way)) < 1.4:
				goes = false
		if goes or part >= 4.0 and part <= 10.0:
			part = fmod(part + STEP_S, 14.0)
		var vel := way * 2.8 if goes else Vector2.ZERO
		var at := Vector3(me.x, 3.0, me.y)
		t.set_player(at, Vector3(vel.x, 0.0, vel.y), true, Vector3(way.x, 0.0, way.y))
		t.update(at, Vector3(way.x, 0.0, way.y), STEP_S)
		t.sim.finish()
		var now := {}
		for id: int in t._cars:
			var v: Traffic._Vehicle = t._cars[id]
			if v.wide != null or v.at.distance_to(me) > 20.0:
				continue
			creeps[0] += 1
			if v.render != Vector3.INF and v.vel_show.length() < 0.1 and places.has(id) and v.render.distance_to(places[id]) > 0.3 * STEP_S:
				creeps[1] += 1
			places[id] = v.render
			# For the last second: the heading, the speed, and the sum of the turns.
			var rows: Array = before.get(id, [])
			rows.append([v.h_now, v.vel.length(), 0.0 if rows.is_empty() else float(rows[-1][2]) + (rows[-1][0] as Vector2).angle_to(v.h_now)])
			if rows.size() > int(1.0 / STEP_S):
				rows.pop_front()
			var fast := 0.0
			for row: Array in rows:
				fast = maxf(fast, row[1])
			if fast < 2.0 and absf(float(rows[-1][2]) - float(rows[0][2])) > deg_to_rad(130.0):
				spins.append("%d at %.1v, %.1f m from me at %.1f s" % [id, v.at, v.at.distance_to(me), clock])
				rows = []
			now[id] = rows
		before = now
