extends RefCounted
# traffic_flow. PT-90 (plan 0032, R7): I stand on the sidewalk of Ba Cu for
# WATCH_S seconds, at 17:00 (run 1) and at 03:00 (run 2), with the houses of
# the data (--look=data). The run counts over the time, each SAMPLE_S
# seconds: the vehicles that pass me, the positions on the right half of the
# road, the pairs of vehicles nearer than 0.5 m, the positions on a sidewalk
# (off each road), in a house (a lot of the data), or in a parked row, the
# riders of the vehicles in the view, and the speed of each vehicle when it
# passes me. Run 1: at least BUSY_LEAST vehicles pass; run 2: at most
# NIGHT_MOST. The screenshots: along the street, the junction of Lê Lợi and
# Ba Cu, and a vehicle at 5 m. Run 3 (17:00): the junction and the switch of
# R11. They were in run 1, and in CI run 1 took about 290 s of the 300 s of a
# run (CI run 48931179806, attempt 2: more than 300 s).
# sizes: 1280x720
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=low --look=data
# phase: --world=vung_tau --start=le_loi --start-time=03:00 --quality=low --look=data
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=low --look=data

## A point near Ba Cu (as old_center_streets), and the distance from it along the street.
const SPOT := Vector2(280, -672)
const ALONG := 40.0
## The junction of Lê Lợi and Ba Cu: the start of Ba Cu from this point.
const JUNCTION := Vector2(23, -503)
## R11: the time after each tap of the switch (s).
const SWITCH_S := 5.0
const WATCH_S := 60.0
const SAMPLE_S := 0.25
const BUSY_LEAST := 20
const NIGHT_MOST := 3
const RIGHT_PART := 0.9
const NEAR_M := 0.5
const NEAR_S := 1.0
const SPEED_KMH := Vector2(10.0, 45.0)
## I stand on the sidewalk this far from the edge of the road (m).
const CURB_M := 0.8
const AHEAD_LEAST := 3
## A trunk nearer than this to the line from my eye to a vehicle hides it (m).
const TRUNK_M := 0.8
## A vehicle nearer than this to a parked scooter is in the row (m).
const PARKED_M := 0.7

## The time scale for the picture of a vehicle at 5 m, and the most that a
## vehicle near 5 m of my eye moves in a frame (m) (_vehicle_at_5_m()): the
## margin of the check (3.5 m to 6.5 m) around the band where the step finds
## the vehicle (4 m to 6 m).
const SLOW := 0.001
## The frames after the time holds before the step looks again for the
## vehicle at 5 m (_vehicle_at_5_m()): the step of the traffic in the thread
## lands in the next frame.
const HOLD_FRAMES := 2
const STEP_M := 0.5


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	if not d.expect(w.traffic != null, "the world has the traffic (--look=data, data/geo/build/routes.json)"):
		return
	var night := GameState.minutes < 6 * 60
	var route := d.road_route("Ba Cu", Vector3(SPOT.x, 0.0, SPOT.y), 200.0)
	if not d.expect(PlaytestDriver._length(route) > ALONG + 20.0, "Ba Cu has a road near the spot"):
		return
	var from := PlaytestDriver.route_distance(route, Vector3(SPOT.x, 0.0, SPOT.y)) + ALONG
	var at := PlaytestDriver.route_point(route, from)
	var along := PlaytestDriver.route_point(route, from + 10.0) - at
	along.y = 0.0
	along = along.normalized()
	var right := Vector3(-along.z, 0.0, along.x)
	var width := float(w.road_at(at).get("width", 20.0))
	var foot := at + right * (width / 2.0 + CURB_M)
	await d.start_at(foot, rad_to_deg(atan2(-along.x, -along.z)))
	w.data_lots.build_near(foot.x, foot.z)
	if not await d.wait_until(func() -> bool: return w.traffic.view.built, 30.0, "the models of the traffic"):
		return
	await d.wait_seconds(3.0)
	d.step("the traffic at %s: %d vehicles (the target %.1f, the most %d); I count at (%.0f, %.0f), the road %.0f m wide" % [
			GameClock.format_time(GameState.minutes), w.traffic.vehicles().size(), w.traffic.target(foot), w.traffic.most(),
			at.x, at.z, width])
	if d.phase == 3:
		await _junction(d, w)
		await _switch(d, w)
		return
	var counts := await _watch(d, w, at, along, right, width)
	_check(d, counts, night)
	await _along(d, w, at, along, right, width, night)
	await _vehicle_at_5_m(d, w, night)
	if night:
		await _junction(d, w)


