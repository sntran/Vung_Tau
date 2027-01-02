class_name QuanCoc
extends Node3D
## The quán cóc of the streets (plan 0037, R19): an umbrella, a small counter with
## the iced tea and the coffee, two low tables, and plastic stools, on the free
## ground near a corner. tools/city/standing.py finds the places.
##
## A stall is one mesh with the colors in its points, at two levels, and it opens
## before 06:00. Its guests and its seller are MultiMeshes of the file
## assets/world/quan_coc.low.glb (tools/world/wide_level.py): each guest sits on one
## of the stools. A stall has only its counter, its tables, and its post as solid things.

const PEOPLE := "res://assets/world/quan_coc.low.glb"
const LOOKS := 3
## The detailed mesh to the first distance, the light one to the second (m), and the people (m).
const NEAR_M := 32.0
const FAR_M := 120.0
const PEOPLE_M := 60.0
const LOOK_S := 0.5
## Open from, to (minutes), and the hours with the most guests: the coffee of the morning, and the evening.
const OPEN := [330.0, 1320.0]
const BUSY := [[390.0, 570.0], [960.0, 1200.0]]
## [the color of the umbrella, its second color, the stools, the counter] of each look.
const COLORS := [
	["#B23A2C", "#D9B24A", "#B3261E", "#7B4A28"],
	["#23589A", "#D8DCD9", "#1F5FA8", "#8A9296"],
	["#2F7D4F", "#D9D5C4", "#2F7D4F", "#6B4630"],
]
## The stools: [x, z, the direction to its table]. +Z is the side of the street. The first table is at (-0.35, 0.55).
const TABLES := [Vector2(-0.35, 0.6), Vector2(0.85, 0.75)]
const STOOLS := [Vector2(-0.95, 0.65), Vector2(-0.4, 1.2), Vector2(0.18, 0.5), Vector2(1.42, 0.7), Vector2(0.8, 1.33), Vector2(0.95, 0.15)]
const COUNTER := Vector2(-0.35, -0.95)
const SELLER := Vector2(-0.35, -1.42)
const UMBRELLA := Vector2(0.25, 0.0)

var standing: Standing
var minute := 600.0
## The height of the floor at a point (Vector3 -> float): the sidewalk that the game draws. Not set: the height of the data (the ground).
var floor_of := Callable()
var _meshes: Dictionary = {}  # Vector2i(look, level) -> ArrayMesh
var _shown: Dictionary = {}  # stall -> MeshInstance3D
var _bodies: Dictionary = {}  # stall -> StaticBody3D
var _people: Array[MultiMeshInstance3D] = []
var _seller := -1
var _wait := 0.0
static var _material: StandardMaterial3D
var _st: SurfaceTool


func setup(places: Standing) -> bool:
	standing = places
	if standing == null or standing.stalls.is_empty():
		return false
	if ResourceLoader.exists(PEOPLE) and not WebPacks.hides(PEOPLE):
		_load_people()
	return true


func update_time(minutes: float) -> void:
	if absf(minutes - minute) > 4.0:
		_wait = 0.0
	minute = minutes


func is_open() -> bool:
	return minute >= OPEN[0] and minute < OPEN[1]


func _process(delta: float) -> void:
	_wait -= delta
	var camera := get_viewport().get_camera_3d()
	if _wait > 0.0 or camera == null:
		return
	_wait = LOOK_S
	show_near(camera.global_position)


## Shows the stalls near the eye.
func show_near(eye: Vector3) -> void:
	if _people.is_empty() and ResourceLoader.exists(PEOPLE) and not WebPacks.hides(PEOPLE):
		_load_people()
	var guests: Array = []
	guests.resize(_people.size())
	for k in guests.size():
		guests[k] = [] as Array[Transform3D]
	for i in standing.stalls.size():
		var at: Vector3 = standing.stalls[i][0]
		var d := eye.distance_to(at)
		if d > FAR_M or not is_open():
			_free_stall(i)
			continue
		var node: MeshInstance3D = _shown.get(i)
		if node == null:
			node = MeshInstance3D.new()
			node.name = "Stall%d" % i
			node.transform = place_of(i)
			node.material_override = _paint()
			add_child(node)
			_shown[i] = node
		node.mesh = _mesh_of(int(standing.stalls[i][3]) % LOOKS, 0 if d < NEAR_M else 1)
		if d < NEAR_M * 1.5 and not _bodies.has(i):
			_bodies[i] = _body_of(i)
		if d < PEOPLE_M:
			for row: Array in people_of(i, minute):
				if row[0] < guests.size():
					guests[row[0]].append(node.transform * (row[1] as Transform3D))
	for k in _people.size():
		var many := _people[k].multimesh
		many.visible_instance_count = mini(guests[k].size(), many.instance_count)
		for n in many.visible_instance_count:
			many.set_instance_transform(n, guests[k][n])
		_people[k].visible = many.visible_instance_count > 0


