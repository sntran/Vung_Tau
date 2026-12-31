extends GutTest
## Tests for the traffic of the first streets (plan 0032, D4, D5, D9, R7):
## Traffic moves the vehicles of data/traffic.json on the lanes of
## data/geo/build/routes.json with TownSim (the port of boids).

const DT := 1.0 / 30.0
## The seeds of test_two_riders_do_not_stay_in_one_place().
const SEEDS_OF_PAIRS := [1, 2, 3, 4]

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


func _traffic(minute: float, level := "town", r: TrafficRoutes = null, table: Dictionary = {}, seed_value := 7) -> Traffic:
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(r if r != null else routes, table if not table.is_empty() else Content.traffic, {"seed": seed_value, "view": false}))
	t.minute = minute
	t.level = level
	t.preset = "low"
	return t


func _run(t: Traffic, eye: Vector3, seconds: float, each: Callable = Callable()) -> void:
	var frames := int(seconds / DT)
	for f in frames:
		t.update(eye, Vector3.FORWARD, DT)
		if each.is_valid():
			# The thread of the simulation and a test use the same cells of the lanes.
			t.sim.finish()
			each.call(f)


## PT-91 against the stream, 2026-12-30: with less than 1 m between my scooter and the curb, the simulation has a scooter that comes past
## me 0.7 m on the sidewalk. It showed at the edge of the road, 0.05 m in my scooter.
func test_a_scooter_near_me_shows_where_the_simulation_has_it() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := _ba_cu()
	_run(t, eye, 2.0)
	t.sim.finish()
	t._show(eye)
	var k_there := 0
	while t._there[k_there].wide != null:
		k_there += 1
	var v := t._there[k_there]
	var i := t._there_at[k_there]
	# 0.7 m past the right edge of its road.
	var d := routes.tangent_at(v.edge, v.s)
	var out := Vector2(-d.y, d.x)
	var off := Vector2(t._values[i], t._values[i + 1])
	while off.distance_to(routes.road_point(off)) < 0.7:
		off += out * 0.05
	for k in [0, 4]:
		t._values[i + k] = off.x
		t._values[i + k + 1] = off.y
	v.slid = true
	v.curb = false
	v.near_wide = false
	t.keep_out = Callable()
	t._player = Vector3(off.x, 0.0, off.y) - Vector3(out.x, 0.0, out.y) * 1.4
	t._show(eye)
	assert_lt(Vector2(v.render.x, v.render.z).distance_to(off), 0.01, "near me it shows at its place")
	t._player = Vector3.INF
	t._show(eye)
	assert_gt(Vector2(v.render.x, v.render.z).distance_to(off), 0.6, "far from me it shows on the road")
	t.close()


## PT-94, 2026-12-29: _show() takes the vehicles that _upkeep() found. One can go out between the two.
func test_a_vehicle_that_went_out_in_this_frame_does_not_show() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := _ba_cu()
	_run(t, eye, 2.0)
	t.sim.finish()
	t._show(eye)
	var shown := t._list.size()
	assert_gt(shown, 10)
	var gone: Traffic._Vehicle = t._there[0]
	t._remove(gone)
	t._show(eye)
	assert_eq(t._list.size(), shown - 1, "one vehicle less")
	assert_false(t._list.has(gone.shown), "not the one that went")
	t._clear()
	t._show(eye)
	assert_eq(t._list.size(), t._still.size(), "after _clear(), only the vehicles that stand still")
	t.close()
	t.queue_free()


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


## PT-92 (CI of plan 0033, 2026-12-14): a vehicle of Lê Lợi went through the
## junction of Ba Cu 6 m to the left of its lane, on the asphalt of Ba Cu.
## Then its lane was the lane of Lê Lợi from the node 20 m past the junction,
## and the north curb of Ba Cu held it: the point that it follows was across
## the corner of the block between the two roads. It stood 19.1 s at
## (11.4, -480.7). In my probe it stood at (9.4, -479.4) and (9.2, -479.3)
## after it came to the curb at (16.7, -484.0). Alone at each of these places
## with no speed, the vehicle goes along the curb to its lane, and does not
## stand (slower than 0.5 m/s, as PT-92 counts) for more than 3 s. Report
## 0035, D-0035-05: with the 12 m of Ba Cu, its curb is 7 m nearer to the
## middle, and the vehicle from the second place stood 4.7 s at
## (17.48, -492.75): there its lane was straight across the curb, 0.7 m
## before the corner of Lê Lợi.
func test_a_vehicle_that_a_curb_holds_off_its_lane_goes_to_its_lane() -> void:
	var lane := -1
	for e in routes.edges.size():
		if routes.name_of(e) == "Lê Lợi" and routes.point_at(e, 0.0).distance_to(Vector2(21.26, -483.37)) < 1.0 \
				and routes.tangent_at(e, 0.0).y > 0.9:
			lane = e
	assert_gt(lane, -1, "the lane of Lê Lợi from the node 20 m past the junction of Ba Cu")
	var empty := {"levels": {"none": {}}, "hours": [{"from": 0, "before": 1440, "level": "none"}],
			"mix": {"scooter_tay_ga_1": 1.0}, "speed_kmh": {"street": [25.0, 40.0], "hem": [10.0, 15.0]}}
	for place: Vector2 in [Vector2(11.4, -480.7), Vector2(9.2, -479.3), Vector2(16.65, -483.97),
			Vector2(17.48, -492.75)]:
		var t := _traffic(600.0, "town", routes, empty)
		var eye := Vector3(place.x, 0.0, place.y)
		t.update(eye, Vector3.FORWARD, DT)
		assert_true(t._add(lane, routes.along(lane, place), false), "a vehicle on the lane")
		t.sim.finish()
		var id: int = t._cars.keys()[0]
		var v = t._cars[id]
		v.spread = 0.6
		t.sim.update(id, {"pos": place, "vel": Vector2.ZERO, "rules": t._rules(v)})
		var stand := {"now": 0.0, "most": 0.0, "at": place}
		_run(t, eye, 12.0, func(_f: int) -> void:
			for d: Dictionary in t.vehicles():
				if (d.vel as Vector2).length() < 0.5:
					stand.now += DT
					if stand.now > stand.most:
						stand.most = stand.now
						stand.at = Vector2((d.pos as Vector3).x, (d.pos as Vector3).z)
				else:
					stand.now = 0.0)
		assert_lte(float(stand.most), 3.0, "from %s: the vehicle stands %.1f s at %s" % [place, stand.most, stand.at])
		t.close()


## PT-92 (my probe of 2026-12-27): I stand on the sidewalk at the corner of Lê Lợi and Ba Cu, 5 m from a scooter that went past its
## turn into Lê Lợi. The curb held it there for 26 s, because the rule of the curb was off near me. The scooter goes along the curb
## away from me.
func test_the_curb_does_not_hold_a_vehicle_near_me() -> void:
	var lane := -1
	for e in routes.edges.size():
		if routes.name_of(e) == "Lê Lợi" and routes.point_at(e, 9.1).distance_to(Vector2(23.98, -512.7)) < 0.5 and routes.tangent_at(e, 9.1).y < -0.9:
			lane = e
	assert_gt(lane, -1, "the lane of Lê Lợi from the junction of Ba Cu")
	var empty := {"levels": {"none": {}}, "hours": [{"from": 0, "before": 1440, "level": "none"}],
			"mix": {"scooter_tay_ga_1": 1.0}, "speed_kmh": {"street": [25.341, 25.341], "hem": [10.0, 15.0]}}
	for dt: float in [DT, 0.267]:
		var t := _traffic(1020.0, "town", routes, empty)
		var eye := Vector3(29.82, 4.7, -518.93)
		var place := Vector2(29.7086, -514.2905)
		t.update(eye, Vector3.FORWARD, dt)
		assert_true(t._add(lane, 0.0, false), "a vehicle on the lane")
		t.sim.finish()
		var id: int = t._cars.keys()[0]
		var v = t._cars[id]
		v.h_now = Vector2(0.84, -0.54).normalized()
		v.spread = -0.3458
		v.brake = true
		v.s = 0.0
		# Almost no speed, away from its lane: the rule cruise pushes it that way.
		t.sim.update(id, {"pos": place, "vel": v.h_now * 0.01, "rules": t._rules(v)})
		v.s = 9.8
		var time := 0.0
		while time < 12.0 and t._cars.has(id) and (time < 1.0 or absf(routes.side_at(lane, v.at, routes.along(lane, v.at))) > routes.half_of(lane)):
			t.set_player(eye - Vector3(0, 1.6, 0), Vector3.ZERO, false)
			t.update(eye, Vector3.FORWARD, dt)
			t.sim.finish()
			time += dt
		assert_lt(time, 3.0, "steps of %.2f s: it is on its lane after %.1f s, at %s" % [dt, time, v.at])
		t.close()


