extends GutTest
## Tests for the models of World (plan 0023, R5 to R7): the import settings,
## the materials of the roles, the joints, and the axes of each model of
## data/world/orders.json.


## The height of the tallest person of the game, standing (m).
const MAX_PERSON_HEIGHT := 2.1


func _models() -> Array[String]:
	return WorldModel.shown_ids()


func test_each_order_has_its_files() -> void:
	assert_gt(_models().size(), 0, "orders.json has models")
	for model_id in _models():
		for level in WorldModel.levels_of(model_id):
			var path: String = WorldModel.ROOT + model_id + WorldModel.SUFFIX[level]
			assert_true(ResourceLoader.exists(path), "%s: the %s level is in assets/world/" % [model_id, level])
		assert_true(FileAccess.file_exists(WorldModel.ROOT + model_id + ".parts.json"), "%s: the parts list" % model_id)
		assert_true(FileAccess.file_exists(WorldModel.ROOT + model_id + ".receipt.json"), "%s: the receipt" % model_id)


## R5: no LODs, no shadow meshes, and no tangents of Godot, and the node names stay.
func test_the_import_keeps_the_levels_and_the_names_of_world() -> void:
	for model_id in _models():
		for level in WorldModel.levels_of(model_id):
			var path: String = WorldModel.ROOT + model_id + WorldModel.SUFFIX[level] + ".import"
			var config := ConfigFile.new()
			assert_eq(config.load(path), OK, "%s exists" % path)
			assert_eq(config.get_value("params", "meshes/generate_lods", true), false, "%s: no LODs" % path)
			assert_eq(config.get_value("params", "meshes/create_shadow_meshes", true), false, "%s: no shadow meshes" % path)
			assert_eq(config.get_value("params", "nodes/use_name_suffixes", true), false,
					"%s: no name suffixes (a joint \"front_wheel\" stays a node)" % path)
			# Plan 0033, R1: Godot makes no tangents. A level of World with no maps
			# has no UVs, and Godot cannot make tangents without them (an error for
			# each mesh); each mesh with a normal map has its tangents in the GLB
			# (tools/world/tests/test_world.py).
			assert_eq(config.get_value("params", "meshes/ensure_tangents", true), false, "%s: no tangents of Godot" % path)


## R6 and R7: each model loads with the materials of the game, stands on
## y = 0, has the height of its receipt, and a vehicle has its front to +Z.
func test_each_model_loads_with_the_axes_of_gltf() -> void:
	for model_id in _models():
		var model := WorldModel.make(model_id)
		assert_not_null(model, "%s loads" % model_id)
		if model == null:
			continue
		var receipt := model.receipt()
		var size: Array = receipt.get("size", [0.0, 0.0, 0.0])
		var options: Dictionary = WorldModel.order(model_id).get("order", {}).get("options", {})
		# A traveler in a scene ("ride": on a vehicle) is in a pose too.
		var posed := str(options.get("pose", "stand")) not in ["stand", "rest"] or options.has("scene")
		for level in WorldModel.levels_of(model_id):
			var box := model.level_aabb(level)
			assert_almost_eq(box.position.y, 0.0, 0.01, "%s %s: the lowest point is at y = 0" % [model_id, level])
			if level == WorldModel.levels_of(model_id)[0]:
				# The receipt has the size of the near level. The mid level of a
				# person is 1 cm to 2 cm shorter at the soles (plan 0023, builder
				# notes): a model with no near level in the game has 2 %.
				var part := 0.01 if level == "near" else 0.02
				if not posed:
					assert_almost_eq(box.size.y, float(size[2]), float(size[2]) * part,
							"%s %s: the height is the height of the receipt (%s)" % [model_id, level, size])
				else:
					# A person in a pose (plan 0026, R10: who sits): Godot gives the box
					# of the skinned mesh in its bind pose (standing), and the receipt
					# gives the size in the pose. The box is between the two.
					assert_between(box.size.y, float(size[2]) * (1.0 - part), MAX_PERSON_HEIGHT,
							"%s %s: the height is between the height of the pose (%s) and %.1f m" % [
								model_id, level, size, MAX_PERSON_HEIGHT])
		# The person of a traveler alone ("part": "person", plan 0032, R6) has
		# the receipt of the vehicle, but not its joints.
		if receipt.get("kind", "") == "vehicle" and str(options.get("part", "")) != "person":
			var steer := model.joints_with_role("steer")
			assert_false(steer.is_empty(), "%s: the vehicle steers" % model_id)
			if not steer.is_empty():
				assert_gt(model.joint(steer[0]).position.z, 0.0, "%s: the front (the steering) is to +Z" % model_id)
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var m := node as MeshInstance3D
			for i in m.mesh.get_surface_count():
				assert_not_null(m.get_surface_override_material(i), "%s: %s has a material of the game" % [model_id, m.name])
		model.free()


