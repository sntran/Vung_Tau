extends GutTest
## Tests for the people who cross the street (plan 0038, R1 to R3): the way over a street (CrossingWay), the part of the
## road that a person closes for a rider (Crossing), and the traffic of three busy streets with people who cross.

const DT := 1.0 / 30.0
## A frame of a slow computer.
const LONG_DT := 0.2667
## Between two junctions: Ba Cu, Lê Hồng Phong, and Thùy Vân.
const PLACES := {"Ba Cu": Vector2(60.0, -560.0), "Lê Hồng Phong": Vector2(1480.0, -1030.0), "Thùy Vân": Vector2(2380.0, -80.0)}

var routes: TrafficRoutes
var ways: WideWays


func before_all() -> void:
	routes = TrafficRoutes.load_file()
	ways = WideWays.load_file()


## A street along x with these halves: [the middle, the half] each.
func _street(halves: Array) -> Array:
	return halves.map(func(one: Array) -> Array: return [Vector2(-100.0, one[0]), Vector2(100.0, one[0]), one[1], one[1], true, true])


func test_the_way_over_a_street() -> void:
	var over := CrossingWay.over(_street([[0.0, 6.0]]), Vector2(0.0, 7.5), Vector2(0.0, -1.0))
	assert_between((over.line as PackedVector2Array)[-1].y, -7.6, -6.9, "it ends on the other sidewalk")
	assert_eq(over.roads[0], 0)
	assert_eq(over.roads[-1], 0)
	assert_between(over.roads.count(2), 11, 13, "each point on the asphalt has its mark")
	# A street with a median of 3 m: one way over both halves.
	over = CrossingWay.over(_street([[0.0, 4.0], [11.0, 4.0]]), Vector2(0.0, 16.0), Vector2(0.0, -1.0))
	assert_between((over.line as PackedVector2Array)[-1].y, -5.6, -4.9, "it goes over the two halves")
	assert_eq(CrossingWay.over(_street([[0.0, 6.0]]), Vector2(0.0, 20.0), Vector2(0.0, -1.0)), {}, "the street is too far away")
	assert_eq(CrossingWay.over(_street([[0.0, 25.0]]), Vector2(0.0, 26.0), Vector2(0.0, -1.0)), {}, "the street is too wide")


## R1: a person does not wait for an empty street, but for a truck that comes, and for the scooter just in front.
## 2026-12-28, Lê Hồng Phong: a person crossed at the mouth of a side street. A scooter that turned there, a bicycle, and the person
## waited for each other for 235 s.
func test_nobody_crosses_at_the_mouth_of_a_side_street() -> void:
	for side: float in [-1.0, 1.0]:
		for from_mouth: Array in [[2.0, true], [-2.0, true], [6.0, true], [9.0, false], [-9.0, false]]:
			var parts := _street([[0.0, 6.0]])
			parts.append([Vector2(float(from_mouth[0]), 0.0), Vector2(float(from_mouth[0]), 40.0 * side), 3.0, 3.0, true, true])
			var over := CrossingWay.over(parts, Vector2(0.0, 7.5), Vector2(0.0, -1.0))
			assert_eq(over.is_empty(), bool(from_mouth[1]), "a side street at %.0f m on the side %.0f" % [from_mouth[0], side])
			parts[-1][3] = CrossingWay.HEM_HALF
			assert_eq(CrossingWay.over(parts, Vector2(0.0, 7.5), Vector2(0.0, -1.0)).is_empty(), absf(from_mouth[0]) < CrossingWay.HEM_HALF, "a hẻm")


func test_when_a_person_starts() -> void:
	var road := [Vector2(0.0, 6.0), Vector2(0.0, -6.0)]
	var scooter := [[Vector2(-20.0, 3.0), Vector2(8.0, 0.0)], [Vector2(18.0, -3.0), Vector2(-8.0, 0.0)]]
	assert_true(CrossingWay.may_start(road, 1.0, [], scooter), "scooters come from the two sides, and the person goes")
	assert_false(CrossingWay.may_start(road, 1.0, [], [[Vector2(-6.0, 4.5), Vector2(8.0, 0.0)]]), "a scooter is just in front")
	var truck := [Vector2(-20.0, 3.0), Vector2(8.0, 0.0), Vector3(1.8, 2.0, 5.0)]
	assert_false(CrossingWay.may_start(road, 1.0, [truck], []), "a truck comes")
	truck[0] = Vector2(-90.0, 3.0)
	assert_true(CrossingWay.may_start(road, 1.0, [truck], []), "the truck is far away")
	truck[0] = Vector2(9.0, 3.0)
	assert_true(CrossingWay.may_start(road, 1.0, [truck], []), "the truck went past")
	truck[1] = Vector2.ZERO
	truck[0] = Vector2(-5.0, 3.0)
	assert_true(CrossingWay.may_start(road, 1.0, [truck], []), "the truck stands")
	# PT-112, 2026-12-28: a person stood 34 s between a taxi at the curb and a scooter that came down from the sidewalk.
	var taxi := [Vector2(1.5, 4.0), Vector2.ZERO, Vector2.RIGHT, Vector3(1.75, 1.45, 4.4)]
	assert_false(CrossingWay.may_start(road, 1.0, [], [taxi]), "a taxi stands before the person")
	taxi[0] = Vector2(4.0, 4.0)
	assert_true(CrossingWay.may_start(road, 1.0, [], [taxi]), "a taxi stands beside the way")
	var standing := [Vector2(0.4, 2.7), Vector2.ZERO, Vector2.RIGHT, Vector3(0.7, 1.8, 1.9)]
	assert_true(CrossingWay.may_start(road, 1.0, [], [standing]), "the person goes around a scooter that stands")
	# In the street: only a wide vehicle that cannot stop.
	truck = [Vector2(-7.0, 3.0), Vector2(8.0, 0.0), Vector3(1.8, 2.0, 5.0)]
	assert_true(CrossingWay.must_stop(Vector2(0.0, 5.0), Vector2(0.0, -1.0), [truck]))
	assert_false(CrossingWay.must_stop(Vector2(0.0, 1.0), Vector2(0.0, -1.0), [truck]), "it goes past behind the person")