func test_a_vehicle_far_from_its_lane_takes_the_lane_where_it_is() -> void:
	# PT-99, CI run 51802021720: at the junction of Lê Hồng Phong and 2 Tháng 9 a scooter came 23 m away from its lane. I stood
	# on my scooter 2.4 m behind it, between it and its lane, and it stood there for ever.
	var lane := -1
	for e in routes.edges.size():
		if routes.name_of(e).to_lower() == "2 tháng 9" and routes.point_at(e, 0.0).distance_to(Vector2(1383.0, -1084.0)) < 2.0 \
				and routes.tangent_at(e, 0.0).y < -0.5:
			lane = e
	assert_gt(lane, -1, "the lane of 2 Tháng 9 from the junction")
	var empty := {"levels": {"none": {}}, "hours": [{"from": 0, "before": 1440, "level": "none"}],
			"mix": {"scooter_tay_ga_1": 1.0}, "speed_kmh": {"street": [25.0, 40.0], "hem": [10.0, 15.0]}}
	var t := _traffic(570.0, "town", routes, empty)
	var me := Vector3(1401.1, 7.0, -1073.9)
	var forward := Vector3(0.82, 0.0, 0.57)
	t.set_player(me, Vector3.ZERO, true, forward)
	t.update(me, forward, DT)
	assert_true(t._add(lane, 2.4, false), "a vehicle on the lane")
	t.sim.finish()
	var id: int = t._cars.keys()[0]
	var v = t._cars[id]
	var place := Vector2(1403.4, -1073.0)
	v.h_now = Vector2(0.94, 0.33).normalized()
	t.sim.update(id, {"pos": place, "vel": Vector2.ZERO, "rules": t._rules(v)})
	for f in int(10.0 / DT):
		t.set_player(me, Vector3.ZERO, true, forward)
		t.update(me, forward, DT)
	t.sim.finish()
	var gone := not t._cars.has(id)
	var far: float = INF if gone else (t._cars[id].at as Vector2).distance_to(place)
	assert_gt(far, 15.0, "after 10 s the vehicle is %.1f m from the place where it stood" % far)
	t.close()


func test_a_vehicle_on_the_wrong_side_of_a_median_takes_the_lane_there() -> void:
	# PT-99 (my probe, 2026-12-28): a scooter that turned round came from 2 Tháng 9 to the right carriageway of Đường 3 Tháng 2, but
	# on the road of the left one, 6.5 m from its lane. The median held it, and it crept along there at 0.7 m/s for more than 100 m.
	# I waited behind it.
	var place := Vector2(2572.4, -1660.0)
	var lane := -1
	for e in routes.lanes_near(place):
		if routes.name_of(e) == "Đường 3 Tháng 2" and routes.point_at(e, 0.0).distance_to(Vector2(2568.5, -1637.3)) < 1.0:
			lane = e
	assert_gt(lane, -1, "the lane of the right carriageway")
	var empty := {"levels": {"none": {}}, "hours": [{"from": 0, "before": 1440, "level": "none"}],
			"mix": {"scooter_tay_ga_1": 1.0}, "speed_kmh": {"street": [25.0, 40.0], "hem": [10.0, 15.0]}}
	var t := _traffic(570.0, "town", routes, empty)
	var way := Vector2(0.4484, -0.8938)
	# In a dictionary: a function of its own keeps a copy of a vector.
	var my := {"at": place - way * 4.75}
	var riding := func() -> void:
		var vel := Vector2.ZERO if t._cars.is_empty() else way * clampf(((t._cars.values()[0].at as Vector2) - (my.at as Vector2)).dot(way) - 4.75, 0.0, 10.0)
		my.at += vel * DT
		var me := Vector3(my.at.x, 20.0, my.at.y)
		t.set_player(me, Vector3(vel.x, 0.0, vel.y), true, Vector3(way.x, 0.0, way.y))
		t.update(me, Vector3(way.x, 0.0, way.y), DT)
	riding.call()
	assert_true(t._add(lane, 62.0, false), "a vehicle on the lane")
	t.sim.finish()
	var id: int = t._cars.keys()[0]
	var v = t._cars[id]
	v.s = 22.0
	v.h_now = way.rotated(deg_to_rad(24.0))
	v.turned = true
	v.turns_back = true
	v.speed = t._speed_of(v)
	v.limit = t._max_speed(v)
	t.sim.update(id, {"max_speed": v.limit})
	t.sim.update(id, {"pos": place, "vel": v.h_now, "rules": t._rules(v)})
	for f in int(10.0 / DT):
		riding.call()
	t.sim.finish()
	var far: float = INF if not t._cars.has(id) else (t._cars[id].at as Vector2).distance_to(place)
	gut.p("the scooter went %.1f m in 10 s" % far)
	assert_gt(far, 30.0, "the scooter goes on: %.1f m in 10 s" % far)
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


func test_the_vehicles_that_go_around_me_in_their_lane_sound_their_horns() -> void:
	# D9, PT-91: a two-way street 26 m wide (as Ba Cu before D-0035-05). I stand in the middle
	# of the lane of +x, and the vehicles have room to go around me. The
	# vehicles of my lane that go around me sound their horns, also when I am
	# not in their line, each at most one time; the vehicles of the other lane
	# do not. Q7 (2026-12-10): at most one horn in 3 s, thus not each vehicle
	# (test_the_horns_near_me_come_at_least_3_s_apart()).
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
	assert_gte(horns.size(), 4, "the vehicles of my lane that go around me sound their horns, at least one in 10 s: %d horns in 40 s, %d vehicles" % [
			horns.size(), passed.size()])
	assert_lte(horns.size(), passed.size() + 2, "one horn for each vehicle")
	t.close()


## Report 0035, D-0035-05 (PT-90): in the alleys, the walls of the houses are at
## the edge of the road. In a turn of Hẻm 114 Lý Thường Kiệt, the middle of a
## vehicle was on the road, and its body was 0.2 m in the box of a house.
func test_the_body_of_a_vehicle_stays_on_the_road_in_an_alley() -> void:
	var t := _traffic(17.0 * 60.0)
	t.preset = "high"
	# [the positions, the boxes more than 0.15 m off the road, where they are]
	var c := [0, 0, []]
	_run(t, Vector3(280.0, 1.6, -835.0), 60.0, func(f: int) -> void:
		if f % 6 != 0:
			return
		for v: Dictionary in t.vehicles():
			c[0] += 1
			var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
			var off := 0.0
			for corner: Vector2 in Traffic.body_corners(at, v.heading):
				off = maxf(off, routes.road_point(corner).distance_to(corner))
			if off > 0.15:
				c[1] += 1
				c[2].append("%.2f m: %s at %s" % [off, v.name, at]))
	# In a turn, the box can go over the corner of a block (Traffic.TURN_LEAST).
	# On the old rules 502 of 26 997, 315 of them on their own lane; now 24, 1 on its lane.
	assert_lt(float(c[1]) / c[0], 0.004, "%d of %d boxes are off the road: %s" % [c[1], c[0], c[2].slice(0, 6)])
	t.close()


## Plan 0036, R11 (PT-90, CI run 51568192921): at the corner of Bà Triệu and Hẻm 87
## Ba Cu, the houses stand 0.25 m from the asphalt. With no rule for the houses, a box
## went 0.35 m into one of them. Twelve times the vehicles of the alleys at 17:00.
func test_a_vehicle_that_turns_does_not_go_into_the_house_at_the_corner() -> void:
	var table: Dictionary = Content.traffic.duplicate(true)
	for level: String in table.levels:
		table.levels[level].alley = 25.0
	var t := _traffic(17.0 * 60.0, "town", null, table, 17)
	t.preset = "high"
	var eye := Vector3(496.0, 1.6, -916.0)
	var c := {"near": 0, "deep": 0.0, "where": ""}
	_run(t, eye, 80.0, func(f: int) -> void:
		if f % 3 != 0:
			return
		for v: Dictionary in t.vehicles():
			var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
			var side := Vector2(-v.heading.y, v.heading.x)
			for p in routes.corners_near(at):
				c.near += 1
				var deep := minf(Traffic.BODY_SIZE.x / 2.0 - absf((p - at).dot(side)), Traffic.BODY_SIZE.z / 2.0 - absf((p - at).dot(v.heading)))
				if deep > c.deep:
					c.deep = deep
					c.where = "%s at %s along %s" % [v.name, at, v.heading])
	gut.p("%d points of walls near a vehicle, the deepest %.2f m %s" % [c.near, c.deep, c.where])
	assert_gt(c.near, 1000, "vehicles turn at the houses")
	assert_lt(c.deep, 0.1, "no box goes into a house: %s" % c.where)
	t.close()


## PT-91 (CI run 51885200583): I ride past the corner of Lê Văn Tám on Ba Cu. A vehicle that gives way to me there went
## 0.28 m into the house at the corner. The rides stop there, as I do, and the frames are not even.
func test_a_vehicle_that_gives_way_to_me_does_not_go_into_the_house_at_the_corner() -> void:
	var table: Dictionary = Content.traffic.duplicate(true)
	for level: String in table.levels:
		table.levels[level].alley = 8.0
	var from := Vector2(180.0, -600.3)
	var forward := (Vector2(288.0, -670.5) - from).normalized()
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var c := {"near": 0, "deep": 0.0, "where": ""}
	for seed_value: int in [12, 14]:
		var t := _traffic(17.0 * 60.0, "town", null, table, seed_value)
		for ride in 10:
			var here := 0.0
			var stop := 0.0
			while here < 80.0:
				var dt := 0.25 * random.randf_range(0.7, 1.4)
				var speed := 25.0 / 3.6
				if ride % 2 == 0 and here > 41.0 and stop < 20.0:
					speed = 0.0
					stop += dt
				here += speed * dt
				var me := from + forward * here
				var f := Vector3(forward.x, 0.0, forward.y)
				t.set_player(Vector3(me.x, 8.0, me.y), f * speed, true, f)
				t.update(Vector3(me.x, 9.6, me.y), f, dt)
				for v: Dictionary in t.vehicles():
					var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
					var side := Vector2(-v.heading.y, v.heading.x)
					for p in routes.corners_near(at):
						c.near += 1
						var deep := minf(Traffic.BODY_SIZE.x / 2.0 - absf((p - at).dot(side)), Traffic.BODY_SIZE.z / 2.0 - absf((p - at).dot(v.heading)))
						if deep > c.deep:
							c.deep = deep
							c.where = "%s at %s along %s, me at %s" % [v.name, at, v.heading, me]
		t.close()
	gut.p("%d points of walls near a vehicle, the deepest %.2f m %s" % [c.near, c.deep, c.where])
	assert_gt(c.near, 1000, "vehicles go past the houses")
	assert_eq(c.deep, 0.0, "no box goes into a house: %s" % c.where)


