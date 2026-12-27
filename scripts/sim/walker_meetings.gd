class_name WalkerMeetings
extends RefCounted
## The count of the meetings of two walkers (PT-93, plan 0032, R8 and D10).
## Two walkers meet when they come nearer than MEET_M from the front: their
## fronts are opposed, and the second walker is in front of the first. The
## meeting ends when they are farther than APART_M. A meeting in which a
## walker turns at the end of its way does not count.
##
## Plan 0032, Q8 (my answer of 2026-12-12): a meeting passes when no walker of
## the two stood more than STAND_S or turned back, and no body came into the
## other. Before, a meeting passed when the two changed places along the front
## of the first: at a corner where the two ways go apart, two walkers that go
## on with no stop stay "in front" of each other (test_walker_meetings.gd).

const MEET_M := 2.0
const APART_M := 3.0
## A walker that goes less than STILL_SPEED (m/s) in a frame stands.
const STILL_SPEED := 0.15
## The longest time that a walker of a meeting can stand (s).
const STAND_S := 3.0
## A body comes into the other when the two centers are nearer than two
## bodies less MARGIN (m), as a walker in my body in PT-93.
const MARGIN := 0.05

var met := 0
var passed := 0
var not_passed: Array = []
var _open := {}
## Each walker: its place in the last frame, and the time that it stands now.
var _last := {}
var _still := {}


## One frame of "dt" s. Each walker is {"id", "at" (Vector2), "front"
## (Vector2), "ends", "holds"}: "ends" counts its turns at the end of its way,
## "holds" its turns back where it did not go on. "still" (when it is there): the longest time that it stood without a stop until now,
## measured in the steps of the simulation. A frame of 3 s of the game says only that the walker is near its last
## place: it can have stepped aside and come back (PT-93, 2026-12-27: "stood 3.8 s", and in the steps it stood 0.4 s).
func observe(dt: float, walkers: Array) -> void:
	for w: Dictionary in walkers:
		var id := int(w.id)
		var at: Vector2 = w.at
		if w.has("still"):
			_still[id] = float(w.still)
		elif dt > 0.0 and _last.has(id) and at.distance_to(_last[id]) < STILL_SPEED * dt:
			_still[id] = float(_still.get(id, 0.0)) + dt
		else:
			_still[id] = 0.0
		_last[id] = at
	var touch := 2.0 * ShowcasePeople.BODY_RADIUS - MARGIN
	for i in walkers.size():
		for j in range(i + 1, walkers.size()):
			var a: Dictionary = walkers[i]
			var b: Dictionary = walkers[j]
			var key := "%d:%d" % [a.id, b.id]
			var pa: Vector2 = a.at
			var pb: Vector2 = b.at
			var gap := pa.distance_to(pb)
			if _open.has(key):
				var m: Dictionary = _open[key]
				m.least = minf(m.least, gap)
				m.stood = maxf(m.stood, maxf(_still[int(a.id)], _still[int(b.id)]))
				if gap > APART_M:
					_open.erase(key)
					# A turn at the end of a way in the meeting: not a meeting of two that pass.
					if int(a.ends) != int(m.ends_a) or int(b.ends) != int(m.ends_b):
						continue
					met += 1
					var why: Array[String] = []
					if m.stood > STAND_S:
						why.append("a walker stood %.1f s" % m.stood)
					if int(a.holds) != int(m.holds_a) or int(b.holds) != int(m.holds_b):
						why.append("a walker turned back")
					if m.least < touch:
						why.append("the two were %.2f m apart" % m.least)
					if why.is_empty():
						passed += 1
					else:
						not_passed.append("walkers %d and %d at (%.0f, %.0f): %s" % [a.id, b.id, pa.x, pa.y, ", ".join(why)])
				continue
			if gap >= MEET_M:
				continue
			var front_a: Vector2 = a.front
			var front_b: Vector2 = b.front
			if front_a.dot(front_b) < -0.5 and (pb - pa).dot(front_a) > 0.0:
				_open[key] = {"ends_a": int(a.ends), "ends_b": int(b.ends), "holds_a": int(a.holds),
						"holds_b": int(b.holds), "least": gap,
						"stood": maxf(_still[int(a.id)], _still[int(b.id)])}
