extends RefCounted
# traffic_ride. PT-91 (plan 0032, R7, D9): I am in the traffic of Ba Cu at
# 17:00, with the houses of the data (--look=data). Run 1 (--ride, from the
# start ba_cu): I ride with the joystick (real input) RIDE m along Ba Cu from
# Lê Lợi, on the line of the right lane, at RIDE_KMH: no bump. Then I stop on
# that line for STOP_S s: the vehicles go around me, at most WAIT_MOST wait
# behind me for WAIT_LONG_S s at the end, and a horn sounds at the vehicle (R9) with its
# caption. Run 3 (a run of its own from plan 0037, step 4: CI needed more than 300 s for
# the two together, with four pictures of 5 s to 8 s): I ride WRONG
# m in the other lane, at the side of the curb, against the stream (from the time when a
# vehicle of that lane comes toward me): no bump, and the vehicles go around
# me. I pass the wide vehicles as a person does (scripts/playtest_rider.gd).
# Run 2: I cross Ba Cu on foot at a steady walk, from the time when a
# vehicle comes toward the crossing: no vehicle touches me, the engines of the
# vehicles near me sound (R9, D12), and their caption shows. In each frame the
# run measures the gap between my body and the box of each vehicle
# (its size). It writes the frames of the ride (plan 0018, R9).
# Report 0035, D-0035-05: in each frame of run 1, no vehicle, no rider, and no
# part of my scooter is in a box of the town that shows.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --look=data --ride
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=low --look=data
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --look=data --ride

const TrafficFlow := preload("res://playtests/traffic_flow.gd")
const Rider := preload("res://scripts/playtest_rider.gd")

## The junction of Lê Lợi and Ba Cu.
const START := Vector2(23, -503)
const RIDE := 300.0
const RIDE_KMH := 25.0
const STOP_S := 20.0
const WAIT_MOST := 5
## A vehicle slower than this for WAIT_LONG_S (s) waits (m/s). A group that comes behind me from the junction is slow for some seconds,
## and then goes around me: at one moment, 6 to 8 of them were slow (5 of 80 rides with no picture, 2026-12-30).
const WAIT_SPEED := 1.0
const WAIT_LONG_S := 5.0
const WRONG := 50.0
## Against the stream I ride so far to the curb from the middle of the lane (m), as a person does. On the middle, a car stopped
## before me on 5 of 23 days of the traffic, and the two stood nose to nose for the time of the ride (2026-12-28).
const CURB_SIDE := 2.4
## The most rides against the stream until a vehicle meets me.
const RIDES := 3
## Against the stream, the ride starts when a vehicle of the other way is
## this far ahead (m).
const COMING_FROM := 25.0
const COMING_TO := 60.0
## The free place for my scooter in the other lane (m).
const FREE_AHEAD := 12.0
const FREE_BEHIND := 5.0
const FREE_BESIDE := 2.5
const FREE_S := 3.5
## At a timeout of that wait, the record has the vehicles this far along (m).
const AROUND_M := 120.0
## The crossing on foot: this far along Ba Cu from Lê Lợi (m). The vehicles
## within NEAR_M of me while I cross are in the count.
const CROSS_AT := 200.0
const NEAR_M := 8.0
## I stand on the sidewalk this far from the edge of the road (m).
const CURB_M := 0.8


## The rider of the ride, for the record of a bump.
var _rider: Object = null


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	# Report 0035, D-0035-10: on a slow computer, five houses of the data were not
	# built after 30 s. The time of this wait says nothing about the game.
	await d.wait_ground(120.0)
	d.hold_clock()
	if not d.expect(w.traffic != null, "the world has the traffic (--look=data, data/geo/build/routes.json)"):
		return
	var route := d.road_route("Ba Cu", Vector3(START.x, 0.0, START.y), RIDE + 80.0)
	if not d.expect(PlaytestDriver._length(route) >= RIDE + 60.0, "Ba Cu is %.0f m long from Lê Lợi" % PlaytestDriver._length(route)):
		return
	var width := GeoData.asphalt_of(w.road_at(PlaytestDriver.route_point(route, 40.0)), 12.0)
	# Run 1 starts on the scooter of the start ba_cu, at the right curb.
	if d.phase != 2 and not d.expect(d.state().riding, "run %d starts on the scooter of the start (--ride)" % d.phase):
		return
	if d.state().riding:
		await _ride(d, w, route, width)
	else:
		await _cross(d, w, route, width)


