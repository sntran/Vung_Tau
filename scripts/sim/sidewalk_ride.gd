class_name SidewalkRide
extends RefCounted
## The way of a scooter that passes a wide vehicle on the sidewalk (plan 0038, R11): up over the slanted curb, along the
## free part of the sidewalk, and down to its lane in front of the vehicles that wait. The scooter goes on this line as on a
## rail, slowly. It stops for each person and each thing in front of it, and it goes on when the way is free again.

## Its most speed on the sidewalk (10 km/h) and on the curb (m/s), and how fast it gets faster and slower (m/s²).
const SPEED := 2.6
const CURB_SPEED := 1.7
const ACCEL := 1.4
const BRAKE := 3.0
## The points of the line are this far apart (m), and its two wheels are this far from its middle (m).
const STEP := 0.25
const AXLE := 0.6
## Its box (m), and the least gap to a thing, to a vehicle, and to a person (m).
const BOX := Vector2(0.7, 1.9)
const THING_GAP := 0.05
const VEHICLE_GAP := 0.1
## The gap to a rider who follows on the same way (m).
const FOLLOW_GAP := 0.03
## A walker steps LET_PAST_SIDE (TownPeople) from the line of the scooter: that is 0.35 m of free room. With 0.4 m here, the two
## waited for each other for ever.
const PERSON_GAP := 0.3
## A person can be in a corner with no free ground. After this time (s) the scooter goes slowly past them (m/s) with this small gap (m), on
## the next SQUEEZE_M of its way (PT-112, 2026-12-29: a scooter and a person at the end of their way waited for each other for 35 s).
const SQUEEZE_AFTER_S := 4.0
const SQUEEZE_SPEED := 0.7
const SQUEEZE_GAP := 0.0
const SQUEEZE_M := 3.0
## A body slower than this stands (m/s).
const STANDS := 0.3
## A person is a circle with this radius (m).
const PERSON_RADIUS := 0.25
## It goes up on the sidewalk in this distance along the lane (m), the first one that is free.
const UP: Array[float] = [2.6, 3.4, 4.4, 5.6, 2.0]
## It comes down so far in front of the vehicles that wait (m), and comes to its lane in this distance (m).
const DOWN: Array[float] = [1.0, 2.0, 3.5, 5.0, 7.0, 9.0]
const DOWN_M := 4.5
## The gap to the next vehicle that counts to the same row (m), and the longest row that it passes (m).
const ROW_GAP := 5.0
const ROW_MOST := 26.0
## The least radius of a turn, as an angle on 1 m (rad).
const TURN_MOST := 0.85
## The line ends this far before the end of the lane (m), and this far inside the curb (m).
const END_M := 4.0
## See poses_ahead() (m).
const AHEAD_M := 7.0
const AHEAD_STEP := 0.5
const INSIDE := 0.9

## Why the last way was not possible, for the record of a play test.
static var last_why := ""

var edge := 0
var at := 0.0
var speed := 0.0
## How long it waits for somebody (s).
var waits := 0.0
## The body that it stops for ([place, heading, size, velocity, gap]), or [], for the record of a play test.
var stops_for: Array = []
## It goes slowly past a person to this place on its line (m), see SQUEEZE_AFTER_S.
var squeezes_to := -1.0
## The part of the line that is on the sidewalk (m).
var up := 0.0
var down := 0.0
var _p := PackedVector2Array()
var _y := PackedFloat32Array()


