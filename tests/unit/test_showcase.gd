extends GutTest
## Tests for the showcase of Bãi Trước (plan 0026): the helpers of its parts.


## R9: a tree that leans tilts to its direction (degrees from +Z to +X).
func test_a_leaning_tree_tilts_to_its_direction() -> void:
	var up := StreetTrees.lean(30.0, 90.0) * Vector3.UP
	assert_almost_eq(up.x, sin(deg_to_rad(30.0)), 0.001)
	assert_almost_eq(up.y, cos(deg_to_rad(30.0)), 0.001)
	assert_almost_eq(up.z, 0.0, 0.001)
	var back := StreetTrees.lean(10.0, 0.0) * Vector3.UP
	assert_gt(back.z, 0.0, "a direction of 0 degrees is +Z")


## R9: the trees and the lamps of the median stand at a distance from the ends of each run.
func test_things_along_a_line_keep_off_its_ends() -> void:
	var line := PackedVector3Array([Vector3.ZERO, Vector3(10, 0, 0), Vector3(10, 0, 10)])
	var points := Showcase._every(line, 5.0, 2.0)
	# The line is 20 m long: at 2, 7, 12, and 17 m, none after 18 m.
	assert_eq(points.size(), 4)
	assert_almost_eq((points[1][0] as Vector3).x, 7.0, 0.001)
	assert_almost_eq((points[2][0] as Vector3).z, 2.0, 0.001)
	assert_almost_eq((points[2][1] as Vector3).z, 1.0, 0.001, "the direction of the second segment")
	assert_eq(Showcase._every(line, 0.0, 2.0).size(), 0, "no spacing, no points")


## Plan 0032, section 9: the asphalt where a median ends was black on Quang
## Trung (its faces looked down, because the second road is on the left of the
## first), and the ground came through it.
func test_the_asphalt_at_the_end_of_a_median_looks_up_and_covers_the_ground() -> void:
	var ground := func(x: float, _z: float) -> float: return 0.05 if absf(x - 3.0) < 1.6 else -0.5
	for side: float in [1.0, -1.0]:
		# Three sections: the space between the roads gets smaller, and the edges cross at the end.
		var ends: Array = [[Vector3(0, 0, 0), Vector3(6.0 * side, 0, 0), true, true], [Vector3(0, 0, 2), Vector3(3.0 * side, 0, 2), true, true],
				[Vector3(0, 0, 4), Vector3(-0.5 * side, 0, 4), true, true], null]
		var faces := Showcase.median_end_faces(ends, func(x: float, z: float) -> float: return ground.call(x * side, z))
		assert_gt(faces.size(), 0)
		var down := 0
		var under := 0
		for i in range(0, faces.size(), 3):
			# The front of a face in Godot is clockwise: seen from above, the cross product is down.
			if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).y > 0.0:
				down += 1
			for k in 3:
				var v := faces[i + k]
				if absf(v.x) > 0.1 and absf(v.x) < 5.9 and v.z < 0.1 and v.y < float(ground.call(v.x * side, v.z)) + 0.02:
					under += 1
		assert_eq(down, 0, "side %+.0f: the faces that look down" % side)
		assert_eq(under, 0, "side %+.0f: the points under the ground" % side)
	# Under the lawn of the median the asphalt stays flat: it does not come through the lawn.
	var lawn: Array = [[Vector3(0, 0, 0), Vector3(6, 0, 0), true, false], [Vector3(0, 0, 2), Vector3(6, 0, 2), true, false]]
	for v in Showcase.median_end_faces(lawn, ground):
		assert_eq(v.y, 0.0, "the asphalt under the lawn at %s" % v)
	# A strip under the lawn and a strip with no median have the same points on
	# their common section: each side of a face there is a side of two faces.
	var mixed: Array = [[Vector3(0, 0, 0), Vector3(6, 0, 0.7), true, false], [Vector3(0, 0, 2), Vector3(6, 0, 2.7), true, false],
			[Vector3(0, 0, 4), Vector3(5, 0, 4.7), true, true]]
	var sides := {}
	var faces := Showcase.median_end_faces(mixed, ground)
	for i in range(0, faces.size(), 3):
		for k in 3:
			var side: Array = [faces[i + k], faces[i + (k + 1) % 3]]
			side.sort()
			sides[side] = int(sides.get(side, 0)) + 1
	var open := 0
	for side: Array in sides:
		var on_section := true
		for v: Vector3 in side:
			on_section = on_section and absf(v.z - 2.0 - v.x * 0.7 / 6.0) < 0.001
		open += 1 if on_section and sides[side] != 2 else 0
	assert_eq(open, 0, "the sides on the common section that only one face has")


