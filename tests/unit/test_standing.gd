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


func _traffic(table: Dictionary = Content.traffic) -> Traffic:
	var t := Traffic.new()
	add_child_autofree(t)
	assert_true(t.setup(routes, table, {"seed": 5, "view": false, "ways": ways, "standing": standing}))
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


## A scooter goes past me on my right, and a parked car stands there in its line. It stays behind the car until I am past, or it is
## far enough before me, and then goes around the car. PT-91, 2026-12-27, day 7 of the traffic: it went across 4 m in front of me,
## slower than me, and I rode into its back. With no other car there, it went through the parked one.
func test_a_scooter_that_passes_me_beside_a_parked_car_does_not_cut_in_before_me() -> void:
	const TOP := 25.0 / 3.6
	const FRAME := 0.25
	var least := [INF, ""]
	var least_car := [INF, ""]
	var tried := 0
	var stays := 0
	var used := 0
	var times: Array[float] = []
	var nobody: Dictionary = Content.traffic.duplicate(true)
	for name: String in nobody.levels:
		for kind: String in nobody.levels[name]:
			if nobody.levels[name][kind] is float:
				nobody.levels[name][kind] = 0.0
	for i in standing.rows.size():
		var row := standing.rows[i]
		if used >= 8 or row.group >= 0 or routes.name_of(row.edge) != "Ba Cu" or row.s < 45.0 or routes.length(row.edge) < row.s + 20.0 \
				or not standing.is_there(i, 1000.0):
			continue
		used += 1
		for start: float in range(14, 38, 3):
			for behind: float in [-1.0, 1.0, 3.0]:
				var t := _traffic(nobody)
				t.minute = 1000.0
				var s: float = row.s - start
				var me := routes.point_at(row.edge, s)
				var f := routes.tangent_at(row.edge, s)
				# A new vehicle comes at 15 m or more from me.
				t.set_player(Vector3(me.x + 40.0, 0.0, me.y), Vector3.ZERO, true)
				t.update(Vector3(me.x, 1.6, me.y), Vector3(f.x, 0.0, f.y), FRAME)
				t.sim.finish()
				assert_true(t._still.has(i), "the vehicle stands there")
				var id := t.put("dream_100", row.edge, s - behind, -1)
				if id < 0:
					t.close()
					continue
				tried += 1
				var one: Traffic._Vehicle = t._cars[id]
				one.spread = 0.13
				one.pace = 1.0
				one.speed = t._speed_of(one)
				# It is beside me now, near the curb.
				var place := routes.point_at(row.edge, s - behind) + Vector2(-f.y, f.x) * 2.3
				t.sim.update(id, {"pos": place, "vel": f * one.speed})
				one.at = place
				var car: Traffic._Vehicle = t._still[i]
				var text := "I start %.0f m before the %s at %.0f m of lane %d, the scooter %.0f m behind me" % [start, row.kind, row.s, row.edge, behind]
				var goes_past := false
				var took := 0.0
				for k in int(40.0 / FRAME):
					for h in 15:
						if s < routes.length(row.edge) - 1.0:
							s += TOP / 60.0
							me = routes.point_at(row.edge, s)
							f = routes.tangent_at(row.edge, s)
						else:
							# At the end of the lane I am away.
							me = Vector2(5000.0, 5000.0)
						# vehicles() gives the places between two steps: the first ones are from before the new place.
						if k <= 2 or me.x > 4000.0 or not t._cars.has(id):
							continue
						for v: Dictionary in t.vehicles():
							var gap := WideVehicle.box_gap(me, f, Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH),
									Vector2(v.pos.x, v.pos.z), v.heading, Vector2(v.size.x, v.size.z))
							if gap < float(least[0]):
								least = [gap, text]
							var beside := WideVehicle.box_gap(car.at, car.h_now, Vector2(car.size.x, car.size.z),
									Vector2(v.pos.x, v.pos.z), v.heading, Vector2(v.size.x, v.size.z))
							if beside < float(least_car[0]):
								least_car = [beside, text]
					t.set_player(Vector3(me.x, 0.0, me.y), Vector3(f.x, 0.0, f.y) * TOP, true)
					t.update(Vector3(car.at.x, 1.6, car.at.y), Vector3(f.x, 0.0, f.y), FRAME)
					t.sim.finish()
					took += 0.0 if goes_past else FRAME
					goes_past = goes_past or not t._cars.has(id) or (one.at - car.at).dot(car.h_now) > 4.0
				stays += 0 if goes_past else 1
				times.append(took)
				t.close()
	times.sort()
	gut.p("the times to get past: middle %.1f s, 90 %% %.1f s, most %.1f s" % [times[times.size() / 2], times[times.size() * 9 / 10], times[-1]])
	gut.p("%d rides beside %d parked vehicles: the least gap to me %.2f m (%s), to the parked vehicle %.2f m (%s); %d scooters stay behind it" % [
			tried, used, least[0], least[1], least_car[0], least_car[1], stays])
	assert_gt(tried, 100)
	assert_gt(float(least[0]), 0.0, "it does not touch me: %s" % least[1])
	assert_gt(float(least_car[0]), 0.0, "it does not touch the parked vehicle: %s" % least_car[1])
	assert_eq(stays, 0, "each scooter goes on past the parked vehicle")


