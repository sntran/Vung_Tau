extends GutTest
## Plan 0033, D4 and R4: the light of the models of World follows the hour. A
## lit pane shows its glass by day; its light (the glow image of a level with
## a bake) shows only when the lamps are on (DayLight.lamps_on(), the hours of
## the lamps of the showcase).

## A model of World with lit panes.
const LIT := "quang_trung_4_10"


func after_each() -> void:
	WorldMaterials.shared().set_lamps(false)


## The glow of each surface of the model that has a light of its own.
func _glows(model: WorldModel) -> Array[float]:
	var out: Array[float] = []
	for level_name: String in ["near", "mid", "far"]:
		var level := model.level(level_name)
		if level == null:
			continue
		for node in level.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := node as MeshInstance3D
			for i in mesh_node.mesh.get_surface_count():
				var m := mesh_node.get_active_material(i) as StandardMaterial3D
				if m != null and m.emission_enabled and (m.emission_texture != null or m.emission != Color.BLACK):
					out.append(m.emission_energy_multiplier)
	return out


func test_the_lit_panes_glow_only_when_the_lamps_are_on() -> void:
	var model := WorldModel.make(LIT)
	add_child_autofree(model)
	assert_false(DayLight.lamps_on(12 * 60), "12:00 is a time with no lamps")
	assert_true(DayLight.lamps_on(20 * 60), "20:00 is a time with lamps")
	WorldMaterials.shared().set_lamps(DayLight.lamps_on(12 * 60))
	var day := _glows(model)
	assert_gt(day.size(), 0, "the model %s has surfaces with a light" % LIT)
	assert_eq(day.max(), 0.0, "12:00: no surface glows")
	WorldMaterials.shared().set_lamps(DayLight.lamps_on(20 * 60))
	var night := _glows(model)
	assert_gt(night.min(), 0.0, "20:00: each surface with a light glows")


func test_a_model_made_at_night_glows() -> void:
	WorldMaterials.shared().set_lamps(true)
	var model := WorldModel.make(LIT)
	add_child_autofree(model)
	var night := _glows(model)
	assert_gt(night.size(), 0)
	assert_gt(night.min(), 0.0, "a model made when the lamps are on glows")
	WorldMaterials.shared().set_lamps(false)
	assert_eq(_glows(model).max(), 0.0, "and stops when they go off")
