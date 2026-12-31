extends RefCounted
## The rider and the walker of a play test in the traffic (plan 0037, R15). They do what a person does: the rider goes past a
## slow vehicle on its left side when nobody comes there, and the walker goes around a vehicle that stands in the way.
## PlaytestDriver.ride_along() asks aside(), and PlaytestDriver.stick_along() asks walk_target().

const TownRide := preload("res://playtests/town_ride.gd")
const BaiTruocRide := preload("res://playtests/traffic_ride_bai_truoc.gd")

## The rider goes past a wide vehicle that is slower than SLOW_PART of the speed that the rider wants.
const SLOW_PART := 0.75
const LOOK_M := 30.0
## The free width between the rider and the vehicle (m), and how fast the line goes to the side (m/s).
const FREE_M := 0.6
const SIDE_SPEED := 1.8
## The rider goes back to the lane when the vehicle is so far behind (m).
const PAST_M := 4.0
## No start of a pass before a bend: the way is straight for so many m.
const STRAIGHT_M := 40.0
const STRAIGHT_RAD := 0.2
## The rider goes past behind a scooter that is so much faster than the slow vehicle (m/s).
const FASTER := 1.5
const HALF := Player.RIDE_RADIUS
## A wide vehicle turns out of my street when its heading is so far from the direction of the street (the sine). A person does not
## go past it then. PT-106 and PT-99, 2026-12-26: a truck turned to the left, and the rider went to the left with it, out of the way.
const TURNS := 0.15
## A wide vehicle goes across my way when its heading is so far from my direction (the sine).
const ACROSS := 0.5
## The rider waits so far behind a parked vehicle (m): nearer, the scooter has no room to turn out.
const STAND_M := 8.0
## The rider looks PEOPLE_M ahead for people who cross, and keeps PEOPLE_GAP to the side of them (m).
const PEOPLE_M := 25.0
const PEOPLE_GAP := 1.1
## I stop this far before a scooter that stands in my way (m; _before_standing()).
const STAND_GAP_M := 2.0
## I slow down for it so (m/s²).
const STAND_BRAKE := 3.0
## A scooter that comes toward me brakes with this (m/s²): 5.6 in the record of PT-91, 2026-12-30.
const ITS_BRAKE := 6.0
const STANDS_LONG_S := 1.5
## I push my scooter back after WAITS_S behind a scooter that cannot turn out, for BACK_S (s; _goes_back()).
const WAITS_S := 8.0
const BACK_S := 3.0
## The same with the front wheel at the corner of a vehicle that is parked. PT-99, 2026-12-28 (Nguyễn An Ninh, day 52 of the traffic): a
## scooter came from behind when I wanted to go past a parked car, I stopped too near it, and I stood there to the end.
const WAITS_PARKED_S := 2.0
const BACK_PARKED_S := 6.0
## A two-wheeler that comes toward me: I look so far ahead for it, and I want so much room beside it (m).
const MAKE_ROOM_M := 14.0
const MAKE_ROOM := 0.5
## The room beside a vehicle that stands, when I go past it at the speed of a walk (m).
const SLOW_FREE_M := 0.15

## The rider also goes past a bicycle that is slower than this (m/s). 2026-12-27: on day 8 the rider stayed 300 m behind one at
## 10 km/h, and the part of the ride took more than 170 s.
const SLOW_BIKE := 4.5
## See beside() (m).
const BESIDE_M := 0.3
const BESIDE_BIKE_M := 0.5

var w: VungTau
var player: Player
var route: PackedVector3Array
## The speed that the rider wants (m/s).
var wants := 10.0
## How far the line of the rider is to the left of the route (m), and how many vehicles it went past.
var out := 0.0
var passed := 0
## Against the stream: how far to the left of the route the rider goes when nothing is in the way (m).
var keeps := 0.0
var _id := -1
## Why the rider waited behind the vehicle the last time, for the record of a failure.
var why := ""
## After CREEP_AFTER_S (s) at a slow speed, I push on at CREEP (m/s) when no vehicle comes nearer than CREEP_GAP (m) (_creeps()).
const CREEP := 1.0
const CREEP_AFTER_S := 2.0
const CREEP_GAP := 0.25
const CREEP_LOOK_M := 9.0
var _slow_from := 0.0
## I push on, and I do not come CREEP_LEAST_M far in CREEP_AFTER_S: a corner of a car is at my wheel. For CREEP_REST_S I stand, and
## then I push my scooter back (_goes_back()). PT-108, 2026-12-28 (day 14 of the traffic).
const CREEP_LEAST_M := 0.2
const CREEP_REST_S := 8.0
var _creep_from := 0.0
var _creep_at := Vector2.INF
var _creep_rest := 0.0
## What I did in the last TRACE frames, for the record of a failure.
const TRACE := 40
var trace := PackedStringArray()
## The most speed before a parked vehicle that stands on my line (m/s).
var _before_still := INF
## The line to which I go (m to the left of the route).
var _goes_to := 0.0
## The time since when a scooter stands before me (_stands_long()).
var _stands := {}
## The clock at which I began to stand, and to which I push my scooter back (_goes_back()).
var _stood_from := 0.0
var _back_until := 0.0
## True while I want to push my scooter back and a vehicle stands behind me: I wait until it goes.
var _is_between := false
## The direction of the scooter that rides beside me (beside()).
var beside_way := Vector2.ZERO


