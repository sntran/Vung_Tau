extends RefCounted
# town_pictures (plan 0036). The same twelve streets in each picture
# (data/geo/town_streets.json), from the eyes of a rider (EYE m) on the right
# half of the road, on Low at 09:30. The pictures before and after each step of
# the plan are in docs/playtests/0036/. The test writes the draw calls and the
# triangles of each view, and they stay in the budget of Low. Run 2 has the renderer of
# the web: a shader can be correct on one renderer and wrong on the other.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=09:30 --quality=low --traffic=off
# phase: --world=vung_tau --start=ba_cu --start-time=09:30 --quality=low --traffic=off --renderer=compatibility

const FILE := "res://data/geo/town_streets.json"
const EYE := 1.7
const AHEAD := 24.0
const LIMITS := {"draw_calls": 600, "triangles": 300000}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	var views: Array = JSON.parse_string(FileAccess.get_file_as_string(FILE)).views
	var only := GameState.arg_value("view")
	for view: Dictionary in views:
		if only != "" and not only.split(",").has(str(view.id)):
			continue
		var place := view_of(w, view)
		if not d.expect(not place.is_empty(), "%s: the road %s is there" % [view.id, view.road]):
			continue
		w.prepare_at(place[0], VungTau.ground_detail.mid)
		w.town.prepare_at(place[0], TownField.range_end)
		await d.fly_to(place[0], place[1])
		await d.wait_ground(120.0)
		await d.wait_seconds(2.0)
		await d.wait_frames(8)
		var draw_calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var triangles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		d.expect(draw_calls <= LIMITS.draw_calls, "%s: at most %d draw calls: %d" % [view.id, LIMITS.draw_calls, draw_calls])
		d.expect(triangles <= LIMITS.triangles, "%s: at most %d triangles: %d" % [view.id, LIMITS.triangles, triangles])
		print("town_pictures: %s draw calls %d triangles %d parts %d of %d triangles, %d us, cells %d" % [view.id, draw_calls, triangles,
				w.town.fronts.instances, w.town.fronts.triangles, w.town.fronts.last_us, w.town.fronts._cells.size()])
		await d.screenshot(str(view.id))
		d.expect_not_flat(str(view.id))
	d.fly_end()


## The eye and the target of a view, or [].
static func view_of(w: VungTau, view: Dictionary) -> Array:
	var best := INF
	var at := Vector3.ZERO
	var along := Vector3.ZERO
	var width := 6.0
	var near := Vector2(view.at[0], view.at[1])
	for road: Dictionary in w.data.roads:
		if road.name != view.road:
			continue
		var points: Array = road.points
		for i in range(1, points.size() - 1):
			var far := Vector2(points[i][0], points[i][2]).distance_to(near)
			if far < best:
				best = far
				at = Vector3(points[i][0], points[i][1], points[i][2])
				along = Vector3(points[i + 1][0] - points[i - 1][0], 0.0, points[i + 1][2] - points[i - 1][2]).normalized()
				width = float(road.width)
	if best == INF:
		return []
	along *= float(view.way)
	var right := along.cross(Vector3.UP)
	var eye := at + right * width * 0.25
	eye.y = w.ground_height(eye.x, eye.z) + EYE
	var target := at + along * AHEAD + right * float(view.side) * (width * 0.5 + 3.0)
	target.y = w.ground_height(target.x, target.z) + 3.4
	return [eye, target]
