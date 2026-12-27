extends RefCounted
# old_center_streets. The streets of the old center with the two looks of the
# houses: runs 1 and 3 with the houses of today (the boxes of the town), runs
# 2 and 4 with the houses from the data of 2019 (--look=data:
# tools/city/lots.py, scenes/world/data_lots.gd). Runs 1 and 2 take the same
# screenshots at four places (the corner of Lê Lợi and Ba Cu, Ba Cu, Lê Lai,
# and Nguyễn Văn Trỗi). In runs 3 and 4 (--part=ride) the player rides the
# scooter RIDE m along Ba Cu with the joystick (real input): in run 4 the
# houses of the pieces ahead come while the player rides. The run writes the
# cost of each frame. The checks: the ride does not stop (no house on the
# road), the frames are not one flat color, the player is never in a lot, and
# in run 4 no frame of the ride takes more than HITCH_MS more than the median
# (the build of a piece of the street). The ride is in its own runs because of
# the limit of 180 s of game time for one run.
# sizes: 1280x720
# phase: --world=vung_tau --start=le_loi --start-time=09:30 --quality=low --look=old
# phase: --world=vung_tau --start=le_loi --start-time=09:30 --quality=low --look=data
# phase: --world=vung_tau --start=le_loi --start-time=09:30 --quality=low --ride --part=ride --look=old
# phase: --world=vung_tau --start=le_loi --start-time=09:30 --quality=low --look=data --ride --part=ride

const FrameWalk := preload("res://playtests/frame_walk.gd")
const TrafficRide := preload("res://playtests/traffic_ride.gd")
const Rider := preload("res://scripts/playtest_rider.gd")
const RIDE := 400.0
const RIDE_KMH := 25.0
## The places of the screenshots: [name, road, a point near it (x, z), the
## distance along the road from that point, the distance to look ahead]. The
## route goes from the point in one direction, thus the distances are not
## less than 0 (the near end of the route).
const SPOTS := [
	["le_loi_ba_cu", "Lê Lợi", Vector2(23, -503), 35.0, -35.0],
	["ba_cu", "Ba Cu", Vector2(280, -672), 40.0, 60.0],
	["le_lai", "Lê Lai", Vector2(427, -758), 60.0, 40.0],
	["nguyen_van_troi", "Nguyễn Văn Trỗi", Vector2(347, -977), 50.0, 40.0],
]
## The most time of a frame of the ride over the median (ms) in run 4.
const HITCH_MS := 400.0
## Report 0009, D-0009-30: the budget of Low (PT-69) holds on the streets with
## the houses of the data, at each place of run 2 and at each frame of the ride of run 4.
const LIMITS := {"draw_calls": 600, "triangles": 300000}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	var data_look := DataLots.wanted()
	if data_look:
		if not d.expect(w.data_lots != null, "the world has the houses of the data (data/geo/build/lots.json)"):
			return
		d.expect(w.data_lots.lots.size() > 1000, "the file has the lots of the old center: %d" % w.data_lots.lots.size())
		d.step("the street trees in lots that the game left out: %d" % w.street_trees.skipped)
	if GameState.arg_value("part") == "ride":
		await _ride(d, w, data_look)
		return
	for spot: Array in SPOTS:
		await _spot(d, w, spot, data_look)


## Puts the player on the road near the point, waits for the town, and takes
## the screenshot along the road.
func _spot(d: PlaytestDriver, w: VungTau, spot: Array, data_look: bool) -> void:
	var near := Vector3(spot[2].x, 0.0, spot[2].y)
	var route := d.road_route(str(spot[1]), near, 400.0)
	if not d.expect(route.size() >= 2, "%s has a road" % spot[1]):
		return
	var from := PlaytestDriver.route_distance(route, near)
	var at := PlaytestDriver.route_point(route, clampf(from + float(spot[3]), 0.0, PlaytestDriver._length(route)))
	var ahead := PlaytestDriver.route_point(route, clampf(from + float(spot[3]) + float(spot[4]), 0.0,
			PlaytestDriver._length(route)))
	var along := ahead - at
	await d.start_at(at, rad_to_deg(atan2(-along.x, -along.z)))
	if data_look:
		w.data_lots.build_all()
	await d.wait_seconds(3.0)
	await d.look_at_point(ahead + Vector3(0, 2.0, 0), 3.0, 20.0)
	await d.wait_seconds(1.0)
	await d.screenshot(str(spot[0]))
	d.expect_not_flat(str(spot[0]))
	if data_look:
		var draw_calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		d.expect(draw_calls <= LIMITS.draw_calls and triangles <= LIMITS.triangles, "%s: the budget of Low holds (%d of %d draw calls, %d of %d triangles)" % [
				spot[0], draw_calls, LIMITS.draw_calls, triangles, LIMITS.triangles])