## Report 0035, D-0035-05 (PT-90, D-0032-04): on the 12 m of Ba Cu I see the
## street to 250 m, and reach() is 180 m there. A vehicle came 168 m from my eye
## and went 195 m from it, in my view.
func test_no_vehicle_comes_or_goes_where_I_see_it() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := Vector3(318.4, 1.6, -686.3)
	var look := Vector3(-0.862, 0.0, 0.507) * -1.0
	# I see the street: a band of 9 m to each side of my line.
	var band := func(at: Vector3) -> bool:
		var rel := Vector2(at.x - eye.x, at.z - eye.z)
		return rel.dot(Vector2(look.x, look.z)) > 0.0 and absf(rel.cross(Vector2(look.x, look.z))) < 9.0
	t.sees = func(_from: Vector3, at: Vector3) -> bool: return band.call(at)
	var last := {}
	var wrong: Array[String] = []
	var came := 0
	var far := 0.0
	for f in int(90.0 / DT):
		t.update(eye, look, DT)
		var now := {}
		for v: Dictionary in t.vehicles():
			now[v.id] = v.pos
			if band.call(v.pos):
				far = maxf(far, eye.distance_to(v.pos))
		if f > 0:
			for id: int in now:
				if not last.has(id):
					came += 1
					if band.call(now[id]) and eye.distance_to(now[id]) < TrafficView.CARD_END:
						wrong.append("%d came at %.0f m" % [id, eye.distance_to(now[id])])
			for id: int in last:
				if not now.has(id) and band.call(last[id]) and eye.distance_to(last[id]) < TrafficView.CARD_END - 1.0:
					wrong.append("%d went at %.0f m" % [id, eye.distance_to(last[id])])
		last = now
	assert_eq(wrong.size(), 0, "%d vehicles came or went in my view: %s" % [wrong.size(), wrong.slice(0, 8)])
	assert_gt(came, 30, "vehicles come")
	assert_lt(t.reach(), TrafficView.CARD_END - 30.0, "the vehicles of the hour are nearer than the end of the cards")
	assert_gt(far, t.reach() + 15.0, "I see vehicles past reach()")
	t.close()


## PT-94, D-0035-07: the count of the vehicles past reach() changes each few
## seconds. The circle came again from all its samples each time, and my eye
## looked at all these vehicles in one frame: 1.55 ms of a frame, and 1.12 ms
## before. The work of a frame stays small, and reach() is the same.
func test_the_vehicles_past_the_circle_do_not_make_it_again() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := Vector3(318.4, 1.6, -686.3)
	var look := Vector3(0.862, 0.0, -0.507)
	var looks := [0]
	t.sees = func(_from: Vector3, at: Vector3) -> bool:
		looks[0] += 1
		var rel := Vector2(at.x - eye.x, at.z - eye.z)
		return rel.dot(Vector2(look.x, look.z)) > 0.0 and absf(rel.cross(Vector2(look.x, look.z))) < 9.0
	var center := Vector2(eye.x, eye.z)
	var most := 0
	for f in int(30.0 / DT):
		t.update(eye, look, DT)
		if f % 60 == 59:
			# The time of the last look at each vehicle is over.
			t.clock += Traffic.SIGHT_S
			looks[0] = 0
			t._upkeep(eye, Vector2(look.x, look.z), 0.0)
			most = maxi(most, looks[0])
	assert_gt(most, 0, "my eye looks at the vehicles past reach()")
	assert_lte(most, 3 * Traffic.SIGHT_LOOKS, "the lines of sight in one frame")
	var again := 0
	for past: float in [0.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 14.0, 16.0]:
		var ring := t._ring
		var before := t.reach()
		t._past = past
		t._refresh_ring(center)
		var short := [t.reach(), t._target, t._ring.size()]
		if not is_same(ring, t._ring):
			again += 1
			assert_ne(t.reach(), before, "with %.0f vehicles, the circle comes again only for a new reach()" % past)
		t._ring_center = Vector2.INF
		t._refresh_ring(center)
		assert_eq(short, [t.reach(), t._target, t._ring.size()], "with %.0f vehicles past reach(), as from the start" % past)
	assert_lt(again, 7, "the times that the circle came again")
	t.close()


func test_the_horns_near_me_come_at_least_3_s_apart() -> void:
	# Plan 0032, Q7 (my answer of 2026-12-10; report 0032, D-0032-07): at most
	# one horn in 3 s within 40 m of me. In the middle of a junction 66 horns
	# sounded in 60 s: each vehicle that had me in its way sounded its horn. I
	# stand in the middle of the lane of +x on a street as wide as Ba Cu, and
	# each vehicle of my lane that goes around me has me in its way.
	var t := _traffic(600.0, "town", _road(true, 6.5), _busy_table())
	var me := Vector3(0.0, 0.0, 6.5)
	t.set_player(me, Vector3.ZERO, false)
	var times: Array[float] = []
	t.honked.connect(func(at: Vector3) -> void:
		if Vector2(at.x, at.z).distance_to(Vector2(me.x, me.z)) <= Traffic.HORN_NEAR:
			times.append(t.clock))
	_run(t, me, 60.0)
	var least := INF
	for i in range(1, times.size()):
		least = minf(least, times[i] - times[i - 1])
	gut.p("%d horns within 40 m in 60 s; the least time between two: %.2f s" % [times.size(), least])
	assert_gte(times.size(), 3, "the vehicles sound their horns: %d in 60 s" % times.size())
	assert_gte(least, Traffic.HORN_GAP, "at most one horn in 3 s within 40 m of me: the least time between two %.2f s" % least)
	t.close()


func test_a_vehicle_that_cannot_pass_stops_behind_me() -> void:
	# D9: a one-way hẻm 2 m wide. I stand in its middle: a vehicle has no room
	# at my side. It slows down, stops behind me, and sounds its horn one time.
	_stops_behind(false)


func test_a_vehicle_that_cannot_pass_stops_behind_my_scooter() -> void:
	# D9, PT-91: the same with me on the scooter along the hẻm. The box of the
	# vehicle (Traffic.BODY_SIZE) does not touch the capsule of my scooter.
	_stops_behind(true)


## Plan 0036 (R11): I stand on my scooter in the middle of an alley 3.5 m wide with
## two lanes. A vehicle that comes toward me has no room in its half: it stopped in
## front of me and stood there until I went away. When I waited for it, we stood for
## ever (15 to 25 rides in 100 through the hẻm of PT-99). Now it turns around after
## Traffic.BACK_S and goes away on the other lane, and it does not touch me.
## CI run 51568192921: a vehicle that turned around waited for the others in the line,
## and turned again (16.3 s). With me nearer to the side, a vehicle that stood beside me
## did not turn at all: its box had no room, and its speed was zero (16 s).
func test_in_an_alley_with_no_room_a_vehicle_that_waits_for_me_turns_around() -> void:
	_turns_around(7, -0.1)
	_turns_around(3, -0.5)


func _turns_around(seed_value: int, side: float) -> void:
	var record := {"nodes": [{"pos": [-300.0, 0.0], "exit": true}, {"pos": [300.0, 0.0], "exit": true}], "edges": []}
	for forward: bool in [true, false]:
		var z := 0.875 if forward else -0.875
		record.edges.append({"name": "Hẻm", "type": "alley", "hem": true, "oneway": false, "half": 0.875, "from": 0 if forward else 1,
				"to": 1 if forward else 0, "points": [[-300.0, 0.0, z], [300.0, 0.0, z]] if forward else [[300.0, 0.0, z], [-300.0, 0.0, z]], "next": []})
	var lanes := TrafficRoutes.from_record(record)
	assert_eq(lanes.back_of(0), 1, "the other lane of the alley")
	var table := _busy_table()
	table.levels.busy = {"alley": 20.0}
	var t := _traffic(600.0, "town", lanes, table, seed_value)
	var me := Vector3(0.0, 0.0, side)
	t.set_player(me, Vector3.ZERO, true, Vector3.RIGHT)
	# The vehicle -> how long it stands in front of me (s), the lane where I saw it first.
	var stands := {}
	var first := {}
	var c := {"most": 0.0, "back": 0, "gap": INF, "turn": 0.0}
	var heading := {}
	_run(t, me, 60.0, func(_f: int) -> void:
		for v: Dictionary in t.vehicles():
			var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
			if heading.has(v.id) and t._cars[v.id].turns_back:
				c.turn = maxf(c.turn, absf((heading[v.id] as Vector2).angle_to(v.heading)))
			heading[v.id] = v.heading
			if at.length() > Traffic.BACK_M:
				stands.erase(v.id)
				continue
			for k in range(-2, 3):
				c.gap = minf(c.gap, _box_gap(Vector2(me.x + 0.3 * k, me.z), at, v.heading))
			if not first.has(v.id):
				first[v.id] = v.edge
			elif first[v.id] != v.edge:
				first[v.id] = v.edge
				c.back += 1
			stands[v.id] = float(stands.get(v.id, 0.0)) + DT if (v.vel as Vector2).length() < 0.3 else 0.0
			c.most = maxf(c.most, stands[v.id]))
	assert_gt(c.back, 2, "vehicles turn around in front of me")
	assert_lt(c.most, Traffic.BACK_S * 3.0, "no vehicle stands in front of me for ever")
	assert_gte(c.gap, 0.0, "no vehicle touches me")
	assert_between(rad_to_deg(c.turn), 1.0, 15.0, "a vehicle turns around, it does not jump to its new direction")
	t.close()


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
## PT-94 (D11): a vehicle past BODY_RANGE and out of SHOW_HALF_DEG to each
## side of the eye is not in the view. The camera sees at most 45 degrees to
## each side (the Settings app: 90 degrees at most), and its shadow is not in
## the view either.
func test_the_view_has_no_far_vehicle_out_of_the_sight_of_the_eye() -> void:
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
	var sides := 0
	for f in 30:
		t.update(eye, forward, DT)
		var expected := 0
		var behind := 0
		var side := 0
		var cos_half := cos(deg_to_rad(Traffic.SHOW_HALF_DEG))
		for v: Dictionary in t.vehicles():
			var at: Vector3 = v.pos
			var to := Vector2(at.x - eye.x, at.z - eye.z)
			var ahead := to.dot(Vector2(forward.x, forward.z))
			# A long vehicle (plan 0037, R12) is in the view when a part of it is.
			if eye.distance_to(at) > Traffic.BODY_RANGE and ahead < cos_half * to.length() - float(v.size.z) / 2.0:
				behind += 1 if ahead < 0.0 else 0
				side += 1 if ahead >= 0.0 else 0
			elif eye.distance_to(at) <= TrafficView.CARD_END:
				expected += 1
		var counts := t.view.counts()
		assert_gt(behind, 0, "frame %d: some vehicles are far behind me" % f)
		sides += side
		# A vehicle that came in this frame shows from the next one.
		assert_between(int(counts.meshes) + int(counts.cards), expected - Traffic.SPAWN_EACH_FRAME, expected,
				"frame %d: the vehicles in the view" % f)
		checked += 1
	assert_eq(checked, 30)
	assert_gt(sides, 0, "some vehicles are far at my sides")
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
				# The rule dodge of the traffic is a function (Traffic._dodge()).
				if not (rule.base is StringName and rule.base == &"follow"):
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
	# At a junction the two lanes meet at their corner (TrafficRoutes.join()):
	# at most CORNER_M past the end of the lane, and CORNER_M before the start
	# of the next lane (a sharp turn from Lê Lai into Ba Cu adds 17 m).
	assert_lte(seen.longest, Traffic.FOLLOW_M + 2.0 * TrafficRoutes.CORNER_M, "the longest path of follow: %.1f m" % seen.longest)
	assert_lte(seen.far, 0.0, "no vehicle is past the end of its path: %.1f m" % seen.far)
	t.close()