## A person who stands does not start before my scooter, when I cannot stop any more: PT-106, CI run 52621383948 (2026-12-29).
func test_a_person_lets_my_scooter_pass() -> void:
	var road := [Vector2(0.0, 6.0), Vector2(0.0, -6.0)]
	var size := Vector3(0.7, 1.7, 1.9)
	var touches := 0
	var waits := 0
	for speed: float in [3.0, 6.0, 8.0]:
		for line: float in [4.0, 3.0, 2.0]:
			for k in range(2, 40):
				# I come from the left, k m before the way of the person, and I brake when the person starts, 0.8 s later.
				var me := [Vector2(-k, line), Vector2(speed, 0.0), Vector2.RIGHT, size]
				if not CrossingWay.may_start(road, 1.2, [], [me]) or CrossingWay.comes_before_me(road[0], Vector2.UP, 1.2, me):
					waits += 1
					continue
				var mine := speed
				var time := 0.0
				var at := Vector2(-k, line)
				while time < 8.0:
					time += 0.05
					mine = mine if time < 0.8 else maxf(mine - 3.0 * 0.05, 0.0)
					at.x += mine * 0.05
					var person := Vector2(0.0, 6.0 - 1.2 * time)
					# A person goes around a scooter that stands (around()).
					if mine > 0.3 and WideVehicle.box_gap(at, Vector2.RIGHT, Vector2(size.x, size.z), person, Vector2.RIGHT, Vector2.ONE * Crossing.HALF * 2.0) < 0.05:
						touches += 1
						break
	assert_eq(touches, 0, "times that I touch the person who starts")
	assert_between(waits, 40, 200, "times that the person waits for me")
	assert_false(CrossingWay.comes_before_me(road[0], Vector2.UP, 1.2, []), "I am on foot")
	assert_false(CrossingWay.comes_before_me(road[0], Vector2.UP, 1.2, [Vector2(-1.0, 4.0), Vector2.ZERO, Vector2.RIGHT, size]), "I stand and wait")
	assert_false(CrossingWay.comes_before_me(road[0], Vector2.UP, 1.2, [Vector2(-28.0, 3.0), Vector2(8.0, 0.0), Vector2.RIGHT, size]), "I am far")


## A person goes around a scooter that stands in the street, on the shorter side.
func test_a_person_goes_around_a_scooter_that_stands() -> void:
	var way := Vector2(0.0, -1.0)
	var scooter := [Vector2(0.4, 2.0), Vector2.ZERO, Vector2(1.0, 0.0), Vector3(0.75, 1.6, 1.9)]
	var to := CrossingWay.around(Vector2(0.0, 5.0), way, 0.0, [scooter])
	assert_almost_eq(float(to[0]), 0.4 - 0.95 - 0.25 - 0.3, 0.02, "to the left, behind the scooter")
	assert_false(to[1])
	assert_true(CrossingWay.around(Vector2(0.0, 2.9), way, 0.0, [scooter])[1], "it stops before it touches the scooter")
	scooter[1] = Vector2(5.0, 0.0)
	assert_eq(CrossingWay.around(Vector2(0.0, 5.0), way, 0.0, [scooter]), [0.0, false], "the scooter goes on: the person keeps its line")


## A person who goes to the side does not step into the next scooter that stands across the way.
func test_a_person_does_not_step_into_a_scooter() -> void:
	var way := Vector2(0.0, -1.0)
	var scooter := [Vector2(1.2, 0.0), Vector2.ZERO, Vector2(0.53, -0.85).normalized(), Vector3(0.75, 1.6, 1.9)]
	var aside := 0.0
	for i in 60:
		aside = CrossingWay.step_aside(Vector2(aside, 0.0), way, aside, 1.5, 0.02, [scooter])
	assert_between(aside, 0.02, 0.6, "it goes to the side and stops before the scooter")
	assert_almost_eq(CrossingWay.step_aside(Vector2(aside, 0.0), way, aside, 0.0, 0.02, [scooter]), aside - 0.02, 0.001, "it can go away from it")


