extends GutTest
## Tests for the wide vehicles of the traffic (plan 0037, R15): the ways of WideWays, the rails of
## WideVehicle, and the traffic of a street with cars, trucks, and three-wheelers among the scooters.

const DT := 1.0 / 30.0
## The middle of a wheel is this far in from the side of the body (m).
const WHEEL_IN_M := 0.1
## Three junctions: Ba Cu and Lê Lợi, Trương Công Định and Ba Cu, Thùy Vân and Hoàng Hoa Thám.
const PLACES := [Vector2(-39.0, -478.0), Vector2(262.0, -716.0), Vector2(2130.0, -120.0)]

var routes: TrafficRoutes
var ways: WideWays


func before_all() -> void:
	routes = TrafficRoutes.load_file()
	ways = WideWays.load_file()


func _table(more := 1.0) -> Dictionary:
	var table: Dictionary = Content.traffic.duplicate(true)
	for place: String in ["main", "street", "hem", "coast", "market"]:
		for id: String in table.mix[place]:
			table.mix[place][id] = float(table.mix[place][id]) * more
	return table


func _near_lane(at: Vector2) -> Vector3:
	var best := INF
	var out := Vector3.ZERO
	for sample: Array in routes.samples_in(at, 0.0, 60.0):
		var p := routes.point_at(int(sample[0]), float(sample[1]))
		if p.distance_squared_to(at) < best and not routes.is_hem(int(sample[0])):
			best = p.distance_squared_to(at)
			out = Vector3(p.x, routes.height_at(int(sample[0]), float(sample[1])), p.y)
	return out


func _off_road(box: PackedVector2Array) -> float:
	var most := 0.0
	for c in box:
		most = maxf(most, c.distance_to(routes.road_point(c)))
	return most


