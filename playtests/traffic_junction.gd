extends RefCounted
# traffic_junction. PT-92 (plan 0032, R7, D5): I stand on the corner of the
# junction of Lê Lợi and Ba Cu for WATCH_S seconds at 17:00, with the houses
# of the data (--look=data). The run finds the four ways of the junction from
# the points of the two roads, and counts each SAMPLE_S seconds: the vehicles
# that come in by each way and go out by another way, the time that each
# vehicle stands (slower than STAND_SPEED) within NEAR_M of the junction, and
# the vehicles that stand at one time there. The checks: vehicles of each of
# the four ways pass through, no vehicle stands for more than STAND_MOST_S,
# and no group of more than GROUP_MOST vehicles stands at one time.
# A stand is in the time of the game (plan 0038, audit 1, D-0038-03): in a
# long frame a vehicle lives for Traffic.MOST_STEP_S only, so the clock of the
# computer made a stand too long (9.2 s of the computer were 6.4 s of the game).
# Then I stand in the middle of the junction for HORN_WATCH_S seconds (plan
# 0032, Q7, my answer of 2026-12-10; report 0032, D-0032-07: there 66 horns
# sounded in 60 s): the vehicles sound their horns, and at most one horn in
# HORN_GAP_S seconds is within HORN_NEAR_M of me.
# sizes: 1280x720
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=low --look=data

## The junction of Lê Lợi and Ba Cu (the point where the two roads meet).
const JUNCTION := Vector2(23.16, -503.41)
const ROADS := ["Lê Lợi", "Ba Cu"]
const WATCH_S := 90.0
const SAMPLE_S := 0.25
## A vehicle in a way is this far from the junction (m).
const WAY_FROM := 12.0
const NEAR_M := 40.0
const STAND_SPEED := 0.5
const STAND_MOST_S := 10.0
const GROUP_MOST := 6
## Two points of the roads are in one way when their directions from the
## junction differ by less than this (degrees).
const WAY_DEG := 40.0
## I stand this far from the edge of each road (m).
const CURB_M := 1.5
const IN_PICTURE := 2
const PICTURE_WAIT_S := 20.0
## Q7: the horns in the middle of the junction.
const HORN_WATCH_S := 60.0
const HORN_GAP_S := 3.0
const HORN_NEAR_M := 40.0


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	if not d.expect(w.traffic != null, "the world has the traffic (--look=data, data/geo/build/routes.json)"):
		return
	var widths: Array = []
	var ways := ways_of(w, widths)
	d.step("the ways of the junction (degrees from +x): %s" % [ways.map(func(a: float) -> String: return "%.0f" % rad_to_deg(a))])
	if not d.expect(ways.size() == 4, "the junction of Lê Lợi and Ba Cu has four ways: %d" % ways.size()):
		return
	var foot2 := corner(ways, widths)
	var foot := Vector3(foot2.x, 0.0, foot2.y)
	await d.start_at(foot, rad_to_deg(atan2(-(JUNCTION.x - foot.x), -(JUNCTION.y - foot.z))))
	w.data_lots.build_all()
	if not await d.wait_until(func() -> bool: return w.traffic.view.built, 30.0, "the models of the traffic"):
		return
	await d.wait_seconds(5.0)
	d.step("I stand at %s; the traffic: %d vehicles (the target %.1f, the most %d)" % [
			foot, w.traffic.vehicles().size(), w.traffic.target(foot), w.traffic.most()])
	var c := await _watch(d, w, ways)
	await d.look_at_point(Vector3(JUNCTION.x, w.ground_height(JUNCTION.x, JUNCTION.y) + 1.0, JUNCTION.y), 3.0, 20.0)
	# The screenshot when at least IN_PICTURE vehicles are within 20 m of the
	# middle of the junction (at most PICTURE_WAIT_S s).
	var end := Time.get_ticks_msec() + int(PICTURE_WAIT_S * 1000.0)
	while Time.get_ticks_msec() < end:
		var near := 0
		for v: Dictionary in w.traffic.vehicles():
			near += 1 if Vector2((v.pos as Vector3).x, (v.pos as Vector3).z).distance_to(JUNCTION) < 20.0 else 0
		if near >= IN_PICTURE:
			break
		await d.wait_frames(1)
	await d.screenshot("junction")
	d.expect_not_flat("the junction")
	var through: Array = c.through
	d.step("in %.0f s of the clock and %.0f s of the game: through the junction by each way %s; the longest stand %.1f s of the game (vehicle %d, %s); the most that stand at one time %d" % [
			WATCH_S, c.lived, through, c.longest, c.longest_id, c.where, c.group])
	if float(c.longest) > STAND_MOST_S:
		for line: String in (c.record as PackedStringArray).slice(0, 30):
			d.step(line)
	for k in 4:
		d.expect(int(through[k]) >= 1, "vehicles of way %d (%.0f°) pass through the junction: %d" % [
				k, rad_to_deg(ways[k]), int(through[k])])
	d.expect(float(c.longest) <= STAND_MOST_S, "no vehicle stands for more than %.0f s of the game: the longest %.1f s" % [STAND_MOST_S, c.longest])
	for line: String in c.group_why:
		d.step(line)
	d.expect(int(c.group) <= GROUP_MOST, "no group of more than %d vehicles stands at one time: %d" % [GROUP_MOST, c.group])
	await _horns(d, w)


