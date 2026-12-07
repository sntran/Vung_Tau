extends GutTest
## Tests for the traffic of the first streets (plan 0032, D4, D5, D9, R7):
## Traffic moves the vehicles of data/traffic.json on the lanes of
## data/geo/build/routes.json with TownSim (the port of boids).

const DT := 1.0 / 30.0

var routes: TrafficRoutes


func before_all() -> void:
	routes = TrafficRoutes.load_file()


## The middle of the longest lane of Ba Cu, on the ground.
func _ba_cu() -> Vector3:
	var best := -1
	for e in routes.edges.size():
		if routes.name_of(e) == "Ba Cu" and (best < 0 or routes.length(e) > routes.length(best)):
			best = e
	var at := routes.point_at(best, routes.length(best) / 2.0)
	return Vector3(at.x, routes.height_at(best, routes.length(best) / 2.0), at.y)


func _traffic(minute: float, level := "town", r: TrafficRoutes = null, table: Dictionary = {}) -> Traffic:
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(r if r != null else routes, table if not table.is_empty() else Content.traffic, {"seed": 7, "view": false}))
	t.minute = minute
	t.level = level
	t.preset = "low"
	return t


func _run(t: Traffic, eye: Vector3, seconds: float, each: Callable = Callable()) -> void:
	var frames := int(seconds / DT)
	for f in frames:
		t.update(eye, Vector3.FORWARD, DT)
		if each.is_valid():
			each.call(f)


func test_the_vehicles_of_the_hour_fill_the_lanes_near_me() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := _ba_cu()
	t.update(eye, Vector3.FORWARD, DT)
	var cars := t.vehicles()
	# D7: 17:00 is busy. D4: at most 60 vehicles on Low.
	assert_between(cars.size(), 30, Traffic.MOST.low)
	for v: Dictionary in cars:
		var at: Vector3 = v.pos
		assert_lte(Vector2(at.x, at.z).distance_to(Vector2(eye.x, eye.z)), Traffic.RADIUS + 1.0)
		# On the right half of its road: from the middle of the road (-half)
		# to its edge (+half), with the lane in the middle of the half.
		assert_between(float(v.side), -float(v.half), float(v.half), "vehicle %s" % v.id)
	t.close()


func test_at_03_00_the_streets_are_almost_empty() -> void:
	var t := _traffic(3.0 * 60.0)
	t.update(_ba_cu(), Vector3.FORWARD, DT)
	assert_lte(t.vehicles().size(), 6)
	t.close()


func test_the_switch_gives_no_traffic_some_or_the_traffic_of_the_town() -> void:
	var eye := _ba_cu()
	var town := _traffic(17.0 * 60.0, "town")
	var some := _traffic(17.0 * 60.0, "some")
	var off := _traffic(17.0 * 60.0, "off")
	# R11: "some" is half the traffic of the hour; D4 caps each.
	assert_almost_eq(some.demand(eye), town.demand(eye) / 2.0, 0.01)
	assert_eq(town.target(eye), minf(town.demand(eye), Traffic.MOST.low))
	assert_eq(some.target(eye), minf(some.demand(eye), Traffic.MOST.low))
	off.update(eye, Vector3.FORWARD, DT)
	assert_eq(off.vehicles().size(), 0)
	for t: Traffic in [town, some, off]:
		t.close()


func test_the_vehicles_keep_to_the_right_at_the_speeds_of_the_town() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := _ba_cu()
	var samples := {"right": 0, "all": 0, "fast": 0, "speed": 0.0}
	_run(t, eye, 20.0, func(f: int) -> void:
		if f % 15 != 0:
			return
		for v: Dictionary in t.vehicles():
			samples.all += 1
			if float(v.side) >= -float(v.half) and float(v.side) <= float(v.half):
				samples.right += 1
			var kmh := (v.vel as Vector2).length() * 3.6
			samples.speed += kmh
			if kmh > 45.0:
				samples.fast += 1)
	assert_gt(samples.all, 200)
	# PT-90: at least 90 % of the positions on the right half; 10 to 45 km/h.
	assert_gte(float(samples.right) / samples.all, 0.9, "%s" % samples)
	assert_eq(samples.fast, 0, "no vehicle is faster than 45 km/h")
	assert_gte(samples.speed / samples.all, 20.0, "the mean speed (km/h)")
	t.close()


