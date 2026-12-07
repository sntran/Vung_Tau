class_name BoidsSteer
extends RefCounted
## Plan 0032, D2 (way B): the steering rules of boids_steer of the library
## boids (commit e0f78a6), for boids on the ground (two numbers). Each rule
## is a function with no state: it gives a force (a Vector2) for a boid (b:
## its pos, vel, max_speed and body) and its inputs. The names, the
## arguments and the results are those of the library; the unit test
## tests/unit/test_boids_steer.gd compares them with its numbers.
##
## The library has one function for each number of arguments
## (separation/2 and separation/4, dodge/5 and dodge/6). Here the last
## arguments have defaults: "own" NAN is the function with fewer arguments.

## A generator for the rules that need a random direction (a neighbor at the
## position of the boid). The library uses the generator of the process.
static var rng := RandomNumberGenerator.new()


## The direction of the movement: a vector of length 1, or zero.
static func heading(b: BoidsBoid) -> Vector2:
	return BoidsVec.normalize(b.vel)


## Move to the point target at the maximum speed.
static func seek(b: BoidsBoid, target: Vector2) -> Vector2:
	return BoidsVec.set_norm(target - b.pos, b.max_speed) - b.vel


## Move away from the point target at the maximum speed.
static func flee(b: BoidsBoid, target: Vector2) -> Vector2:
	return BoidsVec.set_norm(b.pos - target, b.max_speed) - b.vel


## Move to the point target, slower in the radius slow_radius, and stop there.
static func arrive(b: BoidsBoid, target: Vector2, slow_radius: float) -> Vector2:
	var offset := target - b.pos
	var d := BoidsVec.norm(offset)
	var speed := b.max_speed * d / slow_radius if d < slow_radius else b.max_speed
	return BoidsVec.set_norm(offset, speed) - b.vel


## Move to where a target at pos with the velocity vel will be.
static func pursue(b: BoidsBoid, pos: Vector2, vel: Vector2, max_time: float) -> Vector2:
	return seek(b, _predict(b, pos, vel, max_time))


## Move away from where a target at pos with the velocity vel will be.
static func evade(b: BoidsBoid, pos: Vector2, vel: Vector2, max_time: float) -> Vector2:
	return flee(b, _predict(b, pos, vel, max_time))


## The time to the target at the maximum speed gives the prediction.
static func _predict(b: BoidsBoid, pos: Vector2, vel: Vector2, max_time: float) -> Vector2:
	var time := 0.0
	if b.max_speed > 0.0:
		time = minf(BoidsVec.dist(b.pos, pos) / b.max_speed, max_time)
	return pos + vel * time


## Move to a point (point: a vector of length 1) on a circle of the radius
## "radius" at the distance "distance" ahead.
static func wander(b: BoidsBoid, point: Vector2, distance: float, radius: float) -> Vector2:
	var ahead := heading(b) * distance
	return BoidsVec.set_norm(ahead + point * radius, b.max_speed) - b.vel


## Move away from the neighbors. With "own" (the radius of the body of the
## boid), the neighbors with the edge of their body at "reach" at most from
## the edge of the body of the boid, by the distance between the edges.
static func separation(b: BoidsBoid, neighbors: Array, own := NAN, reach := INF) -> Vector2:
	var sx := 0.0
	var sy := 0.0
	if is_nan(own):
		for n: BoidsNeighbor in neighbors:
			if n.dist > 0.0:
				var k := -1.0 / (n.dist * n.dist)
				sx += n.offset.x * k
				sy += n.offset.y * k
			else:
				# A neighbor at the position of the boid: a random direction.
				var r := BoidsVec.random_unit(rng)
				sx += r.x
				sy += r.y
	else:
		var heights := BoidsBody.span(b.body)
		for n: BoidsNeighbor in neighbors:
			if n.dist > 0.0:
				var sum_radii := _radii(own, heights, n.body)
				var gap := n.dist - sum_radii
				if gap <= reach:
					# The distance between the edges, for the force: at least
					# 1 % of the sum of the radii.
					var least := sum_radii * 0.01
					var k := -1.0 / (n.dist * (gap if gap > least else least))
					sx += n.offset.x * k
					sy += n.offset.y * k
			else:
				var r := BoidsVec.random_unit(rng)
				sx += r.x
				sy += r.y
	return _wanted(sx, sy, b.vel, b.max_speed)


## BoidsBody.radii() with the body of the neighbor: a rule calls it for
## each neighbor at each step.
static func _radii(own: float, heights: Vector2, body: BoidsBody) -> float:
	if body != null:
		return own + body.radius if heights.x <= body.top and body.bottom <= heights.y else 0.0
	return own if heights.x == 0.0 else 0.0


## Move in the mean direction of the neighbors.
static func alignment(b: BoidsBoid, neighbors: Array) -> Vector2:
	var sx := 0.0
	var sy := 0.0
	for n: BoidsNeighbor in neighbors:
		sx += n.vel.x
		sy += n.vel.y
	return _wanted(sx, sy, b.vel, b.max_speed)


