class_name RoadCut
extends RefCounted
## The asphalt of the roads, to cut a flat shape at its edges (report 0035,
## D-0035-08: the sidewalk of a street with the houses of the data went across
## the other roads at each junction).
##
## Each segment of a road is a quad, as RoadBuilder draws it: the road from curb
## to curb, with no sidewalk of the road builder. A cut gives convex pieces, so
## no piece has a hole.

const CELL := 16.0
## A piece with less than this is nothing (m2).
const LEAST_AREA := 0.0025
## The ways for people on foot have no asphalt from curb to curb: a sidewalk goes on over them.
const FOOT_TYPES := ["footway", "path", "steps", "pedestrian", "cycleway", "track"]

## [id of the road, the corners (game x, z) in the order of a positive area, box].
var _quads: Array = []
var _cells: Dictionary = {}
var _chunks: Dictionary = {}


## Adds the roads of the chunks and of the chunks round them, each one time.
func add_chunks(data: GeoData, keys: Array) -> void:
	var seen := {}
	for key: Vector2i in keys:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if not _chunks.has(key + Vector2i(dx, dz)):
					seen[key + Vector2i(dx, dz)] = true
	_chunks.merge(seen)
	for key: Vector2i in seen:
		for part: Array in data.road_parts.get(key, []):
			var road: Dictionary = data.roads[part[0]]
			if not road.type in FOOT_TYPES and not road.get("tunnel", false):
				_add_part(road, int(part[1]), int(part[2]))


## The segments of a road from the point "first" to the point "last".
func _add_part(road: Dictionary, first: int, last: int) -> void:
	var left := RoadBuilder.curb(road, -1.0)
	var right := RoadBuilder.curb(road, 1.0)
	var points: Array = road.points
	var side_before := Vector2.ZERO
	for i in range(first, last + 1):
		var p := Vector2(points[i][0], points[i][2])
		var a: Array = points[maxi(i - 1, 0)]
		var b: Array = points[mini(i + 1, points.size() - 1)]
		var forward := Vector2(float(b[0]) - float(a[0]), float(b[2]) - float(a[2])).normalized()
		var side := Vector2(-forward.y, forward.x)
		if i > first:
			var q := Vector2(points[i - 1][0], points[i - 1][2])
			_add_quad(int(road.id), PackedVector2Array([q + side_before * right, q - side_before * left,
					p + side * right, p - side * left]))
		side_before = side


func _add_quad(id: int, corners: PackedVector2Array) -> void:
	# The hull: at a sharp bend, the inner corners of a segment change places.
	var hull := Geometry2D.convex_hull(corners)
	if hull.size() < 4:
		return
	hull.remove_at(hull.size() - 1)
	hull = _positive(hull)
	var box := Rect2(hull[0], Vector2.ZERO)
	for p in hull:
		box = box.expand(p)
	var index := _quads.size()
	_quads.append([id, hull, box])
	for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for cz in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				_cells[key] = PackedInt32Array()
			_cells[key].append(index)


## The quads of the asphalt that can touch the shape, but not of the roads "own" (ids).
func near(shape: PackedVector2Array, own: Dictionary) -> Array[PackedVector2Array]:
	var box := Rect2(shape[0], Vector2.ZERO)
	for p in shape:
		box = box.expand(p)
	var found := {}
	var result: Array[PackedVector2Array] = []
	for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for cz in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			for index: int in _cells.get(Vector2i(cx, cz), PackedInt32Array()):
				var quad: Array = _quads[index]
				if found.has(index) or own.has(quad[0]) or not box.intersects(quad[2], true):
					continue
				found[index] = true
				result.append(quad[1])
	return result


## The parts of a convex shape out of the convex shapes "others", as convex pieces.
static func cut(shape: PackedVector2Array, others: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = [_positive(shape)]
	for other in others:
		var next: Array[PackedVector2Array] = []
		for piece in pieces:
			_cut_one(piece, other, next)
		pieces = next
	return pieces


static func _cut_one(piece: PackedVector2Array, other: PackedVector2Array, out: Array[PackedVector2Array]) -> void:
	var inside := piece
	for k in other.size():
		inside = _half(inside, other[k], other[(k + 1) % other.size()], 1.0)
		if area(inside) < LEAST_AREA:
			out.append(piece)
			return
	var rest := piece
	for k in other.size():
		var a := other[k]
		var b := other[(k + 1) % other.size()]
		var outside := _half(rest, a, b, -1.0)
		if area(outside) >= LEAST_AREA:
			out.append(outside)
		rest = _half(rest, a, b, 1.0)


## The part of a convex shape on one side of the line a to b: with "sign" 1
## the side of the inside of a shape with a positive area.
static func _half(shape: PackedVector2Array, a: Vector2, b: Vector2, sign: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	var d := (b - a).normalized() * sign
	for i in shape.size():
		var p := shape[i]
		var q := shape[(i + 1) % shape.size()]
		var dp := d.cross(p - a)
		var dq := d.cross(q - a)
		if dp >= 0.0:
			result.append(p)
		if (dp > 0.0 and dq < 0.0) or (dp < 0.0 and dq > 0.0):
			result.append(p.lerp(q, dp / (dp - dq)))
	return result


## The part of a convex shape on the inner side of an edge from a to b of a shape
## with a positive area.
static func half_of(shape: PackedVector2Array, a: Vector2, b: Vector2) -> PackedVector2Array:
	return _half(shape, a, b, 1.0)


## The parts of the edges of a piece (with a positive area) where one of the
## shapes "others" is on the other side: [[from, to], ...].
static func shared_edges(piece: PackedVector2Array, others: Array[PackedVector2Array]) -> Array:
	var result: Array = []
	for i in piece.size():
		var p := piece[i]
		var q := piece[(i + 1) % piece.size()]
		var length := p.distance_to(q)
		if length < 0.02:
			continue
		var d := (q - p) / length
		var out := Vector2(d.y, -d.x) * 0.03
		# The edge can go on past a corner of a shape: a part for each side of it.
		var stops: Array[float] = [0.0, length]
		for other in others:
			for corner in other:
				var along := d.dot(corner - p)
				if along > 0.02 and along < length - 0.02 and absf(d.cross(corner - p)) < 0.02:
					stops.append(along)
		stops.sort()
		for k in stops.size() - 1:
			var middle := p + d * (stops[k] + stops[k + 1]) / 2.0 + out
			for other in others:
				if has_point(other, middle):
					result.append([p + d * stops[k], p + d * stops[k + 1]])
					break
	return result


## The edges of a piece on the segment from a to b: [[from, to], ...].
static func edges_on(piece: PackedVector2Array, a: Vector2, b: Vector2) -> Array:
	var result: Array = []
	var d := (b - a).normalized()
	for i in piece.size():
		var p := piece[i]
		var q := piece[(i + 1) % piece.size()]
		if absf(d.cross(p - a)) < 0.005 and absf(d.cross(q - a)) < 0.005 and p.distance_to(q) > 0.02:
			result.append([p, q])
	return result


static func has_point(shape: PackedVector2Array, p: Vector2) -> bool:
	for i in shape.size():
		if (shape[(i + 1) % shape.size()] - shape[i]).cross(p - shape[i]) < 0.0:
			return false
	return true


static func area(shape: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, shape.size() - 1):
		total += (shape[i] - shape[0]).cross(shape[i + 1] - shape[0])
	return total / 2.0


static func _positive(shape: PackedVector2Array) -> PackedVector2Array:
	if area(shape) >= 0.0:
		return shape
	var turned := shape.duplicate()
	turned.reverse()
	return turned