## Report 0026, D-0026-23 (audit 5): the autocorrelation length of PT-72 grows
## with the size of the patches (crowns of 4 px against caps of 16 px), and a
## fine noise of 2 px on large patches does not make it small.
func test_the_autocorrelation_length_is_the_size_of_the_patches() -> void:
	var shots: Script = load("res://playtests/showcase_shots.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lengths := {}
	for cell: int in [4, 16]:
		var image := Image.create(128, 64, false, Image.FORMAT_RGB8)
		var values := {}
		for y in 64:
			for x in 128:
				var key := Vector2i(x / cell, y / cell)
				if not values.has(key):
					values[key] = rng.randf()
				image.set_pixel(x, y, Color.from_hsv(0.3, 0.5, 0.2 + 0.6 * float(values[key])))
		lengths[cell] = shots.correlation_length(image, [0.0, 0.0, 1.0, 1.0])
		if cell == 16:
			var noisy := image.duplicate() as Image
			for y in 64:
				for x in 128:
					var c := noisy.get_pixel(x, y)
					var f := 0.75 + 0.5 * float(rng.randf() < 0.5) if (x / 2 + y / 2) % 2 == 0 else 1.0
					noisy.set_pixel(x, y, Color(c.r * f, c.g * f, c.b * f))
			lengths["noisy"] = shots.correlation_length(noisy, [0.0, 0.0, 1.0, 1.0])
	assert_lt(float(lengths[4]), 4.0, "patches of 4 px")
	assert_gt(float(lengths[16]), 1.5 * float(lengths[4]), "patches of 16 px are more than 1.5 times longer")
	assert_gt(float(lengths["noisy"]), 1.5 * float(lengths[4]), "a fine noise does not hide large patches")


## Report 0026, Q28: each count of the dressing of Tết comes from a row of the
## culture notes (the same link), and stays out of the game until I confirm it
## (Q30): an item that is not Confirmed has in_game false, and no script
## of the game reads the file while an item is Check.
func test_the_dressing_of_tet_comes_from_the_culture_notes() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/showcase/dressing.json"))
	var notes := FileAccess.get_file_as_string("res://docs/content/culture-notes.md")
	assert_gt(notes.length(), 0, "the culture notes are in the project")
	var unconfirmed := 0
	for item: Dictionary in data["items"]:
		assert_gt((item["from"] as Array).size(), 0, "%s has a source" % item["id"])
		for url: String in item["from"]:
			assert_true(notes.contains(url), "%s: %s is in the culture notes" % [item["id"], url])
		if item["status"] != "Confirmed":
			unconfirmed += 1
			assert_false(item["in_game"], "%s is not confirmed, so it is not in the game" % item["id"])
	if unconfirmed > 0:
		for dir_path in ["res://scenes", "res://scripts"]:
			for path in _scripts_in(dir_path):
				assert_false(FileAccess.get_file_as_string(path).contains("dressing.json"),
					"%s does not read the dressing of Tết before I confirm it" % path)


func _scripts_in(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	for sub in dir.get_directories():
		out.append_array(_scripts_in(dir_path.path_join(sub)))
	return out