func test_the_levels_have_the_ranges_of_the_preset() -> void:
	WorldModel.set_ranges("low")
	var model := WorldModel.make("scooter_tay_ga_1")
	var near := model.level("near").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mid := model.level("mid").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var far := model.level("far").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	assert_eq(near.visibility_range_end, 15.0, "Low: the near level to 15 m (R8)")
	assert_eq(mid.visibility_range_begin, 15.0)
	assert_eq(mid.visibility_range_end, 40.0, "Low: the mid level to 40 m")
	assert_eq(far.visibility_range_begin, 40.0)
	model.free()


func test_the_paint_is_the_color_of_the_model() -> void:
	var red := Color("#B0302A")
	var model := WorldModel.make("scooter_tay_ga_1", red)
	var found := false
	for node in model.level("near").find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var material := m.get_surface_override_material(i) as StandardMaterial3D
			if material.resource_name == "paint":
				found = true
				assert_eq(material.albedo_color, red, "the paint of %s" % m.name)
	assert_true(found, "the scooter has paint")
	model.free()


func test_a_role_with_no_material_stops_the_load() -> void:
	var library := WorldMaterials.shared()
	var roles: Dictionary = library.data.roles
	var paint: String = roles.paint
	roles.erase("paint")
	library._cache.clear()
	var model := WorldModel.make("scooter_tay_ga_1")
	assert_null(model, "no model with a role that has no material")
	assert_push_error("the role \"paint\" of the model \"scooter_tay_ga_1\"")
	roles.paint = paint
	library._cache.clear()


func test_set_pose_turns_the_joints_in_their_limits() -> void:
	var model := WorldModel.make("scooter_tay_ga_1")
	var stand := model.joint("stand")
	assert_not_null(stand, "the scooter has a stand")
	var rest := stand.transform
	model.set_pose({"stand": 200.0, "fork": -20.0})
	var turn := rest.basis.inverse() * stand.transform.basis
	assert_almost_eq(rad_to_deg(turn.get_rotation_quaternion().get_angle()), 92.0, 0.01, "the stand stops at its limit of 92°")
	var fork_rest: Transform3D = model.joints.fork.rest.near
	var fork_turn := fork_rest.basis.inverse() * model.joint("fork").transform.basis
	assert_almost_eq(rad_to_deg(fork_turn.get_rotation_quaternion().get_angle()), 20.0, 0.01, "the steering turns 20°")
	var mid_fork: Node3D = model.joints.fork.nodes.get("mid")
	if mid_fork != null:
		assert_ne(mid_fork.transform, model.joints.fork.rest.mid, "the pose is on the mid level too")
	assert_eq(stand.position, rest.origin, "a hinge does not move its node")
	model.free()


func test_parts_come_from_the_parts_list() -> void:
	var model := WorldModel.make("scooter_tay_ga_1")
	var names := model.parts().map(func(p: Dictionary) -> String: return p.name)
	assert_true(names.has("tire_80_90_14"), "the parts of the scooter: %s" % [names])
	model.free()


## Plan 0009, R7a: the 12 roles of a house are at most 6 materials.
func test_a_house_merges_its_roles_into_six_materials() -> void:
	var library := WorldMaterials.shared()
	var roles := ["plaster", "brick_ong", "tile_granite", "tile_pattern", "metal_shutter", "iron", "aluminum",
			"roof_corrugated", "roof_clay", "concrete", "glass", "wood"]
	var materials := {}
	for role in roles:
		var material_name := library.material_name(role, "house")
		assert_ne(material_name, "", "the house role %s has a material" % role)
		assert_false(library.values(material_name, "house").is_empty(), "the material %s has values" % material_name)
		materials[material_name] = true
	assert_lte(materials.size(), 6, "the house materials: %s" % [materials.keys()])
	assert_eq(library.material_name("aluminum"), "aluminum", "outside a house, a role keeps its own material")


