extends GutTest
## Tests for the vehicles of the traffic (plan 0032, D8, R6): TrafficView.
##
## The riders of the traffic come from World (rider_1 to rider_6). The tests
## use a person of the showcase in their place when those files are not in
## the game yet.

var view: TrafficView


func _riders() -> Array[String]:
	var out: Array[String] = []
	for id: String in TrafficView.RIDERS:
		if ResourceLoader.exists(WorldModel.ROOT + id + ".far.glb"):
			out.append(id)
	if out.is_empty():
		out.append("sitter_1")
	return out


func before_each() -> void:
	view = TrafficView.new()
	add_child_autofree(view)
	assert_true(view.setup(TrafficView.VEHICLES, _riders(), 40))


## A vehicle each 4 m along +x from 2 m, with the eye at the origin.
func _line(count: int, wheel := 0.0) -> Array:
	var out := []
	for i in count:
		var at := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(2.0 + 4.0 * i, 0.0, 0.0))
		out.append({"kind": i % TrafficView.VEHICLES.size(), "rider": i % view.rider_ids.size(),
				"paint": Color(0.8, 0.2, 0.2), "at": at, "wheel": wheel})
	return out


func test_the_nearest_vehicles_have_meshes_and_the_others_cards() -> void:
	view.show_vehicles(_line(30), Vector3.ZERO, "low")
	var counts := view.counts()
	assert_eq(counts.meshes, TrafficView.MESH_COUNT.low)
	assert_eq(counts.cards, 30 - TrafficView.MESH_COUNT.low)
	# Each vehicle has a person: as a mesh or as a card. The driver of a wide vehicle is in its own parts and in its card.
	assert_eq(counts.rider_meshes, counts.meshes, "a near vehicle has its person")
	if view.rider_ids[0] == "sitter_1":
		pending("the riders of World are not in the game yet: the person in their place has no card")
	else:
		assert_eq(counts.rider_cards, counts.cards, "a far vehicle has its person")
	# The eye is on the ground: a patch shows to 61 m, and that of a wide vehicle to 89 m.
	var patches := _line(30).filter(func(v: Dictionary) -> bool:
		var far: float = TrafficView.WIDE_PATCH_FAR if WideModel.has(TrafficView.VEHICLES[v.kind]) else TrafficView.PATCH_FAR
		return v.at.origin.length_squared() < far).size()
	assert_eq(counts.patches, patches, "each vehicle near me has a patch on Low (the traffic casts no shadow)")
	assert_between(patches, 15, 29)
	# The nearest ones: the first five of the line.
	assert_eq(view.mesh_vehicles(), [0, 1, 2, 3, 4])


func test_the_traffic_keeps_the_budget_of_low() -> void:
	# D11: the traffic adds at most 40 draw calls and 40 000 triangles on Low. Plan 0037, R14: the
	# vehicles of 40 lines of a main street and of a street at the sea, with their persons and their goods.
	var numbers := RandomNumberGenerator.new()
	numbers.seed = 5
	var most := [0, 0]
	for n in 40:
		var line := _line(40)
		for v: Dictionary in line:
			var id := TrafficTable.pick_vehicle(Content.traffic, numbers.randf(), ["main", "coast"][n % 2], 1020.0)
			v.kind = TrafficView.VEHICLES.find(id)
			if WideModel.has(id):
				v["goods"] = TrafficTable.pick_goods(Content.traffic.vehicles[id], WideModel.goods_of(id).map(func(one: Dictionary) -> float: return one.part),
						false, numbers.randf(), numbers.randf())
			else:
				v["with"] = TrafficTable.pick_with(Content.traffic, WideModel.people_of(TrafficView.WITH), 1020.0, numbers.randf(), numbers.randf())
		view.show_vehicles(line, Vector3.ZERO, "low")
		var cost := view.cost()
		most = [maxi(most[0], cost.draw_calls), maxi(most[1], cost.triangles)]
		assert_lte(cost.draw_calls, 40, "draw calls: %s" % cost)
		assert_lte(cost.triangles, 40000, "triangles: %s" % cost)
		assert_eq(cost.shadow_casters, 0, "on Low the traffic casts no shadow (a patch in its place)")
	gut.p("at most %d draw calls and %d triangles" % most)


## Plan 0037, R2: only the vehicles near the eye cast the shade of the sun on Low, each with four boxes.
func test_the_near_vehicles_cast_the_shade_of_the_sun() -> void:
	var before := SunShade.mode
	SunShade.mode = "off"
	view.show_vehicles(_line(40), Vector3.ZERO, "low")
	assert_eq(view.cost().shade_triangles, 0, "no shade: no shapes")
	SunShade.mode = "on"
	var near := 0
	for v: Dictionary in _line(40):
		if (v.at as Transform3D).origin.length() < SunShade.PEOPLE_M:
			near += 12 if TrafficView.CLOSED.has(TrafficView.VEHICLES[v.kind]) else 48
	view.show_vehicles(_line(40), Vector3.ZERO, "low")
	SunShade.mode = before
	assert_gt(near, 0)
	assert_eq(view.cost().shade_triangles, near, "four boxes for each near vehicle with its rider, and one for a car")
	assert_eq(view.cost().shadow_casters, 0, "the vehicles do not cast with their own meshes")


