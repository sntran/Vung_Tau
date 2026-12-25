extends GutTest
## Plan 0036, step 3 (R10): the paved ground of the town. The texture of
## TownGround repeats: each chunk has one place in it, and a move of the camera
## writes only the chunks that are new.

const SIDE := TownGround.SIDE

var data: GeoData


func before_all() -> void:
	data = GeoData.open()


func _chunk(value: int) -> Dictionary:
	var values := PackedByteArray()
	values.resize(SIDE * SIDE)
	values.fill(value)
	return {"paved": Marshalls.raw_to_base64(values.compress(FileAccess.COMPRESSION_DEFLATE))}


func test_the_chunks_round_the_camera() -> void:
	var chunks := TownGround.chunks_at(Vector3(300.0, 0.0, -700.0))
	assert_eq(chunks.size(), 16)
	for key in chunks:
		assert_between(key.x * SIDE, -511, 300 + 385)
	# The camera is at least 384 m from each edge.
	for at: Vector3 in [Vector3(300, 0, -700), Vector3(127, 0, 129), Vector3(-5, 0, 2000.5)]:
		var box := Rect2(Vector2(TownGround.chunks_at(at)[0]) * SIDE, Vector2.ONE * SIDE * 4.0)
		for side: float in [at.x - box.position.x, box.end.x - at.x, at.z - box.position.y, box.end.y - at.z]:
			assert_gte(side, 384.0 - 0.01)


func test_a_move_writes_only_the_new_chunks() -> void:
	var ground := TownGround.new()
	var asked: Array = []
	var paved := func(key: Vector2i) -> Variant:
		asked.append(key)
		return TownGround.parts_of(_chunk(255)) if key == Vector2i(1, -2) else TownGround.parts_of({})
	ground.update(Vector3(300, 0, -400), paved)
	assert_eq(asked.size(), 16)
	assert_eq(ground.uploads, 1)
	assert_almost_eq(ground.at(1.5 * SIDE, -1.5 * SIDE), 1.0, 0.01)
	assert_almost_eq(ground.at(0.5 * SIDE, -1.5 * SIDE), 0.0, 0.01)
	assert_almost_eq(ground.color_at(1.5 * SIDE, -1.5 * SIDE).g, 0.0, 0.01, "a chunk with no median has no grass")
	asked.clear()
	ground.update(Vector3(310, 0, -400), paved)
	assert_eq(asked.size(), 0, "no chunk is new")
	assert_eq(ground.uploads, 1)
	ground.update(Vector3(300 + SIDE, 0, -400), paved)
	assert_eq(asked.size(), 4, "one column of chunks is new")
	assert_almost_eq(ground.at(1.5 * SIDE, -1.5 * SIDE), 1.0, 0.01)


func test_a_chunk_that_loads_late() -> void:
	var ground := TownGround.new()
	ground.update(Vector3.ZERO, func(_key: Vector2i) -> Variant: return null)
	assert_almost_eq(ground.at(10.0, 10.0), 0.0, 0.01, "no paved ground of another chunk")
	ground.update(Vector3.ZERO, func(_key: Vector2i) -> Variant: return TownGround.parts_of(_chunk(255)))
	assert_almost_eq(ground.at(10.0, 10.0), 1.0, 0.01)
	var uploads := ground.uploads
	ground.update(Vector3.ZERO, func(_key: Vector2i) -> Variant: return null)
	assert_eq(ground.uploads, uploads)


func test_the_grass_of_a_median() -> void:
	var ground := TownGround.new()
	var file := _chunk(255)
	file.green = _chunk(128).paved
	ground.update(Vector3.ZERO, func(key: Vector2i) -> Variant: return TownGround.parts_of(file if key == Vector2i.ZERO else {"green": file.green}))
	assert_almost_eq(ground.color_at(10.0, 10.0).r, 1.0, 0.01)
	assert_almost_eq(ground.color_at(10.0, 10.0).g, 0.5, 0.01)
	assert_almost_eq(ground.color_at(-10.0, 10.0).r, 0.0, 0.01)
	assert_almost_eq(ground.color_at(-10.0, 10.0).g, 0.5, 0.01)


## town_field.gd gives these parts for a chunk that has no file (the sea, a hill).
func test_a_chunk_with_no_houses_has_all_the_parts() -> void:
	var parts := TownGround.parts_of({})
	assert_eq(parts.size(), 3, "the paved ground, the grass, and the ground of the houses")
	assert_null(TownGround.picture_of(parts), "no picture of the paved ground")
	assert_null(TownGround.yards_of(parts), "no picture of the ground of the houses")


## Plan 0037, R7: the ground of each house.
func test_the_ground_of_the_houses_has_its_own_texture() -> void:
	var ground := TownGround.new()
	var file := _chunk(255)
	var values := PackedByteArray()
	values.resize(SIDE * SIDE * 2)
	for i in SIDE * SIDE:
		values[i * 2] = 51
		values[i * 2 + 1] = 102
	file.yards = Marshalls.raw_to_base64(values.compress(FileAccess.COMPRESSION_DEFLATE))
	ground.update(Vector3.ZERO, func(key: Vector2i) -> Variant: return TownGround.parts_of(file if key == Vector2i.ZERO else {}))
	assert_almost_eq(ground.yard_at(10.0, 10.0).x, 0.2, 0.01)
	assert_almost_eq(ground.yard_at(10.0, 10.0).y, 0.4, 0.01)
	assert_eq(ground.yard_at(-10.0, 10.0), Vector2.ZERO)


func test_the_ground_in_front_of_the_houses_is_paved() -> void:
	var paths := DirAccess.get_files_at(data.root.path_join(TownField.FOLDER))
	var fronts := 0
	var bare := 0
	var chunks := 0
	for i in range(0, paths.size(), 23):
		if not paths[i].ends_with(".json") or paths[i] in ["index.json", "tall.json"]:
			continue
		var chunk: Dictionary = JSON.parse_string(GeoData.read_text(data.root.path_join(TownField.FOLDER).path_join(paths[i])))
		var values := TownGround.values_of(TownGround.bytes_of(chunk))
		if values.is_empty():
			continue
		chunks += 1
		assert_eq(values.size(), SIDE * SIDE)
		var parts := paths[i].get_basename().split("_")
		var corner := Vector2(int(parts[0]), int(parts[1])) * SIDE
		for record: Array in TownField.records_of(chunk, true):
			var flat: Array = record[6]
			var some: Array = record[record.size() - 3]
			for f in range(0, some.size(), 5):
				var e := int(some[f])
				var a := Vector2(flat[e * 2], flat[e * 2 + 1])
				var b := Vector2(flat[(e * 2 + 2) % flat.size()], flat[(e * 2 + 3) % flat.size()])
				var normal := Vector2(a.y - b.y, b.x - a.x).normalized()
				var p := (a + b) / 2.0 + normal * 0.7 - corner
				if Rect2(1, 1, SIDE - 2, SIDE - 2).has_point(p):
					fronts += 1
					bare += int(values[int(p.y) * SIDE + int(p.x)] < 128)
	assert_gt(chunks, 10)
	assert_gt(fronts, 1000)
	assert_lte(float(bare) / fronts, 0.01, "%d of %d fronts have soil at the wall" % [bare, fronts])
