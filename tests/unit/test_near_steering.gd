extends GutTest
## Tests for how the vehicles brake near other bodies (plan 0037, R15): a scooter behind a parked car (CloseSteering), and a
## slow car in front of me (WideVehicle).

const DT := 1.0 / 15.0
const SLOW := 2.0


## A scooter that comes behind a parked car brakes as a rider brakes. In the first form it stood in one step at 4.9 m/s, and I
## rode into it.
func test_a_scooter_does_not_stop_in_one_step_behind_a_parked_car() -> void:
	var road := func(p: Vector2) -> bool: return absf(p.x) < 3.0
	for speed: float in [5.0, 3.0, 1.5]:
		var at := Vector2.ZERO
		var heading := Vector2(0.0, -1.0)
		# A parked car ahead, and a wall of parked cars at each side: there is no way around.
		var boxes: Array = []
		for x: float in [-2.1, 0.0, 2.1]:
			boxes.append([Vector2(x, -9.0), heading, 0.95, 2.3, Vector2.ZERO])
		var now := speed
		var hardest := 0.0
		for i in 90:
			var to := CloseSteering.step(at, heading, now, Vector2(0.0, -14.0), 5.0, boxes, road, false, DT)
			# A scooter that goes slower than SLOW stands at once: I can stop behind it.
			if now > SLOW:
				hardest = maxf(hardest, (now - float(to[2])) / DT)
			at = to[0]
			heading = to[1]
			now = to[2]
		var gap := INF
		for box: Array in boxes:
			gap = minf(gap, WideVehicle.box_gap(at, heading, Vector2(Traffic.BODY_SIZE.x, Traffic.BODY_SIZE.z), box[0], box[1], Vector2(box[2], box[3]) * 2.0))
		gut.p("from %.1f m/s: brakes with %.1f m/s², stands %.2f m from the cars" % [speed, hardest, gap])
		assert_lte(hardest, CloseSteering.BRAKE + 0.01, "from %.1f m/s" % speed)
		assert_eq(now, 0.0, "it stands")
		assert_gt(gap, 0.0, "it does not touch a car")


## A scooter turns out beside a parked car, slowly, and I come from behind and am very near. It goes on. Before, it stood in one step,
## because each step forward came into me, and I rode into it (Test 52442716869, 2026-12-29, at (254.9, -648.3) on Ba Cu).
func test_a_scooter_goes_on_when_i_am_just_behind_it() -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	var v := Traffic._Vehicle.new()
	v.at = Vector2(254.9234, -648.2939)
	v.h_now = Vector2(0.620258, -0.784398)
	v.vel = v.h_now * 2.5
	t._step_riding = true
	t._step_player = Vector2(253.1569, -647.4229)
	t._step_forward = Vector2(0.846, -0.533)
	t._step_vel = Vector2(4.62, -2.909)
	var box := Vector2(Traffic.BODY_SIZE.x, Traffic.BODY_SIZE.z)
	var mine := t._my_riding_box(v, 2.5)
	var boxes: Array = [mine, [Vector2(258.2, -648.43), Vector2(0.846, -0.533), 0.92, 2.35, Vector2.ZERO]]
	var to := CloseSteering.step(v.at, v.h_now, 2.5, Vector2(259.98, -651.511), 5.0, boxes, func(_p: Vector2) -> bool: return true, false, 0.25, box)
	var into := boxes.any(func(other: Array) -> bool: return CloseSteering.comes_into(v.at, v.h_now, box, to, other, 0.25))
	assert_gt(float(to[2]), 2.0, "it goes on")
	assert_false(into, "its step is free")
	# Beside it or before it, I am a body that moves on my own way.
	t._step_player = v.at + v.h_now * 1.5
	assert_eq(t._my_riding_box(v, 2.5)[4], t._step_vel)

class SecondJunctionIsTaken extends WideVehicle:
	## It gets the first junction that it asks for, and not the next ones.
	var first := -1
	func _may_take(zone: Array) -> bool:
		first = zone[4] if first < 0 else first
		return zone[4] == first


