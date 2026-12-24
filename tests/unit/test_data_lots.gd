extends GutTest
## Report 0009, D-0009-30: the houses of the data (look=data) keep the budget
## of Low (PT-69: 600 draw calls and 300 000 triangles in a frame). On Low the
## merged houses show to a shorter distance, the boxes of the far town come
## nearer, and the small parts (the signs, the shutters) show only near. In a
## frame of the ride on Ba Cu the houses drew up to 116 000 triangles with the
## ranges of the other presets.


func test_low_has_shorter_ranges_for_the_houses_of_the_data() -> void:
	var low := DataLots.ranges_for("low")
	var high := DataLots.ranges_for("high")
	assert_eq(high, Vector3(DataLots.NEAR_RANGE, DataLots.MERGED_RANGE, DataLots.SMALL_RANGE), "the other presets keep the ranges")
	assert_lt(low.x, high.x, "on Low the boxes come nearer")
	assert_lt(low.y, high.y, "on Low the merged houses end nearer")
	assert_lt(low.z, high.z, "on Low the small parts end nearer")
	assert_gt(low.y, low.x, "the merged houses show past the start of the boxes")
	assert_eq(low.y - low.x, DataLots.MERGED_RANGE - DataLots.NEAR_RANGE, "the same overlap of the houses and the boxes")


# Report 0035, D-0035-05: with the 12 m of Ba Cu, the houses, the trees, and the
# poles are nearer. On Low the repeated parts of the houses and the wires end nearer.
func test_low_has_shorter_ranges_for_the_parts_and_the_wires() -> void:
	assert_eq(DataLots.parts_range("high"), HouseParts.VISIBLE_RANGE, "the other presets keep the range of the parts")
	assert_lt(DataLots.parts_range("low"), HouseParts.VISIBLE_RANGE, "on Low the parts end nearer")
	assert_eq(StreetPoles.wire_range("high"), StreetPoles.WIRE_RANGE, "the other presets keep the range of the wires")
	assert_lt(StreetPoles.wire_range("low"), StreetPoles.WIRE_RANGE, "on Low the wires end nearer")
	var parts := HouseParts.new()
	parts.visible_range = DataLots.parts_range("low")
	parts.add("rail_bar", Transform3D())
	parts.commit()
	assert_eq((parts.get_child(0) as GeometryInstance3D).visibility_range_end, DataLots.LOW_PARTS_RANGE)
	parts.free()
	var poles := StreetPoles.new()
	poles.add_to_group(WorldRow.GROUP)
	var wires := MeshInstance3D.new()
	wires.name = "Wires_0_0"
	poles.add_child(wires)
	add_child_autofree(poles)
	WorldModel.set_ranges("high")
	assert_eq(wires.visibility_range_end, StreetPoles.WIRE_RANGE, "the wires follow the preset")
	WorldModel.set_ranges("low")
	assert_eq(wires.visibility_range_end, StreetPoles.LOW_WIRE_RANGE, "the wires follow the preset")


func test_a_point_in_a_lot_goes_out_to_the_nearest_edge_of_the_lot() -> void:
	# Plan 0032, R7: a house is solid for the traffic. Some lots of the data
	# go into a road (report of plan 0032): a vehicle slides on their edge.
	var lots := DataLots.new()
	var ring := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 4), Vector2(0, 4)])
	lots.footprints.append(ring)
	lots._add_lookup(0, ring)
	assert_eq(lots.outside_point(Vector2(5, 6)), Vector2(5, 6), "not in a lot")
	var out: Vector2 = lots.outside_point(Vector2(5, 3.5))
	assert_almost_eq(out.y, 4.0 + DataLots.OUTSIDE_GAP, 0.001, "to the nearest edge: %s" % out)
	assert_almost_eq(out.x, 5.0, 0.001)
	assert_eq(lots.lot_at(out.x, out.y), -1)
	lots.free()


# --- Report 0035, D-0035-13: the houses come near first, and never in the middle of the view

## Lots in a row along x at z = 0, each LOT_WIDTH wide, with the fronts to +z.
const LOT_WIDTH := 5.0