## A person who stepped aside does not go back to its line when a scooter comes there (Lê Hồng Phong, 2026-12-28: a touch of 0.04 m).
func test_a_person_does_not_step_into_the_way_of_a_scooter() -> void:
	var way := Vector2(0.0, 1.0)
	var comes := [Vector2(0.0, 6.0), Vector2(0.0, -9.0), Vector2(0.0, -1.0), Vector3(0.7, 1.4, 1.9)]
	var at := Vector2(-0.9, 0.0)
	assert_eq(CrossingWay.step_aside(at, way, 0.9, 0.0, 0.02, [comes]), 0.9, "it stays beside the way of the scooter")
	assert_almost_eq(CrossingWay.step_aside(at, way, 0.9, 1.5, 0.02, [comes]), 0.92, 0.001, "it can go away from it")
	comes[0] = Vector2(0.0, -1.5)
	assert_almost_eq(CrossingWay.step_aside(at, way, 0.9, 0.0, 0.02, [comes]), 0.88, 0.001, "the scooter is past: the person goes back to its line")
	comes[0] = Vector2(0.0, 15.0)
	assert_almost_eq(CrossingWay.step_aside(at, way, 0.9, 0.0, 0.02, [comes]), 0.88, 0.001, "the scooter is far away")


## A person stood in the road for a car, and the scooters go around: the person goes on behind the scooter that is near, and not
## before it. PT-109, 2026-12-28 (Lê Hồng Phong, day 53 of the traffic): a scooter at 35 km/h rode through one.
func test_a_person_goes_on_behind_a_scooter() -> void:
	var at := Vector2(0.0, 0.0)
	var way := Vector2(1.0, 0.0)
	var bike := Vector3(0.7, 1.2, 1.9)
	var down := Vector2(0.0, 1.0)
	assert_false(CrossingWay.may_go_on(at, way, 1.2, [[Vector2(1.0, -8.0), down * 9.6, down, bike]]), "it is on the next metre in 0.8 s")
	assert_true(CrossingWay.may_go_on(at, way, 1.2, [[Vector2(-1.2, -8.0), down * 9.6, down, bike]]), "it goes past behind me")
	assert_true(CrossingWay.may_go_on(at, way, 1.2, [[Vector2(1.0, -30.0), down * 9.6, down, bike]]), "it is far: it goes around me")
	assert_true(CrossingWay.may_go_on(at, way, 1.2, [[Vector2(1.0, 1.5), down * 9.6, down, bike]]), "it is past me")
	assert_true(CrossingWay.may_go_on(at, way, 1.2, [[Vector2(1.0, -4.0), Vector2.ZERO, down, bike]]), "it stands")


## R2: the rider goes behind the person: the closed part is longer in front of the person.
func test_no_step_into_a_scooter_that_creeps() -> void:
	var body := Vector3(0.7, 1.4, 1.9)
	var creeps := [[Vector2(0.0, 1.2), Vector2(0.8, 0.0), Vector2.RIGHT, body]]
	assert_false(CrossingWay.around(Vector2.ZERO, Vector2.DOWN, 0.0, creeps)[1], "it does not stand")
	assert_false(CrossingWay.steps_into(Vector2.ZERO, Vector2.DOWN, 0.2, creeps), "there is room")
	assert_true(CrossingWay.steps_into(Vector2(0.0, 0.4), Vector2.DOWN, 0.2, creeps))
	assert_false(CrossingWay.steps_into(Vector2(0.0, 2.0), Vector2.DOWN, 0.2, creeps), "it goes away from the scooter")


func test_the_part_of_the_road_that_a_person_closes() -> void:
	# The person is on the line of the rider, and walks to the right.
	var closed := Crossing.band(0.0, 1.0, 10.0, 8.0, 1.9, 0.375)
	assert_between(closed.x, -0.4, 0.2, "the way behind the person is open soon")
	assert_gt(closed.y, 3.0, "the way in front is closed")
	var other := Crossing.band(0.0, -1.0, 10.0, 8.0, 1.9, 0.375)
	assert_almost_eq(other.x, -closed.y, 0.001)
	assert_almost_eq(other.y, -closed.x, 0.001)
	closed = Crossing.band(0.0, 0.0, 10.0, 8.0, 1.9, 0.375)
	assert_almost_eq(closed.x, -closed.y, 0.001, "a person who stands closes the same on both sides")


## R3: the riders trust me while I walk evenly across the street, and not when I run, stop, or go back.
func test_an_even_walk() -> void:
	var way := Vector2(1.0, 0.0)
	var mine := Crossing.new()
	for i in 10:
		mine.add(Vector2(0.0, 1.4), 0.1)
	assert_true(mine.is_even(way), "even")
	mine.add(Vector2(0.0, 0.2), 0.1)
	assert_false(mine.is_even(way), "I stop")
	for i in 10:
		mine.add(Vector2(0.0, 1.0), 0.1)
	assert_true(mine.is_even(way), "even again")
	mine.add(Vector2(0.0, -1.0), 0.1)
	assert_false(mine.is_even(way), "I go back")
	for i in 10:
		mine.add(Vector2(0.0, 3.0), 0.1)
	assert_false(mine.is_even(way), "I run")
	for i in 10:
		mine.add(Vector2(1.2, 0.2), 0.1)
	assert_false(mine.is_even(way), "I walk along the street")
	# The first moment: nobody sounds the horn at me while I start to go over, also after I stood. When I stand or go back, they can.
	var starts := Crossing.new()
	starts.add(Vector2.ZERO, 0.1)
	assert_false(starts.goes_over(way), "I stand")
	starts.add(Vector2(0.0, 1.4), 0.5)
	assert_true(starts.goes_over(way), "I start")
	assert_false(starts.is_even(way), "the riders do not trust me yet")
	starts.add(Vector2(0.0, -1.4), 0.5)
	assert_false(starts.goes_over(way), "I go back")


