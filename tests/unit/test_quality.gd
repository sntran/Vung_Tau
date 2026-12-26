extends GutTest
## Tests for the quality presets (plan 0004, R4).


func test_presets_have_the_values_of_the_plan() -> void:
	assert_eq(Quality.NAMES, ["low", "medium", "high", "ultra"] as Array[String])
	var shadows := Quality.NAMES.map(func(n: String) -> float: return Quality.PRESETS[n].shadow_distance)
	assert_eq(shadows, [45.0, 50.0, 80.0, 120.0])
	for preset: String in ["medium", "high", "ultra"]:
		assert_true(Quality.PRESETS[preset].ssao)
	for key: String in ["ssao", "ssil", "sdfgi", "fog"]:
		assert_false(Quality.PRESETS.low[key], "Low has no %s" % key)
	assert_false(Quality.PRESETS.medium.ssil)
	assert_true(Quality.PRESETS.high.sdfgi)
	assert_false(Quality.PRESETS.high.fog)
	assert_true(Quality.PRESETS.ultra.fog)
	assert_almost_eq(Quality.PRESETS.low.scale, 0.75, 0.001)


## Quality keeps the two values of the kind of graphics card, because the web
## build of Godot 4.8 has no class RenderingDevice (plan 0034, F3).
func test_device_types_have_the_values_of_rendering_device() -> void:
	assert_eq(Quality.DEVICE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU)
	assert_eq(Quality.DEVICE_DISCRETE_GPU, RenderingDevice.DEVICE_TYPE_DISCRETE_GPU)


func test_unknown_preset_takes_the_default() -> void:
	assert_eq(Quality.valid("ultra"), "ultra")
	assert_eq(Quality.valid(""), Quality.default_preset())
	assert_true(Quality.NAMES.has(Quality.default_preset()))


## All presets use Forward+ on a computer, so no preset starts the game
## again (D-0004-07).
func test_all_presets_use_forward_plus_on_a_computer() -> void:
	for preset: String in Quality.NAMES:
		assert_eq(Quality.PRESETS[preset].renderer, "forward_plus")
		assert_eq(Quality.renderer_for(preset), "forward_plus")


func test_apply_sets_the_shadow_and_the_scale() -> void:
	var environment := Environment.new()
	var sun := DirectionalLight3D.new()
	var viewport := SubViewport.new()
	add_child_autofree(viewport)
	Quality.apply("ultra", environment, sun, viewport)
	assert_almost_eq(sun.directional_shadow_max_distance, 120.0, 0.001)
	assert_almost_eq(viewport.scaling_3d_scale, 1.0, 0.001)
	Quality.apply("low", environment, sun, viewport)
	assert_almost_eq(sun.directional_shadow_max_distance, 45.0, 0.001)
	assert_almost_eq(viewport.scaling_3d_scale, 0.75, 0.001)
	assert_false(environment.ssao_enabled)
	sun.free()


## The game sets the distances before it makes the world: they need no sun and no view.
func test_set_distances_sets_the_ground_of_the_preset() -> void:
	Quality.set_distances("high")
	assert_eq(VungTau.ground_detail, VungTau.GROUND_DETAIL.high)
	Quality.set_distances("low")
	assert_eq(VungTau.ground_detail, VungTau.GROUND_DETAIL.low)
	assert_eq(VungTau.ground_preset, "low")
	assert_eq(TownPeople.preset, "low")
	Quality.set_distances("no_such_preset")
	assert_eq(VungTau.ground_preset, Quality.default_preset())
