extends RefCounted
# PT-111 taxi. Plan 0038, R8 to R10: a group waits for a taxi at the curb.
# Run 1 (Bãi Sau, 17:00): I stand near a group. The first taxi has guests and goes past. The second one stops,
# the people go in, and it drives away. The traffic goes around it, and nothing touches anything.
# Run 2: the family of six talks with the driver of a small taxi. I listen to the end, and the taxi drives away a little lower.
# Run 3: two groups go to one taxi, and one of them gets it. I stand in front of the taxi: it waits for me, and
# nothing touches me. Then I step aside, and it goes.
# Run 4: I ride past a taxi that stands.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --part=guests
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --part=family
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --part=two
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --ride --part=ride

const Ride := preload("res://playtests/traffic_ride.gd")
## Near these points: Thùy Vân (Bãi Sau), and a hotel street.
const PLACES := {"guests": Vector2(2300.0, 40.0), "family": Vector2(2300.0, 40.0), "two": Vector2(2300.0, 40.0), "ride": Vector2(2300.0, 40.0)}

var _taxis: TaxiGroups
var _touch := {"least": INF, "where": [], "count": 0}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	var part := GameState.arg_value("part")
	_taxis = w.town.taxi_groups
	if not d.expect(_taxis != null, "the groups are there"):
		return
	# Only my group: no other one comes.
	_taxis._wait = INF
	var i := _nearest(PLACES[part])
	var place: Dictionary = _taxis.places[i]
	var group := Vector2(place.group[0], place.group[2])
	var road := Vector2(place.group[3], place.group[4])
	var along := Vector2(place.car[3], place.car[4])
	# I stand on the sidewalk behind the group, and look at the street.
	var me := group - along * 6.0 - road * 0.6
	w.town.prepare_at(_ground(w, group), TownField.range_end)
	if part == "ride":
		await _ride_past(d, w, i, group, along)
		return
	await d.start_at(_ground(w, me), rad_to_deg(atan2(-(along + road * 0.35).x, -(along + road * 0.35).y)))
	await d.wait_ground(120.0)
	await d.wait_seconds(6.0)
	var kind: String = {"guests": "group", "family": "family", "two": "two"}[part]
	if not d.expect(_taxis.start(i, kind, part == "guests"), "a group comes to the place on %s" % place.street):
		return
	_taxis.groups[0].call = 3.0
	var g: Dictionary = _taxis.groups[0]
	d.step("%s: %d people of the first group, %d of the second" % [part, g.first.size(), g.second.size()])
	var player: Player = d.main().player
	var ride: Object = Ride.new()
	var tree := d.main().get_tree()
	tree.process_frame.connect(func() -> void: ride._touch(w, player, _touch))
	await d.wait_seconds(1.5)
	await d.screenshot("%s_waits" % part)
	if part == "guests":
		var past := await d.wait_until_game(func() -> bool: return int(g.taxi) >= 0 and float(g.get("near", INF)) < 25.0, 60.0, "a taxi with guests comes")
		d.expect(past, "a taxi with guests comes")
		await d.screenshot("the_taxi_with_guests")
		d.expect(await d.wait_until_game(func() -> bool: return not bool(g.guests), 30.0, "it goes past"), "it does not stop")
	d.expect(await d.wait_until_game(func() -> bool: return int(g.state) in [TaxiGroups.TALKS, TaxiGroups.WALK], 90.0, "a taxi stops"), "a taxi stops at the curb")
	var taxi: WideVehicle = w.traffic.wide_of(g.taxi)
	if taxi == null:
		return
	d.expect(not w.traffic.routes.on_road(taxi.pos + Vector2(-taxi.heading.y, taxi.heading.x) * (taxi.size.x / 2.0 + 0.6)), "it stands at the curb")
	await d.screenshot("%s_the_taxi_stops" % part)
	if part == "family":
		await d.wait_until_game(func() -> bool: return int(g.line) >= 2, 40.0, "the talk")
		await d.screenshot("the_family_talks")
		d.expect(await d.wait_until_game(func() -> bool: return int(g.state) == TaxiGroups.WALK, 60.0, "the end of the talk"), "the talk comes to its end")
		d.expect(_taxis.lines == ["taxi.talk.1", "taxi.talk.2", "taxi.talk.3", "taxi.talk.4", "taxi.talk.5", "taxi.talk.6"],
				"I hear the six lines: %s" % [_taxis.lines])
	await d.wait_seconds(2.5)
	await d.screenshot("%s_they_go_in" % part)
	var stood := taxi.pos
	if part == "two":
		# I stand in front of the taxi.
		var front := taxi.pos + taxi.heading * (taxi.size.z / 2.0 + 1.6)
		await d.start_at(_ground(w, front), rad_to_deg(atan2(taxi.heading.x, taxi.heading.y)))
		await d.wait_until_game(func() -> bool: return int(g.state) == TaxiGroups.AWAY, 60.0, "they are in")
		d.expect(g.second.size() >= 1, "the other group waits for the next taxi")
		await d.wait_seconds(8.0)
		d.expect(taxi.pos.distance_to(stood) < 1.4, "it waits for me: it went %.2f m" % taxi.pos.distance_to(stood))
		await d.screenshot("i_stand_in_front")
		await d.start_at(_ground(w, front - Vector2(taxi.heading.y, -taxi.heading.x) * -3.4), rad_to_deg(atan2(-road.x, -road.y)))
	else:
		d.expect(await d.wait_until_game(func() -> bool: return int(g.state) == TaxiGroups.AWAY, 60.0, "all are in the taxi"), "all of the first group go in")
		d.expect(g.first.is_empty(), "nobody of the first group stands there")
	d.expect(await d.wait_until_game(func() -> bool: return taxi.pos.distance_to(stood) > 6.0, 60.0, "the taxi drives away"), "the taxi drives away")
	if part == "family":
		d.expect(taxi.low > 0.04, "it stands %.2f m lower" % taxi.low)
	if part != "two":
		# At once: it drives away while a drag of the finger turns the view (CI run 52883275585, 2026-12-31: more than 5 s).
		d.turn_now(_ground(w, taxi.pos) + Vector3.UP)
		await d.wait_frames(2)
	await d.screenshot("%s_away" % part)
	d.step("%s: the least gap to me %.2f m, %d frames with a touch %s" % [part, _touch.least, _touch.count, _touch.where])
	d.expect(_touch.count == 0, "nothing touches me")


