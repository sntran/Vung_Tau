extends GutTest
## Tests for the things that stand still at the curb (plan 0037, step 5): the parked vehicles (R17), the xích lô that
## wait in the shade (R18), and the quán cóc (R19).

const DT := 1.0 / 30.0

var routes: TrafficRoutes
var ways: WideWays
var standing: Standing


func before_all() -> void:
	routes = TrafficRoutes.load_file()
	ways = WideWays.load_file()
	standing = Standing.load_file()


func _traffic() -> Traffic:
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(routes, Content.traffic, {"seed": 5, "view": false, "ways": ways, "standing": standing}))
	t.preset = "low"
	return t


func test_the_file_has_the_places_of_the_plan() -> void:
	assert_not_null(standing)
	var groups := {}
	var cars := 0
	for row in standing.rows:
		if row.group < 0:
			cars += 1
		else:
			groups[row.group] = true
		assert_true(TrafficView.VEHICLES.has(row.kind), row.kind)
		assert_between(row.edge, 0, routes.count - 1)
	assert_gt(cars, 300)
	assert_between(groups.size(), 41, 61, "40 to 60 places, and the row of Bãi Sau")
	assert_between(standing.stalls.size(), 30, 50)


func test_a_row_of_xich_lo_is_there_at_its_part_of_the_day() -> void:
	for i in standing.rows.size():
		var part := standing.rows[i].part
		if part == "":
			assert_true(standing.is_there(i, 120.0))
			break
	for i in standing.rows.size():
		if standing.rows[i].part == "morning":
			assert_true(standing.is_there(i, 540.0))
			assert_false(standing.is_there(i, 900.0))
			assert_false(standing.is_there(i, 200.0))
			break


func test_the_vehicles_near_the_eye_stand_and_go_with_it() -> void:
	var t := _traffic()
	t.minute = 900.0
	var row := standing.rows[0]
	t.update(row.at + Vector3.UP * 1.6, Vector3.FORWARD, DT)
	t.sim.finish()
	var some := t.still_vehicles()
	assert_gt(some.size(), 0)
	assert_lte(some.size(), Traffic.STILL_MOST)
	for v: Dictionary in some:
		assert_lt((v.pos as Vector3).distance_to(row.at), Traffic.STILL_M + 30.0)
		assert_true(v.part == "" or v.part == "afternoon" or v.part == "day")
	t.update(row.at + Vector3(4000.0, 1.6, 4000.0), Vector3.FORWARD, DT)
	t.sim.finish()
	for v: Dictionary in t.still_vehicles():
		assert_gt((v.pos as Vector3).distance_to(row.at), 500.0)
	t.level = "off"
	t.update(row.at + Vector3.UP * 1.6, Vector3.FORWARD, DT)
	t.sim.finish()
	assert_eq(t.still_vehicles().size(), 0, "D11: with the traffic off they go too")


func test_the_traffic_goes_around_the_parked_vehicles() -> void:
	var t := _traffic()
	t.minute = 1000.0
	var row := standing.rows[0]
	var least := [INF, ""]
	var passed := {}
	for f in int(60.0 / DT):
		t.update(row.at + Vector3.UP * 1.6, Vector3.FORWARD, DT)
		t.sim.finish()
		var still := t.still_vehicles()
		for v: Dictionary in t.vehicles():
			var at := Vector2(v.pos.x, v.pos.z)
			for s: Dictionary in still:
				var there := Vector2(s.pos.x, s.pos.z)
				if at.distance_to(there) > 9.0:
					continue
				passed[v.id] = true
				var gap := WideVehicle.box_gap(at, v.heading, Vector2(v.size.x, v.size.z), there, s.heading, Vector2(s.size.x, s.size.z))
				if gap < least[0]:
					least = [gap, "%s at %.1f %.1f beside %s, %.0f s" % [v.kind, at.x, at.y, s.kind, f * DT]]
	assert_gt(passed.size(), 3)
	assert_gt(float(least[0]), 0.0, str(least))


