extends GutTest
## Plan 0037, R1: the table of the parts that an eye in a street does not see
## (scripts/geo/hidden_parts.gd, data/geo/build/hidden.json).


## A small table: 2 x 2 chunks from (0, 0), cells of 128 m, one cell with a table. The eye there sees the
## chunk (0, 0) and the patch of its own place, and nothing else.
func _table() -> HiddenParts:
	var index := PackedByteArray()
	index.resize(4 * 4 * 2)
	index.encode_u16((1 * 4 + 1) * 2, 1)
	var masks := PackedByteArray([0b0001, 0, 0])
	masks[1 + 4 / 8] = 1 << (4 % 8)
	return HiddenParts.from_dictionary({"cell_m": 128.0, "patch_m": 64.0, "reach": 1, "eye_m": 2.2, "x": 0, "z": 0,
			"columns": 2, "rows": 2, "cell_columns": 4, "cell_rows": 4, "mask_bytes": 3, "cells": 1,
			"index": Marshalls.raw_to_base64(index.compress(FileAccess.COMPRESSION_DEFLATE)),
			"masks": Marshalls.raw_to_base64(masks.compress(FileAccess.COMPRESSION_DEFLATE))}, 256.0)


func test_the_eye_in_a_street_does_not_see_the_other_chunks() -> void:
	var parts := _table()
	assert_true(parts.look(Vector3(140, 6.6, 140), 5.0), "a new cell")
	assert_false(parts.look(Vector3(150, 6.6, 150), 5.0), "the same cell")
	assert_false(parts.chunk_hidden(Vector2i(0, 0)))
	assert_true(parts.chunk_hidden(Vector2i(1, 0)))
	assert_true(parts.chunk_hidden(Vector2i(1, 1)))
	assert_false(parts.chunk_hidden(Vector2i(5, 0)), "a chunk out of the table shows")
	assert_false(parts.patch_hidden(128, 128), "the patch of the eye")
	assert_true(parts.patch_hidden(64, 128))
	assert_false(parts.patch_hidden(640, 128), "a patch out of the table shows")


func test_a_high_eye_and_a_cell_with_no_table_see_all() -> void:
	var parts := _table()
	parts.look(Vector3(140, 6.6, 140), 5.0)
	assert_true(parts.look(Vector3(140, 12.0, 140), 5.0), "7 m over the ground: on a roof")
	assert_false(parts.chunk_hidden(Vector2i(1, 1)))
	parts.look(Vector3(140, 6.6, 140), 5.0)
	assert_true(parts.look(Vector3(20, 6.6, 140), 5.0), "a cell with no table")
	assert_false(parts.chunk_hidden(Vector2i(1, 1)))
	assert_false(parts.look(Vector3(-900, 6.6, 140), 5.0), "out of the map: no table too")
	parts.on = false
	parts.look(Vector3(140, 6.6, 140), 5.0)
	assert_false(parts.chunk_hidden(Vector2i(1, 1)), "off: all shows")


## The table of the town: a street hides many chunks, the beach and the sea wall few.
func test_the_table_of_the_town() -> void:
	var parts := HiddenParts.open("res://data/geo/build", 256.0)
	assert_not_null(parts, "data/geo/build/hidden.json")
	if parts == null:
		return
	assert_true(parts.look(Vector3(1218.4, 101.6, -1309.3), 100.0), "Trương Công Định has a table")
	var hidden := 0
	for z in range(-14, 10):
		for x in range(-6, 14):
			hidden += int(parts.chunk_hidden(Vector2i(x, z)))
	assert_gt(hidden, 240, "a street does not see half of the chunks")
	assert_false(parts.chunk_hidden(Vector2i(4, -6)), "the chunk of the eye shows")