func _free_stall(i: int) -> void:
	for some: Dictionary in [_shown, _bodies]:
		if some.has(i):
			(some[i] as Node).queue_free()
			some.erase(i)


## The place of a stall: +Z to the street.
func place_of(i: int) -> Transform3D:
	var out: Vector2 = standing.stalls[i][1]
	var at: Vector3 = standing.stalls[i][0]
	if floor_of.is_valid():
		at.y = floor_of.call(at)
	return Transform3D(Basis(Vector3(out.y, 0.0, -out.x), Vector3.UP, Vector3(out.x, 0.0, out.y)), at)


## The seller and the guests of a stall at a minute: [the number of the mesh, its place in the stall] each.
func people_of(i: int, at_minute: float) -> Array:
	var out: Array = []
	if _people.is_empty():
		return out
	if _seller >= 0:
		out.append([_seller, Transform3D(Basis(), Vector3(SELLER.x, 0.0, SELLER.y))])
	var numbers := RandomNumberGenerator.new()
	# Other guests each 40 minutes.
	numbers.seed = hash([int(standing.stalls[i][3]), int(at_minute / 40.0)])
	var busy := BUSY.any(func(part: Array) -> bool: return at_minute >= part[0] and at_minute < part[1])
	var count := numbers.randi_range(2, 5) if busy else numbers.randi_range(0, 3)
	var free := range(STOOLS.size())
	for n in count:
		var k: int = free.pop_at(numbers.randi() % free.size())
		var kind := numbers.randi() % maxi(_seller if _seller > 0 else _people.size(), 1)
		out.append([kind, seat_of(k)])
	return out


## The place of a guest on a stool: it looks to its table.
static func seat_of(k: int) -> Transform3D:
	var at: Vector2 = STOOLS[k]
	var to: Vector2 = ((TABLES[0] if k < 3 else TABLES[1]) - at).normalized()
	return Transform3D(Basis(Vector3(to.y, 0.0, -to.x), Vector3.UP, Vector3(to.x, 0.0, to.y)), Vector3(at.x, 0.0, at.y))


func _load_people() -> void:
	var scene := (load(PEOPLE) as PackedScene).instantiate()
	for child in scene.get_children():
		var from := child as MeshInstance3D
		if from == null:
			continue
		if String(from.name).begins_with("seller"):
			_seller = _people.size()
		var mesh := from.mesh
		mesh.surface_set_material(0, WideModel._driver_material(false))
		var node := MultiMeshInstance3D.new()
		node.name = from.name
		node.multimesh = MultiMesh.new()
		node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		node.multimesh.mesh = mesh
		node.multimesh.instance_count = 16
		node.multimesh.visible_instance_count = 0
		node.multimesh.custom_aabb = AABB(Vector3(-20000, -200, -20000), Vector3(40000, 800, 40000))
		node.visible = false
		add_child(node)
		_people.append(node)
	scene.free()


# --- The meshes ---------------------------------------------------------------

static func _paint() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.resource_name = "quan_coc"
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.roughness = 0.6
	return _material


func _mesh_of(look: int, level: int) -> ArrayMesh:
	var key := Vector2i(look, level)
	if not _meshes.has(key):
		_meshes[key] = build(look, level)
	return _meshes[key]