## CI of 0032, PT-90: when the demand is more than the most (D4), the vehicles
## stay near me at the density of the hour, and do not spread thin over all
## the lanes in RADIUS. A road of 600 m with 60 vehicles each minute in each
## lane: about 110 vehicles in 250 m, and 60 on Low.
func test_with_more_demand_than_the_most_the_vehicles_near_me_have_the_density_of_the_hour() -> void:
	var table := _busy_table()
	table.levels.busy.secondary = 60.0
	var t := _traffic(600.0, "town", _road(), table)
	var me := Vector3(0.0, 0.0, 8.0)
	t.set_player(me, Vector3.ZERO, false)
	var eye := me + Vector3(0.0, 1.6, 0.0)
	var speeds := TrafficTable.speed_range(table, false)
	var per_m := 60.0 / 60.0 / ((speeds.x + speeds.y) / 2.0)
	assert_gt(t.demand(eye), float(Traffic.MOST.low) * 1.5, "the demand is more than the most")
	for f in int(60.0 / 0.2):
		t.update(eye, Vector3.RIGHT, 0.2)
	var near_sum := 0.0
	var samples := 0
	var farthest := 0.0
	for f in int(60.0 / 0.2):
		t.update(eye, Vector3.RIGHT, 0.2)
		samples += 1
		for v: Dictionary in t.vehicles():
			var d := Vector2(v.pos.x, v.pos.z).distance_to(Vector2(eye.x, eye.z))
			farthest = maxf(farthest, d)
			near_sum += 1.0 if d < 100.0 else 0.0
	var near := near_sum / samples
	# The two lanes within 100 m: 2 x 200 m of road.
	var hour := per_m * 2.0 * 200.0
	assert_gt(near, 0.8 * hour, "the vehicles within 100 m: %.1f on average, the density of the hour %.1f (the farthest %.0f m)" % [
			near, hour, farthest])
	assert_between(t.reach(), Traffic.REACH_MIN, Traffic.RADIUS - Traffic.REACH_STEP, "the circle of the vehicles is smaller")
	assert_lte(farthest, t.reach() + Traffic.LEAVE - Traffic.RADIUS + 1.0, "no vehicle is farther")
	t.close()


## CI of 0032, PT-90: on Low at 17:00 the lanes of Ba Cu at the spot of PT-90
## have the vehicles of the hour (D7: the vehicles each minute in each lane).
## A new vehicle cannot come near me (D4), so it comes where its lane comes
## into the circle of the traffic, and drives to me.
func test_the_lanes_of_ba_cu_near_me_have_the_vehicles_of_the_hour() -> void:
	var t := _traffic(17.0 * 60.0)
	var spot := Vector2(280.0, -672.0)
	var best := [INF, -1, 0.0]
	for sample: Array in routes.samples_in(spot, 0.0, 60.0):
		var e := int(sample[0])
		var d := routes.point_at(e, float(sample[1])).distance_to(spot)
		if routes.name_of(e) == "Ba Cu" and d < best[0]:
			best = [d, e, float(sample[1])]
	var lane := int(best[1])
	var s := minf(float(best[2]) + 40.0, routes.length(lane) - 1.0)
	var at := routes.point_at(lane, s)
	var along := routes.tangent_at(lane, s)
	var me := Vector3(at.x, 0.0, at.y) + Vector3(-along.y, 0.0, along.x) * (routes.half_of(lane) * 2.0 + 0.8)
	t.set_player(me, Vector3.ZERO, false)
	var eye := me + Vector3(0.0, 1.6, 0.0)
	var forward := -Vector3(along.x, 0.0, along.y)
	for f in int(60.0 / 0.2):
		t.update(eye, forward, 0.2)
	var count := 0.0
	var samples := 0
	for f in int(180.0 / 0.2):
		t.update(eye, forward, 0.2)
		samples += 1
		for v: Dictionary in t.vehicles():
			if str(v.name) == "Ba Cu" and Vector2(v.pos.x, v.pos.z).distance_to(at) < 60.0:
				count += 1.0
	# The table: the vehicles each minute in a lane of a secondary road, at
	# the mean speed of a street; two lanes of 120 m.
	var speeds := TrafficTable.speed_range(Content.traffic, false)
	var rate := TrafficTable.rate(Content.traffic, "secondary", false, "Ba Cu", 17.0 * 60.0)
	var hour := rate / 60.0 / ((speeds.x + speeds.y) / 2.0) * 2.0 * 120.0
	var mean := count / samples
	assert_gt(mean, 0.85 * hour, "the vehicles of Ba Cu within 60 m: %.2f on average, the hour %.2f (the reach %.0f m)" % [
			mean, hour, t.reach()])
	t.close()


## Report 0035, D-0035-07: at the place of PT-90 I see Ba Cu to 250 m. The
## vehicles that I see past reach() stay, and they took places of the cap: 34
## vehicles passed me in the first minute, against 40 with no line of sight.
## With the sight, at least as many must pass, with the same cap.
func test_as_many_vehicles_pass_me_where_i_see_the_street_to_its_end() -> void:
	var with_sight := 0
	var without := 0
	for seed: int in [7, 138, 269, 400]:
		with_sight += _passed_in_a_minute(seed, true)
		without += _passed_in_a_minute(seed, false)
	assert_gte(with_sight, without, "the vehicles that pass me in the first minute, on average of 4 runs: %.1f with the line of sight, %.1f with none" % [
			with_sight / 4.0, without / 4.0])


## The vehicles that pass the place of PT-90 in 60 s, from 8 s after the first
## fill, with frames as long as the game has them on a slow computer.
func _passed_in_a_minute(seed: int, sight: bool) -> int:
	# The middle of Ba Cu at the place of PT-90, from its lane to the north-east.
	var spot := Vector2(317.0, -694.0)
	var lane := -1
	for e in routes.edges.size():
		if routes.name_of(e) == "Ba Cu" and routes.tangent_at(e, 0.0).x > 0.0 and (lane < 0
				or routes.point_at(e, routes.along(e, spot)).distance_to(spot) < routes.point_at(lane, routes.along(lane, spot)).distance_to(spot)):
			lane = e
	var along := routes.tangent_at(lane, routes.along(lane, spot))
	var right := Vector2(-along.y, along.x)
	var at := routes.point_at(lane, routes.along(lane, spot)) - right * routes.half_of(lane)
	var me := at + right * 6.8
	var t := Traffic.new()
	add_child(t)
	assert_true(t.setup(routes, Content.traffic, {"seed": seed, "view": false}))
	t.minute = 17.0 * 60.0
	t.level = "town"
	t.preset = "low"
	if sight:
		# I see the street: a band of 14 m to each side of my line.
		t.sees = func(_from: Vector3, p: Vector3) -> bool: return absf((Vector2(p.x, p.z) - me).dot(right)) < 14.0
	t.set_player(Vector3(me.x, 0.0, me.y), Vector3.ZERO, false)
	var last := {}
	var passed := 0
	var most := 0
	for f in int(68.0 / 0.267):
		t.update(Vector3(me.x, 1.6, me.y), Vector3(along.x, 0.0, along.y), 0.267)
		most = maxi(most, t.vehicle_count())
		for v: Dictionary in t.vehicles():
			var rel := Vector2(v.pos.x, v.pos.z) - at
			var a := rel.dot(along)
			if absf(rel.dot(right)) < 7.0 and absf(a) < 15.0:
				if last.has(v.id) and signf(last[v.id]) != signf(a) and f >= int(8.0 / 0.267):
					passed += 1
				last[v.id] = a
	assert_lte(most, int(Traffic.MOST.low), "the cap")
	t.close()
	t.queue_free()
	return passed


