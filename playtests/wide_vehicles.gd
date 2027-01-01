extends RefCounted
# PT-106 wide_vehicles. Plan 0037, R12, R15, and R16: the cars, the trucks, and the three-wheelers
# among the scooters. The test puts the vehicle that it needs on a lane (Traffic.put()); the usual
# traffic of the hour goes on round it.
# Run 1 (I ride, with the joystick): behind a mini truck on Ba Cu, and past it. No box touches me, and
# I have no bump.
# Run 2 (I walk): I stand on the line of a car, and it stops before me and sounds its horn. Then I
# go on over the street, and the car goes on too.
# Run 3: one picture of each vehicle near the eye, from the back and from the front, and one of the
# far pictures.
# Run 4: as run 1, past a xích lô and past a xe ba gác, and I meet a van on a street of about 7 m. These
# were in run 1 until 2026-12-31: when I needed two tries for the truck, that run took more than 180 s.
# The 10 minutes of the clock at three junctions are in tests/unit/test_wide_traffic.gd.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=13:30 --quality=low --traffic=some --ride
# phase: --world=vung_tau --start=ba_cu --start-time=13:30 --quality=low --traffic=some
# phase: --world=vung_tau --start=ba_cu --start-time=14:00 --quality=low --traffic=off
# phase: --world=vung_tau --start=ba_cu --start-time=13:30 --quality=low --traffic=some --ride

const Ride := preload("res://playtests/traffic_ride.gd")
const TownRide := preload("res://playtests/town_ride.gd")
const TrafficFlow := preload("res://playtests/traffic_flow.gd")
const BaiTruocRide := preload("res://playtests/traffic_ride_bai_truoc.gd")
const Rider := preload("res://scripts/playtest_rider.gd")

## The junction of Lê Lợi and Ba Cu, and the place on Ba Cu where a pass starts (m).
const START := Vector2(23, -503)
const FROM_M := 20.0
const LENGTH_M := 420.0
## A new vehicle is this far ahead of me (m).
const PUT_AHEAD := 24.0
## I ride behind it for this long (s), then I pass it.
const BEHIND_S := 7.0
const PASS_KMH := 42.0
## My speed past a xích lô (10 km/h) and a xe ba gác (14 km/h). At 42 km/h I need 17 m to stop: in 2 of 21 rides I touched a scooter that
## braked before me (2026-12-29).
const PASS_SLOW_KMH := 30.0
## When the vehicle turns into another street before I am past it, I try with a new one.
const TRIES := 3
const TURNED_OFF_M := 9.0
## Its next lanes: at most LANES_MOST, each one with its place LANE_LOOK_M (m) after its start at most LANE_FAR_M (m) from the street.
const LANES_MOST := 12
const LANE_LOOK_M := 12.0
const LANE_FAR_M := 8.0
## I am past it when it is this far behind me (m).
const PAST_M := 7.0
## The vehicles that I pass in run 1, and those of run 4.
const PASS := ["xe_tai_nho"]
const PASS_SLOW := ["xich_lo", "xe_ba_gac"]
## The street where I meet the van: its width (m), and its length (m).
const VAN_STREET := Vector2(6.4, 8.0)
const VAN_LENGTH := 90.0
## On foot: the car starts this far from me (m). It must stop in this time (s), and it keeps this gap (m).
const CAR_FROM := 45.0
const CAR_STOPS_S := 25.0
## The scooters between the car and me go round me in this time (s).
const CAR_WAITS_S := 30.0
const CAR_GAP := 0.25
## The rows of the pictures: the kind, the driver, the place ahead and to the right (m), and the paint.
const SHOWS := [
	[["xich_lo", 0, 3.6, 0.7, "#7c8a92"], ["xe_dap", 0, 6.0, -1.5, "#3f5a78"], ["xe_dap", 1, 7.5, 2.1, "#7c4a44"], ["xe_dap", 2, 11.0, 0.3, "#5a6a5c"]],
	[["xe_con_sedan", 0, 7.0, 0.9, "taxi_green"], ["xe_7_cho", 0, 13.0, 1.0, "taxi"], ["xe_con_nho", 0, 9.0, -2.1, "#8e1f1c"]],
	[["xe_ba_gac", 0, 4.6, 0.6, "#48617a"], ["xe_lam", 0, 8.6, -1.6, "#6f8b78"], ["xe_tai_nho", 0, 9.0, 1.9, "#e9e7dd"]],
	[["xe_16_cho", 0, 8.0, 0.9, "#e4e4e0"], ["xe_dien_du_lich", 0, 8.0, -2.1, "#f1f1ed"]],
	[["scooter_tay_ga_1", 0, 3.6, 0.7, "#8e2f2b", "wife"], ["dream_100", 2, 5.2, -1.0, "#7d1f24", "boy"], ["cub_50", 3, 7.4, 1.5, "#6f8fa0", "girl"],
		["dream_100", 1, 9.0, -1.2, "#2f3f5a", "friend"], ["scooter_tay_ga_1", 3, 11.0, 0.4, "#e4e2da", "schoolgirl"]],
]
## The same with their goods (R20): the kind, the driver, the place, the paint, and the name of the goods.
const GOODS := [
	[["xich_lo", 0, 4.2, 0.9, "#7c8a92", "wardrobe"], ["xich_lo", 0, 6.4, -1.5, "#7c8a92", "mattress and chairs"],
		["xich_lo", 0, 9.0, 1.4, "#7c8a92", "chickens and vegetables"], ["xich_lo", 0, 11.0, -1.6, "#7c8a92", "fish"]],
	[["xe_ba_gac", 0, 5.6, 0.7, "#48617a", "pipes"], ["xe_ba_gac", 0, 7.4, -1.9, "#83402f", "house"], ["xe_ba_gac", 0, 11.0, 1.2, "#6c7a66", "gas"]],
	[["xe_tai_nho", 0, 6.4, 1.0, "#e9e7dd", "house"], ["xe_lam", 0, 7.4, -1.6, "#6f8b78", "vegetables"], ["xe_tai_nho", 0, 12.0, -1.2, "#3c5f8c", "rice"]],
]