func build(look: int, level: int) -> ArrayMesh:
	var colors: Array = COLORS[look]
	var numbers := RandomNumberGenerator.new()
	numbers.seed = 2019 + look
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var near := level == 0
	var stool := Color(colors[2])
	# The umbrella, and its foot of concrete.
	var u := Vector3(UMBRELLA.x, 0.0, UMBRELLA.y)
	var sides := 10 if near else 6
	_lathe(u + Vector3.UP * 2.2, [[1.5, 0.0], [0.8, 0.27], [0.0, 0.42]], Color(colors[0]), sides, Color(colors[1]))
	_lathe(u + Vector3.UP * 2.08, [[1.5, 0.0], [1.5, 0.12]], Color(colors[0]).darkened(0.12), sides, Color(colors[1]).darkened(0.12))
	_tube(u, u + Vector3.UP * 2.6, 0.022, Color("#B9BCBC"), 4 if near else 3)
	_box(u + Vector3(0.0, 0.05, 0.0), Vector3(0.4, 0.1, 0.4), Color("#7E7B73"))
	# The counter.
	var c := Vector3(COUNTER.x, 0.0, COUNTER.y)
	_box(c + Vector3(0.0, 0.37, 0.0), Vector3(1.05, 0.74, 0.46), Color(colors[3]))
	_box(c + Vector3(0.0, 0.755, 0.0), Vector3(1.14, 0.03, 0.54), Color("#9A8468"))
	_box(c + Vector3(-0.28, 0.93, -0.02), Vector3(0.46, 0.32, 0.34), Color("#93A5A8"))
	_box(Vector3(0.62, 0.22, -1.0), Vector3(0.52, 0.44, 0.36), Color("#C8662A") if look == 1 else Color("#2E6DA8"))
	_box(Vector3(0.62, 0.46, -1.0), Vector3(0.56, 0.05, 0.4), Color("#E6E6E0"))
	for k in TABLES.size():
		_table(Vector3(TABLES[k].x, 0.0, TABLES[k].y), 0.5, 0.42, Color("#A9AEB2") if k == 0 else Color("#8D2A22"), near)
	for k in STOOLS.size():
		var color := stool if numbers.randf() < 0.65 else Color([colors[2], "#B3261E", "#1F5FA8"][numbers.randi() % 3])
		_stool(Vector3(STOOLS[k].x, 0.0, STOOLS[k].y), color.lerp(Color("#C9BFAE"), numbers.randf_range(0.0, 0.15)), numbers.randf_range(-0.5, 0.5), near)
	if near:
		_details(c, stool, numbers)
	var mesh := _st.commit()
	_st = null
	return mesh


func _details(c: Vector3, stool: Color, numbers: RandomNumberGenerator) -> void:
	# The packs in the glass cabinet, the jar of iced tea, and the thermos.
	for k in 2:
		for j in 4:
			_box(c + Vector3(-0.45 + 0.11 * j, 0.86 + 0.14 * k, 0.152), Vector3(0.085, 0.11, 0.01),
					Color(["#C9302C", "#E9E4D4", "#2B5C9E", "#D9A12B"][numbers.randi() % 4]))
	_lathe(c + Vector3(0.12, 0.77, 0.03), [[0.0, 0.0], [0.085, 0.0], [0.09, 0.2], [0.05, 0.27], [0.0, 0.3]], Color("#A8702E"), 8)
	_lathe(c + Vector3(0.33, 0.77, -0.05), [[0.0, 0.0], [0.07, 0.0], [0.072, 0.24], [0.04, 0.3], [0.0, 0.31]], Color("#C33A32"), 8)
	for k in 5:
		_lathe(c + Vector3(0.45 + 0.03 * (k % 2), 0.77 + 0.002, 0.18 - 0.085 * k), [[0.03, 0.0], [0.036, 0.11]], Color("#D7DEDC"), 6)
	# A stack of stools beside the counter.
	for k in 4:
		_box(Vector3(-1.15, 0.27 + 0.07 * k, -0.95), Vector3(0.26, 0.05, 0.26), stool.darkened(0.05 * (k % 2)))
	_box(Vector3(-1.15, 0.13, -0.95), Vector3(0.27, 0.24, 0.27), stool.darkened(0.2))
	# The glasses on the tables: iced tea, milk coffee with ice, and a phin.
	var a := Vector3(TABLES[0].x, 0.433, TABLES[0].y)
	var b := Vector3(TABLES[1].x, 0.433, TABLES[1].y)
	for row: Array in [[a + Vector3(-0.13, 0.0, 0.06), "#B9803A"], [a + Vector3(0.1, 0.0, 0.12), "#5A3216"], [a + Vector3(0.12, 0.0, -0.1), "#B9803A"],
			[b + Vector3(-0.08, 0.0, 0.1), "#C58F45"], [b + Vector3(0.12, 0.0, -0.05), "#5A3216"]]:
		_lathe(row[0], [[0.028, 0.0], [0.034, 0.1], [0.0, 0.1]], Color(row[1]), 7)
		_lathe(row[0] + Vector3.UP * 0.1, [[0.034, 0.0], [0.036, 0.035]], Color("#DDE4E2"), 7)
	_lathe(a + Vector3(0.1, 0.135, 0.12), [[0.044, 0.0], [0.03, 0.008], [0.033, 0.06], [0.0, 0.068]], Color("#C6CACC"), 7)


func _tri(a: Vector3, b: Vector3, c: Vector3, n: Array, color: Color) -> void:
	var points := [a, b, c]
	for k in 3:
		_st.set_normal(n[k])
		_st.set_color(color)
		_st.add_vertex(points[k])