## PT-90, 2026-12-28: a rider goes obliquely to the right curb, at 8 m/s and 2.5 m/s of it to the side, and another one rides there. The
## first one stays at the side of the second.
func test_a_rider_does_not_go_to_the_side_into_the_rider_beside_them() -> void:
	for frame: float in [0.1, 0.2667]:
		for ahead: float in [-0.8, 0.0, 0.8]:
			var t := _traffic(3.0 * 60.0)
			var eye := _ba_cu()
			t.update(eye, Vector3.FORWARD, frame)
			t.sim.finish()
			for id: int in t._cars.keys():
				t._remove(t._cars[id])
			# The lane of _ba_cu().
			var lane := -1
			for e in routes.edges.size():
				if routes.name_of(e) == "Ba Cu" and (lane < 0 or routes.length(e) > routes.length(lane)):
					lane = e
			# The line of the two is at the curb.
			var ids := []
			t._forced = TrafficView.VEHICLES.find("dream_100")
			for from: float in [20.0, 60.0]:
				assert_true(t._add(lane, from, true, -1, 0.95), "the two riders are there")
				ids.append(t._next_id - 1)
			t._forced = -1
			t.sim.finish()
			var way := routes.tangent_at(lane, 40.0)
			var right := Vector2(-way.y, way.x)
			var middle := routes.point_at(lane, 40.0)
			for i in 2:
				var v: Traffic._Vehicle = t._cars[ids[i]]
				var heading := way if i == 0 else (way * 8.0 + right * 2.5).normalized()
				v.at = middle + right * (2.6 if i == 0 else 1.2) + way * (0.0 if i == 0 else ahead)
				v.h_now = heading
				v.vel = heading * 8.0
				v.edge = lane
				v.s = 40.0
				t.sim.update(ids[i], {"pos": v.at, "vel": v.vel})
			var least := INF
			for f in int(1.6 / frame):
				t.update(eye, Vector3.FORWARD, frame)
				t.sim.finish()
				if t._cars.has(ids[0]) and t._cars.has(ids[1]):
					least = minf(least, t._cars[ids[0]].at.distance_to(t._cars[ids[1]].at))
			gut.p("frames of %.2f s, %.1f m ahead: at least %.2f m between the two" % [frame, ahead, least])
			assert_gt(least, 0.55, "frames of %.2f s, %.1f m ahead: the riders stay apart" % [frame, ahead])
			t.close()


## PT-90, 2026-12-28 (CI run 52236032617 of plan 0037): two scooters were in one place for 1.07 s. In the long frames of a slow computer a
## rider went to the side into a rider beside them, or came from behind into the one before them. The same limit as in PT-90: no two
## riders are nearer than 0.5 m for more than 1 s.
func test_two_riders_do_not_stay_in_one_place() -> void:
	const FRAME := 0.2667
	var longest := 0.0
	var who := ""
	var count := 0
	var long := 0
	for seed_value: int in SEEDS_OF_PAIRS:
		var t := _traffic(17.0 * 60.0, "town", null, {}, seed_value)
		var near := {}
		for f in int(300.0 / FRAME):
			t.update(Vector3(318.0, 5.0, -696.0), Vector3.FORWARD, FRAME)
			t.sim.finish()
			var cars: Array = t._cars.values().filter(func(v: Traffic._Vehicle) -> bool: return v.wide == null and v.at != Vector2.INF)
			var now := {}
			for i in cars.size():
				for j in range(i + 1, cars.size()):
					if cars[i].at.distance_squared_to(cars[j].at) < 0.25:
						var key := "%d and %d" % [cars[i].id, cars[j].id]
						now[key] = float(near.get(key, 0.0)) + FRAME
						if now[key] > longest:
							longest = now[key]
							who = "seed %d, %s at %s" % [seed_value, key, cars[i].at]
			for key: String in near:
				if not now.has(key):
					count += 1
					long += 1 if near[key] > 0.6 else 0
			near = now
		t.close()
	gut.p("%d pairs, %d of more than 0.6 s, the longest %.2f s (%s)" % [count, long, longest, who])
	assert_lte(longest, 1.0, "no two riders are in one place for more than 1 s: %s" % who)


## PT-90: when the demand is more than the most, the first fill gives the
## most, and not REACH_SHARE of it: else the rest came at one time at the edge
## of reach(), and all drove to me (57 vehicles passed me in the first minute).
func test_with_more_demand_than_the_most_the_first_fill_gives_the_most() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := _ba_cu()
	t.update(eye, Vector3.FORWARD, DT)
	assert_gt(t.demand(eye), float(Traffic.MOST.low))
	assert_gte(t.vehicles().size(), int(0.9 * Traffic.MOST.low), "the first fill: %d vehicles (the reach %.0f m)" % [
			t.vehicles().size(), t.reach()])
	t.close()


## PT-90 and R11: after a time with no traffic (the switch on "off", or the
## models of the view not ready), the lanes fill at once as at a jump, and the
## vehicles do not all come from the edge of reach() to me.
func test_after_a_time_with_no_traffic_the_lanes_fill_at_once() -> void:
	var t := _traffic(17.0 * 60.0)
	var eye := _ba_cu()
	t.update(eye, Vector3.FORWARD, DT)
	t.level = "off"
	t.update(eye, Vector3.FORWARD, DT)
	assert_eq(t.vehicles().size(), 0)
	t.level = "town"
	t.update(eye, Vector3.FORWARD, DT)
	assert_gte(t.vehicles().size(), int(0.9 * Traffic.MOST.low), "the first frame with the traffic: %d vehicles" % t.vehicles().size())
	t.close()


## PT-91: a vehicle that has me in its line slows down to PASS_SPEED at my
## body, and goes around me at that speed. At full speed (10 m/s) the steps of
## a slow frame (0.3 s: 3 m) were too long for dodge, and a vehicle touched me
## when I crossed the street on foot.
func test_a_vehicle_that_goes_around_me_slows_down() -> void:
	# PT-91: I stand in the middle of the lane of +x. Its half of the road is
	# 1.8 m: each vehicle of the lane has me in its line (Traffic.SPREAD), and
	# has room to go around me. It goes around me at PASS_SPEED.
	var t := _traffic(600.0, "town", _road(true, 1.8), _busy_table())
	var me := Vector3(0.0, 0.0, 1.8)
	t.set_player(me, Vector3.ZERO, false)
	var fastest := {}
	for f in int(60.0 / 0.3):
		t.update(me, Vector3.FORWARD, 0.3)
		for v: Dictionary in t.vehicles():
			var at: Vector3 = v.pos
			# Its body at my side (its box and my body overlap along the road).
			if (v.vel as Vector2).x > 0.0 and absf(at.x - me.x) < Traffic.VEHICLE_REACH + Player.RADIUS and at.z > 0.0:
				fastest[v.id] = maxf(float(fastest.get(v.id, 0.0)), (v.vel as Vector2).length())
	assert_gt(fastest.size(), 3, "the vehicles of my lane pass me")
	var fast: Array = fastest.values().filter(func(s: float) -> bool: return s > Traffic.PASS_SPEED + 1.0)
	assert_eq(fast.size(), 0, "the vehicles pass me at most at %.1f m/s: %s" % [Traffic.PASS_SPEED + 1.0, fastest.values()])
	t.close()


func test_i_cross_the_street_on_foot_and_no_vehicle_touches_me() -> void:
	# 2026-12-31, seeds 216 and 224 of my probe of 1 680 crossings: a rider who was nearly past me stopped on my line, and I walked 0.5 m
	# into it. Now it goes on, as a rider does who cannot stop before a person.
	for seed_value: int in [7, 216, 224]:
		_i_cross_on_foot(seed_value)


func _i_cross_on_foot(seed_value: int) -> void:
	# PT-91: I cross the street on foot at 1.3 m/s, in slow frames (0.3 s),
	# from a sidewalk (1 m past the curb) to the other one. I wait there 5 s,
	# and I step into the street again when no vehicle is within 3 m of me.
	# The box of a vehicle (Traffic.BODY_SIZE) does not touch my body.
	var t := _traffic(600.0, "town", _road(), _busy_table(), seed_value)
	var me := Vector2(0.0, 5.0)
	var to := -5.0
	var waited := 0.0
	var crossings := 0
	var least := INF
	var near := {}
	for f in int(180.0 / 0.3):
		var walk := 0.0
		if me.y == to:
			waited += 0.3
			if waited >= 5.0 and _clear(t, me, 3.0):
				to = -to
				waited = 0.0
				crossings += 1
		if me.y != to:
			walk = signf(to - me.y) * 1.3
			me.y = move_toward(me.y, to, 1.3 * 0.3)
		t.set_player(Vector3(me.x, 0.0, me.y), Vector3(0.0, 0.0, walk), false)
		t.update(Vector3(me.x, 1.6, me.y), Vector3(0.0, 0.0, signf(to)), 0.3)
		for v: Dictionary in t.vehicles():
			var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
			if at.distance_to(me) < 3.0:
				near[v.id] = true
				least = minf(least, _box_gap(me, at, v.vel))
	assert_gt(crossings, 5, "I cross the street")
	assert_gt(near.size(), 10, "the vehicles come near me")
	assert_gte(least, 0.0, "no vehicle touches me: the least gap between its box and my body (seed %d)" % seed_value)
	t.close()