func test_the_collision_boxes_of_a_house_are_not_drawn() -> void:
	# The boxes NAME-colonly of a house of World have the material "hidden": they
	# were drawn with no color, 12 to 15 draw calls for each house model in each
	# cell of a street (PT-79 went over the 600 draw calls of Low).
	for id: String in ["nha_ong_4x16", "nha_ong_5x20", "nha_ong_cu_4x18"]:
		var house: WorldModel = add_child_autofree(WorldModel.make(id, WorldMaterials.DEFAULT_PAINT, "house"))
		var boxes := 0
		var drawn := 0
		for node in house.find_children("*-colonly", "MeshInstance3D", true, false):
			boxes += 1
			drawn += 1 if (node as MeshInstance3D).visible else 0
		assert_gt(boxes, 0, "%s has collision boxes" % id)
		assert_eq(drawn, 0, "%s: the collision boxes that are drawn (of %d)" % [id, boxes])
		var row := WorldRow.new()
		row.material_set = "house"
		add_child_autofree(row)
		row.add(id, Transform3D.IDENTITY)
		row.build()
		var in_row := 0
		var others := 0
		for node in row.find_children("*", "MultiMeshInstance3D", true, false):
			if str(node.name).contains("colonly"):
				in_row += 1
			else:
				others += 1
		assert_eq(in_row, 0, "%s: the collision boxes in a row of houses" % id)
		assert_gt(others, 0, "%s: the row has the house" % id)


func test_each_role_of_the_palette_of_world_has_a_material() -> void:
	var library := WorldMaterials.shared()
	for role in ["paint", "glass", "tire", "skin", "hair", "cloth", "clothes_shirt", "color_hair", "eyes", "collision", "atlas", "atlas_2", "atlas_3"]:
		var material_name := library.material_name(role)
		assert_ne(material_name, "", "%s has a material" % role)


## R12: the credits name the commit of the lock.
func test_the_credits_name_the_commit_of_the_lock() -> void:
	var lock: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/lock.json"))
	var commit: String = lock.world.commit
	assert_eq(commit.length(), 40, "the lock has a commit")
	assert_true(FileAccess.get_file_as_string("res://assets/CREDITS.md").contains(commit), "assets/CREDITS.md names the commit %s" % commit)
	assert_true(FileAccess.get_file_as_string("res://data/credits.json").contains(commit), "the Credits sheet names the commit %s" % commit)
	assert_true(FileAccess.get_file_as_string("res://data/credits.json").contains("AGPL-3.0"), "the Credits sheet names the license")


## R8: a row puts its models in cells of MultiMeshes, with the paint of each model.
func test_a_row_has_cells_of_multimeshes() -> void:
	var row := WorldRow.new()
	var red := Color("#B0302A")
	for i in 5:
		row.add("scooter_tay_ga_1", Transform3D(Basis(), Vector3(i * 1.0, 0, 0)), red, {"fork": 20.0})
	row.add("scooter_tay_ga_1", Transform3D(Basis(), Vector3(20.0, 0, 0)), Color.WHITE)
	row.build()
	assert_eq(row.count(), 6)
	assert_eq(row.cells.size(), 2, "two cells of %.0f m" % WorldRow.CELL)
	var cell: Dictionary = row.cells[0]
	assert_gt(cell.near.size(), 0, "the near level has MultiMeshes")
	assert_gt(cell.mid.size(), 0, "the mid level has MultiMeshes")
	assert_eq(cell.impostor.size(), 1, "one MultiMesh of impostor cards")
	var card: MultiMeshInstance3D = cell.impostor[0]
	assert_eq(card.multimesh.instance_count, 5)
	var b := card.multimesh.buffer
	assert_almost_eq(Vector3(b[12], b[13], b[14]), Vector3(red.r, red.g, red.b), Vector3.ONE * 0.001, "the paint of the first model")
	assert_eq((card.material_override if card.material_override else card.multimesh.mesh.surface_get_material(0)).shader.resource_path,
			WorldRow.SHADER)
	WorldModel.set_ranges("low")
	row.apply_ranges()
	var near: MultiMeshInstance3D = cell.near[0]
	assert_eq(near.visibility_range_end, 15.0)
	assert_eq(card.visibility_range_begin, 40.0)
	assert_eq(WorldRow.level_at(20.0), "mid")
	assert_eq(WorldRow.level_at(50.0), "impostor")
	row.free()


