extends RefCounted
# A trial, not for main (plan 0039): the surfaces of a street with relief, gloss, and dark corners. The same
# views at 14:00 and at 17:00 with the renderer of the web, and the time of a frame.
# phase: --renderer=compatibility --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=low --traffic=off --shade=on
const VIEWS := {
	"shop": [Vector2(1462.5, -1429.0), 1.6, Vector2(1447.0, -1445.0), 1.7],
	"hem": [Vector2(1467.8, -1427), 1.6, Vector2(1441.6, -1441.5), 2.6],
	"front": [Vector2(1227.0, -1312.5), 1.5, Vector2(1236.0, -1320.0), 1.7],
}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	await d.wait_ground(200.0)
	d.hold_clock()
	for id: String in VIEWS:
		var view: Array = VIEWS[id]
		var eye := Vector3(view[0].x, 0.0, view[0].y)
		var target := Vector3(view[2].x, 0.0, view[2].y)
		w.prepare_at(eye, VungTau.ground_detail.mid)
		w.town.prepare_at(eye, TownField.range_end)
		eye.y = w.ground_height(eye.x, eye.z) + float(view[1])
		target.y = w.ground_height(target.x, target.z) + float(view[3])
		await d.fly_to(eye, target)
		await d.wait_ground(120.0)
		await d.wait_seconds(1.0)
		for hour: int in [840]:
			w.update_time(hour, GameState.day)
			SunShade.mode = "on"
			w.sun_shade.prepare_at(eye)
			await d.wait_frames(8)
			var t := Time.get_ticks_usec()
			await d.wait_frames(12)
			print("TIME %s %d: %.0f ms, draws %d, triangles %d" % [id, hour, (Time.get_ticks_usec() - t) / 12000.0,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
			await d.screenshot("%s_%d" % [id, hour])
	d.fly_end()
