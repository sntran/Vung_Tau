extends GutTest
## Report 0032, D-0032-02: with look=data, the houses of the data used 645 MB
## more at Ba Cu. 485 MB of it were the SurfaceTools that each TubeHouse kept
## in its MeshBatch after the build: a copy of all its vertices that no part
## of the game reads again. The commit gives the shapes to the meshes and
## keeps nothing.


func test_the_commit_keeps_no_copy_of_the_shapes() -> void:
	var batch := MeshBatch.new()
	var parent := Node3D.new()
	add_child_autofree(parent)
	batch.box("wall", Vector3(1, 2, 3), Vector3.ZERO, Color.WHITE)
	batch.cylinder("pipe", 0.1, 2.0, Vector3(1, 0, 0), Color.GRAY)
	assert_false(batch.is_empty("wall"))
	var meshes := batch.commit(parent, {}, "Test")
	assert_eq(meshes.size(), 2, "one mesh for each material")
	assert_gt((meshes["wall"] as MeshInstance3D).mesh.get_faces().size(), 0, "the mesh has the box")
	assert_true(batch.is_empty("wall"), "the batch keeps no shape of the wall after the commit")
	assert_true(batch.is_empty("pipe"), "the batch keeps no shape of the pipe after the commit")
	assert_eq(batch.commit(parent, {}, "Again").size(), 0, "a second commit makes no mesh")
	assert_eq(parent.get_child_count(), 2)


func test_a_built_house_keeps_no_copy_of_its_vertices() -> void:
	var house: TubeHouse = load("res://scenes/world/tube_house.tscn").instantiate()
	house.width = 4.0
	house.depth = 14.0
	house.floors = 3
	house.seed = 7
	house.ground = "shop"
	add_child_autofree(house)
	assert_gt(house.meshes.size(), 0, "the house has its meshes")
	for key: String in HouseMaterials.all():
		assert_true(house._batch.is_empty(key), "the house keeps no shape of %s after the build" % key)