## A line around the vehicles that wait, or null. "way" is the free way on the sidewalk ({"line", "roads", "things"}:
## TownPeople.ride_way()), "here", "heading", and "s" are the scooter on its lane, "row" the wide vehicles that stand:
## [place, heading, size] each, and "ground" gives the height of the ground at a point (or none).
static func make(routes: TrafficRoutes, lane: int, s: float, here: Vector2, heading: Vector2, way: Dictionary, row: Array,
		ground := Callable()) -> SidewalkRide:
	last_why = "no part of the way is beside it"
	var line := _part_beside(routes, lane, s, way)
	if line.is_empty():
		return null
	var points: PackedVector2Array = line[0]
	var along: PackedFloat32Array = line[1]
	var front := _end_of_row(routes, lane, s, row)
	if front < 0.0:
		last_why = "the row before it has no end"
		return null
	var things: Array = way.get("things", [])
	var first := PackedVector2Array()
	var i := 0
	for far in UP:
		i = along.bsearch(s + far)
		if i >= points.size() - 1 or along[i] > front + 0.5:
			continue
		first = _curve(here, heading, points[i], (points[i + 1] - points[i]).normalized())
		if _is_free(first, row, things):
			break
		first = PackedVector2Array()
	if first.is_empty():
		last_why = "no free line up to the sidewalk"
		return null
	last_why = "no free line past the row and down"
	for far in DOWN:
		var k := maxi(along.bsearch(front + far), i + 1)
		if k >= points.size():
			last_why = "the way ends %.1f m before the front of the row" % (front + far - along[-1])
			return null
		var end := along[k] + DOWN_M
		if end > routes.length(lane) - END_M:
			last_why = "the lane ends too soon"
			return null
		var to := routes.tangent_at(lane, end)
		var goal := routes.point_at(lane, end) + Vector2(-to.y, to.x) * (routes.half_of(lane) - INSIDE)
		var last := _curve(points[k], (points[k] - points[k - 1]).normalized(), goal, to)
		if not _is_free(last, row, things) or not _is_free(points.slice(i, k + 1), row, things):
			continue
		var ride := SidewalkRide.new()
		ride.edge = lane
		ride._join(first, points.slice(i + 1, k), last)
		if ride._turn_most() > TURN_MOST or not ride._goes_past(row):
			continue
		ride._set_heights(routes, s, ground)
		return ride
	return null


## The part of the way on the sidewalk from the scooter to the next road, in the direction of the lane:
## [its points, their place along the lane], or [].
static func _part_beside(routes: TrafficRoutes, lane: int, s: float, way: Dictionary) -> Array:
	var line: PackedVector2Array = way.get("line", PackedVector2Array())
	if line.size() < 4:
		return []
	line = line.duplicate()
	var roads: PackedByteArray = (way.get("roads", PackedByteArray()) as PackedByteArray).duplicate()
	if (line[-1] - line[0]).dot(routes.tangent_at(lane, s)) < 0.0:
		line.reverse()
		roads.reverse()
	var here := routes.point_at(lane, s)
	var start := 0
	for i in line.size():
		if line[i].distance_squared_to(here) < line[start].distance_squared_to(here):
			start = i
	var points := PackedVector2Array()
	var along := PackedFloat32Array()
	var near := s
	for i in range(start, line.size()):
		if i < roads.size() and roads[i] != 0:
			break
		var on := routes.along_near(lane, line[i], near + 1.0, 4.0)
		if not along.is_empty() and on <= along[-1] + 0.05:
			continue
		near = on
		points.append(line[i])
		along.append(on)
	return [points, along] if points.size() > 3 else []


## The place along the lane where the row of the vehicles that wait ends (m), or -1.0: too long.
static func _end_of_row(routes: TrafficRoutes, lane: int, s: float, row: Array) -> float:
	var parts: Array = []
	for one: Array in row:
		var on := routes.along_near(lane, one[0], s + 6.0, ROW_MOST + 10.0)
		if routes.side_at(lane, one[0], on) < -routes.half_of(lane):
			continue
		var long: float = (one[2] as Vector2).y / 2.0
		if on + long > s:
			parts.append(Vector2(on - long, on + long))
	parts.sort()
	var front := s
	for part: Vector2 in parts:
		if part.x < front + ROW_GAP + (4.0 if front == s else 0.0):
			front = maxf(front, part.y)
	return front if front > s and front < s + ROW_MOST else -1.0


## A smooth line from a place and a direction to another place and direction.
static func _curve(a: Vector2, a_way: Vector2, b: Vector2, b_way: Vector2) -> PackedVector2Array:
	var pull := a.distance_to(b) * 0.42
	var out := PackedVector2Array()
	var count := maxi(int(a.distance_to(b) / STEP), 2)
	for i in count + 1:
		out.append(a.bezier_interpolate(a + a_way * pull, b - b_way * pull, b, float(i) / count))
	return out


## True when the box of the scooter has room on this line.
static func _is_free(line: PackedVector2Array, row: Array, things: Array) -> bool:
	for i in line.size():
		var heading := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		for one: Array in row:
			if WideVehicle.box_gap(line[i], heading, BOX, one[0], one[1], one[2]) < VEHICLE_GAP:
				return false
		for thing: Array in things:
			if circle_gap(line[i], heading, thing[0], thing[1]) < THING_GAP:
				return false
	return true


