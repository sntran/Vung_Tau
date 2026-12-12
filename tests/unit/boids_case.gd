extends RefCounted
## Plan 0032, R3: the cases of the library boids (tests/data/boids/numbers.json,
## made by tools/boids/numbers.sh) as values of the port in scripts/boids/.
## In the file, a vector is a list of two numbers, a target {boid, Id} is
## {"boid": id}, and "infinity" is infinity.

const PATH := "res://tests/data/boids/numbers.json"
## Plan 0032, R3: a difference of more than this fails.
const TOLERANCE := 0.001

static var _numbers: Dictionary = {}


static func numbers() -> Dictionary:
	if _numbers.is_empty():
		_numbers = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _numbers


static func vec(value: Variant) -> Vector2:
	return Vector2(value[0], value[1])


static func number(value: Variant) -> float:
	return INF if value is String and value == "infinity" else float(value)


static func vectors(values: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for v: Variant in values:
		out.append(vec(v))
	return out


static func body(value: Variant) -> BoidsBody:
	if value == null:
		return null
	return BoidsBody.make(value)


## A neighbor as boids_space gives it.
static func neighbor(n: Dictionary) -> BoidsNeighbor:
	var out := BoidsNeighbor.new()
	out.id = n.id
	out.pos = vec(n.pos)
	out.vel = vec(n.vel)
	out.group = StringName(n.group)
	out.data = n.get("data")
	out.offset = vec(n.offset)
	out.dist = float(n.dist)
	out.body = body(n.get("body"))
	return out


static func neighbors(values: Array) -> Array[BoidsNeighbor]:
	var out: Array[BoidsNeighbor] = []
	for n: Dictionary in values:
		out.append(neighbor(n))
	return out


## The options of a rule: vectors, targets, groups, and infinity.
static func rule_opts(opts: Dictionary) -> Dictionary:
	var out := {}
	for key: String in opts:
		var value: Variant = opts[key]
		match key:
			"target":
				out[key] = value if value is Dictionary else vec(value)
			"path":
				out[key] = vectors(value)
			"bounds":
				out[key] = [vec(value[0]), vec(value[1])]
			"field":
				out[key] = vec(value)
			"groups":
				if value is Array:
					var groups: Array[StringName] = []
					for g: Variant in value:
						groups.append(StringName(g))
					out[key] = groups
				else:
					out[key] = StringName(value)
			_:
				out[key] = number(value) if value is String or value is float else value
	return out


## The options of boids_boid:new/1 as the port takes them.
static func boid_opts(opts: Dictionary) -> Dictionary:
	var out := {}
	for key: String in opts:
		var value: Variant = opts[key]
		match key:
			"pos", "vel":
				out[key] = vec(value)
			"group", "combine":
				out[key] = StringName(value)
			"max_neighbors":
				out[key] = 0 if value is String else int(value)
			"rules":
				var rules: Array = []
				for r: Dictionary in value:
					var rule_name: Variant = StringName(r.name)
					if r.has("id"):
						rule_name = [StringName(r.name), r.id]
					rules.append([rule_name, float(r.weight), rule_opts(r.opts)])
				out[key] = rules
			_:
				out[key] = value
	return out


## A boid of the cases of boids_steer: a map with pos, vel, max_speed and a body.
static func steer_boid(b: Dictionary) -> BoidsBoid:
	var opts := {"pos": vec(b.pos), "vel": vec(b.vel), "max_speed": float(b.max_speed)}
	if b.has("body"):
		opts["body"] = b.body
	return BoidsBoid.make(opts)


static func seen(value: Dictionary) -> Dictionary:
	var out := {}
	for key: String in value:
		match key:
			"obstacles":
				var obstacles: Array = []
				for o: Dictionary in value[key]:
					obstacles.append({"pos": vec(o.pos), "radius": float(o.radius)})
				out[key] = obstacles
			"bounds":
				out[key] = [vec(value[key][0]), vec(value[key][1])]
			_:
				out[key] = value[key]
	return out


## The largest difference of two vectors, number by number.
static func diff(a: Vector2, b: Vector2) -> float:
	return maxf(absf(a.x - b.x), absf(a.y - b.y))