## Run 1: the ride on the right lane, and the stop. Run 3: the ride on the wrong side.
func _ride(d: PlaytestDriver, w: VungTau, route: PackedVector3Array, width: float) -> void:
	var player: Player = d.main().player
	var lane := _offset(route, width / 4.0)
	var from := 10.0
	var at := PlaytestDriver.route_point(lane, from)
	var next := PlaytestDriver.route_point(lane, from + 10.0)
	await d.start_at(at, rad_to_deg(atan2(-(next - at).x, -(next - at).z)))
	w.data_lots.build_all()
	if not await d.wait_until(func() -> bool: return w.traffic.view.built, 30.0, "the models of the traffic"):
		return
	await d.wait_seconds(5.0)
	var bumps_at: Array = []
	var on_bump := func() -> void: bumps_at.append(_nearest(w, player) + ("" if _rider == null else "; before: " + " / ".join(_rider.trace.slice(-8))))
	player.bumped.connect(on_bump)
	var touch := {"least": INF, "where": [], "count": 0}
	# D-0035-05: the vehicles, the riders, and me in the boxes of the town.
	var town := TrafficFlow.town_boxes(w, at)
	var in_box := {"frames": 0, "vehicles": {}, "me": 0, "where": []}
	var look_in_boxes := func() -> void: _in_town_boxes(w, player, town, in_box)
	d.main().get_tree().process_frame.connect(look_in_boxes)
	var frames: Array[float] = []
	var off_line := {"most": 0.0, "where": ""}
	var last := [Time.get_ticks_usec()]
	var record := func() -> void:
		var now := Time.get_ticks_usec()
		frames.append((now - last[0]) / 1000.0)
		last[0] = now
		_touch(w, player, touch)
		_off_line(player, lane, off_line)
	d.step("the traffic at the start of the ride: %d vehicles (the target %.1f, the most %d)" % [
			w.traffic.vehicles().size(), w.traffic.target(at), w.traffic.most()])
	if d.phase == 3:
		# The vehicle that comes toward me can turn into another street before me: then I ride again (day 2 of the traffic).
		for go in RIDES:
			if await _wrong_side(d, w, player, route, width, go == RIDES - 1):
				break
	else:
		await _with_the_stream(d, w, player, lane, from, record, touch, off_line, bumps_at, frames)
	player.bumped.disconnect(on_bump)
	d.main().get_tree().process_frame.disconnect(look_in_boxes)
	d.expect(bumps_at.is_empty(), "no bump in all the run: %s" % [bumps_at])
	d.expect((in_box.vehicles as Dictionary).is_empty() and int(in_box.me) == 0,
			"D-0035-05: no vehicle and no rider is in a box of the town (%d boxes show within %.0f m, %d frames): %d vehicles, and my scooter in %d frames%s" % [
			town.count, TrafficFlow.TOWN_RADIUS, in_box.frames, in_box.vehicles.size(), in_box.me,
			(": " + "; ".join(in_box.where)) if not (in_box.where as Array).is_empty() else ""])


## The ride on my line, and the stop.
func _with_the_stream(d: PlaytestDriver, w: VungTau, player: Player, lane: PackedVector3Array, from: float, record: Callable,
		touch: Dictionary, off_line: Dictionary, bumps_at: Array, frames: Array[float]) -> void:
	var bumps_before: int = d.state().bumps
	# Plan 0037, R15: with xích lô, trucks, and parked vehicles in the lane, I keep a distance and pass, as a person does.
	var rider: Object = Rider.new(w, player, lane, RIDE_KMH)
	_rider = rider
	var ok := await d.ride_along(lane, from + RIDE, RIDE_KMH, record, true, 120.0, Callable(), "", false, rider.speed, rider.aside)
	d.expect(ok, "I ride %.0f m along Ba Cu on the right lane" % RIDE)
	var s := d.state()
	d.step("the ride: bumps %d (%s); the least gap between my scooter and a vehicle %.2f m, %d frames with a touch %s; the most distance from the line of the lane %.2f m %s" % [
			s.bumps - bumps_before, bumps_at, touch.least, touch.count, touch.where, off_line.most, off_line.where])
	d.expect(s.bumps == bumps_before, "no bump on the ride of %.0f m in the stream: %d" % [RIDE, s.bumps - bumps_before])
	_frames(d, frames)
	await d.screenshot("ride_end")
	await _stop(d, w, player, touch)


