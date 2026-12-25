class_name StandIns
extends Node3D
## The stand-ins of the known places with the status Check (plan 0036, step 5, R14):
## the markets, the church, the statue of Trần Hưng Đạo, the two roundabouts, the bus
## station, and the pagoda Tam Bảo. The outline and the height of a building come from
## its box of 2019; the rest is an estimate, "To correct later".
##
## data/city/stand_ins.json has the kinds and the colors, tools/geo/geodata/stand_ins.py
## makes data/geo/build/stand_ins.json from it (the box under a stand-in is out of the
## town), and this script builds the shapes from the materials of the house kit. Each
## place has a shell (walls and roof) to SHELL_END and small parts to NEAR_END. A place
## is built when the camera comes nearer than BUILD_AT, one in a frame.

const FILE := "stand_ins.json"
const NEAR_END := 170.0
const SHELL_END := 1400.0
const SIGN_END := 150.0
const BUILD_AT := SHELL_END + 60.0
const STEP_US := 2000
const FONT := "res://assets/fonts/BeVietnamPro-SemiBold.ttf"
const GLASS_DARK := Color("#39464E")
const WOOD := Color("#5A3B28")
const DARK := Color("#4B4640")
const GOODS: Array[Color] = [Color("#D9822B"), Color("#5B9A3C"), Color("#C93A34"), Color("#E3C04A"), Color("#8E5AA0"), Color("#E9E4D8")]
const AWNINGS: Array[Color] = [Color("#2F6FA8"), Color("#3E8E57"), Color("#C9543A"), Color("#D9C48A")]

## The alpha of the vertex color of each look (scenes/world/parts/stand_in.gdshader).
const LOOKS := {HouseMaterials.DETAIL: 1.0, HouseMaterials.CLOTH: 1.0, HouseMaterials.METAL: 1.0, HouseMaterials.PLASTER: 0.8,
		HouseMaterials.METAL_ROOF: 0.6, HouseMaterials.TILE_ROOF: 0.4, HouseMaterials.GLASS: 0.2}

static var _material: ShaderMaterial


## All the shapes of a place in one mesh: the color is linear, and its alpha is the look.
class Batch extends MeshBatch:
	const ONE := "all"

	func _init() -> void:
		with_uv = false

	static func tint(key: String, color: Color) -> Color:
		var linear := color.srgb_to_linear()
		linear.a = float(LOOKS.get(key, 1.0))
		return linear

	func box(key: String, size: Vector3, center: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
		super.box(key if key == HouseMaterials.GLOW else ONE, size, center, tint(key, color), basis)

	func quad(key: String, points: Array[Vector3], color: Color) -> void:
		super.quad(ONE, points, tint(key, color))

	func cylinder(key: String, radius: float, height: float, center: Vector3, color: Color, segments := 10,
			basis := Basis.IDENTITY, caps := true) -> void:
		super.cylinder(ONE, radius, height, center, tint(key, color), segments, basis, caps)


## id -> {"record", "node", "solids": [[the middle, the radius], ...]}
var places: Dictionary = {}
## The records that are not built yet, and the most time of a frame for them (microseconds).
var waiting: Array = []
var slowest_us := 0
## A build goes on over the frames: it stops after STEP_US, and update() sends this.
signal go_on
var busy := false
var _at_once := false
var _step_start := 0
var _data: GeoData
var _ground := Callable()
var _shell: Batch
var _near: Batch
var _body: StaticBody3D
var _node: Node3D
var _solids: Array = []


## The records of the build, or {} (a build from before plan 0036).
static func read(data: GeoData) -> Dictionary:
	var path := data.root.path_join(FILE)
	if not GeoData.has_file(path):
		return {}
	var parsed: Variant = JSON.parse_string(GeoData.read_text(path))
	return parsed if parsed is Dictionary else {}


## ground: (x, z) -> the height of the ground.
func setup(data: GeoData, ground: Callable) -> bool:
	_data = data
	_ground = ground
	var file := read(data)
	waiting = (file.get("places", []) as Array).duplicate()
	return not waiting.is_empty()


## Builds the places in the range of the camera, the nearest first, a step in each call.
func update(focus: Vector3) -> void:
	_step_start = Time.get_ticks_usec()
	if busy:
		go_on.emit()
	else:
		var best := -1
		var best_far := BUILD_AT
		for i in waiting.size():
			var far := Vector2(waiting[i].at[0], waiting[i].at[1]).distance_to(Vector2(focus.x, focus.z))
			if far < best_far:
				best = i
				best_far = far
		if best < 0:
			return
		_build(waiting.pop_at(best))
	slowest_us = maxi(slowest_us, Time.get_ticks_usec() - _step_start)


## Builds each place that is nearer than this at once (a jump of a play test, and the tests).
func prepare_at(focus: Vector3, radius := INF) -> void:
	_at_once = true
	if busy:
		go_on.emit()
	for i in range(waiting.size() - 1, -1, -1):
		if Vector2(waiting[i].at[0], waiting[i].at[1]).distance_to(Vector2(focus.x, focus.z)) < radius:
			_build(waiting.pop_at(i))
	_at_once = false


## In a build: waits for the next frame when the step is long enough.
func _pause() -> void:
	if not _at_once and Time.get_ticks_usec() - _step_start > STEP_US:
		await go_on


## The things of the places near a point that a person walks around: [the middle, the radius].
func things_near(p: Vector2, radius: float) -> Array:
	var out: Array = []
	for id: String in places:
		for solid: Array in places[id].solids:
			if (solid[0] as Vector2).distance_to(p) < radius + float(solid[1]):
				out.append(solid)
	return out


## The halls of the places for the shade of the sun (SunShade): [outline, base, top] each.
func houses() -> Array:
	var out: Array = []
	for record: Dictionary in read(_data).get("places", []):
		for hall: Dictionary in record.get("halls", []):
			var ring := PackedVector2Array()
			for i in range(0, hall.outline.size() - 1, 2):
				ring.append(Vector2(hall.outline[i], hall.outline[i + 1]))
			out.append([ring, float(hall.base), float(hall.top)])
	return out


func _build(record: Dictionary) -> void:
	busy = true
	_node = Node3D.new()
	_node.name = "Place_" + str(record.id)
	# The height 0 of the node is the floor: the damp foot of a wall of the plaster look.
	var floor_y: float = float(record.halls[0].base) if record.has("halls") else _height(Vector2(record.at[0], record.at[1]))
	_node.position = Vector3(record.at[0], floor_y, record.at[1])
	add_child(_node)
	_shell = Batch.new()
	_near = Batch.new()
	_solids = []
	_body = StaticBody3D.new()
	_body.name = "Solid"
	_body.collision_layer = Layers.SOLID | Layers.FLOOR
	_body.collision_mask = 0
	_body.add_to_group(Player.WALLS_GROUP)
	_node.add_child(_body)
	match str(record.kind):
		"market":
			for i in (record.halls as Array).size():
				await _market(record, record.halls[i], i == 0)
		"stalls":
			await _stalls(record)
		"church":
			await _church(record, record.halls[0])
		"pagoda":
			await _pagoda(record, record.halls[0])
		"station":
			for i in (record.halls as Array).size():
				await _station(record, record.halls[i], i == 0)
			await _coaches(record)
		"statue":
			await _statue(record)
		"island":
			await _island(record)
		_:
			push_error("StandIns: the kind \"%s\" of %s is not known." % [record.kind, record.id])
	var materials := {Batch.ONE: material(), HouseMaterials.GLOW: HouseMaterials.all()[HouseMaterials.GLOW]}
	for item: Array in [[_shell, "Shell", SHELL_END], [_near, "Near", NEAR_END]]:
		await _pause()
		var meshes: Dictionary = (item[0] as Batch).commit(_node, materials, item[1])
		for mesh: MeshInstance3D in meshes.values():
			mesh.visibility_range_end = item[2]
			mesh.visibility_range_end_margin = 15.0
			mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			if item[1] == "Near":
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	places[str(record.id)] = {"record": record, "node": _node, "solids": _solids}
	busy = false


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://scenes/world/parts/stand_in.gdshader")
		var noise := HouseMaterials.noise_textures()
		_material.set_shader_parameter("noise_smooth", noise[0])
		_material.set_shader_parameter("noise_detail", noise[1])
	return _material


# --- Helpers -------------------------------------------------------------------

func _color(record: Dictionary, key: String, fallback := "#CFCBC0") -> Color:
	return Color(str(record.colors.get(key, fallback)))


## A point of the world (x, z) at a height, in the space of the node.
func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y) - _node.position


