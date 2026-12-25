extends RefCounted
# parked_motorbikes (plan 0009, R13). In the Vũng Tàu world at 10:00, the
# rows of parked motorbikes of the old center and the motorbikes in front of
# the street houses. A row has the three models of Parked.MODELS: the scooter
# of World and the two old motorbikes with gears of tools/bikes/build.py.
# Checks: each row of data/world/parked_rows.json is there with its count;
# each model is in the rows; some street houses have motorbikes in front. The
# camera looks at some rows from the road for a screenshot of each. A view on
# High takes about 40 s under lavapipe, so the views are in four runs (in CI one
# run of seven views took more than 300 s: report 0009, section 11; on a
# slow machine of CI run 1 with four views took 301 s: plan 0032; and with the
# shade of plan 0037 run 1 with two views took 300 s on such a machine).
# sizes: 1280x720
# phase: --world=vung_tau --start=le_loi --start-time=10:00 --quality=high --renderer=forward_plus
# phase: --world=vung_tau --start=le_loi --start-time=10:00 --quality=high --renderer=forward_plus
# phase: --world=vung_tau --start=le_loi --start-time=10:00 --quality=high --renderer=forward_plus
# phase: --world=vung_tau --start=le_loi --start-time=10:00 --quality=high --renderer=forward_plus

## The rows of the screenshots of each run (run 1 counts the rows and looks at the houses, run 4 also takes the near look).
const SHOTS := [[], ["tran_hung_dao_cho", "nam_ky_khoi_nghia_cho"], ["truong_cong_dinh_nga_nam", "cho_xom_luoi"], ["ba_cu_le_lai"]]


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null and w.parked != null, "the Vũng Tàu world has the parked rows"):
		return
	await d.wait_ground()
	d.hold_clock()
	if d.phase > 1:
		await _views(d, w, SHOTS[d.phase - 1])
		# A near look at the row of Ba Cu: the three models side by side.
		if d.phase == 4 and w.parked.rows.has(SHOTS[3][0]):
			await _shot(d, w, w.parked.rows[SHOTS[3][0]].points, 6, "near", 2.5, 1.5)
		d.fly_end()
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ParkedRows.PATH))
	var counts := {}
	for entry: Dictionary in parsed.rows:
		var shown: Dictionary = w.parked.rows.get(entry.id, {})
		if not d.expect(not shown.is_empty(), "the row %s is there" % entry.id):
			continue
		d.expect((shown.node as WorldRow).count() == int(entry.count), "the row %s has %d motorbikes: %d" % [
				entry.id, int(entry.count), (shown.node as WorldRow).count()])
		for model_id: String in Parked.MODELS:
			counts[model_id] = int(counts.get(model_id, 0)) + (shown.node as WorldRow).items_of(model_id).size()
	d.step("the motorbikes of the rows by model: %s" % counts)
	for model_id: String in Parked.MODELS:
		d.expect(int(counts.get(model_id, 0)) > 0, "the rows have the model %s" % model_id)
	if w.houses != null:
		var houses: Dictionary = w.parked.rows.get("houses", {})
		d.expect(not houses.is_empty() and not (houses.points as Array).is_empty(),
				"some street houses have motorbikes in front: %d" % (houses.get("points", []) as Array).size())
		if not houses.is_empty() and (houses.points as Array).size() > 2:
			await _shot(d, w, houses.points, (houses.points as Array).size() / 2, "houses")
	d.fly_end()


## A screenshot of each row of the list, from the road.
func _views(d: PlaytestDriver, w: VungTau, rows: Array) -> void:
	for row_id: String in rows:
		if w.parked.rows.has(row_id):
			var points: Array = w.parked.rows[row_id].points
			await _shot(d, w, points, points.size() / 4, row_id)


## The camera on the road side of a motorbike of a row, "out" m out and "back"
## m back along the row, at eye height; it looks along the row.
func _shot(d: PlaytestDriver, w: VungTau, points: Array, index: int, name: String, out_m := 7.0, back_m := 6.0) -> void:
	var at: Vector3 = points[index]
	var next: Vector3 = points[mini(index + 1, points.size() - 1)]
	if next.distance_to(at) < 0.1 or next.distance_to(at) > 4.0:
		next = points[maxi(index - 1, 0)]
	var along := ((next - at) * Vector3(1, 0, 1)).normalized()
	var out := along.cross(Vector3.UP)
	if w.road_at(at + out * 6.0).is_empty() and not w.road_at(at - out * 6.0).is_empty():
		out = -out
	var eye := at + out * out_m - along * back_m
	eye.y = w.ground_height(eye.x, eye.z) + Player.EYE_HEIGHT
	await d.fly_to(eye, at + along * 3.0 + Vector3(0, 0.5, 0))
	await d.wait_ground(90.0)
	await d.wait_seconds(2.0)
	await d.screenshot(name)
	d.expect_not_flat(name)