## I stand still on the line of my lane for STOP_S s.
func _stop(d: PlaytestDriver, w: VungTau, player: Player, touch: Dictionary) -> void:
	var me: Vector3 = player.ride_middle()
	var forward: Vector3 = player.ride.forward()
	var along := Vector3(forward.x, 0.0, forward.z).normalized()
	var right := Vector3(-along.z, 0.0, along.x)
	var horns: Array = []
	# R9: the horn plays at the vehicle (TrafficSounds.honk() comes first).
	var horn_at: Array = []
	var on_horn := func(at: Vector3) -> void:
		horns.append(at)
		var sounds := w.traffic.sounds
		if sounds != null and sounds.horn.playing and sounds.horn.global_position.distance_to(at) < 1.0:
			horn_at.append(at)
	w.traffic.honked.connect(on_horn)
	var captions := {}
	var passed := {}
	var behind := {}
	# id -> the clock from which it is slow behind me.
	var slow_from := {}
	var touch_stop := {"least": INF, "where": [], "count": 0}
	var hook := func() -> void:
		_touch(w, player, touch_stop)
		var caption := d.subtitle()
		if not caption.is_empty():
			captions[" ".join(caption.lines)] = true
		for v: Dictionary in w.traffic.vehicles():
			var rel := (v.pos as Vector3) - me
			var a := rel.dot(along)
			if a < 0.0 and a > -Traffic.LOOK and absf(rel.dot(right)) < 8.0 and (v.vel as Vector2).length() < WAIT_SPEED:
				slow_from.get_or_add(v.id, w.traffic.clock)
			else:
				slow_from.erase(v.id)
			if absf(rel.dot(right)) > 8.0 or absf(a) > 25.0:
				continue
			if a < -1.0:
				behind[v.id] = true
			elif a > 1.0 and behind.has(v.id):
				passed[v.id] = true
	var tree := d.main().get_tree()
	tree.process_frame.connect(hook)
	await d.wait_seconds(STOP_S)
	tree.process_frame.disconnect(hook)
	w.traffic.honked.disconnect(on_horn)
	var waiting := 0
	var slow := 0
	for v: Dictionary in w.traffic.vehicles():
		if slow_from.has(v.id):
			slow += 1
			waiting += 1 if w.traffic.clock - float(slow_from[v.id]) >= WAIT_LONG_S else 0
	await d.screenshot("stop_behind")
	d.step("the stop of %.0f s at %s: %d vehicles went around me, %d wait behind me at the end (%d are slow), horns %d %s, captions %s; the least gap %.2f m, %d frames with a touch %s" % [
			STOP_S, me, passed.size(), waiting, slow, horns.size(), horns, captions.keys(), touch_stop.least, touch_stop.count, touch_stop.where])
	d.expect(passed.size() >= 1, "the vehicles go around me when I stop in my lane: %d" % passed.size())
	d.expect(waiting <= WAIT_MOST, "at most %d vehicles wait behind me at the end of the stop: %d" % [WAIT_MOST, waiting])
	d.expect(not horns.is_empty(), "a vehicle sounds its horn when I stop in its lane (D9)")
	d.expect(horn_at.size() == horns.size(), "R9: the horn plays at the vehicle: %d of %d" % [horn_at.size(), horns.size()])
	d.expect(captions.has(str(Content.sound("horn").get("caption", ""))), "the caption of the horn shows: %s" % [captions.keys()])
	d.expect(touch_stop.count == 0, "no vehicle touches me while I stop: the least gap %.2f m %s" % [touch_stop.least, touch_stop.where])
	touch.least = minf(touch.least, touch_stop.least)