func _height(p: Vector2) -> float:
	return float(_ground.call(p.x, p.y))


## The basis with X along the direction (x, z), and Z out of the wall (the normal
## is the direction turned to the right hand of a person who looks at the wall).
static func _basis_of(along: Vector2) -> Basis:
	var x := Vector3(along.x, 0.0, along.y)
	return Basis(x, Vector3.UP, x.cross(Vector3.UP))


## A quad that is seen from the side of "out".
func _face(batch: Batch, key: String, points: Array[Vector3], color: Color, out: Vector3) -> void:
	if (points[1] - points[0]).cross(points[2] - points[0]).dot(out) < 0.0:
		points.reverse()
	batch.quad(key, points, color)


func _triangle(batch: Batch, key: String, a: Vector3, b: Vector3, c: Vector3, color: Color, out: Vector3) -> void:
	_face(batch, key, [a, b, c, c.lerp(a, 0.0001)], color, out)


## A solid box that nobody goes through.
func _solid(size: Vector3, middle: Vector3, basis := Basis.IDENTITY) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = Transform3D(basis, middle)
	_body.add_child(shape)


func _sign(text: String, middle: Vector3, basis: Basis, high: float, color := Color("#FFFFFF")) -> void:
	var label := Label3D.new()
	label.name = "Sign"
	label.text = text
	label.font = load(FONT)
	label.font_size = 96
	label.pixel_size = high / 70.0
	label.outline_size = 0
	label.modulate = color
	label.double_sided = false
	label.transform = Transform3D(basis, middle)
	label.visibility_range_end = SIGN_END
	_node.add_child(label)


static func _outline(hall: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, (hall.outline as Array).size(), 2):
		out.append(Vector2(hall.outline[i], hall.outline[i + 1]))
	return out


## The edges of an outline: [the start, the end, the direction, the normal out of the shape].
static func _edges(outline: PackedVector2Array) -> Array:
	var out: Array = []
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if a.distance_to(b) < 0.4:
			continue
		var along := (b - a).normalized()
		var normal := Vector2(along.y, -along.x)
		if Geometry2D.is_point_in_polygon((a + b) / 2.0 + normal * 0.2, outline):
			normal = -normal
		out.append([a, b, along, normal])
	return out


## The extent across the axis of an outline at a place along it: Vector2(low, high).
static func _across(outline: PackedVector2Array, u: Vector2, v: Vector2, s: float) -> Vector2:
	var out := Vector2(INF, -INF)
	for i in outline.size():
		var a := Vector2(outline[i].dot(u), outline[i].dot(v))
		var j := (i + 1) % outline.size()
		var b := Vector2(outline[j].dot(u), outline[j].dot(v))
		if (a.x - s) * (b.x - s) > 0.0 or is_equal_approx(a.x, b.x):
			continue
		var t := lerpf(a.y, b.y, (s - a.x) / (b.x - a.x))
		out = Vector2(minf(out.x, t), maxf(out.y, t))
	return out


## Gable roofs along the axis of a hall, "ridges" side by side, over an outline that need
## not be a rectangle. The gable ends have the color of the wall.
func _gables(hall: Dictionary, key: String, eaves: float, rise: float, ridges: int, over: float, roof: Color, wall: Color) -> void:
	var outline := _outline(hall)
	var u := Vector2(hall.axis[0], hall.axis[1])
	var v := Vector2(-u.y, u.x)
	var from := INF
	var to := -INF
	for p in outline:
		from = minf(from, p.dot(u))
		to = maxf(to, p.dot(u))
	var count := maxi(1, ceili((to - from) / 6.0))
	var rows: Array = []
	for k in count + 1:
		var s := lerpf(from, to, float(k) / count)
		var t := _across(outline, u, v, clampf(s, from + 0.6, to - 0.6))
		if t.x > t.y:
			continue
		var end := -over if k == 0 else (over if k == count else 0.0)
		rows.append([s + end, t.x - over, t.y + over])
	for k in rows.size() - 1:
		var a: Array = rows[k]
		var b: Array = rows[k + 1]
		for j in ridges:
			var points: Array[Vector3] = []
			for row: Array in [a, b]:
				for part: float in [float(j) / ridges, (j + 0.5) / ridges, (j + 1.0) / ridges]:
					var t := lerpf(row[1], row[2], part)
					points.append(_at(u * float(row[0]) + v * t, eaves + (rise if is_equal_approx(part, (j + 0.5) / ridges) else 0.0)))
			_face(_shell, key, [points[0], points[1], points[4], points[3]], roof, Vector3.UP)
			_face(_shell, key, [points[1], points[2], points[5], points[4]], roof, Vector3.UP)
			var out := Vector3(u.x, 0.0, u.y)
			if k == 0:
				_triangle(_shell, HouseMaterials.PLASTER, points[0], points[1], points[2], wall, -out)
			if k == rows.size() - 2:
				_triangle(_shell, HouseMaterials.PLASTER, points[3], points[4], points[5], wall, out)


## Straight gable roofs side by side over a hall of any shape: each slope is a band along
## the axis, cut by the outline. A wall goes up from the eaves to the roof at each edge.
func _long_gables(hall: Dictionary, eaves: float, rise: float, ridges: int, over: float, roof: Color, wall: Color) -> void:
	var outline := _outline(hall)
	var u := Vector2(hall.axis[0], hall.axis[1])
	var v := Vector2(-u.y, u.x)
	var turned := PackedVector2Array()
	for p in outline:
		turned.append(Vector2(p.dot(u), p.dot(v)))
	var from := Vector2(INF, INF)
	var to := Vector2(-INF, -INF)
	for p in turned:
		from = from.min(p)
		to = to.max(p)
	var half := (to.y - from.y) / (ridges * 2.0)
	# The height over the eaves at a place across the hall.
	var up := func(t: float) -> float:
		var part := clampf((t - from.y) / half, 0.0, ridges * 2.0)
		return rise * (1.0 - absf(fposmod(part, 2.0) - 1.0))
	var wider: Array[PackedVector2Array] = Geometry2D.offset_polygon(turned, over, Geometry2D.JOIN_MITER)
	for j in ridges * 2:
		var low := from.y + j * half - (over + 0.1 if j == 0 else 0.0)
		var high := from.y + (j + 1) * half + (over + 0.1 if j == ridges * 2 - 1 else 0.0)
		var band := PackedVector2Array([Vector2(from.x - 9.0, low), Vector2(to.x + 9.0, low), Vector2(to.x + 9.0, high), Vector2(from.x - 9.0, high)])
		for shape in wider:
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(shape, band):
				var corners := Geometry2D.triangulate_polygon(piece)
				for i in range(0, corners.size(), 3):
					var points: Array[Vector3] = []
					for k in 3:
						var p := piece[corners[i + k]]
						points.append(_at(u * p.x + v * p.y, eaves + float(up.call(p.y))))
					_triangle(_shell, HouseMaterials.METAL_ROOF, points[0], points[1], points[2], roof, Vector3.UP)
	for i in turned.size():
		var a := turned[i]
		var b := turned[(i + 1) % turned.size()]
		# The places where the slope changes on this edge.
		var stops: Array[float] = [0.0, 1.0]
		for j in ridges * 2 + 1:
			var t := (from.y + j * half - a.y) / (b.y - a.y) if absf(b.y - a.y) > 0.01 else -1.0
			if t > 0.001 and t < 0.999:
				stops.append(t)
		stops.sort()
		var side := Vector2((b - a).y, -(b - a).x).normalized()
		if Geometry2D.is_point_in_polygon((a + b) / 2.0 + side * 0.2, turned):
			side = -side
		var out := Vector3(u.x * side.x + v.x * side.y, 0.0, u.y * side.x + v.y * side.y)
		for k in stops.size() - 1:
			var p := a.lerp(b, stops[k])
			var q := a.lerp(b, stops[k + 1])
			var points: Array[Vector3] = [_at(u * p.x + v * p.y, eaves), _at(u * q.x + v * q.y, eaves),
					_at(u * q.x + v * q.y, eaves + float(up.call(q.y))), _at(u * p.x + v * p.y, eaves + float(up.call(p.y)))]
			_face(_shell, HouseMaterials.PLASTER, points, wall, out)