## What I do now, for the record of a bump.
var _what := ""


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(150.0)
	d.hold_clock()
	var route := d.road_route("Ba Cu", Vector3(START.x, 0.0, START.y), LENGTH_M + 80.0)
	if d.phase == 3:
		await _show(d, w, route)
		return
	if not await d.wait_until(func() -> bool: return w.traffic != null and w.traffic.view.built, 60.0, "the models of the traffic"):
		return
	if d.phase == 1:
		await _ride(d, w, route, PASS)
	elif d.phase == 4:
		await _ride(d, w, route, PASS_SLOW)
	else:
		await _walk(d, w, route)


## Runs 1 and 4: I ride behind each vehicle and pass it. In run 4, I meet the van too.
func _ride(d: PlaytestDriver, w: VungTau, route: PackedVector3Array, pass_these: Array) -> void:
	var player: Player = d.main().player
	var width := GeoData.asphalt_of(w.road_at(PlaytestDriver.route_point(route, 40.0)), 12.0)
	var lane := Ride._offset(route, width / 4.0)
	var bumps: Array = []
	var on_bump := func() -> void: bumps.append("%s: %s" % [_what, Ride._nearest(w, player)])
	player.bumped.connect(on_bump)
	for id: String in pass_these:
		for k in TRIES:
			if not await _pass(d, w, player, route, lane, id, k == TRIES - 1):
				break
	if d.phase == 4:
		await _meet_van(d, w, player)
	player.bumped.disconnect(on_bump)
	d.expect(bumps.is_empty(), "no bump beside the wide vehicles: %s" % [bumps])


## The vehicle with this number, or an empty dictionary.
static func _of(w: VungTau, id: int) -> Dictionary:
	for v: Dictionary in w.traffic.vehicles():
		if int(v.id) == id:
			return v
	return {}