func _init(world: VungTau, me: Player, way: PackedVector3Array, kmh: float) -> void:
	w = world
	player = me
	route = way
	wants = kmh / 3.6


## The most speed for ride_along().
func speed() -> float:
	if w.traffic == null:
		return INF
	if _goes_back():
		return -ScooterMotion.PUSH_BACK
	if _is_between:
		return 0.0
	var most := minf(BaiTruocRide._most_speed(w, player, route, out, _id), TownRide._follow_speed(w, player, _id))
	if most < CREEP and _creeps() and _creep_comes_on():
		most = CREEP
	return minf(minf(most, _before_still), minf(_before_people(), _before_one_that_comes()))


## False when I push on and do not come on.
func _creep_comes_on() -> bool:
	var now: float = w.traffic.clock
	var me := Vector2(player.ride_middle().x, player.ride_middle().z)
	if now < _creep_rest:
		return false
	if _creep_at == Vector2.INF or me.distance_to(_creep_at) > CREEP_LEAST_M or now - _creep_from > CREEP_AFTER_S * 2.0:
		_creep_at = me
		_creep_from = now
	elif now - _creep_from > CREEP_AFTER_S:
		_creep_rest = now + CREEP_REST_S
		_creep_at = Vector2.INF
		return false
	return true


## True when I go slowly for CREEP_AFTER_S, and the next metre before my front wheel is free: I push on at a walking speed, as a person
## does. PT-108, CI run 52343040061 (2026-12-28): at a side street of Thùy Vân, scooters turned across my way one after the other. I
## waited for each one, and I did not come 45 m far in 60 s. In 4 of 30 days of the traffic, I waited there for about 50 s.
func _creeps() -> bool:
	var now: float = w.traffic.clock
	if player.ride_speed_kmh() > CREEP * 3.6 + 1.5:
		_slow_from = now
	if now - _slow_from < CREEP_AFTER_S:
		return false
	var forward := Vector2(player.ride.forward().x, player.ride.forward().z).normalized()
	var me := Vector2(player.ride_middle().x, player.ride_middle().z)
	var here := PlaytestDriver.route_distance(route, player.ride_middle())
	for v: Dictionary in w.traffic.vehicles():
		var it := Vector2(v.pos.x, v.pos.z)
		if it.distance_to(me) > CREEP_LOOK_M:
			continue
		if (v.vel as Vector2).length() < 0.5 and BaiTruocRide._before_a_box(route, here, player, v) < CREEP:
			# It stands in my way: I do not push into it.
			return false
		var size := Vector2(v.size.x, v.size.z)
		var before := WideVehicle.box_gap(me, forward, BaiTruocRide.MY_BOX, it, v.heading, size)
		for k in range(1, 7):
			var mine := me + forward * CREEP * k * 0.25
			# It goes on, or it stops where it is.
			var gap := WideVehicle.box_gap(mine, forward, BaiTruocRide.MY_BOX, it + (v.vel as Vector2) * k * 0.25, v.heading, size)
			if k <= 2:
				gap = minf(gap, WideVehicle.box_gap(mine, forward, BaiTruocRide.MY_BOX, it, v.heading, size))
			if gap < CREEP_GAP and gap < before - 0.02:
				return false
	return true


## The most speed before a person who crosses the street (plan 0038, R2): the rider slows, and passes behind the person. PT-99,
## 2026-12-27: the rider went 20 km/h into a person on Ba Cu.
func _before_people() -> float:
	if w.town == null or w.town.people == null:
		return INF
	var me := player.ride_middle()
	var here := PlaytestDriver.route_distance(route, me)
	var p := PlaytestDriver.route_point(route, here)
	var q := PlaytestDriver.route_point(route, here + 4.0)
	var way := Vector2(q.x - p.x, q.z - p.z).normalized()
	var right := Vector2(-way.y, way.x)
	var now := maxf(player.ride_speed_kmh() / 3.6, 2.0)
	var late := minf(player.get_process_delta_time(), 0.5)
	var most := INF
	for one in w.town.people.people:
		if not one.get("on_road", false):
			continue
		var at: Vector3 = (one.model as Node3D).global_position
		var to := Vector2(at.x - p.x, at.z - p.z)
		# The stick works one frame later: I go on for so long.
		var gap := to.dot(way) - Player.RIDE_LENGTH / 2.0 - now * late
		if gap < -now * late or gap > PEOPLE_M:
			continue
		var goes := (one.get("way", Vector2.ZERO) as Vector2).dot(right) * float(one.get("now", 0.0))
		# Also on the line to which I go: PT-106, 2026-12-29 (day 126 of the traffic), 10 km/h into a person beside the vehicle that I passed.
		# And at the place where I am: between two lines, the scooter is on none of them.
		for line: float in [out, _goes_to, Vector2(p.x - me.x, p.z - me.z).dot(right)]:
			var side := to.dot(right) + line
			# From my line now to where the person is when I come there.
			var then := side + goes * (gap / now + 0.5)
			if minf(absf(side), absf(then)) < PEOPLE_GAP or side * then < 0.0:
				most = minf(most, sqrt(2.0 * 3.0 * maxf(gap - 1.5, 0.0)))
	return most


