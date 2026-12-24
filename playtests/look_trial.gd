extends RefCounted
# A trial of the look, not for main: the light, the shade, the worn walls, and a small quán cóc on Lê Lợi,
# with the renderer of the web, on Low, at 09:20 and at 15:20.
# phase: --world=vung_tau --start=le_loi --start-time=09:20 --quality=low --traffic=some --renderer=compatibility
# phase: --world=vung_tau --start=le_loi --start-time=15:20 --quality=low --traffic=some --renderer=compatibility
const VIEWS := {"corner": [55.6, -1142.6, 20], "models": [["sitter_1", -0.66, -0.03, 0.1, 90], ["sitter_3", -1.15, -0.03, 1.15, -90], ["cub_50", -3.2, 0, 0.6, 60, "#2E6B5E"]], "views": [{"id": "c", "eye": [55, -1150], "to": [45, -1120], "to_up": 2.6}, {"id": "q", "eye": [53.9, -1147.2], "to": [55.2, -1141.6], "up": 1.4, "to_up": 1.0}, {"id": "b", "eye": [52, -1200], "to": [62, -1185], "to_up": 2.4}, {"id": "hem", "eye": [1500, -1420], "to": [1520, -1400], "to_up": 2.6}]}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	await d.wait_ground(200.0)
	d.hold_clock()
	var data := VIEWS
	if data.has("corner") and ResourceLoader.exists("res://scenes/world/trial_corner.gd"):
		var c: Array = data.corner
		var at := Vector3(c[0], 0.0, c[1])
		w.prepare_at(at, VungTau.ground_detail.mid)
		await d.fly_to(at + Vector3(0, 5, 5), at)
		await d.wait_ground(120.0)
		at.y = w.ground_height(at.x, at.z) + float(data.get("lift", 0.0))
		var corner: Node3D = load("res://scenes/world/trial_corner.gd").make(at, deg_to_rad(float(c[2])))
		w.add_child(corner)
		for m: Array in data.get("models", []):
			var model := WorldModel.make(str(m[0]), Color(str(m[5])) if m.size() > 5 else WorldMaterials.DEFAULT_PAINT)
			model.position = corner.to_global(Vector3(m[1], m[2], m[3]))
			model.rotation.y = corner.rotation.y + deg_to_rad(float(m[4]))
			w.add_child(model)
	for v: Dictionary in data.views:
		var eye := Vector3(v.eye[0], 0.0, v.eye[1])
		var to := Vector3(v.to[0], 0.0, v.to[1])
		w.prepare_at(eye, VungTau.ground_detail.mid)
		w.town.prepare_at(eye, TownField.range_end)
		eye.y = w.ground_height(eye.x, eye.z) + float(v.get("up", 1.7))
		to.y = w.ground_height(to.x, to.z) + float(v.get("to_up", 3.0))
		await d.fly_to(eye, to)
		await d.wait_ground(120.0)
		await d.wait_seconds(2.0)
		await d.wait_frames(8)
		var t := Time.get_ticks_usec()
		await d.wait_frames(10)
		print("LOOK %s: %.0f ms a frame, draws %d, triangles %d" % [v.id, (Time.get_ticks_usec() - t) / 10000.0,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		await d.screenshot("%s_%d" % [v.id, d.phase])
	d.fly_end()