## True when no vehicle is within "radius" m of me.
func _clear(t: Traffic, me: Vector2, radius: float) -> bool:
	for v: Dictionary in t.vehicles():
		if Vector2((v.pos as Vector3).x, (v.pos as Vector3).z).distance_to(me) < radius:
			return false
	return true


## The gap between my body (a circle of Player.RADIUS) and the box of a
## vehicle (Traffic.BODY_SIZE) along its heading (m; less than 0 when they touch).
func _box_gap(me: Vector2, center: Vector2, heading: Vector2) -> float:
	var h := heading.normalized() if heading.length() > 0.05 else Vector2(1.0, 0.0)
	var rel := me - center
	var a := absf(rel.dot(h)) - Traffic.BODY_SIZE.z / 2.0
	var b := absf(rel.dot(Vector2(-h.y, h.x))) - Traffic.BODY_SIZE.x / 2.0
	var outside := Vector2(maxf(a, 0.0), maxf(b, 0.0)).length()
	return outside + minf(maxf(a, b), 0.0) - Player.RADIUS


## D11, PT-69: on Low a frame has at most 300 000 triangles. The traffic
## takes for its meshes only what the last frame left of that budget (less a
## margin), and the other vehicles are cards. When the rest of the frame gets
## smaller again, the meshes come back one at a time.
func test_on_low_the_traffic_takes_only_the_triangles_that_the_budget_has_left() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(routes, Content.traffic, {"seed": 7}))
	t.minute = 17.0 * 60.0
	t.preset = "low"
	var eye := _ba_cu()
	# The rest of the frame (the streets) as the last frame gave it.
	var rest := [150000]
	t.frame_triangles = func() -> int: return rest[0] + int(t.view.cost().triangles)
	_run(t, eye, 2.0)
	assert_eq(int(t.view.counts().meshes), _meshes_of_low(t, eye), "with room in the budget: the meshes of Low")
	assert_gt(int(t.view.counts().meshes), 3, "vehicles near me")
	rest[0] = 287000
	_run(t, eye, 0.5)
	var cost := int(t.view.cost().triangles)
	assert_lte(rest[0] + cost, Traffic.LOW_TRIANGLES, "the streets and the traffic keep the budget: %d" % (rest[0] + cost))
	assert_lt(int(t.view.counts().meshes), TrafficView.MESH_COUNT.low, "fewer meshes: %s" % t.view.counts())
	var low_count := int(t.view.counts().meshes)
	rest[0] = 150000
	t.update(eye, Vector3.FORWARD, DT)
	assert_lte(int(t.view.counts().meshes), low_count + 1, "the meshes come back one at a time")
	_run(t, eye, 4.0)
	assert_eq(int(t.view.counts().meshes), _meshes_of_low(t, eye), "then all the meshes of Low")
	assert_gt(int(t.view.counts().meshes), low_count, "more than with the small budget")
	t.preset = "high"
	rest[0] = 295000
	_run(t, eye, 0.5)
	assert_eq(t.triangle_budget, -1, "High has no budget of triangles")
	assert_gt(int(t.view.counts().meshes), low_count, "on High the meshes do not wait for the budget: %s" % t.view.counts())
	t.close()


## The vehicles with meshes on Low when the budget has room: the nearest
## MESH_COUNT vehicles to the end of the far level (40 m).
func _meshes_of_low(t: Traffic, eye: Vector3) -> int:
	var end: float = TrafficView.LEVEL_ENDS.low.y
	# A vehicle behind my back, farther than Traffic.BODY_RANGE, does not show (D-0035-14).
	var near := t._list.filter(func(v: TrafficView.Shown) -> bool: return v.at.origin.distance_to(eye) <= end)
	return mini(TrafficView.MESH_COUNT.low, near.size())


## PT-91 (CI run of b0c5281c): the frames of CI are about 0.27 s. I stop my
## scooter on the line of my lane of a wide street (half 6.5 m, as Ba Cu before D-0035-05) for 60 s.
## The vehicles of my lane go around me, and the box of each vehicle does not
## touch the capsule of my scooter.
func test_i_stop_my_scooter_in_my_lane_and_no_vehicle_touches_it() -> void:
	var t := _traffic(600.0, "town", _road(true, 6.5), _busy_table())
	var me := Vector2(0.0, 6.5)
	var least := [INF, ""]
	var passed := {}
	for f in int(60.0 / 0.27):
		t.set_player(Vector3(me.x, 0.0, me.y), Vector3.ZERO, true)
		t.update(Vector3(me.x, 1.6, me.y), Vector3(1.0, 0.0, 0.0), 0.27)
		for v: Dictionary in t.vehicles():
			var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
			if at.distance_to(me) < 6.0:
				_least_scooter_gap(least, me, Vector2(1.0, 0.0), v)
			if (v.vel as Vector2).x > 0.0 and at.x > 3.0 and at.x < 20.0 and at.y > 0.0:
				passed[v.id] = true
	gut.p("the stop: %d vehicles went around me; the least gap %.2f m (%s)" % [passed.size(), least[0], least[1]])
	assert_gt(passed.size(), 5, "the vehicles of my lane go around me")
	assert_gte(least[0], 0.0, "no box touches my scooter: the least gap %.2f m (%s)" % [least[0], least[1]])
	t.close()


## PT-91 (CI run of b0c5281c): I ride at 25 km/h on the line of the lane of
## the other way, against its stream, in frames of 0.27 s. The vehicles go
## around me, and no box touches the capsule of my scooter.
func test_i_ride_against_the_stream_and_no_vehicle_touches_me() -> void:
	var t := _traffic(600.0, "town", _road(true, 6.5), _busy_table())
	var speed := 25.0 / 3.6
	var least := [INF, ""]
	var met := {}
	for ride in 4:
		var me := Vector2(150.0, 6.5)
		while me.x > -150.0:
			me.x -= speed * 0.27
			t.set_player(Vector3(me.x, 0.0, me.y), Vector3(-speed, 0.0, 0.0), true)
			t.update(Vector3(me.x, 1.6, me.y), Vector3(-1.0, 0.0, 0.0), 0.27)
			for v: Dictionary in t.vehicles():
				var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
				if at.distance_to(me) < 8.0:
					_least_scooter_gap(least, me, Vector2(-1.0, 0.0), v)
					if at.x < me.x and (v.vel as Vector2).x > 0.0:
						met[v.id] = true
	gut.p("against the stream: %d vehicles went around me; the least gap %.2f m (%s)" % [met.size(), least[0], least[1]])
	assert_gt(met.size(), 10, "the vehicles go around me")
	assert_gte(least[0], 0.0, "no box touches my scooter: the least gap %.2f m (%s)" % [least[0], least[1]])
	t.close()


## PT-91 (the ride of 300 m in the stream): I ride at 25 km/h on the line
## of my lane, in frames of 0.27 s. The vehicles of my lane are faster: they
## pass me, and no box touches the capsule of my scooter, also when a vehicle
## goes back to its line in front of me.
func test_i_ride_in_the_stream_and_no_vehicle_touches_me() -> void:
	var t := _traffic(600.0, "town", _road(true, 6.5), _busy_table())
	var speed := 25.0 / 3.6
	var least := [INF, ""]
	var passed := {}
	for ride in 4:
		var me := Vector2(-150.0, 6.5)
		while me.x < 150.0:
			me.x += speed * 0.27
			t.set_player(Vector3(me.x, 0.0, me.y), Vector3(speed, 0.0, 0.0), true)
			t.update(Vector3(me.x, 1.6, me.y), Vector3(1.0, 0.0, 0.0), 0.27)
			for v: Dictionary in t.vehicles():
				var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
				if at.distance_to(me) < 8.0:
					_least_scooter_gap(least, me, Vector2(1.0, 0.0), v)
					if at.x > me.x + 3.0 and (v.vel as Vector2).x > 0.0:
						passed[v.id] = true
	gut.p("in the stream: %d vehicles passed me; the least gap %.2f m (%s)" % [passed.size(), least[0], least[1]])
	assert_gt(passed.size(), 5, "the vehicles pass me")
	assert_gte(least[0], 0.0, "no box touches my scooter: the least gap %.2f m (%s)" % [least[0], least[1]])
	t.close()


func test_a_vehicle_that_went_around_me_comes_back_to_my_line_far_ahead_of_me() -> void:
	# PT-91 (CI run 531): I ride in the stream at 25 km/h in the middle of my
	# lane, in frames of 0.27 s. A vehicle that went around me came back to
	# its own line, across my line, at once when its back was past the front
	# of my scooter. It went across at an angle, slower than me along the
	# lane, and I rode into it. Now it comes into my line only when it is my
	# speed for CUT_S s ahead of the front of my scooter.
	var cut_s := Traffic.CUT_S
	var t := _traffic(600.0, "town", _road(true, 6.5), _busy_table())
	var speed := 25.0 / 3.6
	var band := Traffic.BODY_SIZE.x / 2.0 + Player.RIDE_RADIUS
	var least := [INF, ""]
	var came := 0
	# With 12 rides, 3 to 10 vehicles came back: too few to compare (2026-12-28).
	for ride in 36:
		var me := Vector2(-150.0, 6.5)
		var beside := {}
		var in_band := {}
		while me.x < 150.0:
			me.x += speed * 0.27
			t.set_player(Vector3(me.x, 0.0, me.y), Vector3(speed, 0.0, 0.0), true)
			t.update(Vector3(me.x, 1.6, me.y), Vector3(1.0, 0.0, 0.0), 0.27)
			for v: Dictionary in t.vehicles():
				var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
				if (v.vel as Vector2).x <= 0.0 or absf(at.x - me.x) > 25.0:
					continue
				# From the front of my scooter to the back of its box (m).
				var gap := at.x - Traffic.BODY_SIZE.z / 2.0 - (me.x + Player.RIDE_LENGTH / 2.0)
				var now_in := absf(at.y - me.y) < band
				if gap < 0.0:
					beside[v.id] = true
				elif now_in and not in_band.get(v.id, true) and beside.has(v.id):
					came += 1
					if gap < float(least[0]):
						least = [gap, "vehicle %d at %s, velocity %s, me at %s" % [v.id, at, v.vel, me]]
				in_band[v.id] = now_in
	gut.p("%d vehicles came back to my line after they went around me; the least gap ahead of my scooter %.2f m (%s)" % [came, least[0], least[1]])
	assert_gt(came, 10, "the vehicles that went around me come back to my line")
	assert_gte(float(least[0]), speed * cut_s, "a vehicle comes back to my line at least %.1f m ahead of my scooter: %.2f m (%s)" % [speed * cut_s, least[0], least[1]])
	t.close()