## The gap between the box of a scooter and a circle (m).
static func circle_gap(at_box: Vector2, heading: Vector2, center: Vector2, radius: float) -> float:
	var to := center - at_box
	var out := Vector2(maxf(absf(to.cross(heading)) - BOX.x / 2.0, 0.0), maxf(absf(to.dot(heading)) - BOX.y / 2.0, 0.0))
	return out.length() - radius


## Puts the three parts together with points at the same distance.
func _join(first: PackedVector2Array, middle: PackedVector2Array, last: PackedVector2Array) -> void:
	var raw := PackedVector2Array(first)
	raw.append_array(middle)
	raw.append_array(last)
	var left := 0.0
	_p.append(raw[0])
	for i in range(1, raw.size()):
		var way := raw[i] - raw[i - 1]
		var long := way.length()
		var on := STEP - left
		while on <= long:
			_p.append(raw[i - 1] + way * (on / long))
			on += STEP
		left = long - (on - STEP)
	for turn in 3:
		var before := _p.duplicate()
		for i in range(2, _p.size() - 2):
			_p[i] = (before[i - 1] + before[i] * 2.0 + before[i + 1]) / 4.0


## True when no pose on this way waits for a vehicle of the row, with the rule of step(): in a turn, the rear of the scooter comes nearer to it
## than the line does.
func _goes_past(row: Array) -> bool:
	for one: Array in row:
		var before := INF
		for i in _p.size():
			var now := pose(i * STEP)
			var gap := WideVehicle.box_gap(now[0], now[1], BOX, one[0], one[1], one[2])
			if gap < VEHICLE_GAP and gap < before - 0.01 and i > 0:
				return false
			before = minf(before, gap) if gap < VEHICLE_GAP else gap
	return true


func _turn_most() -> float:
	var most := 0.0
	var k := int(1.0 / STEP)
	for i in range(k, _p.size() - k):
		most = maxf(most, absf((_p[i] - _p[i - k]).angle_to(_p[i + k] - _p[i])))
	return most


## The heights: the road, the slope of the curb, and the sidewalk.
func _set_heights(routes: TrafficRoutes, s: float, ground: Callable) -> void:
	var half := routes.half_of(edge)
	var near := s
	up = -1.0
	for i in _p.size():
		near = routes.along_near(edge, _p[i], near, 3.0)
		var road := routes.height_at(edge, near)
		var over := routes.side_at(edge, _p[i], near) - half
		var part := clampf((over + RoadBuilder.GUTTER) / RoadBuilder.GUTTER, 0.0, 1.0)
		var walk := (float(ground.call(_p[i])) + RoadBuilder.LIFT if ground.is_valid() else road) + RoadBuilder.CURB
		_y.append(lerpf(road, walk, part))
		if part > 0.0:
			if up < 0.0:
				up = i * STEP
			down = i * STEP


func length() -> float:
	return (_p.size() - 1) * STEP


func is_done() -> bool:
	return at >= length() - 0.01


## True while a wheel is on the curb or on the sidewalk.
func is_on_walk() -> bool:
	return at > up - AXLE and at < down + AXLE


func _point(m: float) -> Vector2:
	var u := clampf(m / STEP, 0.0, _p.size() - 1.001)
	return _p[int(u)].lerp(_p[int(u) + 1], u - int(u))


func _height(m: float) -> float:
	var u := clampf(m / STEP, 0.0, _p.size() - 1.001)
	return lerpf(_y[int(u)], _y[int(u) + 1], u - int(u))


## The scooter at a distance along the line: [its middle, its heading].
func pose(m: float) -> Array:
	var rear := _point(m - AXLE)
	var front := _point(m + AXLE)
	if m < AXLE:
		rear = _p[0] - (_p[1] - _p[0]).normalized() * (AXLE - m)
	elif m > length() - AXLE:
		front = _p[-1] + (_p[-1] - _p[-2]).normalized() * (m + AXLE - length())
	return [(rear + front) / 2.0, (front - rear).normalized()]


## Its poses on the next AHEAD_M of its way, one each AHEAD_STEP: the people who walk there look at them.
func poses_ahead() -> Array:
	var out: Array = []
	var m := at
	while m <= minf(at + AHEAD_M, length()):
		out.append(pose(m))
		m += AHEAD_STEP
	return out


