extends GutTest
## Plan 0009, phase 2 (R6): the boxes of the town. Report 0009, D-0009-13: a
## building in the area of the showcase keeps its box when no model, no
## stand-in, and no part that a player walks on covers it.


func _square(x: float, z: float, size: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, z), Vector2(x + size, z), Vector2(x + size, z + size), Vector2(x, z + size)])


func _kept_part(ring: PackedVector2Array) -> Array:
	var box := Rect2(ring[0], Vector2.ZERO)
	var middle := Vector2.ZERO
	for p in ring:
		box = box.expand(p)
		middle += p / ring.size()
	return [ring, box, middle]


func _middle(ring: PackedVector2Array) -> Vector2:
	var middle := Vector2.ZERO
	for p in ring:
		middle += p / ring.size()
	return middle


func test_a_building_with_no_model_and_no_stand_in_has_a_box() -> void:
	var building := _square(0, 0, 10)
	var model := _kept_part(_square(40, 0, 20))
	var nothing_walks := func(_p: Vector2) -> bool: return false
	assert_false(TownField.is_left_out(building, _middle(building), [model], nothing_walks),
			"a building of the area of the showcase that nothing draws keeps its box")
	assert_false(TownField.is_left_out(building, _middle(building), []), "with no kept part and no walk")


func test_a_model_or_a_stand_in_on_the_building_leaves_its_box_out() -> void:
	var building := _square(0, 0, 10)
	assert_true(TownField.is_left_out(building, _middle(building), [_kept_part(_square(-1, -1, 12))]),
			"a stand-in that covers the whole outline")
	assert_true(TownField.is_left_out(building, _middle(building), [_kept_part(_square(3, 3, 4))]),
			"a model that stands in the outline (its middle is in it)")
	# A model that covers 20 % of the outline at its side, with its middle out of it.
	assert_false(TownField.is_left_out(building, _middle(building), [_kept_part(_square(8, 0, 10))]),
			"a part that covers 20 % of the outline")
	assert_true(TownField.is_left_out(building, _middle(building), [_kept_part(_square(6, 0, 10))]),
			"a part that covers 40 % of the outline")


func test_a_walk_on_the_outline_leaves_its_box_out() -> void:
	var building := _square(0, 0, 10)
	var paving_west := func(p: Vector2) -> bool: return p.x < 5.0
	assert_true(TownField.is_left_out(building, _middle(building), [], paving_west), "paving on half of the outline")
	var paving_edge := func(p: Vector2) -> bool: return p.x < 2.0
	assert_false(TownField.is_left_out(building, _middle(building), [], paving_edge), "paving on 20 % of the outline")


func test_the_grid_of_the_kept_parts_gives_the_same_parts_as_the_list() -> void:
	# Report 0032, D-0032-02: with look=data the town tested each of its boxes
	# against all the 1 440 lots of the data: the town of the start took 4.8 s
	# and not 2.3 s, and the first frame was 21 % later.
	var rng := RandomNumberGenerator.new()
	rng.seed = 32
	var kept: Array = []
	for i in 400:
		kept.append(_kept_part(_square(rng.randf_range(-200, 200), rng.randf_range(-200, 200), rng.randf_range(2, 70))))
	var grid := TownField.keep_out_grid(kept)
	var mismatches := 0
	var tested := 0
	for i in 600:
		var building := _square(rng.randf_range(-220, 220), rng.randf_range(-220, 220), rng.randf_range(3, 30))
		var box := Rect2(building[0], Vector2.ZERO)
		for p in building:
			box = box.expand(p)
		var near := TownField.keep_out_near(grid, box)
		var expected := 0
		for part: Array in kept:
			if (part[1] as Rect2).intersects(box, true):
				expected += 1
				assert_eq(near.count(part), 1, "the grid gives each part near the box one time")
		assert_eq(near.size(), expected, "the grid gives only the parts near the box")
		if TownField.is_left_out(building, _middle(building), near) != TownField.is_left_out(building, _middle(building), kept):
			mismatches += 1
		tested += 1
	assert_eq(mismatches, 0, "the same boxes are left out with the grid: %d tested" % tested)
	var touching := _kept_part(_square(TownField.KEEP_OUT_CELL, 0, 5))
	var on_edge := TownField.keep_out_near(TownField.keep_out_grid([touching]), Rect2(0, 0, TownField.KEEP_OUT_CELL, 5))
	assert_eq(on_edge.size(), 1, "a part that touches the box at the edge of a cell")


func test_on_low_the_range_is_longer_when_the_camera_is_high() -> void:
	var before := TownField.range_end
	TownField.set_preset("low")
	assert_eq(TownField.range_end, 1000.0)
	TownField._set_range_for_height(66.0)
	assert_eq(TownField.range_end, 1500.0, "high on a hill")
	TownField._set_range_for_height(35.0)
	assert_eq(TownField.range_end, 1500.0, "the range does not change between the two heights")
	TownField._set_range_for_height(5.0)
	assert_eq(TownField.range_end, 1000.0, "on the street")
	TownField.set_preset("medium")
	TownField._set_range_for_height(66.0)
	assert_eq(TownField.range_end, 3500.0, "the range of Medium does not change")
	TownField.set_preset("high")
	TownField.range_end = before