func _row(count: int) -> Array:
	var row: Array = []
	for i in count:
		var x := (i + 0.5) * LOT_WIDTH
		var h := LOT_WIDTH / 2.0
		row.append({"id": "t%d" % i, "front": [x, 0.0], "yaw": 0.0, "base": 0.0, "width": LOT_WIDTH, "depth": 12.0,
				"floors": 1 + i % 4, "floor_height": 3.3, "kind": "tube", "style": ["old", "2000s", "new"][i % 3],
				"paint": {"color": Color("#D8C9A3"), "stripe": null}, "paint_age": 0.3 * (i % 3), "seed": 100 + i,
				"roof": ["flat", "metal", "tiles"][i % 3], "balcony": i % 2 == 0, "ground": ["shop", "home"][i % 2],
				"ring": PackedVector2Array([Vector2(x - h, 0.0), Vector2(x + h, 0.0), Vector2(x + h, -12.0), Vector2(x - h, -12.0)])})
	return row


## The houses of the data with one row of lots, and no world: no step comes from
## a frame.
func _town(count: int) -> DataLots:
	var town := DataLots.new()
	add_child_autofree(town)
	town.set_process(false)
	town._add_blocks("row", PackedVector2Array([Vector2.ZERO, Vector2(count * LOT_WIDTH, 0.0)]), _row(count))
	town._box_material = DataLots._color_material(0.92)
	town._drawn = true
	return town


func _camera(at: Vector3, to: Vector3) -> Camera3D:
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.look_at_from_position(at, to)
	return camera


## The renderer links about six programs for each shader and each kind of a
## material: in the web build that made the start 3 s longer.
func test_the_merged_houses_use_one_shader_with_the_front_faces_only() -> void:
	var town := _town(16)
	for block: Dictionary in town.blocks:
		town._build_block(block)
	var shaders := {}
	var walls := 0
	var looks := {}
	for mesh: MeshInstance3D in town.find_children("Merged_*", "MeshInstance3D", true, false):
		var material := mesh.material_override
		assert_false(HouseMerge.shows_two_faces(material), "%s draws its front faces only" % mesh.name)
		if material is ShaderMaterial:
			shaders[(material as ShaderMaterial).shader] = true
			walls += 1
			for color in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray:
				looks[roundi(color.r * 4.0)] = true
		var arrays := mesh.mesh.surface_get_arrays(0)
		assert_eq(_turned_faces(arrays), 0, "the triangles of %s with the front away from the normal" % mesh.name)
	assert_eq(shaders.size(), 1, "one shader for the plaster, the tiles, and the roofs")
	assert_eq(walls, town.blocks.size(), "one mesh of them for each block")
	assert_eq(looks.size(), HouseMerge.LOOKS.size(), "each look is in the row: %s" % [looks.keys()])


## The triangles whose front is not on the side of their normal. Godot uses
## clockwise front faces.
static func _turned_faces(arrays: Array) -> int:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var count := 0
	for i in range(0, points.size(), 3):
		var out := (points[i + 2] - points[i]).cross(points[i + 1] - points[i])
		if out.length() > 1e-5 and out.normalized().dot(normals[i]) < 0.5:
			count += 1
	return count


func test_the_nearest_block_builds_first() -> void:
	var town := _town(60)
	town._look(Vector2(150.0, 8.0))
	var order: Array = town._wanted.map(func(block: Dictionary) -> float: return block.distance)
	assert_gt(order.size(), 5)
	var sorted := order.duplicate()
	sorted.sort()
	assert_eq(order, sorted, "the blocks to build, the nearest first")
	assert_eq(town.pending_near(Vector2(150.0, 8.0), DataLots.SEEN_RANGE),
			order.filter(func(d: float) -> bool: return d < DataLots.SEEN_RANGE).size(),
			"the start waits for the near blocks only")