func test_on_low_a_vehicle_with_its_rider_has_at_most_the_triangles_of_the_level_low() -> void:
	# D11, PT-69: on Low the vehicles with meshes have the level "low" of
	# tools/world/low_level.py (report 0035, D-0035-12).
	# Plan 0037, R13 and R16: with one more person, or with goods, it has some more.
	assert_lte(view.mesh_triangles("low") + TrafficView.CARD_TRIANGLES, TrafficView.LOW_MESH_TRIANGLES, "a motorbike on Low")
	for kind in TrafficView.VEHICLES.size():
		if WideModel.has(TrafficView.VEHICLES[kind]):
			for goods in range(-1, WideModel.goods_of(TrafficView.VEHICLES[kind]).size()):
				# Plan 0038, R12: the full xe lam is a rare sight, one at a time. It has the limit of six persons on a scooter.
				var full: bool = goods >= 0 and str(WideModel.goods_of(TrafficView.VEHICLES[kind])[goods].name) == "people"
				assert_lte(view.triangles_of("low", {"kind": kind, "goods": goods}), TrafficView.LOW_MESH_TRIANGLES + TrafficView.LOW_WITH_TRIANGLES[5] if full else TrafficView.LOW_WIDE_TRIANGLES,
						"%s with the goods %d on Low" % [TrafficView.VEHICLES[kind], goods])
	var scooter: Array = [{"kind": 0, "rider": 0, "paint": Color.WHITE, "at": Transform3D(Basis(), Vector3(0.0, 0.0, 4.0)), "wheel": 0.0}]
	view.show_vehicles(scooter, Vector3.ZERO, "low")
	var alone := int(view.cost().triangles)
	assert_lte(alone, TrafficView.LOW_MESH_TRIANGLES, "a motorbike with its rider on Low")
	# Plan 0038, section 7: 3 900 triangles for three persons, 4 800 for four, and 6 500 for six.
	for with in WideModel.people_of(TrafficView.WITH).size():
		var row: Dictionary = WideModel.people_of(TrafficView.WITH)[with]
		scooter[0]["with"] = with
		view.show_vehicles(scooter, Vector3.ZERO, "low")
		assert_between(int(view.cost().triangles) - alone, 1, TrafficView.LOW_WITH_TRIANGLES[int(row.count)], "%s with the rider" % row.name)
	assert_gt(view.mesh_triangles("medium"), view.mesh_triangles("low"), "the other presets keep their levels")
	view.show_vehicles(_line(60), Vector3.ZERO, "low")
	assert_eq(int(view.counts().meshes), TrafficView.MESH_COUNT.low)
	assert_lte(int(view.cost().triangles), TrafficView.MESH_COUNT.low * TrafficView.LOW_MESH_TRIANGLES + 55 * TrafficView.CARD_TRIANGLES,
			"the traffic of Low: %s" % view.cost())


func test_with_a_budget_of_triangles_only_the_nearest_vehicles_that_fit_have_meshes() -> void:
	# D11, PT-69 (old_center_streets in CI: 300 406 triangles with the five
	# meshes of Low): with a budget of triangles, the nearest vehicles have
	# meshes while their triangles and the cards of the others fit in it.
	var one := view.mesh_triangles("low")
	assert_gt(one, 0, "a vehicle with meshes has triangles")
	var line := _line(30)
	for i in line.size():
		line[i].kind = i % 3
	for budget: int in [0, one - 1, one + 400, 3 * one + 400, 100000]:
		view.show_vehicles(line, Vector3.ZERO, "low", budget)
		var counts := view.counts()
		var expected := mini(TrafficView.MESH_COUNT.low, maxi(0, (budget - 30 * TrafficView.CARD_TRIANGLES) / one))
		assert_eq(int(counts.meshes), expected, "a budget of %d triangles: %s" % [budget, counts])
		assert_eq(int(counts.meshes) + int(counts.cards), 30, "each vehicle shows")
		if budget >= 30 * TrafficView.CARD_TRIANGLES:
			assert_lte(int(view.cost().triangles), budget, "a budget of %d triangles: %s" % [budget, view.cost()])
	# Plan 0037, R13: a person behind the rider of the nearest one takes her triangles from the others.
	line[0]["with"] = 0
	var two: int = view.triangles_of("low", line[0])
	assert_gt(two, one, "two people have more triangles than one")
	view.show_vehicles(line, Vector3.ZERO, "low", one + two + 30 * TrafficView.CARD_TRIANGLES)
	assert_eq(int(view.counts().meshes), 2, "one with two people and one alone")
	view.show_vehicles(line, Vector3.ZERO, "low", one + two - 1 + 30 * TrafficView.CARD_TRIANGLES)
	assert_eq(int(view.counts().meshes), 1, "no room for the second one")