## A roof of four sides with a curved eave: from the outer to the inner rectangle.
func _hip(middle: Vector2, u: Vector2, outer: Vector2, inner: Vector2, eave: float, top: float, lift: float, color: Color, under: Color) -> void:
	var v := Vector2(-u.y, u.x)
	const PARTS := 6
	for side in 4:
		var points: Array = []
		for k in PARTS + 1:
			var t := lerpf(-1.0, 1.0, float(k) / PARTS)
			var corner := Vector2(t, 1.0) if side == 0 else (Vector2(t, -1.0) if side == 1 else (Vector2(1.0, t) if side == 2 else Vector2(-1.0, t)))
			var low := middle + u * corner.x * outer.x + v * corner.y * outer.y
			var high := middle + u * corner.x * inner.x + v * corner.y * inner.y
			points.append([_at(low, eave + lift * absf(t) ** 3), _at(low.lerp(high, 0.45), lerpf(eave, top, 0.33) + lift * 0.3 * absf(t) ** 3), _at(high, top)])
		for k in PARTS:
			for row in 2:
				_face(_shell, HouseMaterials.TILE_ROOF, [points[k][row], points[k + 1][row], points[k + 1][row + 1], points[k][row + 1]], color, Vector3.UP)
			_face(_shell, HouseMaterials.DETAIL, [points[k][0], points[k + 1][0], points[k + 1][2], points[k][2]], under, Vector3.DOWN)


## A round shape from its profile: [Vector2(radius, height), ...]. flat: the part of the
## radius along the second direction.
func _lathe(batch: Batch, key: String, middle: Vector3, profile: Array, color: Color, segments := 10, flat := 1.0, turn := 0.0) -> void:
	var basis := Basis(Vector3.UP, turn)
	for k in profile.size() - 1:
		for i in segments:
			var points: Array[Vector3] = []
			for item: Array in [[k, i], [k, i + 1], [k + 1, i + 1], [k + 1, i]]:
				var a := TAU * float(item[1]) / segments
				var row: Vector2 = profile[item[0]]
				points.append(middle + basis * Vector3(cos(a) * row.x, row.y, sin(a) * row.x * flat))
			var a_mid := TAU * (i + 0.5) / segments
			var out := basis * Vector3(cos(a_mid), 0.0, sin(a_mid) * flat) + Vector3.UP * ((profile[k] as Vector2).x - (profile[k + 1] as Vector2).x) * 0.5
			_face(batch, key, points, color, out)


# --- The markets -----------------------------------------------------------------

## A market hall: gable roofs of sheet metal on concrete columns, a wide band under the
## roof, and stalls with goods along each side.
func _market(record: Dictionary, hall: Dictionary, with_sign: bool) -> void:
	var outline := _outline(hall)
	var front := Vector2(hall.front[0], hall.front[1])
	var floor_y := maxf(_height(front + Vector2(hall.front[2], hall.front[3])), float(hall.low))
	var eaves := maxf(floor_y, float(hall.base) - 1.2) + float(record.eaves_m)
	var u := Vector2(hall.axis[0], hall.axis[1])
	var v := Vector2(-u.y, u.x)
	var wide := 0.0
	for p in outline:
		for q in outline:
			wide = maxf(wide, absf((p - q).dot(v)))
	var ridges := clampi(roundi(wide / 15.0), 1, 4)
	var rise := clampf(float(hall.top) - eaves, 1.6, wide / ridges * 0.32)
	_long_gables(hall, eaves, rise, ridges, 0.9, _color(record, "roof"), _color(record, "wall"))
	var number := 0
	for edge: Array in _edges(outline):
		var length := (edge[0] as Vector2).distance_to(edge[1])
		var bays := maxi(1, roundi(length / 4.0))
		var step := length / bays
		var basis := _basis_of(edge[2])
		if basis.z.dot(Vector3(edge[3].x, 0.0, edge[3].y)) < 0.0:
			basis = _basis_of(-edge[2])
		var out: Vector2 = edge[3]
		for i in bays:
			await _pause()
			number += 1
			var middle: Vector2 = (edge[0] as Vector2) + (edge[2] as Vector2) * step * (i + 0.5)
			var y := maxf(_height(middle + out * 0.4), _height(middle - out * 1.5))
			var at := func(x: float, up: float, z: float) -> Vector3:
				return _at(middle, y) + basis * Vector3(x, up, z)
			var high := eaves - y
			# The band under the roof, the wall behind the stalls, and the column.
			_shell.box(HouseMaterials.PLASTER, Vector3(step + 0.05, high - 3.3, 0.22), at.call(0.0, 3.3 + (high - 3.3) / 2.0, -0.12), _color(record, "wall"), basis)
			_shell.box(HouseMaterials.PLASTER, Vector3(step + 0.05, 0.55, 0.3), at.call(0.0, 3.45, -0.08), _color(record, "band"), basis)
			_shell.box(HouseMaterials.PLASTER, Vector3(step + 0.05, 5.0, 0.12), at.call(0.0, 0.9, -2.3), DARK, basis)
			_shell.box(HouseMaterials.PLASTER, Vector3(0.36, high + 1.5, 0.36), at.call(-step / 2.0, high / 2.0 - 0.75, -0.05), _color(record, "column"), basis)
			_shell.box(HouseMaterials.PLASTER, Vector3(step, 2.0, 2.4), at.call(0.0, -0.88, -1.15), Color("#A7A298"), basis)
			_solid(Vector3(step + 0.05, high + 2.0, 0.5), at.call(0.0, high / 2.0 - 1.0, -0.25), basis)
			if number % 6 == 0:
				_near.box(HouseMaterials.METAL, Vector3(step - 0.4, 3.0, 0.08), at.call(0.0, 1.62, -0.3), Color("#8FA0A8"), basis)
				continue
			_market_stall(at, basis, step, number)
	if not with_sign:
		return
	# The gate at the front, with the sign of the kind of the place.
	var normal := Vector2(hall.front[2], hall.front[3])
	var gate_basis := _basis_of(Vector2(-normal.y, normal.x))
	if gate_basis.z.dot(Vector3(normal.x, 0.0, normal.y)) < 0.0:
		gate_basis = _basis_of(Vector2(normal.y, -normal.x))
	var foot := _height(front + normal * 1.5)
	var high := eaves + 1.4 - foot
	var gate := func(x: float, up: float, z: float) -> Vector3: return _at(front, foot) + gate_basis * Vector3(x, up, z)
	for side: float in [-1.0, 1.0]:
		_shell.box(HouseMaterials.PLASTER, Vector3(0.9, high + 0.6, 0.9), gate.call(side * 4.4, high / 2.0 - 0.3, 1.0), _color(record, "wall"), gate_basis)
		_solid(Vector3(0.9, 4.0, 0.9), gate.call(side * 4.4, 2.0, 1.0), gate_basis)
	_shell.box(HouseMaterials.PLASTER, Vector3(9.7, 2.0, 0.7), gate.call(0.0, high - 1.0, 1.0), _color(record, "band"), gate_basis)
	_shell.box(HouseMaterials.PLASTER, Vector3(10.4, 0.25, 1.1), gate.call(0.0, high + 0.12, 1.0), _color(record, "wall"), gate_basis)
	_sign(str(record.sign), gate.call(0.0, high - 1.0, 1.38), gate_basis, 1.35)