## R15: 10 minutes of the clock at three junctions, with one and a half times the usual share of the wide vehicles: no box
## goes into another one, no wheel is on a sidewalk, and no vehicle stands for ever.
func test_ten_minutes_at_three_junctions() -> void:
	for place: Vector2 in PLACES:
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, _table(1.5), {"seed": 11, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		var eye := _near_lane(place)
		var kinds := {}
		var stands := {}
		var longest := [0.0, ""]
		var least := [INF, ""]
		var off := [0.0, ""]
		var wheels := [0.0, ""]
		var steps := 0
		for f in int(600.0 / DT):
			t.update(eye, Vector3.FORWARD, DT)
			t.sim.finish()
			if f % 6 != 0:
				continue
			steps += 1
			var all := t.vehicles()
			for i in all.size():
				var v: Dictionary = all[i]
				if not v.wide:
					continue
				kinds[TrafficView.VEHICLES[v.kind]] = kinds.get(TrafficView.VEHICLES[v.kind], 0) + 1
				var at := Vector2(v.pos.x, v.pos.z)
				var size := Vector2(v.size.x, v.size.z)
				if (v.vel as Vector2).length() < 0.2:
					stands[v.id] = stands.get(v.id, 0.0) + 6.0 * DT
					if stands[v.id] > float(longest[0]):
						longest = [stands[v.id], "%s %d at %s" % [TrafficView.VEHICLES[v.kind], v.id, at]]
				else:
					stands.erase(v.id)
				if f % 30 == 0:
					var out := _off_road(Traffic.body_corners(at, v.heading, size))
					if out > float(off[0]):
						off = [out, "%s %d at %s heading %s" % [TrafficView.VEHICLES[v.kind], v.id, at, v.heading]]
					# The four places where the wheels stand: the middle of the box is between the axles.
					var base: float = t._cars[v.id].wide.base if t._cars.has(v.id) else size.y * 0.6
					out = _off_road(Traffic.body_corners(at, v.heading, Vector2(size.x - 2.0 * WHEEL_IN_M, base)))
					if out > float(wheels[0]):
						wheels = [out, "%s %d at %s heading %s" % [TrafficView.VEHICLES[v.kind], v.id, at, v.heading]]
				for j in all.size():
					var u: Dictionary = all[j]
					if j == i or (u.wide and j < i):
						continue
					var there := Vector2(u.pos.x, u.pos.z)
					if there.distance_squared_to(at) > 49.0:
						continue
					var gap := WideVehicle.box_gap(at, v.heading, size, there, u.heading, Vector2(u.size.x, u.size.z))
					if gap < float(least[0]):
						least = [gap, "%s %d at %s and %s %d at %s, frame %d" % [TrafficView.VEHICLES[v.kind], v.id, at,
								TrafficView.VEHICLES[u.kind], u.id, there, f]]
		gut.p("%s: %s; the least gap %.2f m (%s); a corner off the road %.2f m (%s), a wheel %.2f m; the longest stop %.0f s (%s)" % [
				place, kinds, least[0], least[1], off[0], off[1], wheels[0], longest[0], longest[1]])
		assert_gt(kinds.size(), 3, "the wide vehicles come")
		assert_gt(float(least[0]), 0.0, "no box goes into another one: %s" % least[1])
		assert_lt(float(wheels[0]), 0.03, "no wheel on a sidewalk: %s" % wheels[1])
		assert_lt(float(off[0]), 0.2, "no corner of a body far over a sidewalk: %s" % off[1])
		assert_lt(float(longest[0]), 60.0, "no vehicle stands for ever: %s" % longest[1])
		t.close()


## R20, R21: the goods: at most 800 triangles, ropes or straps, and a box as large as the goods.
## PT-92: at the busy hour, no wide vehicle stands for a long time near the junction of Lê Lợi and Ba Cu. Before 2026-12-25,
## scooters went into the gap between a xích lô and the curb. The gap ended behind a parked van, and all of them stood for 134 s.
func test_the_junction_of_the_center_does_not_stop() -> void:
	var middle := Vector2(23.16, -503.41)
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(routes, Content.traffic, {"seed": 2, "view": false, "ways": ways, "standing": Standing.load_file()}))
	t.minute = 1020.0
	t.preset = "low"
	var eye := Vector3(29.82, 4.7, -518.93)
	var step := 1.0 / 15.0
	var stands := {}
	var longest := [0.0, ""]
	for f in int(140.0 / step):
		t.set_player(eye - Vector3(0.0, 1.6, 0.0), Vector3.ZERO, false)
		t.update(eye, Vector3(-0.4, 0.0, 0.9), step)
		t.sim.finish()
		for v: Dictionary in t.vehicles():
			var at := Vector2(v.pos.x, v.pos.z)
			if (v.vel as Vector2).length() < 0.5 and at.distance_to(middle) < 70.0:
				stands[v.id] = stands.get(v.id, 0.0) + step
				if stands[v.id] > float(longest[0]):
					longest = [stands[v.id], "%s %d at %s" % [TrafficView.VEHICLES[v.kind], v.id, at]]
			else:
				stands.erase(v.id)
	gut.p("the longest stop: %.0f s (%s)" % longest)
	assert_lt(float(longest[0]), 40.0, "no vehicle stands for a long time: %.0f s, %s" % longest)
	t.close()


