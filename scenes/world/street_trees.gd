class_name StreetTrees
extends RefCounted
## The street trees and the park trees of data/geo/build/trees.json (plan 0005,
## R12a). They go into the TreeField as the source TreeField.STATIC, with the far form
## in fixed tiles (plan 0020, R10). Each tree gets a random turn and size (D5).
## street_trees.json beside it has the trees of the tree map of 2019 on the streets
## with a name (plan 0037, R10, tools/city/street_trees.py): they have a size.

const OF_MAP := "street_trees.json"
const TRUNK_CELL := 16.0

## type -> number of trees.
var counts: Dictionary = {}
## A function (x, z) -> bool: true leaves out the tree there (the lots of
## DataLots). Not set: all the trees.
var skip := Callable()
## The number of the trees that skip left out.
var skipped := 0
## The trunks: a cell of TRUNK_CELL m -> their places on the ground and their radius (x, y, z, radius).
var _trunks := {}


## The turn of a tree that leans (plan 0026, R9): "tilt" degrees from the
## vertical, to the direction "toward" (degrees from +Z to +X).
static func lean(tilt: float, toward: float) -> Basis:
	var direction := Vector3(sin(deg_to_rad(toward)), 0.0, cos(deg_to_rad(toward)))
	return Basis(Vector3.UP.cross(direction).normalized(), deg_to_rad(tilt))


## Reads the trees into the field. Returns false when the file is not there.
func setup(path: String, field: TreeField) -> bool:
	if not GeoData.has_file(path):
		return false
	var parsed: Variant = JSON.parse_string(GeoData.read_text(path))
	if not parsed is Dictionary:
		return false
	var types: Dictionary = parsed.get("types", {})
	var of_map := path.get_base_dir().path_join(OF_MAP)
	if GeoData.has_file(of_map):
		var more: Variant = JSON.parse_string(GeoData.read_text(of_map))
		if more is Dictionary:
			for type: String in more.types:
				# After the other trees of the type: each of these keeps its turn and its size.
				types[type] = types.get(type, []) + more.types[type]
	for type: String in types:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(type)
		var transforms: Array[Transform3D] = []
		var trunk := float((field.library.types.get(type, {}) as Dictionary).get("trunk_radius", 0.2))
		for p: Array in types[type]:
			if skip.is_valid() and skip.call(float(p[0]), float(p[2])):
				skipped += 1
				continue
			var size := rng.randf_range(0.85, 1.15)
			if p.size() == 4:
				size = p[3]
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size)
			if p.size() >= 5:
				basis = lean(float(p[3]), float(p[4])) * basis
			transforms.append(Transform3D(basis, Vector3(p[0], p[1] - 0.05, p[2])))
			_add_trunk(Vector4(p[0], p[1], p[2], trunk * size))
		counts[type] = transforms.size()
		field.add_trees(TreeField.STATIC, type, transforms, true)
	field.commit_far_tiles()
	return true


func _add_trunk(trunk: Vector4) -> void:
	var cell := Vector2i(floori(trunk.x / TRUNK_CELL), floori(trunk.z / TRUNK_CELL))
	if not _trunks.has(cell):
		_trunks[cell] = PackedVector4Array()
	_trunks[cell].append(trunk)


## The trunks within "radius" m of a place: (x, y, z, radius).
func trunks_near(at: Vector2, radius: float) -> PackedVector4Array:
	var out := PackedVector4Array()
	var low := Vector2i(((at - Vector2.ONE * radius) / TRUNK_CELL).floor())
	var high := Vector2i(((at + Vector2.ONE * radius) / TRUNK_CELL).floor())
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			for trunk: Vector4 in _trunks.get(Vector2i(x, z), PackedVector4Array()):
				if Vector2(trunk.x, trunk.z).distance_to(at) <= radius:
					out.append(trunk)
	return out