## The number of the goods with a name, or of the persons with the rider of a motorbike, or -1.
static func _goods_of(id: String, name: String) -> int:
	var some := WideModel.goods_of(id) if WideModel.has(id) else WideModel.people_of(TrafficView.WITH)
	for i in some.size():
		if some[i].name == name:
			return i
	return -1


## Puts a vehicle on the lane at a place of the road that goes to "along"; its number, or -1. With "way", it stays on this
## street (CI, 2026-12-27: a truck turned off two times before I was past it, and the run took more than 180 s).
static func _put(w: VungTau, id: String, at: Vector3, along: Vector2, goods := -1, way := PackedVector3Array()) -> int:
	var routes := w.traffic.routes
	var best := INF
	var place := [-1, 0.0]
	for sample: Array in routes.samples_in(Vector2(at.x, at.z), 0.0, 25.0):
		var edge := int(sample[0])
		var s := float(sample[1])
		var far := routes.point_at(edge, s).distance_to(Vector2(at.x, at.z))
		if far < best and routes.tangent_at(edge, s).dot(along) > 0.8:
			best = far
			place = [edge, s]
	if int(place[0]) < 0:
		return -1
	if not way.is_empty():
		w.traffic._forced_way = [[], _lanes_along(w, id, place[0], way), false]
	var number := w.traffic.put(id, place[0], place[1], goods)
	w.traffic._forced_way = []
	return number


## The lanes for this vehicle that follow a way, after the lane "edge".
static func _lanes_along(w: VungTau, id: String, edge: int, way: PackedVector3Array) -> PackedInt32Array:
	var routes := w.traffic.routes
	var its: String = w.traffic.table.vehicles[id]["class"]
	var out := PackedInt32Array()
	for i in LANES_MOST:
		var best := LANE_FAR_M
		var next := -1
		for to in w.traffic.ways.next_of(its, edge):
			var at := routes.point_at(to, minf(routes.length(to), LANE_LOOK_M))
			var near := PlaytestDriver.route_point(way, PlaytestDriver.route_distance(way, Vector3(at.x, 0.0, at.y)))
			var far := at.distance_to(Vector2(near.x, near.z))
			if far < best:
				best = far
				next = to
		if next < 0:
			break
		out.append(next)
		edge = next
	return out


## True when the way of a wide vehicle goes past a place.
static func _comes_to(w: VungTau, id: int, at: Vector3) -> bool:
	for point in w.traffic.wide_of(id)._p:
		if point.distance_to(Vector2(at.x, at.z)) < 4.0:
			return true
	return false