## R9a: a parked scooter: 10° to 30° from the curb, the stand on the ground.
func test_a_parked_scooter_stands_at_an_angle_to_the_curb() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 20:
		var angle := Parked.pick_angle(rng)
		assert_between(angle, 10.0, 30.0)
		var t := Parked.transform(Vector3.ZERO, Vector3.RIGHT, Vector3.FORWARD, angle)
		var front := t.basis.z.normalized()
		assert_almost_eq(rad_to_deg(front.angle_to(Vector3.RIGHT)), angle, 0.01, "the angle to the curb")
		assert_lt(front.z, 0.0, "the front turns to the street")
	assert_between(Parked.pick_angle(rng, Parked.PARALLEL_ANGLE), 0.0, 5.0, "parallel in a narrow hẻm (Q9)")
	var stand := Parked.stand_angle()
	assert_between(stand, 45.0, 92.0, "the stand is down: %.0f°" % stand)
	var pose := Parked.pose(rng)
	assert_gte(absf(pose.fork), Parked.MIN_STEER, "the front wheel is turned")
	assert_gt(Parked.colors().size(), 4, "the colors of the scooters")


## Plan 0026, D4: the materials part_NN of a building of World keep their maps.
func test_a_part_of_a_building_keeps_the_material_of_the_glb() -> void:
	var library := WorldMaterials.shared()
	assert_eq(library.material_name("part_01"), "part")
	assert_eq(library.material_name("part_12"), "part")
	var source := StandardMaterial3D.new()
	source.albedo_texture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGB8))
	source.normal_enabled = true
	source.roughness = 0.42
	var material := library.material_for("part_03", source)
	assert_same(material, source, "the game uses the material of the GLB as it is")
	assert_almost_eq((material as StandardMaterial3D).roughness, 0.42, 0.001)


# Report 0026, Q24: on Low a building of the showcase has no near level (plan
# 0026, D6), and its file is not loaded (its pictures took about 800 MB of
# video memory). A change to High loads the near level.
func test_a_level_that_the_preset_does_not_show_loads_only_when_a_preset_shows_it() -> void:
	var ranges := {"low": Vector3(0.0, 300.0, 1500.0), "high": Vector3(80.0, 500.0, 2000.0)}
	WorldModel.set_ranges("low")
	assert_eq(WorldModel.levels_shown("khach_san_hai_au", ranges), ["mid", "far"] as Array[String])
	var model := WorldModel.make("khach_san_hai_au", WorldMaterials.DEFAULT_PAINT, "", ranges)
	add_child_autofree(model)
	assert_null(model.level("near"), "Low: no near level")
	assert_not_null(model.level("mid"))
	WorldModel.set_ranges("high")
	assert_not_null(model.level("near"), "High: the near level loads")
	assert_true(model.level("near").visible)
	WorldModel.set_ranges("low")


