extends RefCounted
# PT-99 town_ride (plan 0036): I ride a scooter through the whole town, in the
# parts of data/geo/town_ride.json: Bãi Trước, Ba Cu, Lê Hồng Phong, Nguyễn An
# Ninh, Bình Giã, Nguyễn Hữu Cảnh, Thùy Vân, Hạ Long, Bãi Trước, and one part
# through six hẻm. This file has the center; town_ride_north and town_ride_south
# have the other parts (the time of one CI job).
# The rider looks at the vehicles ahead as in PT-98, and keeps a distance from a
# vehicle ahead in its lane (_follow_speed()). A bump into a vehicle is in
# the record, and it is not a failure here: PT-91 and PT-98 test that.
# Checks: the scooter comes to the end of each part; no bump into a building or
# another thing on my lane; each EACH_M m at most 600 draw calls and 300 000
# triangles (Low), and at most 1 plain wall in 50 of the walls that face me
# within WALL_M m; the houses take at most 4 ms in a frame. The record has the
# memory at each place. A picture at each PICTURE_M m.
# No step or hole of the ground on a road stops the scooter (step 3 of the plan).
# When there is one, the test puts the rider OVER_M m farther, so the record has
# each step of the part and not only the first one.
# sizes: 1280x720
# phase: --world=vung_tau --start=bai_truoc --start-time=09:30 --quality=low --ride --part=bai_truoc_ba_cu
# phase: --world=vung_tau --start=bai_truoc --start-time=09:30 --quality=low --ride --part=ba_cu_le_hong_phong
# phase: --world=vung_tau --start=bai_truoc --start-time=09:30 --quality=low --ride --part=truong_cong_dinh
# phase: --world=vung_tau --start=bai_truoc --start-time=09:30 --quality=low --ride --part=hem

