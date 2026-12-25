extends GutTest
## Tests for the poles and the wires of the streets (data/geo/build/street_poles.json,
## tools/city/poles.py, StreetPoles).
##
## Report 0035, D-0035-09: the wires from a pole to a house end on the front of
## the house, HOUSE_WIRE_HEIGHT over the ground there. The game read the height of
## the ground at another point: 216 of 371 ends were more than 1 m wrong. Plan 0036,
## step 4 (R13): the file has the heights, for the poles of all the named streets.

## A height is at most this far from the ground of the game (m): the file has steps of 1/32 m.
const WRONG_M := 0.05
## The old center, where I look at each pole and each end (game x, z).
const CENTER := Rect2(-200.0, -1300.0, 1300.0, 1300.0)

var _data: GeoData
var _file: Dictionary


func before_all() -> void:
	_data = GeoData.open()
	_file = JSON.parse_string(GeoData.read_text(_data.root.path_join(StreetPoles.FILE)))


func _poles() -> StreetPoles:
	var poles: StreetPoles = autofree(StreetPoles.new())
	poles.load_columns(_file)
	return poles


func test_each_wire_to_a_house_ends_at_its_height_over_the_ground() -> void:
	var poles := _poles()
	var ends := 0
	var wrong := 0
	var most := 0.0
	for i in poles._ends.size() / StreetPoles.END_ROW:
		var end := poles.end_of(i)
		if not CENTER.has_point(Vector2(end.x, end.z)) and i % 97 != 0:
			continue
		var off := absf(end.y - _data.height_at(end.x, end.z, true) - StreetPoles.HOUSE_WIRE_HEIGHT)
		ends += 1
		wrong += 1 if off > WRONG_M else 0
		most = maxf(most, off)
	assert_gt(ends, 300, "the file has the wires to the houses")
	assert_eq(wrong, 0, "%d of %d ends are more than %.2f m from %.1f m over the ground (the most %.1f m)" % [
			wrong, ends, WRONG_M, StreetPoles.HOUSE_WIRE_HEIGHT, most])


func test_each_pole_stands_on_the_ground() -> void:
	var poles := _poles()
	assert_gt(poles.count, 10000, "the poles of all the named streets")
	var wrong := []
	var kinds := {}
	for i in poles.count:
		var pole := poles.pole(i)
		kinds[pole.kind] = int(kinds.get(pole.kind, 0)) + 1
		var base: Vector3 = pole.base
		if (CENTER.has_point(Vector2(base.x, base.z)) or i % 97 == 0) and absf(base.y - _data.height_at(base.x, base.z, true)) > WRONG_M:
			wrong.append("%s: %.2f m" % [base, _data.height_at(base.x, base.z, true)])
	assert_eq(wrong.size(), 0, "poles that are not on the ground: %s" % [wrong.slice(0, 6)])
	for kind: String in StreetPoles.KINDS:
		assert_gt(int(kinds.get(kind, 0)), 500, kind)


## Each pole, each span, and each wire to a house is in one tile, near that tile.
func test_the_tiles_have_all_the_parts_of_the_file() -> void:
	var poles := _poles()
	var counts := [0, 0, 0]
	var far := 0
	var long := 0
	for key: Vector2i in poles._tiles:
		var part: PackedInt32Array = poles._tiles[key]
		for column in 3:
			counts[column] += part[2 * column + 1]
		var area := Rect2(Vector2(key) * StreetPoles.TILE, Vector2(StreetPoles.TILE, StreetPoles.TILE)).grow(0.1)
		for k in part[1]:
			var base: Vector3 = poles.pole(part[0] + k).base
			far += 0 if area.has_point(Vector2(base.x, base.z)) else 1
		for k in part[3]:
			var w := (part[2] + k) * StreetPoles.WIRE_ROW
			long += 1 if poles.pole(poles._wires[w]).base.distance_to(poles.pole(poles._wires[w + 1]).base) > 60.0 else 0
	assert_eq(counts, [poles.count, poles._wires.size() / StreetPoles.WIRE_ROW, poles._ends.size() / StreetPoles.END_ROW])
	assert_eq(far, 0, "poles out of their tile")
	assert_eq(long, 0, "spans of more than 60 m")


## The tiles near the camera come, the nearest first, and go when the camera is far.
func test_the_tiles_come_and_go_with_the_camera() -> void:
	var poles := _poles()
	poles._eye = Vector2(400.0, -700.0)
	poles._look_for_tiles()
	assert_gt(poles._todo.size(), 10)
	assert_eq(poles._distance(poles._todo[-1]), 0.0, "the tile of the camera comes first")
	assert_lte(poles._distance(poles._todo[0]), StreetPoles.POLE_RANGE + StreetPoles.NEAR_M)
	var key: Vector2i = poles._todo[-1]
	poles._built[key] = []
	poles._look_for_tiles()
	assert_false(poles._todo.has(key), "a tile with its meshes does not build again")
	poles._eye += Vector2(StreetPoles.POLE_RANGE + StreetPoles.KEEP_M + 2.0 * StreetPoles.TILE, 0.0)
	poles._look_for_tiles()
	assert_false(poles._built.has(key), "a tile far from the camera goes")


func test_a_slow_frame_gives_the_poles_more_time() -> void:
	assert_almost_eq(StreetPoles.step_ms(0.016), StreetPoles.STEP_MS, 0.001, "at 60 frames each second")
	assert_almost_eq(StreetPoles.step_ms(0.24), 12.0, 0.001, "a frame of 240 ms")


## Plan 0037, R3: each lamp has a pool of light on the road and a bright face, only at night.
func test_the_lamps_give_light_only_at_night() -> void:
	var poles := _poles()
	poles._light_material = ShaderMaterial.new()
	var key: Vector2i
	var lamps := 0
	for each: Vector2i in poles._tiles:
		var part: PackedInt32Array = poles._tiles[each]
		lamps = range(part[0], part[0] + part[1]).filter(func(i: int) -> bool: return poles.pole(i).kind != "power").size()
		if lamps > 2:
			key = each
			break
	assert_gt(lamps, 2, "a tile with lamps")
	poles._job = {"key": key, "at": 0, "solid": StreetPoles.Parts.new(), "wire": StreetPoles.Parts.new(), "light": StreetPoles.Parts.new()}
	while not poles._step():
		pass
	var light: StreetPoles.Parts = poles._job.light
	assert_eq(light.vertices.size(), lamps * (8 + 1) * 6, "8 parts of a pool and one face for each lamp")
	assert_eq(light.uvs.size(), light.vertices.size())
	assert_eq(light.uvs2.size(), light.vertices.size())
	var node := poles._commit_light(key, light)
	assert_false(node.visible, "the lamps are off at the start")
	poles.update_time(20 * 60)
	assert_true(node.visible, "at 20:00")
	poles.update_time(12 * 60)
	assert_false(node.visible, "at 12:00")