## The place on the middle of the nearest street with a name, its direction, and the way over it.
func _crossing_at(at: Vector2, street: String) -> Dictionary:
	var near: Array = routes.samples_in(at, 0.0, 80.0).filter(func(one: Array) -> bool: return routes.name_of(one[0]) == street)
	near.sort_custom(func(a: Array, b: Array) -> bool:
		return routes.point_at(a[0], a[1]).distance_squared_to(at) < routes.point_at(b[0], b[1]).distance_squared_to(at))
	for sample: Array in near:
		var edge: int = sample[0]
		var s: float = sample[1]
		var p := routes.point_at(edge, s)
		var way := routes.tangent_at(edge, s)
		var out := Vector2(-way.y, way.x)
		var ends := _ends(p, out)
		if not ends.is_empty():
			return {"at": p, "way": way, "out": out, "from": ends[0], "to": ends[1], "height": routes.height_at(edge, s), "name": street, "edge": edge, "s": s}
	return {}


## The ends of the way of a person over the street at a place: 1.2 m outside the asphalt on the two sides (m along "out"), or [] where
## nobody crosses: along a side street or at its mouth (CrossingWay.MOUTH_M).
func _ends(p: Vector2, out: Vector2) -> Array:
	# To the two sides until the road ends.
	var ends := [0.0, 0.0]
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var d := 0.0
		var gone := 0.0
		while gone < 5.0 and d < 36.0:
			d += 0.25
			gone = gone + 0.25 if not routes.on_road(p + out * side * d) else 0.0
		if gone < 1.5:
			return []
		ends[i] = (d - gone) * side
	for sample: Array in routes.samples_in(p, 0.0, 40.0):
		var at := routes.point_at(sample[0], sample[1])
		var on_line := Geometry2D.get_closest_point_to_segment(at, p + out * float(ends[0]), p + out * float(ends[1]))
		# Each lane of a street with two directions has half of its asphalt.
		var asphalt := routes.half_of(sample[0]) * (1.0 if routes.is_oneway(sample[0]) else 2.0)
		if asphalt > CrossingWay.HEM_HALF and absf(routes.tangent_at(sample[0], sample[1]).dot(out)) >= CrossingWay.OTHER_WAY \
				and on_line.distance_to(at) < routes.half_of(sample[0]) + CrossingWay.MOUTH_M:
			return []
	return [float(ends[0]) + 1.2, float(ends[1]) - 1.2]


## A car waits for a person who crosses, and does not go around them. When it waited long and goes around, it comes back to its line
## (PT-92, 2026-12-29: cars and a xích lô stayed up to 7 m beside their line after a person, and locked a junction).
func test_a_car_stays_on_its_line_for_a_person() -> void:
	var lane := -1
	for edge in int(routes.count):
		if routes.name_of(edge) == "Ba Cu" and routes.length(edge) > 150.0 and not routes.is_oneway(edge):
			lane = edge
			break
	assert_true(lane >= 0, "a lane of Ba Cu")
	for stands: float in [2.0, 5.0, 40.0]:
		for side: float in [-0.6, 0.0, 0.6]:
			var car := WideVehicle.new()
			car.kind_class = "car"
			car.size = Vector3(1.75, 1.45, 4.4)
			car.base = 2.6
			car.cruise = 8.0
			car.chance = func() -> float: return 0.5
			assert_true(car.start(routes, ways, lane, 20.0))
			var its := car.heading
			var right := Vector2(-its.y, its.x)
			var person := car.pos + its * 25.0 + right * side
			var farthest := 0.0
			var clock := 0.0
			while clock < stands + 25.0:
				var body := [person, its, Vector2.ONE * Crossing.HALF * 2.0, Vector2.ZERO, -15, false, 0.0, true]
				car.drive(0.25, [body] if clock < stands + 5.0 else [])
				clock += 0.25
				farthest = maxf(farthest, absf(car.shift))
			var text := "a person who stands %.0f s, %.1f m beside the line" % [stands + 5.0, side]
			if stands < 10.0:
				assert_lt(farthest, 0.2, "the car waits on its line: " + text)
			assert_lt(absf(car.shift), 0.2, "at the end the car is on its line: " + text)
			assert_gt((car.pos - person).dot(its), 5.0, "the car goes on: " + text)