## True when no vehicle is at a place of the other lane, or near it: FREE_AHEAD m
## ahead (the vehicles come from there), FREE_BEHIND m behind, FREE_BESIDE m to
## each side. "along" is my direction. A car, a truck, or a van also does not come there in the next FREE_S s: it cannot stop for a
## person who is there from one picture to the next (PT-106, 2026-12-25: a car touched me by 0.02 m from behind).
static func place_is_free(w: VungTau, at: Vector3, along: Vector3) -> bool:
	for v: Dictionary in w.traffic.vehicles():
		var rel := (v.pos as Vector3) - at
		var a := rel.dot(along)
		if a > -FREE_BEHIND and a < FREE_AHEAD and absf(rel.dot(Vector3(-along.z, 0.0, along.x))) < FREE_BESIDE:
			return false
		if v.wide and Vector3(v.vel.x, 0.0, v.vel.y).dot(rel) < 0.0:
			var near := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, rel, rel + Vector3(v.vel.x, 0.0, v.vel.y) * FREE_S)
			if Vector2(near.x, near.z).length() < FREE_BESIDE + v.size.z / 2.0:
				return false
	return true


## True when a junction is on this part of the line of the other lane.
static func _over_a_junction(w: VungTau, lane: PackedVector3Array, from: float, to: float) -> bool:
	var a := PlaytestDriver.route_point(lane, from)
	var b := PlaytestDriver.route_point(lane, to)
	var way := Vector2(a.x - b.x, a.z - b.z).normalized()
	return w.traffic.routes.lane_at(Vector2(a.x, a.z), way) != w.traffic.routes.lane_at(Vector2(b.x, b.z), way)


## I ride WRONG m on the line of the lane of the other way, against its stream.
## The result is false when no vehicle met me: that is a failure in the last ride only.
func _wrong_side(d: PlaytestDriver, w: VungTau, player: Player, route: PackedVector3Array, width: float, last: bool) -> bool:
	var lane := _offset(route, -width / 4.0)
	# No parked vehicle stands there: the vehicles that come would wait behind it, on my line (plan 0037, R17).
	var from := 40.0
	# And no junction: with the parked vehicles, the ride began at 100 m and went over the junction of Trần Hưng Đạo on the wrong side
	# (2026-12-28: a bump or a touch on 2 to 4 of 23 days of the traffic).
	while Rider.is_still(w, lane, from - FREE_BEHIND - 5.0, from + WRONG + COMING_FROM) or _over_a_junction(w, lane, from - 5.0, from + WRONG + 5.0):
		from += 5.0
	if not d.expect(from + WRONG + COMING_FROM < PlaytestDriver.route_length(lane), "a place of %.0f m with no parked vehicle in the other lane" % (WRONG + COMING_FROM)):
		return true
	var line := _offset(lane, -CURB_SIDE)
	var at := PlaytestDriver.route_point(line, from)
	var next := PlaytestDriver.route_point(line, from + 10.0)
	var along := (next - at)
	along = Vector3(along.x, 0.0, along.z).normalized()
	var right := Vector3(-along.z, 0.0, along.x)
	# The test puts me there in one step, which I cannot do in the game. In CI run
	# 51126891687 a vehicle was at that place: it went to the side to pass me, and
	# its body pushed my scooter 8.5 m across the road. Thus I wait for a free place.
	if not await d.wait_until(place_is_free.bind(w, at, along), 60.0, "a place with no vehicle in the other lane"):
		return true
	await d.start_at(at, rad_to_deg(atan2(-(next - at).x, -(next - at).z)))
	var placed := player.ride_middle()
	await d.wait_seconds(3.0)
	var pushed := Vector2(player.ride_middle().x - placed.x, player.ride_middle().z - placed.z).length()
	d.expect(pushed < 0.1, "no vehicle pushes my scooter at its new place: it moved %.2f m" % pushed)
	# The ride starts when a vehicle of the other way comes toward me in its
	# half of the road, COMING_FROM to COMING_TO m ahead.
	var coming := func() -> bool:
		var me: Vector3 = player.ride_middle()
		for v: Dictionary in w.traffic.vehicles():
			var rel := (v.pos as Vector3) - me
			var a := rel.dot(along)
			var vel: Vector2 = v.vel
			if a > COMING_FROM and a < COMING_TO and absf(rel.dot(right)) < width / 4.0 + 2.0 \
					and Vector3(vel.x, 0.0, vel.y).dot(along) < -1.0:
				return true
		return false
	if not await d.wait_until(coming, 60.0, "a vehicle of the other way that comes toward me"):
		# A record for the next look (CI run 48882016958: no vehicle came).
		d.step("the vehicles within %.0f m of me along the road at the timeout: %s" % [AROUND_M, _around(w, player, along, right)])
		return true
	var bumps_before: int = d.state().bumps
	var touch_wrong := {"least": INF, "where": [], "count": 0}
	var ahead := {}
	var met := {}
	var watch := func() -> void:
		_touch(w, player, touch_wrong)
		var me: Vector3 = player.ride_middle()
		for v: Dictionary in w.traffic.vehicles():
			var rel := (v.pos as Vector3) - me
			var a := rel.dot(along)
			if absf(rel.dot(right)) > 8.0 or absf(a) > 25.0:
				continue
			if a > 1.0:
				ahead[v.id] = true
			elif a < -1.0 and ahead.has(v.id):
				met[v.id] = true
	var rider: Object = Rider.new(w, player, lane, RIDE_KMH)
	_rider = rider
	rider.keeps = CURB_SIDE
	rider.out = CURB_SIDE
	var ok := await d.ride_along(lane, from + WRONG, RIDE_KMH, watch, true, 60.0, Callable(), "", false, rider.speed_against, rider.aside_against)
	d.expect(ok, "I ride %.0f m against the stream" % WRONG)
	var s := d.state()
	await d.screenshot("wrong_side")
	d.step("against the stream: %d vehicles went around me, bumps %d; the least gap %.2f m, %d frames with a touch %s" % [
			met.size(), s.bumps - bumps_before, touch_wrong.least, touch_wrong.count, touch_wrong.where])
	if met.size() >= 1 or last:
		d.expect(met.size() >= 1, "the vehicles of the other way go around me: %d" % met.size())
	d.expect(s.bumps == bumps_before, "no bump against the stream: %d" % (s.bumps - bumps_before))
	d.expect(touch_wrong.count == 0, "no vehicle touches me against the stream: the least gap %.2f m %s" % [touch_wrong.least, touch_wrong.where])
	return met.size() >= 1