func test_no_vehicle_leaves_the_road() -> void:
	# PT-90: no vehicle on a sidewalk. After a turn into a narrow street, a
	# vehicle went up to 1.4 m past the edge of the road.
	var t := _traffic(17.0 * 60.0)
	var counts := {"all": 0, "off": 0, "where": []}
	_run(t, _ba_cu(), 40.0, func(f: int) -> void:
		if f % 4 != 0:
			return
		for v: Dictionary in t.vehicles():
			var at: Vector3 = v.pos
			counts.all += 1
			var on: Vector2 = routes.road_point(Vector2(at.x, at.z))
			if on.distance_to(Vector2(at.x, at.z)) > 0.05:
				counts.off += 1
				if counts.where.size() < 5:
					counts.where.append("%s %.2f m off at (%.0f, %.0f)" % [v.name, on.distance_to(Vector2(at.x, at.z)), at.x, at.z]))
	assert_gt(counts.all, 1000)
	assert_eq(counts.off, 0, "%s" % [counts.where])
	t.close()


func test_no_two_vehicles_stay_nearer_than_half_a_meter() -> void:
	var t := _traffic(17.0 * 60.0)
	var near_since := {}
	var longest := [0.0]
	_run(t, _ba_cu(), 20.0, func(_f: int) -> void:
		var cars := t.vehicles()
		var now := {}
		for i in cars.size():
			for j in range(i + 1, cars.size()):
				var a: Vector3 = cars[i].pos
				var b: Vector3 = cars[j].pos
				if Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) < 0.5:
					var key := "%s-%s" % [cars[i].id, cars[j].id]
					now[key] = float(near_since.get(key, 0.0)) + DT
					longest[0] = maxf(longest[0], now[key])
		near_since.clear()
		near_since.merge(now))
	assert_lte(longest[0], 1.0, "PT-90: no two vehicles nearer than 0.5 m for more than 1 s")
	t.close()


func test_the_vehicles_far_from_me_go_and_new_ones_come_near_me() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := _ba_cu()
	t.update(eye, Vector3.FORWARD, DT)
	var before := {}
	for v: Dictionary in t.vehicles():
		before[v.id] = true
	# A move of 600 m (a play test flies the camera).
	var other := eye + Vector3(-600.0, 0.0, 0.0)
	var r := routes.samples_in(Vector2(other.x, other.z), 0.0, 200.0)
	if r.is_empty():
		other = eye + Vector3(0.0, 0.0, 600.0)
	t.update(other, Vector3.FORWARD, DT)
	for v: Dictionary in t.vehicles():
		assert_false(before.has(v.id), "a vehicle of the old place is not here")
		var at: Vector3 = v.pos
		assert_lte(Vector2(at.x, at.z).distance_to(Vector2(other.x, other.z)), Traffic.RADIUS + 1.0)
	t.close()


## A straight road of 600 m along +x, with exits at its ends: two-way (a
## lane each way, 2 m to the right of the middle, as routes.py makes it), or
## one-way (one lane along +x in the middle). "half" as in routes.json.
func _road(two_way := true, half := 2.0) -> TrafficRoutes:
	var record := {"nodes": [{"pos": [-300.0, 0.0], "exit": true}, {"pos": [300.0, 0.0], "exit": true}], "edges": []}
	for forward: bool in ([true, false] if two_way else [true]):
		var z := (half if forward else -half) if two_way else 0.0
		var xs := [-300.0, -100.0, 100.0, 300.0]
		if not forward:
			xs.reverse()
		var points := []
		for x: float in xs:
			points.append([x, 0.0, z])
		record.edges.append({"name": "A", "type": "secondary", "hem": false, "oneway": not two_way, "half": half,
				"from": 0 if forward else 1, "to": 1 if forward else 0, "points": points, "next": []})
	return TrafficRoutes.from_record(record)