## The result: true when the vehicle turned off and I try again ("last": it is my last try).
func _pass(d: PlaytestDriver, w: VungTau, player: Player, route: PackedVector3Array, lane: PackedVector3Array, id: String, last: bool) -> bool:
	var at := PlaytestDriver.route_point(lane, FROM_M)
	var next := PlaytestDriver.route_point(lane, FROM_M + 8.0)
	var along := Vector3(next.x - at.x, 0.0, next.z - at.z).normalized()
	if not await d.wait_until(func() -> bool: return Ride.place_is_free(w, at, along), 60.0, "%s: a free place for me" % id):
		return false
	await d.start_at(at, rad_to_deg(atan2(-along.x, -along.z)))
	var number := [-1]
	var ahead := PlaytestDriver.route_point(lane, FROM_M + PUT_AHEAD)
	if not await d.wait_until(func() -> bool:
			# The xe ba gác carries long pipes.
			number[0] = _put(w, id, ahead, Vector2(along.x, along.z), _goods_of(id, "pipes") if id == "xe_ba_gac" else -1, route)
			return number[0] >= 0, 60.0, "%s: a free place for the vehicle" % id):
		return false
	var my_kmh := PASS_KMH if id == "xe_tai_nho" else PASS_SLOW_KMH
	var touch := {"least": INF, "where": [], "count": 0}
	var ride: Object = Ride.new()
	var watch := func() -> void: ride._touch(w, player, touch)
	# Also for the people who cross (plan 0038, R1). Without them, I began to pass at 34 km/h with a person 6 m before me (CI run
	# 52476922298, 2026-12-29: 29 km/h into a person).
	var looks: Object = Rider.new(w, player, lane, my_kmh)
	# Behind it, as fast as it lets me. I do not begin to pass while I brake for a person: between the two rides, no hand is on the brake
	# for one picture, and in 3 of 122 rides I touched the person at 6 km/h (2026-12-31).
	var time := [0.0]
	var behind := func() -> bool:
		time[0] += w.get_process_delta_time()
		return time[0] > BEHIND_S and looks._before_people() == INF
	var most := func() -> float:
		return minf(minf(TownRide._follow_speed(w, player), BaiTruocRide._most_speed(w, player, lane)), looks._before_people())
	_what = "behind the %s" % id
	var ok := await d.ride_along(lane, LENGTH_M, my_kmh, watch, false, 60.0, behind, "", false, most)
	var v := _of(w, number[0])
	if not d.expect(ok and not v.is_empty(), "%s: I ride behind it for %.0f s" % [id, BEHIND_S]):
		return false
	await d.screenshot("behind_%s" % id)
	# Past it on its left side, when no vehicle comes toward me there.
	var past := func() -> bool:
		var now := _of(w, number[0])
		if now.is_empty():
			return true
		var rel := (now.pos as Vector3) - player.ride_middle()
		return Vector2(rel.x, rel.z).dot(Vector2(player.ride.forward().x, player.ride.forward().z)) < -PAST_M
	var rider: Object = Rider.new(w, player, lane, my_kmh)
	# What I did before the first touch, for the record of a failure.
	var before := [PackedStringArray()]
	var watch_past := func() -> void:
		watch.call()
		if touch.count > 0 and before[0].is_empty():
			before[0] = rider.trace.duplicate()
	_what = "past the %s" % id
	ok = await d.ride_along(lane, LENGTH_M, my_kmh, watch_past, false, 90.0, past, "past_%s" % id, false, rider.speed, rider.aside)
	var after := _of(w, number[0])
	var off := INF if after.is_empty() else PlaytestDriver.route_point(lane, PlaytestDriver.route_distance(lane, after.pos)).distance_to(after.pos)
	if (off > TURNED_OFF_M or not past.call()) and touch.count == 0 and not last:
		d.step("%s: %s before I was past it, I try again" % [id, "it turned into another street" if off > TURNED_OFF_M else "I came to the end of my way"])
		await _brake(d, player, lane, id, rider)
		return true
	d.expect(ok and not after.is_empty() and past.call(), "%s: I pass it (it is %.0f m beside my street)%s" % [id, off, "" if ok or rider.why.is_empty() else " (the last time that I waited: %s)" % rider.why])
	d.step("%s: at %.0f km/h; the least gap %.2f m, %d frames with a touch %s" % [
			id, (v.vel as Vector2).length() * 3.6, touch.least, touch.count, touch.where])
	if not d.expect(touch.count == 0, "%s: no box touches me: %s" % [id, touch.where]):
		for line: String in before[0]:
			d.step("  " + line)
	await _brake(d, player, lane, id, rider)
	return false


func _brake(d: PlaytestDriver, player: Player, lane: PackedVector3Array, id: String, rider: Object) -> void:
	var my_kmh := PASS_KMH if id == "xe_tai_nho" else PASS_SLOW_KMH
	# I brake. With no hand on the stick, the scooter rolled on for 20 m into the back of a slow scooter (2026-12-26).
	_what = "after the %s" % id
	# The brake of ride_along(): with the stick held down in frames of 0.25 s, I rolled back into the scooter behind me (2026-12-27).
	# The rider keeps its line: with the line of the lane, I went back behind a slow scooter that I had begun to pass, and touched it at
	# 20 km/h (day 66 of the traffic, 2026-12-29).
	var stops := func() -> float:
		rider.speed()
		return 0.0
	await d.ride_along(lane, LENGTH_M + 60.0, my_kmh, Callable(), false, 8.0,
			func() -> bool: return Vector2(player.velocity.x, player.velocity.z).length() < 0.3, "", false, stops, rider.aside)


