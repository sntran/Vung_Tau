extends RefCounted
# traffic_budget. PT-94 (plan 0032, R10, D11): the views of PT-90 (along Ba
# Cu from its sidewalk) and of PT-92 (the junction of Lê Lợi and Ba Cu) at
# 17:00 with the houses of the data (--look=data): along Ba Cu on Low (run 1),
# the junction on Low (run 2), along Ba Cu on High (run 3), and the junction on
# High (run 4). One view in each run: in CI a run with two views on High took
# more than 180 s of game time. In each view the run counts FRAMES frames (on
# High at least LEAST_FRAMES) with
# the traffic (when at least IN_VIEW vehicles are in the view), then FRAMES
# frames (on High HIGH_OFF_FRAMES) with the traffic off (Traffic.level "off"). The checks of D11: on Low the traffic
# adds at most ADD_DRAW_CALLS draw calls and ADD_TRIANGLES triangles (the most
# with the traffic, less the median with no traffic), and the view stays in
# the budget of Low (plan 0009); on each preset the traffic takes at most
# MAIN_MS of the main thread in a frame (the mean of Traffic.update_usec over
# the frames).
# sizes: 1280x720
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=low --look=data
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=low --look=data
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=high --look=data
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=high --look=data

const TrafficFlow := preload("res://playtests/traffic_flow.gd")
const TrafficJunction := preload("res://playtests/traffic_junction.gd")
const FRAMES := 120
## On High, the count with the traffic ends after COUNT_S s when it has LEAST_FRAMES frames, and the count with no traffic has
## HIGH_OFF_FRAMES. CI runs 52652144701 and 52667399337 (2026-12-30): with frames of 1.1 to 2.6 s, run 3 went past the time limit of the
## run (300 s).
const LEAST_FRAMES := 60
const COUNT_S := 60.0
const HIGH_OFF_FRAMES := 12
const IN_VIEW := 3
const ADD_DRAW_CALLS := 40
const ADD_TRIANGLES := 40000
const MAIN_MS := 2.0
## The budget of Low (plan 0009, R10, Q10).
const LOW_DRAW_CALLS := 600
const LOW_TRIANGLES := 300000


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	if not d.expect(w.traffic != null, "the world has the traffic (--look=data, data/geo/build/routes.json)"):
		return
	var low := GameState.arg_value("quality") == "low"
	if int(d.phase) % 2 == 0:
		await _junction(d, w, low)
		return
	# The view of PT-90: from the sidewalk of Ba Cu, along the street.
	var route := d.road_route("Ba Cu", Vector3(TrafficFlow.SPOT.x, 0.0, TrafficFlow.SPOT.y), 200.0)
	if not d.expect(PlaytestDriver._length(route) > TrafficFlow.ALONG + 60.0, "Ba Cu has a road near the spot of PT-90"):
		return
	var from := PlaytestDriver.route_distance(route, Vector3(TrafficFlow.SPOT.x, 0.0, TrafficFlow.SPOT.y)) + TrafficFlow.ALONG
	var at := PlaytestDriver.route_point(route, from)
	var along := PlaytestDriver.route_point(route, from + 10.0) - at
	along = Vector3(along.x, 0.0, along.z).normalized()
	var right := Vector3(-along.z, 0.0, along.x)
	var width := GeoData.asphalt_of(w.road_at(at), 20.0)
	var foot := at + right * (width / 2.0 + TrafficFlow.CURB_M)
	await _view(d, w, "along", foot, at + along * 50.0, at + along * 30.0, 30.0, low)


## The view of PT-92: from the corner of the junction.
func _junction(d: PlaytestDriver, w: VungTau, low: bool) -> void:
	var widths: Array = []
	var ways: Array = TrafficJunction.ways_of(w, widths)
	if not d.expect(ways.size() == 4, "the junction of Lê Lợi and Ba Cu has four ways: %d" % ways.size()):
		return
	var corner := TrafficJunction.corner(ways, widths)
	var middle := Vector3(TrafficJunction.JUNCTION.x, w.ground_height(TrafficJunction.JUNCTION.x, TrafficJunction.JUNCTION.y),
			TrafficJunction.JUNCTION.y)
	await _view(d, w, "junction", Vector3(corner.x, 0.0, corner.y), middle, middle, TrafficJunction.NEAR_M, low)