func _busy_table() -> Dictionary:
	return {"levels": {"busy": {"secondary": 20.0}}, "hours": [{"from": 0, "before": 1440, "level": "busy"}],
			"mix": {"scooter_tay_ga_1": 1.0}, "speed_kmh": {"street": [25.0, 40.0], "hem": [10.0, 15.0]}}


func test_the_vehicles_go_around_me_and_one_sounds_its_horn() -> void:
	# D9: I stand in the lane of +x. The vehicles have room to pass at my
	# side: they go around me, and none touches me. A vehicle that has me in
	# its line cannot pass in it: it sounds its horn one time.
	var t := _traffic(600.0, "town", _road(), _busy_table())
	var me := Vector3(0.0, 0.0, 2.0)
	t.set_player(me, Vector3.ZERO, false)
	var horns := []
	t.honked.connect(func(at: Vector3) -> void: horns.append(at))
	var passed := {}
	var closest := [INF]
	_run(t, me, 60.0, func(_f: int) -> void:
		for v: Dictionary in t.vehicles():
			var at: Vector3 = v.pos
			var gap := Vector2(at.x, at.z).distance_to(Vector2(me.x, me.z))
			closest[0] = minf(closest[0], gap)
			if (v.vel as Vector2).x > 0.0 and at.x > 3.0 and absf(at.z - me.z) < 3.0:
				passed[v.id] = true)
	assert_gt(passed.size(), 5, "the vehicles of my lane pass me")
	assert_gte(closest[0], Traffic.PLAYER_RADIUS + Traffic.VEHICLE_RADIUS, "no vehicle touches me")
	assert_gte(horns.size(), 1, "a horn")
	t.close()


func test_each_vehicle_that_goes_around_me_in_its_lane_sounds_its_horn() -> void:
	# D9, PT-91: a two-way street 26 m wide (as Ba Cu). I stand in the middle
	# of the lane of +x, and the vehicles have room to go around me. Each
	# vehicle of my lane that goes around me sounds its horn one time, also
	# when I am not in its line. The vehicles of the other lane do not.
	var t := _traffic(600.0, "town", _road(true, 6.5), _busy_table())
	var me := Vector3(0.0, 0.0, 6.5)
	t.set_player(me, Vector3.ZERO, false)
	var horns := []
	t.honked.connect(func(at: Vector3) -> void: horns.append(at))
	var passed := {}
	_run(t, me, 40.0, func(_f: int) -> void:
		for v: Dictionary in t.vehicles():
			var at: Vector3 = v.pos
			if (v.vel as Vector2).x > 0.0 and at.x > 3.0 and at.x < 20.0 and at.z > 0.0:
				passed[v.id] = true)
	assert_gt(passed.size(), 3, "the vehicles of my lane go around me")
	var other_lane := horns.filter(func(at: Vector3) -> bool: return at.z < 0.0)
	assert_eq(other_lane.size(), 0, "no vehicle of the other lane sounds its horn")
	assert_gte(horns.size(), passed.size() - 1, "each vehicle of my lane that goes around me sounds its horn: %d horns, %d vehicles" % [
			horns.size(), passed.size()])
	assert_lte(horns.size(), passed.size() + 2, "one horn for each vehicle")
	t.close()


func test_a_vehicle_that_cannot_pass_stops_behind_me() -> void:
	# D9: a one-way hẻm 2 m wide. I stand in its middle: a vehicle has no room
	# at my side. It slows down, stops behind me, and sounds its horn one time.
	_stops_behind(false)


func test_a_vehicle_that_cannot_pass_stops_behind_my_scooter() -> void:
	# D9, PT-91: the same with me on the scooter along the hẻm. The box of the
	# vehicle (Traffic.BODY_SIZE) does not touch the capsule of my scooter.
	_stops_behind(true)