## PT-106, 2026-12-27: a truck followed a scooter at 31 km/h, "touched" it in a long step, and stood at once. I rode into its back.
## A wide vehicle slows down as fast as its brakes do, also in the long steps of a slow computer.
func test_a_wide_vehicle_does_not_stop_at_once() -> void:
	var all_stops := []
	var all_crossed := 0
	for dt: float in [0.1, 0.25, 0.4]:
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, _table(1.5), {"seed": 11, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		var eye := _near_lane(PLACES[1])
		var speeds := {}
		var stops := []
		var crossed := 0
		var least := INF
		for f in int(400.0 / dt):
			t.update(eye, Vector3.FORWARD, dt)
			t.sim.finish()
			for id: int in t._cars:
				var wide: WideVehicle = t._cars[id].wide
				if wide == null:
					continue
				var before: float = speeds.get(id, 0.0)
				speeds[id] = wide.speed
				if before - wide.speed > WideVehicle.BRAKE * dt + 1.0:
					var it: Traffic._Vehicle = t._cars.get(wide._touched if wide._touched != -3 else wide.blocker)
					if it != null and it.h_now.dot(wide.heading) < 0.7:
						crossed += 1
						continue
					stops.append("%s %d: %.1f to %.1f m/s, %s" % [TrafficView.VEHICLES[t._cars[id].kind], id, before, wide.speed, wide.last_why])
				if wide.speed < 4.0:
					continue
				for other: Traffic._Vehicle in t._cars.values():
					var to := other.at - wide.pos
					if other.id != id and to.dot(wide.heading) > 0.0 and other.h_now.dot(wide.heading) > 0.9 and to.length() < 8.0 \
							and absf(to.cross(wide.heading)) < (other.size.x + wide.size.x) / 2.0:
						least = minf(least, WideVehicle.box_gap(wide.pos, wide.heading, Vector2(wide.size.x, wide.size.z), other.at, other.h_now,
								Vector2(other.size.x, other.size.z)))
		gut.p("steps of %.2f s: %d stops at once, and %d for one that crosses; the least gap to the one before it %.2f m" % [dt, stops.size(), crossed, least])
		all_stops.append_array(stops)
		all_crossed += crossed
	# Before the correction of 2026-12-27, 44 of them in the three runs. With other numbers (18 runs, 2026-12-28): 7 stops at once, and
	# 20 for one that crosses.
	assert_lt(all_stops.size(), 6, "few stops at once in the three runs: %s" % "; ".join(all_stops.slice(0, 6)))
	assert_lt(all_crossed, 8, "few stops at once for one that crosses in the three runs")


func test_the_goods_have_their_size_and_few_triangles() -> void:
	var higher := 0
	var longer := 0
	for id: String in ["xich_lo", "xe_ba_gac", "xe_lam", "xe_tai_nho"]:
		var size: Array = Content.traffic.vehicles[id].size
		var own := Vector3(size[0], size[1], size[2])
		var some := WideModel.goods_of(id)
		assert_gt(some.size(), 1, "%s has more than one load" % id)
		for i in some.size():
			# The xe lam that is full of people is a rare sight, one at a time (plan 0038, R12).
			assert_lte(int(some[i].triangles), 3000 if some[i].name == "people" else 800, "%s with %s" % [id, some[i].name])
			var with_goods := WideModel.size_with(id, own, i)
			assert_true(with_goods.x >= own.x and with_goods.y >= own.y and with_goods.z >= own.z, "%s with %s: %s" % [id, some[i].name, with_goods])
			higher += 1 if with_goods.y > 2.0 and id != "xe_lam" else 0
			longer += 1 if with_goods.z > own.z + 1.0 else 0
	assert_gt(higher, 2, "some goods are higher than the driver")
	assert_gt(longer, 1, "some goods are 1 m longer than the vehicle")


## R21: the shares of the vehicles with goods.
func test_the_shares_of_the_goods() -> void:
	var numbers := RandomNumberGenerator.new()
	numbers.seed = 7
	var parts := WideModel.goods_of("xich_lo").map(func(one: Dictionary) -> float: return one.part)
	for market: bool in [false, true]:
		var count := 0
		var seen := {}
		for i in 4000:
			var goods := TrafficTable.pick_goods(Content.traffic.vehicles.xich_lo, parts, market, numbers.randf(), numbers.randf())
			count += 1 if goods >= 0 else 0
			seen[goods] = true
		assert_almost_eq(count / 4000.0, 0.67 if market else 0.33, 0.03, "a xích lô near a market: %s" % market)
		assert_eq(seen.size(), parts.size() + 1, "each load comes")
	assert_eq(TrafficTable.pick_goods(Content.traffic.vehicles.xe_con_sedan, [], false, 0.0, 0.0), -1, "a car has no goods")


## R13, and plan 0038, R5 and R7: two people on 22 % of the motorbikes, three on 5 %, four on 3 %, a load on one in
## fifteen, and more school children at the hours of the school.
func test_the_persons_with_the_rider_of_a_motorbike() -> void:
	var numbers := RandomNumberGenerator.new()
	numbers.seed = 11
	var rows := WideModel.people_of(TrafficView.WITH)
	assert_gt(rows.size(), 4)
	var children := {}
	for minute: float in [600.0, 420.0]:
		var some := 0
		var school := 0
		var counts := {1: 0, 2: 0, 3: 0, "load": 0}
		for i in 4000:
			var with := TrafficTable.pick_with(Content.traffic, rows, minute, numbers.randf(), numbers.randf())
			if with >= 0 and rows[with].get("load", false):
				counts.load += 1
			elif with >= 0:
				some += 1
				counts[int(rows[with].count)] += 1
				school += 1 if rows[with].get("school", false) else 0
		assert_almost_eq(counts[1] / 4000.0, 0.22, 0.03, "with one more person at %d" % minute)
		assert_almost_eq(counts[2] / 4000.0, 0.05, 0.015, "with two more persons at %d" % minute)
		assert_almost_eq(counts[3] / 4000.0, 0.03, 0.01, "with three more persons at %d" % minute)
		assert_almost_eq(counts.load / 4000.0, 0.067, 0.015, "with a load at %d" % minute)
		children[minute] = school / float(some)
	assert_gt(children[420.0], children[600.0] + 0.2, "to school: %s" % children)


## A car follows a slow bicycle on a street with two narrow lanes, and I come toward it at 36 km/h. It passes the bicycle only when it
## is back on its half before I come (PT-99, CI run 52283617217, 2026-12-28: the car stood nose to nose with me; 15 of these 360 starts).
func test_a_car_does_not_pass_a_bicycle_when_i_come() -> void:
	var its := Vector2(1.83, 4.7)
	var bike := Vector2(0.6, 1.8)
	var mine := Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH)
	var streets := 0
	var starts := 0
	var passes := 0
	var in_my_way := PackedStringArray()
	for lane in int(routes.count):
		if streets == 40:
			break
		if routes.is_hem(lane) or routes.is_oneway(lane) or routes.half_of(lane) > 1.8 or routes.length(lane) < 150.0 or routes.back_of(lane) < 0:
			continue
		if range(15).any(func(k: int) -> bool: return absf(routes.tangent_at(lane, 0.0).angle_to(routes.tangent_at(lane, k * 10.0))) > 0.06):
			continue
		streets += 1
		for far: float in [60.0, 80.0, 100.0, 120.0, 140.0, 160.0]:
			for slow: float in [2.0, 3.2]:
				var car := WideVehicle.new()
				car.size = Vector3(its.x, 1.78, its.y)
				car.kind_class = "car"
				car.chance = func() -> float: return 0.5
				if not car.start(routes, ways, lane, 12.0):
					continue
				starts += 1
				car.speed = slow
				var bike_s := 22.0
				var me := far
				var least := INF
				var passed := false
				while me > 0.0 and bike_s < 140.0:
					bike_s += slow * 0.1
					me -= 1.0
					var way := routes.tangent_at(lane, bike_s)
					var bodies := [[routes.point_at(lane, bike_s) + Vector2(-way.y, way.x) * 0.5, way, bike, way * slow, 5, false, 0.0]]
					var along := routes.tangent_at(lane, clampf(me, 0.0, 149.0))
					var at := routes.point_at(lane, clampf(me, 0.0, 149.0)) + along * maxf(me - 149.0, 0.0) - Vector2(-along.y, along.x) * routes.half_of(lane) * 2.0
					if at.distance_to(car.pos) < Traffic.WIDE_SEES:
						bodies.append([at, -along, mine, -along * 10.0, WideVehicle.ME, false])
					car.drive(0.1, bodies)
					passed = passed or car.shift < -0.5
					if at.distance_to(car.pos) < 12.0:
						least = minf(least, WideVehicle.box_gap(car.pos, car.heading, its, at, -along, mine))
				passes += 1 if passed else 0
				if least < 0.3:
					in_my_way.append("%s, lane %d, from %.0f m, the bicycle at %.1f m/s: %.2f m" % [routes.name_of(lane), lane, far, slow, least])
	gut.p("%d starts: the car passes the bicycle in %d, and it is in my way in %d" % [starts, passes, in_my_way.size()])
	assert_gt(starts, 300)
	assert_gt(passes, starts / 2, "it passes the bicycle when the road is free")
	assert_eq(in_my_way.size(), 0, "\n".join(in_my_way))


