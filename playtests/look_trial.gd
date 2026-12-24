extends RefCounted
# A trial of the look, not for main: the light and the colors of the photos of January (Trương Công Định,
# 2025-01-05 14:00, docs/reference/mapillary/), and a small quán cóc on Lê Lợi, with the renderer of the web, on Low.
# "tcd" stands at the place of the photo 3552164848422917. VungTau.trial changes the numbers of the light.
# phase: --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=low --traffic=some --renderer=compatibility
const VIEWS := [{"id": "tcd", "eye": [1218.4, -1309.3], "to": [1234.7, -1334.5], "up": 1.45, "to_up": 2.6, "minute": 840}, {"id": "c", "corner": [55.6, -1142.6, 20], "models": [["sitter_1", -0.66, -0.03, 0.1, 90], ["sitter_3", -1.15, -0.03, 1.15, -90], ["cub_50", -3.2, 0, 0.6, 60, "#2E6B5E"]], "eye": [55, -1150], "to": [45, -1120], "to_up": 2.6, "minute": 920}, {"id": "b", "eye": [52, -1200], "to": [62, -1185], "to_up": 2.4, "minute": 920}, {"id": "q", "eye": [53.9, -1147.2], "to": [55.2, -1141.6], "up": 1.4, "to_up": 1.0, "minute": 920}, {"id": "hem", "eye": [1500, -1420], "to": [1520, -1400], "to_up": 2.6, "minute": 560}]


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	await d.wait_ground(200.0)
	d.hold_clock()
	for v: Dictionary in VIEWS:
		if v.has("corner"):
			var c: Array = v.corner
			var at := Vector3(c[0], 0.0, c[1])
			w.prepare_at(at, VungTau.ground_detail.mid)
			await d.fly_to(at + Vector3(0, 5, 5), at)
			await d.wait_ground(120.0)
			at.y = w.ground_height(at.x, at.z)
			var corner: Node3D = TrialCorner.make(at, deg_to_rad(float(c[2])))
			w.add_child(corner)
			for m: Array in v.models:
				var model := WorldModel.make(str(m[0]), Color(str(m[5])) if m.size() > 5 else WorldMaterials.DEFAULT_PAINT)
				model.position = corner.to_global(Vector3(m[1], m[2], m[3]))
				model.rotation.y = corner.rotation.y + deg_to_rad(float(m[4]))
				w.add_child(model)
		var eye := Vector3(v.eye[0], 0.0, v.eye[1])
		var to := Vector3(v.to[0], 0.0, v.to[1])
		w.prepare_at(eye, VungTau.ground_detail.mid)
		w.town.prepare_at(eye, TownField.range_end)
		eye.y = w.ground_height(eye.x, eye.z) + float(v.get("up", 1.7))
		to.y = w.ground_height(to.x, to.z) + float(v.get("to_up", 3.0))
		await d.fly_to(eye, to)
		await d.wait_ground(120.0)
		await d.wait_seconds(1.5)
		w.update_time(int(v.get("minute", 840)), GameState.day)
		await d.wait_frames(8)
		var t := Time.get_ticks_usec()
		await d.wait_frames(10)
		print("LOOK %s: %.0f ms a frame, draws %d, triangles %d" % [v.id, (Time.get_ticks_usec() - t) / 10000.0,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		await d.screenshot(str(v.id))
	d.fly_end()