## Run 2: I cross Ba Cu on foot, straight over, at a steady walk.
func _cross(d: PlaytestDriver, w: VungTau, route: PackedVector3Array, width: float) -> void:
	var player: Player = d.main().player
	var at := PlaytestDriver.route_point(route, CROSS_AT)
	var along := PlaytestDriver.route_point(route, CROSS_AT + 10.0) - at
	along = Vector3(along.x, 0.0, along.z).normalized()
	var right := Vector3(-along.z, 0.0, along.x)
	var foot := at + right * (width / 2.0 + CURB_M)
	var other := at - right * (width / 2.0 + CURB_M)
	await d.start_at(foot, rad_to_deg(atan2(right.x, right.z)))
	w.data_lots.build_all()
	if not await d.wait_until(func() -> bool: return w.traffic.view.built, 30.0, "the models of the traffic"):
		return
	await d.wait_seconds(5.0)
	# The crossing starts when a vehicle of the near half of the road comes
	# toward the line of the crossing, COMING_FROM to COMING_TO m from it.
	var coming := func() -> bool:
		for v: Dictionary in w.traffic.vehicles():
			var rel := (v.pos as Vector3) - at
			var vel: Vector2 = v.vel
			if -rel.dot(along) > COMING_FROM and -rel.dot(along) < COMING_TO and rel.dot(right) > 0.0 \
					and rel.dot(right) < width / 2.0 and Vector3(vel.x, 0.0, vel.y).dot(along) > 1.0:
				return true
		return false
	if not await d.wait_until(coming, 60.0, "a vehicle that comes toward the crossing"):
		return
	var touch := {"least": INF, "where": [], "count": 0}
	var near := {}
	# R9: the frames with a vehicle within TrafficSounds.RANGE of my ear, and
	# of them the frames with no engine that plays; the captions, each with the
	# times when it starts (s; CI run 51218754127).
	var sound := {"frames": 0, "silent": 0, "engines": 0}
	var captions := {}
	var box := {"text": ""}
	var started := Time.get_ticks_msec()
	var hook := func() -> void:
		_touch(w, player, touch)
		var me := player.global_position
		var ear := player.eye_position()
		var heard := false
		for v: Dictionary in w.traffic.vehicles():
			if Vector2(me.x, me.z).distance_to(Vector2(v.pos.x, v.pos.z)) < NEAR_M:
				near[v.id] = true
			heard = heard or ear.distance_to(v.pos) <= TrafficSounds.RANGE
		if heard and w.traffic.sounds != null:
			var playing := 0
			for engine: AudioStreamPlayer3D in w.traffic.sounds.engines:
				playing += 1 if engine.playing else 0
			sound.frames += 1
			sound.silent += 1 if playing == 0 else 0
			sound.engines = maxi(int(sound.engines), playing)
		var caption := d.subtitle()
		var text := "" if caption.is_empty() else " ".join(caption.lines)
		if text != "" and text != box.text:
			captions[text] = captions.get(text, []) + [snappedf((Time.get_ticks_msec() - started) / 1000.0, 0.1)]
		box.text = text
	var tree := d.main().get_tree()
	tree.process_frame.connect(hook)
	var ok := await d.stick_straight(Vector3(other.x, foot.y, other.z))
	tree.process_frame.disconnect(hook)
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	await d.screenshot("crossed")
	d.step("I crossed %.0f m in %.1f s; %d vehicles came within %.0f m of me; the least gap %.2f m, %d frames with a touch %s" % [
			width + 2.0 * CURB_M, seconds, near.size(), NEAR_M, touch.least, touch.count, touch.where])
	var end := player.global_position
	d.expect(ok, "I cross Ba Cu on foot: I stand %.2f m from the end, %.2f m to its right and %.2f m past it" % [
			Vector2(end.x - other.x, end.z - other.z).length(), (end - other).dot(along), (other - end).dot(right)])
	d.expect(near.size() >= 1, "I cross in the traffic: vehicles come within %.0f m of me: %d" % [NEAR_M, near.size()])
	d.expect(touch.count == 0, "no vehicle touches me when I cross on foot: the least gap %.2f m %s" % [touch.least, touch.where])
	d.step("R9: %d frames with a vehicle within %.0f m of my ear, %d of them with no engine that plays; at most %d engines at one time; the captions %s" % [
			sound.frames, TrafficSounds.RANGE, sound.silent, sound.engines, captions])
	d.expect(int(sound.frames) > 0 and int(sound.silent) == 0, "R9: the engines of the vehicles near me sound: %d of %d frames with no engine" % [sound.silent, sound.frames])
	d.expect(captions.has(str(Content.sound("traffic").get("caption", ""))), "R9: the caption of the engines shows on foot: %s" % [captions])