## The lanes that go into the junction of Lê Lợi and Ba Cu.
func _lanes_into_the_junction() -> PackedInt32Array:
	var lanes := PackedInt32Array()
	for lane in int(routes.count):
		if not routes.is_hem(lane) and routes.length(lane) > 40.0 and routes.point_at(lane, routes.length(lane)).distance_to(Vector2(23.16, -503.41)) < 14.0:
			lanes.append(lane)
	return lanes


## A car that came to the line of its junction, alone: it asks for the junction, and does not have it. "at": m before the end of the lane.
func _at_the_line(lane: int, chance: float, at := 0.0) -> WideVehicle:
	var car := WideVehicle.new()
	car.size = Vector3(1.75, 1.45, 4.4)
	car.kind_class = "car"
	car.chance = func() -> float: return chance
	if not car.start(routes, ways, lane, routes.length(lane) - 30.0):
		return null
	car.others = [car]
	for i in 200:
		car.drive(0.1, [])
		if car.has_junction():
			break
	if not car.has_junction():
		return null
	car._asks = car._has
	car._has = {}
	while car._u + (car.base + car.size.z) / 2.0 < float(car._asks.first) - 0.3 - at:
		car._u += 0.05
	car._place()
	car.speed = 0.0
	return car


## PT-92, 2026-12-29: three wide vehicles at one junction waited for each other. A van waited for a car that asked for a longer time. That
## car waited for the truck beside it, which was before it. And the truck waited for the van.
func test_no_ring_of_three_at_a_junction() -> void:
	var rings := 0
	var stands := 0
	for one in _lanes_into_the_junction():
		for two in _lanes_into_the_junction():
			for chance: float in [0.1, 0.5, 0.9]:
				var van := _at_the_line(one, chance)
				var truck := _at_the_line(two, 0.5)
				var car := _at_the_line(two, 0.5, 0.6)
				if one == two or van == null or truck == null or car == null:
					continue
				# The car is beside the truck, on the other half of the road.
				car.shift = -2.4
				car.shift_to = -2.4
				car._place()
				var all: Array[WideVehicle] = [van, truck, car]
				for its in all:
					its.others = all
					its._touching.clear()
				van._asks_s = 5.0
				car._asks_s = 9.0
				truck._asks_s = 0.5
				if not van._zones_touch(van._asks, car._asks) or not van._zones_touch(van._asks, truck._asks):
					continue
				rings += 1
				var goes := all.any(func(its: WideVehicle) -> bool:
					for zone: Array in its._zones:
						if zone[4] == its._asks.id:
							return its._may_take(zone)
					return false)
				stands += 0 if goes else 1
	gut.p("%d places with three wide vehicles: in %d of them nobody goes" % [rings, stands])
	assert_gt(rings, 5)
	assert_eq(stands, 0)