## A car that goes back waits for a person who walks behind it (PT-109, 2026-12-28: a car on Ba Cu went back into one).
func test_a_car_does_not_go_back_into_a_person() -> void:
	var car := WideVehicle.new()
	car.kind_class = "car"
	car.size = Vector3(1.75, 1.45, 4.4)
	car.base = 2.6
	car.cruise = 6.0
	car.chance = func() -> float: return 0.5
	var lane := -1
	for edge in int(routes.count):
		if routes.name_of(edge) == "Ba Cu" and routes.length(edge) > 60.0 and car.start(routes, ways, edge, 20.0):
			lane = edge
			break
	assert_true(lane >= 0, "a lane of Ba Cu")
	var least := INF
	var back := 0.0
	for dt: float in [DT, LONG_DT]:
		for behind: float in [0.4, 0.8, 1.2]:
			for start in range(0, 14, 2):
				var one := WideVehicle.new()
				one.kind_class = "car"
				one.size = car.size
				one.base = car.base
				one.cruise = 6.0
				one.chance = car.chance
				assert_true(one.start(routes, ways, lane, 20.0))
				for i in int(3.0 / DT):
					one.drive(DT, [])
				one.speed = 0.0
				var from := one.pos
				var right := Vector2(-one.heading.y, one.heading.x)
				var scooter := [one.pos + one.heading * (one.size.z / 2.0 + 1.3), -one.heading, Vector2(0.7, 1.9), Vector2.ZERO, 500, false]
				var line := one.pos - one.heading * (one.size.z / 2.0 + behind + Crossing.HALF)
				var most := 0.0
				for i in int(24.0 / dt):
					# The person comes from the side and walks behind the car.
					var person := line + right * (4.0 - 0.9 * (i * dt - start))
					var velocity := -right * 0.9
					one.drive(dt, [scooter, [person, one.heading, Vector2.ONE * Crossing.HALF * 2.0, velocity, -11, false, 0.0, true]])
					most = maxf(most, (from - one.pos).dot(right.orthogonal()))
					# A person of the game does not walk into a car that stands (CrossingWay.steps_into()).
					if one.moves < 0.0:
						least = minf(least, WideVehicle.box_gap(one.pos, one.heading, Vector2(one.size.x, one.size.z), person, one.heading, Vector2.ONE * 0.44))
				back = maxf(back, most)
	assert_gt(back, 1.0, "the car goes back for the scooter")
	assert_gt(least, 0.3, "the least gap to the person who walks behind it")


## A car that goes back waits for a rider who comes up behind it (PT-106, CI run 52476922298, 2026-12-29: a small truck went back
## into me at 7 km/h). The rider brakes late, and stops behind the car.
func test_a_car_does_not_go_back_into_a_rider_who_comes() -> void:
	var lane := -1
	var least := INF
	var back := 0.0
	var while_i_come := 0
	for dt: float in [DT, LONG_DT]:
		for speed: float in [2.0, 5.0, 9.0]:
			for start in range(0, 16, 2):
				var car := WideVehicle.new()
				car.kind_class = "truck"
				car.size = Vector3(1.6, 1.9, 4.2)
				car.base = 2.4
				car.cruise = 6.0
				car.chance = func() -> float: return 0.5
				if lane < 0:
					for edge in int(routes.count):
						if routes.name_of(edge) == "Ba Cu" and routes.length(edge) > 90.0 and car.start(routes, ways, edge, 50.0):
							lane = edge
							break
				if not car.start(routes, ways, lane, 50.0):
					assert_true(false, "the car starts on Ba Cu")
					return
				for i in int(3.0 / DT):
					car.drive(DT, [])
				car.speed = 0.0
				var from := car.pos
				var its := car.heading
				var stands := [car.pos + its * (car.size.z / 2.0 + 1.3), -its, Vector2(0.7, 1.9), Vector2.ZERO, 500, false]
				# I come at my speed, see the rear of the truck, brake, and stop 0.6 m behind it.
				var me := from - its * (car.size.z / 2.0 + speed * start + 0.6 + 0.95)
				for i in int(24.0 / dt):
					var gap := (car.pos - me).dot(its) - car.size.z / 2.0 - 0.95
					var mine := minf(speed, sqrt(2.0 * 3.0 * maxf(gap - 0.6, 0.0)))
					mine = minf(mine, maxf(gap - 0.6, 0.0) / dt)
					car.drive(dt, [stands, [me, its, Vector2(0.7, 1.9), its * mine, WideVehicle.ME, false]])
					if car.moves < 0.0 and mine > 1.0 and gap < 4.0:
						while_i_come += 1
					me += its * mine * dt
					least = minf(least, WideVehicle.box_gap(car.pos, car.heading, Vector2(car.size.x, car.size.z), me, its, Vector2(0.7, 1.9)))
					back = maxf(back, (from - car.pos).dot(its))
	assert_eq(while_i_come, 0, "steps in which the truck goes back while I come")
	assert_gt(back, 0.4, "the truck goes back for the scooter in front of it")
	assert_gt(least, 0.05, "the least gap to me")


## R2: 5 minutes with four people who cross each street again and again: no vehicle touches a person, most two-wheelers do not stop,
## and none sounds its horn.
func test_people_cross_three_busy_streets() -> void:
	for street: String in PLACES:
		if OS.get_environment("STREET") not in ["", street]:
			continue
		_five_minutes(street, 11, DT, false)


## The same with the long frames of a slow computer, and with a taxi that stops there again and again. PT-90 found these faults on
## 2026-12-26: a person walked into a scooter that crept, a scooter drove on through one that stood, and a scooter and a person
## waited for each other.
func test_long_frames_and_taxis() -> void:
	for first: int in [11, 32, 74, 111]:
		_five_minutes("Ba Cu", first, LONG_DT, true, Vector2(318.0, -696.0))