## The most speed before a car or a truck that is on my line with its front toward me: I stop, and it goes back to its own half.
## PT-99, CI run 52283617217 (2026-12-28): a car passed a slow vehicle and stood on my half, and I rode into it at 14 km/h.
func _before_one_that_comes() -> float:
	var here := PlaytestDriver.route_distance(route, player.ride_middle())
	var most := INF
	for v: Dictionary in w.traffic.vehicles():
		if not v.wide or v.pos.distance_to(player.ride_middle()) > LOOK_M:
			continue
		# Beside the route at its own place: in a bend it is before me, and not in my way.
		var its := PlaytestDriver.route_distance(route, v.pos)
		var p := PlaytestDriver.route_point(route, its)
		var q := PlaytestDriver.route_point(route, its + 1.0)
		var way := Vector2(q.x - p.x, q.z - p.z).normalized()
		var side := Vector2(v.pos.x - p.x, v.pos.z - p.z).dot(Vector2(-way.y, way.x))
		var gap: float = its - here - (v.size.z + Player.RIDE_LENGTH) / 2.0
		if (v.heading as Vector2).dot(way) < -0.8 and gap > -0.5 and absf(side + out) < v.size.x / 2.0 + HALF + 0.1:
			most = minf(most, sqrt(2.0 * STAND_BRAKE * maxf(gap - STAND_GAP_M, 0.0)))
	return most


## True while I push my scooter back: a scooter stands before my front wheel and cannot turn out around a parked vehicle, and I
## waited for it. PT-99, 2026-12-28 (Thùy Vân, day 21 of the traffic): the two stood for 110 s, to the end of the time.
## Also for a car that stands across my way and waits for me: in its turn, its side would come to my front wheel. PT-99, CI run
## 52301247461 (2026-12-28): in the ring at Trương Công Định, scooters stood behind the car, and the two of us stood for 89 s.
func _goes_back() -> bool:
	var now: float = w.traffic.clock
	var goes := now < _back_until
	if not goes and player.ride_speed_kmh() > 1.0:
		_stood_from = now
	var stood := now - _stood_from
	_is_between = false
	if not goes and stood < WAITS_PARKED_S:
		return false
	# The time for which I go back now (s).
	var back := 0.0
	for body: Dictionary in _bodies(w, player.ride_middle(), Vector2(player.ride.forward().x, player.ride.forward().z).normalized(), true):
		if absf(body.side) > body.half + HALF + 0.3:
			continue
		var gap: float = absf(body.ahead) - body.reach - Player.RIDE_LENGTH / 2.0
		if body.ahead < 0.0:
			if gap < (0.5 if goes else 2.0):
				_is_between = true
			continue
		var one: WideVehicle = w.traffic.wide_of(body.id)
		if body.id >= WideVehicle.STILL_ID:
			back = maxf(back, BACK_PARKED_S if gap < 0.5 else 0.0)
		elif stood >= WAITS_S and ((not body.wide and not body.moves and gap < 0.8) or (one != null and one.stands > STANDS_LONG_S and one.blocker == WideVehicle.ME and gap < 1.5)):
			back = maxf(back, BACK_S)
	if _is_between:
		_is_between = back > 0.0
		_back_until = now
		return false
	if not goes and back > 0.0:
		_back_until = now + back
		_stood_from = _back_until
	return now < _back_until