## PT-90, CI run 52112163484, 2026-12-27: at the corner of Đồ Chiểu, two scooters stood in each other for 14.9 s. In my probe of two
## hours of the game, nine pairs stayed for more than 1 s, up to 8.4 s: behind a parked car they went to the same open line.
func test_two_scooters_in_one_place_go_apart() -> void:
	var used := 0
	var tried := 0
	var slow: Array[String] = []
	for i in standing.rows.size():
		var row := standing.rows[i]
		if used >= 6 or row.group >= 0 or routes.name_of(row.edge) != "Ba Cu" or row.s < 45.0 or routes.length(row.edge) < row.s + 20.0 \
				or not standing.is_there(i, 1000.0):
			continue
		used += 1
		for start: float in [5.0, 12.0, 24.0]:
			for speed: float in [0.0, 7.0]:
				for beside: float in [0.0, 0.3]:
					var t := Quiet.new()
					add_child_autofree(t)
					assert_true(t.setup(routes, Content.traffic, {"seed": 3, "view": false, "ways": WideWays.load_file(), "standing": standing}))
					t.minute = 1000.0
					t.level = "town"
					var s: float = row.s - start
					var f := routes.tangent_at(row.edge, s)
					var at := routes.point_at(row.edge, s) + Vector2(-f.y, f.x) * 2.3
					t.update(Vector3(at.x, 1.6, at.y), Vector3(f.x, 0.0, f.y), DT)
					t.sim.finish()
					if not t._free_of_still(at, Traffic.VEHICLE_REACH + 0.5):
						t.close()
						continue
					tried += 1
					# They come at free places of the lane, and then go to this place.
					var ids: Array[int] = []
					for from in range(5, int(routes.length(row.edge)) - 5, 6):
						var id := t.put("dream_100", row.edge, float(from), -1) if ids.size() < 2 else -1
						if id >= 0:
							ids.append(id)
					assert_eq(ids.size(), 2, "two scooters")
					for k in 2:
						var one: Traffic._Vehicle = t._cars[ids[k]]
						one.at = at - f * 0.2 * k + Vector2(-f.y, f.x) * beside * k
						one.vel = f * speed
						one.h_now = f
						one.s = s
						t.sim.update(ids[k], {"pos": one.at, "vel": one.vel})
					var near := 0.0
					for step in int(8.0 / DT):
						t.update(Vector3(at.x, 1.6, at.y), Vector3(f.x, 0.0, f.y), DT)
						t.sim.finish()
						if t._cars.has(ids[0]) and t._cars.has(ids[1]) and (t._cars[ids[0]] as Traffic._Vehicle).at.distance_to((t._cars[ids[1]] as Traffic._Vehicle).at) < 0.5:
							near += DT
					if near > 1.3:
						slow.append("%.0f m before the %s at (%.0f, %.0f), %.0f m/s, %.1f m beside: %.1f s" % [start, row.kind, row.at.x, row.at.z, speed, beside, near])
					t.close()
	assert_eq(used, 6)
	assert_gt(tried, 40)
	assert_eq(slow, [] as Array[String], "each pair is apart in 1.3 s")


## PT-108, CI run 52112166395, 2026-12-27: my scooter stood in the middle of Ba Cu, and the traffic rode through it.
func test_the_traffic_goes_around_a_scooter_that_i_left() -> void:
	while routes.warm(Vector2(271.9, -664.6), 60.0):
		pass
	var edge := routes.lane_at(Vector2(271.9, -664.6), Vector2(-0.84, 0.54))
	assert_gt(edge, -1)
	var s := routes.along(edge, Vector2(271.9, -664.6))
	var f := routes.tangent_at(edge, s)
	# At the middle of the road, in the middle of the lane, and near the curb.
	for part: float in [-0.95, 0.0, 0.6]:
		var place := routes.point_at(edge, s) + Vector2(-f.y, f.x) * routes.half_of(edge) * part
		var t := _traffic()
		t.minute = 1000.0
		var at := Transform3D(Basis(Vector3(f.y, 0.0, -f.x), Vector3.UP, Vector3(f.x, 0.0, f.y)), Vector3(place.x, 8.9, place.y))
		var least := [INF, ""]
		var passed := {}
		var longest := 0.0
		var slow := ""
		t.leave(at)
		var eye := Vector3(place.x, 10.5, place.y) - Vector3(f.x, 0.0, f.y) * 12.0
		for step in int(150.0 / DT):
			t.update(eye, Vector3(f.x, 0.0, f.y), DT)
			t.sim.finish()
			if step * DT < 5.0:
				continue
			for v: Dictionary in t.vehicles():
				var there := Vector2(v.pos.x, v.pos.z)
				if there.distance_to(place) > 9.0:
					continue
				passed[v.id] = float(passed.get(v.id, 0.0)) + DT
				if passed[v.id] > longest:
					longest = passed[v.id]
					slow = "%s %d at %.1f %.1f, %.0f s" % [v.kind, v.id, there.x, there.y, step * DT]
				var gap := WideVehicle.box_gap(there, v.heading, Vector2(v.size.x, v.size.z), place, f, Vector2(Traffic.BODY_SIZE.x, Traffic.BODY_SIZE.z))
				if gap < least[0]:
					least = [gap, "%s at %.1f %.1f, %.0f s" % [v.kind, there.x, there.y, step * DT]]
		gut.p("LEFT %s: %d vehicles, the least gap %s, the longest time near it %.1f s: %s" % [place, passed.size(), least, longest, slow])
		assert_gt(passed.size(), 20)
		assert_gt(float(least[0]), 0.0, str(least))
		assert_lt(longest, 25.0, "nobody waits there for long: " + slow)
		t.take(at)
		t.update(eye, Vector3(f.x, 0.0, f.y), DT)
		t.sim.finish()
		assert_eq(t._left.size(), 0)
		t.close()