## Counts each SAMPLE_S seconds for WATCH_S seconds of the clock. (A wait
## of SAMPLE_S ends at the frame after it: at 5 frames each second, 240
## waits of 0.25 s were 87 s.)
func _watch(d: PlaytestDriver, w: VungTau, at: Vector3, along: Vector3, right: Vector3, width: float) -> Dictionary:
	var parked := _parked_points(w, at, 400.0)
	var c := {"positions": 0, "right": 0, "sidewalk": 0, "house": 0, "parked": 0, "longest_near": 0.0,
			"no_rider": 0, "samples": 0, "passed": {}, "most": 0, "where": []}
	var last_along := {}
	var near_since := {}
	c["frames_from"] = Engine.get_process_frames()
	c["ms_from"] = Time.get_ticks_msec()
	c["id_from"] = w.traffic._next_id
	c["along"] = 0
	c["names"] = {}
	c["near60"] = 0
	var last := Time.get_ticks_msec()
	while Time.get_ticks_msec() - int(c.ms_from) < int(WATCH_S * 1000.0 / Engine.time_scale):
		await d.wait_seconds(SAMPLE_S)
		var dt := (Time.get_ticks_msec() - last) / 1000.0 * Engine.time_scale
		last = Time.get_ticks_msec()
		var cars: Array = w.traffic.vehicles()
		c.samples += 1
		for v0: Dictionary in cars:
			if str(v0.name) == "Ba Cu" and ((v0.pos as Vector3) - at).length() < 60.0:
				c.near60 += 1
		c.most = maxi(c.most, cars.size())
		var view_counts: Dictionary = w.traffic.view.counts()
		if view_counts.rider_meshes != view_counts.meshes or view_counts.rider_cards != view_counts.cards:
			c.no_rider += 1
		var now_near := {}
		for i in cars.size():
			var v: Dictionary = cars[i]
			var pos: Vector3 = v.pos
			c.positions += 1
			if absf(float(v.side)) <= float(v.half):
				c.right += 1
			var off_road := not _on_road(w.data, pos.x, pos.z)
			var in_lot := w.data_lots.lot_at(pos.x, pos.z) >= 0
			var in_row := _near_any(parked, Vector2(pos.x, pos.z), PARKED_M)
			if off_road or in_lot or in_row:
				c.sidewalk += 1 if off_road else 0
				c.house += 1 if in_lot else 0
				c.parked += 1 if in_row else 0
				if c.where.size() < 8:
					c.where.append("%s (%.0f, %.0f) on %s" % ["off the road" if off_road else ("in a lot" if in_lot else "in a parked row"),
							pos.x, pos.z, v.name])
			for j in range(i + 1, cars.size()):
				var b: Vector3 = cars[j].pos
				if Vector2(pos.x, pos.z).distance_to(Vector2(b.x, b.z)) < NEAR_M:
					var key := "%d-%d" % [v.id, cars[j].id]
					now_near[key] = float(near_since.get(key, 0.0)) + dt
					c.longest_near = maxf(c.longest_near, now_near[key])
			# A vehicle passes me when it crosses the line across the street at my place.
			var rel := pos - at
			var a := rel.dot(along)
			if absf(rel.dot(right)) < width / 2.0 + 1.0 and absf(a) < 15.0:
				if last_along.has(v.id) and signf(last_along[v.id]) != signf(a) and not c.passed.has(v.id):
					c.passed[v.id] = (v.vel as Vector2).length() * 3.6
					c.along += 1 if a > 0.0 else 0
					c.names[str(v.name)] = int(c.names.get(str(v.name), 0)) + 1
				last_along[v.id] = a
		near_since = now_near
	c["frames"] = Engine.get_process_frames() - int(c.frames_from)
	c["came"] = w.traffic._next_id - int(c.id_from)
	c["reach"] = w.traffic.reach()
	return c