## Two junctions are near each other, for example Trưng Nhị and Ba Cu on Lê Lợi, 20 m apart. A car that goes through the first
## one stops before the line of the second one. Before, it did not look at the second one until 1 m before it, came at 39 km/h, and
## stood 4 m after its line in the way of the others (PT-92, my probe of 2026-12-27: 10 vehicles stood there for 100 s).
func test_a_car_stops_before_a_second_junction_that_is_near() -> void:
	var routes := TrafficRoutes.load_file()
	var ways := WideWays.load_file()
	var tried := 0
	var over := 0
	var worst := 0.0
	for lane in int(routes.count):
		if routes.is_hem(lane) or routes.length(lane) < 45.0:
			continue
		var car := SecondJunctionIsTaken.new()
		car.size = Vector3(1.83, 1.78, 4.7)
		car.base = 2.6
		car.kind_class = "car"
		car.cruise = 11.0
		car.chance = func() -> float: return 0.5
		if not car.start(routes, ways, lane, routes.length(lane) - 40.0):
			continue
		car.speed = 9.0
		var past := -INF
		for i in int(40.0 / 0.267):
			car.drive(0.267, [])
			var front := car._u + (car.base + car.size.z) / 2.0
			for zone: Array in car._zones:
				if car.first >= 0 and zone[4] != car.first and zone[1] > car._u:
					past = maxf(past, front - zone[0])
					break
			if car.stands > 2.0:
				break
		if past == -INF:
			continue
		tried += 1
		over += 1 if past > 0.3 else 0
		worst = maxf(worst, past)
	gut.p("%d cars, %d of them stop after the line, %.1f m at most" % [tried, over, worst])
	assert_gt(tried, 60)
	assert_eq(over, 0, "each car stops before the second junction")


## A scooter stands between the curb and a minibus that waits beside it, at the corner of Lê Lợi and Ba Cu. It can only turn on its
## place, and its rear corner is 7 cm from the minibus. The rider lifts the rear wheel a little to the side, and gets out. PT-92 in CI
## (run 52016683621): a vehicle stood 24.5 s there; my probe: the two stood for 125 s.
func test_a_scooter_gets_out_between_a_minibus_and_the_curb() -> void:
	var body := Vector2(Traffic.BODY_SIZE.x, Traffic.BODY_SIZE.z)
	var routes := TrafficRoutes.load_file()
	var lane := -1
	for edge in int(routes.count):
		if routes.name_of(edge) == "Lê Lợi" and routes.point_at(edge, 9.1).distance_to(Vector2(23.98, -512.7)) < 0.5 and routes.tangent_at(edge, 9.1).y < -0.9:
			lane = edge
	assert_true(lane >= 0, "the lane of Lê Lợi")
	for dt: float in [0.0667, 0.267]:
		var at := Vector2(28.4448, -513.5549)
		var heading := Vector2(-0.4764, -0.8792)
		var goal := Vector2(22.92, -518.74)
		var bus: Array = [Vector2(30.4467, -512.0847), Vector2(-0.9452, 0.3264), 0.975, 2.8, Vector2.ZERO]
		# As in Traffic._steer_near_wide().
		var road := func(p: Vector2) -> bool: return routes.in_band(lane, p, 9.1) or routes.road_point(p).distance_to(p) < Traffic.NEAR_ROAD
		var from := at
		var speed := 0.0
		var least := INF
		var time := 0.0
		while time < 12.0 and at.distance_to(from) < 2.0:
			var to := CloseSteering.step(at, heading, speed, goal, 3.0, [bus], road, true, dt, body)
			if CloseSteering.comes_into(at, heading, body, to, bus, dt):
				to = [at, heading, 0.0]
			at = to[0]
			heading = to[1]
			speed = to[2]
			least = minf(least, WideVehicle.box_gap(at, heading, body, bus[0], bus[1], Vector2(bus[2], bus[3]) * 2.0))
			time += dt
		gut.p("steps of %.2f s: it is 2 m away after %.1f s, the least gap %.2f m" % [dt, time, least])
		assert_lt(time, 8.0, "steps of %.2f s: the scooter gets out" % dt)
		assert_gt(least, 0.0, "it does not touch the minibus")


