extends GutTest
## Plan 0037, step 2 (R6, R7): the meshes of a street: the gutter, the brick, and the lines.


func _build(road: Dictionary) -> Dictionary:
	var whole := {"id": 1, "type": "secondary", "name": "", "width": 16.0, "hem": false, "sidewalk": "both", "oneway": false,
			"points": [[0.0, 0.0, 0.0], [40.0, 0.0, 0.0]]}
	whole.merge(road, true)
	var data := GeoData.new()
	data.chunk_size = 256.0
	data.roads = [whole]
	data.road_parts = {Vector2i.ZERO: [[0, 0, 1]]}
	return RoadBuilder.build(data, Vector2i.ZERO, Vector3.ZERO)


## The texture of the sidewalk mesh is in meters from the curb: [the least, the most].
static func _from_curb(arrays: Array) -> Vector2:
	var out := Vector2(INF, -INF)
	for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
		out = Vector2(minf(out.x, uv.x), maxf(out.y, uv.x))
	return out


## The offsets of the lines from the middle of the street (m).
static func _offsets(arrays: Array) -> Array:
	var out := {}
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		out[snappedf(absf(v.z), 0.1)] = true
	var list := out.keys()
	list.sort()
	return list


## Plan 0038, R11: the curb is slanted, as in the photos: a scooter goes up on it.
func test_a_sidewalk_has_a_slanted_curb() -> void:
	var walk: Array = _build({}).sidewalk
	assert_almost_eq(_from_curb(walk), Vector2(-RoadBuilder.GUTTER, RoadBuilder.SIDEWALK_WIDTH), Vector2(0.01, 0.01))
	var vertices: PackedVector3Array = walk[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = walk[Mesh.ARRAY_TEX_UV]
	for i in vertices.size():
		if uvs[i].x < 0.0:
			assert_almost_eq(vertices[i].y, RoadBuilder.LIFT, 0.02, "the foot of the curb is on the road")
			assert_lt(absf(vertices[i].z), 6.0, "the foot of the curb is on the side of the road")
	assert_lt(rad_to_deg(atan(RoadBuilder.CURB / RoadBuilder.GUTTER)), 25.0, "a person and a scooter go up on it")


func test_three_streets_have_red_brick() -> void:
	for name: String in ["Ba Cu", "Trương Công Định", "Lê Lợi"]:
		assert_eq((_build({"name": name}).sidewalk[Mesh.ARRAY_COLOR] as PackedColorArray)[0].r, 1.0, name)
	assert_eq((_build({"name": "Lê Hồng Phong"}).sidewalk[Mesh.ARRAY_COLOR] as PackedColorArray)[0].r, 0.0)


## The photos of Thùy Vân of 2014 (plan 0038, audit 1).
func test_thuy_van_has_tiles_and_lines_between_its_lanes() -> void:
	var color := (_build({"name": "Thùy Vân"}).sidewalk[Mesh.ARRAY_COLOR] as PackedColorArray)[0]
	assert_eq([color.r, color.g, color.b], [0.0, 1.0, 0.0], "tiles and a curb of dark stone")
	var narrow := _build({"name": "Thùy Vân"}).lines[Mesh.ARRAY_COLOR] as PackedColorArray
	var wide: Array = _build({"name": "Thùy Vân", "lanes": 6}).lines
	var white := _offsets(wide).filter(func(at: float) -> bool: return at < 5.0)
	assert_true(narrow.has(RoadBuilder.YELLOW))
	assert_gt(white.size(), 2, "a line between two lanes of one direction: %s" % [white])
	assert_eq(_offsets(_build({"name": "Ba Cu", "lanes": 6}).lines), [0.1], "no photo shows such lines on Ba Cu")


func test_a_high_slope_beside_a_sidewalk_has_the_look_of_old_concrete() -> void:
	var strip := RoadBuilder._Strip.new()
	strip.color = Color(0.0, 0.0, 0.0)
	strip.slopes([[0.0, 2.0, 0.0, 0.0, 1.8, 0.4], [1.0, 2.0, 0.0, 1.0, 0.5, 1.5], [], [5.0, 2.0, 0.0, 5.0, 1.8, 0.4]], Vector3.ZERO)
	assert_eq(strip.vertices.size(), 6, "one part: an empty row ends a strip")
	for i in strip.vertices.size():
		assert_eq(strip.colors[i].b, 1.0 if strip.vertices[i].x > 0.5 else 0.0)
		assert_gt(strip.normals[i].y, 0.0, "the slope looks up")


func test_a_small_road_has_no_lines_along_its_edges() -> void:
	assert_eq(_offsets(_build({"name": "Ba Cu"}).lines), [0.1], "only the line in the middle")
	assert_gt(_offsets(_build({"name": "Hạ Long"}).lines).back(), 5.0, "the photo of Hạ Long has a line along the curb")
	assert_gt(_offsets(_build({"oneway": true}).lines).back(), 5.0, "a wide road with one direction")


func test_the_line_between_two_directions_is_yellow() -> void:
	assert_eq((_build({}).lines[Mesh.ARRAY_COLOR] as PackedColorArray)[0], RoadBuilder.YELLOW)
	assert_eq((_build({"oneway": true}).lines[Mesh.ARRAY_COLOR] as PackedColorArray)[0], RoadBuilder.WHITE)


func test_the_streets_of_the_looks_are_streets_of_the_map() -> void:
	var data := GeoData.open()
	var names := {}
	for road: Dictionary in data.roads:
		names[str(road.get("name", ""))] = true
	for kind: String in RoadBuilder.looks():
		assert_gt(RoadBuilder.looks()[kind].size(), 0)
		for name: String in RoadBuilder.looks()[kind]:
			assert_true(names.has(name), name)
