class_name BoidsBoid
extends RefCounted
## Plan 0032, D2 (way B): a boid and one step of it, as boids_boid of the
## library boids (commit e0f78a6), for boids on the ground (two numbers).
## The options, the rules and their options, perceive/3, force/3,
## integrate/4 and step/4 give the results of the library; the unit test
## tests/unit/test_boids_boid.gd compares them with its numbers.
##
## Not in the port, because the traffic does not use them: the grids
## (boids_grid: the option grid, the rule walls, the cells that stop or hide
## a boid), the fields of the world (flow with {named, Name}), the terrain
## of an obstacle, the sight through obstacles and bodies (opacity), three
## dimensions, and the processes (gen_boid: the clock of each boid, and
## boids_world). TownSim (scripts/sim/) gives the clock and the neighbors.

const FULL_CIRCLE := 6.283185307179586

## The rules of the library and their options: [necessary, optional].
const KEYS := {
	&"separation": [[], ["radius", "groups", "oncoming"]],
	&"alignment": [[], ["radius", "groups", "oncoming"]],
	&"cohesion": [[], ["radius", "groups", "oncoming"]],
	&"seek": [["target"], []],
	&"flee": [["target"], ["radius"]],
	&"arrive": [["target"], ["slow_radius"]],
	&"pursue": [["target"], ["max_time"]],
	&"evade": [["target"], ["radius", "max_time"]],
	&"wander": [[], ["distance", "radius", "jitter"]],
	&"avoid": [[], ["lookahead", "clearance"]],
	&"contain": [[], ["bounds", "margin"]],
	&"follow": [["path"], ["ahead", "predict", "loop"]],
	&"cruise": [[], ["speed"]],
	&"leader": [["target"], ["distance", "slow_radius"]],
	&"dodge": [[], ["radius", "horizon", "groups", "brake"]],
	&"flow": [["field"], ["predict"]],
	&"walls": [[], ["margin"]],
}

## The most contacts with walls in the movement of one step.
const CONTACTS := 3

static var _next_id := 0

var id: Variant
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var group: StringName = &"default"
var data: Variant
var max_speed := 10.0
var min_speed := 0.0
var max_force := 20.0
var mass := 1.0
var perception := 10.0
var fov := FULL_CIRCLE
## The most neighbors that the boid sees; 0 is no limit (infinity).
var max_neighbors := 0
## Each rule: {"name": the name (a StringName, [name, id], or a Callable),
## "base": the rule of the library, "weight", "opts"}, and what the rule
## needs at each step and that does not change (_rule()).
var rules: Array[Dictionary] = []
## &"sum" or &"priority".
var combine: StringName = &"sum"
var body: BoidsBody
## What a rule keeps for the next step (wander), by the name of the rule.
var memory := {}
var state: Variant
## The generator of the rules that need a random direction (wander).
var rng := RandomNumberGenerator.new()


## boids_boid:new/1. The options have the names of the library: pos (a
## Vector2, necessary), vel, id, group, data, max_speed, min_speed,
## max_force, mass, perception, fov, max_neighbors (0 for infinity), rules
## ([name, weight] or [name, weight, opts] each), combine, body (the options
## of BoidsBody.make() or a BoidsBody), state. Null for a bad option.
static func make(opts: Dictionary) -> BoidsBoid:
	if not opts.get("pos") is Vector2:
		push_error("BoidsBoid: the option pos is necessary (a Vector2)")
		return null
	var b := BoidsBoid.new()
	if opts.has("id"):
		b.id = opts.id
	else:
		_next_id += 1
		b.id = _next_id
	if not opts.has("rules"):
		b.rules = _default_rules()
	for key: String in opts:
		if key == "id":
			continue
		if not b.set_option(key, opts[key]):
			return null
	if b.min_speed > b.max_speed:
		push_error("BoidsBoid: min_speed %s is more than max_speed %s" % [b.min_speed, b.max_speed])
		return null
	return b


static func _default_rules() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Array in [[&"separation", 1.5], [&"alignment", 1.0], [&"cohesion", 1.0]]:
		out.append(_rule(r))
	return out