## Run 4: the taxi stands, and I come from behind on my scooter and pass it.
func _ride_past(d: PlaytestDriver, w: VungTau, i: int, group: Vector2, along: Vector2) -> void:
	var place: Dictionary = _taxis.places[i]
	var car := Vector2(place.car[0], place.car[2])
	var left := Vector2(along.y, -along.x)
	var back := car - along * 34.0
	await d.start_at(_ground(w, back), rad_to_deg(atan2(-along.x, -along.y)))
	await d.wait_ground(120.0)
	await d.wait_seconds(4.0)
	if not d.expect(_taxis.start(i, "group"), "a group comes"):
		return
	_taxis.groups[0].call = 0.5
	var g: Dictionary = _taxis.groups[0]
	if not d.expect(await d.wait_until_game(func() -> bool: return int(g.state) == TaxiGroups.WALK, 90.0, "a taxi stops"), "a taxi stops at the curb"):
		return
	var player: Player = d.main().player
	var ride: Object = Ride.new()
	d.main().get_tree().process_frame.connect(func() -> void: ride._touch(w, player, _touch))
	var taxi: WideVehicle = w.traffic.wide_of(g.taxi)
	var line := PackedVector3Array()
	for s: float in [0.0, 14.0, 24.0, 40.0, 50.0, 70.0]:
		var side := 0.0 if s < 20.0 or s > 45.0 else taxi.size.x / 2.0 + 1.1
		line.append(_ground(w, back + along * s + left * side))
	d.expect(await d.ride_along(line, 15.0), "I ride past the taxi")
	d.step("ride: the least gap %.2f m, %d frames with a touch %s" % [_touch.least, _touch.count, _touch.where])
	d.expect(_touch.count == 0, "I touch nothing")
	await d.screenshot("past_the_taxi")


func _nearest(at: Vector2) -> int:
	var best := 0
	for i in _taxis.places.size():
		var a := Vector2(_taxis.places[i].group[0], _taxis.places[i].group[2])
		var b := Vector2(_taxis.places[best].group[0], _taxis.places[best].group[2])
		if a.distance_to(at) < b.distance_to(at):
			best = i
	return best


static func _ground(w: VungTau, p: Vector2) -> Vector3:
	return Vector3(p.x, w.ground_height(p.x, p.y), p.y)
