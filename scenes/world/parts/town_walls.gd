class_name TownWalls
extends RefCounted
## Plan 0036, step 1: the mesh arrays of the boxes of a chunk of the town
## (TownField), with the values that town_wall.gdshader needs, and the list of the
## fronts near which TownFronts puts the parts of the houses. It runs in a worker thread.

## The columns of a record of the town (tools/geo/geodata/town.py and fronts.py).
enum Column { ID, BASE, TOP, ROOF, WALL, ROOF_COLOR, OUTLINE, HIDDEN, RISE, FRONTS, KIND, FLOORS }
const FORMAT := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
## The numbers of each front in "fronts": the left end (x, z), the right end
## (x, z), the ground at the two ends, the top, the count of the floors, the
## first lot, the count of the lots, and the kind of the building.
const FRONT_STRIDE := 11
## The size of a cell of TownFronts (m).
const CELL := 16.0
## The columns of "fronts" of a record.
const FRONT_COLUMNS := 5
## The numbers of each side wall from the ground in "sides": its two ends (x, z), and
## 1 when it has a window (has_window()) or 0 when it is plain (PT-99).
const SIDE_STRIDE := 5
## A wall is open at its foot when a neighbor hides at most this much of it (m).
const OPEN_M := 1.0
const SIDE_MIN_M := 2.0
## A side wall of this length has one window or more (town_wall.gdshader: SIDE_M, and a wall of one cell).
const WINDOW_MIN_M := 1.7
const KIND_TUBE := 0
const KIND_LOW := 1

var fronts := PackedFloat32Array()
var sides := PackedFloat32Array()
## Vector2i(the cell) -> PackedInt32Array of [the place of the front in "fronts", the number in the front].
var cells: Dictionary = {}
var _origin: Vector3
var _vertex := PackedVector3Array()
var _normal := PackedVector3Array()
var _color := PackedColorArray()
var _uv := PackedVector2Array()
var _custom0 := PackedFloat32Array()
var _custom1 := PackedFloat32Array()
var _index := PackedInt32Array()


func _init(origin: Vector3) -> void:
	_origin = origin


func triangles() -> int:
	return _index.size() / 3


func arrays() -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = _vertex
	out[Mesh.ARRAY_NORMAL] = _normal
	out[Mesh.ARRAY_COLOR] = _color
	out[Mesh.ARRAY_TEX_UV] = _uv
	out[Mesh.ARRAY_CUSTOM0] = _custom0
	out[Mesh.ARRAY_CUSTOM1] = _custom1
	out[Mesh.ARRAY_INDEX] = _index
	return out


## Adds the box of a record. The ring is counterclockwise on the map (x east, y
## north), so in the game (x, z = -north) it is clockwise seen from above. The
## front of a face has its corners clockwise seen from outside (AGENTS.md, section 5f).
func add(b: Array, ring: PackedVector2Array, middle: Vector2) -> void:
	var base := float(b[Column.BASE])
	var top := float(b[Column.TOP])
	var hidden: Array = b[Column.HIDDEN]
	var wall := Color(str(b[Column.WALL]))
	var roof := Color(str(b[Column.ROOF_COLOR]))
	var rise := float(b[Column.RISE]) if b.size() > Column.RISE else 0.0
	var some: Array = b[Column.FRONTS] if b.size() > Column.FRONTS else []
	var floors := float(b[Column.FLOORS]) if b.size() > Column.FLOORS else 1.0
	var kind := int(b[Column.KIND]) if b.size() > Column.KIND else 0
	var n := ring.size()
	var front_of := PackedInt32Array()
	front_of.resize(n)
	front_of.fill(-1)
	for f in range(0, some.size(), FRONT_COLUMNS):
		front_of[int(some[f])] = f
	var ground := base
	var paint_lot := -1.0
	if not some.is_empty():
		ground = (float(some[3]) + float(some[4])) * 0.5
		paint_lot = float(some[1])
	# The side walls of many tube houses are bare plaster.
	var bare := float(str(b[Column.ID]).hash() % 97) / 96.0
	bare = (0.75 if bare < 0.5 else 0.2) if kind == KIND_TUBE else 0.15
	for e in n:
		var next := (e + 1) % n
		var p := ring[e]
		var q := ring[next]
		var bottom := maxf(base, float(hidden[e]) if e < hidden.size() else base)
		var along := q - p
		var length := along.length()
		if bottom >= top - 0.05 or length < 0.05:
			continue
		var f := front_of[e]
		if f >= 0:
			var first := float(some[f + 1])
			var count := int(some[f + 2])
			var left := float(some[f + 3])
			var right := float(some[f + 4])
			_wall(p, q, bottom, top, length, wall, [first, count, left, right, length, top, floors, (left + right) * 0.5])
			_front(p, q, left, right, top, floors, first, count, kind)
		else:
			# A side wall has the paint of the nearest lot of the front next to it.
			var lot := paint_lot
			if front_of[next] >= 0:
				lot = float(some[front_of[next] + 1])
			elif front_of[(e + n - 1) % n] >= 0:
				var before := front_of[(e + n - 1) % n]
				lot = float(some[before + 1]) + float(some[before + 2]) - 1.0
			_wall(p, q, bottom, top, length, wall, [lot, 0.0, bottom, bare, length, top, floors, ground])
			if length >= SIDE_MIN_M and bottom <= base + OPEN_M:
				sides.append_array(PackedFloat32Array([p.x, p.y, q.x, q.y, 1.0 if has_window(length) else 0.0]))
	if rise > 0.0:
		_hip(ring, middle, top, rise, roof)
	else:
		_cap(ring, top, roof)


