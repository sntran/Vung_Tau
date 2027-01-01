extends RefCounted
# PT-112 sidewalk_riders. Plan 0038, R11: at 17:00 a taxi stops on Ba Cu, and scooters behind it go past it on the sidewalk.
# Run 1: I stand on the other side of the street. At least one scooter goes over the sidewalk and comes back to the road. It
# touches nobody and no thing.
# Run 2: I stand on the sidewalk in the way of the first one: it stops before me. Then I go to the wall, and it goes on.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=town --shade=on --part=look
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=town --shade=on --part=stand

const Ride := preload("res://playtests/traffic_ride.gd")
const NEAR := Vector2(60, -560)
const STREET := "Ba Cu"
## At most so many taxis stop, each for STOP_S (s), until a scooter goes over the sidewalk.
const TAXIS := 8
const STOP_S := 45.0
## A taxi that no scooter waits behind for so long (s) goes on, and the next one comes: the traffic comes in groups.
const NOBODY_S := 25.0
## When nobody came to the taxi for BRING_S (s), I put a scooter on its lane, one of BRING_M (m) behind it: the traffic comes in groups,
## and two taxis stood with no scooter behind them until the time of the run was over (2026-12-29).
const BRING_S := 5.0
const BRING_M: Array[float] = [40.0, 32.0, 26.0]
## It rides this part of the half width of the lane from the middle to the curb. In the middle of the lane there is room beside the
## taxi: CI run 52851422216 (2026-12-31): none of the nine scooters that I brought waited behind it, and the run took more than 300 s.
const BRING_AT := 0.5
## A vehicle goes on for at most this time (s) in one frame (TownSim: max_dt). This test counts the time in which the vehicles go: on a
## slow computer the clock goes faster than they do.
const FRAME_MOST_S := 0.4
## The game goes this much faster while I wait for the taxi and for the first scooter behind it: a run needed up to 169 s of the game,
## and a slow computer needs two seconds for each of them (a run stops after 300 s).
const WAIT_SCALE := 2.0
## A rider who goes to the sidewalk is on it after this time, or gave up (s).
const UP_S := 20.0