## The force for a wanted direction (x, y). No direction gives no force.
static func _wanted(x: float, y: float, vel: Vector2, max_speed: float) -> Vector2:
	var n := sqrt(x * x + y * y)
	if n == 0.0:
		return Vector2.ZERO
	var k := max_speed / n
	return Vector2(x * k - vel.x, y * k - vel.y)


## Move to the center of the neighbors.
static func cohesion(b: BoidsBoid, neighbors: Array) -> Vector2:
	if neighbors.is_empty():
		return Vector2.ZERO
	var sx := 0.0
	var sy := 0.0
	for n: BoidsNeighbor in neighbors:
		sx += n.offset.x
		sy += n.offset.y
	var center := Vector2(b.pos.x + sx / neighbors.size(), b.pos.y + sy / neighbors.size())
	return seek(b, center)


## Go around the obstacles ({"pos": Vector2, "radius": float} each) that are
## ahead, within "ahead", with the space "clearance" to their edge.
static func avoid(b: BoidsBoid, obstacles: Array, ahead: float, clearance: float) -> Vector2:
	var h := heading(b)
	var best: Array = []
	for o: Dictionary in obstacles:
		var t := _threat(b.pos, h, o.pos, o.radius, ahead, clearance)
		if not t.is_empty() and (best.is_empty() or _less(t, best)):
			best = t
	if best.is_empty():
		return Vector2.ZERO
	return (best[2] as Vector2) * (b.max_speed * best[1])


## A threat is [hit, urgency, direction]: the distance to the point of
## contact along the direction of the boid, how much force it needs (0 to
## 1), and the direction of the force. [] is no threat.
static func _threat(pos: Vector2, h: Vector2, center: Vector2, radius: float, ahead: float, clearance: float) -> Array:
	var offset := center - pos
	var d := BoidsVec.norm(offset)
	var reach := radius + clearance
	var forward := BoidsVec.dot(offset, h)
	var side := offset - h * forward
	var side_dist := BoidsVec.norm(side)
	if d < radius:
		# In the obstacle: move out, away from the center.
		return [-radius, 1.0, _out(offset, d, h)]
	if forward <= 0.0 or side_dist >= reach:
		return []
	var hit_at := maxf(forward - sqrt(reach * reach - side_dist * side_dist), 0.0)
	if hit_at < ahead:
		return [hit_at, 1.0 - hit_at / ahead, _aside(side, side_dist, h)]
	return []


