class_name CrossingWay
extends RefCounted
## The way of a person over a street (plan 0038, R1): a straight line from one sidewalk to the other, also between two
## junctions, and over both halves of a street with a median. The rules when a person starts, and when it stops, are
## here too. Everything is in game x, z (m).

const STEP := 1.0
## The asphalt starts at most this far from the first point (m), and a street is at least LEAST_M and at most MOST_M wide: to
## go over a hẻm is no custom.
const FROM_M := 5.0
const MOST_M := 36.0
const LEAST_M := 4.5
## A median of at most this width (m) is a part of the way.
const MEDIAN_M := 5.0
## Nobody crosses within this distance of the asphalt of another street (m): the vehicles that turn there come from all sides. A
## street is another one when the way over the first street goes more along it than this (the cosine of the angle). A hẻm (half its
## asphalt, m) does not count: with it, 2 of 20 walkers went over a street before me, and 5 without it.
const MOUTH_M := 4.0
const OTHER_WAY := 0.6
const HEM_HALF := 1.9
## The person ends this far from the asphalt on the other side (m).
const PAST_M := 1.2
## A person at the curb waits for a wide vehicle that is on its way sooner than this before it, or after it (s).
const BEFORE_S := 2.6
const AFTER_S := 1.4
## A person at the curb does not step in front of a scooter: the first part of the way (m), the time (s), and the gap (m).
const FIRST_M := 2.2
const FIRST_S := 1.1
const FIRST_GAP := 0.85
## In the road, a person waits only for a wide vehicle that cannot stop any more: its time to the way (s), and the part of
## the way in front of the person (m).
const LATE_S := 1.1
const LATE_M := 2.6
const MOVES := 1.0
## A vehicle that stands in the street, or rolls slower than a person walks (it goes back, or waits for its place): a person goes
## around it. It sees it AROUND_M ahead, keeps AROUND_GAP from it, goes at most ASIDE_MOST to the side (m) at ASIDE_SPEED (m/s), and
## stops when it is not beside it yet at STOP_M.
const STANDS := 1.0
## A vehicle of this length or more (m) is wide: at the curb, a person does not start into one that stands.
const WIDE_LONG := 3.0
const AROUND_M := 3.5
const AROUND_GAP := 0.3
const ASIDE_MOST := 2.6
const ASIDE_SPEED := 0.6
const STOP_M := 0.6
## A person who stood in the road does not walk into the way of a vehicle that is there in GO_ON_S (s), nearer than GO_ON_GAP to its body
## (m). After GO_ON_MOST_S (s) the person goes on.
const GO_ON_S := 1.6
const GO_ON_GAP := 0.35
const GO_ON_MOST_S := 6.0
## The riders of the traffic turn out for a person who steps before them. I need more time on my scooter: from 6 m/s, I need about 9 m
## to stop. So a person who stands, at the curb or in the road, does not start when my scooter is there in ME_S (s), nearer than ME_GAP to
## its body (m). PT-106, CI run 52621383948 (2026-12-29): I rode into a person at 13 km/h.
const ME_S := 3.0
const ME_GAP := 1.2
const ME_STEP_S := 0.25
## A step to the side keeps this gap to a vehicle (m).
const SIDE_GAP := 0.12
## A person does not go to the side into the way of a vehicle that is here in COMES_S (s), nearer than COMES_GAP to its body (m). It
## looks so far for them (m).
const COMES_S := 1.5
const COMES_GAP := 0.6
const COMES_M := 16.0


## True when a point is on the asphalt of one of the parts (RoadBuilder.carriageway_parts()).
static func on_asphalt(parts: Array, p: Vector2) -> bool:
	for part: Array in parts:
		if Geometry2D.get_closest_point_to_segment(p, part[0], part[1]).distance_to(p) < float(part[3]):
			return true
	return false


## The way from a point on a sidewalk in the direction "to": {"line": its points about STEP m apart, "roads": 2 at each point
## on the asphalt or on a median}, or {} when no street that a person crosses is there.
static func over(parts: Array, from: Vector2, to: Vector2) -> Dictionary:
	const FINE := 0.25
	var first := -1.0
	var last := -1.0
	var d := 0.0
	while d < MOST_M + FROM_M:
		if on_asphalt(parts, from + to * d):
			if first < 0.0:
				first = d
			last = d
		elif first < 0.0 and d > FROM_M:
			return {}
		elif first >= 0.0 and d - last > MEDIAN_M:
			break
		d += FINE
	if first < 0.0 or last - first < LEAST_M or last - first > MOST_M or d >= MOST_M + FROM_M:
		return {}
	var long := last + PAST_M
	for part: Array in parts:
		if float(part[3]) <= HEM_HALF or absf(((part[1] as Vector2) - (part[0] as Vector2)).normalized().dot(to)) < OTHER_WAY:
			continue
		var two := Geometry2D.get_closest_points_between_segments(from, from + to * long, part[0], part[1])
		if two[0].distance_to(two[1]) < float(part[3]) + MOUTH_M:
			return {}
	var count := maxi(roundi(long / STEP), 2)
	var line := PackedVector2Array()
	var roads := PackedByteArray()
	for i in count + 1:
		var at := long * i / count
		line.append(from + to * at)
		roads.append(2 if at > first - FINE - 0.05 and at < last + FINE + 0.05 else 0)
	return {"line": line, "roads": roads}


