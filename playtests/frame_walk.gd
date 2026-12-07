extends RefCounted
# frame_walk. Walk 120 m along a street with the stick, as a player, and write
# the cost of each frame: the script time, the physics time, the draw calls,
# the triangles, and the objects. Run 1 uses the worker threads (a computer).
# Run 2 builds the world on the main thread, as the web build does (no
# threads, --no-threads). Use it with --renderer=compatibility, the renderer of
# the web build. The start is the URL parameter start=ID (data/geo/starts.json).
# sizes: 1280x720
# phase: --world=vung_tau --start=truong_cong_dinh --start-time=12:00 --measure-only
# phase: --world=vung_tau --start=truong_cong_dinh --start-time=12:00 --no-threads

const LENGTH := 120.0


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	var start := d.state().player as Vector3
	var road: String = str(d.state().road_name)
	var route := d.road_route(road, start, LENGTH + 20.0)
	if not d.expect(PlaytestDriver._length(route) >= LENGTH, "the road %s is %.0f m long" % [road, PlaytestDriver._length(route)]):
		return
	await d.screenshot("start")
	_breakdown(d)
	if GameState.has_arg("measure-only"):
		return
	var frames: Array[Dictionary] = []
	var last := [Time.get_ticks_usec()]
	# The time of the draw: from the start of the draw to its end (with no
	# graphics chip the workspace draws on the processor).
	var draw := [0, 0.0]
	var pre := func() -> void: draw[0] = Time.get_ticks_usec()
	var post := func() -> void: draw[1] = (Time.get_ticks_usec() - draw[0]) / 1000.0
	RenderingServer.frame_pre_draw.connect(pre)
	RenderingServer.frame_post_draw.connect(post)
	var record := func() -> void:
		var now := Time.get_ticks_usec()
		frames.append({
			"frame_ms": (now - last[0]) / 1000.0,
			"draw_ms": draw[1],
			"other_ms": (now - last[0]) / 1000.0 - draw[1],
			"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		})
		last[0] = now
	var from := PlaytestDriver.route_distance(route, start)
	for part in 2:
		if not await d.stick_along(route, from + LENGTH * (part + 1) / 2.0, record, 12.0):
			break
		await d.screenshot("walk_%d" % (part + 1))
	d.expect(frames.size() > 10, "the walk has frames: %d" % frames.size())
	for key in ["frame_ms", "draw_ms", "other_ms", "physics_ms", "draw_calls", "triangles", "objects", "nodes"]:
		var values: Array = frames.map(func(f: Dictionary) -> float: return float(f[key]))
		values.sort()
		var n := values.size()
		d.step("%s: median %.1f, p95 %.1f, max %.1f (%d frames)" % [key, values[n / 2], values[mini(n - 1, n * 95 / 100)], values[n - 1], n])
	RenderingServer.frame_pre_draw.disconnect(pre)
	RenderingServer.frame_post_draw.disconnect(post)
	for limit in [50.0, 100.0, 250.0]:
		var slow := frames.filter(func(f: Dictionary) -> bool: return f.other_ms > limit)
		d.step("frames with more than %.0f ms out of the draw: %d of %d" % [limit, slow.size(), frames.size()])


## The parts in the view at the start: the meshes in the frustum by the
## node under the world, with their surfaces (a draw call each, about) and
## their triangles.
func _breakdown(d: PlaytestDriver) -> void:
	var camera := d.viewport().get_camera_3d()
	var planes := camera.get_frustum()
	var root := d.world()
	var groups := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if not (node is GeometryInstance3D) or not (node as GeometryInstance3D).is_visible_in_tree():
			continue
		var g := node as GeometryInstance3D
		var aabb := g.global_transform * g.get_aabb()
		var inside := true
		for plane in planes:
			var c := aabb.get_center()
			var r := aabb.size.length() / 2.0
			if plane.distance_to(c) > r:
				inside = false
				break
		if not inside:
			continue
		var path := str(root.get_path_to(g)).split("/")
		var key := path[0] if path.size() > 0 else "?"
		if path.size() > 1 and key != "Trees":
			key += "/" + path[1].left(24)
		var surfaces := 0
		var triangles := 0
		var mesh: Mesh = null
		var copies := 1
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
			copies = (g as MultiMeshInstance3D).multimesh.visible_instance_count
			if copies < 0:
				copies = (g as MultiMeshInstance3D).multimesh.instance_count
		if mesh != null:
			surfaces = mesh.get_surface_count()
			for i in surfaces:
				var arrays := mesh.surface_get_arrays(i) if mesh is ArrayMesh else []
				if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null:
					triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var entry: Dictionary = groups.get(key, {"nodes": 0, "surfaces": 0, "triangles": 0})
		entry.nodes += 1
		entry.surfaces += surfaces
		entry.triangles += triangles * maxi(copies, 0)
		groups[key] = entry
	var keys := groups.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return groups[a].surfaces > groups[b].surfaces)
	for key: String in keys.slice(0, 14):
		d.step("in the view: %s: %d nodes, %d surfaces, %d triangles" % [key, groups[key].nodes, groups[key].surfaces, groups[key].triangles])