var _place := {}
var _least := {"vehicle": INF, "person": INF, "thing": INF, "me": INF}
var _where := {}
var _fast := 0.0
var _high := 0.0
var _riders := {}
## Why a rider who waited for more than 4 s did not go up.
var _whys := {}
var _longest := 0.0
var _waited := 0.0
var _stood := false
var _brought := 0
## The time in which the vehicles went (s), see FRAME_MOST_S.
var _time := 0.0
var _clock := 0.0
var _touch := {"least": INF, "where": [], "count": 0}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	var part := GameState.arg_value("part")
	w.town.prepare_at(_ground(w, NEAR), TownField.range_end)
	if w.town.taxi_groups != null:
		w.town.taxi_groups._wait = INF
	await d.start_at(_ground(w, NEAR), 0.0)
	await d.wait_ground(120.0)
	await d.wait_seconds(6.0)
	_place = await _find(d, w)
	if not d.expect(not _place.is_empty(), "a sidewalk on %s with a free way of 1.2 m and shops" % STREET):
		return
	var at: Vector2 = _place.at
	var out: Vector2 = _place.out
	var along: Vector2 = _place.along
	var me := at - out * (w.traffic.routes.half_of(_place.edge) * 3.0 + 1.2) - along * 5.0
	await d.start_at(_ground(w, me), rad_to_deg(atan2(-out.x, -out.y)))
	await d.wait_seconds(4.0)
	var player: Player = d.main().player
	var ride: Object = Ride.new()
	d.main().get_tree().process_frame.connect(func() -> void:
		_time += minf(w.traffic.clock - _clock, FRAME_MOST_S)
		_clock = w.traffic.clock
		ride._touch(w, player, _touch)
		_look(w, player))
	var taxis := 0
	while taxis < TAXIS and (w.traffic.sidewalk_rides == 0 or part == "stand" and not _stood):
		taxis += 1
		d.set_time_scale(WAIT_SCALE)
		var id: int = w.traffic.call_taxi(_place.edge, _place.s, true, -player.head.global_basis.z)
		if id < 0:
			await d.wait_seconds(3.0)
			continue
		var taxi: WideVehicle = w.traffic.wide_of(id)
		if taxi == null:
			continue
		var called := _time
		while not taxi.halted and _time - called < 60.0 and w.traffic.wide_of(id) == taxi:
			await d.wait_seconds(1.0)
			if OS.get_environment("TRACE") != "":
				d.step("%.0f s: the taxi is %.0f m away: %s" % [_time - called, taxi.pos.distance_to(at), _why(w, id)])
		if not taxi.halted:
			d.step("taxi %d did not stop at its place in %.0f s" % [taxis, _time - called])
			# Or it comes later, stands there, and each next one waits behind it (day 72 of the traffic).
			TaxiGroups.let_go(w.traffic, id)
			continue
		if part == "look" and taxis == 1:
			await d.screenshot("the_taxi_stops")
		var stopped := _time
		_waited = stopped
		var brought: Array[float] = [stopped]
		await d.wait_until_game(func() -> bool:
			if _time - maxf(_waited, brought[0]) > BRING_S and _bring(w):
				brought[0] = _time
				_brought += 1
			return _time - stopped > STOP_S or _time - _waited > NOBODY_S or _one_up(w) != null, STOP_S * 3.0, "a scooter goes up")
		d.set_time_scale(1.0)
		if _one_up(w) != null:
			if part == "stand":
				await _stand(d, w)
			else:
				await _pictures(d, w)
			# The one that I looked at comes back. Others can follow it for as long as the taxi stands.
			await d.wait_until_game(func() -> bool: return w.traffic.sidewalk_rides > 0, 30.0, "it comes back")
			for v: Traffic._Vehicle in w.traffic._on_sidewalk:
				if v.ride != null and v.ride.waits > 0.0:
					d.step("%d waits for %.0f s at %.1f m of %.1f m (the sidewalk from %.1f m to %.1f m), at %s: %s" % [
							v.id, v.ride.waits, v.ride.at, v.ride.length(), v.ride.up, v.ride.down, v.at.snappedf(0.1), _stops_for(w, v.ride)])
		taxi.go_on()
		if not _whys.is_empty():
			d.step("who waited and did not go up: %s" % "; ".join(_whys.values()))
		d.step("taxi %d stood %.0f s: %d scooters went past on the sidewalk, the longest wait behind it %.1f s, I brought %d" % [taxis, _time - stopped, w.traffic.sidewalk_rides, _longest, _brought])
		await d.wait_seconds(4.0)
	d.set_time_scale(1.0)
	d.step("the least gap of a rider on the sidewalk: to a vehicle %.2f m, to a person %.2f m, to a thing %.2f m, to me %.2f m %s; the most speed %.1f km/h, %.2f m over the road" % [
			_least.vehicle, _least.person, _least.thing, _least.me, _where, _fast * 3.6, _high])
	d.expect(w.traffic.sidewalk_rides > 0, "a scooter goes over the sidewalk and comes back")
	if part == "stand":
		d.expect(_stood, "I stood in the way of a scooter on the sidewalk")
	d.expect(_least.vehicle > -0.02 and _least.person > 0.0 and _least.thing > -0.02 and _least.me > 0.0, "it touches nobody and no thing")
	d.expect(_fast < 10.0 / 3.6 + 0.05, "at most 10 km/h")
	d.expect(_touch.count == 0, "nothing touches me")


## A place on the street where a taxi can stop, with a free way beside it: {"edge", "s", "at", "along", "out", "way"}.
func _find(d: PlaytestDriver, w: VungTau) -> Dictionary:
	var routes: TrafficRoutes = w.traffic.routes
	var found := {}
	var looked := 0
	var free := 0
	var seen := {}
	for sample: Array in routes.samples_in(NEAR, 0.0, 120.0):
		var edge := int(sample[0])
		var s := snappedf(float(sample[1]), 6.0)
		if seen.has(Vector2(edge, s)) or routes.name_of(edge) != STREET or not w.traffic.ways.allows("car", edge) \
				or s < 16.0 or s > routes.length(edge) - 18.0:
			continue
		seen[Vector2(edge, s)] = true
		var along := routes.tangent_at(edge, s)
		var out := Vector2(-along.y, along.x)
		looked += 1
		var back := routes.point_at(edge, s - 6.0)
		var way: Dictionary = await w.town.people.ride_way(back + out * routes.half_of(edge), out)
		if way.is_empty():
			continue
		var taxi := [routes.point_at(edge, s) + out * 1.8, along, Vector2(1.8, 4.7)]
		if SidewalkRide.make(routes, edge, s - 7.0, routes.point_at(edge, s - 7.0), along, way, [taxi]) == null:
			continue
		free += 1
		if found.is_empty() or routes.point_at(edge, s).distance_to(NEAR) < (found.at as Vector2).distance_to(NEAR):
			found = {"edge": edge, "s": s, "at": routes.point_at(edge, s), "along": along, "out": out, "way": way}
	d.step("%d of %d places on %s have room for a scooter on the sidewalk" % [free, looked, STREET])
	return found