# Report 0026, D-0026-42: the far level of a person is one draw call. Its
# opaque surfaces become one surface, with the color of each surface at its
# points, and the blend shapes of the blink stay.
func test_the_far_level_of_a_person_is_one_surface_with_the_colors_of_its_parts() -> void:
	WorldModel.set_ranges("low")
	var source := WorldModel.scene("walker_1", "far").instantiate() as Node3D
	var source_mesh := (source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh as ArrayMesh
	var points := 0
	for i in source_mesh.get_surface_count():
		points += source_mesh.surface_get_array_len(i)
	var model := WorldModel.make("walker_1")
	add_child_autofree(model)
	var far := model.level("far").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	assert_gt(source_mesh.get_surface_count(), 5, "the far level of World has a surface for each part")
	assert_eq(far.mesh.get_surface_count(), 1, "the game draws the far level of a person with one surface")
	assert_eq(far.mesh.surface_get_array_len(0), points, "the surface has the points of all the parts")
	assert_eq((far.mesh as ArrayMesh).get_blend_shape_count(), source_mesh.get_blend_shape_count(), "the blink stays")
	var material := far.get_active_material(0) as StandardMaterial3D
	assert_true(material.vertex_color_use_as_albedo and material.vertex_color_is_srgb, "the colors are at the points")
	# The first part (the sandals of World) keeps its color: the color of its material times its vertex color.
	var part := WorldMaterials.shared().material_for(source_mesh.surface_get_material(0).resource_name, source_mesh.surface_get_material(0)) as StandardMaterial3D
	var first: Color = (source_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray)[0] if source_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] != null else Color.WHITE
	var want := part.albedo_color.srgb_to_linear()
	if part.vertex_color_use_as_albedo or (source_mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0:
		want *= first
	var got: Color = (far.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray)[0].srgb_to_linear()
	assert_almost_eq(got.r, want.r, 0.02, "the red of the first point")
	assert_almost_eq(got.g, want.g, 0.02, "the green of the first point")
	assert_almost_eq(got.b, want.b, 0.02, "the blue of the first point")
	source.free()


# Plan 0033, R3: the members of a set share the pictures of the set. Each
# picture of a level of a member is a file of the set (its atlas and its
# photos), and two members have the same texture for the same file.
func test_the_members_of_a_set_share_the_pictures_of_the_set() -> void:
	var by_file := {}
	for model_id: String in ["walker_1", "aerobics_1", "rider_1"]:
		for level: String in ["mid", "far"]:
			var node := WorldModel.scene(model_id, level).instantiate()
			for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
				for i in mi.mesh.get_surface_count():
					var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
					if m == null or m.albedo_texture == null:
						continue
					var path := m.albedo_texture.resource_path
					assert_true(path.begins_with("res://assets/world/people.") or path.begins_with("res://assets/world/riders."),
							"%s %s: the picture of %s is a file of the set (%s)" % [model_id, level, m.resource_name, path])
					if by_file.has(path):
						assert_same(m.albedo_texture, by_file[path], "%s %s: one texture for %s" % [model_id, level, path])
					by_file[path] = m.albedo_texture
			node.free()
	assert_true(by_file.has("res://assets/world/people.mid.color.png"), "the atlas of the people at the mid level")
	for model_id: String in ["walker_1", "aerobics_1", "rider_1"]:
		var model := WorldModel.make(model_id)
		assert_not_null(model, "%s loads" % model_id)
		if model:
			model.free()


# Plan 0033, R3: at the far level a part in the atlas of a set has the mean
# color of the atlas at its place (the texels at the UVs of its points), not
# the mean of all the atlas (the parts of all the members).
func test_a_part_in_the_atlas_has_the_color_of_its_place_at_the_far_level() -> void:
	WorldModel.set_ranges("low")
	var source := WorldModel.scene("walker_1", "far").instantiate() as Node3D
	var mesh := (source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh as ArrayMesh
	var model := WorldModel.make("walker_1")
	add_child_autofree(model)
	var far := model.level("far").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var merged := far.mesh.surface_get_arrays(0)
	var merged_points: PackedVector3Array = merged[Mesh.ARRAY_VERTEX]
	var merged_colors: PackedColorArray = merged[Mesh.ARRAY_COLOR]
	var checked := 0
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as StandardMaterial3D
		if m == null or m.albedo_texture == null or not m.albedo_texture.resource_path.ends_with("people.far.color.png"):
			continue
		if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var arrays := mesh.surface_get_arrays(i)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var image := m.albedo_texture.get_image().duplicate() as Image
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		var sum := Color(0, 0, 0, 0)
		for uv in uvs:
			var x := clampi(int(posmod(uv.x, 1.0) * image.get_width()), 0, image.get_width() - 1)
			var y := clampi(int(posmod(uv.y, 1.0) * image.get_height()), 0, image.get_height() - 1)
			sum += image.get_pixel(x, y).srgb_to_linear()
		var want := Color(sum.r / uvs.size(), sum.g / uvs.size(), sum.b / uvs.size()) * m.albedo_color.srgb_to_linear()
		var at := merged_points.find((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0])
		assert_gt(at, -1, "the merged surface has the points of %s" % m.resource_name)
		var got := merged_colors[at].srgb_to_linear()
		assert_almost_eq(got.r, want.r, 0.03, "%s: the red of its place in the atlas" % m.resource_name)
		assert_almost_eq(got.g, want.g, 0.03, "%s: the green of its place in the atlas" % m.resource_name)
		assert_almost_eq(got.b, want.b, 0.03, "%s: the blue of its place in the atlas" % m.resource_name)
		checked += 1
	assert_gt(checked, 0, "walker_1 has an opaque part in the atlas at the far level")
	source.free()


# Report 0009, D-0009-30: a row of motorbikes with merge_mid draws the mid
# level of a model with a few surfaces in each cell: the paint, and the other
# opaque surfaces of all its parts by kind (metal or not), with the color of
# each surface at its points. Each pose of the joints that the copies of the
# cell do not share snaps to WorldRow.MID_POSE_STEP. The near level stays.
func test_the_mid_level_of_a_row_of_motorbikes_is_a_few_surfaces() -> void:
	var row := WorldRow.new()
	row.merge_mid = true
	for i in 4:
		row.add("dream_100", Transform3D(Basis(), Vector3(i * 1.0, 0, 0)), Color("#B0302A"),
				{"stand": Parked.stand_angle("dream_100"), "fork": 20.0 if i % 2 == 0 else -18.0})
	row.build()
	var cell: Dictionary = row.cells[0]
	var source := WorldModel.scene("dream_100", "mid").instantiate() as Node3D
	var mid_triangles := 0
	var mid_surfaces := 0
	for node in source.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			mid_surfaces += 1
			mid_triangles += mesh.surface_get_array_index_len(i) / 3
	var surfaces := 0
	var by_pose := {}
	for node: MultiMeshInstance3D in cell.mid:
		var mesh := node.multimesh.mesh
		surfaces += mesh.get_surface_count()
		var triangles := 0
		for i in mesh.get_surface_count():
			triangles += mesh.surface_get_array_index_len(i) / 3
		by_pose[node.multimesh.instance_count] = by_pose.get(node.multimesh.instance_count, 0) + triangles
	assert_gt(mid_surfaces, 20, "the mid level of World has a surface for each material of each part")
	assert_lte(surfaces, 2 * 5, "at most 5 surfaces for each of the two poses of the fork")
	assert_eq(by_pose.size(), 1, "each pose has the same copies in its two MultiMeshes")
	assert_eq(by_pose.values()[0], 2 * mid_triangles, "each pose has all the triangles of the mid level")
	assert_gt(cell.near.size(), 4, "the near level keeps a MultiMesh for each part")
	source.free()
	row.free()


# Report 0009, D-0009-30: a parked row has the merged mid level, and on Low
# a near form to 5 m and the mid level to 21 m (ParkedRows.LOW_RANGES): the
# motorbikes of the streets of the old center made 100 000 triangles of a frame
# of the ride on Ba Cu. The other presets keep the ranges of World.
func test_a_parked_row_has_short_ranges_on_low() -> void:
	var row := ParkedRows.new_row("Parked_test")
	assert_true(row.merge_mid, "the mid level of each motorbike is merged")
	row.add("dream_100", Transform3D(), Color("#B0302A"), {"stand": Parked.stand_angle("dream_100"), "fork": 20.0})
	row.build()
	WorldModel.set_ranges("low")
	row.apply_ranges()
	var cell: Dictionary = row.cells[0]
	assert_eq(cell.near.size(), 0, "the near level is only for the other presets")
	assert_gt(cell.near_high.size(), 0)
	assert_eq((cell.close[0] as GeometryInstance3D).visibility_range_end, 5.0, "on Low the near form ends at 5 m")
	for node: GeometryInstance3D in cell.near_high:
		assert_false(node.visible, "on Low the near level of World does not show")
	# Plan 0037, R1 (PT-85, 2026-12-26): the near level of World has 44 000 to 48 000 triangles.
	var close := 0
	for node: MultiMeshInstance3D in cell.close:
		assert_true(node.visible)
		for i in node.multimesh.mesh.get_surface_count():
			close += node.multimesh.mesh.surface_get_array_index_len(i) / 3
	assert_between(close, 4000, 9000, "the triangles of the near form of a parked motorbike on Low")
	assert_eq((cell.mid[0] as GeometryInstance3D).visibility_range_end, 21.0, "on Low the mid level ends at 21 m")
	WorldModel.set_ranges("high")
	row.apply_ranges()
	assert_eq((cell.near_high[0] as GeometryInstance3D).visibility_range_end, WorldModel.RANGES.high.x, "High keeps the ranges of World")
	assert_true((cell.near_high[0] as GeometryInstance3D).visible)
	assert_false((cell.close[0] as GeometryInstance3D).visible, "the near form of Low is only for Low")
	WorldModel.set_ranges("low")
	row.free()


# Report 0035, D-0035-05: on Low, the mid level of a parked motorbike has less than
# a half of its triangles (ParkedRows.LOW_MID_SHARE), with the same materials
# and almost the same box. The other presets have all of them.
func test_a_parked_row_has_a_simpler_mid_level_on_low() -> void:
	for id: String in Parked.MODELS:
		# A finished model has one low form at each preset (plan 0040; test_low_level.gd and test_near_forms.gd).
		if FinishedModel.has(id):
			continue
		var row := ParkedRows.new_row("Parked_test")
		row.add(id, Transform3D(), Color("#B0302A"), {"stand": Parked.stand_angle(id), "fork": 20.0})
		WorldModel.set_ranges("high")
		row.build()
		var cell: Dictionary = row.cells[0]
		var full := _mid_facts(cell)
		WorldModel.set_ranges("low")
		row.apply_ranges()
		var low := _mid_facts(cell)
		assert_between(float(low.triangles) / full.triangles, ParkedRows.LOW_MID_SHARE, 0.6,
				"%s: %d of %d triangles on Low" % [id, low.triangles, full.triangles])
		assert_eq(low.materials, full.materials, "%s: the materials stay" % id)
		assert_lt(low.box.position.distance_to(full.box.position), 0.05, "%s: the box stays" % id)
		assert_lt(low.box.end.distance_to(full.box.end), 0.05, "%s: the box stays" % id)
		# Report 0035, D-0035-12: no thin part goes (the level of the traffic lost its fork).
		var away := _places_away(cell, id, {"stand": Parked.stand_angle(id), "fork": 20.0})
		assert_lt(away[0], away[1] / 100, "%s: %d of %d places of the tires, the fork, the handlebar, and the mirrors have no surface" % (
				[id] + away))
		WorldModel.set_ranges("high")
		row.apply_ranges()
		assert_eq(_mid_facts(cell).triangles, full.triangles, "%s: High has all the triangles again" % id)
		WorldModel.set_ranges("low")
		row.free()


## [the places of the turned fork and of the tires of the mid level with no surface
## of the row within 3 cm, all of them].
static func _places_away(cell: Dictionary, id: String, pose: Dictionary) -> Array[int]:
	var near := {}
	var cell_m := 0.03
	for node: MultiMeshInstance3D in cell.mid:
		for p in _places_of(node.multimesh.mesh.get_faces(), 0.012):
			near[Vector3i((p / cell_m).floor())] = true
	var source := WorldModel.make(id, WorldMaterials.DEFAULT_PAINT, "", {"low": Vector3(0.0, 25.0, 150.0)})
	source.set_pose({"stand": float(pose.stand), "fork": snappedf(float(pose.fork), WorldRow.MID_POSE_STEP)})
	var missing := 0
	var all := 0
	for node in source.level("mid").find_children("*", "MeshInstance3D", true, false):
		var on := str(source.level("mid").get_path_to(node))
		if not ("fork" in on or "wheel" in on):
			continue
		var faces := PackedVector3Array()
		var mesh := (node as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			# The thin parts in the middle of a wheel are flat strips on Low.
			if "wheel" in on and mesh.surface_get_material(i).resource_name != "tire":
				continue
			var arrays := mesh.surface_get_arrays(i)
			for k: int in arrays[Mesh.ARRAY_INDEX]:
				faces.append(source._global_of(node as MeshInstance3D) * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[k])
		for p in _places_of(faces, 0.03):
			all += 1
			var found := false
			for x in range(-1, 2):
				for y in range(-1, 2):
					for z in range(-1, 2):
						found = found or near.has(Vector3i((p / cell_m).floor()) + Vector3i(x, y, z))
			missing += int(not found)
	source.free()
	return [missing, all]


## Places on the triangles, about "step" m from each other.
static func _places_of(faces: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for f in range(0, faces.size(), 3):
		var a := faces[f]
		var u := faces[f + 1] - a
		var v := faces[f + 2] - a
		var n := clampi(ceili(maxf(maxf(u.length(), v.length()), (u - v).length()) / step), 1, 60)
		for i in n:
			for j in n - i:
				out.append(a + u * ((i + 1.0 / 3.0) / n) + v * ((j + 1.0 / 3.0) / n))
	return out


static func _mid_facts(cell: Dictionary) -> Dictionary:
	var facts := {"triangles": 0, "materials": [], "box": AABB()}
	for node: MultiMeshInstance3D in cell.mid:
		var mesh := node.multimesh.mesh
		facts.box = mesh.get_aabb() if facts.triangles == 0 else (facts.box as AABB).merge(mesh.get_aabb())
		for i in mesh.get_surface_count():
			facts.triangles += (mesh as ArrayMesh).surface_get_array_index_len(i) / 3
			facts.materials.append(mesh.surface_get_material(i))
	return facts


# Report 0009, D-0009-30: the pose of the merged mid level snaps for each copy
# of a model whose copies in the row do not share the value of the joint,
# also alone in its cell: the cells share a few merged meshes. With the rule
# of the cell, nearly each cell of the parked rows made a mesh of its own (272
# merges, 1.9 s before the first frame).
func test_the_cells_of_a_row_share_the_merged_mid_level() -> void:
	var row := WorldRow.new()
	row.merge_mid = true
	var stand := Parked.stand_angle("dream_100")
	row.add("dream_100", Transform3D(Basis(), Vector3(0, 0, 0)), Color("#B0302A"), {"stand": stand, "fork": 21.0})
	row.add("dream_100", Transform3D(Basis(), Vector3(20, 0, 0)), Color("#B0302A"), {"stand": stand, "fork": 23.0})
	row.add("dream_100", Transform3D(Basis(), Vector3(40, 0, 0)), Color("#B0302A"), {"stand": stand, "fork": -17.0})
	row.build()
	assert_eq(row.cells.size(), 3)
	var a: Mesh = (row.cells[0].mid[0] as MultiMeshInstance3D).multimesh.mesh
	var b: Mesh = (row.cells[1].mid[0] as MultiMeshInstance3D).multimesh.mesh
	var c: Mesh = (row.cells[2].mid[0] as MultiMeshInstance3D).multimesh.mesh
	assert_same(a, b, "two steers of 21° and 23° snap to one pose")
	assert_ne(a, c, "a steer to the other side is another pose")
	row.free()


## A model with two levels, each with an animation player that has the
## clips walk, stroll, and idle (1 s each).
func _model_with_clips() -> WorldModel:
	var model := WorldModel.new()
	for level_name in ["mid", "far"]:
		var level := Node3D.new()
		level.name = level_name
		var player := AnimationPlayer.new()
		var library := AnimationLibrary.new()
		for clip in ["walk", "stroll", "idle"]:
			var a := Animation.new()
			a.length = 1.0
			library.add_animation(clip, a)
		player.add_animation_library("", library)
		level.add_child(player)
		model.add_child(level)
		model._levels[level_name] = level
	add_child_autofree(model)
	return model


func test_play_clip_plays_a_clip_at_a_speed_with_a_blend() -> void:
	# Plan 0033, D2: a walker plays its clip at the speed of its boid, and a
	# change of the clip blends in 0.3 s.
	var model := _model_with_clips()
	assert_true(model.play_clip("walk", 1.25, 0.3, 0.5))
	for player in model.animation_players():
		assert_eq(player.current_animation, "walk")
		assert_almost_eq(player.speed_scale, 1.25, 1e-6)
		assert_almost_eq(player.current_animation_position, 0.5, 1e-6)
		assert_eq(player.get_animation("walk").loop_mode, Animation.LOOP_LINEAR)
	# The same clip at another speed: it goes on from where it is.
	player_advance(model, 0.2)
	assert_true(model.play_clip("walk", 0.8, 0.3))
	for player in model.animation_players():
		assert_eq(player.current_animation, "walk")
		assert_almost_eq(player.speed_scale, 0.8, 1e-6)
		assert_almost_eq(player.current_animation_position, 0.75, 1e-6, "0.5 s and 0.2 s at 1.25")
	# Another clip: it blends from the clip that plays.
	assert_true(model.play_clip("stroll", 1.0, 0.3))
	for player in model.animation_players():
		assert_eq(player.current_animation, "stroll")
		assert_almost_eq(player.speed_scale, 1.0, 1e-6)
		assert_almost_eq(player.playback_default_blend_time, 0.0, 1e-6, "the blend is of this change only")
	assert_eq(model.clip(), "stroll")
	assert_false(model.play_clip("run", 1.0, 0.3), "a model with no clip run")
	assert_push_error("has no animation \"run\"")


func player_advance(model: WorldModel, seconds: float) -> void:
	for player in model.animation_players():
		player.advance(seconds)


## Plan 0037, R6 and R7: a building whose y = 0 is the ground loses its own piece of road: each face that goes
## past the line and is lower than the ground. A face over the ground stays, also past the line.
func test_the_own_road_of_a_building_is_cut_away() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Three faces: the sidewalk before the line, the road past the line, and a roof past the line.
	for face: Array in [[0.0, 2.0, 0.0], [3.0, 8.0, -0.2], [3.0, 8.0, 4.0]]:
		for p: Vector3 in [Vector3(0.0, face[2], face[0]), Vector3(1.0, face[2], face[0]), Vector3(0.0, face[2], face[1])]:
			tool.add_vertex(p)
	tool.index()
	var mesh := tool.commit()
	mesh.surface_set_name(0, "paving")
	var cut := WorldModel.cut_mesh(mesh, 5.8)
	var faces := cut.get_faces()
	assert_eq(faces.size(), 6, "two of the three faces stay")
	for p in faces:
		assert_true(p.z <= 5.8 or p.y > -0.1, "no low point past the line: %s" % p)
	assert_eq(cut.surface_get_name(0), "paving", "the role of the surface stays")
	assert_eq(mesh.get_faces().size(), 9, "the mesh of the file does not change")