## How far to the left of the route the rider goes now (m), for ride_along().
func aside() -> float:
	if w.traffic == null:
		return 0.0
	var me := player.ride_middle()
	var here := PlaytestDriver.route_distance(route, me)
	var p := PlaytestDriver.route_point(route, here)
	var q := PlaytestDriver.route_point(route, here + 4.0)
	var way := Vector2(q.x - p.x, q.z - p.z).normalized()
	var some := _bodies(w, p, way, true)
	var one := _of(some, _id)
	if _id >= 0:
		if one.is_empty():
			_id = -1
		elif one.ahead < -(one.reach + PAST_M):
			_id = -1
			passed += 1
		elif one.speed < -0.5 and one.ahead > 0.0:
			# It turned, and comes toward me now: back to the right (a cyclo in a hẻm, 2026-12-27).
			_id = -1
		elif _is_left_of_the_route(one):
			# A slow scooter went to the left before me: back to the right. The rider kept its line on its left side, and stood against
			# it (PT-99, 2026-12-27: 1 ride of 40).
			_id = -1
		elif one.ahead > one.reach + Player.RIDE_LENGTH and (_turns(one, here) or not _is_free(some, one, p)):
			_id = -1
	if _id < 0:
		var nearest := LOOK_M
		for body: Dictionary in some:
			# Also one that is in my way only when I go back to my lane: past one parked vehicle I stay out for the next one. PT-99, CI
			# run 52217947638 (2026-12-28): the rider went back to the lane between the two, a scooter then came on the left, and the
			# rider stood with the front wheel at the second one to the end of the time.
			if body.ahead < nearest and _is_in_my_way(body, 0.0):
				nearest = body.ahead
				one = body
		# Around a thing that stands, the way is straight until I am past it. With STRAIGHT_M there too, the rider stood behind a parked
		# car before a bend for 170 s (PT-99, 2026-12-27, day 24 of the traffic).
		if nearest < LOOK_M and one.speed < wants * SLOW_PART and not _turns(one, here) and (_line_past(one) > -out - 0.1 or _is_free(some, one, p)) \
				and _is_straight(here, STRAIGHT_M if one.id < WideVehicle.STILL_ID else maxf(one.ahead + one.reach + 2.0, 10.0)):
			_id = one.id
	var goal := maxf(-_line_past(one), 0.0) if _id >= 0 else 0.0
	if _id >= 0 and _turns(one, here):
		# I am beside it: I keep my line, and it waits for me.
		goal = out
	if goal < out and some.any(func(body: Dictionary) -> bool:
			return absf(body.ahead) < body.reach + 2.5 and body.side > -out and body.side < -goal + body.half + HALF + 0.3):
		# A vehicle is beside the rider in the lane.
		goal = out
	_goes_to = goal
	out = move_toward(out, goal, SIDE_SPEED * minf(w.get_process_delta_time(), 0.2))
	_before_still = INF
	var mine := -Vector2(me.x - p.x, me.z - p.z).dot(Vector2(-way.y, way.x))
	for body: Dictionary in some:
		if body.ahead < 0.0 or body.ahead > LOOK_M:
			continue
		var gap: float = body.ahead - body.reach - Player.RIDE_LENGTH / 2.0
		if body.id < WideVehicle.STILL_ID:
			# The same for one that goes. PT-106, 2026-12-29 (day 119 of the traffic): a car braked before me, I began to go to its left,
			# and I came to its rear corner at 19 km/h before I was beside its line.
			var out_of_it := -_line_past(body) - mine
			if body.id == _id and out_of_it > 0.15:
				# When it brakes to a stand, I also come to a stand behind it. The stick works one frame later: I go on for so long (PT-91,
				# 2026-12-30: 2 of 100 rides came into it at 8 to 10 km/h).
				var late := player.ride_speed_kmh() / 3.6 * minf(player.get_process_delta_time(), 0.5)
				_before_still = minf(_before_still, sqrt(pow(maxf(body.speed, 0.0), 2.0) + 2.0 * STAND_BRAKE * maxf(gap - 0.6 - late, 0.0)))
			continue
		if body.id != _id:
			if _is_in_my_way(body, out if _id >= 0 else 0.0):
				_before_still = minf(_before_still, sqrt(4.0 * maxf(gap - STAND_M, 0.0)))
			continue
		# It goes so slowly that it is beside the line of the vehicle before it comes to it.
		var need := -_line_past(body) - mine
		if need > 0.15:
			_before_still = minf(_before_still, maxf((gap - 0.6) / (need / SIDE_SPEED + 0.5), 1.0 if gap > 0.0 else 2.5))
	_write(here, way, mine, goal, _of(some, _id))
	return out


## For ride_along() on the route itself, with no pass: beside() still counts.
func on_route() -> float:
	return 0.0


## The side on which a wide vehicle is BESIDE_M or less from my scooter (-2 left, 2 right), or a scooter that rides BESIDE_BIKE_M or
## less from it (-1 left, 1 right, and beside_way is its direction), or 0. The rider does not turn to that side: it goes straight on
## until the vehicle is behind it. PT-99, CI run 52048388200 (2026-12-27): in the junction at Bãi Trước a taxi stood at my left, and
## the rider turned into its side again and again for 17 s. PT-98, 2026-12-27, day 6 of the traffic: before the corner I went to the
## left, and a scooter there, 1.4 m behind me, was at my side.
func beside() -> int:
	if w.traffic == null:
		return 0
	var middle := player.ride_middle()
	var me := Vector2(middle.x, middle.z)
	var front := Vector2(player.ride.forward().x, player.ride.forward().z).normalized()
	var mine := Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH)
	var found := 0
	for v: Dictionary in w.traffic.vehicles():
		var to := Vector2(v.pos.x, v.pos.z) - me
		if to.length() > v.size.z + 2.0:
			continue
		var reach: float = (v.size.z * absf(front.dot(v.heading)) + v.size.x * absf(front.cross(v.heading))) / 2.0
		var ahead := to.dot(front)
		if ahead - reach > mine.y / 2.0:
			continue
		var side := 1 if front.cross(to) > 0.0 else -1
		var gap := WideVehicle.box_gap(me, front, mine, Vector2(v.pos.x, v.pos.z), v.heading, Vector2(v.size.x, v.size.z))
		if v.wide and gap < BESIDE_M:
			return 2 * side
		if not v.wide and gap < BESIDE_BIKE_M and ahead + reach > -mine.y / 2.0 and front.dot(v.heading) > 0.7 and (v.vel as Vector2).length() > 2.0:
			found = side
			beside_way = v.heading
	return found