## boids_boid:update/2 for one option. False for a bad option.
func set_option(key: String, value: Variant) -> bool:
	match key:
		"pos", "vel":
			if not value is Vector2:
				return _bad(key, value)
			set(key, value)
		"group":
			group = StringName(value)
		"data", "state":
			set(key, value)
		"max_speed", "min_speed", "max_force", "perception", "fov":
			if not _is_size(value):
				return _bad(key, value)
			set(key, float(value))
		"mass":
			if not _is_size(value) or float(value) <= 0.0:
				return _bad(key, value)
			mass = float(value)
		"max_neighbors":
			if not (value is int or value is float) or int(value) < 0:
				return _bad(key, value)
			max_neighbors = int(value)
		"combine":
			if not StringName(value) in [&"sum", &"priority"]:
				return _bad(key, value)
			combine = StringName(value)
		"body":
			if value == null:
				body = null
			elif value is BoidsBody:
				body = value
			elif value is Dictionary:
				body = BoidsBody.make(value)
				if body == null:
					return _bad(key, value)
			else:
				return _bad(key, value)
		"rules":
			var checked: Array[Dictionary] = []
			for r: Variant in value:
				if r is Dictionary:
					# From ready_rule(): it is good.
					checked.append(r)
					continue
				if not r is Array or not check_rule(r):
					return _bad(key, r)
				checked.append(_rule(r))
			rules = checked
			if memory.is_empty():
				return true
			# A rule that the boid has no more has no memory.
			var names: Array = []
			for r: Dictionary in rules:
				names.append(r.name)
			for kept: Variant in memory.keys():
				if not kept in names:
					memory.erase(kept)
		_:
			return _bad(key, value)
	return true


static func _bad(key: String, value: Variant) -> bool:
	push_error("BoidsBoid: bad option %s: %s" % [key, value])
	return false


static func _is_size(value: Variant) -> bool:
	return (value is float or value is int) and float(value) >= 0.0


## The rule of the library of a name: seek for &"seek" and for [&"seek", id].
static func base_of(rule_name: Variant) -> Variant:
	if rule_name is Array:
		return StringName(rule_name[0])
	if rule_name is Callable:
		return rule_name
	return StringName(rule_name)


## A rule that many boids have with the same options: the option "rules" also takes this result in the place of [name, weight, opts],
## and does not check it again (PT-94). Empty for a bad rule.
static func ready_rule(r: Array) -> Dictionary:
	return _rule(r) if check_rule(r) else {}


## ready_rule() for [&"follow", weight, {"path": path, "ahead": ahead}] with a path of one point or more.
static func follow_rule(path: PackedVector2Array, weight: float, ahead: float) -> Dictionary:
	return {"name": &"follow", "base": &"follow", "weight": weight, "opts": {"path": path, "ahead": ahead},
			"parts": BoidsPath.make(path, false)}


static func _rule(r: Array) -> Dictionary:
	var opts: Dictionary = r[2] if r.size() > 2 else {}
	var rule_name: Variant = r[0]
	if rule_name is String:
		rule_name = StringName(rule_name)
	var out := {"name": rule_name, "base": base_of(rule_name), "weight": float(r[1]), "opts": opts}
	# What does not change from step to step: the parts of a path, and the
	# options of the choice of the neighbors.
	match out.base:
		&"follow":
			if not opts.get("path", []).is_empty():
				out["parts"] = BoidsPath.make(opts.path, opts.get("loop", false))
		&"separation":
			var wide := opts.duplicate()
			wide["radius"] = INF
			out["wide"] = wide
			# No neighbor, no force: force() leaves the rule out.
			out["needs_neighbors"] = true
		&"dodge":
			var no_radius := opts.duplicate()
			no_radius.erase("radius")
			out["no_radius"] = no_radius
	return out


## True for a rule that the library takes: a known name with its necessary
## options and no other options, each with a good value, or a Callable
## (boid, neighbors, seen) -> Vector2 with no options.
static func check_rule(r: Array) -> bool:
	if r.size() < 2 or r.size() > 3 or not (r[1] is float or r[1] is int):
		return false
	var opts: Variant = r[2] if r.size() > 2 else {}
	if not opts is Dictionary:
		return false
	var base: Variant = base_of(r[0])
	if base is Callable:
		return (opts as Dictionary).is_empty()
	if not KEYS.has(base):
		return false
	var necessary: Array = KEYS[base][0]
	var optional: Array = KEYS[base][1]
	for key: String in necessary:
		if not opts.has(key):
			return false
	for key: Variant in opts:
		if not str(key) in necessary and not str(key) in optional:
			return false
		if not _opt_ok(base, str(key), opts[key]):
			return false
	return true