func test_i_start_from_rest_in_the_stream_and_no_body_touches_my_scooter() -> void:
	# PT-91 (my local run of 2026-12-10): 16 m after I started from rest on
	# the line of my lane, at 23.7 km/h, I rode into the back of a vehicle that
	# came into my line from my right. As in the game, the physics steps (60
	# each second) move me in a frame against the bodies of the last update()
	# (the shown places), and I speed up as the scooter (ScooterMotion). I
	# stand FOR_S s, speed up to 25 km/h, ride, brake, and stand again.
	var t := _traffic(600.0, "town", _road(true, 6.5), _busy_table())
	var top := 25.0 / 3.6
	var frame := 0.21
	var h := 1.0 / 60.0
	var least := [INF, ""]
	var touches := 0
	var starts := 0
	var passed := {}
	for ride in 4:
		var me := Vector2(-150.0, 6.5)
		var speed := 0.0
		var stand := 5.0
		var from := me.x
		while me.x < 150.0:
			var bodies := t.vehicles()
			for k in int(round(frame / h)):
				if stand > 0.0:
					stand -= h
					if stand <= 0.0:
						starts += 1
						from = me.x
				elif me.x - from < 60.0:
					speed = minf(speed + ScooterMotion.ACCELERATION * h, top)
				else:
					speed = maxf(speed - ScooterMotion.BRAKE * h, 0.0)
					if speed == 0.0:
						stand = 5.0
				me.x += speed * h
				for v: Dictionary in bodies:
					var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
					if at.distance_to(me) < 6.0:
						var before := float(least[0])
						var one := [INF, ""]
						_least_scooter_gap(one, me, Vector2(1.0, 0.0), v)
						if float(one[0]) < 0.0:
							touches += 1
						if float(one[0]) < before:
							least = [one[0], "%s, my speed %.1f m/s, %.1f m after the start" % [one[1], speed, me.x - from]]
			t.set_player(Vector3(me.x, 0.0, me.y), Vector3(speed, 0.0, 0.0), true)
			t.update(Vector3(me.x, 1.6, me.y), Vector3(1.0, 0.0, 0.0), frame)
			for v: Dictionary in t.vehicles():
				if (v.pos as Vector3).x > me.x + 3.0 and absf((v.pos as Vector3).z - me.y) < 3.0 and (v.vel as Vector2).x > 0.0:
					passed[v.id] = true
	gut.p("from rest in the stream: %d starts, %d vehicles passed me; the least gap %.2f m (%s), %d steps with a touch" % [
			starts, passed.size(), least[0], least[1], touches])
	assert_gt(starts, 8, "I start from rest more than 8 times")
	assert_gt(passed.size(), 10, "the vehicles pass me")
	assert_gte(float(least[0]), 0.0, "no body touches my scooter: the least gap %.2f m (%s), %d steps with a touch" % [least[0], least[1], touches])
	t.close()


func test_i_start_from_rest_on_ba_cu_after_le_loi_and_no_body_touches_my_scooter() -> void:
	# PT-91 (my local run of 2026-12-10: a bump 16 m after I started from
	# rest) on the two lanes of Ba Cu that start at the junction of Lê Lợi, at
	# 17:00: I stand 10 m after the junction for 5 s, speed up as the scooter
	# to 25 km/h, and ride to 100 m (or 10 m before the end of the lane), 40
	# times, in frames of 0.27 s. The physics steps move me in a frame against
	# the bodies of the last update(). A vehicle that is at my place when I
	# come there (I jump back to the start) cannot go around me: the first
	# settle_s s of the stand are not in the measure (PT-91 waits 5 s after
	# start_at()). I slow down behind a slow vehicle that goes ahead of me on my
	# line, as a person does: a bicycle goes at 3 m/s (plan 0037).
	var settle_s := 2.0
	var lanes: Array[int] = []
	for e in routes.edges.size():
		if routes.name_of(e) != "Ba Cu" or not routes.starts_at_junction(e):
			continue
		for o in routes.edges.size():
			if routes.name_of(o) == "Lê Lợi" and routes.point_at(o, routes.length(o)).distance_to(routes.point_at(e, 0.0)) < 25.0:
				if not lanes.has(e):
					lanes.append(e)
	assert_eq(lanes.size(), 2, "the two lanes of Ba Cu after Lê Lợi")
	var t := _traffic(17.0 * 60.0)
	var top := 25.0 / 3.6
	var frame := 0.27
	var h := 1.0 / 60.0
	var least := [INF, ""]
	var touches := 0
	var passed := {}
	for ride in 40:
		var lane: int = lanes[ride % lanes.size()]
		var s := 10.0
		var speed := 0.0
		var stand := 5.0
		var end := minf(100.0, routes.length(lane) - 10.0)
		while s < end:
			var bodies := t.vehicles()
			var me := routes.point_at(lane, s)
			var forward := routes.tangent_at(lane, s)
			var most := minf(_most_behind(bodies, me, forward * speed, forward, frame), top)
			for k in int(round(frame / h)):
				if stand > 0.0:
					stand -= h
				elif speed <= most:
					speed = minf(speed + ScooterMotion.ACCELERATION * h, most)
				else:
					speed = maxf(speed - ScooterMotion.BRAKE * h, most)
				s += speed * h
				me = routes.point_at(lane, s)
				forward = routes.tangent_at(lane, s)
				if stand > 5.0 - settle_s:
					continue
				for v: Dictionary in bodies:
					var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
					if at.distance_to(me) < 6.0:
						var one := [INF, ""]
						_least_scooter_gap(one, me, forward, v)
						if float(one[0]) < 0.0:
							touches += 1
						if float(one[0]) < float(least[0]):
							least = [one[0], "%s, my speed %.1f m/s, %.1f m along lane %d, ride %d" % [one[1], speed, s, lane, ride]]
			var y := routes.height_at(lane, s)
			t.set_player(Vector3(me.x, y, me.y), Vector3(forward.x, 0.0, forward.y) * speed, true)
			t.update(Vector3(me.x, y + 1.6, me.y), Vector3(forward.x, 0.0, forward.y), frame)
			for v: Dictionary in t.vehicles():
				var rel := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z) - me
				if rel.dot(forward) > 3.0 and rel.length() < 8.0 and (v.vel as Vector2).dot(forward) > 0.0:
					passed[v.id] = true
	gut.p("from rest on Ba Cu after Lê Lợi: %d vehicles passed me; the least gap %.2f m (%s), %d steps with a touch" % [
			passed.size(), least[0], least[1], touches])
	assert_gt(passed.size(), 10, "the vehicles pass me")
	assert_gte(float(least[0]), 0.0, "no body touches my scooter: the least gap %.2f m (%s), %d steps with a touch" % [least[0], least[1], touches])
	t.close()


## The most speed of my scooter behind the vehicles that go my way on my line, at least 4 m ahead of my middle. A vehicle that
## comes into my line nearer than that is its own fault: I do not slow down for it.
func _most_behind(bodies: Array, me: Vector2, my_vel: Vector2, forward: Vector2, frame: float) -> float:
	var most := INF
	for v: Dictionary in bodies:
		var to := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z) - me
		var ahead := to.dot(forward)
		var its := (v.vel as Vector2).dot(forward)
		if ahead > 4.0 and ahead < 25.0 and its > -0.5 and absf(forward.cross(to)) < (float(v.size.x) + Player.RIDE_RADIUS * 2.0) / 2.0 + 0.2:
			# I see it one frame late, and it can slow down too.
			var gap := ahead - float(v.size.z) / 2.0 - Player.RIDE_LENGTH / 2.0 - 1.5 - maxf(my_vel.dot(forward) - its, 0.0) * frame * 2.0
			most = minf(most, maxf(its, 0.0) * 0.8 + sqrt(ScooterMotion.BRAKE * maxf(gap, 0.0)))
	return most