## The route moved by "by" to its right (m).
static func _offset(route: PackedVector3Array, by: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in route.size():
		var a := route[maxi(i - 1, 0)]
		var b := route[mini(i + 1, route.size() - 1)]
		var dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		out.append(route[i] + Vector3(-dir.z, 0.0, dir.x) * by)
	return out


## Report 0035, D-0035-05: counts the vehicles and the frames of my scooter in
## a box of the town (TrafficFlow.in_town_box()).
static func _in_town_boxes(w: VungTau, player: Player, town: Dictionary, in_box: Dictionary) -> void:
	in_box.frames += 1
	for v: Dictionary in w.traffic.vehicles():
		var box := TrafficFlow.in_town_box(town, v.pos, v.heading, v.size)
		if box != "" and not (in_box.vehicles as Dictionary).has(v.id):
			in_box.vehicles[v.id] = true
			if (in_box.where as Array).size() < 8:
				in_box.where.append("vehicle %d at (%.1f, %.1f) on %s in %s" % [v.id, v.pos.x, v.pos.z, v.name, box])
	if not player.is_riding():
		return
	var me := player.ride_middle()
	var f := player.ride.forward()
	var mine := TrafficFlow.in_town_box(town, me, Vector2(f.x, f.z))
	if mine != "":
		if int(in_box.me) == 0:
			in_box.where.append("my scooter at (%.1f, %.1f) in %s" % [me.x, me.z, mine])
		in_box.me += 1


## The gap between my body (on foot: the capsule; on the scooter: the capsule
## along it) and the box of each vehicle on the ground. A gap under 0 is a touch.
func _touch(w: VungTau, player: Player, touch: Dictionary) -> void:
	var gap := _least_gap(w, player)
	if gap.is_empty():
		return
	if not player.is_riding() and (gap.vel as Vector2).dot(Vector2(gap.me.x, gap.me.z) - gap.at) < -0.1:
		# On foot I walked behind a car that went away from me, and into it (PT-106, 2026-12-28: it went back). It did not touch me.
		return
	touch.least = minf(touch.least, float(gap.gap))
	if float(gap.gap) < 0.0:
		touch.count += 1
		if touch.where.size() < 6:
			var f := player.ride.forward() if player.is_riding() else -player.head.global_basis.z
			touch.where.append("%.2f m to vehicle %d (%s) at (%.1f, %.1f), heading (%.2f, %.2f), %.1f m/s; me at (%.1f, %.1f), heading (%.2f, %.2f), %.1f km/h" % [
					gap.gap, gap.id, TrafficView.VEHICLES[gap.kind], gap.at.x, gap.at.y, gap.heading.x, gap.heading.y, (gap.vel as Vector2).length(),
					gap.me.x, gap.me.z, f.x, f.z, player.ride_speed_kmh()])


## My place in this picture and in the picture before: {"number": the number of the picture, "now", "before"}, see _least_gap().
var _mine := {}


## The least gap in the last picture, or {} when I do not know my place in it. The tests look at the signal process_frame. It comes before
## the vehicles go to their next place, but I have made my steps already. So the vehicles of this moment belong to my place of the last
## picture. CI, 2027-01-01 (PT-109): a scooter moved 0.2 m away from me and I followed it. In no picture did we touch, but the test
## compared my new place with the old place of the scooter: -0.17 m.
func _least_gap(w: VungTau, player: Player) -> Dictionary:
	var number := Engine.get_process_frames()
	if int(_mine.get("number", -1)) != number:
		_mine = {"number": number, "now": _my_points(player), "before": _mine.now if int(_mine.get("number", -1)) == number - 1 else {}}
	return _gap_to_all(w, _mine.before) if not _mine.before.is_empty() else {}


## The points of my body now: {"points", "middle", "radius"}.
static func _my_points(player: Player) -> Dictionary:
	var riding := player.is_riding()
	var middle := player.ride_middle() if riding else player.global_position
	var radius := Player.RIDE_RADIUS if riding else Player.RADIUS
	var points := PackedVector2Array([Vector2(middle.x, middle.z)])
	if riding:
		var f := player.ride.forward()
		var reach := Player.RIDE_LENGTH / 2.0 - Player.RIDE_RADIUS
		for k in [-1.0, -0.5, 0.5, 1.0]:
			points.append(Vector2(middle.x + f.x * reach * k, middle.z + f.z * reach * k))
	return {"points": points, "middle": middle, "radius": radius}


static func _gap_to_all(w: VungTau, mine: Dictionary) -> Dictionary:
	var middle: Vector3 = mine.middle
	var best := {}
	for v: Dictionary in w.traffic.vehicles():
		var pos: Vector3 = v.pos
		if absf(pos.y - middle.y) > 2.0:
			continue
		var fwd: Vector2 = v.heading
		var side := Vector2(-fwd.y, fwd.x)
		var c := Vector2(pos.x, pos.z)
		for p: Vector2 in mine.points:
			var rel := p - c
			var q := Vector2(absf(rel.dot(side)) - (v.size as Vector3).x / 2.0, absf(rel.dot(fwd)) - (v.size as Vector3).z / 2.0)
			var outside := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)
			var g := outside - float(mine.radius)
			if best.is_empty() or g < float(best.gap):
				best = {"gap": g, "id": v.id, "at": c, "kind": v.kind, "heading": fwd, "vel": v.vel, "me": middle}
	return best


