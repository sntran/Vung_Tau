extends GutTest
## Tests for the groups that wait for a taxi (plan 0038, step 3, R8 to R10): the places, the hours, the talk, and a taxi
## that comes to the curb, stands there, and drives away in the traffic.

const DT := 1.0 / 30.0

var routes: TrafficRoutes
var ways: WideWays
var places: Array


func before_all() -> void:
	routes = TrafficRoutes.load_file()
	ways = WideWays.load_file()
	places = JSON.parse_string(FileAccess.get_file_as_string(TaxiGroups.PLACES)).places


func test_the_places() -> void:
	var kinds := {}
	for place: Dictionary in places:
		kinds[place.kind] = int(kinds.get(place.kind, 0)) + 1
		var car := Vector2(place.car[0], place.car[2])
		var heading := Vector2(place.car[3], place.car[4])
		var group := Vector2(place.group[0], place.group[2])
		var lane := int(place.car[5])
		assert_true(ways.allows("car", lane), "%s: a car may go there" % place.street)
		assert_lt(routes.point_at(lane, float(place.car[6])).distance_to(car), 4.5, "%s: the car stands beside its lane" % place.street)
		assert_gt(routes.tangent_at(lane, float(place.car[6])).dot(heading), 0.95)
		assert_false(routes.on_road(group), "%s: the group stands on the sidewalk at %s" % [place.street, group])
		var side := Vector2(-heading.y, heading.x)
		assert_between((group - car).dot(side), 1.0, 4.5, "the group stands on the side of the doors")
	for kind: String in ["bus", "hotel", "beach", "restaurant"]:
		assert_gte(int(kinds.get(kind, 0)), 2, kind)


func test_the_hours() -> void:
	var groups := TaxiGroups.new()
	groups._config = JSON.parse_string(FileAccess.get_file_as_string(TaxiGroups.FILE))
	assert_eq(groups.share("bus", 120.0), 0.0, "nobody waits at 02:00")
	assert_eq(groups.share("beach", 1020.0), 1.0, "at 17:00 people go home from the beach")
	assert_gt(groups.share("restaurant", 1140.0), groups.share("restaurant", 900.0))
	groups.free()


## The talk of the plan, each line with its voice.
func test_the_talk() -> void:
	for i in TaxiGroups.LINES:
		var id: String = TaxiGroups.TALK % (i + 1)
		var line := Content.line(id)
		assert_false(line.is_empty(), id)
		assert_eq(line.speaker == "taxi_driver", (i + 1) in TaxiGroups.DRIVER_LINES, id)
		assert_not_null(Content.clip_stream(id), id)