func _check(d: PlaytestDriver, c: Dictionary, night: bool) -> void:
	var speeds: Array = c.passed.values()
	speeds.sort()
	d.step("in %.0f s (%d frames): %d vehicles passed me (%d along, %d back, the streets %s; speeds %s km/h), at most %d vehicles at one time, %d positions; %d vehicles came; on Ba Cu within 60 m %.1f vehicles on average; the reach %.0f m" % [
			WATCH_S, c.frames, c.passed.size(), c.along, c.passed.size() - int(c.along), c.names,
			", ".join(speeds.map(func(s: float) -> String: return "%.0f" % s)), c.most, c.positions, c.came,
			float(c.near60) / maxf(c.samples, 1), c.reach])
	if night:
		d.expect(c.passed.size() <= NIGHT_MOST, "at 03:00 at most %d vehicles pass me: %d" % [NIGHT_MOST, c.passed.size()])
	else:
		d.expect(c.passed.size() >= BUSY_LEAST, "at 17:00 at least %d vehicles pass me: %d" % [BUSY_LEAST, c.passed.size()])
	d.step("the right half %d of %d positions; the longest pair nearer than %.1f m %.2f s; off the road %d, in a lot %d, in a parked row %d; samples with a vehicle with no rider %d of %d" % [
			c.right, c.positions, NEAR_M, c.longest_near, c.sidewalk, c.house, c.parked, c.no_rider, c.samples])
	if c.positions > 0:
		var part: float = float(c.right) / c.positions
		d.expect(part >= RIGHT_PART, "%.1f %% of the vehicle positions are on the right half of the road (at least %.0f %%)" % [
				part * 100.0, RIGHT_PART * 100.0])
	d.expect(c.longest_near <= NEAR_S, "no two vehicles are nearer than %.1f m for more than %.0f s: the longest %.2f s" % [
			NEAR_M, NEAR_S, c.longest_near])
	d.expect(c.sidewalk + c.house + c.parked == 0, "no vehicle is on a sidewalk (%d), in a house (%d), or in a parked row (%d)%s" % [
			c.sidewalk, c.house, c.parked, (": " + "; ".join(c.where)) if not c.where.is_empty() else ""])
	d.expect(c.no_rider == 0, "each vehicle in the view has a rider (%d of %d samples with one without)" % [c.no_rider, c.samples])
	var slow := speeds.filter(func(s: float) -> bool: return s < SPEED_KMH.x or s > SPEED_KMH.y)
	d.expect(slow.is_empty(), "the speeds are %.0f to %.0f km/h: %d of %d out" % [SPEED_KMH.x, SPEED_KMH.y, slow.size(), speeds.size()])


## The screenshot along the street, when at least AHEAD_LEAST vehicles are
## on Ba Cu within 60 m ahead of me (at 17:00; at 03:00 at once).
func _along(d: PlaytestDriver, w: VungTau, at: Vector3, along: Vector3, right: Vector3, width: float, night: bool) -> void:
	await d.look_at_point(at + along * 50.0 + Vector3(0, 1.0, 0), 3.0, 20.0)
	if not night:
		await d.wait_until(func() -> bool:
			var ahead := 0
			for v: Dictionary in w.traffic.vehicles():
				var rel := (v.pos as Vector3) - at
				var a := rel.dot(along)
				ahead += 1 if a > 5.0 and a < 60.0 and absf(rel.dot(right)) < width / 2.0 else 0
			return ahead >= AHEAD_LEAST, 60.0, "%d vehicles ahead on Ba Cu" % AHEAD_LEAST)
	await d.screenshot("along")
	d.expect_not_flat("along the street")