## A van comes toward me on a street of about 7 m.
func _meet_van(d: PlaytestDriver, w: VungTau, player: Player) -> void:
	var routes := w.traffic.routes
	var ways: WideWays = w.traffic.ways
	var found := -1
	var near := INF
	for sample: Array in routes.samples_in(START, 0.0, 700.0):
		var edge := int(sample[0])
		var across := w.traffic._across(edge)
		if edge == found or routes.is_hem(edge) or routes.is_oneway(edge) or routes.back_of(edge) < 0 \
				or across < VAN_STREET.x or across > VAN_STREET.y or routes.length(edge) < VAN_LENGTH \
				or not ways.allows("van", routes.back_of(edge)):
			continue
		var far := routes.point_at(edge, 0.0).distance_to(START)
		if far < near:
			near = far
			found = edge
	if not d.expect(found >= 0, "a street of %.1f m to %.1f m with a way for a van" % [VAN_STREET.x, VAN_STREET.y]):
		return
	var line := PackedVector3Array()
	for i in int(routes.length(found)):
		var p := routes.point_at(found, float(i))
		line.append(Vector3(p.x, routes.height_at(found, float(i)), p.y))
	var along := (line[14] - line[4]).normalized()
	await d.start_at(line[4], rad_to_deg(atan2(-along.x, -along.z)))
	await d.wait_ground(120.0)
	await d.wait_seconds(2.0)
	var number := [-1]
	if not await d.wait_until(func() -> bool:
			number[0] = w.traffic.put("xe_16_cho", routes.back_of(found), 14.0, -1)
			return number[0] >= 0, 60.0, "a free place for the van"):
		return
	var touch := {"least": INF, "where": [], "count": 0}
	var ride: Object = Ride.new()
	var watch := func() -> void: ride._touch(w, player, touch)
	var passed := [false, INF]
	var met := func() -> bool:
		var v := _of(w, number[0])
		if v.is_empty() or passed[0]:
			return true
		var rel := (v.pos as Vector3) - player.ride_middle()
		passed[1] = minf(passed[1], rel.length())
		passed[0] = Vector2(rel.x, rel.z).dot(Vector2(player.ride.forward().x, player.ride.forward().z)) < 0.0 and rel.length() < 12.0
		return passed[0]
	var rider: Object = Rider.new(w, player, line, 22.0)
	var ok := await d.ride_along(line, float(line.size() - 6), 22.0, watch, false, 60.0, met, "van", false, rider.speed, rider.aside)
	d.step("the van on %s (%.1f m wide): the least gap %.2f m, %d frames with a touch %s" % [
			routes.name_of(found), w.traffic._across(found), touch.least, touch.count, touch.where])
	d.expect(ok and passed[0], "I meet the van on %s: it was %.1f m from me" % [routes.name_of(found), passed[1]])
	d.expect(touch.count == 0, "no box touches me when I meet the van: %s" % [touch.where])