## A taxi comes from a hidden place to the curb, stands there, and drives away. It touches nothing.
func test_a_taxi_stops_and_goes() -> void:
	for want: String in ["beach", "hotel", "bus", "restaurant"]:
		var place: Dictionary = places.filter(func(one: Dictionary) -> bool: return one.kind == want)[1]
		var car := Vector2(place.car[0], place.car[2])
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, Content.traffic, {"seed": 5, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		var eye := Vector3(place.group[0], float(place.group[1]) + 1.6, place.group[2])
		var ahead := Vector3(place.car[3], 0.0, place.car[4])
		var least := [INF, ""]
		var id := -1
		var halted := 0.0
		var stopped_at := Vector2.ZERO
		var came := -1.0
		var left := -1.0
		var was := ""
		for f in int(180.0 / DT):
			var now := f * DT
			if now > 15.0 and id < 0:
				id = t.call_taxi(int(place.car[5]), float(place.car[6]), true, ahead)
			t.update(eye, ahead, DT)
			t.sim.finish()
			if id < 0:
				continue
			var taxi := t.wide_of(id)
			if taxi == null:
				gut.p("the taxi %d went away at %.1f s, at %s" % [id, now, was])
				break
			was = "%s, on %d, s %.1f" % [taxi.pos, t._cars[id].edge, t._cars[id].s]
			if OS.get_environment("TRACE") == want and f % 15 == 0:
				gut.p("%.1f s: %s, speed %.1f, %s" % [now, was, taxi.speed, taxi])
			if taxi.halted:
				if came < 0.0:
					came = now
					stopped_at = taxi.pos
				halted += DT
				if halted > 15.0:
					taxi.go_on()
			elif came >= 0.0 and taxi.pos.distance_to(stopped_at) > 20.0:
				left = now
				break
			for v: Dictionary in t.vehicles():
				var at := Vector2(v.pos.x, v.pos.z)
				if v.id == id or at.distance_squared_to(taxi.pos) > 64.0:
					continue
				var gap := WideVehicle.box_gap(taxi.pos, taxi.heading, Vector2(taxi.size.x, taxi.size.z), at, v.heading, Vector2(v.size.x, v.size.z))
				if gap < float(least[0]):
					least = [gap, "%s %d at %s, %.1f s" % [TrafficView.VEHICLES[v.kind], v.id, at, now]]
		gut.p("%s, %s: called %s, it came at %.0f s, %.2f m from its place, and left at %.0f s; the least gap %.2f m (%s)" % [
				want, place.street, id >= 0, came, stopped_at.distance_to(car), left, least[0], least[1]])
		assert_gt(came, 0.0, "%s: a taxi comes" % want)
		assert_lt(stopped_at.distance_to(car), 1.6, "%s: it stops at the place" % want)
		assert_gt(left, 0.0, "%s: it drives away" % want)
		assert_gte(float(least[0]), 0.0, "%s: nothing touches it: %s" % [want, least[1]])


## A taxi that comes too late for its group does not stand at the place for ever: it goes past.
func test_a_taxi_that_comes_too_late_goes_past() -> void:
	var place: Dictionary = places.filter(func(one: Dictionary) -> bool: return one.kind == "beach")[1]
	var car := Vector2(place.car[0], place.car[2])
	for let_go: bool in [false, true]:
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, Content.traffic, {"seed": 5, "view": false, "ways": ways}))
		t.minute = 1020.0
		t.preset = "low"
		var eye := Vector3(place.group[0], float(place.group[1]) + 1.6, place.group[2])
		var ahead := Vector3(place.car[3], 0.0, place.car[4])
		var id := -1
		var halted := 0.0
		var nearest := INF
		for f in int(120.0 / DT):
			if f * DT > 15.0 and id < 0:
				id = t.call_taxi(int(place.car[5]), float(place.car[6]), true, ahead)
				if let_go:
					TaxiGroups.let_go(t, id)
			t.update(eye, ahead, DT)
			t.sim.finish()
			var taxi := t.wide_of(id) if id >= 0 else null
			if taxi != null:
				halted += DT if taxi.halted else 0.0
				nearest = minf(nearest, taxi.pos.distance_to(car))
		gut.p("the group has forgotten it: %s; the taxi came to %.1f m and stood for %.0f s" % [let_go, nearest, halted])
		assert_lt(nearest, 8.0, "it comes along the street")
		if let_go:
			assert_eq(halted, 0.0, "it goes past")
		else:
			assert_gt(halted, 20.0, "it waits for its guests")


## A car stands at the curb at the stop place: the taxi stops in the road beside it, and does not wait behind it.
func test_a_taxi_stops_beside_a_parked_car() -> void:
	var standing := Standing.load_file()
	var lane := -1
	var at := 0.0
	for i in standing.rows.size():
		var row := standing.rows[i]
		if row.part == "" and routes.half_of(row.edge) >= 2.9 and ways.allows("car", row.edge) and row.s > 40.0:
			lane = row.edge
			at = row.s
			break
	assert_gt(lane, -1, "a car stands at a lane of 3 m")
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(routes, Content.traffic, {"seed": 5, "view": false, "ways": ways, "standing": standing}))
	t.minute = 600.0
	t.preset = "low"
	var place := routes.point_at(lane, at)
	var ahead := routes.tangent_at(lane, at)
	var eye := Vector3(place.x - ahead.y * 6.0, 1.6, place.y + ahead.x * 6.0)
	var id := -1
	var taxi: WideVehicle
	var least := INF
	for f in int(120.0 / DT):
		if f * DT > 5.0 and id < 0:
			id = t.call_taxi(lane, at, true, Vector3(ahead.x, 0.0, ahead.y))
		t.update(eye, Vector3(ahead.x, 0.0, ahead.y), DT)
		t.sim.finish()
		taxi = t.wide_of(id) if id >= 0 else null
		if taxi == null:
			continue
		for car: Dictionary in t.still_vehicles():
			least = minf(least, WideVehicle.box_gap(taxi.pos, taxi.heading, Vector2(taxi.size.x, taxi.size.z),
					Vector2(car.pos.x, car.pos.z), car.heading, Vector2(car.size.x, car.size.z)))
		if taxi.halted:
			break
	assert_not_null(taxi, "a taxi comes")
	if taxi != null:
		assert_true(taxi.halted, "it stops: %s, %s" % [taxi.pos, taxi.last_why])
		assert_lt(taxi.pos.distance_to(place), 3.5, "it stops beside the parked car")
	assert_gt(least, 0.1, "it does not touch the parked car")