## The screenshot of a vehicle at 5 m: the first vehicle that comes to 5 m
## of my eye (it can take some seconds). The camera turns in two frames and
## the screenshot takes two more, and in CI a frame is about 1 s: a vehicle
## goes about 10 m in a frame. Thus the step looks for the vehicle after the
## traffic moved in a frame and before the frame is drawn (frame_pre_draw),
## and then the time goes SLOW times as fast (it holds). While a vehicle is
## near 5 m of my eye (it comes toward me or goes away), the time goes slower,
## so that the vehicle moves at most STEP_M in a frame and does not jump over
## the band of 4 m to 6 m. The step of the traffic that started before the
## time holds (in the thread of the simulation) moves the vehicle one more
## time: at most STEP_M, the margin of the check (2026-12-10: a vehicle that
## went away from me was found under 6 m and was at 6.7 m in the picture; the
## time went slower only for a vehicle that came toward me). The
## time scale changes only at frame_pre_draw, after the _process() of the
## frame: the delta of a frame has the scale of the start of the frame, and
## the limit of the time of the scenario divides the delta by the scale of
## now. A scale of 0 gives a delta of 0, and some nodes divide by it.
func _vehicle_at_5_m(d: PlaytestDriver, w: VungTau, night: bool) -> void:
	var found := [{}]
	var eye: Vector3 = d.main().player.eye_position()
	var trunks := PackedVector2Array()
	for entry: Array in w.trees.all_trees_near(eye, 8.0):
		trunks.append(Vector2((entry[0] as Vector3).x, (entry[0] as Vector3).z))
	var near := func() -> bool:
		for v: Dictionary in w.traffic.vehicles():
			var pos: Vector3 = v.pos
			var gap := Vector2(pos.x, pos.z).distance_to(Vector2(eye.x, eye.z))
			if gap > 4.0 and gap < 6.0 and _seen(w, eye, pos + Vector3(0, 0.9, 0), trunks):
				found[0] = v
				return true
		return false
	# The time scale for the next frame (real_s: the real time of a frame).
	var slower := func(real_s: float) -> float:
		var scale := 1.0
		for v: Dictionary in w.traffic.vehicles():
			var rel := Vector2((v.pos as Vector3).x - eye.x, (v.pos as Vector3).z - eye.z)
			var vel: Vector2 = v.vel
			var speed := vel.length()
			if speed < 0.5 or rel.length() > 6.0 + 1.5 * speed * real_s + STEP_M:
				continue
			var dir := vel / speed
			if absf(rel.cross(dir)) < 6.0:
				scale = minf(scale, STEP_M / (speed * real_s))
		return clampf(scale, 0.02, 1.0)
	# At 03:00 a vehicle at 5 m is not sure: no failure.
	var wait_s := 5.0 if night else 60.0
	var end := Time.get_ticks_msec() + int(wait_s * 1000.0)
	var held := false
	while Time.get_ticks_msec() < end:
		await RenderingServer.frame_pre_draw
		if near.call():
			d.set_time_scale(SLOW)
			# The step of the traffic that started before the time holds (in
			# the thread of the simulation) moves the vehicles one more time,
			# with the scale of the frame before the hold. When that frame
			# took longer than the frame before it, a vehicle moves more than
			# STEP_M (CI run 48724424873, attempt 2: vehicle 118 was under 6 m
			# when the step found it, and at 7.0 m in the picture). Thus the
			# step looks again when that step has landed and the time holds.
			for k in HOLD_FRAMES:
				await RenderingServer.frame_pre_draw
			if near.call():
				held = true
				break
		var real_s := maxf(d.main().get_process_delta_time() / maxf(Engine.time_scale, SLOW), 0.01)
		d.set_time_scale(slower.call(real_s))
	if not held:
		await RenderingServer.frame_pre_draw
		d.set_time_scale(1.0)
		if night:
			d.step("at 03:00 no vehicle came to 5 m of me in %.0f s" % wait_s)
		else:
			d.expect(false, "a vehicle comes to 5 m of me in %.0f s" % wait_s)
		return
	var pos: Vector3 = found[0].pos
	var id: int = found[0].id
	await d.fly_to(eye, pos + Vector3(0, 0.9, 0))
	await d.screenshot("vehicle_5m")
	var gap := INF
	for v: Dictionary in w.traffic.vehicles():
		if v.id == id:
			gap = Vector2((v.pos as Vector3).x, (v.pos as Vector3).z).distance_to(Vector2(eye.x, eye.z))
	await RenderingServer.frame_pre_draw
	d.set_time_scale(1.0)
	d.step("the picture of vehicle %d at %.1f m from my eye" % [id, gap])
	d.expect(gap > 3.5 and gap < 6.5, "the picture shows vehicle %d at %.1f m from my eye (4 to 6 m when I found it)" % [id, gap])
	d.fly_end()


## True when nothing is between the eye and the point: no trunk of a tree
## (trunks: their ground points) within TRUNK_M of the line, and the first
## solid body on the way (a pole, a wall) is a vehicle (its body within 30
## m), or none.
static func _seen(w: VungTau, eye: Vector3, point: Vector3, trunks: PackedVector2Array) -> bool:
	var a := Vector2(eye.x, eye.z)
	var b := Vector2(point.x, point.z)
	for t in trunks:
		if t.distance_to(Geometry2D.get_closest_point_to_segment(t, a, b)) < TRUNK_M:
			return false
	var query := PhysicsRayQueryParameters3D.create(eye, point, Layers.SOLID | Layers.MOVING)
	var hit := w.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var body := hit.collider as CollisionObject3D
	return body != null and body.collision_layer & Layers.MOVING != 0