const TrafficRide := preload("res://playtests/traffic_ride.gd")
const BaiTruocRide := preload("res://playtests/traffic_ride_bai_truoc.gd")
const FILE := "res://data/geo/town_ride.json"
const LIMITS := {"draw_calls": 600, "triangles": 300000}
const RIDE_KMH := 38.0
## In a hẻm: slower, and this far to the right of the middle (m).
const HEM_KMH := 18.0
const HEM_SIDE := 0.4
## The ride goes at this time scale: a part takes less than 2 minutes of real time.
const TIME_SCALE := 2.0
const EACH_M := 100.0
const PICTURE_M := 500.0
## In a hẻm I go at half of the speed, and I wait up to 11 s when I meet a scooter. A part of 500 m took 150 s to 163 s at 2 frames
## in a second, and more than 170 s, the end of ride_along(), in CI (2026-12-26). So a part there is half as long.
const HEM_PICTURE_M := 250.0
## A picture is where the route bends less than this (rad) in this many meters before
## and after it, at most so many meters farther.
const STRAIGHT_RAD := 0.05
const STRAIGHT_M := 12.0
const STRAIGHT_WITHIN_M := 80.0
const WALL_M := 60.0
const PLAIN_OF := 50
## The most time of the houses in a frame (µs). The first frames after a start are
## not in it: the loading screen is on.
const HOUSES_US := 4000
## A vehicle this near at a bump: the bump was into it (m). In a slow frame its body can be
## farther from the place where it shows: then the name of the body tells it (Traffic._set_bodies()).
const VEHICLE_M := 2.6
const VEHICLE_BODY := "Body\\d+/BoxShape3D"
## The body of a person of the town.
const PERSON_BODY := "Body/CapsuleShape3D"
## The rider follows a vehicle that is less than FOLLOW_SIDE m beside its line, from
## FOLLOW_M m. It keeps FOLLOW_GAP m free, and closes the rest in FOLLOW_S s.
const FOLLOW_SIDE := 1.4
## A wide vehicle turns out of my street when the sine of its heading to mine is more than this.
const TURNS := 0.15
const FOLLOW_M := 25.0
## A wide vehicle that stands so long (s) for me lets me go on: I do not wait for it (2026-12-26: a car at a junction and the rider
## waited 90 s for each other).
const WAITS_S := 1.5
const FOLLOW_GAP := 2.5
## With this much free (m) between the two boxes, the rider goes past the vehicle that it passes.
const PASS_FREE := 0.35
## rounded(): a turn of more than ROUND_RAD starts ROUND_M before the corner.
const ROUND_M := 3.5
const ROUND_RAD := 1.0
## In a turn to the right, the round line comes at most so far to the inner side of the corner (m): there is the sidewalk.
const ROUND_IN_M := 0.2
const FOLLOW_S := 1.5
## The run writes the first OFF_LINES frames in which I am more than OFF_M m from my line, and the last OFF_LAST of them.
const OFF_M := 0.9
const OFF_LINES := 8
const OFF_LAST := 14
## Behind a wide vehicle the rider keeps so much more room, to see past it and to go past it.
const WIDE_MORE := 2.5
## The record has each stop of more than STOP_S s, with the vehicles nearer than STOP_NEAR_M m.
const STOP_S := 3.0
const STOP_NEAR_M := 6.0
## The scooter stands this long at a step of the ground (s of game time), and the
## rider goes on this far behind it (m).
const STANDS_S := 1.5
const OVER_M := 8.0
## The types of the roads for vehicles, and the extra weight of a small road.
const TYPES := ["primary", "secondary", "tertiary", "unclassified", "residential", "service", "living_street", "alley"]
const HEM_WEIGHT := 3.0


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	if not d.expect(d.state().riding, "the game starts on the scooter of the start (--ride)"):
		return
	var part := {}
	for one: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(FILE)).parts:
		if one.id == GameState.arg_value("part"):
			part = one
	if not d.expect(not part.is_empty(), "the part is in %s" % FILE):
		return
	var hem := bool(part.get("hem", false))
	var route := route_of(w, part.over, hem)
	var end := minf(PlaytestDriver.route_length(route) - 6.0, float(part.most_m))
	if not d.expect(end > 200.0, "a way of more than 200 m: %.0f m" % end):
		return
	w.town.prepare_at(route[0], TownField.range_end)
	var next := PlaytestDriver.route_point(route, 6.0)
	await d.start_at(route[0], rad_to_deg(atan2(-(next - route[0]).x, -(next - route[0]).z)))
	await d.wait_ground(120.0)
	await d.wait_seconds(1.0)
	var player: Player = d.main().player
	var record := {"places": [], "next": 0.0, "bumps": [], "vehicle_bumps": [], "person_bumps": [], "ground": [], "plain": 0, "walls": 0, "where": [], "most_us": 0,
			"drop_at": Vector3.INF, "stands_from": INF, "over": []}
	var body := RegEx.create_from_string(VEHICLE_BODY)
	var on_bump := func() -> void:
		var near := 0.0 if body.search(player.hit_note) != null else INF
		var me := player.ride_middle()
		if PERSON_BODY in player.hit_note:
			record.person_bumps.append("(%.1f, %.1f): %s" % [me.x, me.z, player.hit_note])
			return
		if w.traffic != null:
			for v: Dictionary in w.traffic.vehicles():
				near = minf(near, Vector2(v.pos.x - me.x, v.pos.z - me.z).length())
		# A step or a hole of the ground stops the scooter too.
		# The wall of a house is in TownSolid: that is a bump into a building.
		var ground := ("a drop ahead" in player.hit_note or "(the ground)" in player.hit_note) and not "TownSolid" in player.hit_note
		# At a vehicle, the ground stops the scooter with the body of the vehicle: the rider waits, and goes on.
		if ground and near >= VEHICLE_M:
			record.drop_at = me
		(record.vehicle_bumps if near < VEHICLE_M else record.ground if ground else record.bumps).append("(%.1f, %.1f): %s" % [me.x, me.z, player.hit_note])
	player.bumped.connect(on_bump)
	var watch := func() -> void:
		_watch_the_lane(w, player, route, record)
		_watch_the_time(w, player, route, record)
		record.most_us = maxi(record.most_us, houses_us(w.town.fronts, player.get_viewport().get_camera_3d()))
		if PlaytestDriver.route_distance(route, player.ride_middle()) >= record.next:
			record.next += EACH_M
			_measure(w, player, record)
	var rider: Object = load("res://scripts/playtest_rider.gd").new(w, player, route, HEM_KMH if hem else RIDE_KMH)
	record.rider = rider
	d.set_time_scale(TIME_SCALE)
	var at := 0.0
	var ok := true
	while ok and at < end - 1.0:
		at = straight_at(route, minf(at + (HEM_PICTURE_M if hem else PICTURE_M), end), end)
		var shot := "%s_%04d" % [part.id, roundi(at)]
		var kmh := HEM_KMH if hem else RIDE_KMH
		var stands := func() -> bool: return _stands_at_a_step(player, record)
		d.ride_goes_on = at < end
		ok = await d.ride_along(route, at, kmh, watch, at >= end, 170.0, stands, shot, false, rider.speed, rider.aside)
		var here := PlaytestDriver.route_distance(route, player.ride_middle())
		if ok and here < at - 1.0:
			await d.end_ride()
			# The scooter stands at a step of the ground: the rider goes on behind it.
			record.over.append("%s at %.0f m" % [player.ride_middle(), here])
			var behind := minf(here + OVER_M, end - 1.0)
			var goes_to := PlaytestDriver.route_point(route, behind + 6.0) - PlaytestDriver.route_point(route, behind)
			await d.start_at(PlaytestDriver.route_point(route, behind), rad_to_deg(atan2(-goes_to.x, -goes_to.z)))
			at = behind
			record.stands_from = INF
		elif ok:
			d.expect_not_flat(shot)
	d.ride_goes_on = false
	await d.end_ride()
	d.set_time_scale(1.0)
	player.bumped.disconnect(on_bump)
	if not d.expect(ok, "%s: I ride %.0f m, to the end" % [part.id, end]):
		d.step("near me at (%.1f, %.1f): %s; %s" % [player.ride_middle().x, player.ride_middle().z, rider.near_me(), rider.why])
		for line in rider.trace:
			d.step("  " + line)
	d.expect(record.bumps.is_empty(), "%s: no bump into a building or another thing on my lane: %s" % [part.id, record.bumps])
	# Plan 0038, audit 1 (D-0038-06). A touch of a vehicle stays a number in the record for now.
	d.expect(record.person_bumps.is_empty(), "%s: I touch no person: %s" % [part.id, record.person_bumps])
	d.expect(record.ground.is_empty() and record.over.is_empty(), "%s: no step and no hole of the ground: %s %s" % [part.id, record.ground, record.over])
	for place: Dictionary in record.places:
		d.expect(place.draw_calls <= LIMITS.draw_calls, "%s at (%.0f, %.0f): at most %d draw calls: %d" % [part.id, place.x, place.z, LIMITS.draw_calls, place.draw_calls])
		d.expect(place.triangles <= LIMITS.triangles, "%s at (%.0f, %.0f): at most %d triangles: %d" % [part.id, place.x, place.z, LIMITS.triangles, place.triangles])
	d.expect(record.plain * PLAIN_OF <= record.walls, "%s: at most 1 plain wall in %d within %.0f m: %d of %d, for example %s" % [
			part.id, PLAIN_OF, WALL_M, record.plain, record.walls, record.where.slice(0, 5)])
	d.expect(record.most_us <= HOUSES_US, "%s: the houses take at most %.1f ms in a frame: %.2f ms" % [part.id, HOUSES_US / 1000.0, record.most_us / 1000.0])
	_print(part.id, record, end)


