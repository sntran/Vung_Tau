class_name Parked
extends RefCounted
## Parked scooters of World (plan 0023, R9a).
##
## A parked scooter stands on its center stand (Q7: World has no side stand
## yet), at 10° to 30° from the line of the curb, with its front wheel
## turned. The paint colors come from data/world/palette.json ("scooters").
##
## A row of parked motorbikes has three models (plan 0009, R13): the scooter
## of World (MODEL, also the scooter that the player rides), and the two old
## motorbikes with gears of tools/bikes/build.py, with the paint colors of
## "motorbikes".

const PALETTE := "res://data/world/palette.json"
const MODEL := "scooter_tay_ga_1"
## The models of a row and their shares (pick_model()).
const MODELS := {"scooter_tay_ga_1": 0.4, "cub_50": 0.3, "dream_100": 0.3}
## The palette of each model (the key in palette.json).
const PALETTES := {"scooter_tay_ga_1": "scooters", "cub_50": "motorbikes", "dream_100": "motorbikes"}
## The angle to the line of the curb, in degrees (R9a).
const MIN_ANGLE := 10.0
const MAX_ANGLE := 30.0
## The angles in a narrow hẻm (Q9): parallel to the wall.
const PARALLEL_ANGLE := Vector2(0.0, 5.0)
## The turn of the front wheel, in degrees, to one side or the other.
const MIN_STEER := 12.0
const MAX_STEER := 30.0

## The paint colors and their weights of each palette: {"colors": [Color], "weights": [float]}.
static var _palettes: Dictionary = {}
## The stand angle of each model (stand_angle()).
static var _stand_angles: Dictionary = {}


## The paint colors of the scooter of World (MODEL).
static func colors(model_id := MODEL) -> Array[Color]:
	return _palette(model_id).colors


static func _palette(model_id: String) -> Dictionary:
	var key: String = PALETTES.get(model_id, "scooters")
	if _palettes.has(key):
		return _palettes[key]
	var colors_of: Array[Color] = []
	var weights: Array[float] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PALETTE))
	if parsed is Dictionary:
		for entry: Dictionary in parsed.get(key, {}).get("colors", []):
			colors_of.append(Color(str(entry.color)))
			weights.append(float(entry.get("weight", 1.0)))
	if colors_of.is_empty():
		push_error("Parked: no colors \"%s\" in %s." % [key, PALETTE])
		colors_of.append(WorldMaterials.DEFAULT_PAINT)
		weights.append(1.0)
	_palettes[key] = {"colors": colors_of, "weights": weights}
	return _palettes[key]


## A model of a row by its share (MODELS).
static func pick_model(rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for model_id: String in MODELS:
		total += float(MODELS[model_id])
	var at := rng.randf() * total
	for model_id: String in MODELS:
		at -= float(MODELS[model_id])
		if at <= 0.0:
			return model_id
	return MODEL


## A paint color of a model by its weight.
static func pick_color(rng: RandomNumberGenerator, model_id := MODEL) -> Color:
	var palette := _palette(model_id)
	var weights: Array[float] = palette.weights
	var total := 0.0
	for w in weights:
		total += w
	var at := rng.randf() * total
	for i in weights.size():
		at -= weights[i]
		if at <= 0.0:
			return palette.colors[i]
	return palette.colors[-1]


## The angle of the center stand of a model where its foot is on the ground
## (y = 0): a real stand stops on the ground before its limit.
static func stand_angle(model_id := MODEL) -> float:
	if _stand_angles.has(model_id):
		return _stand_angles[model_id]
	var model := WorldModel.make(model_id)
	if model == null or model.joint("stand") == null:
		_stand_angles[model_id] = 0.0
		return 0.0
	var best := 0.0
	var a := 0.0
	while a <= 92.0:
		model.set_pose({"stand": a})
		if _lowest(model, model.joint("stand")) < 0.0:
			break
		best = a
		a += 1.0
	model.free()
	_stand_angles[model_id] = best
	return best


static func _lowest(model: WorldModel, node: Node3D) -> float:
	var low := INF
	var t := model._global_of(node)
	var m := node as MeshInstance3D
	if m != null and m.mesh != null:
		for p in m.mesh.get_faces():
			low = minf(low, (t * p).y)
	return low


## The pose of a parked scooter: the stand down, the front wheel turned.
static func pose(rng: RandomNumberGenerator, model_id := MODEL) -> Dictionary:
	var steer := rng.randf_range(MIN_STEER, MAX_STEER) * (1.0 if rng.randf() < 0.5 else -1.0)
	return {"stand": stand_angle(model_id), "fork": steer}


## An angle to the line of the curb, in degrees: 10° to 30° on a street (R9a).
## In a hẻm narrower than about 4 m, a scooter stands parallel to the wall
## (Q9: PARALLEL_ANGLE).
static func pick_angle(rng: RandomNumberGenerator, angles := Vector2(MIN_ANGLE, MAX_ANGLE)) -> float:
	return rng.randf_range(angles.x, angles.y)


## The transform of a parked scooter. "wall" is the point at the foot of the
## wall (or at the curb) next to the scooter, "along" the direction of the
## curb, and "out" the direction from the wall to the street. The front points
## to "along" and turns out by "angle_deg". The scooter touches the line of
## the wall with its rear side, 5 cm from it.
static func transform(wall: Vector3, along: Vector3, out: Vector3, angle_deg: float) -> Transform3D:
	var angle := deg_to_rad(angle_deg)
	var at := wall + out.normalized() * (depth(angle_deg) / 2.0 + 0.05)
	var forward := (along.normalized() * cos(angle) + out.normalized() * sin(angle)).normalized()
	# The model has its front to +Z.
	var basis := Basis.looking_at(-forward, Vector3.UP)
	return Transform3D(basis, at)


## The depth of a parked scooter from the wall, for an angle: the length and
## the width of the model across the line of the curb.
static func depth(angle_deg: float, width := 0.68) -> float:
	var a := deg_to_rad(angle_deg)
	return 1.86 * sin(a) + width * cos(a)