func _write(here: float, way: Vector2, mine: float, goal: float, one: Dictionary) -> void:
	var f := player.ride.forward()
	var text := "%.1f m: %.0f km/h, %.0f deg to the right of the way, %.2f m to the left of it; my line %.2f m, it goes to %.2f m; a frame of %.2f s" % [
			here, player.ride_speed_kmh(), rad_to_deg(way.angle_to(Vector2(f.x, f.z))), mine, out, goal, w.get_process_delta_time()]
	if not one.is_empty():
		text += "; vehicle %d is %.1f m ahead, %.2f m to the right, %.1f m/s, half %.2f" % [one.id, one.ahead, one.side, one.speed, one.half]
	trace.append(text)
	if trace.size() > TRACE:
		trace = trace.slice(-TRACE)


## The most speed for ride_along() against the stream: the scooters go around me, and I go around the wide vehicles.
func speed_against() -> float:
	if _goes_back():
		return -ScooterMotion.PUSH_BACK
	return minf(minf(_before_still, _before_crossing()), minf(_before_standing(), _before_people()))


## True for a scooter that stands less than 5 m before me for STANDS_LONG_S or more: I go past it, as past a car.
func _stands_long(body: Dictionary) -> bool:
	if body.moves or absf(body.ahead) > 5.0:
		_stands.erase(body.id)
		return false
	if not _stands.has(body.id):
		_stands[body.id] = w.traffic.clock
	return w.traffic.clock - float(_stands[body.id]) > STANDS_LONG_S


## The most speed before a scooter that stands in my way, nose to nose: I stop before I touch it (PT-91, 2026-12-28, day 72 of the
## traffic: four vehicles at a corner, and the rider went on into the nearest one at 3.6 km/h). One that comes on my line needs room to
## stop, and I stop behind that room: PT-91, 2026-12-30 (4 of 60 days of the traffic): a scooter between a cyclo and the curb braked to
## a stand before me, and the rider went on into it at 20 km/h.
func _before_standing() -> float:
	var me := player.ride_middle()
	var forward := Vector2(player.ride.forward().x, player.ride.forward().z)
	# The stick works one frame later: I go on for so long.
	var late := player.ride_speed_kmh() / 3.6 * minf(player.get_process_delta_time(), 0.5)
	var most := INF
	for body: Dictionary in _bodies(w, me, forward, true):
		var gap: float = body.ahead - body.reach - Player.RIDE_LENGTH / 2.0
		if body.wide or gap <= -0.5 or gap >= LOOK_M or absf(body.side) >= body.half + HALF + 0.1:
			continue
		var stands_long := _stands_long(body)
		if body.moves and body.speed < 0.0:
			var its := pow(body.speed, 2.0) / (2.0 * ITS_BRAKE)
			most = minf(most, sqrt(2.0 * STAND_BRAKE * maxf(gap - STAND_GAP_M - its - late, 0.0)))
		elif stands_long or body.moves:
			# I turn out before one that stands longer, but I do not push into it: PT-91, 2026-12-29 (day 73 of the traffic): a cyclo was
			# beside it, and the rider went straight on into the scooter at 3.7 km/h. Near it, I go at the speed of a walk, with one frame
			# of the way free. The same when it goes back from me to turn out: it stops again (2026-12-30: 5 of 65 rides came into one of
			# the two at 6 to 8 km/h).
			var walk := (gap - CREEP_GAP * 2.0) / clampf(player.get_process_delta_time(), 0.05, 0.5) / 2.0
			most = minf(most, clampf(walk, 0.0, maxf(CREEP, body.speed)))
		else:
			most = minf(most, sqrt(2.0 * STAND_BRAKE * maxf(gap - STAND_GAP_M - late, 0.0)))
	return most