## A scooter comes to the side of a car or a truck that turns and goes faster in its next step. A step of the scooter that comes_into()
## lets pass does not touch the car, also when the car makes its step after it. Before, the look had the car with its last heading:
## its rear corner came to the scooter in the turn (CI run 52283617217: a truck and a scooter 7 mm in each other).
func test_a_scooter_does_not_touch_the_corner_of_a_car_that_turns() -> void:
	const TICK := 0.1
	var body := Vector2(Traffic.BODY_SIZE.x, Traffic.BODY_SIZE.z)
	var routes := TrafficRoutes.load_file()
	var ways := WideWays.load_file()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var steps := 0
	var touches := 0
	var held := 0
	var least := INF
	var cars := 0
	for lane in int(routes.count):
		if cars >= 40:
			break
		if routes.is_hem(lane) or routes.length(lane) < 40.0 or not routes.ends_at_junction(lane):
			continue
		var car := WideVehicle.new()
		car.size = Vector3(1.9, 2.2, 5.6) if cars % 2 == 0 else Vector3(1.83, 1.78, 4.7)
		car.base = 3.0 if cars % 2 == 0 else 2.6
		car.kind_class = "car"
		car.cruise = 9.0
		car.chance = rng.randf
		if not car.start(routes, ways, lane, routes.length(lane) - 25.0):
			continue
		cars += 1
		var its := Vector2(car.size.x, car.size.z)
		var was := car.heading
		for i in 120:
			car.drive(TICK, [])
			var box: Array = [car.pos, car.heading, its.x / 2.0, its.y / 2.0, car.heading * car.moves, was.angle_to(car.heading) / TICK]
			was = car.heading
			if car.moves < 0.5:
				continue
			# The next step of the car.
			var tries: Array = []
			for k in 60:
				var heading := Vector2.from_angle(rng.randf() * TAU)
				var speed := rng.randf_range(0.5, 4.0)
				var from := car.pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.5, 1.2) * its.y
				if WideVehicle.box_gap(from, heading, body, box[0], box[1], its) < CloseSteering.LEAST:
					continue
				var to: Array = [from + heading * speed * TICK, heading, speed]
				if WideVehicle.box_gap(to[0], heading, body, box[0], box[1], its) > 0.6:
					continue
				steps += 1
				if CloseSteering.comes_into(from, heading, body, to, box, TICK):
					held += 1
				else:
					tries.append([to, from])
			car.drive(TICK, [])
			for one: Array in tries:
				var to: Array = one[0]
				# Not the ones that the car comes to where they are.
				if WideVehicle.box_gap(one[1], to[1], body, car.pos, car.heading, its) < CloseSteering.LEAST:
					continue
				var gap := WideVehicle.box_gap(to[0], to[1], body, car.pos, car.heading, its)
				least = minf(least, gap)
				touches += 1 if gap < 0.0 else 0
			was = car.heading
	gut.p("%d steps beside %d cars: %d are too near, %d touch, the least gap %.3f m" % [steps, cars, held, touches, least])
	assert_gt(steps, 3000)
	assert_eq(touches, 0, "no step touches the car after its own step")


## A car that rolls slowly into a junction stops when I ride past in front of it.
func test_a_slow_car_stops_before_my_way() -> void:
	var routes := TrafficRoutes.load_file()
	var ways := WideWays.load_file()
	var car := WideVehicle.new()
	car.size = Vector3(1.75, 1.47, 4.42)
	car.base = 2.6
	car.kind_class = "car"
	car.cruise = 8.0
	var started := false
	for lane in int(routes.count):
		if not routes.is_hem(lane) and routes.length(lane) > 80.0 and car.start(routes, ways, lane, 30.0):
			started = true
			break
	assert_true(started)
	for left: float in [0.4, 0.7, 1.2]:
		car.speed = 1.1
		# I come from the right at 4 m/s. My way goes "left" meters before the front of the car.
		var way := car.heading
		var right := Vector2(-way.y, way.x)
		var cross := car.pos + way * (car.size.z / 2.0 + left + Player.RIDE_RADIUS)
		var me := cross + right * 6.0
		var least := INF
		for i in 45:
			me -= right * 4.0 * DT
			car.drive(DT, [[me, -right, Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH), -right * 4.0, WideVehicle.ME, false]])
			least = minf(least, WideVehicle.box_gap(me, -right, Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH), car.pos, car.heading, Vector2(car.size.x, car.size.z)))
		gut.p("my way %.1f m before it: the least gap is %.2f m" % [left, least])
		assert_gt(least, 0.05, "my way %.1f m before the car" % left)