## How far I am from my line, and what is near me then (the first OFF_LINES frames with more than OFF_M, and the last OFF_LAST).
static func _watch_the_lane(w: VungTau, player: Player, route: PackedVector3Array, record: Dictionary) -> void:
	var me := player.ride_middle()
	var on := PlaytestDriver.route_point(route, PlaytestDriver.route_distance(route, me))
	var off := Vector2(me.x - on.x, me.z - on.z).length()
	record.off = maxf(float(record.get("off", 0.0)), off)
	if off < OFF_M:
		return
	var near := ""
	var least := INF
	if w.traffic != null:
		for v: Dictionary in w.traffic.vehicles():
			var gap := me.distance_to(v.pos)
			if gap < least:
				least = gap
				near = "%s at (%.1f, %.1f), %.1f m/s" % [v.kind, v.pos.x, v.pos.z, (v.vel as Vector2).length()]
	var rider: Object = record.get("rider")
	var text := "%.2f m at (%.1f, %.1f), %.0f km/h, a frame of %d ms; %.1f m from %s%s" % [
			off, me.x, me.z, player.ride_speed_kmh(), roundi(player.get_process_delta_time() * 1000.0), least, near,
			"; I want to be %.1f m to the left, past %d" % [rider.out, rider._id] if rider != null and (rider.out > 0.05 or rider._id >= 0) else ""]
	var first: Array = record.get("off_at", [])
	if first.size() < OFF_LINES:
		record.off_at = first + [text]
		return
	var last: Array = record.get("off_last", [])
	last.append(text)
	record.off_last = last.slice(-OFF_LAST)


