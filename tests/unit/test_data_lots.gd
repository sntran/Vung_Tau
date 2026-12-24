extends GutTest
## The lots and the sidewalks of the streets of the old center (DataLots), and the
## houses on the lots: plan 0036, step 2 (R7), they are records of the town.


# Report 0035, D-0035-05: with the 12 m of Ba Cu, the houses, the trees, and the
# poles are nearer. On Low the wires end nearer.
func test_low_has_a_shorter_range_for_the_wires() -> void:
	assert_eq(StreetPoles.wire_range("high"), StreetPoles.WIRE_RANGE, "the other presets keep the range of the wires")
	assert_lt(StreetPoles.wire_range("low"), StreetPoles.WIRE_RANGE, "on Low the wires end nearer")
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


## A file of the town with three boxes: a lot stands in the place of the second one.
func test_the_houses_of_the_lots_stand_in_the_place_of_the_boxes() -> void:
	var file: Dictionary = JSON.parse_string('{"buildings": [["a"], ["b"], ["c"]], "replaced": [1], "lots": [["lot-1"], ["lot-2"]]}')
	var ids := func(records: Array) -> Array: return records.map(func(r: Array) -> String: return r[0])
	assert_eq(ids.call(TownField.records_of(file, true)), ["a", "c", "lot-1", "lot-2"])
	assert_eq(ids.call(TownField.records_of(file, false)), ["a", "b", "c"], "with --look=old the boxes of the town show")
	assert_eq(ids.call(TownField.records_of({"buildings": [["a"]]}, true)), ["a"], "a chunk with no lots")


## Report 0035, D-0035-13: the nearest sidewalks build first, and the start waits only for them.
func test_the_nearest_sidewalks_build_first() -> void:
	var lots := DataLots.new()
	add_child_autofree(lots)
	lots.set_process(false)
	for i in 4:
		lots._walk_tiles[Vector2i(i, 0)] = {"entries": [], "box": Rect2(i * 200.0, 0.0, 100.0, 10.0), "tool": null, "distance": absf(i * 200.0 - 400.0)}
	assert_eq(lots._nearest_walk(), Vector2i(2, 0))
	assert_eq(lots.pending(), 4)
	assert_eq(lots.pending_near(Vector2(450.0, 5.0), DataLots.SEEN_RANGE), 1)
	lots._walk_tiles[Vector2i(3, 0)].tool = SurfaceTool.new()
	assert_eq(lots._nearest_walk(), Vector2i(3, 0), "a tile with a part goes on")


func test_the_build_takes_a_part_of_a_long_frame() -> void:
	var lots := DataLots.new()
	assert_almost_eq(lots._frame_ms(0.016), DataLots.STEP_MS, 0.001)
	assert_almost_eq(lots._frame_ms(0.4), 400.0 * DataLots.STEP_SHARE, 0.001)
	lots.free()