## The vehicle nearest to my scooter: its id, its distance, its place along
## and across my scooter (+ ahead, + to my right), its velocity, and my speed.
static func _nearest(w: VungTau, player: Player) -> String:
	var me := player.ride_middle()
	var best := INF
	var near := {}
	for v: Dictionary in w.traffic.vehicles():
		var gap := Vector2(me.x, me.z).distance_to(Vector2(v.pos.x, v.pos.z))
		if gap < best:
			best = gap
			near = v
	if near.is_empty():
		return "at (%.1f, %.1f), no vehicle" % [me.x, me.z]
	var f := player.ride.forward()
	var along := Vector2(f.x, f.z).normalized()
	var rel := Vector2((near.pos as Vector3).x - me.x, (near.pos as Vector3).z - me.z)
	# The contacts of the hit (CI run 532: a bump while the nearest vehicle had
	# a gap of 0.26 m).
	# CI run 48905468068: after a bump the scooter was under the ground.
	return "at (%.1f, %.2f, %.1f) (the ground at %.2f m), the nearest vehicle %d at %.1f m (ahead %.1f m, right %.1f m, its velocity %s, my speed %.1f m/s; the hit: %s)" % [
			me.x, player.global_position.y, me.z, w.ground_height(me.x, me.z), near.id, best, rel.dot(along),
			rel.dot(Vector2(-along.y, along.x)), near.vel, Vector2(player.velocity.x, player.velocity.z).length(), player.hit_note] + _nearest_person(w, me, along)