## PT-92, 2026-12-29: a car came back to its line in the junction, from the other half of the road. The way that it took had it on its line,
## so another car went in, and the two stood nose to nose for 180 s.
func test_the_way_that_a_vehicle_takes_is_its_real_way() -> void:
	var cars := 0
	var farthest := 0.0
	for lane in _lanes_into_the_junction():
		for chance: float in [0.1, 0.5, 0.9]:
			for beside: float in [-5.0, -3.0, 0.0]:
				var car := _at_the_line(lane, chance)
				if car == null:
					continue
				car._asks = {}
				car.shift = beside
				car.shift_to = 0.0
				car._place()
				cars += 1
				for i in 300:
					car.drive(0.1, [])
					if not car.has_junction():
						if i > 20:
							break
						continue
					var nearest := INF
					for place: Vector2 in car._has.places:
						nearest = minf(nearest, place.distance_to(car.pos))
					farthest = maxf(farthest, nearest)
	gut.p("%d cars: in a junction, at most %.2f m from the way that they took" % [cars, farthest])
	assert_gt(cars, 10)
	assert_lt(farthest, 0.8)


## PT-92, 2026-12-30: a car had left the junction, beside its line, and waited for the way of the truck behind it. The truck let the car in
## before it. The two stood for 87 s, with nine more vehicles behind them.
func test_a_car_after_the_junction_does_not_wait_for_the_one_behind_it() -> void:
	var pairs := 0
	var stands := PackedStringArray()
	for one in _lanes_into_the_junction():
		for two in _lanes_into_the_junction():
			for chance: float in [0.1, 0.5, 0.9]:
				for beside: float in [-1.6, -2.6]:
					var car := _at_the_line(one, chance)
					var truck := _at_the_line(two, 0.5)
					if one == two or car == null or truck == null:
						continue
					# The car goes through the junction, and stands after it.
					for i in 300:
						car.drive(0.1, [])
						if car.edge != one and not car.has_junction():
							break
					if car.has_junction() or car.edge == one:
						continue
					# The way of the truck to the same lane.
					for turn: float in [0.1, 0.3, 0.5, 0.7, 0.9]:
						if truck != null and int(truck._asks.to) == car.edge:
							break
						truck = _at_the_line(two, turn)
					if truck == null or int(truck._asks.to) != car.edge:
						continue
					while truck._has.is_empty() or (truck.pos - car.pos).dot(car.heading) < -5.2:
						truck.drive(0.1, [])
						if truck.edge == car.edge and not truck.has_junction():
							break
					if not truck.has_junction():
						continue
					pairs += 1
					var all: Array[WideVehicle] = [car, truck]
					for its in all:
						its.id = all.find(its) + 1
						its.others = all
						its._touching.clear()
						its._near_zone.clear()
						its.speed = 0.0
					car.shift = beside
					car.shift_to = 0.0
					car._place()
					car.stands = 3.0
					var from := car.pos
					var clock := 0.0
					while clock < 40.0 and car.pos.distance_to(from) < 8.0:
						for its in all:
							var bodies := []
							for other in all:
								if other != its:
									bodies.append([other.pos, other.heading, Vector2(other.size.x, other.size.z), other.heading * other.speed, other.id, true])
							its.drive(0.1, bodies)
						clock += 0.1
					if clock > 15.0:
						stands.append("from %d and %d to %d, %.1f m beside: %.0f s, %s" % [one, two, car.edge, beside, clock, car.zone_why])
	gut.p("%d pairs of a car after the junction and a truck behind it: %d stand" % [pairs, stands.size()])
	assert_gt(pairs, 5)
	assert_eq(stands.size(), 0, "\n".join(stands.slice(0, 12)))


