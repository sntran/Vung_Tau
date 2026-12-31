class_name Crossing
extends RefCounted
## How the riders see a person who crosses the street on foot (plan 0038, R1 to R3).
##
## A person who walks at an even speed across the street does not stop the traffic: each rider sees where the person
## will be, and passes behind the person. band() is the part of the road that such a person closes for a vehicle at the
## time when it is there. I am such a person too while I walk evenly (is_even()). When I stop, go back, or run, the riders
## do not know my way any more: the old rules for me (Traffic._react()) are there again.

## The speeds of a person who crosses (m/s).
const SPEED := Vector2(0.45, 1.65)
## The time in which I walk evenly before the riders trust me (s), and the changes of my speed (m/s) in it.
const EVEN_S := 0.7
const EVEN_CHANGE := 0.35
## My way is across the street from this part of my speed (the sine of the angle to the street).
const ACROSS := 0.55
## The half of a person (m), the gap that a rider keeps behind a person, and in front of a person (m).
const HALF := 0.25
const BEHIND := 0.75
const IN_FRONT := 1.7
## A person who stands in the road: the gap on each side (m).
const BESIDE := 0.8
## A rider with a person in its way goes at this part of its speed ("slow a little"), and not slower than SLOW_LEAST (m/s).
const SLOW := 0.72
const SLOW_LEAST := 2.6
## A rider who is nearly past does not brake for the person: with this gap at the least (m), from this speed on (m/s).
const PAST_GAP := 0.3
const PAST_LEAST_MS := 2.0

## A crossing for the card (R4): a street of this width or more (m), and this part of the time at an even speed.
const STREET_M := 5.0
const EVEN_PART := 0.75

## My last speeds: [the time since then (s), the velocity].
var _last: Array = []
## My way on the asphalt now: where it started, where I was last, its time, and its time at an even speed (s).
var _from := Vector2.INF
var _to := Vector2.INF
var _all_s := 0.0
var _even_s := 0.0


## Each frame: my velocity on foot. "on" is false when I am not in a street.
func add(velocity: Vector2, delta: float, on := true) -> void:
	if not on:
		_last.clear()
		return
	for one: Array in _last:
		one[0] += delta
	_last.append([0.0, velocity])
	while _last.size() > 2 and float(_last[1][0]) > EVEN_S:
		_last.pop_front()


## True when I walk across the street at an even speed. "way" is the direction of the street.
func is_even(way: Vector2) -> bool:
	if _last.is_empty() or float(_last[0][0]) < EVEN_S:
		return false
	var now: Vector2 = _last[-1][1]
	var speed := now.length()
	if speed < SPEED.x or speed > SPEED.y or absf(way.cross(now / speed)) < ACROSS:
		return false
	for one: Array in _last:
		if (one[1] as Vector2).distance_to(now) > EVEN_CHANGE:
			return false
	return true


## True in the first moment of such a walk too: I go across the street at the speed of a person, and I did not go back. Nobody sounds
## the horn at me then (PT-109, 2026-12-26: with 2 pictures in a second, a horn sounded before the riders trusted me).
func goes_over(way: Vector2) -> bool:
	if _last.is_empty():
		return false
	var now: Vector2 = _last[-1][1]
	var speed := now.length()
	if speed < SPEED.x or speed > SPEED.y or absf(way.cross(now / speed)) < ACROSS:
		return false
	return not _last.any(func(one: Array) -> bool: return (one[1] as Vector2).dot(now) < 0.0)


## Each frame on foot: my place, and if I am on the asphalt. True when I come from the asphalt on the other side of a street, and
## walked at an even speed (R4).
func is_done(on_asphalt: bool, at: Vector2, even: bool, delta: float) -> bool:
	if on_asphalt:
		if _from == Vector2.INF:
			_from = at
			_all_s = 0.0
			_even_s = 0.0
		_to = at
		_all_s += delta
		_even_s += delta if even else 0.0
		return false
	if _from == Vector2.INF:
		return false
	if even and _to.distance_to(_from) <= STREET_M and at.distance_to(_to) < CrossingWay.MEDIAN_M:
		# A median, or the line between the two halves of a street: my way goes on (PT-109, 2026-12-27: one picture on the line in
		# the middle of Thùy Vân, and I did not get the card).
		_all_s += delta
		_even_s += delta
		return false
	var done := _to.distance_to(_from) > STREET_M and _even_s > _all_s * EVEN_PART
	_from = Vector2.INF
	return done


## For the record of a play test: my way on the asphalt until now.
func text() -> String:
	return "on the asphalt from %s to %s, %.1f s, even %.1f s" % [_from, _to, _all_s, _even_s]


## I am not in the street any more (on the scooter).
func forget() -> void:
	_from = Vector2.INF
	_last.clear()


## True when a vehicle that goes straight on at its speed is past before the person comes to its line, with PAST_GAP between the two. "aside"
## is how far the person is to the right of the vehicle (m); the others are those of band().
static func is_past_before(aside: float, across: float, gap: float, closing: float, long: float, half: float) -> bool:
	if closing < PAST_LEAST_MS or aside * across > 0.0 or absf(across) < 0.2:
		return false
	var time := maxf(gap + long + 2.0 * HALF, 0.0) / closing
	return absf(aside) - absf(across) * time > HALF + half + PAST_GAP


## The part of the road that a person closes for a vehicle, from side to side (m, to the right of the line of the lane):
## (from, to). "side" and "across" are the place and the speed of the person along that direction, "gap" the distance along
## the lane from the front of the vehicle to the person, "closing" the speed at which it gets smaller, "long" the length of the
## vehicle, and "half" the half of its width.
static func band(side: float, across: float, gap: float, closing: float, long: float, half: float) -> Vector2:
	var fast := maxf(closing, 0.8)
	var first := side + across * maxf(gap, 0.0) / fast
	var last := side + across * maxf(gap + long + 2.0 * HALF, 0.0) / fast
	if absf(across) < 0.2:
		return Vector2(minf(first, last) - HALF - BESIDE - half, maxf(first, last) + HALF + BESIDE + half)
	if across > 0.0:
		return Vector2(first - HALF - BEHIND - half, last + HALF + IN_FRONT + half)
	return Vector2(last - HALF - IN_FRONT - half, first + HALF + BEHIND + half)
