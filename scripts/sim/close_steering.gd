class_name CloseSteering
extends RefCounted
## Plan 0037, R15: how a rider goes between vehicles that are near, as a person does it. The rider looks
## along some arcs in front of the scooter, and takes the one that comes the nearest to the goal
## before it comes too near to a vehicle. The scooter goes along its heading and turns only while it goes.
## When no arc is free for a time, the rider pushes the scooter back with the feet, or turns it on its place.

## The curves (1/m) and the lengths (m) at which it looks along an arc.
const CURVES: Array[float] = [0.0, 0.14, -0.14, 0.34, -0.34, 0.7, -0.7]
const LOOKS: Array[float] = [0.35, 0.8, 1.5, 2.5, 3.8]
const BACK_LOOKS: Array[float] = [0.3, 0.7, 1.2]
## The three circles that are its body: the distance of their middles along the scooter, and their radius (m).
const ALONG := 0.6
const RADIUS := 0.36
## The gap that it keeps to a box when it can (m), and the least one.
const ROOM := 0.22
const LEAST := 0.04
## Beside a box, the first part of an arc can come this much nearer to it (m).
const EASE := 0.04
## The rear axle behind the middle (m): it follows, and the front turns out.
const REAR := 0.6
const SPEED_UP := 2.5
const BRAKE := 6.0
const CREEP := 0.9
const BACK_SPEED := 0.7
## How fast the rider turns the scooter on its place (rad/s).
const TURN_SPEED := 0.5
## A rider stops this far behind a car that stands (m; the free length of the arc): nearer, the scooter cannot turn out (on
## 2026-12-25 a scooter stood 112 s with its front wheel at a parked car, and a group behind it).
const TURN_OUT_M := 2.5
const LARGE := 1.0
## The cost of a curve (m for 1/m), and of a short arc (its part of the missing length).
const CURVE_COST := 0.6
const SHORT_COST := 1.2


## One step. "at", "heading", and "speed" are the scooter now, "goal" the place that it wants to come to, "most"
## its most speed (m/s), and "boxes" the bodies near it: [place, heading, half of the width, half of the
## length, velocity] each. "road" says if a point is on the road. With "back" it can go back.
## The result: [place, heading, speed (less than 0: back)].
static func step(at: Vector2, heading: Vector2, speed: float, goal: Vector2, most: float, boxes: Array, road: Callable,
		back: bool, dt: float) -> Array:
	var gaps := PackedFloat32Array()
	for box: Array in boxes:
		gaps.append(_gap(at, heading, box, 0.0))
	var best := INF
	var best_curve := 0.0
	var best_free := 0.0
	var best_end := -1
	var fast := maxf(speed, 1.2)
	for curve in CURVES:
		var found := _free(at, heading, curve, 1.0, LOOKS, fast, boxes, gaps, road)
		var free := found.x
		var end := _along(at, heading, curve, free)
		var cost := end[0].distance_to(goal) + absf(curve) * CURVE_COST + (LOOKS[-1] - free) * SHORT_COST
		# The heading at the end looks to the goal.
		cost += 0.8 * absf(end[1].angle_to(goal - end[0]))
		if free > 0.0 and cost < best:
			best = cost
			best_curve = curve
			best_free = free
			best_end = int(found.y)
	var behind := best_end >= 0 and float(boxes[best_end][3]) > LARGE and (boxes[best_end][4] as Vector2).length_squared() < 0.01
	if behind and best_free < TURN_OUT_M and not back:
		most = 0.0
		if speed <= BRAKE * dt:
			return [at, heading, 0.0]
	if best_free >= LOOKS[1] or (best_free > 0.0 and not back):
		var may := minf(most, sqrt(2.0 * BRAKE * 0.5 * maxf(best_free - 0.3, 0.0)) + 0.4)
		if absf(best_curve) > 0.5:
			may = minf(may, 2.2)
		var next := move_toward(maxf(speed, 0.0), may, (SPEED_UP if may > speed else BRAKE) * dt)
		# In a long frame, one step can be longer than the free part of the arc: it ends at the end of the free part.
		next = minf(next, best_free / dt)
		var to := _along(at, heading, best_curve, next * dt)
		return [to[0], to[1], next]
	if back:
		best = INF
		for curve in [0.0, 0.7, -0.7]:
			var free := _free(at, heading, curve, -1.0, BACK_LOOKS, BACK_SPEED, boxes, gaps, road).x
			var end := _along(at, heading, curve, -free)
			var cost := absf(end[1].angle_to(goal - end[0])) - free * 2.0
			if free > 0.0 and cost < best:
				best = cost
				best_curve = curve
		if best != INF:
			var to := _along(at, heading, best_curve, -BACK_SPEED * dt)
			return [to[0], to[1], -BACK_SPEED]
		# Between a parked car and other scooters: around the rear wheel, the middle, or the front wheel (PT-92: a scooter
		# stood 90 s behind a parked car, and a line of vehicles behind it).
		var most_turn := heading.angle_to(goal - at)
		var turned := heading.rotated(clampf(most_turn, -TURN_SPEED * dt, TURN_SPEED * dt))
		for pivot: float in [-REAR, 0.0, REAR]:
			var middle := at + (heading - turned) * pivot
			var clear := true
			for i in boxes.size():
				var gap := _gap(middle, turned, boxes[i], 0.0)
				if gap < LEAST and gap < gaps[i] - 0.0001:
					clear = false
					break
			if clear:
				return [middle, turned, 0.0]
	return [at, heading, 0.0]


## The free length of an arc (m), and the number of the box at its end or -1.
static func _free(at: Vector2, heading: Vector2, curve: float, way: float, looks: Array[float], fast: float, boxes: Array,
		gaps: PackedFloat32Array, road: Callable) -> Vector2:
	var free := 0.0
	for look in looks:
		var place := _along(at, heading, curve, look * way)
		if not road.call(place[0] + place[1] * way * ALONG):
			return Vector2(free, -1.0)
		var time := minf(look / fast, 1.2)
		for i in boxes.size():
			var gap := _gap(place[0], place[1], boxes[i], time)
			if gap < ROOM and gap < gaps[i] - (EASE if look < 1.0 else 0.0):
				return Vector2(free, i)
		free = look
	return Vector2(free, -1.0)


## The place and the heading at the distance d along an arc.
static func _along(at: Vector2, heading: Vector2, curve: float, d: float) -> PackedVector2Array:
	var turn := curve * d
	var end := heading.rotated(turn)
	return PackedVector2Array([at - heading * REAR + heading.rotated(turn / 2.0) * d + end * REAR, end])


## The gap between the three circles of the scooter and a box after a time.
static func _gap(at: Vector2, heading: Vector2, box: Array, time: float) -> float:
	var its: Vector2 = box[1]
	var to: Vector2 = at - (box[0] as Vector2) - (box[4] as Vector2) * time
	var x := to.cross(its)
	var y := to.dot(its)
	var dx := heading.cross(its) * ALONG
	var dy := heading.dot(its) * ALONG
	var w: float = box[2]
	var l: float = box[3]
	var least := INF
	for k: float in [0.0, 1.0, -1.0]:
		var a := absf(x + dx * k) - w
		var b := absf(y + dy * k) - l
		least = minf(least, sqrt(a * a + b * b) if a > 0.0 and b > 0.0 else maxf(a, b))
	return least - RADIUS