## PT-91 (CI on af1f3c32): the stop of PT-91 on Ba Cu at 17:00, 5 m after
## the junction of Lý Thường Kiệt. I ride in from 30 m before the stop at
## 25 km/h, slow down as ride_along() does (to 2.45 m/s, then the engine
## slows the scooter at 1.5 m/s² in the last 2 m), and stand 20 s, in frames
## of 0.175 s, 0.27 s, and 1/30 s, with 8 seeds. A vehicle that turns into Ba
## Cu from Lý Thường Kiệt still turns when it comes to me. Before the change,
## 10 of these 24 stops had a touch, to 0.47 m.
func test_i_stop_my_scooter_after_the_junction_of_ly_thuong_kiet_and_no_vehicle_touches_it() -> void:
	# The lane to the north-east from the junction (plan 0032, Q9: the line of
	# Ba Cu moved, so the lane comes from the routes and not from a fixed point).
	var lane := -1
	for e in routes.edges.size():
		if routes.name_of(e) == "Ba Cu" and routes.starts_at_junction(e) and routes.tangent_at(e, 0.0).x > 0.0 \
				and routes.point_at(e, 0.0).distance_to(Vector2(282.0, -668.0)) < 6.0:
			lane = e
	assert_gte(lane, 0, "the lane of Ba Cu of the stop of PT-91")
	var stop_s := 5.2
	var before := -1
	for o in routes.edges.size():
		if routes.name_of(o) == "Ba Cu" and routes.point_at(o, routes.length(o)).distance_to(routes.point_at(lane, 0.0)) < 1.0 \
				and routes.tangent_at(o, routes.length(o)).dot(routes.tangent_at(lane, 0.0)) > 0.9:
			before = o
	assert_gte(before, 0, "the lane of Ba Cu before the junction")
	var junction := false
	for o in routes.edges.size():
		if routes.name_of(o) == "Lý Thường Kiệt" and routes.point_at(o, routes.length(o)).distance_to(routes.point_at(lane, 0.0)) < 8.0:
			junction = true
	assert_true(junction, "Lý Thường Kiệt comes to the junction at the start of the lane")
	var least := [INF, ""]
	var touches := 0
	var stops_with_touch := 0
	var passed := 0
	for frame: float in [0.175, 0.27, 1.0 / 30.0]:
		for seed_value in range(1, 9):
			var t := Traffic.new()
			add_child_autofree(t)
			assert_true(t.setup(routes, Content.traffic, {"seed": seed_value, "view": false}))
			t.minute = 17.0 * 60.0
			t.level = "town"
			t.preset = "low"
			var here := -30.0
			var speed := 25.0 / 3.6
			var stand := 0.0
			var touched := false
			var behind := {}
			var around := {}
			while stand < 20.0:
				var to_end := -here
				if to_end > 2.0:
					speed = minf(speed, maxf(sqrt(2.0 * 3.0 * (to_end - 2.0)), 2.45))
				else:
					speed = maxf(0.0, speed - 1.5 * frame)
				here = minf(here + speed * frame, 0.0)
				if speed <= 0.0:
					stand += frame
				var s := stop_s + here
				var on := lane if s >= 0.0 else before
				var s_on := s if s >= 0.0 else routes.length(before) + s
				var me := routes.point_at(on, s_on)
				var forward := routes.tangent_at(on, s_on)
				var y := routes.height_at(on, s_on)
				var f3 := Vector3(forward.x, 0.0, forward.y)
				t.set_player(Vector3(me.x, y, me.y), f3 * speed, true)
				t.update(Vector3(me.x, y + 1.6, me.y), f3, frame)
				if to_end > 2.0:
					continue
				for v: Dictionary in t.vehicles():
					var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
					var rel := at - me
					var a := rel.dot(forward)
					if absf(rel.dot(Vector2(-forward.y, forward.x))) < 8.0 and absf(a) < 25.0:
						if a < -1.0:
							behind[v.id] = true
						elif a > 1.0 and behind.has(v.id):
							around[v.id] = true
					if rel.length() > 6.0:
						continue
					var one := [INF, ""]
					_least_scooter_gap(one, me, forward, v)
					if float(one[0]) < 0.0:
						touches += 1
						touched = true
					if float(one[0]) < float(least[0]):
						least = [one[0], "%s, frame %.3f s, seed %d, %.1f s of the stand" % [one[1], frame, seed_value, stand]]
			if touched:
				stops_with_touch += 1
			passed += around.size()
			t.close()
	gut.p("the stops after Lý Thường Kiệt: %d vehicles went around me, %d stops with a touch, %d frames with a touch; the least gap %.2f m (%s)" % [
			passed, stops_with_touch, touches, least[0], least[1]])
	assert_gt(passed, 24, "the vehicles go around me")
	assert_gte(float(least[0]), 0.0, "no box touches my scooter: the least gap %.2f m (%s), %d stops with a touch" % [least[0], least[1], stops_with_touch])

## The gap between the capsule of my scooter (Player.RIDE_RADIUS, along
## "forward", Player.RIDE_LENGTH long) and the box of a vehicle
## (its size, along its velocity), as PT-91 measures it. "least" gets
## the least gap and its place.
func _least_scooter_gap(least: Array, me: Vector2, forward: Vector2, v: Dictionary) -> void:
	var reach := Player.RIDE_LENGTH / 2.0 - Player.RIDE_RADIUS
	var vel: Vector2 = v.vel
	var h := vel.normalized() if vel.length() > 0.05 else Vector2(0.0, 1.0)
	var c := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
	for k: float in [0.0, -1.0, -0.5, 0.5, 1.0]:
		var rel := me + forward * reach * k - c
		var q := Vector2(absf(rel.dot(Vector2(-h.y, h.x))) - v.size.x / 2.0, absf(rel.dot(h)) - v.size.z / 2.0)
		var g := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - Player.RIDE_RADIUS
		if g < float(least[0]):
			least[0] = g
			least[1] = "vehicle %d at %s, velocity %s, me at %s" % [v.id, c, vel, me]


## Plan 0036, step 4 (R11): an exit of the whole town is the end of a dead end. A
## vehicle does not go away there while I see it: it stands at the end of its lane.
func test_a_vehicle_does_not_go_away_at_a_dead_end_that_i_see() -> void:
	var t := _traffic(600.0, "town", _road(), _busy_table())
	var seen := [true]
	t.sees = func(_from: Vector3, _to: Vector3) -> bool: return seen[0]
	var eye := Vector3(200.0, 0.0, 0.0)
	_run(t, eye, 1.0)
	# The vehicles that I add go to the end at x 300: 60 m in front of my eye.
	assert_true(t._add(0, 560.0, false))
	var id := t._next_id - 1
	for f in int(25.0 / DT):
		t.update(eye, Vector3.RIGHT, DT)
	var at := Vector3.INF
	for v: Dictionary in t.vehicles():
		if v.id == id:
			at = v.pos
	assert_almost_eq(at.x, 299.0, 2.0, "it stands at the end of its lane")
	seen[0] = false
	for f in int((Traffic.SIGHT_S + 2.0) / DT):
		t.update(eye, Vector3.RIGHT, DT)
	assert_true(t.vehicles().all(func(v: Dictionary) -> bool: return v.id != id), "it goes when I do not see it")
	t.close()


## D11 on the web (PT-85, 2026-12-26): a vehicle far from me makes fewer steps. In one frame it can go one or two frames of its way
## too far (at most 1 m, 60 m from me); a vehicle near me moves as on a computer.
func test_on_the_web_a_far_vehicle_makes_fewer_steps() -> void:
	var steps := {}
	for web: bool in [false, true]:
		var t := _traffic(17.0 * 60.0)
		t.web = web
		var eye := _ba_cu()
		var last := {}
		var most := {"near": 0.0, "far": 0.0}
		_run(t, eye, 2.0)
		var before := t.sim.steps
		# The eye goes along the street, so the vehicles come from far to near and go away again.
		for f in int(12.0 / DT):
			eye += Vector3(-0.84, 0.0, 0.54) * 7.0 * DT
			t.update(eye, Vector3.FORWARD, DT)
			t.sim.finish()
			for v: Dictionary in t.vehicles():
				var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
				if last.has(v.id):
					var part := "near" if at.distance_to(Vector2(eye.x, eye.z)) < Traffic.FULL_STEPS_M - 5.0 else "far"
					most[part] = maxf(most[part], at.distance_to(last[v.id]) - (v.vel as Vector2).length() * DT)
				last[v.id] = at
		steps[web] = t.sim.steps - before
		gut.p("web %s: %d steps, too far in one frame at most %s m" % [web, steps[web], most])
		assert_lt(float(most.near), 0.3)
		assert_lt(float(most.far), 1.0)
		t.close()
	assert_lt(float(steps[true]), 0.6 * float(steps[false]), "the steps of the web and of a computer: %s" % [steps])


## PT-94: no vehicle looks at me while I stand beside the asphalt. On the asphalt, near its edge, or when I walk or ride, they do.
func test_nobody_looks_at_me_while_i_stand_beside_the_road() -> void:
	var t := _traffic(17.0 * 60.0, "town", _road())
	# The half of the road is 4 m wide on each side of its middle.
	var beside := Vector2(0.0, 4.0)
	while t.routes.road_point(beside) != beside:
		beside.y -= 0.05
	while t.routes.road_point(beside) == beside:
		beside.y += 0.05
	t._player_vel = Vector3.ZERO
	assert_true(t._stand_aside(beside + Vector2(0.0, 0.8)))
	assert_false(t._stand_aside(beside + Vector2(0.0, 0.4)), "my body is in the band of a vehicle")
	assert_false(t._stand_aside(beside - Vector2(0.0, 1.0)), "on the asphalt")
	t._player_vel = Vector3(0.0, 0.0, -1.4)
	assert_false(t._stand_aside(beside + Vector2(0.0, 0.8)), "I walk")
	t._player_vel = Vector3.ZERO
	t._riding = true
	assert_false(t._stand_aside(beside + Vector2(0.0, 0.8)), "I ride")
	t.close()


## PT-94: the traffic makes the shares of a place one time for each minute, and they are those of TrafficTable.pick_vehicle().
func test_the_shares_of_a_minute_are_those_of_the_table() -> void:
	var t := _traffic(6.0 * 60.0)
	for minute: float in [360.0, 600.0]:
		t.minute = minute
		for place: String in ["main", "street", "hem", "coast"]:
			for market: bool in [false, true]:
				for k in 40:
					t.rng.seed = k
					var r := t.rng.randf()
					t.rng.seed = k
					assert_eq(t._pick_vehicle(place, market), TrafficTable.pick_vehicle(t.table, r, place, minute, market))
	t.close()