static func _opt_ok(base: StringName, key: String, value: Variant) -> bool:
	match key:
		"groups":
			return value is Array or StringName(str(value)) in [&"all", &"same"]
		"oncoming", "brake", "loop":
			return value is bool
		"target":
			return value is Vector2 or (value is Dictionary and (value.has("boid") or value.has("group") or value.has("related")))
		"bounds":
			return value is Array and value.size() == 2 and value[0] is Vector2 and value[1] is Vector2 \
					and value[0].x < value[1].x and value[0].y < value[1].y
		"path":
			# The port also takes the packed array of the game.
			if value is PackedVector2Array:
				return not value.is_empty()
			if not value is Array or (value as Array).is_empty():
				return false
			for p: Variant in value:
				if not p is Vector2:
					return false
			return true
		"field":
			return value is Vector2 or value is Callable
	# A radius or a time can be infinity (INF); a number of wander or dodge not.
	if (key == "radius" and base != &"wander" and base != &"dodge") or key == "max_time":
		return _is_size(value)
	return _is_size(value) and float(value) != INF


## Two ids are the same id: the same type and the same value.
static func same_id(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b


## --- One step -------------------------------------------------------------


## The distance to which the boid needs its neighbors: its perception, or
## more for the rule avoid at a high speed.
func reach() -> float:
	var speed := maxf(max_speed, BoidsVec.norm(vel))
	var out := perception
	var found := false
	for r: Dictionary in rules:
		if r.base is StringName and r.base == &"avoid":
			found = true
			out = maxf(out, speed * float(r.opts.get("lookahead", 1.0)) + float(r.opts.get("clearance", perception / 10.0)))
	if not found:
		out = maxf(out, speed * 1.0 + perception / 10.0)
	return out


## The neighbors that the boid sees, from "near" (the neighbors in its
## perception, the nearest first): not the boid itself, in its field of view,
## and max_neighbors at most.
func perceive(near: Array, _seen := {}) -> Array:
	var h := BoidsVec.normalize(vel)
	var all := fov >= FULL_CIRCLE or BoidsVec.norm2(h) == 0.0
	var cos_half := cos(fov / 2.0)
	var out: Array = []
	for n: BoidsNeighbor in near:
		if same_id(n.id, id):
			continue
		if all or n.dist == 0.0 or BoidsVec.dot(h, n.offset) / n.dist >= cos_half:
			out.append(n)
			if max_neighbors > 0 and out.size() >= max_neighbors:
				break
	return out


## True when the boid or a neighbor has a body.
func bodies(near: Array) -> bool:
	if body != null:
		return true
	for n: BoidsNeighbor in near:
		if n.body != null:
			return true
	return false


## The circles of the blocked bodies near the boid that stop it:
## [center, radius] each, with the radius of the boid in the radius.
func blockers(near: Array) -> Array:
	var own := BoidsBody.radius_of(body)
	var heights := BoidsBody.span(body)
	var out: Array = []
	for n: BoidsNeighbor in near:
		if n.body == null or not n.body.blocked or same_id(n.id, id):
			continue
		if n.body.radius + own > 0.0 and n.body.bottom <= heights.y and heights.x <= n.body.top:
			out.append([pos + n.offset, n.body.radius + own])
	return out


## The force of each rule, with its weight: [name, force] each. A rule that
## keeps a memory (wander) changes the memory of the boid.
func forces(neighbors: Array, seen: Dictionary) -> Array:
	var out: Array = []
	for r: Dictionary in rules:
		var force: Variant = _apply_rule(r, neighbors, seen)
		if force is Array:
			memory[r.name] = force[1]
			force = force[0]
		out.append([r.name, (force as Vector2) * float(r.weight)])
	return out


## The force of the rules together: the sum (combine sum) or the forces in
## the order of the rules until max_force (combine priority).
func force(neighbors: Array, seen: Dictionary) -> Vector2:
	if combine == &"sum":
		# As forces(), with no list. D-0035-14: the two rules of each vehicle
		# at each step (follow and cruise) come first, and a rule for the
		# neighbors costs nothing when there are none.
		var alone := neighbors.is_empty()
		var sum := Vector2.ZERO
		for r: Dictionary in rules:
			var f: Variant
			var base: Variant = r.base
			if base is Callable:
				f = (base as Callable).call(self, neighbors, seen)
			elif base == &"follow":
				var opts: Dictionary = r.opts
				f = BoidsSteer.follow_on(self, r.parts, opts.get("ahead", perception), opts.get("predict", 0.5), opts.get("loop", false))
			elif base == &"cruise":
				# BoidsSteer.cruise(), with no calls.
				var n := sqrt(float(vel.x) * vel.x + float(vel.y) * vel.y)
				f = vel * (1.0 / n) * (float(r.opts.get("speed", max_speed)) - n) if n != 0.0 else Vector2.ZERO
			elif alone and r.has("needs_neighbors"):
				continue
			else:
				f = _apply_rule(r, neighbors, seen)
			if f is Array:
				memory[r.name] = f[1]
				f = f[0]
			sum = (f as Vector2) * float(r.weight) + sum
		var size2 := float(sum.x) * sum.x + float(sum.y) * sum.y
		return sum * (max_force / sqrt(size2)) if size2 > max_force * max_force else sum
	var all := forces(neighbors, seen)
	var left := max_force
	var acc := Vector2.ZERO
	for f: Array in all:
		if left <= 0.0:
			break
		var part := BoidsVec.limit(f[1], left)
		left -= BoidsVec.norm(part)
		acc += part
	return acc


## Move the boid with the force for dt seconds. The blocked bodies near it
## (seen.blockers) stop it: it slides along their edge.
func integrate(f: Vector2, seen: Dictionary, dt: float) -> void:
	if dt <= 0.0:
		return
	var circles: Array = seen.get("blockers", [])
	var vel1 := vel + f * (dt / mass)
	# _speed(), with no call.
	var s := sqrt(float(vel1.x) * vel1.x + float(vel1.y) * vel1.y)
	if s > max_speed:
		vel1 *= max_speed / s
	elif s < min_speed and s > 0.0:
		vel1 *= min_speed / s
	if circles.is_empty():
		vel = vel1
		pos += vel1 * dt
		if seen.has("wrap"):
			pos = _place(seen, pos)
		return
	var moved := _slide(circles, pos, vel1 * dt, vel1, CONTACTS)
	pos = _place(seen, moved[0])
	vel = moved[1]


## Move from "from" by "move" between the circles. At a circle, the movement
## and the velocity lose their part into the edge, and the rest continues
## from the contact. From in a circle: go out of it first.
static func _slide(circles: Array, from: Vector2, move: Vector2, v: Vector2, contacts: int) -> Array:
	var to := from + move
	if contacts <= 0:
		return [from, v]
	var contact: Variant = BoidsBody.hit(from, to, circles)
	if contact == null:
		return [to, v]
	if contact is Dictionary:
		return _slide(circles, contact.inside, move, v, contacts - 1)
	var at: Vector2 = contact[0]
	var normal: Vector2 = contact[1]
	return _slide(circles, at, _without(to - at, normal), _without(v, normal), contacts - 1)


## A vector with no part into an edge (normal has the length 1).
static func _without(v: Vector2, normal: Vector2) -> Vector2:
	return v - normal * maxf(0.0, BoidsVec.dot(v, normal))


static func _place(seen: Dictionary, p: Vector2) -> Vector2:
	if seen.get("wrap", false) and seen.has("bounds"):
		return BoidsVec.wrap(p, seen.bounds[0], seen.bounds[1])
	return p


## One step of dt seconds: the forces of the rules for the neighbors (what
## perceive() gives) and what the boid sees (seen: obstacles, bounds, wrap,
## bodies, blockers, lookup, related), then the movement.
func step(neighbors: Array, seen: Dictionary, dt: float) -> void:
	if dt <= 0.0:
		return
	var with_dt := seen
	if seen.get("dt") != dt:
		with_dt = seen.duplicate()
		with_dt["dt"] = dt
	var f := force(neighbors, with_dt)
	integrate(f, _blocked(seen, neighbors), dt)


func _blocked(seen: Dictionary, neighbors: Array) -> Dictionary:
	if seen.has("blockers") or not _sized(seen, neighbors):
		return seen
	var out := seen.duplicate()
	out["blockers"] = blockers(neighbors)
	return out


func _sized(seen: Dictionary, neighbors: Array) -> bool:
	if seen.has("bodies"):
		return seen.bodies
	return bodies(neighbors)


## --- The rules: the forces ------------------------------------------------


## The force of one rule, or [force, kept] for a rule that keeps a memory.
func _apply_rule(r: Dictionary, ns: Array, seen: Dictionary) -> Variant:
	var opts: Dictionary = r.opts
	if r.base is Callable:
		return (r.base as Callable).call(self, ns, seen)
	match r.base:
		&"separation":
			if not _sized(seen, ns):
				return BoidsSteer.separation(self, _select(ns, opts, perception / 2.0, &"all"))
			# With bodies, the radius of the rule is for the distance between
			# the edges of the two bodies.
			var reach_of: float = opts.get("radius", perception / 2.0)
			return BoidsSteer.separation(self, _select(ns, r.wide, INF, &"all"), BoidsBody.radius_of(body), reach_of)
		&"alignment":
			return BoidsSteer.alignment(self, _select(ns, opts, INF, &"same"))
		&"cohesion":
			return BoidsSteer.cohesion(self, _select(ns, opts, INF, &"same"))
		&"seek":
			return _to_target(opts, ns, seen, func(at: Vector2, _v: Vector2) -> Vector2: return BoidsSteer.seek(self, at))
		&"flee":
			return _to_target(opts, ns, seen, func(at: Vector2, _v: Vector2) -> Vector2: return BoidsSteer.flee(self, at))
		&"arrive":
			var slow: float = opts.get("slow_radius", perception)
			return _to_target(opts, ns, seen, func(at: Vector2, _v: Vector2) -> Vector2: return BoidsSteer.arrive(self, at, slow))
		&"pursue":
			var time: float = opts.get("max_time", INF)
			return _to_target(opts, ns, seen, func(at: Vector2, v: Vector2) -> Vector2: return BoidsSteer.pursue(self, at, v, time))
		&"evade":
			var time: float = opts.get("max_time", INF)
			return _to_target(opts, ns, seen, func(at: Vector2, v: Vector2) -> Vector2: return BoidsSteer.evade(self, at, v, time))
		&"wander":
			var point0: Vector2 = memory.get(r.name, BoidsVec.random_unit(rng))
			# The square root makes the change in a second the same for each
			# length of step.
			var jitter: float = float(opts.get("jitter", 2.0)) * sqrt(float(seen.get("dt", 0.0)))
			var point := _wander_point(point0, BoidsVec.random_unit(rng) * jitter)
			return [BoidsSteer.wander(self, point, opts.get("distance", 2.0), opts.get("radius", 1.0)), point]
		&"avoid":
			var obstacles: Array = []
			for o: Dictionary in seen.get("obstacles", []):
				obstacles.append({"pos": _seen_at(seen, pos, o.pos), "radius": o.radius})
			var ahead := BoidsVec.norm(vel) * float(opts.get("lookahead", 1.0))
			return BoidsSteer.avoid(self, obstacles, ahead, opts.get("clearance", perception / 10.0))
		&"contain":
			var bounds: Variant = opts.get("bounds", seen.get("bounds"))
			if bounds == null:
				return Vector2.ZERO
			return BoidsSteer.contain(self, bounds, opts.get("margin", perception))
		&"follow":
			return BoidsSteer.follow_on(self, r.parts, opts.get("ahead", perception), opts.get("predict", 0.5), opts.get("loop", false))
		&"cruise":
			return BoidsSteer.cruise(self, opts.get("speed", max_speed))
		&"leader":
			var distance: float = opts.get("distance", perception / 2.0)
			var slow: float = opts.get("slow_radius", perception)
			return _to_target(opts, ns, seen, func(at: Vector2, v: Vector2) -> Vector2: return BoidsSteer.leader(self, at, v, distance, slow))
		&"dodge":
			var near := _select(ns, r.no_radius, INF, &"all")
			var radius: float = opts.get("radius", perception / 4.0)
			var horizon: float = opts.get("horizon", 2.0)
			var brake: bool = opts.get("brake", true)
			if not _sized(seen, ns):
				return BoidsSteer.dodge(self, near, radius, horizon, brake)
			return BoidsSteer.dodge(self, near, radius, horizon, brake, BoidsBody.radius_of(body))
		&"flow":
			var field: Variant = opts.field
			var ahead := pos + vel * float(opts.get("predict", 0.5))
			var direction: Vector2 = (field as Callable).call(ahead) if field is Callable else field
			return BoidsSteer.flow(self, direction)
		&"walls":
			# The port has no grid: no wall.
			return Vector2.ZERO
	return Vector2.ZERO


## Move the point of wander a step on its circle. A step that moves the
## point to the center changes nothing.
static func _wander_point(point: Vector2, step_by: Vector2) -> Vector2:
	var moved := BoidsVec.normalize(point + step_by)
	if BoidsVec.norm2(step_by) == 0.0 or BoidsVec.norm2(moved) == 0.0:
		return point
	return moved


## The neighbors of a rule: in its radius, and of its groups. With oncoming
## false, not the neighbors that come from the front.
func _select(ns: Array, opts: Dictionary, radius0: float, groups0: Variant) -> Array:
	var radius: float = opts.get("radius", radius0)
	var groups: Variant = opts.get("groups", groups0)
	var all := _is(groups, &"all")
	var same := _is(groups, &"same")
	var listed: Array = groups if groups is Array else []
	# With oncoming false, not a neighbor from the front: the product of its
	# velocity and the velocity of the boid is less than 0.
	var oncoming: bool = opts.get("oncoming", true) != false
	if radius == INF and all and oncoming:
		return ns
	var near: Array = []
	for n: BoidsNeighbor in ns:
		if n.dist > radius:
			continue
		if not all and (n.group != group if same else not n.group in listed):
			continue
		if not oncoming and float(vel.x) * n.vel.x + float(vel.y) * n.vel.y < 0.0:
			continue
		near.append(n)
	return near


static func _is(groups: Variant, word: StringName) -> bool:
	return (groups is StringName or groups is String) and StringName(groups) == word


func _in_groups(g: StringName, groups: Variant) -> bool:
	if _is(groups, &"same"):
		return g == group
	return groups is Array and g in groups


## The force of a rule with a target. No target, or a target out of the
## radius of the rule, gives no force.
func _to_target(opts: Dictionary, ns: Array, seen: Dictionary, fn: Callable) -> Vector2:
	var radius: float = opts.get("radius", INF)
	var t: Variant = _target(opts.target, ns, seen)
	if t == null:
		return Vector2.ZERO
	if BoidsVec.dist(pos, t[0]) <= radius:
		return fn.call(t[0], t[1])
	return Vector2.ZERO


## [position, velocity] of a target, or null.
func _target(target: Variant, ns: Array, seen: Dictionary) -> Variant:
	if target is Vector2:
		return [_seen_at(seen, pos, target), Vector2.ZERO]
	if target.has("boid"):
		var other: Variant = target.boid
		if same_id(other, id):
			return null
		for n: BoidsNeighbor in ns:
			if same_id(n.id, other):
				return [n.pos, n.vel]
		if seen.has("lookup"):
			var found: Variant = (seen.lookup as Callable).call(other)
			if found is Dictionary:
				return [_seen_at(seen, pos, found.pos), found.vel]
		return null
	if target.has("related"):
		if not seen.has("related"):
			return null
		var related: Array = (seen.related as Callable).call(id, target.related)
		return null if related.is_empty() else _target({"boid": related[0]}, ns, seen)
	if target.has("group"):
		for n: BoidsNeighbor in ns:
			if n.group == StringName(target.group):
				return [n.pos, n.vel]
	return null


## With wrap, a boid sees a point at the nearest of its positions.
static func _seen_at(seen: Dictionary, from: Vector2, to: Vector2) -> Vector2:
	if seen.get("wrap", false) and seen.has("bounds"):
		return from + BoidsVec.shortest(to - from, seen.bounds[0], seen.bounds[1])
	return to