## A table with goods, an awning, and crates.
func _market_stall(at: Callable, basis: Basis, step: float, number: int) -> void:
	var wide := step - 0.9
	_near.box(HouseMaterials.DETAIL, Vector3(wide, 0.75, 0.9), at.call(0.0, 0.5, -0.75), Color("#8C7355") if number % 2 == 0 else Color("#9FA5A3"), basis)
	var count := 4
	for k in count:
		var x := (float(k) + 0.5) / count * wide - wide / 2.0
		var color: Color = GOODS[(number * 5 + k * 3) % GOODS.size()]
		_near.box(HouseMaterials.DETAIL, Vector3(wide / count - 0.08, 0.2 + 0.08 * ((number + k) % 3), 0.75), at.call(x, 1.0, -0.72), color,
				basis * Basis(Vector3.RIGHT, 0.22))
	if number % 3 != 0:
		_near.box(HouseMaterials.CLOTH, Vector3(step - 0.35, 0.05, 1.7), at.call(0.0, 2.85, 0.65), AWNINGS[number % AWNINGS.size()],
				basis * Basis(Vector3.RIGHT, 0.3))
	if number % 4 == 1:
		_near.box(HouseMaterials.DETAIL, Vector3(0.6, 0.45, 0.45), at.call(-wide * 0.3, 0.25, 0.45), GOODS[(number + 2) % GOODS.size()], basis)


## The market of Xóm Lưới: tables with basins under tarps, on the two sides of the road.
func _stalls(record: Dictionary) -> void:
	var size := Vector2(record.stall_m[0], record.stall_m[1])
	var tarps: Array = record.colors.tarp
	var number := 0
	for stall: Array in record.stalls:
		await _pause()
		number += 1
		var middle := Vector2(stall[0], stall[1])
		var to := Vector2(stall[2], stall[3])
		var basis := _basis_of(Vector2(-to.y, to.x))
		if basis.z.dot(Vector3(to.x, 0.0, to.y)) < 0.0:
			basis = _basis_of(Vector2(to.y, -to.x))
		var y := float(stall[4])
		var at := func(x: float, up: float, z: float) -> Vector3: return _at(middle, y) + basis * Vector3(x, up, z)
		_near.box(HouseMaterials.DETAIL, Vector3(size.x - 0.3, 0.55, 0.8), at.call(0.0, 0.35, 0.1), Color("#A9ADAA"), basis)
		for k in 3:
			var x := (k - 1) * (size.x - 0.5) / 3.0
			_near.cylinder(HouseMaterials.DETAIL, 0.32, 0.16, at.call(x, 0.7, 0.12), [Color("#3F77B5"), Color("#C2423A"), Color("#B9BEC0")][(number + k) % 3], 10, basis)
			_near.cylinder(HouseMaterials.DETAIL, 0.27, 0.03, at.call(x, 0.79, 0.12), [Color("#C9CCD0"), Color("#D98A6A"), Color("#7F8B92"), Color("#E0B9A2")][(number * 3 + k) % 4], 10, basis)
		var tarp := Color(str(tarps[(number * 7) % tarps.size()]))
		_near.box(HouseMaterials.CLOTH, Vector3(size.x + 0.25, 0.04, size.y + 0.7), at.call(0.0, 2.4, 0.1), tarp, basis * Basis(Vector3.RIGHT, 0.14))
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_near.box(HouseMaterials.METAL, Vector3(0.05, 2.4, 0.05), at.call(corner.x * size.x / 2.0, 1.2, corner.y * size.y / 2.0), Color("#8C9094"), basis)
		if number % 5 == 1:
			_near.box(HouseMaterials.DETAIL, Vector3(1.9, 0.5, 0.05), at.call(0.0, 2.05, size.y / 2.0 + 0.1), Color("#1F5FA8"), basis)
			if number < 16:
				_sign(str(record.sign), at.call(0.0, 2.05, size.y / 2.0 + 0.14), basis, 0.3)
		if number % 2 == 0:
			_near.box(HouseMaterials.DETAIL, Vector3(0.7, 0.4, 0.45), at.call(size.x * 0.25, 0.2, -size.y / 2.0 + 0.2), Color("#E8E6E0"), basis)
		_solid(Vector3(size.x - 0.2, 1.0, 0.9), at.call(0.0, 0.5, 0.1), basis)
		_solids.append([middle, size.x / 2.0])


# --- The church and the pagoda ------------------------------------------------------