## I pass a truck, and its way turns across my line. It waits until I am past it, as a driver who looks into the mirror
## (PT-106, 2026-12-25: a mini truck turned left on Ba Cu while I passed it, and touched me).
func test_a_truck_that_turns_waits_for_me_when_i_pass_it() -> void:
	var routes := TrafficRoutes.load_file()
	var ways := WideWays.load_file()
	var mine := Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH)
	var turns := 0
	var touches: Array[String] = []
	var least := INF
	for lane in range(0, int(routes.count), 3):
		if turns >= 60:
			break
		if routes.is_hem(lane) or routes.length(lane) < 40.0:
			continue
		for behind: float in [6.0, 3.0]:
			var truck := WideVehicle.new()
			truck.size = Vector3(1.74, 2.0, 4.5)
			truck.base = 2.5
			truck.kind_class = "truck"
			truck.cruise = 7.0
			truck.chance = func() -> float: return 0.99
			if not truck.start(routes, ways, lane, routes.length(lane) - 24.0):
				break
			truck.speed = 4.5
			truck._extend()
			var way := truck.heading
			# The side of the turn within the next 30 m: -1 to the left, 1 to the right, and 0 for no turn.
			var turn := 0.0
			for m in range(4, 34, 2):
				var bend := way.angle_to(truck._t[truck._index(truck._u + m)])
				if absf(bend) > deg_to_rad(50.0):
					turn = signf(bend)
					break
			if turn == 0.0:
				break
			turns += 1 if behind == 6.0 else 0
			var right := Vector2(-way.y, way.x)
			var me := truck.pos + right * turn * 1.75 - way * behind
			var went := 0.0
			for i in 70:
				# I go straight on, at 20 km/h.
				me += way * 5.6 * DT
				var from := truck.pos
				truck.drive(DT, [[me, way, mine, way * 5.6, WideVehicle.ME, false]])
				went += from.distance_to(truck.pos)
				var gap := WideVehicle.box_gap(me, way, mine, truck.pos, truck.heading, Vector2(truck.size.x, truck.size.z))
				least = minf(least, gap)
				if gap < 0.0:
					touches.append("lane %d, from %.0f m behind: %.2f m" % [lane, behind, gap])
					break
			if went < 8.0:
				touches.append("lane %d, from %.0f m behind: it went %.1f m only" % [lane, behind, went])
	gut.p("%d turns; the least gap is %.2f m; %d faults: %s" % [turns, least, touches.size(), touches.slice(0, 12)])
	assert_gt(turns, 20, "turns to look at")
	assert_eq(touches.size(), 0, "no truck turns into me, and it goes on after me")


## A slow computer has steps of 0.27 s: a step is not longer than the free part of the arc (PT-90, 2026-12-26: a scooter turned
## out for a person, went 1.9 m in one step, and stood 0.6 m over the edge of the asphalt).
func test_a_long_step_ends_on_the_road() -> void:
	var road := func(p: Vector2) -> bool: return p.x < 1.6
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var looks := 0
	var out := 0
	var touches := 0
	for i in 400:
		var at := Vector2(random.randf_range(-0.6, 1.1), 0.0)
		var heading := Vector2(0.0, -1.0).rotated(random.randf_range(-0.2, 0.5))
		if not road.call(at + heading * CloseSteering.ALONG):
			continue
		var person := [Vector2(random.randf_range(-1.0, 1.2), random.randf_range(-4.5, -2.2)), Vector2(0.0, -1.0), 0.4, 0.4, Vector2.ZERO]
		var to := CloseSteering.step(at, heading, random.randf_range(3.0, 9.0), Vector2(1.2, -8.0), 11.0, [person], road, false, 0.2667)
		looks += 1
		out += 0 if road.call(to[0] + to[1] * CloseSteering.ALONG) else 1
		var size := Vector2(Traffic.BODY_SIZE.x, Traffic.BODY_SIZE.z)
		touches += 1 if WideVehicle.box_gap(to[0], to[1], size, person[0], person[1], Vector2(0.8, 0.8)) < 0.0 else 0
	assert_eq(out, 0, "steps of %d that end over the edge" % looks)
	assert_eq(touches, 0, "steps of %d that end in the person" % looks)