## The height of its middle (m), and the slope along it.
func height_and_slope() -> Vector2:
	var rear := _height(at - AXLE)
	var front := _height(at + AXLE)
	return Vector2((rear + front) / 2.0, (front - rear) / (2.0 * AXLE))


## True when the first pose of its way comes too near to a body: the way starts with a turn (my probe of 2026-12-26: the front
## wheel of a scooter turned 4 cm into a person who crossed in front of it), or when a body stands on its way up to the sidewalk
## (PT-112, 2026-12-28: a scooter started into the scooter that waited beside it at the curb, stood across it for 6 s, and gave
## up). Also when it is in the box of another one now: the two go apart first. "here" and "heading": the scooter now.
func starts_into(here: Vector2, heading: Vector2, others: Array) -> bool:
	return others.any(func(one: Array) -> bool:
		var before := _gap(here, heading, one, one[0])
		if before < 0.0 and one[1] != Vector2.ZERO:
			return true
		var m := at
		while m <= maxf(at, up if (one[3] as Vector2).length() < STANDS else 0.0):
			var next := pose(m)
			var gap := _gap(next[0], next[1], one, one[0])
			if gap < float(one[4]) and gap < before - 0.01:
				return true
			m += STEP
		return false)


## A person near its way, for step() and starts_into(). The heading is zero: a circle has no heading.
static func person(place: Vector2, vel: Vector2) -> Array:
	return [place, Vector2.ZERO, Vector2.ONE * PERSON_RADIUS * 2.0, vel, PERSON_GAP]


## The gap between a pose of the scooter and a body at "place" (m). PT-112, 2026-12-28: a person was a box with the heading of the
## scooter, and TownPeople turned this box with the way. At the turn of the curb the gaps were 0.1 m apart, and the two waited for
## each other for 44 s.
static func _gap(at_box: Vector2, heading: Vector2, one: Array, place: Vector2) -> float:
	if one[1] == Vector2.ZERO:
		return circle_gap(at_box, heading, place, (one[2] as Vector2).x / 2.0)
	return WideVehicle.box_gap(at_box, heading, BOX, place, one[1], one[2])


## One step. "others" are the bodies near it: [place, heading, size, velocity, gap] each. The result: pose().
func step(dt: float, others: Array) -> Array:
	var most := CURB_SPEED if absf(height_and_slope().y) > 0.02 or absf(_height(at + 1.4) - _height(at)) > 0.03 else SPEED
	if waits > SQUEEZE_AFTER_S and not stops_for.is_empty() and stops_for[1] == Vector2.ZERO:
		squeezes_to = at + SQUEEZE_M
	var squeezes := at < squeezes_to
	if squeezes:
		most = minf(most, SQUEEZE_SPEED)
	var look := speed * speed / (2.0 * BRAKE) + 1.4
	var before: Array = []
	var now := pose(at)
	stops_for = []
	for one: Array in others:
		before.append(_gap(now[0], now[1], one, one[0]))
	var m := STEP
	while m <= look and most > 0.0:
		var next := pose(at + m)
		var time := m / maxf(speed, 1.0)
		for i in others.size():
			var one: Array = others[i]
			var gap := _gap(next[0], next[1], one, one[0])
			if (one[3] as Vector2) != Vector2.ZERO:
				gap = minf(gap, _gap(next[0], next[1], one, (one[0] as Vector2) + (one[3] as Vector2) * time))
			# It goes away from a body that is too near already.
			var need := SQUEEZE_GAP if squeezes and one[1] == Vector2.ZERO else float(one[4])
			if gap < need and gap < float(before[i]) - 0.01:
				most = minf(most, sqrt(2.0 * BRAKE * maxf(m - 2.0 * STEP, 0.0)))
				if m <= 2.0 * STEP:
					most = 0.0
					stops_for = one
		m += STEP
	speed = move_toward(speed, most, (ACCEL if most > speed else BRAKE * (2.0 if most == 0.0 else 1.0)) * dt)
	if most == 0.0 and speed < 0.3:
		speed = 0.0
	waits = waits + dt if speed < 0.05 else 0.0
	at = minf(at + speed * dt, length())
	return pose(at)
