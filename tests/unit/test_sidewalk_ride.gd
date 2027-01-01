extends GutTest
## Tests for the scooters that pass a wide vehicle on the sidewalk (plan 0038, step 4, R11).

const DT := 1.0 / 30.0

var routes: TrafficRoutes
var ways: WideWays


func before_all() -> void:
	routes = TrafficRoutes.load_file()
	ways = WideWays.load_file()


## A lane of Ba Cu with room, and a way on its sidewalk with no thing in it.
func _lane() -> int:
	for edge in routes.count:
		if routes.name_of(edge) == "Ba Cu" and routes.length(edge) > 70.0 and ways.allows("car", edge):
			return edge
	return -1


func _way(edge: int, from: float, to: float, out := 1.0) -> Dictionary:
	var line := PackedVector2Array()
	var s := from
	while s <= to:
		var t := routes.tangent_at(edge, s)
		line.append(routes.point_at(edge, s) + Vector2(-t.y, t.x) * (routes.half_of(edge) + out))
		s += 1.0
	var roads := PackedByteArray()
	roads.resize(line.size())
	return {"line": line, "roads": roads, "things": []}


func _box(edge: int, s: float, side: float) -> Array:
	var t := routes.tangent_at(edge, s)
	return [routes.point_at(edge, s) + Vector2(-t.y, t.x) * side, t, Vector2(1.8, 4.7)]


func test_the_line_goes_round_the_car() -> void:
	var edge := _lane()
	var car := _box(edge, 26.0, 1.9)
	var here := routes.point_at(edge, 19.0) + Vector2(-routes.tangent_at(edge, 19.0).y, routes.tangent_at(edge, 19.0).x) * 1.2
	var ride := SidewalkRide.make(routes, edge, 19.0, here, routes.tangent_at(edge, 19.0), _way(edge, 0.0, 65.0), [car])
	assert_not_null(ride)
	if ride == null:
		return
	var now := 0.0
	var fastest := 0.0
	var rise := 0.0
	var steep := 0.0
	while not ride.is_done() and now < 60.0:
		now += DT
		var pose := ride.step(DT, [[car[0], car[1], car[2], Vector2.ZERO, SidewalkRide.VEHICLE_GAP]])
		assert_gt(WideVehicle.box_gap(pose[0], pose[1], SidewalkRide.BOX, car[0], car[1], car[2]), 0.0)
		fastest = maxf(fastest, ride.speed)
		rise = maxf(rise, ride.height_and_slope().x - routes.height_at(edge, routes.along_near(edge, pose[0], 26.0, 30.0)))
		steep = maxf(steep, absf(ride.height_and_slope().y))
	assert_true(ride.is_done(), "it comes back to its lane")
	assert_true(routes.on_road(ride.pose(ride.at)[0]))
	assert_lt(fastest, 10.0 / 3.6 + 0.01, "at most 10 km/h")
	assert_almost_eq(rise, RoadBuilder.CURB, 0.03, "it goes on the sidewalk")
	assert_between(steep, 0.05, 0.3, "it goes up on the slope of the curb")
	gut.p("%.1f m in %.1f s" % [ride.length(), now])


func test_no_line_through_a_thing() -> void:
	var edge := _lane()
	var car := _box(edge, 26.0, 1.9)
	var here := routes.point_at(edge, 19.0)
	var way := _way(edge, 0.0, 65.0)
	way.things = [[(way.line as PackedVector2Array)[27], 0.5]]
	assert_null(SidewalkRide.make(routes, edge, 19.0, here, routes.tangent_at(edge, 19.0), way, [car]))
	way = _way(edge, 0.0, 65.0)
	way.roads[27] = 1
	assert_null(SidewalkRide.make(routes, edge, 19.0, here, routes.tangent_at(edge, 19.0), way, [car]), "a side street comes first")


