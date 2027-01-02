extends RefCounted
# PT-104 street_look. Plan 0037, R3 and R5: how the streets look on Low. Ten places, each
# with a real photo of the same street, at 14:00 with the shade of the sun and without it, and
# a street, the beach, and a hill at the other hours. The photos are of 2014 to 2018
# (data/look/street_photos.json and docs/reference/mapillary/; plan 0038, audit 1).
# --looks=tcd,hem takes only some places. tools/look/street_look.py puts the photo and the
# picture side by side and measures the colors. The runs 4 and 5 use the renderer of the web:
# its colors were wrong before (plan 0037, step 1), so the test also compares the two pictures.
# sizes: 1280x720
# phase: --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=low --traffic=some --shade=on --looks=tcd,le_loi,le_hong_phong,thuy_van
# phase: --world=vung_tau --start=bai_truoc --start-time=14:00 --quality=low --traffic=some --shade=on --looks=ba_cu,ha_long,hem,bai_truoc
# phase: --world=vung_tau --start=bai_truoc --start-time=14:00 --quality=low --traffic=some --shade=on --looks=ba_cu,beach,hill --hours=360,540,1030,1200
# phase: --renderer=compatibility --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=low --traffic=some --shade=on --looks=tcd,le_loi,ba_cu,hem
# phase: --renderer=compatibility --world=vung_tau --start=bai_truoc --start-time=14:00 --quality=low --traffic=some --shade=on --looks=ba_cu,beach --hours=420,1020,1200
# phase: --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=low --traffic=some --shade=on --looks=thuy_van_south,thuy_van_beach

## The most that the picture with the shade can be lighter than the one without it (0 to 1). On the web, the low sun
## of 17:00 makes the beach 0.035 lighter. With the error of the web, Trương Công Định was 0.09 lighter.
const MORE_LIGHT := 0.05
const LIMITS := {"draw_calls": 600, "triangles": 300000}
## id -> the eye (x, z), its height over the ground, the target (x, z), and its height.
const VIEWS := {
	# The corner with Hoàng Hoa Thám.
	"tcd": [Vector2(308, 145), 1.7, Vector2(284, 137), 2.0],
	# The corner with Ba Cu.
	"le_loi": [Vector2(4, -493), 1.7, Vector2(34, -494), 2.0],
	"le_hong_phong": [Vector2(2189, -478), 1.7, Vector2(2218, -523), 7.0],
	"thuy_van": [Vector2(2298, 26), 1.7, Vector2(2296, -30), 3.0],
	"thuy_van_south": [Vector2(1735, 1080), 1.6, Vector2(1744, 1052), 2.0],
	"thuy_van_beach": [Vector2(1885, 684), 1.6, Vector2(1896, 704), 1.6],
	"ba_cu": [Vector2(246.4, -650.3), 1.6, Vector2(272.4, -665.3), 2.6],
	"ha_long": [Vector2(-46, 285.9), 1.6, Vector2(-21.4, 268.7), 2.6],
	"hem": [Vector2(1467.8, -1427), 1.6, Vector2(1441.6, -1441.5), 2.6],
	"bai_truoc": [Vector2(103, 179), 1.6, Vector2(120, 78), 3.0],
	"beach": [Vector2(10, 60), 1.6, Vector2(-5, 190), 6.0],
	"hill": [Vector2(-40, 520), 40.0, Vector2(60, 100), 0.0],
}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null and w.sun_shade != null, "the Vũng Tàu world has the shade of the sun"):
		return
	await d.wait_ground(200.0)
	d.hold_clock()
	var looks: PackedStringArray = GameState.arg_value("looks").split(",", false)
	var hours: PackedStringArray = GameState.arg_value("hours").split(",", false)
	if hours.is_empty():
		hours = ["840"]
	for id: String in looks:
		var view: Array = VIEWS[id]
		var eye := Vector3(view[0].x, 0.0, view[0].y)
		var target := Vector3(view[2].x, 0.0, view[2].y)
		w.prepare_at(eye, VungTau.ground_detail.mid)
		w.town.prepare_at(eye, TownField.range_end)
		eye.y = w.ground_height(eye.x, eye.z) + float(view[1])
		target.y = w.ground_height(target.x, target.z) + float(view[3])
		await d.fly_to(eye, target)
		await d.wait_ground(120.0)
		await d.wait_seconds(1.5)
		for hour in hours:
			w.update_time(int(hour), GameState.day)
			SunShade.mode = "on"
			w.sun_shade.prepare_at(eye)
			await d.wait_frames(8)
			w.get_tree().paused = true
			await d.wait_frames(3)
			var name := id if hours.size() == 1 else "%s_%02d%02d" % [id, int(hour) / 60, int(hour) % 60]
			var with := _cost()
			var light := _light(w)
			await d.screenshot(name)
			d.expect_not_flat(name)
			SunShade.mode = "off"
			w.get_tree().paused = false
			await d.wait_frames(3)
			w.get_tree().paused = true
			await d.wait_frames(3)
			var without := _cost()
			# The shade takes light away. The web added light in the sun before.
			d.expect(light <= _light(w) + MORE_LIGHT, "%s: the picture with the shade is not lighter than the one without it: %.3f and %.3f"
					% [name, light, _light(w)])
			if hours.size() == 1:
				await d.screenshot(name + "_no_shade")
			SunShade.mode = "on"
			w.get_tree().paused = false
			print("street_look: %s: draw calls %d, triangles %d (the shade: %d and %d)" % [name, with[0], with[1],
					with[0] - without[0], with[1] - without[1]])
			d.expect(with[0] <= LIMITS.draw_calls and with[1] <= LIMITS.triangles,
					"%s: at most %d draw calls and %d triangles: %d and %d" % [name, LIMITS.draw_calls, LIMITS.triangles, with[0], with[1]])
	d.fly_end()


static func _cost() -> Array[int]:
	return [int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))]


## The mean light of the picture that shows now, without the sky (0 to 1).
static func _light(w: VungTau) -> float:
	var picture := w.get_viewport().get_texture().get_image()
	var size := picture.get_size()
	var part := picture.get_region(Rect2i(0, size.y / 2, size.x, size.y / 2))
	part.resize(64, 32, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in 32:
		for x in 64:
			sum += part.get_pixel(x, y).get_luminance()
	return sum / 2048.0