func _stops_behind(riding: bool) -> void:
	var t := _traffic(600.0, "town", _road(false, 1.0), _busy_table())
	var me := Vector3(0.0, 0.0, 0.0)
	t.set_player(me, Vector3.ZERO, riding)
	var horns := []
	t.honked.connect(func(at: Vector3) -> void: horns.append(at))
	var behind := {}
	var passed := {}
	# My body along the hẻm (+x): on foot the capsule of the player, on the
	# scooter the capsule along the scooter.
	var my_reach := Player.RIDE_LENGTH / 2.0 if riding else Player.RADIUS
	var my_side := Player.RIDE_RADIUS if riding else Player.RADIUS
	var least_gap := [INF]
	_run(t, me, 40.0, func(_f: int) -> void:
		for v: Dictionary in t.vehicles():
			var at: Vector3 = v.pos
			if absf(at.z - me.z) < Traffic.BODY_SIZE.x / 2.0 + my_side:
				least_gap[0] = minf(least_gap[0], absf(at.x - me.x) - Traffic.BODY_SIZE.z / 2.0 - my_reach)
			if at.x < -1.0:
				behind[v.id] = true
			elif at.x > 1.0 and behind.has(v.id):
				passed[v.id] = true)
	assert_gt(behind.size(), 3, "the vehicles come to me")
	assert_eq(passed.size(), 0, "no vehicle passes me")
	assert_gte(least_gap[0], 0.0, "no vehicle touches me: the least gap between its box and my body")
	var waiting := 0
	for v: Dictionary in t.vehicles():
		var at: Vector3 = v.pos
		if at.x < 0.0 and at.x > -30.0 and (v.vel as Vector2).length() < 0.5:
			waiting += 1
	assert_gt(waiting, 0, "a vehicle waits behind me")
	assert_between(horns.size(), 1, behind.size(), "each vehicle sounds its horn one time at most")
	t.close()


func test_the_vehicles_go_around_a_house_on_the_road() -> void:
	# Some lots of the data go into a road: a house from x = -20 to -10 covers
	# the right side of the lane of +x (z from 3 to 8). No vehicle goes into
	# it, and the vehicles of the lane still pass it.
	var t := _traffic(600.0, "town", _road(), _busy_table())
	var box := Rect2(-20.0, 3.0, 10.0, 5.0)
	t.keep_out = func(p: Vector2) -> Vector2:
		if not box.has_point(p):
			return p
		var to := [Vector2(p.x, box.position.y - 0.05), Vector2(box.position.x - 0.05, p.y), Vector2(box.end.x + 0.05, p.y)]
		to.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(p) < b.distance_to(p))
		return to[0]
	var inside := [0]
	var passed := {}
	_run(t, Vector3(-15.0, 0.0, 30.0), 40.0, func(_f: int) -> void:
		for v: Dictionary in t.vehicles():
			var at: Vector3 = v.pos
			if box.has_point(Vector2(at.x, at.z)):
				inside[0] += 1
			if at.x > -5.0 and at.x < 0.0 and (v.vel as Vector2).x > 0.0:
				passed[v.id] = true)
	assert_eq(inside[0], 0, "no vehicle in the house")
	assert_gt(passed.size(), 5, "the vehicles pass the house")
	t.close()


func test_a_vehicle_at_an_exit_goes() -> void:
	var t := _traffic(600.0, "town", _road(), _busy_table())
	var me := Vector3(0.0, 0.0, 30.0)
	_run(t, me, 40.0)
	for v: Dictionary in t.vehicles():
		var at: Vector3 = v.pos
		assert_between(at.x, -301.0, 301.0, "no vehicle past the end of the road")
	assert_gt(t.removed, 0, "vehicles went out at the exits")
	t.close()


