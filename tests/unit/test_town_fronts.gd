extends GutTest
## Plan 0036, step 1: the houses of the whole town: the shared parts (TownParts),
## the walls with their fronts (TownWalls), the solid walls (TownField), and the
## data that the tool and the game must read in the same way.

const FRONTS_PY := "res://tools/geo/geodata/fronts.py"
const BakeFronts := preload("res://tools/town/bake_fronts.gd")
## R3 of the plan.
const LEAST := {"g_": 8, "u_": 8, "t_": 6}
## A part of a front near me (triangles): with 100 houses in the view it stays in the budget of Low.
const PART_TRIANGLES := 130


## The names of a list of the tool: NAME = ("a", "b", ...).
func _list_of_tool(list_name: String) -> Array[String]:
	var text := FileAccess.get_file_as_string(FRONTS_PY)
	var regex := RegEx.create_from_string("(?s)\\n%s = \\((.*?)\\)" % list_name)
	var out: Array[String] = []
	for part in regex.search(text).get_string(1).split(","):
		var one := part.strip_edges().trim_prefix("\"").trim_suffix("\"")
		if one != "":
			out.append(one)
	return out


func test_the_tool_and_the_game_have_the_same_parts_in_the_same_order() -> void:
	assert_eq(_list_of_tool("GROUNDS"), TownParts.GROUNDS)
	assert_eq(_list_of_tool("UPPERS"), TownParts.UPPERS)
	assert_eq(_list_of_tool("ROOFS"), TownParts.ROOFS)


func test_there_are_enough_parts_and_each_one_is_small() -> void:
	var count := {"g_": 0, "u_": 0, "t_": 0, "x_": 0}
	for part in TownParts.names():
		count[part.left(2)] += 1
		var mesh := TownParts.mesh(part)
		assert_eq(mesh.get_surface_count(), 1, "%s has one surface: one draw call" % part)
		assert_between(TownParts.triangles(part), 2, PART_TRIANGLES, "%s: the count of its triangles" % part)
	for prefix: String in LEAST:
		assert_true(count[prefix] >= LEAST[prefix], "%s: at least %d parts: %d" % [prefix, LEAST[prefix], count[prefix]])


