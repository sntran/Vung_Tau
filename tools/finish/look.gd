extends SceneTree
## Pictures of the two forms of a finished model in a small place with a sun, with no town (to look at a model while I make it):
##
##   godot --rendering-method gl_compatibility --path . -s tools/finish/look.gd -- xich_lo OUT_FOLDER [PAINT] [near|low|both] [VIEWS]

const VIEWS := {"side": Vector3(-3.4, 1.0, 0.0), "front": Vector3(0.5, 1.2, 3.4), "angle": Vector3(2.1, 1.3, 2.4), "back": Vector3(1.9, 1.5, -2.6),
		"close": Vector3(1.0, 1.25, 1.35), "far": Vector3(7.0, 1.6, 9.0), "shade": Vector3(-2.1, 1.3, 2.4)}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	# The game starts its own classes first, so they are not in the types here.
	var forms_of: GDScript = load("res://scripts/world/finished_model.gd")
	var id := args[0]
	var folder := args[1]
	var paint := Color(args[2] if args.size() > 2 else "#4a6a86")
	var forms := PackedStringArray(["near", "low"]) if args.size() < 4 or args[3] == "both" else PackedStringArray([args[3]])
	var views := (args[4] if args.size() > 4 else ",".join(VIEWS.keys())).split(",")
	root.size = Vector2i(900, 680)
	var place := Node3D.new()
	root.add_child(place)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 40.0, 0.0)
	sun.light_energy = 1.1
	sun.light_color = Color("#fff1dc")
	sun.shadow_enabled = true
	place.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("#4f86c8")
	sky.sky_horizon_color = Color("#a9c4de")
	sky.ground_horizon_color = Color("#8d8a84")
	sky.ground_bottom_color = Color("#6f6b66")
	world.environment.sky.sky_material = sky
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.55
	world.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	place.add_child(world)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80.0, 80.0)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color("#77777a")
	grey.roughness = 0.9
	plane.material = grey
	ground.mesh = plane
	place.add_child(ground)
	var camera := Camera3D.new()
	camera.fov = 36.0
	place.add_child(camera)
	camera.current = true
	for form in forms:
		while form == "near" and not forms_of.near_step(id):
			pass
		var mesh: Mesh = forms_of.near_mesh(id) if form == "near" else forms_of.low_mesh(id)
		var node := MultiMeshInstance3D.new()
		node.multimesh = forms_of.multimesh(mesh, 1)
		node.multimesh.set_instance_transform(0, Transform3D())
		node.multimesh.set_instance_custom_data(0, Color(paint.r, paint.g, paint.b, 0.03))
		place.add_child(node)
		for view in views:
			node.multimesh.set_instance_color(0, forms_of.copy_color(25.0, 60.0, 2) if view == "back" else forms_of.copy_color())
			camera.position = VIEWS[view]
			camera.look_at(Vector3(0.0, 0.62, 0.0) if view != "close" else Vector3(0.0, 0.75, 0.2))
			for i in 4:
				await process_frame
			root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [folder, id, form, view])
		node.free()
	quit()