func test_the_start_waits_only_for_the_near_far_boxes() -> void:
	# Plan 0036, step 1: the far boxes of the 12 streets held "can move" everywhere in the town.
	var town := _town(0)
	var at := Vector2(150.0, 8.0)
	town._far_tiles = {Vector2i(4, 0): [], Vector2i(0, 0): []}
	assert_eq(town.pending_near(at, DataLots.SEEN_RANGE), 1, "the tile 900 m away does not count")
	assert_eq(town._nearest_far_tile(at)[0], Vector2i(0, 0), "the nearest tile builds first")
	town._far_tiles.erase(Vector2i(0, 0))
	assert_eq(town.pending_near(at, DataLots.SEEN_RANGE), 0)
	assert_eq(town.pending(), 1, "the world is not settled before all the tiles are there")


func test_a_block_with_no_house_yet_shows_its_boxes() -> void:
	var town := _town(60)
	town._look(Vector2(150.0, 8.0))
	var near := 0
	for block: Dictionary in town.blocks:
		if block.distance < DataLots.ranges_for(WorldModel.preset).x:
			near += 1
			assert_false(block.shown)
			assert_not_null(block.boxes, "%s shows its boxes, not a hole" % block.name)
	assert_gt(near, 2)
	var block: Dictionary = town.blocks.filter(func(b: Dictionary) -> bool: return b.distance < 8.1)[0]
	town._build_block(block)
	assert_not_null(block.boxes, "the boxes stay until the houses show")
	assert_false((block.node as Node3D).visible)
	town._show_block(block)
	assert_null(block.boxes)
	assert_true((block.node as Node3D).visible)


func test_no_block_changes_in_the_middle_of_the_view_near_the_player() -> void:
	var town := _town(60)
	town._new_place = false
	var by_distance := func(x: float) -> Dictionary:
		return town.blocks.filter(func(b: Dictionary) -> bool: return DataLots._block_distance(b, Vector2(x, 0.0)) < 0.1)[0]
	var ahead: Dictionary = by_distance.call(190.0)
	var far: Dictionary = by_distance.call(290.0)
	var camera := _camera(Vector3(155.0, 1.6, 10.0), Vector3(180.0, 1.6, 0.0))
	assert_lt(DataLots._block_distance(ahead, Vector2(155.0, 10.0)), DataLots.SEEN_RANGE)
	assert_false(town._may_show(ahead, camera), "near and in the middle of the view: it waits")
	assert_true(town._may_show(far, camera), "farther than SEEN_RANGE: it shows")
	camera.look_at_from_position(Vector3(155.0, 1.6, 10.0), Vector3(155.0, 1.6, 40.0))
	assert_true(town._may_show(ahead, camera), "the player looks away: it shows")
	camera.look_at_from_position(Vector3(155.0, 1.6, 10.0), Vector3(180.0, 1.6, 0.0))
	town._new_place = true
	assert_true(town._may_show(ahead, camera), "a new place shows its houses at once")


## PT-85 reads this record: the nearest place in the view with only its boxes.
func test_the_record_has_the_nearest_boxes_in_the_view() -> void:
	var town := _town(60)
	town._new_place = false
	town._look(Vector2(150.0, 8.0))
	for block: Dictionary in town.blocks:
		if float(block.distance) < 80.0:
			block.shown = true
	var next: float = town.blocks.filter(func(b: Dictionary) -> bool: return not b.shown).map(
			func(b: Dictionary) -> float: return b.distance).min()
	town._record_boxes(_camera(Vector3(150.0, 1.6, 8.0), Vector3(150.0, 1.6, 40.0)))
	assert_eq(town.nearest_boxes.distance, DataLots.BUILD_RANGE, "the player looks away from the houses")
	town._record_boxes(_camera(Vector3(150.0, 1.6, 8.0), Vector3(250.0, 1.6, 8.0)))
	assert_almost_eq(float(town.nearest_boxes.distance), next, 0.1)


func test_the_build_takes_a_part_of_a_long_frame() -> void:
	var town := _town(4)
	town._frame_s = 0.016
	assert_almost_eq(town._frame_ms(), DataLots.STEP_MS, 0.001)
	town._frame_s = 0.4
	assert_almost_eq(town._frame_ms(), 400.0 * DataLots.STEP_SHARE, 0.001, "a slow computer keeps the houses in front of a rider")