## The most speed before a car, a truck, or a van that goes across my way (PT-91, 2026-12-27, day 6 of the traffic: the rider went
## into the back of a truck that crossed Ba Cu).
func _before_crossing() -> float:
	var me := player.ride_middle()
	var here := PlaytestDriver.route_distance(route, me)
	var now := maxf(player.ride_speed_kmh() / 3.6, 2.0)
	var frame := minf(w.get_process_delta_time(), 0.3)
	var most := INF
	for v: Traffic._Vehicle in w.traffic._wide:
		var p := PlaytestDriver.route_point(route, here)
		var q := PlaytestDriver.route_point(route, here + 4.0)
		var way := Vector2(q.x - p.x, q.z - p.z).normalized()
		if v.at.distance_to(Vector2(me.x, me.z)) > LOOK_M or absf(v.h_now.cross(way)) < ACROSS:
			continue
		for k in range(1, 13):
			var time := k * 0.25
			var mine := Vector2(me.x, me.z) + way * now * time
			if (v.at + v.vel * time - mine).dot(way) < -v.size.z / 2.0:
				continue
			if WideVehicle.box_gap(mine, way, Vector2(HALF * 2.0, Player.RIDE_LENGTH), v.at + v.vel * time, v.h_now, Vector2(v.size.x, v.size.z)) < FREE_M + time * 0.5:
				most = minf(most, sqrt(6.0 * maxf(now * (time - 0.25 - frame) - 0.5, 0.0)))
				break
	return most


## Against the stream: how far to the left of the route the rider goes now (m; less than 0: to the right). A wide vehicle has
## little room to go around me. A person keeps to the curb of the wrong side then, and the car goes past on the side of the
## middle of the road (2026-12-25: the rider went to the middle, the car also, and they met). Where the curb has no room, the
## rider goes to the middle.
func aside_against() -> float:
	var me := player.ride_middle()
	var here := PlaytestDriver.route_distance(route, me)
	var p := PlaytestDriver.route_point(route, here)
	var q := PlaytestDriver.route_point(route, here + 4.0)
	var way := Vector2(q.x - p.x, q.z - p.z).normalized()
	var mine := -Vector2(me.x - p.x, me.z - p.z).dot(Vector2(-way.y, way.x))
	# The route is in the middle of the left half of the road.
	var most := _width(here) / 4.0 - 0.6
	var goal := keeps
	var nearest := INF
	_before_still = INF
	var some := _bodies(w, p, way, true)
	for body: Dictionary in some:
		var to_left := -_line_past(body)
		var to_right: float = body.side + body.half + FREE_M + HALF
		if not (body.wide or _stands_long(body)) or body.ahead > LOOK_M or body.ahead < -(body.reach + 2.0) or to_left < 0.0 or to_right < 0.0:
			continue
		# To the curb at once, and not only as far as the vehicle needs. Before a wide vehicle of the traffic I stay there: it goes past
		# me on the side of the middle. When I went to the middle too, the two stood nose to nose for the time of the ride (2026-12-28,
		# on 4 to 7 of 23 days of the traffic, and on 5 of 23 also with the traffic of step 4 of plan 0037).
		var comes: bool = body.wide and int(body.id) < WideVehicle.STILL_ID
		var past := most if comes else (maxf(to_left, most) if to_left <= most else -to_right)
		var gap: float = body.ahead - body.reach - Player.RIDE_LENGTH / 2.0
		# A scooter waits beside the vehicle on that side: I go to the other side when that one is free (CI run 51986953260,
		# 2026-12-26: a truck, a scooter beside it, and I stood for 60 s).
		if not comes and gap < 5.0 and past > 0.0 and _stands_beside(some, body, -to_left) and not _stands_beside(some, body, to_right):
			past = -to_right
		if absf(gap) < nearest:
			nearest = absf(gap)
			goal = past
		# It stands, and there is room beside it: I go past it at the speed of a walk (2026-12-28: I stood 0.5 m before a car with
		# 0.2 m of room beside it for 10 s and more. A scooter that stands cannot go to the side).
		if not body.moves and gap > 0.0 and gap < 2.0 and absf(body.side + mine) > body.half + HALF + SLOW_FREE_M:
			_before_still = minf(_before_still, 1.0)
		elif comes and gap > 0.0 and absf(body.side + mine) < body.half + HALF + SLOW_FREE_M:
			# No room beside it yet: I wait before it.
			_before_still = minf(_before_still, sqrt(2.0 * STAND_BRAKE * maxf(gap - STAND_GAP_M, 0.0)))
		elif gap > 0.0 and absf(past - mine) > 0.15:
			# It is beside the way of the vehicle before the two meet, and it stops before it touches the vehicle.
			_before_still = minf(_before_still, maxf((gap - 1.0) / (absf(past - mine) / SIDE_SPEED + 0.5) - maxf(-body.speed, 0.0), 1.0 if gap > 0.8 else 0.0))
	# A two-wheeler that comes and that is nearly on my line: I make room for it, on my side of it (2026-12-28: a bicycle went between me
	# and the curb, with 0.8 m from its middle to mine, and touched me).
	if nearest > MAKE_ROOM_M:
		for body: Dictionary in some:
			var off: float = body.side + mine
			var need: float = body.half + HALF + MAKE_ROOM - absf(off)
			if not body.wide and body.ahead > 0.0 and body.ahead < MAKE_ROOM_M and need > 0.0:
				goal = clampf(mine + need * (signf(off) if absf(off) > 0.1 else -1.0), -0.5, most)
				break
	_goes_to = goal
	out = move_toward(out, goal, SIDE_SPEED * minf(w.get_process_delta_time(), 0.2))
	return out


