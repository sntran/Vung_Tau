extends RefCounted
# le_loi_look. The same walk on Lê Lợi with the two looks of the houses: run 1
# with the houses of today (the boxes of the town), run 2 with the houses from
# the data of 2019 (--look=data: tools/city/lots.py, scenes/world/data_lots.gd).
# Each run takes the same screenshots: along the street, the fronts on each
# side, and a view from above. Then the player walks 120 m along the street
# with the joystick (real input), and the run writes the cost of each frame
# (frame_walk) and the parts in the view. The checks: the walk does not stop
# (no house on the road), the frame is not one flat color, and in run 2 each
# lot of the file has its house and the player is never in a lot.
# sizes: 1280x720
# phase: --world=vung_tau --start=le_loi --start-time=09:30 --quality=low --look=old
# phase: --world=vung_tau --start=le_loi --start-time=09:30 --quality=low --look=data

const FrameWalk := preload("res://playtests/frame_walk.gd")
const LENGTH := 120.0


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	# The town builds its chunks near the player after the first frame.
	await d.wait_seconds(8.0)
	var data_look := DataLots.wanted()
	if data_look:
		if not d.expect(w.data_lots != null, "the world has the houses of the data (data/geo/build/lots.json)"):
			return
		d.expect(w.data_lots.lots.size() > 1000, "the file has the lots of the old center: %d" % w.data_lots.lots.size())
		d.expect(w.town.fronts.instances > 60, "the houses near the player have their parts: %d" % w.town.fronts.instances)
		d.step("the parts of the houses: %d with %d triangles, at most %.1f ms in a frame; the street trees in lots left out: %d" % [
				w.town.fronts.instances, w.town.fronts.triangles, w.town.fronts.slowest_us / 1000.0, w.street_trees.skipped])
	else:
		d.expect(w.data_lots == null, "the world has no houses of the data with --look=old")
	var start := d.state().player as Vector3
	var route := d.road_route("Lê Lợi", start, LENGTH + 30.0)
	if not d.expect(PlaytestDriver._length(route) >= LENGTH, "Lê Lợi is %.0f m long from the start" % PlaytestDriver._length(route)):
		return
	var from := PlaytestDriver.route_distance(route, start)
	var ahead := PlaytestDriver.route_point(route, from + 40.0)
	await d.screenshot("street")
	d.expect_not_flat("the street")
	# The fronts on each side, 18 m ahead, at the height of the first floor.
	var at := PlaytestDriver.route_point(route, from + 18.0)
	var along := (ahead - start).normalized()
	var left := Vector3(along.z, 0.0, -along.x)
	for side: Array in [["left", 1.0], ["right", -1.0]]:
		var target := at + left * float(side[1]) * 11.0 + Vector3(0, 4.0, 0)
		await d.look_at_point(target, 3.0, 20.0)
		await d.wait_seconds(1.0)
		await d.screenshot("front_%s" % side[0])
	# The view from above: 30 m up, behind the start, toward the street ahead.
	await d.fly_to(start - along * 25.0 + Vector3(0, 30.0, 0), PlaytestDriver.route_point(route, from + 70.0))
	await d.wait_seconds(2.0)
	await d.screenshot("above")
	d.fly_end()
	await d.wait_frames(2)
	await d.look_at_point(ahead + Vector3(0, 1.6, 0), 3.0, 20.0)
	FrameWalk.new()._breakdown(d)
	var frames: Array[Dictionary] = []
	var last := [Time.get_ticks_usec()]
	var in_lot := [0]
	var record := func() -> void:
		var now := Time.get_ticks_usec()
		frames.append({
			"frame_ms": (now - last[0]) / 1000.0,
			"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		})
		last[0] = now
		if data_look:
			var p: Vector3 = d.state().player
			if w.data_lots.lot_at(p.x, p.z) >= 0:
				in_lot[0] += 1
	var reached := true
	# At two times the speed of the game: with the trees of plan 0037 the walk took more than TIME_LIMIT on a slow computer of CI.
	d.set_time_scale(2.0)
	for part in 2:
		if not await d.stick_along(route, from + LENGTH * (part + 1) / 2.0, record, 12.0):
			reached = false
			break
		await d.screenshot("walk_%d" % (part + 1))
	d.set_time_scale(1.0)
	d.expect(reached, "the player walks %.0f m along Lê Lợi" % LENGTH)
	if data_look:
		d.expect(in_lot[0] == 0, "the player is never in a lot: %d frames" % in_lot[0])
	if frames.size() < 10:
		d.fail("the walk has too few frames: %d" % frames.size())
		return
	for key in ["frame_ms", "draw_calls", "triangles"]:
		var values: Array = frames.map(func(f: Dictionary) -> float: return float(f[key]))
		values.sort()
		var n := values.size()
		d.step("%s: median %.1f, p95 %.1f, max %.1f (%d frames)" % [key, values[n / 2], values[mini(n - 1, n * 95 / 100)], values[n - 1], n])