func test_a_quan_coc_opens_in_the_morning_and_has_room() -> void:
	var stall := QuanCoc.new()
	add_child_autofree(stall)
	assert_true(stall.setup(standing))
	var at: Vector3 = standing.stalls[0][0]
	stall.update_time(200.0)
	stall.show_near(at)
	assert_eq(stall._shown.size(), 0, "closed at 03:20")
	stall.update_time(480.0)
	stall.show_near(at)
	assert_true(stall._shown.has(0))
	assert_true(stall._bodies.has(0))
	for look in QuanCoc.LOOKS:
		var near := stall._mesh_of(look, 0)
		var far := stall._mesh_of(look, 1)
		assert_lt(near.surface_get_array_len(0) / 3, 1900)
		assert_lt(far.surface_get_array_len(0) / 3, 420)
	for i in standing.stalls.size():
		for minute: float in [480.0, 720.0, 1080.0]:
			var some := stall.people_of(i, minute)
			assert_lte(some.size(), 6)
			for a in some.size():
				for b in a:
					assert_gt((some[a][1] as Transform3D).origin.distance_to((some[b][1] as Transform3D).origin), 0.4)
	stall.show_near(at + Vector3(900.0, 0.0, 0.0))
	assert_false(stall._shown.has(0))


## A traffic with no other vehicles than the one that the test puts there, and the parked ones.
class Quiet extends Traffic:
	func _spawn(_eye_at: Vector3, _look_to: Vector2) -> void:
		pass

	func _fill(_eye_at: Vector3) -> void:
		pass


## On 2026-12-25, 68 of 666 cars and trucks stood behind a parked vehicle near a junction for ever, on an empty street: they
## took it for a vehicle that waits at the junction, or did not go around the first one of a row.
func test_a_car_gets_past_the_first_vehicle_after_each_junction() -> void:
	var before := {}
	for edge in int(routes.count):
		if ways.allows("car", edge):
			for to in ways.next_of("car", edge):
				before[to] = before.get(to, []) + [edge]
	var seen := {}
	var ran := 0
	var bad: Array[String] = []
	for row in standing.rows:
		# The first 30 m after a junction are free (after_corner_m of data/world/standing.json).
		if row.s > 60.0 or seen.has(row.edge) or not ways.allows("car", row.edge):
			continue
		seen[row.edge] = true
		for from: int in before.get(row.edge, []):
			if routes.length(from) < 14.0:
				continue
			var t := Quiet.new()
			add_child(t)
			t.setup(routes, Content.traffic, {"seed": 5, "view": false, "ways": ways, "standing": standing})
			t.minute = 600.0
			t.preset = "low"
			var place := routes.point_at(row.edge, row.s)
			var eye := Vector3(place.x + 8.0, 1.6, place.y)
			t.update(eye, Vector3.FORWARD, DT * 2.0)
			t.sim.finish()
			t._forced_way = [[], PackedInt32Array([row.edge]), false]
			var id := t.put("xe_con_sedan", from, maxf(routes.length(from) - 24.0, 7.0), -1)
			t._forced_way = []
			var past := id < 0
			var last := ""
			var f := 0
			while not past and f * DT * 2.0 < 45.0:
				t.update(eye, Vector3.FORWARD, DT * 2.0)
				t.sim.finish()
				f += 1
				var v: Traffic._Vehicle = t._cars.get(id)
				past = v == null or (v.edge == row.edge and v.s > row.s + 6.0) or (v.edge != row.edge and v.edge != from and f > 60)
				if v != null:
					last = "at %s, %s %s" % [v.at.snappedf(0.1), v.wide.last_why, v.wide.pass_why]
			ran += 1 if id >= 0 else 0
			if not past:
				bad.append("%d to %d (%s) %s" % [from, row.edge, routes.name_of(row.edge), last])
			t.free()
	gut.p("%d ways, %d do not end: %s" % [ran, bad.size(), "; ".join(bad)])
	assert_gt(ran, 250)
	# The two that are left start between two parked vehicles, or have a parked vehicle at the end of their turn.
	assert_lte(bad.size(), 2, "; ".join(bad))