func test_the_view_makes_only_the_levels_of_the_preset() -> void:
	# Report 0035, D-0035-14: the web build made the mid and the far level in the
	# first seconds after "can move", and Low shows none of them.
	view = TrafficView.new()
	add_child_autofree(view)
	view.begin(TrafficView.VEHICLES, _riders(), 40, "low")
	while not view.built:
		view.build_step()
	for parts: Dictionary in view._kinds.map(func(k: Dictionary) -> Dictionary: return k.parts):
		assert_true(parts.is_empty() or parts.keys() == ["low"], "the levels of a vehicle on Low")
	for parts: Dictionary in view._riders.map(func(r: Dictionary) -> Dictionary: return r.parts):
		assert_eq(parts.size(), 1, "one level of a rider on Low")
	assert_true(view.has_levels_of("low"))
	view.show_vehicles(_line(30), Vector3.ZERO, "low")
	assert_eq(int(view.counts().meshes), TrafficView.MESH_COUNT.low)
	# The player changes the preset: the vehicles show the level that is there
	# until the others are made.
	assert_false(view.has_levels_of("high"))
	assert_true(view.built)
	view.show_vehicles(_line(30), Vector3.ZERO, "high")
	assert_eq(int(view.counts().meshes), TrafficView.MESH_COUNT.high)
	var steps := 0
	while not view.has_levels_of("high") and steps < 100:
		view.build_step()
		steps += 1
	assert_eq(steps, view.vehicle_ids.size() + view.rider_ids.size(), "one step for each model")
	view.show_vehicles(_line(30), Vector3.ZERO, "high")
	assert_gt(int(view.counts().mid), 0, "the mid level shows")
	for kind in view.vehicle_ids.size():
		assert_lt(absf(view.seat_lift(kind)), 0.1)


func test_a_vehicle_past_the_end_of_the_cards_is_not_drawn() -> void:
	var far := _line(1)
	far[0].at = Transform3D(Basis(), Vector3(TrafficView.CARD_END + 5.0, 0.0, 0.0))
	view.show_vehicles(far, Vector3.ZERO, "low")
	var counts := view.counts()
	assert_eq(counts.meshes + counts.cards, 0)


func test_the_wheels_of_a_near_vehicle_turn() -> void:
	view.show_vehicles(_line(1, 0.0), Vector3.ZERO, "low")
	var a := view.wheel_transform(0, "front")
	view.show_vehicles(_line(1, 90.0), Vector3.ZERO, "low")
	var b := view.wheel_transform(0, "front")
	# The middle of the wheel stays, and the wheel turns about its axle by 90 degrees.
	assert_almost_eq(a.origin.distance_to(b.origin), 0.0, 0.001)
	var turn := (a.basis.inverse() * b.basis).get_rotation_quaternion().get_angle()
	assert_almost_eq(rad_to_deg(turn), 90.0, 0.5)
	assert_gt(view.wheel_radius(0), 0.2)
	assert_lt(view.wheel_radius(0), 0.4)


func test_the_rider_sits_on_the_seat_of_each_two_wheeler() -> void:
	for kind in TrafficView.VEHICLES.size():
		var lift := view.seat_lift(kind)
		# The seats of the three two-wheelers are within 10 cm of the seat of the scooter of World.
		assert_lt(absf(lift), 0.1, TrafficView.VEHICLES[kind])
	assert_eq(view.seat_lift(0), 0.0, "the riders sit on the scooter of World")


func test_each_rider_sits_in_the_pose_ride() -> void:
	if view.rider_ids[0] == "sitter_1":
		pending("the riders of World are not in the game yet")
		return
	for r in view.rider_ids.size():
		for level: String in TrafficView.LEVELS:
			var box := view.rider_box(r, level)
			var id := "%s %s: %s" % [view.rider_ids[r], level, box]
			# The feet are on the floor of the scooter (0.2 m and more), not on the
			# ground, and the head is lower than the head of a person who stands.
			assert_between(box.position.y, 0.2, 0.5, id)
			assert_between(box.end.y, 1.1, 1.8, id)
			# The back of the rider is over the seat (behind its point at z = -0.33),
			# and the hands are in front of the seat (at the grips).
			assert_between(box.position.z, -0.6, TrafficView.SEAT_POINT.y, id)
			assert_between(box.end.z, 0.15, 0.6, id)