func test_no_shader_reads_the_color_of_a_vertex_and_the_custom_data_of_an_instance() -> void:
	# The Compatibility renderer (the web) multiplies COLOR by a color of the instance.
	# With custom data and no colors in the MultiMesh, that color was (0, 1, 0, 1): the
	# houses were black and green on the web only.
	var found := 0
	for path in _shaders("res://scenes"):
		var text := FileAccess.get_file_as_string(path)
		if text.contains("INSTANCE_CUSTOM"):
			found += 1
			assert_false(text.contains("COLOR."), "%s reads COLOR and INSTANCE_CUSTOM" % path)
	assert_true(found >= 1, "the shader of the parts reads INSTANCE_CUSTOM")
	var arrays := TownParts.mesh("g_shop").surface_get_arrays(0)
	assert_null(arrays[Mesh.ARRAY_COLOR], "the parts have no vertex color")
	assert_eq((arrays[Mesh.ARRAY_CUSTOM0] as PackedByteArray).size(), (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 4)


func _shaders(folder: String) -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gdshader"):
			out.append(folder.path_join(file))
	for name in DirAccess.get_directories_at(folder):
		out.append_array(_shaders(folder.path_join(name)))
	return out


func test_a_ground_floor_and_an_upper_floor_fill_the_whole_lot() -> void:
	# No gap between two houses: each part goes from one side of the lot to the
	# other. A mesh is one unit wide and one unit high: TownFronts gives it its size.
	for part in TownParts.names():
		if part.left(2) != "g_" and part.left(2) != "u_":
			continue
		var box := TownParts.mesh(part).get_aabb()
		assert_true(box.position.x <= -0.499 and box.end.x >= 0.499,
				"%s goes over the width of the lot: %s" % [part, box])
		assert_true(box.end.y >= 0.999, "%s goes to the next floor: %s" % [part, box])


func test_the_far_picture_is_of_the_parts_of_now() -> void:
	var text := FileAccess.get_file_as_string("res://assets/town/fronts.json")
	var record: Dictionary = JSON.parse_string(text)
	assert_eq(str(record.sources), BakeFronts.hash_of_sources(), "run tools/town/bake_fronts.sh again")


func test_the_paints_of_the_shader_are_the_paints_of_the_tool() -> void:
	# paints() of the tool: the muted walls, the bold walls, the villa, the towers, the bare plaster, and the strong walls.
	var d := HousePalette.data()
	assert_eq(HousePalette.town_paints().size(), d.walls.size() + d.bold_walls.size() + 1 + d.towers.colors.size() + 1 + d.strong_walls.colors.size())
	assert_true(HousePalette.town_paints().size() <= 32, "the array of the shader has 32 places")
	assert_eq(HousePalette.town_accents().size(), 16)
	assert_eq(HousePalette.town_signs()[0].size(), 16)


## A record of the town: a house 10 m wide and 20 m deep with its front to the south.
func _record(height := 10.0, hidden := [0.0, 0.0, 0.0, 0.0]) -> Array:
	return ["a", 0.0, height, 0, "#AAAAAA", "#888888", [0.0, 20.0, 10.0, 20.0, 10.0, 0.0, 0.0, 0.0], hidden, 0.0, [0, 7, 2, 0.0, 0.0], 0, 3]


func _ring(b: Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in range(0, (b[6] as Array).size(), 2):
		ring.append(Vector2(b[6][i], b[6][i + 1]))
	return ring


func test_the_faces_of_a_box_look_out() -> void:
	var walls := TownWalls.new(Vector3.ZERO)
	walls.add(_record(), _ring(_record()), Vector2(5, 10))
	var arrays := walls.arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert_eq(walls.triangles(), index.size() / 3)
	for t in range(0, index.size(), 3):
		var a := points[index[t]]
		var b := points[index[t + 1]]
		var c := points[index[t + 2]]
		var out := (c - a).cross(b - a)
		assert_true(out.dot(normals[index[t]]) > 0.0, "the corners go clockwise seen from outside")
		var middle := (a + b + c) / 3.0
		assert_true(out.dot(middle - Vector3(5, 5, 10)) > 0.0, "the face looks away from the middle of the house")


func test_a_box_has_its_front_and_a_window_in_each_side() -> void:
	var walls := TownWalls.new(Vector3.ZERO)
	walls.add(_record(), _ring(_record()), Vector2(5, 10))
	assert_eq(walls.fronts.size(), TownWalls.FRONT_STRIDE, "one front")
	assert_eq(walls.sides.size(), 3 * TownWalls.SIDE_STRIDE, "three side walls")
	for i in range(4, walls.sides.size(), TownWalls.SIDE_STRIDE):
		assert_eq(walls.sides[i], 1.0, "a side wall has a window")
	var lots := 0
	for cell: Vector2i in walls.cells:
		lots += (walls.cells[cell] as PackedInt32Array).size() / 2
	assert_eq(lots, 2, "each lot is in one cell")


func test_a_wall_with_a_neighbor_is_no_side_wall() -> void:
	var record := _record(10.0, [0.0, 10.0, 0.0, 6.0])
	var walls := TownWalls.new(Vector3.ZERO)
	walls.add(record, _ring(record), Vector2(5, 10))
	assert_eq(walls.sides.size(), TownWalls.SIDE_STRIDE, "only the back wall comes from the ground")


func test_the_solid_walls_stand_in_front_of_the_boxes_and_stop_from_outside() -> void:
	var ring := _ring(_record())
	var faces := TownField.solid_faces([[ring, 0.0, 10.0]], [], Vector2(5, 25), 60.0)
	assert_eq(faces.size(), 4 * 6, "two triangles for each wall")
	for t in range(0, faces.size(), 3):
		var out := (faces[t + 2] - faces[t]).cross(faces[t + 1] - faces[t]).normalized()
		assert_true(out.dot(faces[t] - Vector3(5, 5, 10)) > 0.0, "the front of the face is outside")
		assert_almost_eq(out.y, 0.0, 0.001)
	assert_eq(TownField.solid_faces([[ring, 0.0, 10.0]], [], Vector2(5, 60), 20.0).size(), 0, "a far wall is not in the shape")
	var fence := [Vector2(0, 24), Vector2(10, 24), 0.0]
	assert_eq(TownField.solid_faces([], [fence], Vector2(5, 25), 60.0).size(), 12, "the wall of a villa stops from its two sides")


func test_the_trunk_of_a_street_tree_stops_from_outside() -> void:
	var faces := TownField.trunk_faces(PackedVector4Array([Vector4(4, 1, 7, 0.3)]))
	assert_eq(faces.size(), TownField.TRUNK_SIDES * 6)
	for t in range(0, faces.size(), 3):
		var out := (faces[t + 2] - faces[t]).cross(faces[t + 1] - faces[t]).normalized()
		assert_true(out.dot(faces[t] - Vector3(4, faces[t].y, 7)) > 0.0, "the front of the face is outside")
	var trees := StreetTrees.new()
	trees._add_trunk(Vector4(4, 1, 7, 0.3))
	trees._add_trunk(Vector4(-60, 1, 7, 0.3))
	assert_eq(trees.trunks_near(Vector2(0, 0), 32.0), PackedVector4Array([Vector4(4, 1, 7, 0.3)]))


## A player on a floor in front of a wall of the town, in this test's own space.
func _player_at_wall(rides: bool) -> Player:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Layers.FLOOR
	var floor_shape := CollisionShape3D.new()
	var plane := BoxShape3D.new()
	plane.size = Vector3(60, 1, 60)
	floor_shape.shape = plane
	floor_shape.position.y = -0.5
	floor_body.add_child(floor_shape)
	add_child_autofree(floor_body)
	var solid := StaticBody3D.new()
	solid.collision_layer = Layers.SOLID
	solid.add_to_group(Player.WALLS_GROUP)
	var shape := CollisionShape3D.new()
	var faces := ConcavePolygonShape3D.new()
	var ring := PackedVector2Array([Vector2(-10, 0), Vector2(10, 0), Vector2(10, -20), Vector2(-10, -20)])
	faces.set_faces(TownField.solid_faces([[ring, -0.3, 6.0]], [], Vector2(0, 5), 60.0))
	shape.shape = faces
	solid.add_child(shape)
	add_child_autofree(solid)
	var player := Player.new()
	add_child_autofree(player)
	player.place(Vector3(0, 0.05, 5), 0.0)
	if rides:
		player.start_ride(WorldModel.new(), Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.05, 5)))
	return player