## PT-91 (CI run 51986953260, 2026-12-26): I rode against the stream, and a truck and I stood nose to nose for 60 s: it had no room
## to turn out, and I had none. Now it goes back a little for me too, as it does for each other rider who stands before it.
func test_a_truck_goes_back_when_i_stand_nose_to_nose_with_it() -> void:
	var routes := TrafficRoutes.load_file()
	var ways := WideWays.load_file()
	var mine := Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH)
	var truck := WideVehicle.new()
	truck.kind_class = "truck"
	truck.size = Vector3(1.9, 2.4, 5.0)
	truck.base = 2.8
	truck.cruise = 6.0
	truck.chance = func() -> float: return 0.5
	var lane := -1
	for edge in int(routes.count):
		if routes.name_of(edge) == "Ba Cu" and routes.length(edge) > 60.0 and truck.start(routes, ways, edge, 20.0):
			lane = edge
			break
	assert_true(lane >= 0, "a lane of Ba Cu")
	# Its way behind it starts where it started.
	for i in int(3.0 / DT):
		truck.drive(DT, [])
	truck.speed = 0.0
	var from := truck.pos
	var me := truck.pos + truck.heading * (truck.size.z / 2.0 + mine.y / 2.0 + 0.8)
	var bodies := [[me, -truck.heading, mine, Vector2.ZERO, WideVehicle.ME, false]]
	var most := 0.0
	var least := INF
	for i in int(20.0 / DT):
		truck.drive(DT, bodies)
		most = maxf(most, (from - truck.pos).dot(truck.heading))
		least = minf(least, WideVehicle.box_gap(me, -truck.heading, mine, truck.pos, truck.heading, Vector2(truck.size.x, truck.size.z)))
	assert_gt(most, 1.0, "the truck goes back for me")
	assert_gt(least, 0.3, "it does not touch me")
	# On foot I am not in its way for long: it waits.
	var again := WideVehicle.new()
	again.kind_class = "truck"
	again.size = truck.size
	again.base = truck.base
	again.cruise = 6.0
	again.chance = truck.chance
	assert_true(again.start(routes, ways, lane, 20.0))
	for i in int(3.0 / DT):
		again.drive(DT, [])
	again.speed = 0.0
	from = again.pos
	bodies = [[again.pos + again.heading * 3.6, again.heading, Vector2.ONE * Player.RADIUS * 2.0, Vector2.ZERO, WideVehicle.ME, false]]
	for i in int(10.0 / DT):
		again.drive(DT, bodies)
	assert_almost_eq((from - again.pos).length(), 0.0, 0.05, "for a person on foot it stands still")


## PT-106 (2026-12-26): I stood in front of a car on Ba Cu, and it went slowly around me and did not stop. The plan says that it
## stops. A car does not go around a person on foot: it stops and waits. When the person stands there for a long time, it goes back a little and then around them.
func test_a_car_stops_before_me_on_foot() -> void:
	var routes := TrafficRoutes.load_file()
	var ways := WideWays.load_file()
	var size := Vector2.ONE * Player.RADIUS * 2.0
	var tries := 0
	var round_me := 0
	for lane in int(routes.count):
		if routes.name_of(lane) != "Ba Cu" or routes.length(lane) < 90.0 or tries >= 12:
			continue
		var car := WideVehicle.new()
		car.size = Vector3(1.75, 1.47, 4.42)
		car.base = 2.6
		car.kind_class = "car"
		car.cruise = [3.0, 4.5, 6.0, 8.0][tries % 4]
		car.chance = func() -> float: return 0.5
		if not car.start(routes, ways, lane, 15.0):
			continue
		tries += 1
		for i in 15:
			car.drive(DT, [])
		var me: Vector2 = car._at(car._u + 45.0)
		var least := INF
		var stood := 0.0
		var past := 0.0
		for i in int(90.0 / DT):
			car.drive(DT, [[me, car.heading, size, Vector2.ZERO, WideVehicle.ME, false]])
			stood = maxf(stood, car.stands)
			least = minf(least, WideVehicle.box_gap(me, car.heading, size, car.pos, car.heading, Vector2(car.size.x, car.size.z)))
			if (car.pos - me).dot(car.heading) > car.size.z / 2.0:
				past = i * DT
				break
		gut.p("lane %d, %.1f m/s: it stands for %.1f s, the least gap %.2f m, past me after %.1f s; %s; %s" % [lane, car.cruise, stood, least, past, car.pass_why, car.last_why])
		assert_gt(stood, 10.0, "lane %d: the car stops before me and waits" % lane)
		assert_gt(least, 0.25, "lane %d: the car does not touch me" % lane)
		round_me += 1 if past > 0.0 else 0
	assert_gt(tries, 3, "some lanes of Ba Cu")
	assert_gt(round_me, tries / 2, "after a long time, most cars go around me")