func test_high_shows_the_mid_level_near_and_casts_shadows() -> void:
	view.show_vehicles(_line(12), Vector3.ZERO, "high")
	var counts := view.counts()
	assert_gt(counts.mid, 0)
	assert_gt(view.cost().shadow_casters, 0)


func test_each_part_draws_one_time_before_the_first_vehicle() -> void:
	# D-0035-19: the browser compiles a shader at its first use. With all the parts in the
	# first frame with the vehicles, that frame took 1.2 s to 1.5 s.
	FirstDraw.clear()
	var drawn := 0
	var frames := 0
	while view.has_new_parts() and frames < 1000:
		await wait_process_frames(1)
		view.draw_new(Vector3(0, 1, 0))
		frames += 1
		var kinds := {}
		for part in view._parts:
			if part.node.visible:
				drawn += 1
				kinds[FirstDraw.kind_of(part.multimesh.mesh)] = true
		assert_gt(kinds.size(), 0)
		view.show_vehicles([], Vector3.ZERO, "low")
		for part in view._parts:
			assert_false(part.node.visible, "the next frame hides them")
	assert_eq(drawn, view._parts.size(), "each part draws one time")
	assert_eq(frames, FirstDraw._kinds.size(), "a frame has one new kind of material")
	gut.p("%d parts, %d kinds of material" % [drawn, frames])


func test_while_the_view_is_in_its_build_a_new_part_draws_in_one_frame_only() -> void:
	# Plan 0036, step 4: show_vehicles() hides the parts only after the build. The parts of the
	# frames before stayed, and the hẻm of PT-85 had 12 000 triangles more for 5 s.
	var other := TrafficView.new()
	add_child_autofree(other)
	other.begin(TrafficView.VEHICLES, TrafficView.RIDERS, 20, "low")
	FirstDraw.clear()
	var before: Array = []
	var frames := 0
	while (not other.built or other.has_new_parts()) and frames < 1000:
		await wait_process_frames(1)
		if not other.built:
			other.build_step()
		other.draw_new(Vector3(0, 1, 0))
		var shown := other._parts.filter(func(part: Variant) -> bool: return part.node.visible)
		for part: Variant in before:
			assert_false(shown.has(part), "a part of the frame before")
		before = shown
		frames += 1
	assert_gt(frames, 3)
	assert_eq(other._drawn, other._parts.size())


## PT-87 run 4, CI run 52621383948 (2026-12-29): in the start of the web build that a play test makes on a computer, the first frame with
## the vehicles compiled six shaders. As on the web, each kind draws in its own frame before the first vehicle.
func test_the_start_of_the_web_build_draws_each_kind_first() -> void:
	for first: bool in [false, true]:
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(TrafficRoutes.load_file(), Content.traffic, {"seed": 1, "sounds": false, "draws_first": first}))
		t.preset = "low"
		FirstDraw.clear()
		var most := 0
		var frames := 0
		var drew := 0
		while t.vehicles().is_empty() and frames < 400:
			await wait_process_frames(1)
			var before := FirstDraw._kinds.size()
			t.update(Vector3(23, 1.6, -503), Vector3.FORWARD, 0.1)
			most = maxi(most, FirstDraw._kinds.size() - before)
			frames += 1
			drew = t.view._drawn
		assert_gt(t.vehicles().size(), 0, "the vehicles come")
		if first:
			assert_eq(drew, t.view._parts.size(), "each part drew before the first vehicle")
			assert_eq(most, 1, "at most one new kind of material in a frame")
		else:
			assert_eq(drew, 0)
		t.close()


## Plan 0037, step 4: at night each motorbike and each car has its lights: one draw call for all of them. A bicycle and a
## xích lô have none, and a vehicle that stands at the curb has none.
func test_the_vehicles_have_their_lights_at_night() -> void:
	var line := _line(20)
	view.show_vehicles(line, Vector3.ZERO, "low")
	var day := view.cost()
	view.lights_on = true
	view.show_vehicles(line, Vector3.ZERO, "low")
	var night := view.cost()
	view.lights_on = false
	assert_eq(night.draw_calls, day.draw_calls + 1, "one more draw call for all the lights")
	var lit := line.filter(func(v: Dictionary) -> bool: return not VehicleLight.DARK.has(TrafficView.VEHICLES[v.kind])).size()
	assert_gt(lit, 0)
	assert_eq(night.triangles, day.triangles + 12 * lit, "12 triangles for each vehicle with lights")
	view.lights_on = true
	for v: Dictionary in line:
		v["still"] = 0
	view.show_vehicles(line, Vector3.ZERO, "low")
	view.lights_on = false
	assert_eq(view._light.count, 0, "a vehicle that stands has no light")