## True when a side wall from the ground has a window or a hole for the air: the
## shader puts one in the top floor of one cell, and more by chance.
static func has_window(length: float) -> bool:
	return length > WINDOW_MIN_M


func _front(p: Vector2, q: Vector2, left: float, right: float, top: float, floors: float, first: float, count: int, kind: int) -> void:
	var at := fronts.size()
	fronts.append_array(PackedFloat32Array([p.x, p.y, q.x, q.y, left, right, top, floors, first, count, kind]))
	for k in count:
		var middle := p.lerp(q, (k + 0.5) / count)
		var cell := Vector2i(floori(middle.x / CELL), floori(middle.y / CELL))
		var list: PackedInt32Array = cells.get(cell, PackedInt32Array())
		list.append(at)
		list.append(k)
		cells[cell] = list


func _wall(p: Vector2, q: Vector2, bottom: float, top: float, length: float, color: Color, values: Array) -> void:
	var start := _vertex.size()
	var a := Vector3(p.x - _origin.x, bottom, p.y - _origin.z)
	var b := Vector3(q.x - _origin.x, bottom, q.y - _origin.z)
	_vertex.append(a)
	_vertex.append(Vector3(a.x, top, a.z))
	_vertex.append(Vector3(b.x, top, b.z))
	_vertex.append(b)
	var normal := Vector3(p.y - q.y, 0.0, q.x - p.x) / length
	var custom0 := PackedFloat32Array([values[0], values[1], values[2], values[3]])
	var custom1 := PackedFloat32Array([values[4], values[5], values[6], values[7]])
	for i in 4:
		_normal.append(normal)
		_color.append(color)
		_custom0.append_array(custom0)
		_custom1.append_array(custom1)
	_uv.append(Vector2(0.0, bottom))
	_uv.append(Vector2(0.0, top))
	_uv.append(Vector2(length, top))
	_uv.append(Vector2(length, bottom))
	_index.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))


func _roof_point(p: Vector3, normal: Vector3, color: Color) -> void:
	_vertex.append(p - _origin)
	_normal.append(normal)
	_color.append(color)
	_uv.append(Vector2.ZERO)
	_custom0.append_array(PackedFloat32Array([0.0, -1.0, 0.0, 0.0]))
	_custom1.append_array(PackedFloat32Array([0.0, 0.0, 1.0, 0.0]))


func _cap(ring: PackedVector2Array, y: float, color: Color) -> void:
	var start := _vertex.size()
	for p in ring:
		_roof_point(Vector3(p.x, y, p.y), Vector3.UP, color)
	var indices := Geometry2D.triangulate_polygon(ring)
	for i in range(0, indices.size(), 3):
		var p := ring[indices[i]]
		var q := ring[indices[i + 1]]
		var r := ring[indices[i + 2]]
		# Clockwise seen from above.
		var turned := (q - p).cross(r - p) < 0.0
		_index.append(start + indices[i])
		_index.append(start + indices[i + (2 if turned else 1)])
		_index.append(start + indices[i + (1 if turned else 2)])


func _tri(p: Vector3, q: Vector3, r: Vector3, color: Color) -> void:
	var normal := (q - p).cross(r - p)
	# The order of the corners: clockwise seen from above.
	if normal.y > 0.0:
		var t := q
		q = r
		r = t
	else:
		normal = -normal
	var start := _vertex.size()
	normal = normal.normalized()
	for v: Vector3 in [p, q, r]:
		_roof_point(v, normal, color)
		_index.append(_vertex.size() - 1)
	assert(_vertex.size() == start + 3)


## A hip roof: a rectangle has a ridge along its long side; another outline a
## point over its middle.
func _hip(ring: PackedVector2Array, middle: Vector2, top: float, rise: float, color: Color) -> void:
	var r0 := middle
	var r1 := middle
	if ring.size() == 4:
		var long_axis := ring[1] - ring[0]
		var short := (ring[2] - ring[1]).length()
		if long_axis.length() < short:
			long_axis = ring[2] - ring[1]
			short = (ring[1] - ring[0]).length()
		var half := maxf(long_axis.length() * 0.5 - short * 0.5, 0.0)
		r0 = middle - long_axis.normalized() * half
		r1 = middle + long_axis.normalized() * half
	var n := ring.size()
	for e in n:
		var a := ring[e]
		var c := ring[(e + 1) % n]
		var mid := (a + c) * 0.5
		var pa := Vector3(a.x, top, a.y)
		var pc := Vector3(c.x, top, c.y)
		var q0 := Vector3(r0.x, top + rise, r0.y)
		var q1 := Vector3(r1.x, top + rise, r1.y)
		if r0.distance_to(r1) < 0.05 or absf((c - a).normalized().dot((r1 - r0).normalized())) < 0.7:
			# A short side: the nearer end of the ridge.
			_tri(pa, pc, q0 if mid.distance_to(r0) <= mid.distance_to(r1) else q1, color)
		else:
			# A long side: a trapezoid to the whole ridge.
			var near_a := q0 if a.distance_to(r0) <= a.distance_to(r1) else q1
			var near_c := q1 if near_a == q0 else q0
			_tri(pa, pc, near_c, color)
			_tri(pa, near_c, near_a, color)