## True when a person at the first point of the road can start to cross it now. "road" is [the first point, the last point] on
## the asphalt, "wide" the wide vehicles ([the place, the velocity, the size] each), and "movers" all the vehicles ([the place,
## the velocity] each). A person does not wait for an empty street: only for a wide vehicle that comes, and
## for the scooter that is just in front.
static func may_start(road: Array, speed: float, wide: Array, movers: Array) -> bool:
	var a: Vector2 = road[0]
	var way: Vector2 = ((road[1] as Vector2) - a).normalized()
	for v: Array in wide:
		var meets := _meets(a, way, v[0], v[1])
		if meets.is_empty():
			continue
		var there: float = meets[0]
		var along: float = meets[1]
		if along < -1.5 or along > a.distance_to(road[1]) + 1.5:
			continue
		var reach := (v[2] as Vector3).z / 2.0 / maxf((v[1] as Vector2).length(), 0.5)
		var mine := along / speed
		if there + reach > mine - AFTER_S and there - reach < mine + BEFORE_S and there + reach > 0.0:
			return false
	for v: Array in movers:
		if v.size() > 3 and _stands_before(a, way, v):
			return false
		var from: Vector2 = v[0]
		var near := Geometry2D.get_closest_points_between_segments(from, from + (v[1] as Vector2) * FIRST_S, a, a + way * FIRST_M)
		if near[0].distance_to(near[1]) < FIRST_GAP:
			return false
	return true


## True when a wide vehicle ([the place, the velocity, the heading, the size]) stands on the first part of the way.
static func _stands_before(a: Vector2, way: Vector2, v: Array) -> bool:
	var size: Vector3 = v[3]
	if size.z < WIDE_LONG or (v[1] as Vector2).length() > STANDS:
		return false
	var d := 0.0
	while d <= AROUND_M:
		if WideVehicle.box_gap(v[0], v[2], Vector2(size.x, size.z), a + way * d, v[2], Vector2.ONE * Crossing.HALF * 2.0) < SIDE_GAP:
			return true
		d += 0.5
	return false


## True when a person in the road stops: a wide vehicle that cannot stop any more goes over the way in front of the person.
static func must_stop(at: Vector2, way: Vector2, wide: Array) -> bool:
	for v: Array in wide:
		var meets := _meets(at, way, v[0], v[1])
		if meets.is_empty():
			continue
		var reach := (v[2] as Vector3).z / 2.0 / maxf((v[1] as Vector2).length(), 0.5)
		var half := (v[2] as Vector3).x / 2.0 + Crossing.HALF
		if float(meets[1]) > -half * 0.5 and float(meets[1]) < LATE_M + half and float(meets[0]) - reach < LATE_S \
				and float(meets[0]) + reach > 0.0:
			return true
	return false


## True when a person who stood in the road can walk on now: no vehicle is where the person will be when it comes. The riders went
## around one that stood, and some are so near that they cannot turn behind it any more.
static func may_go_on(at: Vector2, way: Vector2, speed: float, movers: Array) -> bool:
	for v: Array in movers:
		var vel: Vector2 = v[1]
		var fast := vel.length()
		if fast < MOVES:
			continue
		var time := (at - (v[0] as Vector2)).dot(vel) / fast / fast
		if time < 0.0 or time > GO_ON_S:
			continue
		var there := at + way * speed * time
		if absf((there - (v[0] as Vector2)).cross(vel)) / fast < (v[3] as Vector3).x / 2.0 + Crossing.HALF + GO_ON_GAP:
			return false
	return true


## True when a person who starts to walk now comes before my scooter ([the place, the velocity, the heading, the size], or [] when I do
## not ride).
static func comes_before_me(at: Vector2, way: Vector2, speed: float, me: Array) -> bool:
	if me.is_empty() or (me[1] as Vector2).length() < MOVES:
		return false
	var vel: Vector2 = me[1]
	var fast := vel.length()
	var size: Vector3 = me[3]
	var time := 0.0
	while time <= ME_S:
		var rel := at + way * speed * time - (me[0] as Vector2) - vel * time
		if absf(rel.dot(vel)) / fast < size.z / 2.0 + Crossing.HALF + fast * ME_STEP_S / 2.0 and absf(rel.cross(vel)) / fast < size.x / 2.0 + Crossing.HALF + ME_GAP:
			return true
		time += ME_STEP_S
	return false