## Run 2: I stand on the line of a car.
func _walk(d: PlaytestDriver, w: VungTau, route: PackedVector3Array) -> void:
	var player: Player = d.main().player
	var width := GeoData.asphalt_of(w.road_at(PlaytestDriver.route_point(route, 40.0)), 12.0)
	var lane := Ride._offset(route, width / 4.0)
	# No parked vehicle stands between the car and me, or beside us, and the car has a free place on its lane.
	var s := 100.0
	var number := [-1]
	var at := Vector3.ZERO
	var along := Vector3.FORWARD
	var horns := [0]
	var on_horn := func(_at: Vector3) -> void: horns[0] += 1
	w.traffic.car_honked.connect(on_horn)
	while s < 330.0 and number[0] < 0:
		if Rider.is_still(w, lane, s - CAR_FROM - 8.0, s + 10.0) or Rider.is_still(w, lane, s - 5.0, s + 5.0, width):
			s += 5.0
			continue
		at = PlaytestDriver.route_point(lane, s)
		var before := PlaytestDriver.route_point(lane, s - 8.0)
		along = Vector3(at.x - before.x, 0.0, at.z - before.z).normalized()
		# No side street beside me: my way to the sidewalk ended before a car that came out of it, and the car stood for me with no end
		# (on 3 of 66 days of the traffic, 2026-12-30).
		var walk := PlaytestDriver.route_point(route, s) + Vector3(-along.z, 0.0, along.x) * (width / 2.0 + Ride.CURB_M)
		if range(-2, 5).any(func(k: int) -> bool: return TrafficFlow._on_road(w.data, walk.x + along.x * k * 1.5, walk.z + along.z * k * 1.5)):
			s += 5.0
			continue
		await d.start_at(at, rad_to_deg(atan2(along.x, along.z)))
		await d.wait_seconds(3.0)
		var from := PlaytestDriver.route_point(lane, s - CAR_FROM)
		var start := Time.get_ticks_msec()
		while number[0] < 0 and Time.get_ticks_msec() - start < 12000:
			number[0] = _put(w, "xe_con_sedan", from, Vector2(along.x, along.z))
			# 2026-12-27, 6 of 28 runs: the car turned into another street before it came to me. I take one that comes to me.
			if number[0] >= 0 and not _comes_to(w, number[0], at):
				w.traffic._remove(w.traffic._cars[number[0]])
				number[0] = -1
			await d.wait_frames(1)
		if number[0] < 0:
			s += 15.0
	if not d.expect(number[0] >= 0, "a place on Ba Cu with no parked vehicle and with a free place for the car"):
		return
	d.step("I stand %.0f m along Ba Cu" % s)
	var right := Vector3(-along.z, 0.0, along.x)
	# I go to the line of the car: its middle is not on the middle of the lane.
	var touch := {"least": INF, "where": [], "count": 0}
	var ride: Object = Ride.new()
	var watch := func() -> void: ride._touch(w, player, touch)
	var tree := d.main().get_tree()
	tree.process_frame.connect(watch)
	var stops := await d.wait_until(func() -> bool:
			# A wide vehicle of the usual traffic can come before my car. Then that one stops before me.
			for one: Traffic._Vehicle in w.traffic._wide:
				if one.wide.waits_for_me and one.wide.heading.dot(Vector2(along.x, along.z)) > 0.9 and absf(one.wide.speed) < 0.2 and one.at.distance_to(Vector2(player.global_position.x, player.global_position.z)) < 9.0:
					number[0] = one.id
			var v := _of(w, number[0])
			return not v.is_empty() and (v.vel as Vector2).length() < 0.2 and (v.pos as Vector3).distance_to(player.global_position) < 9.0,
			CAR_STOPS_S, "the car stops before me")
	await d.screenshot("car_stops")
	# A scooter can stand between the car and me, and wait for me (CI run 52069735237, 2026-12-27: no horn in 6 s). It goes round me,
	# and then the car waits for me.
	await d.wait_until_game(func() -> bool:
			var car: WideVehicle = w.traffic.wide_of(number[0])
			return horns[0] > 0 or car != null and car.waits_for_me and car.speed < Traffic.HORN_SLOW, CAR_WAITS_S, "the car waits for me")
	# A scooter that goes round me can sound its horn first. Then the car sounds its horn HORN_GAP later (plan 0032, Q7).
	await d.wait_until_game(func() -> bool: return horns[0] > 0, 3.0 + Traffic.HORN_GAP, "the car sounds its horn")
	d.step("the car: the least gap %.2f m, %d frames with a touch %s, %d horns" % [touch.least, touch.count, touch.where, horns[0]])
	d.expect(stops and touch.count == 0 and touch.least > CAR_GAP, "the car stops at least %.2f m before me: %.2f m" % [CAR_GAP, touch.least])
	# Over the other half of the street, to the sidewalk; the car goes on behind me.
	var stood: Vector3 = _of(w, number[0]).get("pos", at)
	var other := PlaytestDriver.route_point(route, s) + right * (width / 2.0 + Ride.CURB_M)
	# A tree or a pole can stand at the curb, and at some corners the sidewalk is too high for a step (0.34 m at a hẻm of Ba Cu,
	# 2026-12-28): I take the nearest way that is free.
	for side: float in [0.0, 1.5, 3.0, 4.5]:
		var to := other + along * side - player.global_position
		if not player.test_move(player.global_transform.translated(Vector3.UP * Player.STEP_HEIGHT), Vector3(to.x, 0.0, to.z)):
			other += along * side
			break
	var ok := await d.stick_straight(Vector3(other.x, at.y, other.z))
	d.expect(ok, "I go on to the sidewalk")
	d.expect(await d.wait_until(func() -> bool:
			var v := _of(w, number[0])
			return v.is_empty() or (v.pos as Vector3).distance_to(stood) > 10.0, 30.0, "the car goes on"), "the car goes on when I am away")
	tree.process_frame.disconnect(watch)
	w.traffic.car_honked.disconnect(on_horn)
	d.expect(touch.count == 0, "no box touches me on foot: %s" % [touch.where])