## I left my scooter in the lane, and a wide vehicle came so near behind it that it could not begin to pass. It went back to the middle of
## its lane, came again, and stood there for more than 200 s (test_standing, 2026-12-29: a xích lô on Ba Cu).
func test_a_wide_vehicle_near_my_scooter_goes_around_it() -> void:
	var mine := Vector2(Traffic.BODY_SIZE.x, Traffic.BODY_SIZE.z)
	var slowest := 0.0
	var starts := 0
	var stands := PackedStringArray()
	var streets := 0
	for lane in int(routes.count):
		if streets == 12:
			break
		if routes.is_hem(lane) or routes.is_oneway(lane) or routes.half_of(lane) < 2.5 or routes.length(lane) < 150.0:
			continue
		if range(15).any(func(k: int) -> bool: return absf(routes.tangent_at(lane, 0.0).angle_to(routes.tangent_at(lane, k * 10.0))) > 0.06):
			continue
		streets += 1
		for kind: Array in [["three", Vector3(1.05, 1.5, 2.5)], ["car", Vector3(1.83, 1.78, 4.7)], ["truck", Vector3(1.4, 1.75, 3.24)]]:
			for near: float in [1.2, 2.0, 3.0, 4.0, 6.0]:
				for side: float in [-0.5, 0.0, 0.5]:
					var its := WideVehicle.new()
					its.size = kind[1]
					its.kind_class = kind[0]
					its.chance = func() -> float: return 0.5
					if not its.start(routes, ways, lane, 30.0):
						continue
					starts += 1
					var from := its.pos
					while its.pos.distance_to(from) < 15.0:
						its.drive(0.1, [])
					its.speed = 0.0
					var way := its.heading
					var at := its.pos + way * (its.size.z / 2.0 + near + mine.y / 2.0) + Vector2(-way.y, way.x) * side
					var bodies := [[at, way, mine, Vector2.ZERO, Traffic.LEFT_ID + 1, true]]
					var clock := 0.0
					while clock < 90.0 and (its.pos - at).dot(way) < 4.0:
						its.drive(0.1, bodies)
						clock += 0.1
					slowest = maxf(slowest, clock)
					if clock > 30.0:
						stands.append("%s, lane %d, %s, %.1f m, side %.1f: %.0f s" % [routes.name_of(lane), lane, kind[0], near, side, clock])
	gut.p("%d starts: the slowest goes past in %.1f s, %d need more than 30 s" % [starts, slowest, stands.size()])
	assert_gt(starts, 300)
	assert_eq(stands.size(), 0, "\n".join(stands.slice(0, 12)))