## The time of the ride (s of the game), and each stop of more than STOP_S: where, how long, and the vehicles near me then.
static func _watch_the_time(w: VungTau, player: Player, route: PackedVector3Array, record: Dictionary) -> void:
	var delta := player.get_process_delta_time()
	record.time = float(record.get("time", 0.0)) + delta
	if player.ride_speed_kmh() > 3.0:
		record.stop = 0.0
		return
	record.stop = float(record.get("stop", 0.0)) + delta
	if record.stop < STOP_S:
		return
	var me := player.ride_middle()
	var near: Array[String] = []
	if w.traffic != null:
		for v: Dictionary in w.traffic.vehicles():
			if me.distance_to(v.pos) < STOP_NEAR_M:
				near.append("%s at (%.1f, %.1f) %.1f m/s" % [v.kind, v.pos.x, v.pos.z, (v.vel as Vector2).length()])
	var stops: Array = record.get_or_add("stops", [])
	if record.stop - delta < STOP_S:
		stops.append("")
	stops[-1] = "%.1f s at %.0f m (%.1f, %.1f), %s" % [record.stop, PlaytestDriver.route_distance(route, me), me.x, me.z, near]


## The most speed (m/s) behind the vehicles ahead that go my way in my lane. At 38 km/h I
## am faster than the traffic: with no distance, I came up to them and into them. Plan 0037, R15: a truck is longer
## than a scooter, and I also stop behind a wide vehicle that waits.
static func _follow_speed(w: VungTau, player: Player, passes := -1) -> float:
	var me := player.ride_middle()
	var forward := Vector2(player.ride.forward().x, player.ride.forward().z).normalized()
	# In a longer frame a vehicle goes on for MOST_STEP_S only: it is slower than its speed.
	var part := minf(Traffic.MOST_STEP_S / maxf(player.get_process_delta_time(), 0.001), 1.0)
	var most := INF
	for v: Dictionary in w.traffic.vehicles():
		var rel := Vector2(v.pos.x - me.x, v.pos.z - me.z)
		var ahead := rel.dot(forward)
		var speed := (v.vel as Vector2).dot(forward) * part
		# A taxi at the curb stands beside my line, with half its width in my way (PT-91, 2026-12-26: 1.4 m to the right).
		var side: float = maxf(FOLLOW_SIDE, v.size.x / 2.0 + Player.RIDE_RADIUS + 0.3) if v.wide else FOLLOW_SIDE
		var longer: float = (v.size.z - Traffic.BODY_SIZE.z) / 2.0 if v.wide else 0.0
		var turned := absf((v.heading as Vector2).cross(forward))
		if v.wide and turned > TURNS and not waits_for_me(w, v.id):
			# It turns out of my street: its rear part is in my way for as long as its box is.
			var c := sqrt(1.0 - minf(turned * turned, 1.0))
			side = maxf(side, (v.size.x * c + v.size.z * turned) / 2.0 + Player.RIDE_RADIUS + 0.3)
			longer = (v.size.z * c + v.size.x * turned - Traffic.BODY_SIZE.z) / 2.0
		if v.wide and (v.heading as Vector2).dot(forward) < -0.5:
			# It comes toward me: BaiTruocRide._before_a_box() tells if there is room beside it (2026-12-27: I stood 140 s before a cart in
			# a hẻm).
			continue
		if ahead <= 0.0 or ahead > FOLLOW_M or absf(rel.cross(forward)) > side or (speed < 0.5 and not v.wide) or speed < -0.5:
			continue
		var gap := ahead - longer - Player.RIDE_LENGTH
		if v.id == passes:
			if absf(rel.cross(forward)) > v.size.x / 2.0 + Player.RIDE_RADIUS + PASS_FREE:
				# Its line past a bicycle is 1.28 m to the side, less than FOLLOW_SIDE: it stayed beside the back of a bicycle for 40 s
				# (PT-98, 2026-12-27, days 11 and 38 of the traffic).
				continue
			# The rider goes past it: as fast as it and a little faster, until the rider is beside it.
			# In the last metres it comes nearer slowly (PT-106, 2026-12-27: a cyclo went out around a parked car, and I touched it by 0.03 m).
			most = minf(most, maxf(speed, 0.0) + clampf((gap - 0.8) / 0.8, 0.0, 2.0))
			continue
		most = minf(most, maxf(speed + (gap - FOLLOW_GAP - (WIDE_MORE if v.wide else 0.0)) / FOLLOW_S, 0.0))
	return most