func test_the_vehicles_near_me_have_bodies() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := _ba_cu()
	_run(t, eye, 1.0)
	var inside := 0
	var around := 0
	for v: Dictionary in t.vehicles():
		var at: Vector3 = v.pos
		var d := Vector2(at.x, at.z).distance_to(Vector2(eye.x, eye.z))
		inside += 1 if d < Traffic.BODY_RANGE - 2.0 else 0
		around += 1 if d < Traffic.BODY_RANGE + 2.0 else 0
	assert_gt(inside, 0)
	# The vehicles move in the frame: the count at 30 m can change by a few.
	assert_between(t.bodies(), mini(inside, Traffic.BODIES), mini(around, Traffic.BODIES),
			"D9: each vehicle within 30 m has a solid body")
	t.close()


## PT-94 (D11): a vehicle past the solid bodies (BODY_RANGE) and behind the
## eye is not in the view (I cannot see it, nor its shadow). Each other vehicle
## is in the view, and each vehicle has its place (vehicles()) for the play
## tests and the sounds.
func test_the_view_has_no_far_vehicle_behind_the_eye() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(routes, Content.traffic, {"seed": 7}))
	t.minute = 17.0 * 60.0
	t.preset = "high"
	var eye := _ba_cu() + Vector3(0.0, 1.6, 0.0)
	var forward := Vector3(1.0, 0.0, 0.0)
	assert_true(await wait_until(func() -> bool:
		t.update(eye, forward, DT)
		return t.view.built and t.vehicles().size() >= 30, 30.0), "the view and the vehicles")
	var checked := 0
	for f in 30:
		t.update(eye, forward, DT)
		var expected := 0
		var behind := 0
		for v: Dictionary in t.vehicles():
			var at: Vector3 = v.pos
			var to := Vector2(at.x - eye.x, at.z - eye.z)
			if eye.distance_to(at) > Traffic.BODY_RANGE and to.dot(Vector2(forward.x, forward.z)) < -Traffic.BEHIND_M:
				behind += 1
			elif eye.distance_to(at) <= TrafficView.CARD_END:
				expected += 1
		var counts := t.view.counts()
		assert_gt(behind, 0, "frame %d: some vehicles are far behind me" % f)
		# A vehicle that came in this frame shows from the next one.
		assert_between(int(counts.meshes) + int(counts.cards), expected - Traffic.SPAWN_EACH_FRAME, expected,
				"frame %d: the vehicles in the view" % f)
		checked += 1
	assert_eq(checked, 30)
	t.close()


## D11 (the web build steps the boids on the main thread): the path of the
## rule follow of a vehicle is only the part of its lanes near it, FOLLOW_M
## of its lanes (and the corner of a junction): the rule looks for the nearest point on each part of its path
## at each step. The vehicles stay on their lanes (the tests above).
func test_the_path_of_a_vehicle_is_the_part_of_its_lanes_near_it() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := _ba_cu()
	# A lambda takes the local numbers by value: the counts are in a Dictionary.
	var seen := {"longest": 0.0, "far": 0.0, "paths": 0}
	_run(t, eye, 20.0, func(_f: int) -> void:
		t.sim.finish()
		for id: Variant in t._cars:
			var b: BoidsBoid = t.sim.boid(id)
			for rule: Dictionary in b.rules:
				if rule.base != &"follow":
					continue
				var path: Array = rule.opts.path
				var length := 0.0
				for i in path.size() - 1:
					length += (path[i] as Vector2).distance_to(path[i + 1])
				seen.longest = maxf(seen.longest, length)
				# The vehicle is near its path: on it or behind its first point.
				seen.far = maxf(seen.far, b.pos.distance_to(path[0]) - length)
				seen.paths += 1)
	assert_gt(seen.paths, 0)
	# At a junction the two lanes meet at their corner (TrafficRoutes.join()).
	assert_lte(seen.longest, Traffic.FOLLOW_M + TrafficRoutes.CORNER_M, "the longest path of follow: %.1f m" % seen.longest)
	assert_lte(seen.far, 0.0, "no vehicle is past the end of its path: %.1f m" % seen.far)
	t.close()