## Ride on Thùy Vân, 2026-12-28 (day 14 of the traffic, 17:00): riders went on into a full junction, until 40 vehicles stood in each
## other for 50 s. A rider waits before a knot, for a limited time. Behind a queue that goes its way, and in the knot, it goes on.
func test_a_rider_waits_before_a_knot() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	t.setup(routes, _table(0.0), {"seed": 1, "view": false, "ways": ways})
	t.sim.step_dt = 0.1
	var put := func(id: int, at: Vector2, heading: Vector2, vel: Vector2) -> Traffic._Vehicle:
		var v := Traffic._Vehicle.new()
		v.id = id
		v.at = at
		v.h_now = heading
		v.vel = vel
		t._cars[id] = v
		return v
	var up := Vector2(0.0, 1.0)
	var rider: Traffic._Vehicle = put.call(1, Vector2.ZERO, up, up * 7.0)
	for i in 6:
		put.call(10 + i, Vector2(i - 2.5, 10.0 + i % 2), Vector2.RIGHT if i < 3 else up, Vector2.ZERO)
	t._waits_before_a_knot(rider, rider.at)
	assert_between(rider.knot_speed, 1.0, 8.0, "it brakes before the knot")
	rider.at = Vector2(0.0, 5.2)
	t.sim.time += 0.1
	t._waits_before_a_knot(rider, rider.at)
	assert_almost_eq(rider.knot_speed, 0.0, 0.5, "it stands before the knot")
	var waits := 0.0
	while rider.knot_speed != INF and waits < 60.0:
		waits += 0.1
		t.sim.time += 0.1
		t._waits_before_a_knot(rider, rider.at)
		# Its turn does not end here (test_traffic_knot.gd looks at the turn).
		rider.round_s = 0.0 if waits > Traffic.FULL_MOST_S - 1.0 else rider.round_s
	assert_almost_eq(waits, Traffic.FULL_WAIT_S if routes.back_of(rider.edge) < 0 else Traffic.FULL_MOST_S, 1.0, "it does not wait for ever")
	rider.knot_s = 0.0
	rider.at = Vector2(0.0, 8.5)
	t.sim.time += 0.1
	t._waits_before_a_knot(rider, rider.at)
	assert_eq(rider.knot_speed, INF, "in the knot it goes on")
	rider.at = Vector2.ZERO
	for i in 6:
		(t._cars[10 + i] as Traffic._Vehicle).h_now = up
	t.sim.time += 0.1
	t._waits_before_a_knot(rider, rider.at)
	assert_eq(rider.knot_speed, INF, "a queue that goes its way is no knot")
	t._cars.clear()
	t.close()


## CI run 52749528261, 2026-12-30: at a parked car on Thùy Vân, riders from the two sides went out to the other half one after the other, and
## stood nose to nose in the one gap: I stood behind them for 90 s. A rider does not go out while one that faces it stands there.
func test_the_other_half_is_not_free_when_a_rider_stands_there() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	t.setup(routes, _table(0.0), {"seed": 1, "view": false, "ways": ways})
	var up := Vector2(0.0, 1.0)
	var rider := Traffic._Vehicle.new()
	rider.id = 1
	rider.at = Vector2.ZERO
	rider.h_now = up
	t._cars[1] = rider
	var other := Traffic._Vehicle.new()
	other.id = 2
	# On the line 2 m to the left of the rider, 8 m ahead.
	other.at = Vector2(2.0, 8.0)
	t._cars[2] = other
	var free := func() -> bool: return t._other_half_free(rider, rider.at, up, 14.0, -2.0)
	other.h_now = -up
	other.vel = -up * 5.0
	assert_false(free.call(), "one that comes closes the line")
	other.vel = Vector2.ZERO
	assert_false(free.call(), "one that stands there and faces the rider closes it too")
	other.h_now = up
	assert_true(free.call(), "one that stands there in the direction of the rider does not")
	other.h_now = -up
	other.at = Vector2(4.0, 8.0)
	assert_true(free.call(), "one that stands farther to its curb does not")
	t._cars.clear()
	t.close()