func _box(m: Vector3, s: Vector3, color: Color, turned := Basis.IDENTITY) -> void:
	var h := s * 0.5
	for f: Array in [[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.FORWARD, Vector3.UP],
			[Vector3.BACK, Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]:
		var o: Vector3 = f[0] * h
		var u: Vector3 = f[1] * h
		var v: Vector3 = f[2] * h
		var n := turned * (f[0] as Vector3)
		var p := [m + turned * (o - u - v), m + turned * (o - u + v), m + turned * (o + u + v), m + turned * (o + u - v)]
		_tri(p[0], p[1], p[2], [n, n, n], color)
		_tri(p[0], p[2], p[3], [n, n, n], color)


## A body of rotation. profile: [[radius, height], ...]
func _lathe(m: Vector3, profile: Array, color: Color, sides: int, second := Color(0, 0, 0, 0)) -> void:
	for i in profile.size() - 1:
		var r0: float = profile[i][0]
		var y0: float = profile[i][1]
		var r1: float = profile[i + 1][0]
		var y1: float = profile[i + 1][1]
		var slope := Vector2(y1 - y0, r0 - r1).normalized()
		for k in sides:
			var da := Vector3(cos(TAU * k / sides), 0.0, sin(TAU * k / sides))
			var db := Vector3(cos(TAU * (k + 1) / sides), 0.0, sin(TAU * (k + 1) / sides))
			var na := (da * slope.x + Vector3.UP * slope.y).normalized()
			var nb := (db * slope.x + Vector3.UP * slope.y).normalized()
			var its := second if second.a > 0.0 and k % 2 == 1 else color
			var p := [m + da * r0 + Vector3.UP * y0, m + da * r1 + Vector3.UP * y1, m + db * r1 + Vector3.UP * y1, m + db * r0 + Vector3.UP * y0]
			if r1 > 0.0:
				_tri(p[0], p[1], p[2], [na, na, nb], its)
			if r0 > 0.0:
				_tri(p[0], p[2], p[3], [na, nb, nb], its)


func _tube(a: Vector3, b: Vector3, r: float, color: Color, sides: int) -> void:
	var dir := (b - a).normalized()
	var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := dir.cross(u)
	for k in sides:
		var p := u * cos(TAU * k / sides) + v * sin(TAU * k / sides)
		var q := u * cos(TAU * (k + 1) / sides) + v * sin(TAU * (k + 1) / sides)
		_tri(a + p * r, b + p * r, b + q * r, [p, p, q], color)
		_tri(a + p * r, b + q * r, a + q * r, [p, q, q], color)


## The low plastic stool (ghế nhựa lùn), 28 cm high.
func _stool(at: Vector3, color: Color, turn: float, near: bool) -> void:
	var r := Basis(Vector3.UP, turn)
	if not near:
		_box(at + Vector3(0.0, 0.2, 0.0), Vector3(0.27, 0.16, 0.27), color, r)
		return
	_box(at + Vector3(0.0, 0.255, 0.0), Vector3(0.26, 0.05, 0.26), color, r)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_tube(at + r * Vector3(0.105 * x, 0.24, 0.105 * z), at + r * Vector3(0.15 * x, 0.0, 0.15 * z), 0.024, color.darkened(0.14), 3)


func _table(at: Vector3, side: float, high: float, color: Color, near: bool) -> void:
	_box(at + Vector3(0.0, high - 0.01, 0.0), Vector3(side, 0.04, side), color)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			if near:
				_tube(at + Vector3(x, 0.0, z) * (side * 0.36) + Vector3.UP * high, at + Vector3(x, 0.0, z) * (side * 0.45), 0.013, Color("#7C8082"), 3)
	if not near:
		_box(at + Vector3(0.0, high * 0.5, 0.0), Vector3(0.05, high, 0.05), Color("#7C8082"))


func _body_of(i: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "StallBody%d" % i
	body.transform = place_of(i)
	for row: Array in [[Vector3(COUNTER.x, 0.5, COUNTER.y), Vector3(1.14, 1.0, 0.54)], [Vector3(0.62, 0.24, -1.0), Vector3(0.56, 0.48, 0.4)],
			[Vector3(UMBRELLA.x, 1.2, UMBRELLA.y), Vector3(0.12, 2.4, 0.12)], [Vector3(TABLES[0].x, 0.21, TABLES[0].y), Vector3(0.5, 0.42, 0.5)],
			[Vector3(TABLES[1].x, 0.21, TABLES[1].y), Vector3(0.5, 0.42, 0.5)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = row[1]
		shape.shape = box
		shape.position = row[0]
		body.add_child(shape)
	add_child(body)
	return body
