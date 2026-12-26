class_name Quality
extends RefCounted
## The quality presets (plan 0004, D3, R4): Low, Medium, High, and Ultra.
##
## A preset sets the distance of the sun shadow, the screen-space effects,
## the volumetric fog, and the render scale. All presets use Forward+ on a
## computer, so a change of preset does not start the game again (D-0004-07).
## Android and iOS always use the Mobile renderer, and the web build always
## uses the Compatibility renderer.

const NAMES: Array[String] = ["low", "medium", "high", "ultra"]
## The shade of the sun on Low in the test street (m): its models cast their real shade, and it has 565 draw calls
## without more (PT-32). The real town has simple shapes (SunShade) and goes to the shadow_distance of the preset.
const LANE_SHADE := 25.0
## The end of the near split of the shade, as a part of the shadow distance, with two splits.
const NEAR_SPLIT := 0.2
const PRESETS := {
	"low": {"renderer": "forward_plus", "shadow_distance": 45.0, "ssao": false, "ssil": false, "sdfgi": false,
			"fog": false, "scale": 0.75},
	"medium": {"renderer": "forward_plus", "shadow_distance": 50.0, "ssao": true, "ssil": false, "sdfgi": false,
			"fog": false, "scale": 1.0},
	"high": {"renderer": "forward_plus", "shadow_distance": 80.0, "ssao": true, "ssil": true, "sdfgi": true,
			"fog": false, "scale": 1.0},
	"ultra": {"renderer": "forward_plus", "shadow_distance": 120.0, "ssao": true, "ssil": true, "sdfgi": true,
			"fog": true, "scale": 1.0},
}

## The kinds of graphics card of RenderingServer.get_video_adapter_type(), with
## the values of the class of the rendering device. The web build of Godot 4.8
## does not have that class, and a script that names it does not compile there
## (plan 0034, F3 in docs/engine/godot-4-8.md). A unit test compares the values.
const DEVICE_INTEGRATED_GPU := 1
const DEVICE_DISCRETE_GPU := 2


## The preset for the first start: Low on phones, in the web build, and on a
## computer without a graphics card (a software renderer). Medium with a
## graphics chip in the processor, and High with a separate graphics card.
static func default_preset() -> String:
	if OS.has_feature("mobile") or OS.has_feature("web"):
		return "low"
	match RenderingServer.get_video_adapter_type():
		DEVICE_DISCRETE_GPU:
			return "high"
		DEVICE_INTEGRATED_GPU:
			return "medium"
	return "low"


## Returns a known preset name. An unknown or empty name gives the preset of
## the first start.
static func valid(preset: String) -> String:
	return preset if PRESETS.has(preset) else default_preset()


## The renderer that the preset uses on this platform.
static func renderer_for(preset: String) -> String:
	if OS.has_feature("web"):
		return "gl_compatibility"
	if OS.has_feature("mobile"):
		return "mobile"
	return str(PRESETS[valid(preset)].renderer)


static func current_renderer() -> String:
	return RenderingServer.get_current_rendering_method()


## Sets the values of the preset. The screen-space effects and the fog are
## only in the Forward+ renderer, so they stay off with the other renderers.
static func apply(preset: String, environment: Environment, sun: DirectionalLight3D, viewport: Viewport) -> void:
	var values: Dictionary = PRESETS[valid(preset)]
	var forward := current_renderer() == "forward_plus"
	environment.ssao_enabled = forward and bool(values.ssao)
	environment.ssil_enabled = forward and bool(values.ssil)
	environment.sdfgi_enabled = forward and bool(values.sdfgi)
	environment.volumetric_fog_enabled = forward and bool(values.fog)
	# A narrow hẻm gets little sky light. Without these values, SDFGI and SSAO
	# made the street almost black at noon in the look review (PT-25). The
	# SDFGI energy changes with the time (DayLight.gi_energy()).
	environment.sdfgi_bounce_feedback = 0.6
	# The AgX tone mapping makes bright colors a little paler. SDFGI also adds
	# the blue light of the sky to all surfaces, and to the sunlit roofs too.
	# A small saturation adjustment gives the colors back, as a phone camera
	# does (report 0004, D-0004-10).
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.35 if environment.sdfgi_enabled else 1.15
	environment.ssao_intensity = 1.2
	environment.ssil_intensity = 1.4
	environment.volumetric_fog_density = 0.004
	sun.directional_shadow_max_distance = float(values.shadow_distance)
	# Low: one shadow split and hard shadows, the cost of a phone. The other
	# presets: more splits and soft shadows. High has two since plan 0037: the sun draws
	# the trees and the people one time for each split, and with four splits the shade of the
	# park at Bãi Trước used 0.4 million triangles more (the limit of a frame is 2 million).
	var splits := {"low": DirectionalLight3D.SHADOW_ORTHOGONAL, "ultra": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS}
	sun.directional_shadow_mode = splits.get(preset, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	# The near split goes to 16 m on High: the shade of a person beside me has sharp edges.
	sun.directional_shadow_split_1 = NEAR_SPLIT if preset in ["medium", "high"] else 0.1
	sun.directional_shadow_blend_splits = preset in ["medium", "high"]
	RenderingServer.directional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_LOW if preset == "low" else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	# Low goes to 45 m with one split (plan 0037, R2): a map of 2048 has 4 cm for each pixel.
	RenderingServer.directional_shadow_atlas_set_size(2048 if preset == "low" else 4096, preset == "low")
	viewport.scaling_3d_scale = float(values.scale)
	set_distances(preset)


## The distances and the forms of the preset: how far the trees, the models, the ground, and the town show their forms. The game sets them
## before it makes the world of Vũng Tàu too. Before 2026-12-26 it made the ground of the start with the grids of High on each
## preset, and on Low and on the web it then made one far tile again in each frame: for more than 70 frames the far ground had
## about 40 000 triangles too many (plan 0037, R1).
static func set_distances(preset: String) -> void:
	# The distances of the tree forms (plan 0020, R5, R13).
	TreeLibrary.set_ranges(valid(preset))
	# The distances of the levels of the models of World (plan 0023, R6, R8).
	WorldModel.set_ranges(valid(preset))
	# The detail levels of the ground of the Vũng Tàu world (report 0005, D-0005-10).
	VungTau.set_ground_detail(valid(preset))
	TownField.set_preset(valid(preset))
	TownFronts.set_preset(valid(preset))
	TownScooters.preset = valid(preset)
	TownPeople.preset = valid(preset)


## True when the sun casts shadows in the test street: the setting "Sun shade" of
## plan 0037, R4 (SunShade). The Compatibility renderer (the web) has the shade too:
## the defect of plan 0001 (note N18: the ground was too bright) went away
## (AGENTS.md, section 5).
static func sun_shadow() -> bool:
	return SunShade.is_on()
