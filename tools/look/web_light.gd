extends SceneTree
## Plan 0037, step 1: the colors of flat surfaces in the light of the town, for tools/look/web_light.py.
## It reads a list of lights (--lights=FILE, JSON), and it prints for each light the colors of ten paints: in
## the full sun, in a part of the sun, and in the shade.

# The road, a brick, a blue and a yellow wall, a leaf, a white wall, skin, a dark thing, concrete, a green sign.
const PAINTS: Array[String] = ["#5A5B5C", "#A05A46", "#3F78B8", "#D9B24C", "#4E6B38", "#E4E0D6", "#B98A6A", "#2A2A2C", "#8E8A82",
		"#1F6B4F"]
## The turn of the surfaces that meet the sun at 1.0 and at 0.55 of its light (degrees), and their place.
const ROWS := [[-1.0, 40.0], [1.0, -16.6]]

var _camera := Camera3D.new()
var _environment := Environment.new()
var _sun := DirectionalLight3D.new()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 5.2
	_camera.position = Vector3(4.5, 6, 0)
	_camera.rotation_degrees = Vector3(-90, 0, 0)
	root.add_child(_camera)
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = Color.BLACK
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.adjustment_enabled = true
	var world := WorldEnvironment.new()
	world.environment = _environment
	root.add_child(world)
	_sun.rotation_degrees = Vector3(-50, 0, 0)
	_sun.directional_shadow_max_distance = 20
	root.add_child(_sun)
	for i in PAINTS.size():
		var material := StandardMaterial3D.new()
		material.roughness = 0.95
		material.albedo_color = Color(PAINTS[i])
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(0.9, 0.9)
		mesh.material = material
		for row: Array in ROWS:
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.position = Vector3(i, 0, row[0])
			node.rotation_degrees = Vector3(row[1], 0, 0)
			root.add_child(node)
	var path := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--lights="):
			path = argument.trim_prefix("--lights=")
	# The other renderers make their pipelines in the first frames.
	var web := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var wait := 2 if web else 90
	for light: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(path)):
		_environment.ambient_light_color = Color(str(light.ambient_color))
		_environment.ambient_light_energy = light.ambient
		_environment.tonemap_exposure = light.exposure
		_environment.tonemap_agx_contrast = light.agx_contrast
		_environment.tonemap_agx_white = light.agx_white
		_environment.adjustment_saturation = light.saturation
		_environment.adjustment_contrast = light.contrast
		_environment.adjustment_brightness = light.brightness
		_sun.light_color = Color(str(light.sun_color))
		_sun.shadow_enabled = light.shade
		var colors := []
		for lit: bool in [true, false]:
			_sun.light_energy = light.sun if lit else 0.0
			for f in wait:
				await process_frame
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			colors.append(_row(picture, ROWS[0][0]))
			if lit:
				colors.append(_row(picture, ROWS[1][0]))
			wait = 2 if web else 12
		print("LIGHT ", JSON.stringify(colors))
	quit()


func _row(picture: Image, z: float) -> Array:
	var out := []
	for i in PAINTS.size():
		var at := _camera.unproject_position(Vector3(i, 0, z)) * Vector2(picture.get_size()) / root.get_visible_rect().size
		var color := picture.get_pixelv(Vector2i(at))
		out.append([color.r8, color.g8, color.b8])
	return out