func _church(record: Dictionary, hall: Dictionary) -> void:
	var outline := _outline(hall)
	var wall := _color(record, "wall")
	var trim := _color(record, "trim")
	var front := Vector2(hall.front[0], hall.front[1])
	var normal := Vector2(hall.front[2], hall.front[3])
	var floor_y := float(hall.base)
	var low := float(hall.low) - 0.6
	var eaves := floor_y + float(record.eaves_m)
	_gables(hall, HouseMaterials.TILE_ROOF, eaves, clampf(float(hall.top) - eaves, 3.0, 6.5), 1, 0.5, _color(record, "roof"), wall)
	for edge: Array in _edges(outline):
		await _pause()
		var length := (edge[0] as Vector2).distance_to(edge[1])
		var basis := _basis_of(edge[2])
		if basis.z.dot(Vector3(edge[3].x, 0.0, edge[3].y)) < 0.0:
			basis = _basis_of(-edge[2])
		var middle: Vector2 = ((edge[0] as Vector2) + (edge[1] as Vector2)) / 2.0
		_shell.box(HouseMaterials.PLASTER, Vector3(length + 0.1, eaves - low, 0.3), _at(middle, (eaves + low) / 2.0) - basis.z * 0.15, wall, basis)
		_near.box(HouseMaterials.PLASTER, Vector3(length + 0.2, 0.9, 0.12), _at(middle, floor_y + 0.45) + basis.z * 0.05, trim.darkened(0.25), basis)
		_near.box(HouseMaterials.PLASTER, Vector3(length + 0.3, 0.3, 0.3), _at(middle, eaves - 0.25) + basis.z * 0.1, trim, basis)
		_solid(Vector3(length + 0.1, eaves - low, 0.4), _at(middle, (eaves + low) / 2.0) - basis.z * 0.2, basis)
		var bays := floori(length / 3.6)
		for i in bays:
			var p: Vector2 = (edge[0] as Vector2) + (edge[2] as Vector2) * length * (i + 0.5) / bays
			_window(p, basis, floor_y + 1.7, Vector2(0.95, 3.0), _color(record, "window"), trim)
			var q: Vector2 = (edge[0] as Vector2) + (edge[2] as Vector2) * length * float(i) / bays
			_near.box(HouseMaterials.PLASTER, Vector3(0.45, eaves - floor_y - 0.4, 0.35), _at(q, floor_y + (eaves - floor_y - 0.4) / 2.0) + basis.z * 0.12, trim, basis)
	# The bell tower at the front.
	var side := float(record.tower_m[0])
	var high := float(record.tower_m[1])
	var spire := float(record.tower_m[2])
	var basis := _basis_of(Vector2(-normal.y, normal.x))
	if basis.z.dot(Vector3(normal.x, 0.0, normal.y)) < 0.0:
		basis = _basis_of(Vector2(normal.y, -normal.x))
	var center := front - normal * (side / 2.0 - 1.2)
	var foot := minf(_height(front + normal * 2.0), floor_y)
	_shell.box(HouseMaterials.PLASTER, Vector3(side, high + floor_y - low, side), _at(center, (floor_y + high + low) / 2.0), wall, basis)
	_solid(Vector3(side, high, side), _at(center, floor_y + high / 2.0 - 1.0), basis)
	for up: float in [6.8, 12.4, high]:
		_shell.box(HouseMaterials.PLASTER, Vector3(side + 0.5, 0.35, side + 0.5), _at(center, floor_y + up), trim, basis)
	for k in 4:
		var turned := basis * Basis(Vector3.UP, k * PI / 2.0)
		var face := center + Vector2(turned.z.x, turned.z.z) * side / 2.0
		for x: float in [-0.95, 0.95]:
			_window(face + Vector2(turned.x.x, turned.x.z) * x, turned, floor_y + 13.4, Vector2(1.0, 3.4), DARK, trim)
		if k != 0:
			_window(face, turned, floor_y + 8.2, Vector2(1.0, 2.6), _color(record, "window"), trim)
		var tip := _at(center, floor_y + high + spire)
		var a := _at(center, floor_y + high) + turned * Vector3(-side / 2.0 - 0.1, 0.1, side / 2.0 + 0.1)
		var b := _at(center, floor_y + high) + turned * Vector3(side / 2.0 + 0.1, 0.1, side / 2.0 + 0.1)
		_triangle(_shell, HouseMaterials.TILE_ROOF, a, b, tip, _color(record, "roof"), turned.z)
		for x: float in [-1.0, 1.0]:
			_near.box(HouseMaterials.PLASTER, Vector3(0.5, high, 0.25), _at(center, floor_y + high / 2.0) + turned * Vector3(x * (side / 2.0 - 0.25), 0.0, side / 2.0 + 0.08), trim, turned)
	_shell.box(HouseMaterials.DETAIL, Vector3(0.16, 2.2, 0.16), _at(center, floor_y + high + spire + 0.9), trim, basis)
	_shell.box(HouseMaterials.DETAIL, Vector3(1.2, 0.16, 0.16), _at(center, floor_y + high + spire + 1.3), trim, basis)
	# The door, the round window, and the steps.
	var door := center + normal * side / 2.0
	_window(door, basis, floor_y + 0.1, Vector2(2.3, 4.4), WOOD, trim)
	_near.cylinder(HouseMaterials.PLASTER, 1.25, 0.2, _at(door, floor_y + 9.6) + basis.z * 0.06, trim, 16, basis * Basis(Vector3.RIGHT, PI / 2.0))
	_near.cylinder(HouseMaterials.DETAIL, 0.95, 0.24, _at(door, floor_y + 9.6) + basis.z * 0.08, _color(record, "window"), 16, basis * Basis(Vector3.RIGHT, PI / 2.0))
	_steps(door, basis, foot, floor_y, side + 1.4, Color("#B9B2A4"))


## A window with a round top and a frame.
func _window(p: Vector2, basis: Basis, sill: float, size: Vector2, color: Color, frame: Color) -> void:
	var at := _at(p, sill + size.y / 2.0)
	_near.box(HouseMaterials.PLASTER, Vector3(size.x + 0.35, size.y + 0.1, 0.12), at + basis.z * 0.03, frame, basis)
	_near.box(HouseMaterials.DETAIL, Vector3(size.x, size.y, 0.14), at + basis.z * 0.05, color, basis)
	var top := _at(p, sill + size.y)
	_near.cylinder(HouseMaterials.PLASTER, size.x / 2.0 + 0.175, 0.12, top + basis.z * 0.03, frame, 12, basis * Basis(Vector3.RIGHT, PI / 2.0))
	_near.cylinder(HouseMaterials.DETAIL, size.x / 2.0, 0.14, top + basis.z * 0.05, color, 12, basis * Basis(Vector3.RIGHT, PI / 2.0))


## Steps from the ground to a floor, out of a wall. A ramp is the solid shape.
func _steps(p: Vector2, basis: Basis, from: float, to: float, wide: float, color: Color) -> void:
	var rise := to - from
	if rise < 0.12:
		return
	var count := ceili(rise / 0.17)
	for i in count:
		var deep := (count - i) * 0.32
		_shell.box(HouseMaterials.PLASTER, Vector3(wide, rise / count + 0.4, deep), _at(p, from + rise * (i + 1.0) / count - (rise / count + 0.4) / 2.0) + basis.z * deep / 2.0, color, basis)
		_solid(Vector3(wide, rise / count + 0.4, deep), _at(p, from + rise * (i + 1.0) / count - (rise / count + 0.4) / 2.0) + basis.z * deep / 2.0, basis)