## Q7: I stand in the middle of the junction for HORN_WATCH_S s. The time of
## each horn is the game time of the traffic (Traffic.clock).
func _horns(d: PlaytestDriver, w: VungTau) -> void:
	var middle := Vector3(JUNCTION.x, 0.0, JUNCTION.y)
	await d.start_at(middle, 0.0)
	var me := Vector2(JUNCTION.x, JUNCTION.y)
	var times: Array[float] = []
	var far := [0]
	var on_horn := func(at: Vector3) -> void:
		if Vector2(at.x, at.z).distance_to(me) <= HORN_NEAR_M:
			times.append(w.traffic.clock)
		else:
			far[0] += 1
	w.traffic.honked.connect(on_horn)
	var from := w.traffic.clock
	while w.traffic.clock - from < HORN_WATCH_S:
		await d.wait_frames(1)
	w.traffic.honked.disconnect(on_horn)
	var least := INF
	for i in range(1, times.size()):
		least = minf(least, times[i] - times[i - 1])
	d.step("in the middle of the junction for %.0f s: %d horns within %.0f m of me (%d farther); the least time between two %.2f s" % [
			HORN_WATCH_S, times.size(), HORN_NEAR_M, far[0], least])
	d.expect(times.size() >= 1, "the vehicles sound their horns when I stand in the middle of the junction: %d" % times.size())
	d.expect(least >= HORN_GAP_S, "at most one horn in %.0f s within %.0f m of me: the least time between two %.2f s" % [
			HORN_GAP_S, HORN_NEAR_M, least])


## The directions (rad, from +x on the ground) of the ways of the junction:
## the points of the two roads at 15 to 40 m from it, in groups by direction.
## "widths" gets the width of the road of each way.
static func ways_of(w: VungTau, widths: Array) -> Array:
	var ways: Array = []
	var counts: Array = []
	var road_widths: Array = []
	for road: Dictionary in w.data.roads:
		if not ROADS.has(road.name):
			continue
		for p: Array in road.points:
			var rel := Vector2(float(p[0]), float(p[2])) - JUNCTION
			if rel.length() < 15.0 or rel.length() > 40.0:
				continue
			var angle := rel.angle()
			var found := -1
			for k in ways.size():
				if absf(angle_difference(angle, ways[k])) < deg_to_rad(WAY_DEG):
					found = k
			if found < 0:
				ways.append(angle)
				counts.append(1)
				road_widths.append(float(road.width))
			else:
				# The mean direction of the points of the way.
				var n: int = counts[found]
				ways[found] = (Vector2.from_angle(ways[found]) * n + Vector2.from_angle(angle)).angle()
				counts[found] = n + 1
	var order := range(ways.size())
	order.sort_custom(func(a: int, b: int) -> bool: return ways[a] < ways[b])
	for k: int in order:
		widths.append(road_widths[k])
	return order.map(func(k: int) -> float: return ways[k])


## My place on the corner between the first two ways, CURB_M off each road.
static func corner(ways: Array, widths: Array) -> Vector2:
	var u1 := Vector2.from_angle(ways[0])
	var u2 := Vector2.from_angle(ways[1])
	var sine := absf(u1.cross(u2))
	return JUNCTION + u1 * (float(widths[1]) / 2.0 + CURB_M) / sine + u2 * (float(widths[0]) / 2.0 + CURB_M) / sine


## The way of a point near the junction, or -1.
static func _way_of(ways: Array, at: Vector2) -> int:
	var rel := at - JUNCTION
	if rel.length() < WAY_FROM or rel.length() > NEAR_M:
		return -1
	for k in ways.size():
		if absf(angle_difference(rel.angle(), ways[k])) < deg_to_rad(WAY_DEG):
			return k
	return -1