## The screenshot of the junction of Lê Lợi and Ba Cu, from the sidewalk of Ba Cu.
func _junction(d: PlaytestDriver, w: VungTau) -> void:
	var route := d.road_route("Ba Cu", Vector3(JUNCTION.x, 0.0, JUNCTION.y), 60.0)
	if not d.expect(route.size() >= 2, "Ba Cu starts at Lê Lợi"):
		return
	var middle := PlaytestDriver.route_point(route, 0.0)
	var along := PlaytestDriver.route_point(route, 10.0) - middle
	along.y = 0.0
	along = along.normalized()
	var right := Vector3(-along.z, 0.0, along.x)
	var width := float(w.road_at(PlaytestDriver.route_point(route, 20.0)).get("width", 20.0))
	var foot := middle + along * 14.0 + right * (width / 2.0 + 1.5)
	await d.start_at(foot, rad_to_deg(atan2(along.x, along.z)))
	w.data_lots.build_near(foot.x, foot.z)
	await d.wait_seconds(4.0)
	await d.look_at_point(middle + Vector3(0, 1.0, 0), 3.0, 20.0)
	await d.screenshot("junction")
	d.expect_not_flat("the junction")


## The ground points of the parked scooters within "radius" of "at".
func _parked_points(w: VungTau, at: Vector3, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if w.parked == null:
		return out
	for row: Dictionary in w.parked.rows.values():
		for p: Vector3 in row.points:
			if Vector2(p.x, p.z).distance_to(Vector2(at.x, at.z)) < radius:
				out.append(Vector2(p.x, p.z))
	return out


static func _near_any(points: PackedVector2Array, at: Vector2, radius: float) -> bool:
	for p in points:
		if p.distance_to(at) < radius:
			return true
	return false


## On a road: road_at(), and else the parts of the roads in the chunks around
## the point. (road_at() looks only at the parts of the roads in the chunk of
## the point: near the edge of a chunk, the middle line of a wide road can be
## in the next chunk.)
static func _on_road(data: GeoData, x: float, z: float) -> bool:
	if not data.road_at(x, z).is_empty():
		return true
	var p := Vector2(x, z)
	var key := data.chunk_of(x, z)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for part: Array in data.road_parts.get(key + Vector2i(dx, dz), []):
				var road: Dictionary = data.roads[part[0]]
				var points: Array = road.points
				for i in range(maxi(int(part[1]) - 1, 0), int(part[2])):
					var a := Vector2(points[i][0], points[i][2])
					var b := Vector2(points[i + 1][0], points[i + 1][2])
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) <= float(road.width) / 2.0 + 0.5:
						return true
	return false


## R11: the switch "Traffic" of the Settings app: off (no vehicle), some (half
## of the vehicles of the hour: Traffic.LEVELS), and as the town. For each
## value: the vehicles after SWITCH_S s, and the vehicles of the hour within
## Traffic.RADIUS of me (Traffic.demand(), with the switch).
func _switch(d: PlaytestDriver, w: VungTau) -> void:
	var before := w.traffic.vehicles().size()
	var eye: Vector3 = d.main().player.eye_position()
	var counts := {}
	var hour := {}
	await d.open_app("settings")
	for level: String in ["off", "some", "town"]:
		await d.tap_phone_id("settings.traffic")
		await d.wait_frames(3)
		d.expect(GameState.settings.traffic == level and w.traffic.level == level,
				"the switch is %s: the setting %s, the traffic %s" % [level, GameState.settings.traffic, w.traffic.level])
		await d.wait_seconds(SWITCH_S)
		counts[level] = w.traffic.vehicles().size()
		hour[level] = w.traffic.demand(eye)
	await d.tap_phone_id("phone.home")
	d.step("the switch: %d vehicles before; off %d (the vehicles of the hour %.1f), some %d (%.1f), town %d (%.1f); the most %d" % [
			before, counts.off, hour.off, counts.some, hour.some, counts.town, hour.town, w.traffic.most()])
	d.expect(int(counts.off) == 0 and float(hour.off) == 0.0, "with the switch off, no vehicle: %d" % counts.off)
	d.expect(int(counts.some) > 0 and absf(float(hour.some) - float(hour.town) / 2.0) < 0.01 * float(hour.town),
			"some has vehicles (%d), and half of the vehicles of the hour of the town: %.1f of %.1f" % [counts.some, hour.some, hour.town])
	d.expect(int(counts.town) > 0, "as the town has vehicles: %d" % counts.town)