## Rides along Ba Cu from Lê Lợi, with a screenshot at each quarter of the ride.
func _ride(d: PlaytestDriver, w: VungTau, data_look: bool) -> void:
	var start := Vector3(23, 0.0, -503)
	var route := d.road_route("Ba Cu", start, RIDE + 30.0)
	if not d.expect(PlaytestDriver._length(route) >= RIDE, "Ba Cu is %.0f m long from Lê Lợi" % PlaytestDriver._length(route)):
		return
	# I ride in my lane, and I look at the traffic (CI run 51990668545, 2026-12-26: I rode on the middle line with no look, and into the
	# side of a taxi that turned).
	route = TrafficRide._offset(route, GeoData.asphalt_of(w.road_at(PlaytestDriver.route_point(route, 20.0)), 12.0) / 4.0)
	var from := PlaytestDriver.route_distance(route, start) + 8.0
	var at := PlaytestDriver.route_point(route, from)
	var next := PlaytestDriver.route_point(route, from + 10.0)
	await d.start_at(at, rad_to_deg(atan2(-(next - at).x, -(next - at).z)))
	var rider: Object = Rider.new(w, d.main().player, route, RIDE_KMH)
	if data_look:
		w.data_lots.build_all()
	await d.wait_seconds(5.0)
	w.town.fronts.slowest_us = 0
	var frames: Array[Dictionary] = []
	var last := [Time.get_ticks_usec()]
	var in_lot := [0]
	var record := func() -> void:
		var now := Time.get_ticks_usec()
		frames.append({
			"frame_ms": (now - last[0]) / 1000.0,
			"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			# Plan 0032 (D11): the triangles of the traffic (of the frame before:
			# the counts of the renderer are of the last frame that it drew).
			"traffic": int(w.traffic.view.cost().triangles) if w.traffic != null and w.traffic.view != null else 0,
		})
		last[0] = now
		if data_look:
			var p: Vector3 = d.state().player
			if w.data_lots.lot_at(p.x, p.z) >= 0:
				in_lot[0] += 1
	var reached := true
	for part in 4:
		# The time of the screenshots and of the counts between the parts is not a frame of the ride.
		last[0] = Time.get_ticks_usec()
		if not await d.ride_along(route, from + RIDE * (part + 1) / 4.0, RIDE_KMH, record, false, 60.0, Callable(), "", false, rider.speed, rider.aside):
			reached = false
			break
		await d.screenshot("ride_%d" % (part + 1))
		if part == 1:
			# What is in the view in the middle of the ride.
			FrameWalk.new()._breakdown(d)
			await _drawn_by_group(d, w)
			_trees_by_form(d, w)
	d.expect(reached, "the player rides %.0f m along Ba Cu" % RIDE)
	if frames.size() < 10:
		d.fail("the ride has too few frames: %d" % frames.size())
		return
	var medians := {}
	var most := {}
	for key in ["frame_ms", "draw_calls", "triangles"]:
		var values: Array = frames.map(func(f: Dictionary) -> float: return float(f[key]))
		values.sort()
		var n := values.size()
		medians[key] = values[n / 2]
		most[key] = values[n - 1]
		d.step("%s: median %.1f, p95 %.1f, max %.1f (%d frames)" % [key, values[n / 2], values[mini(n - 1, n * 95 / 100)], values[n - 1], n])
	var top: Dictionary = frames[0]
	for f in frames:
		if int(f.triangles) > int(top.triangles):
			top = f
	var traffic_most := 0
	for f in frames:
		traffic_most = maxi(traffic_most, int(f.traffic))
	d.step("the frame with the most triangles: %d, of them about %d of the traffic; the traffic at most %d triangles" % [
			top.triangles, top.traffic, traffic_most])
	if data_look:
		d.expect(most.draw_calls <= LIMITS.draw_calls and most.triangles <= LIMITS.triangles,
				"each frame of the ride keeps the budget of Low: at most %d of %d draw calls and %d of %d triangles" % [
				most.draw_calls, LIMITS.draw_calls, most.triangles, LIMITS.triangles])
	if data_look:
		d.expect(in_lot[0] == 0, "the player is never in a lot: %d frames" % in_lot[0])
		d.step("the parts of the houses take at most %.1f ms in a frame of the ride; the nearest place with only its painted fronts: %s" % [
				w.town.fronts.slowest_us / 1000.0, w.town.fronts.nearest_painted])
		var worst := 0.0
		for f in frames:
			worst = maxf(worst, float(f.frame_ms))
		d.expect(worst - float(medians.frame_ms) < HITCH_MS,
				"no frame of the ride is more than %.0f ms over the median: the worst %.0f ms" % [HITCH_MS, worst])


## The triangles that each group of children of the world draws now (a group
## is the name of the child up to its first "_"): the drawn triangles with
## all, less the drawn triangles with that group hidden.
func _drawn_by_group(d: PlaytestDriver, w: VungTau) -> void:
	var groups := {}
	for child in w.get_children():
		if child is Node3D and (child as Node3D).visible:
			var key := str(child.name).get_slice("_", 0)
			if not groups.has(key):
				groups[key] = []
			groups[key].append(child)
	for key: String in groups:
		await d.wait_frames(4)
		var all := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		for child: Variant in groups[key]:
			if is_instance_valid(child):
				(child as Node3D).visible = false
		await d.wait_frames(4)
		var less := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var less_calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		for child: Variant in groups[key]:
			if is_instance_valid(child):
				(child as Node3D).visible = true
		if absi(all - less) > 5000 or absi(calls - less_calls) > 10:
			d.step("drawn by %s (%d nodes): %d of %d triangles, %d of %d draw calls" % [key, groups[key].size(),
					all - less, all, calls - less_calls, calls])
	await d.wait_frames(3)


## The trees that the field shows now, by form: the trees and their triangles
## (the triangles of one pass; the shadow form only casts the shadows).
func _trees_by_form(d: PlaytestDriver, w: VungTau) -> void:
	var forms := {}
	for child in w.trees.get_children():
		if not child is MultiMeshInstance3D or not (child as MultiMeshInstance3D).visible:
			continue
		var instance := child as MultiMeshInstance3D
		var form := str(instance.name).get_slice("_", 0)
		var count := instance.multimesh.instance_count
		var triangles := 0
		var mesh := instance.multimesh.mesh
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			triangles += ((indices as PackedInt32Array).size() if indices != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		if not forms.has(form):
			forms[form] = [0, 0]
		forms[form][0] += count
		forms[form][1] += count * triangles
	for form: String in forms:
		d.step("trees of the form %s: %d trees, %d triangles" % [form, forms[form][0], forms[form][1]])