## The nearest person in the town (CI run 52621383948, 2026-12-29: the record did not say what the person before me did).
static func _nearest_person(w: VungTau, me: Vector3, along: Vector2) -> String:
	if w.town == null or w.town.people == null:
		return ""
	var best := 6.0
	var text := ""
	for one: Dictionary in w.town.people.people:
		var at: Vector3 = (one.model as Node3D).global_position
		var rel := Vector2(at.x - me.x, at.z - me.z)
		if rel.length() < best:
			best = rel.length()
			text = "; a person %.1f m ahead, %.1f m right, walks %.1f m/s to %s, %s" % [rel.dot(along), rel.dot(Vector2(-along.y, along.x)),
					float(one.get("now", 0.0)), one.get("way", Vector2.ZERO), "on the road" if one.get("on_road", false) else "on the sidewalk"]
	return text


## The vehicles within AROUND_M m of me along the road and within the width of
## the road across it: the count, and for each its id, its lane, its place
## along and across (+ ahead, + to my right), and its speed along (+ ahead).
static func _around(w: VungTau, player: Player, along: Vector3, right: Vector3) -> String:
	var me := player.ride_middle()
	var all: Array = w.traffic.vehicles()
	var out: Array[String] = []
	for v: Dictionary in all:
		var rel := (v.pos as Vector3) - me
		var a := rel.dot(along)
		var r := rel.dot(right)
		if absf(a) > AROUND_M or absf(r) > 20.0:
			continue
		var vel: Vector2 = v.vel
		out.append("%d lane %d %s (%.0f, %.1f) %.1f m/s" % [v.id, v.edge, v.name, a, r, Vector3(vel.x, 0.0, vel.y).dot(along)])
	return "%d of %d vehicles at (%.1f, %.1f): %s" % [out.size(), all.size(), me.x, me.z, out]


## A record for the next look (CI run 48905468068: at 263 m the scooter was
## 13 m from the line of its lane, on the line of the other way): the most
## distance of my scooter from the line, and where.
static func _off_line(player: Player, lane: PackedVector3Array, off_line: Dictionary) -> void:
	var me := player.ride_middle()
	var here := PlaytestDriver.route_distance(lane, me)
	var on := PlaytestDriver.route_point(lane, here)
	var off := Vector2(me.x - on.x, me.z - on.z).length()
	if off > float(off_line.most):
		off_line.most = off
		off_line.where = "at %.0f m (%.1f, %.2f, %.1f)" % [here, me.x, me.y, me.z]


## Plan 0018, R9: the frames of the ride (no limit is set there yet).
func _frames(d: PlaytestDriver, frames: Array[float]) -> void:
	if frames.size() < 10:
		d.fail("the ride has too few frames: %d" % frames.size())
		return
	var sorted := frames.duplicate()
	sorted.sort()
	var median: float = sorted[sorted.size() / 2]
	var longest: float = sorted[-1]
	var long := 0
	for f: float in frames:
		if f > 3.0 * median:
			long += 1
	d.step("R9: %d frames along the ride, median %.1f ms, longest %.1f ms, %d frames longer than 3 x the median" % [
			frames.size(), median, longest, long])
	var file := FileAccess.open(d.out_dir.path_join("frames_%d.json" % d.phase), FileAccess.WRITE)
	file.store_string(JSON.stringify({"frames": frames.size(), "median_ms": median, "longest_ms": longest,
			"long_frames": long, "fps": Engine.get_frames_per_second()}))
	file.close()