## PT-112, 2026-12-28: a scooter that waits at the curb is on the way up of the one beside it. The other one waits for it.
func test_it_does_not_start_into_the_scooter_beside_it() -> void:
	var edge := _lane()
	var way := routes.tangent_at(edge, 19.0)
	var right := Vector2(-way.y, way.x)
	var here := routes.point_at(edge, 19.0) + right * 1.2
	var ride := SidewalkRide.make(routes, edge, 19.0, here, way, _way(edge, 0.0, 65.0), [_box(edge, 26.0, 1.9)])
	assert_not_null(ride)
	if ride == null:
		return
	var there := here + right * 1.2 + way * 2.4
	var one := [there, way, SidewalkRide.BOX, Vector2.ZERO, SidewalkRide.VEHICLE_GAP]
	assert_true(ride.starts_into(here, way, [one]), "it stands on the way up")
	one[3] = way * 4.0
	assert_false(ride.starts_into(here, way, [one]), "it goes away")
	one[0] = here + right * -1.2
	one[3] = Vector2.ZERO
	assert_false(ride.starts_into(here, way, [one]), "it stands at the other side")


func test_it_stops_for_a_person() -> void:
	var edge := _lane()
	var car := _box(edge, 26.0, 1.9)
	var way := _way(edge, 0.0, 65.0)
	var person: Vector2 = way.line[28]
	var ride := SidewalkRide.make(routes, edge, 19.0, routes.point_at(edge, 19.0), routes.tangent_at(edge, 19.0), way, [car])
	assert_not_null(ride)
	if ride == null:
		return
	var others := [SidewalkRide.person(person, Vector2.ZERO)]
	var least := INF
	for f in int(15.0 / DT):
		var pose := ride.step(DT, others)
		least = minf(least, SidewalkRide.circle_gap(pose[0], pose[1], person, SidewalkRide.PERSON_RADIUS))
	assert_eq(ride.speed, 0.0, "it waits for the person")
	assert_between(least, 0.2, 1.5)
	assert_gt(ride.waits, 3.0)
	for f in int(40.0 / DT):
		ride.step(DT, [])
	assert_true(ride.is_done(), "it goes on when the person is away")