## True for a wide vehicle that stands and waits for me.
static func waits_for_me(w: VungTau, id: int) -> bool:
	var one: WideVehicle = w.traffic.wide_of(id)
	return one != null and one.blocker == WideVehicle.ME and one.stands > WAITS_S


## True when the scooter stands for STANDS_S at a step or a hole of the ground.
static func _stands_at_a_step(player: Player, record: Dictionary) -> bool:
	var now: float = Playtest.frame_s
	if player.ride_speed_kmh() > 3.0 or player.ride_middle().distance_to(record.drop_at) > 2.0:
		record.stands_from = INF
	elif record.stands_from == INF:
		record.stands_from = now
	return now - record.stands_from > STANDS_S


## The time (µs) of the houses in this frame. A time over the budget counts only when the same
## work takes it three times: another program can stop the game in the middle of the work.
static func houses_us(fronts: TownFronts, camera: Camera3D) -> int:
	var us := fronts.last_us
	for i in 2:
		if us <= HOUSES_US:
			break
		us = mini(us, fronts.again(camera))
	# One frame counts one time.
	fronts.last_us = 0
	return us


## The numbers of one place of the ride.
static func _measure(w: VungTau, player: Player, record: Dictionary) -> void:
	var me := player.ride_middle()
	var walls := w.town.walls_that_face(Vector2(me.x, me.z), WALL_M)
	record.plain += walls.plain
	record.walls += walls.fronts + walls.sides
	record.where.append_array(walls.where)
	record.places.append({"x": me.x, "z": me.z, "time": record.get("time", 0.0),
			"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			"heap_mb": OS.get_static_memory_usage() / 1048576.0,
			"video_mb": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
			"parts": w.town.fronts.instances, "chunks": w.town.made_chunks(), "walls": walls})


static func _print(id: String, record: Dictionary, end: float) -> void:
	var most := {"draw_calls": 0, "triangles": 0, "heap_mb": 0.0, "video_mb": 0.0}
	for place: Dictionary in record.places:
		for name: String in most:
			most[name] = maxf(most[name], place[name])
		print("town_ride: %s (%.0f, %.0f) at %.0f s draw calls %d triangles %d heap %.0f MB video %.0f MB parts %d chunks %d walls %d plain %d" % [
				id, place.x, place.z, place.time, place.draw_calls, place.triangles, place.heap_mb, place.video_mb, place.parts, place.chunks,
				place.walls.fronts + place.walls.sides, place.walls.plain])
	print("town_ride: %s %.0f m: most draw calls %d, triangles %d, heap %.0f MB, video %.0f MB; plain walls %d of %d; the houses at most %.2f ms in a frame; bumps into vehicles %d %s; into people %d %s; steps of the ground %d %s, over %d %s; at most %.2f m from my line %s; %.0f s, stops %s" % [
			id, end, most.draw_calls, most.triangles, most.heap_mb, most.video_mb, record.plain, record.walls, record.most_us / 1000.0,
			record.vehicle_bumps.size(), record.vehicle_bumps, record.person_bumps.size(), record.person_bumps, record.ground.size(), record.ground, record.over.size(), record.over,
			float(record.get("off", 0.0)), record.get("off_at", []) + record.get("off_last", []), float(record.get("time", 0.0)), record.get("stops", [])])


## The way of a part on the right side of the roads: the shortest way on the roads
## for vehicles over the points, or with "hem" only on the hẻm.
## The first place from here on where the route is straight, for a picture: the thumb
## holds the stick while the driver makes it, and in a turn the scooter goes on into the house.
static func straight_at(route: PackedVector3Array, from: float, end: float) -> float:
	var at := from
	while at < end and at < from + STRAIGHT_WITHIN_M:
		var before := PlaytestDriver.route_point(route, at) - PlaytestDriver.route_point(route, maxf(at - STRAIGHT_M, 0.0))
		var after := PlaytestDriver.route_point(route, minf(at + STRAIGHT_M, end)) - PlaytestDriver.route_point(route, at)
		if before.length() < 0.5 or after.length() < 0.5 or before.angle_to(after) < STRAIGHT_RAD:
			return at
		at += 2.0
	return minf(at, end)