## The order of two threats as in the library (a sort of the tuples): the
## hit, then the urgency, then the direction.
static func _less(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	if a[1] != b[1]:
		return a[1] < b[1]
	var da: Vector2 = a[2]
	var db: Vector2 = b[2]
	return da.x < db.x if da.x != db.x else da.y < db.y


static func _out(offset: Vector2, d: float, h: Vector2) -> Vector2:
	if d == 0.0:
		# At the center, each direction goes out: continue ahead.
		return BoidsVec.random_unit(rng) if BoidsVec.norm(h) == 0.0 else h
	return offset * (-1.0 / d)


static func _aside(side: Vector2, side_dist: float, h: Vector2) -> Vector2:
	if side_dist == 0.0:
		# With the center exactly ahead, a side has no better direction.
		return BoidsVec.orthogonal(h)
	return side * (-1.0 / side_dist)


## Stay in the box bounds ([lo, hi]): near a side (in the margin), move
## away from it at the maximum speed.
static func contain(b: BoidsBoid, bounds: Array, margin: float) -> Vector2:
	var lo: Vector2 = bounds[0]
	var hi: Vector2 = bounds[1]
	return Vector2(_contain1(b.pos.x, b.vel.x, lo.x, hi.x, margin, b.max_speed),
			_contain1(b.pos.y, b.vel.y, lo.y, hi.y, margin, b.max_speed))


static func _contain1(p: float, v: float, lo: float, hi: float, margin0: float, speed: float) -> float:
	var margin := minf(margin0, (hi - lo) / 2.0)
	if p < lo + margin:
		return speed - v
	if p > hi - margin:
		return -speed - v
	return 0.0


## Move along the path (its points in order): to the point "ahead" meters
## after the point of the path nearest to the place of the boid "predict"
## seconds later. At the end of a path that is not a loop, arrive there.
static func follow(b: BoidsBoid, path: Array, ahead: float, predict: float, loop: bool) -> Vector2:
	return follow_on(b, segments_of(path, loop), path, ahead, predict, loop)


## follow() with the parts of the path from segments_of(): a boid makes them
## one time for its rule.
static func follow_on(b: BoidsBoid, segments: Array, path: Array, ahead: float, predict: float, loop: bool) -> Vector2:
	var total: float = segments[segments.size() - 1][3] if not segments.is_empty() else 0.0
	var future := b.pos + b.vel * predict
	var along := _nearest(future, segments) + ahead
	if loop and total > 0.0:
		return seek(b, _point_at(segments, along - total * floorf(along / total)))
	if along < total:
		return seek(b, _point_at(segments, along))
	return arrive(b, path[path.size() - 1], maxf(ahead, 1.0e-9))


## [a, b, length, the length of the path to the end of the part] for each
## part of the path.
static func segments_of(path: Array, loop: bool) -> Array:
	var out: Array = []
	var count := path.size() if loop else path.size() - 1
	var total := 0.0
	for i in count:
		var a: Vector2 = path[i]
		var c: Vector2 = path[(i + 1) % path.size()]
		var length := BoidsVec.dist(a, c)
		total += length
		out.append([a, c, length, total])
	return out


## The distance along the path of its point nearest to "point".
static func _nearest(point: Vector2, segments: Array) -> float:
	var best := INF
	var best_along := 0.0
	var start := 0.0
	for s: Array in segments:
		var a: Vector2 = s[0]
		var c: Vector2 = s[1]
		var length: float = s[2]
		# The projection on the part, BoidsVec.lerp() and BoidsVec.dist2(),
		# with no calls.
		var ac := c - a
		var t := 0.0
		if length != 0.0:
			var ap := point - a
			t = maxf(0.0, minf(1.0, (float(ap.x) * ac.x + float(ap.y) * ac.y) / (length * length)))
		var v := point - (a + ac * t)
		var d2 := float(v.x) * v.x + float(v.y) * v.y
		if best == INF or d2 < best:
			best = d2
			best_along = start + t * length
		start += length
	return best_along


static func _point_at(segments: Array, along: float) -> Vector2:
	for i in segments.size():
		var s: Array = segments[i]
		var length: float = s[2]
		if along <= length or i == segments.size() - 1:
			if length > 0.0:
				return BoidsVec.lerp(s[0], s[1], minf(along / length, 1.0))
			return s[0]
		along -= length
	return Vector2.ZERO


## Keep the speed "speed" in the direction of the movement.
static func cruise(b: BoidsBoid, speed: float) -> Vector2:
	return heading(b) * (speed - BoidsVec.norm(b.vel))


## Follow a leader at pos with the velocity vel: arrive at the point
## "distance" behind it, and move out of its way ahead of it.
static func leader(b: BoidsBoid, pos: Vector2, vel: Vector2, distance: float, slow_radius: float) -> Vector2:
	var direction := BoidsVec.normalize(vel)
	var behind := pos - direction * distance
	var ahead := pos + direction * distance
	var force := arrive(b, behind, slow_radius)
	if BoidsVec.norm2(direction) > 0.0 and BoidsVec.dist(b.pos, ahead) <= distance:
		return force + evade(b, pos, vel, INF)
	return force


## Move to the side, away from the neighbor that comes nearer than "radius"
## first, within "horizon" seconds. With "brake" false, the force has no
## part against the velocity. With "own" (the radius of the body of the
## boid), "radius" is between the edges of the two bodies.
static func dodge(b: BoidsBoid, neighbors: Array, radius: float, horizon: float, brake := true, own := NAN) -> Vector2:
	var heights := BoidsBody.span(b.body)
	var points := is_nan(own)
	var vel := b.vel
	var best_time := INF
	var best_away := Vector2.ZERO
	for n: BoidsNeighbor in neighbors:
		var r := radius if points else radius + _radii(own, heights, n.body)
		# The moment when the neighbor is the nearest, and the direction away
		# from it then (no dodge when it does not come nearer than r within
		# the horizon).
		var relative := n.vel - vel
		var speed2 := float(relative.x) * relative.x + float(relative.y) * relative.y
		if speed2 <= 0.0:
			continue
		var time := -(float(n.offset.x) * relative.x + float(n.offset.y) * relative.y) / speed2
		if time <= 0.0 or time >= horizon:
			continue
		var gap := n.offset + relative * time
		var d := sqrt(float(gap.x) * gap.x + float(gap.y) * gap.y)
		if d >= r:
			continue
		var away := BoidsVec.orthogonal(relative) if d == 0.0 else gap * (-1.0 / d)
		if time < best_time or (time == best_time and (away.x < best_away.x or (away.x == best_away.x and away.y < best_away.y))):
			best_time = time
			best_away = away
	if best_time == INF:
		return Vector2.ZERO
	var force := best_away * (b.max_speed * (1.0 - best_time / horizon))
	return force if brake else _no_brake(force, b.vel)


## A force with no part against the velocity vel.
static func _no_brake(force: Vector2, vel: Vector2) -> Vector2:
	var d := BoidsVec.dot(force, vel)
	if d < 0.0:
		return force - vel * (d / BoidsVec.norm2(vel))
	return force


## Move in the direction of a field.
static func flow(b: BoidsBoid, direction: Vector2) -> Vector2:
	return _wanted(direction.x, direction.y, b.vel, b.max_speed)


## Move away from the points of walls nearer than "margin".
static func walls(b: BoidsBoid, points: Array, margin: float) -> Vector2:
	var sum := Vector2.ZERO
	var total := 0.0
	var most := 0.0
	for p: Vector2 in points:
		var away := b.pos - p
		var d := BoidsVec.norm(away)
		if d > 0.0 and d < margin:
			var weight := 1.0 - d / margin
			sum += away * (weight / d)
			total += weight
			most = maxf(most, weight)
	if total == 0.0:
		return sum
	return sum * (b.max_speed * most / total)