## The vehicles up to 20 m ahead of the rider, for the record of a failure.
func near_me() -> String:
	var here := PlaytestDriver.route_distance(route, player.ride_middle())
	var p := PlaytestDriver.route_point(route, here)
	var q := PlaytestDriver.route_point(route, here + 4.0)
	var text: PackedStringArray = []
	for body: Dictionary in _bodies(w, p, Vector2(q.x - p.x, q.z - p.z).normalized(), true):
		if body.ahead > -3.0 and body.ahead < 20.0 and absf(body.side) < 8.0:
			var one: WideVehicle = w.traffic.wide_of(body.id)
			text.append("%d: %.1f m ahead, %.1f m to the right, %.1f m/s, half %.2f%s" % [body.id, body.ahead, body.side, body.speed, body.half,
					"" if one == null else ", it stands %.1f s and waits for %d" % [one.stands, one.blocker]])
	return "; ".join(text)


## True when another vehicle is on this line (m to the right of the route) beside a vehicle or just before it.
static func _stands_beside(some: Array[Dictionary], body: Dictionary, line: float) -> bool:
	return some.any(func(one: Dictionary) -> bool:
		return one.id != body.id and absf(one.side - line) < one.half + HALF + 0.2 \
				and one.ahead + one.reach > body.ahead - body.reach - 2.0 and one.ahead - one.reach < body.ahead + body.reach)


## True for a wide vehicle or a slow bicycle ahead in my lane that I touch when I go on.
## "line": the place of the rider to the left of the route (m).
func _is_in_my_way(body: Dictionary, line := out) -> bool:
	return (body.wide or body.speed < SLOW_BIKE) and body.ahead > 0.0 and body.speed > -0.5 and _line_past(body) < -line - 0.05 \
			and body.side + body.half > -HALF - 0.3 - line and not _is_left_of_the_route(body)


## True for a two-wheeler ahead that leaves the route itself free for me: it is on the left side of it.
func _is_left_of_the_route(body: Dictionary) -> bool:
	return not body.wide and body.ahead > 0.0 and body.side + body.half < -HALF - 0.3


## True for a wide vehicle that turns out of the street of the route.
func _turns(body: Dictionary, here: float) -> bool:
	if body.id >= WideVehicle.STILL_ID or TownRide.waits_for_me(w, body.id):
		return false
	var a := PlaytestDriver.route_point(route, here + body.ahead - 2.0)
	var b := PlaytestDriver.route_point(route, here + body.ahead + 2.0)
	var way := Vector2(b.x - a.x, b.z - a.z).normalized()
	if way == Vector2.ZERO or absf((body.heading as Vector2).cross(way)) < TURNS:
		return false
	why = "the vehicle %.1f m ahead turns" % body.ahead
	return true


## The bodies near a point: how far ahead and to the right of it each one is, its speed along the way, and its half size.
static func _bodies(world: VungTau, p: Vector3, way: Vector2, still := false) -> Array[Dictionary]:
	var right := Vector2(-way.y, way.x)
	var found: Array[Dictionary] = []
	var all := world.traffic.vehicles()
	if still:
		all.append_array(world.traffic.still_vehicles())
	for v: Dictionary in all:
		var to := Vector2(v.pos.x - p.x, v.pos.z - p.z)
		if to.length() > 150.0:
			continue
		var c := absf((v.heading as Vector2).dot(way))
		var s := absf((v.heading as Vector2).cross(way))
		var vel: Vector2 = v.get("vel", Vector2.ZERO)
		found.append({"id": int(v.id), "heading": v.heading, "ahead": to.dot(way), "side": to.dot(right), "speed": vel.dot(way), "moves": vel.length() > 0.6,
				"half": (v.size.x * c + v.size.z * s) / 2.0, "reach": (v.size.z * c + v.size.x * s) / 2.0, "wide": v.get("wide", true)})
	return found


static func _of(some: Array[Dictionary], id: int) -> Dictionary:
	for body in some:
		if body.id == id:
			return body
	return {}


## The line of the rider past a body, to the right of the route (m; less than 0: to the left).
static func _line_past(body: Dictionary) -> float:
	return body.side - body.half - FREE_M - HALF


func _is_straight(here: float, far: float) -> bool:
	var a := PlaytestDriver.route_point(route, here + 5.0) - PlaytestDriver.route_point(route, here)
	var b := PlaytestDriver.route_point(route, here + far) - PlaytestDriver.route_point(route, here + far - 5.0)
	return a.length() > 1.0 and b.length() > 1.0 and Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) < STRAIGHT_RAD \
			and Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) > -STRAIGHT_RAD


