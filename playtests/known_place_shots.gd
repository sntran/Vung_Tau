extends RefCounted
# PT-102 known_place_shots. Plan 0036, step 5 (R14): the stand-ins of the nine
# known places with no model of World, on Low at 09:30. For each place, one or two
# pictures from the eye of a person on the street and one from higher. The place is
# there, its draw calls and triangles stay in the budget of Low, and no picture is flat.
# --places=ben_xe,nga_nam takes only some places.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=09:30 --quality=low --traffic=off --places=cho_vung_tau,ben_xe,nga_nam,vong_xoay_lon
# phase: --world=vung_tau --start=bai_truoc --start-time=09:30 --quality=low --traffic=off --places=cho_phuong_1,cho_xom_luoi,nha_tho_vung_tau
# phase: --world=vung_tau --start=bai_truoc --start-time=09:30 --quality=low --traffic=off --places=tuong_tran_hung_dao,chua_tam_bao

const LIMITS := {"draw_calls": 600, "triangles": 300000}
## The boxes of the town in this range are there before the picture (m); the others come with the tasks.
const NEAR_M := 350.0
## place -> [[the name, the eye (x, z), its height over the ground, the target (x, z), its height over the ground], ...]
const VIEWS := {
	"cho_vung_tau": [["gate", Vector2(1364, -458), 1.7, Vector2(1345, -470), 3.0], ["side", Vector2(1268, -472), 1.7, Vector2(1300, -505), 3.0], ["high", Vector2(1375, -420), 24.0, Vector2(1300, -515), 4.0]],
	"cho_phuong_1": [["gate", Vector2(112, -641), 1.7, Vector2(131, -648), 3.0], ["high", Vector2(110, -622), 24.0, Vector2(158, -705), 3.0]],
	"cho_xom_luoi": [["street", Vector2(206, 253), 1.7, Vector2(228, 241), 1.6], ["high", Vector2(196, 262), 9.0, Vector2(228, 243), 1.0]],
	"nha_tho_vung_tau": [["front", Vector2(314, -250), 1.7, Vector2(341, -263), 9.0], ["side", Vector2(345, -228), 1.7, Vector2(364, -268), 5.0], ["high", Vector2(300, -220), 20.0, Vector2(355, -270), 8.0]],
	"tuong_tran_hung_dao": [["front", Vector2(346, 126), 1.7, Vector2(361, 141.5), 6.0], ["high", Vector2(335, 128), 9.0, Vector2(361, 141.5), 5.0]],
	"nga_nam": [["street", Vector2(1203, -1240), 1.7, Vector2(1177, -1245), 3.0], ["high", Vector2(1225, -1225), 20.0, Vector2(1177, -1245), 1.0]],
	"vong_xoay_lon": [["street", Vector2(1964, -575), 1.7, Vector2(2049, -598), 8.0], ["high", Vector2(1990, -540), 35.0, Vector2(2049, -598), 5.0]],
	"ben_xe": [["yard", Vector2(1430, -746), 1.7, Vector2(1408.4, -729.9), 3.5], ["high", Vector2(1450, -790), 22.0, Vector2(1410, -735), 2.0]],
	"chua_tam_bao": [["front", Vector2(-768, -1256), 1.7, Vector2(-752, -1272), 5.0], ["high", Vector2(-785, -1250), 14.0, Vector2(-749, -1276), 5.0]],
}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null and w.town != null and w.town.stand_ins != null, "the Vũng Tàu world has the stand-ins"):
		return
	await d.wait_ground()
	d.hold_clock()
	var only: PackedStringArray = GameState.arg_value("places").split(",", false)
	for id: String in VIEWS:
		if not only.is_empty() and not only.has(id):
			continue
		for view: Array in VIEWS[id]:
			var eye := Vector3(view[1].x, 0.0, view[1].y)
			var target := Vector3(view[3].x, 0.0, view[3].y)
			w.prepare_at(eye, VungTau.ground_detail.mid)
			w.town.prepare_at(eye, NEAR_M)
			eye.y = w.ground_height(eye.x, eye.z) + float(view[2])
			target.y = w.ground_height(target.x, target.z) + float(view[4])
			await d.fly_to(eye, target)
			await d.wait_ground(120.0)
			await d.wait_seconds(1.5)
			await d.wait_frames(8)
			var draw_calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			var name := "%s_%s" % [id, view[0]]
			print("known_place_shots: %s draw calls %d, triangles %d" % [name, draw_calls, triangles])
			d.expect(draw_calls <= LIMITS.draw_calls, "%s: at most %d draw calls: %d" % [name, LIMITS.draw_calls, draw_calls])
			d.expect(triangles <= LIMITS.triangles, "%s: at most %d triangles: %d" % [name, LIMITS.triangles, triangles])
			await d.screenshot(name)
			d.expect_not_flat(name)
		d.expect(w.town.stand_ins.places.has(id), "%s has its stand-in" % id)
	d.fly_end()