## Four people cross a street for 5 minutes. "first": the seed of the traffic, "dt": the time of a frame.
func _five_minutes(street: String, first: int, dt: float, with_taxis: bool, at := Vector2.INF) -> void:
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(routes, Content.traffic, {"seed": first, "view": false, "ways": ways}))
	t.minute = 1020.0
	t.preset = "low"
	var x := _crossing_at(PLACES[street] if at == Vector2.INF else at, street)
	var horns := [0]
	t.honked.connect(func(_at: Vector3) -> void: horns[0] += 1)
	var eye := Vector3(x.at.x, x.height, x.at.y) - Vector3(x.way.x, 0.0, x.way.y) * 25.0
	var people: Array = []
	for i in 4:
		# Each one has its own ends: beside the place, the mouth of a side street can be there (2026-12-26: a person stood in it).
		# 2026-12-28: a person waited in the middle of Chu Mạnh Trinh, and a scooter went through it.
		var along := (i - 1.5) * 7.0
		var ends := _ends((x.at as Vector2) + (x.way as Vector2) * along, x.out)
		while ends.is_empty():
			along += 1.0
			ends = _ends((x.at as Vector2) + (x.way as Vector2) * along, x.out)
		people.append({"along": along, "from": ends[0], "to": ends[1], "d": ends[0], "on": -1.0, "speed": 0.8 + 0.1 * i, "now": 0.0, "wait": i * 2.0, "goes_on": 0.0, "in": false, "times": 0, "stops": 0.0, "aside": 0.0})
	var place := func(q: Dictionary) -> Vector2: return (x.at as Vector2) + (x.way as Vector2) * float(q.along) + (x.out as Vector2) * float(q.d) \
			+ ((x.out as Vector2) * float(q.on)).orthogonal() * -float(q.aside)
	t.people_on_road = func(_at: Vector2, _radius: float) -> Array:
		var out: Array = []
		for i in people.size():
			if people[i]["in"]:
				out.append([place.call(people[i]), (x.out as Vector2) * float(people[i].on) * float(people[i].now), -11 - i])
		return out
	var taxi := {"id": -1, "at": 30.0, "stood": 0.0, "count": 0}
	var pairs := {}
	var pair := [0.0, ""]
	if with_taxis:
		# At a real place, TownPeople finds the sidewalk: here it is free.
		t.sidewalk = _free_sidewalk
		t.walkers = func(_at: Vector2, _radius: float) -> Array:
			return people.map(func(q: Dictionary) -> Array: return [place.call(q), (x.out as Vector2) * float(q.on) * float(q.now)])
	var least := [INF, ""]
	var near := []
	var stops := {}
	var seen := {}
	var from_s := 20.0
	for f in int((from_s + 300.0) / dt):
		var crosses := f * dt > from_s
		for q: Dictionary in people:
			if not crosses:
				break
			q.wait -= dt
			var here: Vector2 = place.call(q)
			var goal: float = q.to if q.on < 0.0 else q.from
			if not q["in"]:
				if q.wait <= 0.0:
					var road := [here + (x.out as Vector2) * float(q.on) * 1.2, here + (x.out as Vector2) * float(q.on) * (absf(goal - q.d) - 1.2)]
					if CrossingWay.may_start(road, q.speed, t.wide_near(here, 60.0), t.near(here, 60.0)):
						q["in"] = true
				q.now = q.speed if q["in"] else 0.0
			else:
				var before: float = q.now
				q.now = q.speed
				if CrossingWay.must_stop(here, (x.out as Vector2) * float(q.on), t.wide_near(here, 60.0)):
					q.now = 0.0
					q.stops += dt
				var around := CrossingWay.around(here, (x.out as Vector2) * float(q.on), q.aside, t.near(here, 7.0))
				q.aside = CrossingWay.step_aside(here, (x.out as Vector2) * float(q.on), q.aside, around[0], CrossingWay.ASIDE_SPEED * dt, t.near(here, CrossingWay.COMES_M))
				if around[1] or CrossingWay.steps_into(here, (x.out as Vector2) * float(q.on), float(q.now) * dt, t.near(here, 7.0)):
					q.now = 0.0
					q.stops += dt
				elif q.now > 0.0 and before == 0.0 and q.goes_on < CrossingWay.GO_ON_MOST_S \
						and not CrossingWay.may_go_on(here, (x.out as Vector2) * float(q.on), q.now, t.near(here, CrossingWay.COMES_M)):
					q.now = 0.0
					q.stops += dt
					q.goes_on += dt
				else:
					q.goes_on = 0.0
				q.d += q.on * q.now * dt
				if absf(goal - q.d) < 0.05 or (goal - q.d) * q.on < 0.0:
					q["in"] = false
					# The person starts the next way from this place: the way back to the first line in one frame was 1.44 m long, into a
					# scooter that stood there (2026-12-28).
					q.along += ((x.out as Vector2) * float(q.on)).orthogonal().dot(x.way) * -float(q.aside)
					q.on = -q.on
					q.aside = 0.0
					q.wait = 2.0
					q.times += 1
		t.update(eye, Vector3(x.way.x, 0.0, x.way.y), dt)
		t.sim.finish()
		if not crosses:
			continue
		if with_taxis:
			_call_taxis(t, x, taxi, f * dt, dt)
			pairs = _pairs(t, pairs, dt)
			for key: String in pairs:
				if float(pairs[key]) > float(pair[0]):
					pair = [pairs[key], "%s at %.0f s" % [key, f * dt]]
		for v: Dictionary in t.vehicles():
			var its := Vector2(v.pos.x, v.pos.z)
			for q: Dictionary in people:
				if not q["in"]:
					continue
				var here: Vector2 = place.call(q)
				if its.distance_squared_to(here) > 49.0:
					continue
				seen[v.id] = true
				var gap := WideVehicle.box_gap(its, v.heading, Vector2(v.size.x, v.size.z), here, v.heading, Vector2.ONE * 0.44)
				if gap < float(least[0]):
					least = [gap, "%s %d at %s, person at %s, %.1f s" % [TrafficView.VEHICLES[v.kind], v.id, its, here, f * dt]]
				if OS.get_environment("TRACE") != "" and gap < 0.15:
					var d: Traffic._Vehicle = t._cars[v.id]
					gut.p("%.2f s: %s %d gap %.2f, speed %.1f, wide_line %.2f, wide_speed %.1f, edge %d s %.1f, close %s, near_wide %s, wide %s, along %.2f side %.2f, person now %.2f, at %s, heading %s, blocked %.1f, held %s, person %s going %s" % [
							f * dt, TrafficView.VEHICLES[v.kind], v.id, gap, (v.vel as Vector2).length(), d.wide_line, d.wide_speed, d.edge, d.s, d.close, d.near_wide, v.wide,
							(here - its).dot(v.heading), (here - its).cross(v.heading), q.now, d.at, d.h_now, d.blocked, d.held, here, q.get("way", "")])
				# The gap when it goes past the person.
				var along := (here - its).dot(v.heading)
				if absf(along) < 0.3 and (v.vel as Vector2).length() > 0.5:
					near.append(gap)
				if not v.wide and (v.vel as Vector2).length() < 0.3 and along > 0.0 and along < 5.0 and absf((here - its).cross(v.heading)) < 1.5:
					stops[v.id] = stops.get(v.id, 0.0) + dt
	near.sort()
	for id: int in stops.keys():
		if float(stops[id]) < 0.5:
			stops.erase(id)
	var times: int = people.map(func(q: Dictionary) -> int: return q.times).reduce(func(a: int, b: int) -> int: return a + b)
	gut.p("%s (%s, %.0f m wide, frames of %.2f s): %d crossings, %.0f s of stops in the road; %d vehicles near, %d two-wheelers stopped, %d horns; the least gap %.2f m (%s); past a person: %d, the lowest tenth %.2f m, the middle %.2f m" % [
			street, x.name, x.from - x.to - 2.4, dt, times, people.map(func(q: Dictionary) -> float: return q.stops).max(), seen.size(), stops.size(), horns[0],
			least[0], least[1], near.size(), near[near.size() / 10] if not near.is_empty() else 0.0, near[near.size() / 2] if not near.is_empty() else 0.0])
	assert_gt(times, 20, "the people cross")
	assert_gt(float(least[0]), 0.0, "no vehicle touches a person: %s" % least[1])
	assert_lt(float(stops.size()), seen.size() * 0.3, "most two-wheelers do not stop")
	assert_eq(horns[0], 0, "no horn for a person who crosses")
	if with_taxis:
		gut.p("%d taxis, %d rides on the sidewalk; two vehicles in each other for %.1f s at most (%s)" % [taxi.count, t.sidewalk_rides, pair[0], pair[1]])
		# The rule of PT-90: at most 1 s. 2026-12-29, 33 starts: the longest 0.5 s (2 frames); two of 30 had 1.3 s before.
		assert_lt(float(pair[0]), 1.0, "no two vehicles stay in each other: %s" % pair[1])
		assert_lt(float(people.map(func(q: Dictionary) -> float: return q.stops).max()), 60.0, "nobody waits long in the road")
	t.close()