## A vehicle that stands: what it waits for, and what is nearer than 8 m, for the record of a failure.
static func _why(w: VungTau, v: Dictionary, stands: float) -> String:
	var its := Vector2(v.pos.x, v.pos.z)
	var forward: Vector2 = v.heading
	var right := Vector2(-forward.y, forward.x)
	var text := "%s %d stands %.1f s at (%.1f, %.1f) on %s, heading (%.2f, %.2f)" % [
			TrafficView.VEHICLES[v.kind], v.id, stands, its.x, its.y, v.name, forward.x, forward.y]
	var wide: WideVehicle = w.traffic.wide_of(v.id)
	if wide != null:
		text += ", %.1f s of the game; it waits for %d: %s | %s | %s" % [wide.stands, wide.blocker, wide.last_why, wide.pass_why, wide.zone_why]
	text += "; near:"
	for other: Dictionary in w.traffic.vehicles() + w.traffic.still_vehicles():
		var to := Vector2(other.pos.x, other.pos.z) - its
		if other.id == v.id or to.length() > 8.0:
			continue
		text += " %s %d (%.1f ahead, %.1f right, %.1f m/s)" % [TrafficView.VEHICLES[other.kind] if other.has("kind") else "parked", other.id,
				to.dot(forward), to.dot(right), (other.get("vel", Vector2.ZERO) as Vector2).length()]
	return text


func _watch(d: PlaytestDriver, w: VungTau, ways: Array) -> Dictionary:
	var c := {"through": [0, 0, 0, 0], "longest": 0.0, "longest_id": -1, "group": 0, "where": "", "record": PackedStringArray(), "group_why": PackedStringArray()}
	var player: Player = d.main().player
	var me := Vector2(player.global_position.x, player.global_position.z)
	var came := {}
	var counted := {}
	var stands := {}
	# The watch takes WATCH_S of the clock: a wait of SAMPLE_S ends at the frame
	# after it (at 5 frames each second, a wait of 0.25 s was 0.36 s).
	var time := 0.0
	var last := Time.get_ticks_msec()
	# The time that the vehicles live, for the stands.
	var lived := [0.0]
	var tree := d.main().get_tree()
	var on_frame := func() -> void:
		lived[0] += minf(player.get_process_delta_time(), Traffic.MOST_STEP_S)
	tree.process_frame.connect(on_frame)
	while time < WATCH_S:
		var before: float = lived[0]
		await d.wait_seconds(SAMPLE_S)
		time += (Time.get_ticks_msec() - last) / 1000.0 * Engine.time_scale
		last = Time.get_ticks_msec()
		var dt: float = lived[0] - before
		var group := 0
		var now_stands := {}
		for v: Dictionary in w.traffic.vehicles():
			var pos: Vector3 = v.pos
			var at := Vector2(pos.x, pos.z)
			var vel: Vector2 = v.vel
			var way := _way_of(ways, at)
			var rel := at - JUNCTION
			if way >= 0:
				var coming := vel.dot(rel) < 0.0
				if coming and not came.has(v.id):
					came[v.id] = way
				elif not coming and came.has(v.id) and int(came[v.id]) != way and not counted.has(v.id):
					counted[v.id] = true
					c.through[int(came[v.id])] += 1
			if rel.length() < NEAR_M and vel.length() < STAND_SPEED:
				group += 1
				now_stands[v.id] = float(stands.get(v.id, 0.0)) + dt
				if now_stands[v.id] > float(c.longest):
					c.longest = now_stands[v.id]
					c.longest_id = v.id
					c.where = "at (%.1f, %.1f) on %s, %.1f m from me, %.1f m from the middle" % [
							at.x, at.y, v.name, at.distance_to(me), rel.length()]
				if now_stands[v.id] > 5.0 and int(now_stands[v.id] / 3.0) != int(float(stands.get(v.id, 0.0)) / 3.0):
					c.record.append("%.0f s: %s" % [time, _why(w, v, now_stands[v.id])])
		stands = now_stands
		if group > maxi(int(c.group), GROUP_MOST):
			# What the group waits for, for the record of a failure.
			c.group_why = PackedStringArray()
			for v: Dictionary in w.traffic.vehicles():
				if now_stands.has(v.id):
					c.group_why.append("%.0f s: %s" % [time, _why(w, v, now_stands[v.id])])
		c.group = maxi(int(c.group), group)
	tree.process_frame.disconnect(on_frame)
	c.lived = lived[0]
	return c