static func route_of(w: VungTau, over: Array, hem: bool) -> PackedVector3Array:
	var graph := AStar3D.new()
	var ids := {}
	var sides := {}
	for road: Dictionary in w.data.roads:
		if not TYPES.has(road.type) or (hem and not road.hem):
			continue
		var points: Array = road.points
		var before := -1
		for p: Array in points:
			var key := Vector2i(roundi(p[0] * 10.0), roundi(p[2] * 10.0))
			if not ids.has(key):
				ids[key] = ids.size()
				graph.add_point(ids[key], Vector3(p[0], p[1], p[2]), HEM_WEIGHT if road.hem else 1.0)
			var id: int = ids[key]
			if before >= 0 and before != id:
				graph.connect_points(before, id, not road.oneway)
				sides[Vector2i(before, id)] = _curb(road, "right") / 2.0
				sides[Vector2i(id, before)] = _curb(road, "left") / 2.0
			before = id
	var way := PackedInt64Array()
	for i in range(1, over.size()):
		var some := graph.get_id_path(_nearest_of(w, ids, over[i - 1]), _nearest_of(w, ids, over[i]))
		way.append_array(some if way.is_empty() else some.slice(1))
	# To the right side: at each point, along the middle direction of the two roads. Before a
	# narrow road I go to its lane already: a turn does not go over the corner of the sidewalk.
	var lane := PackedFloat32Array()
	for i in way.size():
		lane.append(sides.get(Vector2i(way[maxi(i - 1, 0)], way[maxi(i, 1)]), 0.0))
	var out := PackedVector3Array()
	for i in way.size():
		var from := graph.get_point_position(way[maxi(i - 1, 0)])
		var to := graph.get_point_position(way[mini(i + 1, way.size() - 1)])
		var side := lane[i]
		for k in range(maxi(i - 2, 0), mini(i + 3, way.size())):
			side = minf(side, lane[k])
		var along := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
		out.append(graph.get_point_position(way[i]) + along.cross(Vector3.UP) * (HEM_SIDE if hem else side))
	return out if hem else rounded(out)


## The route with round corners: a scooter starts a sharp turn ROUND_M before the corner. PT-99, CI run 52175097300 (2026-12-27): in a
## turn of 100 degrees the rider started at the corner, came 2 m into the other half of the road, and stood before a scooter there.
static func rounded(route: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var length := PlaytestDriver.route_length(route)
	var here := 0.0
	var after := 0.0
	for i in route.size():
		if i > 0:
			here += Vector2(route[i].x - route[i - 1].x, route[i].z - route[i - 1].z).length()
		if here < after:
			continue
		if here > ROUND_M and here < length - ROUND_M:
			var a := PlaytestDriver.route_point(route, here - ROUND_M)
			var b := PlaytestDriver.route_point(route, here + ROUND_M)
			var turn := Vector2(route[i].x - a.x, route[i].z - a.z).angle_to(Vector2(b.x - route[i].x, b.z - route[i].z))
			if absf(turn) > ROUND_RAD:
				var middle := route[i]
				# To the right, the corner of the sidewalk is there. PT-99, CI run 52667404701 (2026-12-30): the round line came 0.9 m to it,
				# and the scooter rode over the tip of the sidewalk at Đội Cấn.
				var cut := (a + b) / 2.0 - middle
				if turn > 0.0 and cut.length() > ROUND_IN_M * 2.0:
					middle -= cut - cut.normalized() * ROUND_IN_M * 2.0
				while not out.is_empty() and Vector2(out[-1].x - route[i].x, out[-1].z - route[i].z).length() < ROUND_M:
					out.remove_at(out.size() - 1)
				for k in 5:
					out.append(a.lerp(middle, k / 4.0).lerp(middle.lerp(b, k / 4.0), k / 4.0))
				after = here + ROUND_M
				continue
		out.append(route[i])
	return out


## From the line of a road to the curb on one side of the way (m), as
## curb() of tools/city/road_shapes.py.
static func _curb(road: Dictionary, side: String) -> float:
	var has_walk: bool = float(road.width) >= RoadBuilder.MIN_SIDEWALK_ROAD and str(road.sidewalk) in ["both", side]
	return float(road.width) / 2.0 - (RoadBuilder.SIDEWALK_WIDTH if has_walk else 0.0)


static func _nearest_of(w: VungTau, ids: Dictionary, point: Array) -> int:
	var best := INF
	var id := -1
	for road: Dictionary in w.data.roads:
		if road.name != point[0]:
			continue
		for p: Array in road.points:
			var far := Vector2(p[0] - float(point[1]), p[2] - float(point[2])).length_squared()
			var key := Vector2i(roundi(p[0] * 10.0), roundi(p[2] * 10.0))
			if far < best and ids.has(key):
				best = far
				id = ids[key]
	return id