## A sidewalk of 50 m with nothing on it.
func _free_sidewalk(curb: Vector2, out: Vector2) -> Dictionary:
	var line := PackedVector2Array()
	for i in range(-25, 26):
		line.append(curb + out + out.orthogonal() * i)
	var roads := PackedByteArray()
	roads.resize(line.size())
	return {"line": line, "roads": roads, "things": []}


## A taxi stops at the place for 20 s, and 20 s later the next one.
func _call_taxis(t: Traffic, x: Dictionary, taxi: Dictionary, now: float, dt: float) -> void:
	if int(taxi.id) < 0:
		if now > float(taxi.at):
			taxi.id = t.call_taxi(int(x.edge), float(x.s), true, Vector3(x.way.x, 0.0, x.way.y))
			taxi.count += 1
			taxi.stood = 0.0
		return
	var wide := t.wide_of(int(taxi.id))
	if wide == null:
		taxi.id = -1
		taxi.at = now + 5.0
	elif wide.halted:
		taxi.stood += dt
		if float(taxi.stood) > 20.0:
			wide.go_on()
			taxi.id = -1
			taxi.at = now + 20.0


## The vehicles whose middles are nearer than 0.5 m, as in PT-90, and for how long (s).
func _pairs(t: Traffic, before: Dictionary, dt: float) -> Dictionary:
	var now := {}
	var cars: Array = t._cars.values()
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			if cars[i].at != Vector2.INF and cars[j].at != Vector2.INF and cars[i].at.distance_squared_to(cars[j].at) < 0.25:
				var key := "%d-%d" % [cars[i].id, cars[j].id]
				now[key] = float(before.get(key, 0.0)) + dt
	return now