## At 17:00 on Ba Cu, riders who waited behind a taxi that stands go past it on the sidewalk. Nothing touches, and each one
## comes back to the road.
func test_scooters_go_past_on_the_sidewalk() -> void:
	var edge := _lane()
	var s := minf(routes.length(edge) - 32.0, 44.0)
	var rides := 0
	var gone := 0
	var most := 0
	var least := [INF, ""]
	for seed_now in 3:
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, Content.traffic, {"seed": 11 + seed_now, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		t.sidewalk = func(_curb: Vector2, _out: Vector2) -> Dictionary: return _way(edge, 1.0, routes.length(edge) - 3.0)
		var ahead := routes.tangent_at(edge, s)
		var look := Vector3(ahead.x, 0.0, ahead.y)
		var at := routes.point_at(edge, s)
		var eye := Vector3(at.x, routes.height_at(edge, s) + 1.6, at.y) + Vector3(-ahead.y, 0.0, ahead.x) * 7.0
		var id := -1
		var halted := 0.0
		var went := {}
		for f in int(120.0 / DT):
			if f * DT > 10.0 and id < 0:
				id = t.call_taxi(edge, s, true, look)
			t.update(eye, look, DT)
			t.sim.finish()
			var taxi := t.wide_of(id) if id >= 0 else null
			var stands := taxi != null and taxi.halted
			halted += DT if stands else 0.0
			var on := 0
			for v: Traffic._Vehicle in t._cars.values():
				var back := s - v.s
				if stands and halted < 40.0 and v.wide == null and v.edge == edge and back > 5.0 and back < 9.0 and v.ride == null \
						and not went.has(v.id):
					# As after a wait of 5 s.
					v.behind = 5.0
					v.behind_id = id
					v.looks_at = 0.0
				if v.ride == null:
					continue
				# A rider who gives up on the road was not on the sidewalk.
				if v.ride.is_on_walk():
					went[v.id] = true
				on += 1
				for other: Traffic._Vehicle in t._cars.values():
					if other == v or other.at.distance_squared_to(v.at) > 49.0:
						continue
					var gap := WideVehicle.box_gap(v.at, v.h_now, SidewalkRide.BOX, other.at, other.h_now, Vector2(other.size.x, other.size.z))
					if gap < float(least[0]):
						least = [gap, "seed %d: %s %d and %s %d, %.1f s" % [11 + seed_now, TrafficView.VEHICLES[v.kind], v.id, TrafficView.VEHICLES[other.kind], other.id, f * DT]]
			most = maxi(most, on)
			if halted > 60.0:
				break
		rides += t.sidewalk_rides
		# One who is on its way when the time ends is not a fault.
		gone += went.keys().filter(func(one: int) -> bool: return not t._cars.has(one) or t._cars[one].ride == null).size()
		gut.p("seed %d: taxi %d halted %.0f s, %d went on the sidewalk, %d came back" % [11 + seed_now, id, halted, went.size(), t.sidewalk_rides])
	gut.p("the least gap %.2f m (%s), at most %d at the same time" % [least[0], least[1], most])
	assert_gt(rides, 0, "a scooter goes past on the sidewalk")
	assert_eq(rides, gone, "each one comes back to the road")
	assert_true(most <= Traffic.SIDE_MOST)
	assert_gt(float(least[0]), -0.02, "nothing touches: %s" % least[1])


## My probe of eight streets (2026-12-26): each rider went around the taxi with no wait, and nobody took the sidewalk. Now some of
## them wait behind it, and then they go up. The others go around.
func test_some_riders_wait_and_then_take_the_sidewalk() -> void:
	var edge := _lane()
	var s := minf(routes.length(edge) - 32.0, 44.0)
	var rides := 0
	var around := 0
	var waited := {}
	var least := [INF, ""]
	for seed_now in 10:
		if rides > 1:
			break
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, Content.traffic, {"seed": 21 + seed_now, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		t.level = "town"
		t.sidewalk = func(_curb: Vector2, _out: Vector2) -> Dictionary: return _way(edge, 1.0, routes.length(edge) - 3.0)
		var ahead := routes.tangent_at(edge, s)
		var look := Vector3(ahead.x, 0.0, ahead.y)
		var at := routes.point_at(edge, s)
		var eye := Vector3(at.x, routes.height_at(edge, s) + 1.6, at.y) + Vector3(-ahead.y, 0.0, ahead.x) * 7.0
		var id := -1
		var halted := 0.0
		var past := {}
		var went := {}
		for f in int(110.0 / DT):
			if f * DT > 10.0 and id < 0:
				id = t.call_taxi(edge, s, true, look)
			t.update(eye, look, DT)
			t.sim.finish()
			var taxi := t.wide_of(id) if id >= 0 else null
			if taxi == null or not taxi.halted:
				continue
			halted += DT
			var its: Traffic._Vehicle = t._cars[id]
			for v: Traffic._Vehicle in t._cars.values():
				if v.wide != null or v.edge != edge or v.at.distance_squared_to(its.at) > 400.0:
					continue
				var key := "%d-%d" % [seed_now, v.id]
				if v.ride != null:
					went[v.id] = true
				elif v.behind_id == id and v.behind > 0.0:
					waited[key] = maxf(waited.get(key, 0.0), v.stays)
				elif v.s > s + 4.0 and v.s < s + 12.0 and not went.has(v.id):
					past[v.id] = true
				var gap := WideVehicle.box_gap(v.at, v.h_now, SidewalkRide.BOX, its.at, its.h_now, Vector2(its.size.x, its.size.z))
				if gap < float(least[0]):
					least = [gap, "seed %d: %s %d, %.1f s" % [21 + seed_now, TrafficView.VEHICLES[v.kind], v.id, f * DT]]
			if halted > 45.0:
				break
		rides += t.sidewalk_rides
		around += past.size()
		gut.p("seed %d: halted %.0f s, %d went around it, %d went on the sidewalk, %d came back" % [21 + seed_now, halted, past.size(), went.size(), t.sidewalk_rides])
	gut.p("waits (s): %s; the least gap to the taxi %.2f m (%s)" % [waited.values().map(func(x: float) -> float: return snappedf(x, 0.1)), least[0], least[1]])
	assert_gt(rides, 0, "a rider who waited takes the sidewalk")
	assert_gt(around, rides, "most of them go around")
	assert_true(waited.values().all(func(x: float) -> bool: return x < 10.0), "nobody waits for more than 10 s")
	assert_gt(float(least[0]), -0.02, "nothing touches: %s" % least[1])


## A taxi stands on Ba Cu at 17:00, and some riders wait behind it (Traffic._stays_behind()). They stand one behind the other: no
## two of them are in each other (PT-90, 2026-12-26: a pair of scooters was nearer than 0.5 m for 1.1 s).
func test_the_riders_wait_one_behind_the_other() -> void:
	var stood := 0
	var longest := [0.0, ""]
	for number in 8:
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, Content.traffic, {"seed": 3 + number, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		# No way on the sidewalk: the riders wait for the taxi for SIDE_STAY_S.
		t.sidewalk = func(_at: Vector2, _out: Vector2) -> Dictionary: return {"line": PackedVector2Array(), "roads": PackedByteArray(), "things": []}
		var edge := _lane()
		var at := routes.point_at(edge, 40.0)
		var eye := Vector3(at.x, routes.height_at(edge, 40.0) + 1.6, at.y)
		var id := -1
		var halted := 0.0
		var together := {}
		for f in int(240.0 / DT):
			if f * DT > 15.0 and id < 0:
				id = t.call_taxi(edge, 40.0, true)
			t.update(eye, Vector3.FORWARD, DT)
			t.sim.finish()
			var taxi := t.wide_of(id) if id >= 0 else null
			if taxi == null or not taxi.halted:
				continue
			halted += DT
			if halted > 45.0:
				break
			var row: Array = t._cars.values().filter(func(v: Traffic._Vehicle) -> bool:
				return v.wide == null and v.at.distance_squared_to(taxi.pos) < 400.0)
			var now := {}
			for i in row.size():
				stood += 1 if row[i].stays_id == id and row[i].vel.length() < 0.3 and f % 30 == 0 else 0
				for j in range(i + 1, row.size()):
					if row[i].at.distance_to(row[j].at) < 0.5:
						var key := Vector2i(row[i].id, row[j].id)
						now[key] = float(together.get(key, 0.0)) + DT
						if now[key] > float(longest[0]):
							longest = [now[key], "%s at %s and %s, %.1f and %.1f m/s, seed %d" % [key, row[i].at, row[j].at, row[i].vel.length(), row[j].vel.length(), 3 + number]]
			together = now
		assert_gt(halted, 20.0, "the taxi stands")
		t.close()
	gut.p("riders who stood behind the taxi: %d s in all; the longest pair nearer than 0.5 m: %.1f s (%s)" % [stood, longest[0], longest[1]])
	assert_gt(stood, 10, "some riders wait behind it")
	assert_lt(float(longest[0]), 0.5, "no two scooters stand in each other: %s" % longest[1])


## Many scooters come behind a taxi, and each of them wants to go past on the sidewalk (in the game, 35 % of them). They see the one that goes
## up there and stands across the lane. PT-112, 2026-12-31 (day 2114): a scooter came at 4 m/s to the place behind the taxi, and the one before
## it was still on its way up. CI run 53045107201, 2027-01-01: a rider 8 m behind the taxi did not see the one that goes up, and came 0.24 m
## into it. Before the correction, the two crowds had 25 touches for 155 rides over the sidewalk.
func test_they_see_the_one_that_goes_up() -> void:
	_look_at_a_crowd(DT, 12)


## The same with two or three pictures in a second, as on a slow computer: one step of a scooter is longer than the scooter.
func test_they_see_it_in_long_frames() -> void:
	_look_at_a_crowd(0.4, 24)


func _look_at_a_crowd(dt: float, seeds: int) -> void:
	var edge := _lane()
	var s := minf(routes.length(edge) - 32.0, 60.0)
	var rides := 0
	var touches := 0
	var most := [0.0, ""]
	for seed_now in seeds:
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, Content.traffic.duplicate(true), {"seed": 41 + seed_now, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		t.level = "town"
		t.table.sidewalk.waits = 1.0
		t.sidewalk = func(_curb: Vector2, _out: Vector2) -> Dictionary: return _way(edge, 1.0, routes.length(edge) - 3.0)
		var ahead := routes.tangent_at(edge, s)
		var look := Vector3(ahead.x, 0.0, ahead.y)
		var at := routes.point_at(edge, s)
		var eye := Vector3(at.x, routes.height_at(edge, s) + 1.6, at.y) + Vector3(-ahead.y, 0.0, ahead.x) * 7.0
		var id := -1
		var halted := 0.0
		var brought := 0.0
		var seen := {}
		for f in int(110.0 / dt):
			if f * dt > 10.0 and id < 0:
				id = t.call_taxi(edge, s, true, look)
			t.update(eye, look, dt)
			t.sim.finish()
			var taxi := t.wide_of(id) if id >= 0 else null
			if taxi == null or not taxi.halted:
				continue
			halted += dt
			if halted > 45.0:
				break
			if halted - brought > 3.0 and t.put("cub_50", edge, s - 32.0, -2, 0.5) >= 0:
				brought = halted
			for v: Traffic._Vehicle in t._on_sidewalk:
				if v.ride == null:
					continue
				for other: Traffic._Vehicle in t._cars.values():
					if other == v or other.wide != null or other.at.distance_squared_to(v.at) > 9.0:
						continue
					var gap := WideVehicle.box_gap(v.at, v.h_now, SidewalkRide.BOX, other.at, other.h_now, SidewalkRide.BOX)
					if gap < -0.02 and not seen.has(Vector2i(v.id, other.id)):
						seen[Vector2i(v.id, other.id)] = true
						touches += 1
					if gap < float(most[0]):
						most = [gap, "%d at %.1f m of its way (up at %.1f m) and %d, %.1f m/s, stays %d, seed %d" % [v.id, v.ride.at, v.ride.up, other.id, other.vel.length(), other.stays_id, 41 + seed_now]]
		rides += t.sidewalk_rides
		t.close()
	gut.p("%.2f s in a frame: %d scooters went past on the sidewalk; %d touches, the hardest %.2f m: %s" % [dt, rides, touches, most[0], most[1]])
	assert_gt(rides, 20)
	assert_lt(touches, 3, "they do not ride into the one that goes up")


## Each way that SidewalkRide.make() gives goes past the vehicles that stand there, to its end. PT-112, 2026-12-31 (day 2114): a scooter
## waited for the taxi beside its own way for 70 s, because its rear came nearer to it in the turn than the line did.
func test_a_way_never_waits_for_the_row() -> void:
	var edge := _lane()
	var made := 0
	var stuck := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 600:
		var s := rng.randf_range(18.0, routes.length(edge) - 40.0)
		var tangent := routes.tangent_at(edge, s)
		var right := Vector2(-tangent.y, tangent.x)
		var place := rng.randf_range(-0.4, routes.half_of(edge) - 0.4)
		var here := routes.point_at(edge, s) + right * place
		var heading := tangent.rotated(rng.randf_range(-0.3, 0.5))
		var car := _box(edge, s + rng.randf_range(3.6, 6.5), rng.randf_range(0.8, 2.0))
		car[1] = (car[1] as Vector2).rotated(rng.randf_range(-0.15, 0.15))
		if WideVehicle.box_gap(here, heading, SidewalkRide.BOX, car[0], car[1], car[2]) < SidewalkRide.VEHICLE_GAP:
			continue
		var ride := SidewalkRide.make(routes, edge, s, here, heading, _way(edge, 1.0, routes.length(edge) - 3.0), [car])
		if ride == null:
			continue
		made += 1
		var body := [car[0], car[1], car[2], Vector2.ZERO, SidewalkRide.VEHICLE_GAP]
		for f in 400:
			ride.step(0.1, [body])
			if ride.is_done() or ride.waits > 3.0:
				break
		if not ride.is_done():
			stuck.append("%d: at %.1f m (up at %.1f m)" % [i, ride.at, ride.up])
	gut.p("%d ways, %d of them wait for the car for ever: %s" % [made, stuck.size(), stuck.slice(0, 5)])
	assert_gt(made, 100)
	assert_eq(stuck.size(), 0, "no way waits for the car beside it")
