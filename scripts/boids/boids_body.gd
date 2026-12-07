class_name BoidsBody
extends RefCounted
## Plan 0032, D2 (way B): the body of a boid, and the functions of
## boids_body of the library boids (commit e0f78a6) that the rules and the
## step use: radius/1, span/1, radii/3, hit/3.
##
## Not in the port: the sight through bodies and obstacles (opacity, the
## functions clarity, crowd, dim). A body with an opacity more than 0 dims
## the sight in the library; here it dims nothing (make() refuses it).

## The distance out of a circle at a contact, as a part of its radius.
const GAP := 1.0e-6
## Plan 0032, R8: a Vector2 has numbers of 32 bits (the library has numbers
## of 64 bits). Far from the origin of the world GAP is less than a step of
## such a number (at 200 m a step is about 1.5e-5 m): the point of a contact
## came back into the circle, and the slide stopped (PT-93). A point of a
## contact is at least FLOAT_STEPS steps out of the circle (out_gap()).
const FLOAT_STEPS := 4.0
## The step of a number of 32 bits, as a part of the number.
const FLOAT_STEP := 1.2e-7

var radius := 0.0
var opacity := 0.0
var blocked := false
var bottom := 0.0
var top := 0.0
var legs := 0.0
var eye := 0.0


## boids_body:body/1: the body of the options (radius, opacity, blocked,
## bottom, top, legs, eye), or null when an option is bad.
static func make(opts: Dictionary) -> BoidsBody:
	for key: Variant in opts:
		if not str(key) in ["radius", "opacity", "blocked", "bottom", "top", "legs", "eye"]:
			push_error("BoidsBody: no option %s" % key)
			return null
	var b := BoidsBody.new()
	b.radius = float(opts.get("radius", 0.0))
	b.opacity = float(opts.get("opacity", 0.0))
	b.blocked = bool(opts.get("blocked", false))
	b.bottom = float(opts.get("bottom", 0.0))
	b.top = float(opts.get("top", b.bottom))
	b.legs = float(opts.get("legs", 0.0))
	b.eye = float(opts.get("eye", b.top))
	var good := b.radius >= 0.0 and b.opacity >= 0.0 and b.opacity <= 1.0 and b.bottom >= 0.0 \
			and b.top >= b.bottom and b.legs >= 0.0 and b.bottom + b.legs <= b.top \
			and b.eye >= b.bottom and b.eye <= b.top
	if not good:
		push_error("BoidsBody: bad options %s" % opts)
		return null
	if b.opacity > 0.0:
		push_error("BoidsBody: the port has no sight through bodies (opacity %s)" % b.opacity)
		return null
	return b


## The radius of the body of a boid, or 0.0 with no body.
static func radius_of(boid_body: BoidsBody) -> float:
	return boid_body.radius if boid_body != null else 0.0


## The heights of a boid: (bottom, top) of its body, or (0, 0) for a point.
static func span(boid_body: BoidsBody) -> Vector2:
	if boid_body == null:
		return Vector2.ZERO
	return Vector2(boid_body.bottom, boid_body.top)


## The sum of the radius "own" of a boid with the heights "heights", and of
## the radius of the body of a neighbor. When the two have no height in
## common, 0.0: the two are points for each other. A neighbor with no body
## is a point on the ground.
static func radii(own: float, heights: Vector2, n: BoidsNeighbor) -> float:
	if n.body != null:
		if heights.x <= n.body.top and n.body.bottom <= heights.y:
			return own + n.body.radius
		return 0.0
	if heights.x == 0.0:
		return own
	return 0.0


## The first contact of the line from "from" to "to" with the circles
## ([center: Vector2, radius: float] each): null, [at, normal] (the place of
## the contact a very short distance out of the circle, and the direction
## into the circle), or {"inside": place} for a line that starts in a circle
## (the nearest point out of it).
static func hit(from: Vector2, to: Vector2, circles: Array) -> Variant:
	if circles.is_empty():
		return null
	var move := to - from
	var length2 := BoidsVec.norm2(move)
	var best_t := INF
	var best_center := Vector2.ZERO
	var best_radius := 0.0
	for circle: Array in circles:
		var center: Vector2 = circle[0]
		var r: float = circle[1]
		var out := from - center
		var outside := BoidsVec.norm2(out) - r * r
		var along := BoidsVec.dot(out, move)
		var root := along * along - length2 * outside
		if outside < 0.0:
			return {"inside": _edge(center, r, out, move)}
		if along < 0.0 and root > 0.0:
			# The line goes to the circle, and into it.
			var t := (-along - sqrt(root)) / length2
			# A contact after the end of the line is no contact.
			if t <= 1.0 and t < best_t:
				best_t = t
				best_center = center
				best_radius = r
	if best_t == INF:
		return null
	var touch := from + move * best_t
	var normal := BoidsVec.normalize(best_center - touch)
	return [best_center - normal * (best_radius + out_gap(best_center, best_radius)), normal]


## The point of the edge of a circle nearest to a point in it (out is the
## vector from the center to that point), a very short distance out.
static func _edge(center: Vector2, r: float, out: Vector2, move: Vector2) -> Vector2:
	var direction := Vector2(1.0, 0.0)
	if BoidsVec.norm2(out) > 0.0:
		direction = BoidsVec.normalize(out)
	elif BoidsVec.norm2(move) > 0.0:
		direction = BoidsVec.normalize(-move)
	return center + direction * (r + out_gap(center, r))


## The distance of a point of a contact out of the edge of a circle: GAP of
## its radius, as in the library, or more far from the origin (FLOAT_STEPS).
static func out_gap(center: Vector2, r: float) -> float:
	var size := maxf(absf(center.x), absf(center.y)) + r
	return maxf(r * GAP, size * FLOAT_STEP * FLOAT_STEPS)