func _pagoda(record: Dictionary, hall: Dictionary) -> void:
	var outline := _outline(hall)
	var u := Vector2(hall.axis[0], hall.axis[1])
	var v := Vector2(-u.y, u.x)
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for p in outline:
		var q := Vector2(p.dot(u), p.dot(v))
		low = low.min(q)
		high = high.max(q)
	var middle := u * (low.x + high.x) / 2.0 + v * (low.y + high.y) / 2.0
	var half := (high - low) / 2.0 - Vector2(1.6, 1.6)
	var normal := Vector2(hall.front[2], hall.front[3])
	var foot := _height(middle + normal * ((high - low).y / 2.0 + 1.5))
	var floor_y := foot + 0.9
	var eave := floor_y + float(record.eaves_m)
	var basis := _basis_of(u)
	if basis.z.dot(Vector3(normal.x, 0.0, normal.y)) < 0.0:
		basis = _basis_of(-u)
	var at := func(x: float, up: float, z: float) -> Vector3: return _at(middle, floor_y) + basis * Vector3(x, up, z)
	_shell.box(HouseMaterials.PLASTER, Vector3(half.x * 2.0 + 1.6, 4.0, half.y * 2.0 + 1.6), at.call(0.0, -2.0, 0.0), _color(record, "base"), basis)
	_solid(Vector3(half.x * 2.0 + 1.6, 4.0, half.y * 2.0 + 1.6), at.call(0.0, -2.0, 0.0), basis)
	var room := half - Vector2(1.9, 1.9)
	_shell.box(HouseMaterials.PLASTER, Vector3(room.x * 2.0, float(record.eaves_m) + 0.6, room.y * 2.0), at.call(0.0, float(record.eaves_m) / 2.0 + 0.3, 0.0), _color(record, "wall"), basis)
	_solid(Vector3(room.x * 2.0, 6.0, room.y * 2.0), at.call(0.0, 3.0, 0.0), basis)
	var column := _color(record, "column")
	for side: Array in [[half.x, half.y, false], [half.y, half.x, true]]:
		var count := maxi(2, roundi(float(side[0]) * 2.0 / 3.6))
		for i in count + 1:
			for face: float in [-1.0, 1.0]:
				var x := lerpf(-float(side[0]), float(side[0]), float(i) / count)
				var place := Vector3(x, 0.0, face * float(side[1])) if not side[2] else Vector3(face * float(side[1]), 0.0, x)
				_shell.cylinder(HouseMaterials.DETAIL, 0.2, float(record.eaves_m) + 0.3, at.call(place.x, float(record.eaves_m) / 2.0 + 0.1, place.z), column, 8, basis)
	# The doors at the front, and the round windows of the other walls.
	var doors := maxi(3, roundi(room.x * 2.0 / 4.2))
	for i in doors:
		var x := lerpf(-room.x, room.x, (i + 0.5) / doors)
		_near.box(HouseMaterials.DETAIL, Vector3(2.5, 2.9, 0.12), at.call(x, 1.45, room.y + 0.05), column.darkened(0.25), basis)
		for k in 4:
			_near.box(HouseMaterials.DETAIL, Vector3(0.52, 2.6, 0.08), at.call(x + (k - 1.5) * 0.6, 1.4, room.y + 0.13), WOOD.lightened(0.12), basis)
		_near.box(HouseMaterials.DETAIL, Vector3(2.9, 0.45, 0.14), at.call(x, 3.15, room.y + 0.06), _color(record, "trim"), basis)
	var roof := _color(record, "roof")
	var under := Color("#6B3A2A")
	var inner := half - Vector2(2.6, 2.6)
	_hip(middle, u, half + Vector2(1.5, 1.5), inner, eave, eave + 1.9, 0.75, roof, under)
	_shell.box(HouseMaterials.PLASTER, Vector3(inner.x * 2.0 - 0.6, 1.5, inner.y * 2.0 - 0.6), at.call(0.0, float(record.eaves_m) + 2.35, 0.0), _color(record, "trim"), basis)
	var ridge := maxf(inner.x - inner.y, 2.0)
	var second := eave + 2.9
	_hip(middle, u, inner + Vector2(0.9, 0.9), Vector2(ridge, 0.05), second, second + 3.4, 0.7, roof, under)
	_shell.box(HouseMaterials.PLASTER, Vector3(ridge * 2.0 + 0.6, 0.45, 0.35), _at(middle, second + 3.5), _color(record, "trim"), basis)
	for x: float in [-1.0, 1.0]:
		_shell.box(HouseMaterials.PLASTER, Vector3(0.4, 1.0, 0.3), _at(middle, second + 3.9) + basis * Vector3(x * ridge, 0.0, 0.0), _color(record, "trim"), basis * Basis(Vector3.BACK, -x * 0.4))
	_steps(middle + normal * (half.y + 0.8), basis, foot, floor_y, 7.0, _color(record, "base"))


# --- The bus station ------------------------------------------------------------------

func _station(record: Dictionary, hall: Dictionary, with_sign: bool) -> void:
	var outline := _outline(hall)
	var floor_y := float(hall.base)
	var low := float(hall.low) - 0.6
	var top := maxf(float(hall.top), floor_y + 5.6)
	for edge: Array in _edges(outline):
		await _pause()
		var length := (edge[0] as Vector2).distance_to(edge[1])
		var basis := _basis_of(edge[2])
		if basis.z.dot(Vector3(edge[3].x, 0.0, edge[3].y)) < 0.0:
			basis = _basis_of(-edge[2])
		var middle: Vector2 = ((edge[0] as Vector2) + (edge[1] as Vector2)) / 2.0
		_shell.box(HouseMaterials.PLASTER, Vector3(length + 0.1, floor_y + 0.5 - low, 0.3), _at(middle, (floor_y + 0.5 + low) / 2.0) - basis.z * 0.12, Color("#B9B4A8"), basis)
		_shell.box(HouseMaterials.GLASS, Vector3(length, 3.4, 0.12), _at(middle, floor_y + 2.1) - basis.z * 0.25, _color(record, "glass"), basis)
		_shell.box(HouseMaterials.PLASTER, Vector3(length + 0.3, top - floor_y - 3.7, 0.4), _at(middle, (top + floor_y + 3.7) / 2.0), _color(record, "wall"), basis)
		_shell.box(HouseMaterials.PLASTER, Vector3(length + 0.4, 0.9, 0.46), _at(middle, top - 0.45) + basis.z * 0.02, _color(record, "band"), basis)
		_solid(Vector3(length + 0.1, top - low, 0.4), _at(middle, (top + low) / 2.0) - basis.z * 0.15, basis)
		var bays := maxi(1, roundi(length / 4.2))
		for i in bays:
			await _pause()
			var p: Vector2 = (edge[0] as Vector2) + (edge[2] as Vector2) * length * float(i) / bays
			_shell.box(HouseMaterials.PLASTER, Vector3(0.4, top - low, 0.4), _at(p, (top + low) / 2.0) - basis.z * 0.05, _color(record, "wall"), basis)
			var q: Vector2 = (edge[0] as Vector2) + (edge[2] as Vector2) * length * (i + 0.5) / bays
			_near.box(HouseMaterials.METAL, Vector3(0.08, 3.4, 0.16), _at(q, floor_y + 2.1) - basis.z * 0.22, Color("#D5D8DA"), basis)
	var points := PackedVector2Array(outline)
	for i in Geometry2D.triangulate_polygon(points).size() / 3:
		var t := Geometry2D.triangulate_polygon(points)
		_triangle(_shell, HouseMaterials.DETAIL, _at(points[t[i * 3]], top - 0.1), _at(points[t[i * 3 + 1]], top - 0.1), _at(points[t[i * 3 + 2]], top - 0.1), _color(record, "roof"), Vector3.UP)
	if not with_sign:
		return
	# A roof over the way to the coaches, along the front, with the sign on its edge.
	var front := Vector2(hall.front[0], hall.front[1])
	var normal := Vector2(hall.front[2], hall.front[3])
	var wide := minf(float(hall.front[4]), 60.0) - 2.0
	var basis := _basis_of(Vector2(-normal.y, normal.x))
	if basis.z.dot(Vector3(normal.x, 0.0, normal.y)) < 0.0:
		basis = _basis_of(Vector2(normal.y, -normal.x))
	_shell.box(HouseMaterials.METAL_ROOF, Vector3(wide, 0.14, 5.0), _at(front, floor_y + 4.1) + basis.z * 2.4, _color(record, "roof"), basis * Basis(Vector3.RIGHT, 0.05))
	_shell.box(HouseMaterials.PLASTER, Vector3(wide, 0.6, 0.12), _at(front, floor_y + 4.05) + basis.z * 4.9, _color(record, "band"), basis)
	for i in maxi(2, roundi(wide / 6.0)) + 1:
		var x := lerpf(-wide / 2.0 + 0.2, wide / 2.0 - 0.2, float(i) / maxi(2, roundi(wide / 6.0)))
		var p := front + normal * 4.6 + Vector2(basis.x.x, basis.x.z) * x
		var y := _height(p)
		_shell.box(HouseMaterials.METAL, Vector3(0.16, floor_y + 4.0 - y, 0.16), _at(p, (floor_y + 4.0 + y) / 2.0), Color("#C9CDD0"), basis)
		_solid(Vector3(0.2, 3.0, 0.2), _at(p, y + 1.5), basis)
		if i % 2 == 1:
			_near.box(HouseMaterials.DETAIL, Vector3(2.4, 0.08, 0.45), _at(p, y + 0.45) - basis.z * 1.8, Color("#2E6BA6"), basis)
			_near.box(HouseMaterials.DETAIL, Vector3(2.2, 0.4, 0.08), _at(p, y + 0.22) - basis.z * 1.8, Color("#8C9094"), basis)
	_shell.box(HouseMaterials.PLASTER, Vector3(12.0, 1.9, 0.35), _at(front, top + 0.95), _color(record, "band"), basis)
	# The accents of "BẾN XE" stay on the board of 1.9 m.
	_sign(str(record.sign), _at(front, top + 0.95) + basis.z * 0.2, basis, 1.0)