## PT-108, 2026-12-31 (day 878): the riders of the two directions stood on the half of the others, face to face. A rider stays on its own
## half while one that faces it is on the other half, also when that one stands.
func test_a_rider_stays_on_its_half_while_one_is_there() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	t.setup(routes, _table(0.0), {"seed": 1, "view": false, "ways": ways})
	var up := Vector2(0.0, 1.0)
	var rider := Traffic._Vehicle.new()
	rider.id = 1
	rider.at = Vector2.ZERO
	t._cars[1] = rider
	var other := Traffic._Vehicle.new()
	other.id = 2
	t._cars[2] = other
	# The half of the lane is 2 m. The rider is in its middle, so the other half is 2 m to 6 m to the left (+x).
	var free := func(at: Vector2, heading: Vector2) -> bool:
		other.at = at
		other.h_now = heading
		return t._half_is_free(rider, rider.at, up, 0.0, 2.0)
	assert_false(free.call(Vector2(3.5, 8.0), -up), "one stands there and faces the rider")
	assert_true(free.call(Vector2(3.5, 8.0), up), "one there goes the way of the rider")
	assert_true(free.call(Vector2(0.5, 8.0), -up), "one that faces the rider is on the half of the rider")
	assert_true(free.call(Vector2(3.5, 20.0), -up), "one is far away")
	assert_true(free.call(Vector2(3.5, -3.0), -up), "one is past the rider")
	# On a long lane of the town: the rule is for the street, and not for the junction at its end.
	var lane := -1
	for edge in routes.lanes_near(Vector2(300.0, -690.0)):
		if routes.ends_at_junction(edge) and not routes.is_oneway(edge) and not routes.is_hem(edge) and routes.length(edge) > 80.0:
			lane = edge
	assert_true(lane >= 0, "a long lane of Ba Cu that ends at a junction")
	rider.edge = lane
	rider.place = 0.0
	var keeps := func(before_end: float) -> bool:
		rider.s = routes.length(lane) - before_end
		var frame := routes.frame_at(lane, routes.point_at(lane, rider.s), rider.s)
		var way: Vector2 = frame[1]
		rider.at = routes.point_at(lane, rider.s)
		other.at = rider.at + way * 8.0 - Vector2(-way.y, way.x) * (routes.half_of(lane) + 1.0)
		other.h_now = -way
		return t._keeps_its_half(rider, rider.at, way, 0.0, routes.half_of(lane))
	assert_true(keeps.call(40.0), "40 m before the junction, the rider stays on its half")
	assert_false(keeps.call(20.0), "20 m before the junction, it can go round one that stands")
	t._cars.clear()
	t.close()


## PT-108, 2026-12-31 (day 1004): a scooter came 0.2 m into a truck in a long frame, with others before and behind it. The two held each
## other for 46 s. The rider lifts the scooter to the side, and not into another one.
func test_a_rider_comes_out_of_a_truck() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	t.setup(routes, _table(0.0), {"seed": 1, "view": false, "ways": ways})
	t.sim.step_dt = 0.1
	var box := Vector2(Traffic.BODY_SIZE.x, Traffic.BODY_SIZE.z)
	var up := Vector2(0.0, 1.0)
	var truck := Traffic._Vehicle.new()
	truck.at = Vector2.ZERO
	truck.h_now = up
	truck.size = Vector3(1.83, 1.8, 4.7)
	var rider := Traffic._Vehicle.new()
	rider.at = Vector2(1.83 / 2.0 + box.x / 2.0 - 0.2, 0.5)
	rider.h_now = -up
	var road := func(_p: Vector2) -> bool: return true
	var some: Array[Traffic._Vehicle] = [truck]
	var boxes := [[truck.at, truck.h_now, truck.size.x / 2.0, truck.size.z / 2.0, Vector2.ZERO]]
	var stay := [rider.at, rider.h_now, 0.0]
	var steps := 0
	while steps < 30:
		var to: Array = t._out_of_wide(rider, some, boxes, road, [rider.at, rider.h_now, 0.0])
		if (to[0] as Vector2) == rider.at:
			break
		rider.at = to[0]
		steps += 1
	assert_between(steps, 3, 8, "it is out after less than 1 s")
	assert_gt(WideVehicle.box_gap(rider.at, rider.h_now, box, truck.at, truck.h_now, Vector2(1.83, 4.7)), Traffic.IN_WIDE_M)
	rider.at = stay[0]
	boxes.append([rider.at + Vector2(box.x + 0.02, 0.0), up, box.x / 2.0, box.y / 2.0, Vector2.ZERO])
	assert_eq(t._out_of_wide(rider, some, boxes, road, stay), stay, "another scooter stands beside it")
	t.close()
