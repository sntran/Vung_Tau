extends RefCounted
# town_front_shots. Plan 0036, step 1 (R3, R4): the parts of the houses of the
# town from near, on Low: for each ground floor of TownParts, the picture of the
# nearest lot to a point in the town that has it, with the eye of a person
# EYE_M in front of the wall. The files are for my look; the test checks
# that a lot with each ground floor is there and that no picture is flat.
# --parts=shop,cafe takes only some ground floors.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=09:30 --quality=low --traffic=off

const FROM := Vector2(1450.0, -1250.0)
const EYE_M := 6.5
const EYE := 1.7


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	w.town.prepare_at(Vector3(FROM.x, 0.0, FROM.y), 600.0)
	var only: PackedStringArray = GameState.arg_value("parts").split(",", false)
	for i in TownParts.GROUNDS.size():
		var name := TownParts.GROUNDS[i]
		if not only.is_empty() and not only.has(name):
			continue
		var at := w.town.fronts.nearest_lot(i, FROM, EYE_M + 1.0, EYE_M)
		if not d.expect(not at.is_empty(), "a lot of the town has the ground floor %s" % name):
			continue
		var eye: Vector3 = at.middle + at.normal * EYE_M + (at.normal as Vector3).cross(Vector3.UP) * 2.5
		eye.y = w.ground_height(eye.x, eye.z) + EYE
		await d.fly_to(eye, at.middle + Vector3(0.0, 2.4, 0.0))
		await d.wait_seconds(1.0)
		await d.wait_frames(6)
		await d.screenshot(name)
		d.expect_not_flat(name)
	d.fly_end()