func test_on_the_web_the_houses_near_the_start_come_before_i_can_move() -> void:
	# Plan 0036, step 1: the start waits for the chunks nearer than START_NEAR_M and for their first draw.
	var world: VungTau = autofree(VungTau.new())
	world.data = GeoData.open()
	var field := TownField.new()
	add_child_autofree(field)
	field.set_process(false)
	field.set_physics_process(false)
	assert_true(field.setup(world), "the boxes of the town are in the data")
	assert_null(field.people, "with no houses of the data (--look=old) the town has no people of its own")
	assert_null(field.scooters, "and no parked motorbikes")
	field.update_time(600)
	var start := Vector3(1737.0, 0.0, -2421.0)
	var pending := field.pending_near(start, TownField.START_NEAR_M)
	assert_between(pending, 1, 4, "100 m from a point are at most four chunks")
	assert_true(field.start_pending(start))
	var made := 0
	while field.build_near(start):
		made += 1
		assert_lte(made, pending, "it makes each chunk one time")
		if made > pending:
			return
	assert_eq(made, pending)
	assert_eq(field.pending_near(start, TownField.START_NEAR_M), 0)
	assert_eq(field.made_chunks(), pending)
	assert_true(field.start_pending(start), "it waits for the first draw of the walls")
	field._start_drawn = Engine.get_frames_drawn()
	assert_true(field.start_pending(start), "the frame with the walls did not draw yet")
	# The engine counts no drawn frame with no window: PT-87 run 4 and PT-85 test the rest.


func test_a_slow_draw_builds_more_chunks_in_a_frame() -> void:
	# Report 0036: PT-33 in CI. One chunk in a frame of 500 ms: 49 s for a view.
	assert_eq(TownField.chunks_at_once(16.0, false), TownField.MAX_TASKS, "at 60 frames each second")
	assert_eq(TownField.chunks_at_once(300.0, false), 5, "a frame of 300 ms")
	assert_eq(TownField.chunks_at_once(5000.0, false), TownField.MOST_TASKS, "a frame of 5 s")
	assert_eq(TownField.chunks_at_once(5000.0, true), TownField.MAX_TASKS, "the web, as before")


func test_the_sight_line_works_with_the_old_look() -> void:
	# Plan 0036, step 4 (PT-69): with --look=old the world has no lots, and no error comes.
	var world: VungTau = autofree(VungTau.new())
	assert_null(world.data_lots)
	assert_true(world._line_is_open(Vector3(0.0, 2.0, 0.0), Vector3(20.0, 2.0, 0.0)))


## PT-94: a look for each step of the line, with the roof and the ground at each one, as clear_line() was before.
func _clear_at_each_step(field: TownField, eye: Vector3, target: Vector3, step: float) -> bool:
	var length := eye.distance_to(target)
	var d := 1.0
	while d < length - 1.0:
		var p := eye.lerp(target, d / length)
		var roof: Array = field._tops.get(Vector2i(floori(p.x / TownField.TOP_CELL), floori(p.z / TownField.TOP_CELL)), [-INF, 0])
		if p.y < float(roof[0]) or p.y < field.world.ground_height(p.x, p.z):
			return false
		d += clampf(d * 0.01, step, maxf(step, TownField.TOP_CELL))
	return true


func test_a_line_of_sight_stops_at_a_roof_and_at_the_ground() -> void:
	var world: VungTau = autofree(VungTau.new())
	world.data = GeoData.open()
	var field := TownField.new()
	add_child_autofree(field)
	field.set_process(false)
	field.set_physics_process(false)
	assert_true(field.setup(world), "the boxes of the town are in the data")
	field.update_time(600)
	var start := Vector3(1737.0, 0.0, -2421.0)
	while field.build_near(start):
		pass
	assert_gt(field._tops.size(), 100, "the roofs near the start")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var counts := {true: 0, false: 0}
	var wrong := []
	for i in 600:
		var at: Array[Vector3] = []
		for k in 2:
			var p := start + Vector3(rng.randf_range(-90.0, 90.0), 0.0, rng.randf_range(-90.0, 90.0))
			# Also from high places, and also under the ground.
			at.append(Vector3(p.x, world.ground_height(p.x, p.z) + rng.randf_range(-0.3, 1.0) * rng.randf_range(0.0, 25.0), p.z))
		var clear := field.clear_line(at[0], at[1], 4.0)
		counts[clear] += 1
		if clear != _clear_at_each_step(field, at[0], at[1], 4.0):
			wrong.append(at)
	assert_eq(wrong, [], "the same result as a look at each step")
	assert_gt(int(counts[true]), 40, "some lines are open")
	assert_gt(int(counts[false]), 200, "some lines stop")