## Puts a scooter behind the taxi, on its lane or on the lane before it: one of those that wait there (35 % of the riders, data/traffic.json).
## False: there is no room now.
func _bring(w: VungTau) -> bool:
	var routes: TrafficRoutes = w.traffic.routes
	while not Traffic.is_of_part(w.traffic._next_id, float(w.traffic.table.sidewalk.waits)):
		w.traffic._next_id += 1
	for back in BRING_M:
		var s := float(_place.s) - back
		if s > 2.0:
			if w.traffic.put("cub_50", _place.edge, s, -2, BRING_AT) >= 0:
				return true
			continue
		for sample: Array in routes.samples_in(routes.point_at(_place.edge, 0.0), 0.0, 8.0):
			var lane := int(sample[0])
			if routes.next_of(lane).has(_place.edge) and routes.name_of(lane) == STREET and w.traffic.put("cub_50", lane, routes.length(lane) + s, -2, BRING_AT) >= 0:
				return true
	return false


## What a vehicle waits for, and the vehicle in its way, and so on (TRACE=1).
func _why(w: VungTau, id: int) -> String:
	var out := ""
	for k in 5:
		var v: Traffic._Vehicle = w.traffic._cars.get(id)
		if v == null:
			break
		out += "%s %d at %s on %d (%.1f m), %.1f m/s, stands %.0f s" % [TrafficView.VEHICLES[v.kind], id, v.at.snappedf(0.1), v.edge, v.s, v.speed, v.stands]
		if v.wide == null:
			break
		out += " (%s) <- " % v.wide.last_why
		id = v.wide.blocker
	return out


## Each frame: the gaps of the riders on the sidewalk.
func _look(w: VungTau, player: Player) -> void:
	for v: Traffic._Vehicle in w.traffic._cars.values():
		if v.behind > 0.0 and _place.at.distance_to(v.at) < 25.0:
			_longest = maxf(_longest, v.behind)
			_waited = _time
			if v.behind > 4.0 and v.ride == null and not _whys.has(v.id):
				var beside: Dictionary = w.traffic._ways_beside.get(v.behind_id, {})
				_whys[v.id] = "%d at %.1f m, %.1f m to the side, %s: %s" % [v.id, v.s - float(_place.s), v.place, beside.get("way", {}).get("line", []).size(),
						SidewalkRide.last_why]
	for v: Traffic._Vehicle in w.traffic._on_sidewalk:
		if v.ride == null or not v.ride.is_on_walk():
			continue
		_riders[v.id] = true
		_fast = maxf(_fast, v.vel.length())
		_high = maxf(_high, v.y_now - w.traffic.routes.height_at(v.edge, v.s))
		for other: Traffic._Vehicle in w.traffic._cars.values():
			if other != v:
				_note("vehicle", WideVehicle.box_gap(v.at, v.h_now, SidewalkRide.BOX, other.at, other.h_now, Vector2(other.size.x, other.size.z)), v)
		for person: Array in w.town.people.near(v.at, 6.0):
			_note("person", SidewalkRide.circle_gap(v.at, v.h_now, person[0], 0.2), v)
		for thing: Array in _place.way.things:
			_note("thing", SidewalkRide.circle_gap(v.at, v.h_now, thing[0], thing[1]), v)
		_note("me", SidewalkRide.circle_gap(v.at, v.h_now, Vector2(player.global_position.x, player.global_position.z), Player.RADIUS), v)


func _note(what: String, gap: float, v: Traffic._Vehicle) -> void:
	if gap < _least[what]:
		_least[what] = gap
		if gap < 0.1:
			_where[what] = "%d at %s" % [v.id, v.at]


## The first rider on the sidewalk, or null. One that is still on the road, or has only its front wheel at the curb, can give up its way when
## somebody stands in it. CI run 52725311410 (2026-12-30): the first rider did so, and the test waited 30 s for it to come back.
func _one_up(w: VungTau) -> Traffic._Vehicle:
	for v: Traffic._Vehicle in w.traffic._on_sidewalk:
		if v.ride != null and v.ride.at > v.ride.up:
			return v
	return null