func _coaches(record: Dictionary) -> void:
	var colors: Array = record.colors.coach
	var number := 0
	for coach: Array in record.coaches:
		await _pause()
		var ahead := Vector2(coach[2], coach[3])
		var basis := _basis_of(ahead)
		var middle := Vector2(coach[0], coach[1])
		var y := float(coach[4])
		var paint := Color(str(colors[number % colors.size()]))
		number += 1
		var at := func(x: float, up: float, z: float) -> Vector3: return _at(middle, y) + basis * Vector3(x, up, z)
		_shell.box(HouseMaterials.DETAIL, Vector3(11.4, 1.35, 2.46), at.call(0.0, 1.05, 0.0), paint, basis)
		_shell.box(HouseMaterials.GLASS, Vector3(11.2, 1.05, 2.4), at.call(0.0, 2.2, 0.0), GLASS_DARK, basis)
		_shell.box(HouseMaterials.DETAIL, Vector3(11.4, 0.42, 2.46), at.call(0.0, 2.92, 0.0), Color("#F0EEE8"), basis)
		_near.box(HouseMaterials.DETAIL, Vector3(2.4, 0.24, 1.6), at.call(-1.0, 3.22, 0.0), Color("#D8D8D4"), basis)
		_near.box(HouseMaterials.GLASS, Vector3(0.1, 1.5, 2.2), at.call(5.7, 2.05, 0.0), GLASS_DARK, basis)
		for x: float in [-3.6, 3.7]:
			for z: float in [-1.12, 1.12]:
				_near.cylinder(HouseMaterials.DETAIL, 0.5, 0.3, at.call(x, 0.5, z), Color("#26262A"), 12, basis * Basis(Vector3.RIGHT, PI / 2.0))
				_near.cylinder(HouseMaterials.DETAIL, 0.26, 0.32, at.call(x, 0.5, z), Color("#A9ADB0"), 10, basis * Basis(Vector3.RIGHT, PI / 2.0))
		for z: float in [-0.85, 0.85]:
			_near.box(HouseMaterials.DETAIL, Vector3(0.06, 0.2, 0.4), at.call(5.72, 0.85, z), Color("#F4F0DC"), basis)
			_near.box(HouseMaterials.DETAIL, Vector3(0.06, 0.25, 0.3), at.call(-5.72, 1.1, z), Color("#B8322A"), basis)
		_solid(Vector3(11.4, 3.2, 2.5), at.call(0.0, 1.6, 0.0), basis)


# --- The statue and the roundabouts ------------------------------------------------------

func _statue(record: Dictionary) -> void:
	var middle := Vector2(record.at[0], record.at[1])
	var y := float(record.base)
	var wide := float(record.pedestal_m[0])
	var high := float(record.pedestal_m[1])
	var front := Vector2(record.front[0], record.front[1])
	# The pedestal has the direction of its outline; the figure looks along the nearest side.
	var axis := Vector2(record.axis[0], record.axis[1])
	var best := axis
	for k in 4:
		var turned := axis.rotated(k * PI / 2.0)
		if turned.dot(front) > best.dot(front):
			best = turned
	var basis := _basis_of(Vector2(-best.y, best.x))
	if basis.z.dot(Vector3(best.x, 0.0, best.y)) < 0.0:
		basis = _basis_of(Vector2(best.y, -best.x))
	var stone := _color(record, "stone")
	var step := _color(record, "step")
	var at := func(x: float, up: float, z: float) -> Vector3: return _at(middle, y) + basis * Vector3(x, up, z)
	for i in 3:
		var size := wide + 2.4 - i * 0.8
		_shell.box(HouseMaterials.PLASTER, Vector3(size, 0.7, size), at.call(0.0, 0.17 * (i + 1) - 0.35, 0.0), step, basis)
		_solid(Vector3(size, 0.7, size), at.call(0.0, 0.17 * (i + 1) - 0.35, 0.0), basis)
	_shell.box(HouseMaterials.PLASTER, Vector3(wide * 0.78, 0.6, wide * 0.78), at.call(0.0, 0.8, 0.0), stone, basis)
	_shell.box(HouseMaterials.PLASTER, Vector3(wide * 0.6, high - 1.5, wide * 0.6), at.call(0.0, 1.1 + (high - 1.5) / 2.0, 0.0), stone, basis)
	_shell.box(HouseMaterials.PLASTER, Vector3(wide * 0.72, 0.4, wide * 0.72), at.call(0.0, high - 0.2, 0.0), stone.lightened(0.1), basis)
	_near.box(HouseMaterials.DETAIL, Vector3(wide * 0.42, high * 0.32, 0.08), at.call(0.0, high * 0.52, wide * 0.3 + 0.03), Color("#6B2F26"), basis)
	_solid(Vector3(wide * 0.78, high + 4.0, wide * 0.78), at.call(0.0, high / 2.0 + 2.0, 0.0), basis)
	_solids.append([middle, wide / 2.0 + 1.2])
	# The figure: a robe, armor on the chest, a helmet, an arm that points ahead, and a sword.
	var tall := float(record.figure_m)
	var m := tall / 6.0
	var bronze := _color(record, "bronze")
	var turn := atan2(basis.z.x, basis.z.z)
	var key := HouseMaterials.DETAIL
	_lathe(_shell, key, at.call(0.0, high, 0.0), [Vector2(1.15, 0.0) * m, Vector2(1.02, 0.5) * m, Vector2(0.86, 1.7) * m, Vector2(0.74, 2.7) * m,
			Vector2(0.86, 3.3) * m, Vector2(1.0, 4.1) * m, Vector2(0.86, 4.55) * m, Vector2(0.32, 4.8) * m, Vector2(0.27, 5.0) * m], bronze, 12, 0.72, turn)
	_lathe(_shell, key, at.call(0.0, high + 5.0 * m, 0.05 * m), [Vector2(0.2, 0.0) * m, Vector2(0.36, 0.2) * m, Vector2(0.38, 0.45) * m, Vector2(0.3, 0.68) * m,
			Vector2(0.44, 0.7) * m, Vector2(0.3, 0.9) * m, Vector2(0.1, 1.05) * m, Vector2(0.02, 1.3) * m], bronze, 10, 1.0, turn)
	_shell.box(key, Vector3(1.75, 0.16, 1.25) * m, at.call(0.0, high + 2.75 * m, 0.0), bronze.lightened(0.12), basis)
	# (The right hand of the figure is at -X when it looks along +Z.)
	_shell.box(key, Vector3(0.36, 0.36, 1.2) * m, at.call(-0.98 * m, high + 4.1 * m, 0.45 * m), bronze, basis * Basis(Vector3.RIGHT, 0.18))
	_shell.box(key, Vector3(0.26, 0.26, 1.2) * m, at.call(-0.98 * m, high + 3.95 * m, 1.45 * m), bronze, basis * Basis(Vector3.RIGHT, 0.12))
	_shell.box(key, Vector3(0.1, 0.1, 0.4) * m, at.call(-0.98 * m, high + 3.87 * m, 2.2 * m), bronze, basis)
	_shell.box(key, Vector3(0.36, 1.25, 0.36) * m, at.call(1.05 * m, high + 3.75 * m, 0.0), bronze, basis * Basis(Vector3.BACK, 0.2))
	_shell.box(key, Vector3(0.28, 0.28, 0.95) * m, at.call(1.12 * m, high + 3.1 * m, 0.4 * m), bronze, basis)
	_shell.box(key, Vector3(0.14, 0.2, 3.0) * m, at.call(1.2 * m, high + 2.75 * m, -0.35 * m), bronze.darkened(0.2), basis * Basis(Vector3.RIGHT, -0.5))
	# The incense urn in front.
	var urn := middle + best * (wide / 2.0 + 3.4)
	var ground := _height(urn)
	_near.box(HouseMaterials.PLASTER, Vector3(1.5, 0.5, 1.5), _at(urn, ground + 0.1), step, basis)
	_lathe(_near, key, _at(urn, ground + 0.35), [Vector2(0.35, 0.0), Vector2(0.6, 0.35), Vector2(0.55, 0.7), Vector2(0.7, 0.85), Vector2(0.62, 0.86), Vector2(0.02, 0.8)], _color(record, "urn"), 12)
	_solid(Vector3(1.5, 1.3, 1.5), _at(urn, ground + 0.65), basis)
	_solids.append([urn, 0.9])