## The way of a person around the vehicles that stand in the street: [how far to the side of its line it goes (m, positive to the
## right), true when it stops until it is there]. "aside" is how far it is at the side now, and "movers" are
## the vehicles near it: [the place, the velocity, the heading, the size] each.
static func around(at: Vector2, way: Vector2, aside: float, movers: Array) -> Array:
	var right := Vector2(-way.y, way.x)
	var closed: Array = []
	var stops := false
	for v: Array in movers:
		if (v[1] as Vector2).length() > STANDS:
			continue
		var to: Vector2 = (v[0] as Vector2) - at
		var heading: Vector2 = v[2]
		var size: Vector3 = v[3]
		var long := absf(heading.dot(way)) * size.z / 2.0 + absf(heading.cross(way)) * size.x / 2.0
		var wide := absf(heading.dot(way)) * size.x / 2.0 + absf(heading.cross(way)) * size.z / 2.0
		var ahead := to.dot(way)
		if ahead + long < -Crossing.HALF or ahead - long > AROUND_M:
			continue
		var side := to.dot(right) + aside
		var room := wide + Crossing.HALF + AROUND_GAP
		closed.append(Vector2(side - room, side + room))
		if absf(to.dot(right)) < wide + Crossing.HALF and ahead - long < STOP_M and ahead > 0.0:
			stops = true
	if closed.is_empty():
		return [0.0, false]
	var best := INF
	var goes := aside
	var looks: Array[float] = [0.0]
	for one: Vector2 in closed:
		looks.append_array([one.x, one.y])
	for look in looks:
		if absf(look) > ASIDE_MOST or closed.any(func(one: Vector2) -> bool: return look > one.x + 0.01 and look < one.y - 0.01):
			continue
		var cost := absf(look - aside) + 0.3 * absf(look)
		if cost < best:
			best = cost
			goes = look
	return [goes, stops]


## True when a step of "far" m along the way goes into a vehicle, or nearer than SIDE_GAP to it: also into a scooter that creeps
## (my probe of 2026-12-26: a scooter behind a taxi moved 0.3 m at a time, and a person walked 0.45 m into it).
static func steps_into(at: Vector2, way: Vector2, far: float, movers: Array) -> bool:
	var then := at + way * far
	var body := Vector2.ONE * Crossing.HALF * 2.0
	for v: Array in movers:
		var size := Vector2((v[3] as Vector3).x, (v[3] as Vector3).z)
		if (v[0] as Vector2).distance_to(then) > size.length() / 2.0 + 1.0:
			continue
		var gap := WideVehicle.box_gap(v[0], v[2], size, then, v[2], body)
		if gap < SIDE_GAP and gap < WideVehicle.box_gap(v[0], v[2], size, at, v[2], body):
			return true
	return false


## The place at the side of its line after one step toward "goes" (m, at most "most"). A person does not step into a vehicle
## (test_crossing, 2026-12-25: a person went 0.18 m into a scooter that stood across the way, to come past the next one), and not into the
## way of one that comes.
static func step_aside(at: Vector2, way: Vector2, aside: float, goes: float, most: float, movers: Array) -> float:
	var to := move_toward(aside, goes, most)
	if to == aside:
		return aside
	var then := at + Vector2(-way.y, way.x) * (to - aside)
	var body := Vector2.ONE * Crossing.HALF * 2.0
	for v: Array in movers:
		var size := Vector2((v[3] as Vector3).x, (v[3] as Vector3).z)
		if _comes_at(at, then, v[0], v[1], size.x / 2.0):
			return aside
		if (v[0] as Vector2).distance_to(then) > size.length() / 2.0 + 1.0:
			continue
		var gap := WideVehicle.box_gap(v[0], v[2], size, then, v[2], body)
		if gap < SIDE_GAP and gap < WideVehicle.box_gap(v[0], v[2], size, at, v[2], body):
			return aside
	return to


## True when the step from "at" to "then" goes nearer to the way of a vehicle that comes. 2026-12-28, Lê Hồng Phong: a scooter came out of
## a side street at 34 km/h, 1.1 m beside a person. The person went back to its line at that moment, into the way of the scooter.
static func _comes_at(at: Vector2, then: Vector2, from: Vector2, vel: Vector2, half: float) -> bool:
	var speed := vel.length()
	if speed < MOVES:
		return false
	var along := (then - from).dot(vel) / speed
	if along < 0.0 or along > speed * COMES_S:
		return false
	var side := absf((then - from).cross(vel)) / speed
	return side < half + Crossing.HALF + COMES_GAP and side < absf((at - from).cross(vel)) / speed


## Where a vehicle that moves goes over a way: [the time until then (s, less than 0 when it is past), the distance along the
## way (m)], or [].
static func _meets(at: Vector2, way: Vector2, from: Vector2, vel: Vector2) -> Array:
	var speed := vel.length()
	if speed < MOVES:
		return []
	var sine := vel.cross(way) / speed
	if absf(sine) < 0.3:
		return []
	var rel := at - from
	return [rel.cross(way) / sine / speed, rel.cross(vel / speed) / sine]