func _pictures(d: PlaytestDriver, w: VungTau) -> void:
	var v := _one_up(w)
	var ride := v.ride
	# From the sidewalk, at the side of the houses, 4 m past the place where it comes down.
	var end: Array = ride.pose(ride.down)
	var eye := (end[0] as Vector2) + (end[1] as Vector2) * 4.0 + (_place.out as Vector2) * 1.4
	for name: String in ["goes_up", "on_the_sidewalk", "past_the_taxi"]:
		await d.fly_to(_ground(w, eye) + Vector3.UP * 1.5, _ground(w, v.at) + Vector3.UP * 0.8)
		await d.screenshot(name)
		await d.wait_seconds(1.6)
	d.fly_end()


## I stand in its way on the sidewalk. It stops before me, and it goes on when I am away. One that is still on the road, with somebody
## in front of it, can give up its way (2026-12-28, day 54 of the traffic): I wait for one that is on the sidewalk.
func _stand(d: PlaytestDriver, w: VungTau) -> void:
	var v: Traffic._Vehicle = null
	var from := _time
	while v == null and _time - from < UP_S:
		for one: Traffic._Vehicle in w.traffic._on_sidewalk:
			if one.ride != null and one.ride.at > one.ride.up and one.ride.at < one.ride.down - 3.0:
				v = one
		if v == null:
			await d.wait_frames(1)
	if v == null:
		d.step("nobody came up to the sidewalk in %.0f s" % UP_S)
		return
	_stood = true
	var ride := v.ride
	var far := clampf(ride.at + 6.0, ride.up + 1.5, ride.down)
	var spot: Array = ride.pose(far)
	var out: Vector2 = _place.out
	await d.start_at(_ground(w, spot[0]), rad_to_deg(atan2((spot[1] as Vector2).x, (spot[1] as Vector2).y)))
	d.expect(await d.wait_until_game(func() -> bool: return ride.waits > 3.0, 30.0, "it waits for me"), "a scooter on the sidewalk stops before me")
	d.turn_now(_ground(w, v.at) + Vector3.UP)
	await d.wait_frames(2)
	await d.screenshot("it_waits_for_me")
	await d.start_at(_ground(w, _place.at - out * (w.traffic.routes.half_of(_place.edge) * 3.0 + 1.2)), rad_to_deg(atan2(-out.x, -out.y)))
	if not d.expect(await d.wait_until_game(func() -> bool: return ride.is_done() or v.ride != ride and ride.at > ride.down, 40.0, "it goes on"), "it goes on when I am away"):
		d.step("%d stops for %s; it is at %.1f m of %.1f m (up at %.1f, down at %.1f), waits %.1f s, in the traffic %s, on this way %s" % [v.id, _stops_for(w, ride),
				ride.at, ride.length(), ride.up, ride.down, ride.waits, w.traffic._cars.has(v.id), v.ride == ride])
		await d.start_at(_ground(w, v.at - v.h_now * 5.0), rad_to_deg(atan2(-v.h_now.x, -v.h_now.y)))
		await d.wait_frames(2)
		await d.screenshot("why_it_waits")


## Who or what stands in the way of a rider on the sidewalk.
static func _stops_for(w: VungTau, ride: SidewalkRide) -> String:
	if ride.stops_for.is_empty():
		return "nothing"
	var at: Vector2 = ride.stops_for[0]
	for v: Traffic._Vehicle in w.traffic._cars.values():
		if v.at.distance_to(at) < 0.05:
			return "vehicle %d (%s) at %s, %.1f m/s" % [v.id, v.kind, at.snappedf(0.1), v.vel.length()]
	for p in w.town.people.people:
		var place: Vector3 = (p.model as Node3D).position
		if Vector2(place.x, place.z).distance_to(at) < 0.6:
			var beside: PackedStringArray = []
			for v: Traffic._Vehicle in w.traffic._cars.values():
				if v.at.distance_to(at) < 5.0:
					beside.append("%s at %s, %.1f m/s" % [v.kind, v.at.snappedf(0.1), v.vel.length()])
			return "a person at %s: stand %s, let %s, aside %.2f, no side %.1f s, now %.2f m/s, sign %s, pass %s, the way %s, on the road %s (it waits %.1f s, around %.2f); near it: %s" % [
					at.snappedf(0.1), p.stand, p.get("off", "-"), p.aside, p.get("no_side", 0.0), p.now, p.get("sign", "-"), p.get("pass", "-"), p.get("way", "-"),
					p.get("on_road", false), p.get("wait", 0.0), p.get("around", 0.0), "; ".join(beside)]
	return "a body at %s with the velocity %s (I am at %s)" % [at.snappedf(0.1), ride.stops_for[3], w.traffic._step_player.snappedf(0.1)]


static func _ground(w: VungTau, p: Vector2) -> Vector3:
	return Vector3(p.x, w.ground_height(p.x, p.y), p.y)