## Run 3: the pictures of each vehicle, from 3.6 m to 13 m, and of the far pictures.
func _show(d: PlaytestDriver, w: VungTau, route: PackedVector3Array) -> void:
	var a := PlaytestDriver.route_point(route, 60.0)
	var f := (PlaytestDriver.route_point(route, 72.0) - a).normalized()
	var right := Vector3(-f.z, 0.0, f.x)
	await d.start_at(a - f * 2.0, rad_to_deg(atan2(-f.x, -f.z)))
	await d.wait_seconds(3.0)
	var view := TrafficView.new()
	w.add_child(view)
	view.setup()
	var shows := SHOWS + GOODS
	for i in shows.size() + 2:
		var far := i >= shows.size()
		var all: Array = []
		for one: Array in (SHOWS if i == shows.size() else GOODS):
			all += one
		for turned in 2:
			var list: Array = []
			var rows: Array = shows[i] if not far else all
			for k in rows.size():
				var row: Array = rows[k]
				var ahead: float = float(row[2]) if not far else 14.0 + 3.4 * (k / 2)
				var beside: float = float(row[3]) if not far else (-2.2 if k % 2 == 0 else 2.2)
				var p := a + f * ahead + right * beside
				p.y = w.ground_height(p.x, p.z)
				var h := f if turned == 0 else (-f + right * 0.35).normalized()
				var paint := Color(1.0, 1.0, 1.0, 0.8)
				if str(row[4]) == "taxi_green":
					paint = Color(1.0, 1.0, 1.0, 0.6)
				elif str(row[4]).begins_with("#"):
					paint = Color(str(row[4]))
				var goods := _goods_of(row[0], row[5]) if row.size() > 5 else -1
				d.expect(row.size() < 6 or goods >= 0, "%s has the goods or the persons \"%s\"" % [row[0], row[-1]])
				list.append({"kind": TrafficView.VEHICLES.find(row[0]), "rider": int(row[1]), "paint": paint, "goods": goods, "with": goods,
						"at": Transform3D(Basis(Vector3.UP.cross(h), Vector3.UP, h), p), "wheel": 220.0 * k})
			for frame in 4:
				view.show_vehicles(list, d.viewport().get_camera_3d().global_position, "low", -1, 0 if far else 5)
				await d.wait_frames(1)
			var name := "%s_%s" % [("far" if i == shows.size() else "far_goods") if far else str((rows[0] as Array)[0]) + ("_goods" if (rows[0] as Array).size() > 5 else ""), "back" if turned == 0 else "front"]
			await d.screenshot(name)
			d.expect_not_flat(name)
	for id: String in PASS + PASS_SLOW + ["xe_16_cho", "xe_con_sedan", "xe_con_nho", "xe_7_cho", "xe_lam", "xe_dap", "xe_dien_du_lich"]:
		d.expect(WideModel.has(id), "%s has its light file" % id)
	view.queue_free()