## PT-98 (2026-12-27, 4 pictures in a second): in the junction at Bãi Trước, the front corner of a cyclo was 0.1 m from my scooter.
## It went back one time and then stood there for 60 s, because in a long step its time of standing began again.
func test_a_cyclo_goes_back_again_in_the_long_steps_of_a_slow_computer() -> void:
	var routes := TrafficRoutes.load_file()
	var ways := WideWays.load_file()
	var mine := Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH)
	var me := Vector2(116.42, 95.0)
	var front := Vector2(0.84, 0.54).normalized()
	# The lane of Quang Trung toward me, and the place on it 4 m before me.
	var lane := -1
	var at := 0.0
	var best := 3.0
	for sample: Array in routes.samples_in(me, 0.0, 12.0):
		var p := routes.point_at(int(sample[0]), float(sample[1]))
		if routes.tangent_at(int(sample[0]), float(sample[1])).dot(Vector2(0.15, -0.99)) > 0.9 and p.distance_to(Vector2(118.4, 101.0)) < best:
			best = p.distance_to(Vector2(118.4, 101.0))
			lane = int(sample[0])
			at = float(sample[1])
	assert_true(lane >= 0, "the lane of Quang Trung")
	var from := at
	for step: float in [1.0 / 30.0, 0.25]:
		var worst := 0.0
		var where := 0.0
		# My front end comes beside its front corner while it goes: the gap between us is 0 to 0.15 m.
		for k in 16:
			var cyclo := WideVehicle.new()
			cyclo.kind_class = "three"
			cyclo.size = Vector3(1.05, 1.75, 2.45)
			cyclo.base = 1.5
			cyclo.cruise = 2.5
			cyclo.chance = func() -> float: return 0.5
			from = at
			while from > 1.0 and not cyclo.start(routes, ways, lane, from):
				from -= 1.0
			assert_gt(from, 1.0, "it starts on the lane %d" % lane)
			while (me - cyclo.pos).dot(cyclo.heading) > 1.2:
				cyclo.drive(1.0 / 30.0, [])
			cyclo.speed = 0.0
			var left := Vector2(cyclo.heading.y, -cyclo.heading.x)
			var it := cyclo.pos + cyclo.heading * 1.12
			while WideVehicle.box_gap(it, front, mine, cyclo.pos, cyclo.heading, Vector2(cyclo.size.x, cyclo.size.z)) < k * 0.01:
				it += left * 0.005
			var bodies := [[it, front, mine, Vector2.ZERO, WideVehicle.ME, false]]
			var still := 0.0
			for i in int(40.0 / step):
				cyclo.drive(step, bodies)
				still = still + step if absf(cyclo.moves) < 0.01 else 0.0
				if still > worst:
					worst = still
					where = k * 0.01
				if cyclo.pos.distance_to(it) > 6.0 and cyclo.heading.dot(it - cyclo.pos) < 0.0:
					break
		gut.p("steps of %.2f s: it stands %.1f s at most, with %.2f m between us" % [step, worst, where])
		assert_lt(worst, 10.0, "it goes back again after some seconds")
