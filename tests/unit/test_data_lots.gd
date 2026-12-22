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

