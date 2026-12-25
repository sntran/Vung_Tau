extends GutTest
## Plan 0037, R2 and R4: the simple shapes of the shade, and the mode "auto".


func before_each() -> void:
	SunShade.mode = "auto"
	SunShade.too_slow = false


func after_all() -> void:
	SunShade.mode = "auto"
	SunShade.too_slow = false


func _run(shade: SunShade, seconds: float, frame_ms: float) -> void:
	for i in int(seconds * 1000.0 / frame_ms):
		shade.watch(frame_ms / 1000.0)


func test_slow_frames_turn_the_shade_off_for_the_session() -> void:
	var shade: SunShade = autofree(SunShade.new())
	_run(shade, SunShade.REST_S - 0.5, 90.0)
	assert_true(SunShade.is_on(), "the first 10 s after I can move do not count")
	_run(shade, 1.0 + SunShade.MEASURE_S, 90.0)
	assert_false(SunShade.is_on(), "90 ms in the middle is too slow")
	_run(shade, 30.0, 10.0)
	assert_false(SunShade.is_on(), "fast frames do not turn it on again")
	SunShade.mode = "on"
	assert_true(SunShade.is_on(), "the player can turn it on")


func test_a_few_long_frames_keep_the_shade() -> void:
	var shade: SunShade = autofree(SunShade.new())
	_run(shade, SunShade.REST_S + 0.1, 20.0)
	for k in 40:
		shade.watch(0.6)
		_run(shade, 1.0, 20.0)
	assert_true(SunShade.is_on(), "the middle frame is 20 ms")


func test_on_and_off_do_not_measure() -> void:
	for mode: String in ["on", "off"]:
		SunShade.mode = mode
		var shade: SunShade = autofree(SunShade.new())
		_run(shade, 40.0, 100.0)
		assert_eq(SunShade.is_on(), mode == "on")
	assert_false(SunShade.too_slow)


## Each edge of a closed shape is in two triangles, one time in each direction, and the shape has a
## volume with its faces to the outside: with a hole, the sun shines into the shade of a house.
func _assert_closed(mesh: ArrayMesh, text: String) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var edges := {}
	var volume := 0.0
	for i in range(0, indices.size(), 3):
		var t := [indices[i], indices[i + 1], indices[i + 2]]
		volume += vertices[t[0]].dot(vertices[t[1]].cross(vertices[t[2]])) / 6.0
		for k in 3:
			var edge := Vector2i(t[k], t[(k + 1) % 3])
			assert_false(edges.has(edge), "%s: the edge %s one time in each direction" % [text, edge])
			edges[edge] = true
	for edge: Vector2i in edges:
		assert_true(edges.has(Vector2i(edge.y, edge.x)), "%s: the edge %s has two faces" % [text, edge])
	assert_lt(volume, -0.01, "%s: the front of each face (clockwise in Godot) looks out" % text)


func test_the_shape_of_a_house_is_closed() -> void:
	var corner := PackedVector2Array([Vector2(0, 0), Vector2(8, 0), Vector2(8, 5), Vector2(4, 5), Vector2(4, 12), Vector2(0, 12)])
	var back := corner.duplicate()
	back.reverse()
	var with_end := corner.duplicate()
	with_end.append(corner[0])
	for ring: PackedVector2Array in [corner, back, with_end]:
		var mesh := SunShade.houses_mesh([[ring, 3.0, 12.0]], Vector3.ZERO)
		_assert_closed(mesh, "a house with a corner")
		var box := mesh.get_aabb()
		assert_almost_eq(box.position.y, 3.0 - SunShade.UNDER_GROUND, 0.001)
		assert_almost_eq(box.end.y, 12.0, 0.001)
	assert_null(SunShade.houses_mesh([], Vector3.ZERO), "no house, no mesh")


func test_the_shapes_of_people_and_scooters_are_simple() -> void:
	for shape: ArrayMesh in [SunShade.person_shape(), SunShade.rider_shape(), SunShade.scooter_shape()]:
		_assert_closed(shape, "a shape")
		assert_lte(shape.surface_get_array_index_len(0) / 3, 60, "at most 60 triangles")
	assert_between(SunShade.person_shape().get_aabb().end.y, 1.5, 1.8)


func test_the_middle_of_the_frames() -> void:
	assert_eq(SunShade.middle(PackedFloat32Array()), 0.0)
	assert_eq(SunShade.middle(PackedFloat32Array([900.0, 10.0, 20.0])), 20.0)


## The search for the people near the eye runs three times in each second. It took 110 ms:
## it asked each building of World if it is a person, and wrote its full plan as text.
func test_the_search_for_people_does_not_look_at_the_buildings() -> void:
	var kinds := {}
	for id: String in WorldModel.ids():
		var blueprint: Variant = WorldModel.order(id).order.get("blueprint")
		var person: bool = blueprint is String and blueprint == "person"
		if not kinds.has(person):
			kinds[person] = id
	for person: bool in kinds:
		var model := WorldModel.make(kinds[person])
		autofree(model)
		assert_eq(model.is_in_group(WorldModel.PEOPLE), person, kinds[person])
	var building: WorldModel = autofree(WorldModel.new())
	building.id = "tuong_bai_tam"
	var start := Time.get_ticks_usec()
	for i in 200:
		building.is_person()
	assert_lt((Time.get_ticks_usec() - start) / 1000.0, 10.0, "200 questions (ms); they took 100 ms")


func test_the_materials_near_the_eye_come_one_time_each_before_the_shade_goes_off() -> void:
	var place: Node3D = add_child_autofree(Node3D.new())
	var red := StandardMaterial3D.new()
	var also_red := StandardMaterial3D.new()
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for material: Material in [red, also_red, glass]:
		var one := MeshInstance3D.new()
		one.mesh = BoxMesh.new()
		one.material_override = material
		place.add_child(one)
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.mesh = BoxMesh.new()
	many.multimesh.instance_count = 3
	many.material_override = red
	place.add_child(many)
	var far := MeshInstance3D.new()
	far.mesh = BoxMesh.new()
	far.material_override = ShaderMaterial.new()
	(far.material_override as ShaderMaterial).shader = Shader.new()
	place.add_child(far)
	far.position = Vector3(400.0, 0.0, 0.0)
	assert_eq(ShadeWarm.items_of(place, Vector3.ZERO).size(), 3, "one material alone, the glass, and the MultiMesh")
	var warm := ShadeWarm.new()
	place.add_child(warm)
	var ends: Array = []
	warm.done.connect(func() -> void: ends.append(true))
	warm.start(place, Environment.new(), Vector3.ZERO)
	assert_eq(warm.count(), 3)
	await wait_process_frames(2)
	assert_eq(ends.size(), 0, "one material in each frame")
	await wait_process_frames(5)
	assert_eq(ends.size(), 1)
	assert_false(is_instance_valid(warm))