func test_i_do_not_go_up_a_wall_or_through_it() -> void:
	# PT-100: the scooter went up the wall of a house in small steps, onto its roof.
	for rides: bool in [true, false]:
		var player := _player_at_wall(rides)
		await wait_physics_frames(5)
		player.move_input = Vector2(0, 1)
		var most := 0.0
		for i in 40:
			await wait_physics_frames(10)
			most = maxf(most, player.global_position.y)
		var what := "on the scooter" if rides else "on foot"
		assert_true(most < 0.3, "%s: I stay on the ground: %.2f m" % [what, most])
		assert_between(player.ride_middle().z, 0.3, 1.8, "%s: I stop at the wall" % what)
		player.queue_free()


func test_the_shops_are_open_in_the_day() -> void:
	assert_true(TownFronts.shops_open(9 * 60 + 30))
	assert_false(TownFronts.shops_open(23 * 60))
	assert_false(TownFronts.shops_open(4 * 60))


func test_a_wall_faces_me_only_with_nothing_between() -> void:
	var a := Vector2(0, 20)
	var b := Vector2(10, 20)
	assert_true(TownField._faces(Vector2(5, 40), a, b, 60.0, []))
	assert_false(TownField._faces(Vector2(5, 0), a, b, 60.0, []), "from behind")
	assert_false(TownField._faces(Vector2(5, 100), a, b, 60.0, []), "too far")
	var between := [PackedVector2Array([Vector2(0, 30), Vector2(10, 30), Vector2(10, 25), Vector2(0, 25)]), 0.0, 8.0]
	assert_false(TownField._faces(Vector2(5, 40), a, b, 60.0, [between]), "a building is between")


func test_a_chunk_behind_me_goes_with_all_its_parts() -> void:
	# Plan 0036, R5: the parts and the walls of a freed chunk do not stay in the memory.
	var fronts := TownFronts.new()
	add_child_autofree(fronts)
	var walls := TownWalls.new(Vector3.ZERO)
	walls.add(_record(), _ring(_record()), Vector2(5, 10))
	fronts.add_chunk("0_0", walls.fronts, walls.cells)
	fronts.add_chunk("1_0", walls.fronts, walls.cells)
	assert_eq(fronts._cells.size(), walls.cells.size())
	fronts.remove_chunk("0_0")
	assert_eq(fronts._cells.size(), walls.cells.size(), "the cells of the other chunk stay")
	assert_eq(fronts.fronts_of("0_0").size(), 0)
	fronts.remove_chunk("1_0")
	fronts.remove_chunk("1_0")
	assert_eq(fronts._cells.size(), 0)
	assert_eq(fronts._chunks.size(), 0)