## One view: I stand at "foot" and look at "look"; the vehicles within
## "radius" of "center" are in the view.
func _view(d: PlaytestDriver, w: VungTau, label: String, foot: Vector3, look: Vector3, center: Vector3,
		radius: float, low: bool) -> void:
	w.traffic.level = "town"
	await d.start_at(foot, rad_to_deg(atan2(-(look.x - foot.x), -(look.z - foot.z))))
	w.data_lots.build_all()
	if not await d.wait_until(func() -> bool: return w.traffic.view.built, 30.0, "the models of the traffic"):
		return
	await d.wait_seconds(4.0)
	await d.look_at_point(look + Vector3(0, 1.0, 0), 3.0, 20.0)
	await d.wait_until(func() -> bool:
		var near := 0
		for v: Dictionary in w.traffic.vehicles():
			near += 1 if (v.pos as Vector3).distance_to(center) < radius else 0
		return near >= IN_VIEW, 30.0, "%d vehicles in the view" % IN_VIEW)
	var with := await _count(d, w, FRAMES, FRAMES if low else LEAST_FRAMES)
	await d.screenshot("%s_traffic" % label)
	w.traffic.level = "off"
	await d.wait_frames(10)
	# On High there is no check of the frames with no traffic: a part of them is enough (a slow computer of CI
	# went past TIME_LIMIT in run 3).
	var without := await _count(d, w, FRAMES if low else HIGH_OFF_FRAMES, FRAMES if low else HIGH_OFF_FRAMES)
	await d.screenshot("%s_no_traffic" % label)
	w.traffic.level = "town"
	var added_calls: int = int(with.most_calls) - int(without.median_calls)
	var added_triangles: int = int(with.most_triangles) - int(without.median_triangles)
	d.step("%s (%s): with the traffic (%d vehicles at most) draw calls median %d, most %d; triangles median %d, most %d; with no traffic draw calls median %d, triangles median %d; the traffic adds %d draw calls and %d triangles" % [
			label, GameState.arg_value("quality"), with.vehicles, with.median_calls, with.most_calls, with.median_triangles,
			with.most_triangles, without.median_calls, without.median_triangles, added_calls, added_triangles])
	var parts: Array = (with.parts_ms as Dictionary).keys().map(func(k: String) -> String: return "%s %.2f" % [k, with.parts_ms[k]])
	d.step("%s (%s): the time of the traffic on the main thread in a frame (%d frames, the median frame %.0f ms): mean %.2f ms, median %.2f ms, 95 %% %.2f ms, the longest %.2f ms; the mean of each part: %s" % [
			label, GameState.arg_value("quality"), with.frames, with.frame_median_ms, with.mean_ms, with.median_ms, with.p95_ms, with.longest_ms,
			", ".join(parts)])
	if low:
		d.expect(added_calls <= ADD_DRAW_CALLS, "%s: the traffic adds at most %d draw calls on Low: %d" % [label, ADD_DRAW_CALLS, added_calls])
		d.expect(added_triangles <= ADD_TRIANGLES, "%s: the traffic adds at most %d triangles on Low: %d" % [label, ADD_TRIANGLES, added_triangles])
		d.expect(int(with.most_calls) <= LOW_DRAW_CALLS and int(with.most_triangles) <= LOW_TRIANGLES,
				"%s: the view with the traffic stays in the budget of Low (%d of %d draw calls, %d of %d triangles)" % [
				label, with.most_calls, LOW_DRAW_CALLS, with.most_triangles, LOW_TRIANGLES])
	d.expect(float(with.mean_ms) <= MAIN_MS, "%s: the traffic takes at most %.0f ms of the main thread in a frame: %.2f ms" % [
			label, MAIN_MS, with.mean_ms])
	var file := FileAccess.open(d.out_dir.path_join("budget_%s_%d.json" % [label, d.phase]), FileAccess.WRITE)
	file.store_string(JSON.stringify({"with": with, "without": without}))
	file.close()


## Some frames: the draw calls, the triangles, and the time of the traffic.
func _count(d: PlaytestDriver, w: VungTau, frames: int, least: int) -> Dictionary:
	var calls: Array = []
	var triangles: Array = []
	var times: Array = []
	var parts := {}
	var frame_ms: Array = []
	var last := Time.get_ticks_usec()
	var start := last
	var most_vehicles := 0
	for i in frames:
		await d.wait_frames(1)
		var now := Time.get_ticks_usec()
		frame_ms.append((now - last) / 1000.0)
		last = now
		calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		triangles.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		times.append(w.traffic.update_usec / 1000.0)
		for part: String in w.traffic.cost_usec:
			parts[part] = float(parts.get(part, 0.0)) + w.traffic.cost_usec[part] / 1000.0
		most_vehicles = maxi(most_vehicles, w.traffic.vehicles().size())
		if i + 1 >= least and now - start > COUNT_S * 1000000.0:
			break
	for part: String in parts:
		parts[part] /= times.size()
	frame_ms.sort()
	calls.sort()
	triangles.sort()
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for t: float in times:
		total += t
	return {"median_calls": calls[calls.size() / 2], "most_calls": calls[-1],
			"median_triangles": triangles[triangles.size() / 2], "most_triangles": triangles[-1],
			"mean_ms": total / times.size(), "median_ms": sorted[sorted.size() / 2],
			"p95_ms": sorted[int(sorted.size() * 0.95)], "longest_ms": sorted[-1], "vehicles": most_vehicles,
			"parts_ms": parts, "frames": times.size(), "frame_median_ms": frame_ms[frame_ms.size() / 2]}