## The width of the asphalt of my street (m). A footpath can cross the street at my place, so I look 6 m before me and behind me
## too (PT-99, CI run 52014847057: on Thùy Vân the rider saw a road of 2 m, and it waited behind a parked vehicle).
func _width(here: float) -> float:
	var widest := 0.0
	for d: float in [0.0, 6.0, -6.0]:
		widest = maxf(widest, GeoData.asphalt_of(w.road_at(PlaytestDriver.route_point(route, here + d)), 0.0))
	return widest


## True when the line past a body is on the road, and nobody comes there or is there.
func _is_free(some: Array[Dictionary], one: Dictionary, p: Vector3) -> bool:
	var line := _line_past(one)
	var width := _width(PlaytestDriver.route_distance(route, p))
	# The route is in the middle of the right half of the road.
	if -line > width * 0.75 - 0.6:
		why = "no room: my line is %.1f m to the left on a road of %.1f m" % [-line, width]
		return false
	var time: float = (maxf(one.ahead, 0.0) + one.reach + PAST_M) / maxf(wants - one.speed, 2.0)
	for body in some:
		if body.id == one.id or absf(body.side - line) > body.half + HALF + 0.35:
			continue
		if body.speed < -0.5:
			if body.ahead > -4.0 and body.ahead < (wants - body.speed) * time + 5.0:
				why = "a vehicle comes toward me, %.1f m ahead at %.1f m/s" % [body.ahead, -body.speed]
				return false
		elif body.ahead > -5.0 and body.ahead < one.ahead + one.reach + 8.0 and body.speed < wants:
			# A scooter that goes past the slow vehicle before me: I go behind it. PT-106, CI run 51861570448: at 13:30 one
			# scooter after the other went past the xích lô, and I waited behind it for 90 s.
			if body.ahead > body.reach + Player.RIDE_LENGTH and body.speed > maxf(one.speed, 0.0) + FASTER:
				continue
			why = "a vehicle is %.1f m ahead at %.1f m/s on my line" % [body.ahead, body.speed]
			return false
	return true


## The next point for a walker on a route: around the vehicle that stands in the way, or Vector3.INF when the way is free.
static func walk_target(world: VungTau, way_of: PackedVector3Array, me: Vector3) -> Vector3:
	if world.traffic == null:
		return Vector3.INF
	var here := PlaytestDriver.route_distance(way_of, me)
	var p := PlaytestDriver.route_point(way_of, here)
	var q := PlaytestDriver.route_point(way_of, here + 2.0)
	var way := Vector2(q.x - p.x, q.z - p.z).normalized()
	var right := Vector2(-way.y, way.x)
	var mine := Vector2(me.x - p.x, me.z - p.z).dot(right)
	var some := _bodies(world, p, way, true)
	var keep := Player.RADIUS + 0.35
	var first := {}
	for body in some:
		# The vehicles that move go around me (R15). A vehicle is in the way when it is before me, or on the line that I go back to.
		if not body.moves and body.ahead - body.reach < 4.0 and body.ahead + body.reach > -0.5 \
				and body.side + body.half + keep > minf(mine, 0.0) and body.side - body.half - keep < maxf(mine, 0.0) \
				and (first.is_empty() or body.ahead - body.reach < first.ahead - first.reach):
			first = body
	if first.is_empty():
		return Vector3.INF
	# The nearest free line: the route, or one beside the vehicle and the other ones there.
	var best := INF
	for toward: float in [0.0, -1.0, 1.0]:
		var line: float = first.side + toward * (first.half + keep + 0.1) if toward != 0.0 else 0.0
		var free := true
		for again in 3:
			free = true
			for body in some:
				if not body.moves and body.ahead - body.reach < first.ahead + first.reach + 1.0 and body.ahead + body.reach > -0.5 and absf(body.side - line) < body.half + keep:
					free = false
					if toward != 0.0:
						line = body.side + toward * (body.half + keep + 0.1)
		if (free or toward != 0.0) and absf(line - mine) < absf(best - mine):
			best = line
	var ahead: float = 0.3 if absf(best - mine) > 0.35 and first.ahead - first.reach < 1.6 else first.ahead + first.reach + 0.6
	var to := PlaytestDriver.route_point(way_of, here + maxf(ahead, 0.3))
	return to + Vector3(right.x, 0.0, right.y) * best


## True when a vehicle that stands is in a part of a lane.
static func is_still(w: VungTau, lane: PackedVector3Array, from: float, to: float, wide := 3.2) -> bool:
	if w.standing == null:
		return false
	var start := PlaytestDriver.route_point(lane, maxf(from, 0.0))
	# All of them: the traffic has only the ones near me now.
	for row in w.standing.rows:
		if row.at.distance_to(start) > to - from + 40.0:
			continue
		var along := PlaytestDriver.route_distance(lane, row.at)
		var on := PlaytestDriver.route_point(lane, along)
		if along > from and along < to and Vector2(row.at.x - on.x, row.at.z - on.z).length() < wide:
			return true
	return false