func _island(record: Dictionary) -> void:
	var middle := Vector2(record.middle[0], record.middle[1])
	var radius := float(record.radius)
	var curb := _color(record, "curb")
	var parts := clampi(roundi(TAU * radius / 3.0), 24, 120)
	for i in parts:
		await _pause()
		var a := middle + Vector2.from_angle(TAU * i / parts) * radius
		var b := middle + Vector2.from_angle(TAU * (i + 1.0) / parts) * radius
		var p := (a + b) / 2.0
		var basis := _basis_of((b - a).normalized())
		var slope := atan2(_height(b) - _height(a), a.distance_to(b))
		_shell.box(HouseMaterials.PLASTER, Vector3(a.distance_to(b) + 0.06, 0.55, 0.28), _at(p, (_height(a) + _height(b)) / 2.0 - 0.06), curb if i % 2 == 0 else curb.darkened(0.12),
				basis * Basis(Vector3.BACK, slope))
	if record.center_piece == "lamp":
		await _lamp_island(record, middle, radius)
	else:
		await _monument(record, middle)


## Beds of flowers in a ring: low round bushes.
func _flower_ring(middle: Vector2, radius: float, count: int, colors: Array, size: float) -> void:
	for i in count:
		await _pause()
		var p := middle + Vector2.from_angle(TAU * i / count) * radius
		var color := Color(str(colors[(i / 2) % colors.size()]))
		_lathe(_near, HouseMaterials.DETAIL, _at(p, _height(p) - 0.05), [Vector2(size, 0.0), Vector2(size * 1.05, 0.22), Vector2(size * 0.7, 0.42), Vector2(0.02, 0.5)],
				Color("#4F7A38"), 7)
		_near.cylinder(HouseMaterials.DETAIL, size * 0.72, 0.1, _at(p, _height(p) + 0.42), color, 7)


func _lamp_island(record: Dictionary, middle: Vector2, radius: float) -> void:
	var stone := _color(record, "stone")
	var y := _height(middle)
	_lathe(_shell, HouseMaterials.PLASTER, _at(middle, y - 0.4), [Vector2(3.4, 0.0), Vector2(3.4, 0.85), Vector2(3.0, 0.85), Vector2(3.0, 0.7), Vector2(0.02, 0.7)], stone, 20)
	_solid(Vector3(5.6, 1.6, 5.6), _at(middle, y + 0.4))
	await _flower_ring(middle, 2.3, 12, record.colors.flowers, 0.5)
	await _flower_ring(middle, radius * 0.55, 26, record.colors.flowers, 0.6)
	await _flower_ring(middle, radius - 1.6, 40, record.colors.flowers, 0.5)
	var high := float(record.height_m)
	_shell.cylinder(HouseMaterials.METAL, 0.16, high, _at(middle, y + high / 2.0), Color("#8C9094"), 10)
	for i in 6:
		var way := Vector2.from_angle(TAU * i / 6.0)
		var basis := _basis_of(way)
		_shell.box(HouseMaterials.METAL, Vector3(1.6, 0.08, 0.08), _at(middle + way * 0.8, y + high - 0.2), Color("#8C9094"), basis)
		_shell.box(HouseMaterials.GLOW, Vector3(0.7, 0.14, 0.4), _at(middle + way * 1.6, y + high - 0.25), Color("#F4F0DC"), basis)


## The monument of the large roundabout: a round platform with steps, three tall blades,
## and a low curved wall behind it.
func _monument(record: Dictionary, middle: Vector2) -> void:
	var stone := _color(record, "stone")
	var y := _height(middle)
	var wide := float(record.platform_m)
	for i in 5:
		var r := wide - i * 0.45
		_shell.cylinder(HouseMaterials.PLASTER, r, 0.9, _at(middle, y - 0.45 + 0.17 * (i + 1)), stone.darkened(0.12 - i * 0.02), 40)
		var shape := CollisionShape3D.new()
		var disc := CylinderShape3D.new()
		disc.radius = r
		disc.height = 0.9
		shape.shape = disc
		shape.position = _at(middle, y - 0.45 + 0.17 * (i + 1))
		_body.add_child(shape)
	var floor_y := y + 0.85
	var high := float(record.height_m)
	for i in 3:
		var way := Vector2.from_angle(TAU * i / 3.0 + PI / 6.0)
		var basis := _basis_of(way)
		# A blade: wide at the foot, narrow at the top.
		var foot := _at(middle, floor_y)
		var points: Array[Vector3] = [Vector3(0.35, 0.0, 0.0), Vector3(3.6, 0.0, 0.0), Vector3(1.5, high * 0.82, 0.0), Vector3(0.35, high, 0.0)]
		for side: float in [-1.0, 1.0]:
			var face: Array[Vector3] = []
			for p in points:
				face.append(foot + basis * (p + Vector3(0.0, 0.0, side * lerpf(0.55, 0.28, p.y / high))))
			_face(_shell, HouseMaterials.PLASTER, face, stone, basis.z * side)
		for k in 3:
			var a := points[k + 1 if k < 2 else 3]
			var b := points[k + 2 if k < 2 else 0]
			var za := lerpf(0.55, 0.28, a.y / high)
			var zb := lerpf(0.55, 0.28, b.y / high)
			_face(_shell, HouseMaterials.PLASTER, [foot + basis * (a + Vector3(0, 0, za)), foot + basis * (b + Vector3(0, 0, zb)),
					foot + basis * (b - Vector3(0, 0, zb)), foot + basis * (a - Vector3(0, 0, za))], stone.lightened(0.05), basis.x if k < 2 else -basis.x)
		_solid(Vector3(3.4, 6.0, 1.1), foot + basis * Vector3(1.9, 3.0, 0.0), basis)
	_shell.cylinder(HouseMaterials.DETAIL, 1.0, 0.3, _at(middle, floor_y + high * 0.8), Color("#C9A23A"), 5, Basis(Vector3.RIGHT, PI / 2.0))
	for i in 11:
		var angle := lerpf(-1.0, 1.0, i / 10.0) - PI / 2.0
		var p := middle + Vector2.from_angle(angle) * (wide - 4.5)
		var basis := _basis_of(Vector2.from_angle(angle + PI / 2.0))
		_shell.box(HouseMaterials.PLASTER, Vector3(2.4, 2.6, 0.5), _at(p, floor_y + 1.3), stone.darkened(0.08), basis)
		_near.box(HouseMaterials.DETAIL, Vector3(1.7, 1.5, 0.6), _at(p, floor_y + 1.4), Color("#8A6A4A"), basis)
		_solid(Vector3(2.4, 2.6, 0.6), _at(p, floor_y + 1.3), basis)
	await _flower_ring(middle, wide + 2.4, 56, record.colors.flowers, 0.7)
	await _flower_ring(middle, float(record.radius) - 3.0, 120, record.colors.flowers, 0.6)