## I stop in the middle of the street and go back 1.4 m, with the long frames of a slow computer. On foot I can stop at once, and a
## scooter keeps off my place now and my next place. Before, a vehicle came 0.02 m to 0.27 m into me in three of 100
## crossings (PT-109).
func test_nothing_touches_me_when_i_stand_in_the_street() -> void:
	const FRAME := 0.33
	const SEEDS := [51, 63, 69, 73]
	for first: int in SEEDS:
		var t := Traffic.new()
		add_child_autofree(t)
		t.setup(routes, Content.traffic, {"seed": first, "view": false, "ways": ways})
		t.minute = 1020.0
		t.preset = "low"
		var x := _crossing_at(PLACES["Lê Hồng Phong"], "Lê Hồng Phong")
		var on := 1.0
		var d: float = x.from
		var long := absf(float(x.from) - float(x.to))
		var rng := RandomNumberGenerator.new()
		rng.seed = first
		# The parts of my way: [speed over the street, seconds].
		var plan: Array = []
		var going := false
		var crossings := 0
		var mine := {}
		var least := INF
		var where := ""
		for f in int(170.0 / FRAME):
			var speed := 0.0
			if f * FRAME > 20.0:
				if plan.is_empty():
					on = -1.0 if crossings % 2 == 0 else 1.0
					d = x.from if on < 0.0 else x.to
					crossings += 1
					var part := rng.randf_range(0.3, 0.6)
					plan = [[0.0, 4.0], [1.4, long * part / 1.4], [0.0, rng.randf_range(3.0, 12.0)], [-1.4, 1.0], [0.0, 1.0],
							[1.4, (long * (1.0 - part) + 1.4) / 1.4]]
				speed = plan[0][0]
				var here: Vector2 = x.at + x.out * d
				var goes: Vector2 = x.out * on * signf(speed)
				# As a person: I look before I go, and I do not walk into a vehicle.
				if speed != 0.0 and not going:
					going = CrossingWay.may_start([here, here + goes * absf(speed) * float(plan[0][1])], absf(speed), t.wide_near(here, 60.0), t.near(here, 60.0))
				if speed != 0.0 and (not going or CrossingWay.steps_into(here, goes, absf(speed) * FRAME, t.near(here, 7.0))):
					speed = 0.0
				else:
					plan[0][1] -= FRAME
				if plan[0][1] <= 0.0:
					plan.pop_front()
					going = false
			d += on * speed * FRAME
			var me: Vector2 = x.at + x.out * d
			t.set_player(Vector3(me.x, x.height, me.y), Vector3(x.out.x, 0.0, x.out.y) * on * speed, false)
			t.update(Vector3(me.x, x.height + 1.6, me.y), Vector3(x.way.x, 0.0, x.way.y), FRAME)
			t.sim.finish()
			if f * FRAME < 24.0:
				continue
			for v: Dictionary in t.vehicles():
				var its := Vector2(v.pos.x, v.pos.z)
				if its.distance_squared_to(me) < 64.0:
					var gap := WideVehicle.box_gap(its, v.heading, Vector2(v.size.x, v.size.z), me, v.heading, Vector2.ONE * Player.RADIUS * 2.0)
					if speed != 0.0 and gap < 0.0:
						# I walked into it. In the game, its body stops me there.
						mine[v.id] = true
					if speed == 0.0 and gap < least and (v.vel as Vector2).length() > 0.3 and not mine.has(v.id):
						least = gap
						where = "%s %d after %.1f s" % [TrafficView.VEHICLES[v.kind], v.id, f * FRAME]
		assert_gt(crossings, 2)
		assert_gt(least, 0.0, "seed %d: the least gap is %.2f m, %s" % [first, least, where])
		t.close()


## The card (R4): each half of Thùy Vân is less than 5 m wide, and a thin line between them is not asphalt. It does not end my way.
## A step off the curb and back does not count, and my wait after it does not count in the next way.
func test_the_card_comes_also_over_a_street_with_two_halves() -> void:
	for frame: float in [1.0 / 60.0, 0.33]:
		var way := Crossing.new()
		var asphalt := func(x: float) -> bool: return x > 1.0 and x < 9.0 and not (x > 4.8 and x < 5.0)
		var cards := 0
		var x := 0.0
		while x < 1.6:
			cards += 1 if way.is_done(asphalt.call(x), Vector2(x, 0.0), true, frame) else 0
			x += 1.4 * frame
		while x > 0.0:
			cards += 1 if way.is_done(asphalt.call(x), Vector2(x, 0.0), false, frame) else 0
			x -= 1.4 * frame
		for i in int(30.0 / frame):
			cards += 1 if way.is_done(false, Vector2(x, 0.0), false, frame) else 0
		assert_eq(cards, 0, "no card at the curb")
		while x < 11.0:
			cards += 1 if way.is_done(asphalt.call(x), Vector2(x, 0.0), true, frame) else 0
			x += 1.4 * frame
		assert_eq(cards, 1, "one card for one way over, at %.0f frames in a second" % (1.0 / frame))


func test_a_rider_who_is_nearly_past_does_not_brake() -> void:
	# The person is 2 m to the right of the rider and walks to its line at 1.3 m/s.
	assert_true(Crossing.is_past_before(2.0, -1.3, 1.0, 6.0, 2.0, 0.35), "6 m/s, 1 m before the person: past in 0.6 s")
	assert_false(Crossing.is_past_before(2.0, -1.3, 8.0, 6.0, 2.0, 0.35), "8 m before the person: too late")
	assert_false(Crossing.is_past_before(0.5, -1.3, 1.0, 6.0, 2.0, 0.35), "the person is on its line")
	assert_false(Crossing.is_past_before(2.0, 1.3, 1.0, 6.0, 2.0, 0.35), "the person goes away: the band is for that")
	assert_false(Crossing.is_past_before(2.0, -1.3, 1.0, 1.0, 2.0, 0.35), "a rider who stands or creeps waits")
