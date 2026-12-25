class_name StreetPoles
extends Node3D
## The electric poles, the wires, and the street lamps of the named streets
## (data/geo/build/street_poles.json, tools/city/poles.py), with the houses of the
## data (DataLots, not with --look=old).
##
## A power pole is a round concrete pole with a cross arm. Its wires go to
## the next pole of the street: a few thin power wires at the cross arm, and a
## bundle of thick black cables (the phone and the TV lines) lower down, with
## more sag. Some wires go across the street to the front of a house, and
## each pole has wires to the houses near it. A steel lamp has one arm over
## the road. All the parts of a tile (TILE m) are two meshes: the poles and the
## lamps (vertex colors), and the wires. The wires show to WIRE_RANGE, the poles to
## POLE_RANGE. The poles have no collision: they stand at the edge of the road, out
## of the way.
##
## Plan 0036, step 4 (R13): the file has about 13 000 poles. A tile gets its meshes
## when the camera is less than POLE_RANGE + NEAR_M from it, in steps of step_ms() in
## a frame, the nearest tile first. It loses them KEEP_M farther.

const FILE := "street_poles.json"
const TILE := 128.0
const WIRE_RANGE := 160.0
const POLE_RANGE := 320.0
## The time for the poles and the wires in a frame (ms), after the start.
const STEP_MS := 1.5
const NEAR_M := 20.0
const KEEP_M := 120.0
## The start waits for the tiles this near to the camera (m).
const START_M := 160.0
## The kinds and the flags of a pole, and the numbers of a row of each column
## (tools/city/poles.py, packed()).
const KINDS := ["power", "power_lamp", "lamp"]
const LEFT := 4
const PHOTO := 8
const POLE_ROW := 4
const WIRE_ROW := 3
const END_ROW := 5
## The poles go this far into the ground (m): the ground at a curb can be lower on one side.
const FOOT := 0.4
## Report 0035, D-0035-05: the end of the wires on Low (m), for the budget of Low (PT-69).
const LOW_WIRE_RANGE := 110.0
## The concrete pole: its height, its radius at the base and at the top (m).
const POLE_HEIGHT := 9.5
const POLE_BASE := 0.17
const POLE_TOP := 0.1
## The cross arm of the power wires: its height, its length (m).
const ARM_HEIGHT := 9.0
const ARM_LENGTH := 1.6
## The heights of the bundle of black cables on the pole (m).
const BUNDLE_HEIGHT := 6.6
## The steel lamp: the height of the pole, the length of its arm (m).
const LAMP_HEIGHT := 9.0
const LAMP_ARM := 1.8
## The height of the lamp on the arm of a power pole (m).
const POLE_LAMP_HEIGHT := 7.4
## The wires to the houses end on the front at this height (m).
const HOUSE_WIRE_HEIGHT := 4.6
## The width of a wire and of a cable of the bundle (m): wider than the real
## wires, so that they do not break into dots at a distance.
const WIRE_WIDTH := 0.03
const CABLE_WIDTH := 0.05
## The points of each wire between two poles.
const WIRE_STEPS := 10
const CONCRETE := Color("#8E897F")
const ARM_COLOR := Color("#5B5A57")
const STEEL := Color("#8D9297")
const LAMP_COLOR := Color("#E4E6E2")
## Plan 0037, R3: the light of a lamp on the road at night. Half of its length and
## of its width for each meter of the height of the lamp, its height over the road
## (the sidewalk is 0.15 m higher), and its range (m).
const POOL_LENGTH := 1.5
const POOL_WIDTH := 0.85
const POOL_LIFT := 0.19
const POOL_RANGE := 150.0
const BOX_COLOR := Color("#8E9599")
const WIRE_COLOR := Color("#161616")

## The count of the poles of the file.
var count := 0
var _world: VungTau
var _poles := PackedFloat32Array()
var _flags := PackedByteArray()
var _wires := PackedInt32Array()
var _ends := PackedFloat32Array()
## tile -> [the first pole, the poles, the first wire, the wires, the first end, the ends]
var _tiles: Dictionary = {}
## tile -> its meshes (Array of MeshInstance3D), for the tiles near the camera.
var _built: Dictionary = {}
## The tile that builds now: {"key", "at" (the next step), "solid": Parts, "wire": Parts}, or empty.
var _job: Dictionary = {}
## The tiles that must build, the nearest last.
var _todo: Array[Vector2i] = []
var _eye := Vector2.INF
## The longest time for the poles in a frame after the start (µs).
var slowest_us := 0
## The forms of the poles and the lamps at the origin (_form()), by their name.
var _forms: Dictionary = {}
## The points of a wire (_make_wire_form()): t, 4 t (1 - t), 0; and the parts of
## the offset of each point.
var _wire_points := PackedVector3Array()
var _wire_offsets := PackedVector3Array()
var _solid_material: StandardMaterial3D
var _wire_material: ShaderMaterial
var _light_material: ShaderMaterial
## True when the lamps are on (update_time()).
var _lamps_on := false
## True when the tiles near the start are in the tree.
var _shown := false


## The triangles of one mesh.
class Parts:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	## For the wires: the half width toward the side of each vertex (3 numbers
	## for each vertex, CUSTOM0 of the wire shader).
	var offsets := PackedFloat32Array()
	## For the light of the lamps: the place in the pool, and x = 1 for the lamp.
	var uvs := PackedVector2Array()
	var uvs2 := PackedVector2Array()


func setup(w: VungTau) -> bool:
	_world = w
	add_to_group(WorldRow.GROUP)
	var path := w.data.root.path_join(FILE)
	if not GeoData.has_file(path):
		push_warning("StreetPoles: %s is not there (tools/city/poles.py makes it)." % path)
		return false
	var parsed: Variant = JSON.parse_string(GeoData.read_text(path))
	if not parsed is Dictionary:
		push_error("StreetPoles: %s cannot be read." % path)
		return false
	load_columns(parsed)
	_solid_material = StandardMaterial3D.new()
	_solid_material.vertex_color_use_as_albedo = true
	_solid_material.vertex_color_is_srgb = true
	_solid_material.roughness = 0.85
	_wire_material = ShaderMaterial.new()
	_wire_material.shader = load("res://shaders/street_wire.gdshader")
	_wire_material.set_shader_parameter("color", WIRE_COLOR)
	_light_material = light_material()
	set_process(false)
	RenderingServer.frame_post_draw.connect(_after_first_draw, CONNECT_ONE_SHOT)
	return true


## The columns of the file (tools/city/poles.py, packed()).
func load_columns(file: Dictionary) -> void:
	count = int(file.count)
	_poles = Marshalls.base64_to_raw(file.poles).to_float32_array()
	_flags = Marshalls.base64_to_raw(file.flags)
	_wires = Marshalls.base64_to_raw(file.wires).to_int32_array()
	_ends = Marshalls.base64_to_raw(file.ends).to_float32_array()
	_tiles = {}
	for key: String in file.tiles:
		var parts := key.split("_")
		_tiles[Vector2i(int(parts[0]), int(parts[1]))] = PackedInt32Array(file.tiles[key])


## Report 0032, D-0032-02 (CI run of 2eec53dc): the poles and the wires show
## after the first frame. The wire shader is not in the look of today. With
## no cache of the driver, the pipelines of the look of the data made the
## first frame 41 % later in CI.
func _after_first_draw() -> void:
	set_process.call_deferred(true)


## Report 0035, D-0035-13: the poles build after the first frame, in the time that
## the sidewalks of DataLots have too while the world builds its start, and then in
## step_ms() in a frame.
func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var since := Time.get_ticks_usec()
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	if _eye == Vector2.INF or eye.distance_to(_eye) > 8.0:
		_eye = eye
		_look_for_tiles()
	if _job.is_empty() and _todo.is_empty():
		_shown = true
		return
	var starts := _world.builds_start()
	var end := since + int(1000.0 * (_world.lots_time_ms() if starts else step_ms(delta)))
	while Time.get_ticks_usec() < end:
		if _job.is_empty():
			if _todo.is_empty():
				break
			_job = {"key": _todo.pop_back(), "at": 0, "solid": Parts.new(), "wire": Parts.new(), "light": Parts.new()}
		if _step():
			_built[_job.key] = _commit(_job.key, _job.solid, _job.wire, _job.light)
			_job = {}
	if not starts:
		slowest_us = maxi(slowest_us, Time.get_ticks_usec() - since)
	_shown = _shown or (_job.is_empty() and _todo.all(func(key: Vector2i) -> bool: return _distance(key) > START_M))


## The time of the poles in a frame after the start (ms). As in DataLots: on a slow
## computer a frame is long, and there the build takes STEP_SHARE of the frame before.
## With STEP_MS alone, a jump to another street waited 27 frames for its poles (PT-69).
static func step_ms(frame_s: float) -> float:
	return maxf(STEP_MS, frame_s * 1000.0 * DataLots.STEP_SHARE)


## The distance from the camera to a tile (m).
func _distance(key: Vector2i) -> float:
	var low := Vector2(key) * TILE
	return _eye.distance_to(_eye.clamp(low, low + Vector2(TILE, TILE)))


## The tiles that must build, and the end of the tiles far from the camera.
func _look_for_tiles() -> void:
	for key: Vector2i in _built.keys():
		if _distance(key) > POLE_RANGE + KEEP_M:
			for node: Node in _built[key]:
				node.queue_free()
			_built.erase(key)
	_todo.clear()
	var reach := POLE_RANGE + NEAR_M
	var from := Vector2i(floori((_eye.x - reach) / TILE), floori((_eye.y - reach) / TILE))
	var to := Vector2i(floori((_eye.x + reach) / TILE), floori((_eye.y + reach) / TILE))
	for tx in range(from.x, to.x + 1):
		for tz in range(from.y, to.y + 1):
			var key := Vector2i(tx, tz)
			if _tiles.has(key) and not _built.has(key) and _job.get("key") != key and _distance(key) <= reach:
				_todo.append(key)
	_todo.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _distance(a) > _distance(b))


## The end of the wires on a quality preset (m).
static func wire_range(preset: String) -> float:
	return LOW_WIRE_RANGE if preset == "low" else WIRE_RANGE


## WorldModel.set_ranges() calls this on the nodes of WorldRow.GROUP: the
## quality preset changed.
func apply_ranges() -> void:
	for node: Node in find_children("Wires_*", "MeshInstance3D", false, false):
		(node as MeshInstance3D).visibility_range_end = wire_range(WorldModel.preset)


## The light of the lamps shows only at night.
func update_time(minutes: int) -> void:
	_lamps_on = DayLight.lamps_on(minutes)
	for node: Node in find_children("Light_*", "MeshInstance3D", false, false):
		(node as MeshInstance3D).visible = _lamps_on


## 1 until the poles and the wires near the start show (after the first frame), or
## when a tile near the camera has no meshes yet, else 0.
func pending() -> int:
	if not _shown:
		return 1
	return 1 if not _job.is_empty() or not _todo.is_empty() else 0


## True when the tiles within START_M of the camera of the start have their meshes.
func is_shown() -> bool:
	return _shown


## The pole i: "base", "along" (the street), "out" (out of the road), "side", and "kind".
func pole(i: int) -> Dictionary:
	var yaw := deg_to_rad(_poles[i * POLE_ROW + 3])
	var along := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := 1.0 if _flags[i] & LEFT else -1.0
	return {"base": Vector3(_poles[i * POLE_ROW], _poles[i * POLE_ROW + 1], _poles[i * POLE_ROW + 2]), "along": along,
			# The normal to the side of the pole (as tools/city/poles.py): out of the road.
			"out": Vector3(along.z, 0.0, -along.x) * side, "side": side, "kind": KINDS[_flags[i] & 3],
			"source": "photo" if _flags[i] & PHOTO else "estimated"}


## The poles and the lamps within "radius" of a point (game x, z).
func poles_near(at: Vector2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for tx in range(floori((at.x - radius) / TILE), floori((at.x + radius) / TILE) + 1):
		for tz in range(floori((at.y - radius) / TILE), floori((at.y + radius) / TILE) + 1):
			var part: PackedInt32Array = _tiles.get(Vector2i(tx, tz), PackedInt32Array())
			for i in range(part[0], part[0] + part[1]) if not part.is_empty() else []:
				var p := Vector2(_poles[i * POLE_ROW], _poles[i * POLE_ROW + 2])
				if p.distance_to(at) <= radius:
					out.append(p)
	return out


## One pole, one span, or one wire to a house of the tile that builds. True: the tile has all its parts.
func _step() -> bool:
	var part: PackedInt32Array = _tiles[_job.key]
	var at: int = _job.at
	_job.at = at + 1
	if at < part[1]:
		var i := part[0] + at
		var p := pole(i)
		if p.kind == "lamp":
			_add_lamp(p.base, p.along, p.side)
			_add_light(p.base, p.along, -p.out, LAMP_ARM, LAMP_HEIGHT + 0.25)
		else:
			_add_power_pole(p.base, p.along, p.side, p.kind == "power_lamp", hash(i))
			if p.kind == "power_lamp":
				_add_light(p.base, p.along, -p.out, 1.4 - POLE_BASE * 0.6, POLE_LAMP_HEIGHT + 0.55)
		return false
	at -= part[1]
	if at < part[3]:
		var w := (part[2] + at) * WIRE_ROW
		_add_span(pole(_wires[w]), pole(_wires[w + 1]), _wires[w + 2], hash(w))
		return false
	at -= part[3]
	if at < part[5]:
		var e := (part[4] + at) * END_ROW
		var across := _ends[e + 4] > 0.5
		_add_drop(pole(int(_ends[e])), end_of(e / END_ROW), 2 if across else 1, 1.1 if across else 0.5)
		return false
	return true


# --- The poles and the lamps ----------------------------------------------------

## Adds a form (its points round the base at the origin, the street along z) at the
## base of a pole. "make" makes it the first time.
func _add_form(form_name: String, base: Vector3, along: Vector3, make: Callable) -> void:
	if not _forms.has(form_name):
		_forms[form_name] = Parts.new()
		make.call(_forms[form_name])
	var form: Parts = _forms[form_name]
	var arrays: Parts = _job.solid
	var turn := Basis(Vector3.UP, atan2(along.x, along.z))
	arrays.vertices.append_array(Transform3D(turn, base - _origin(_job.key)) * form.vertices)
	arrays.normals.append_array(Transform3D(turn, Vector3.ZERO) * form.normals)
	arrays.colors.append_array(form.colors)


func _add_power_pole(base: Vector3, along: Vector3, side: float, lamp: bool, seed: int) -> void:
	var box := seed % 3 == 0
	_add_form("pole %s %s %s" % [side, lamp, box], base, along, func(form: Parts) -> void:
		var out := Vector3(side, 0.0, 0.0)
		_cylinder(form, Vector3.DOWN * FOOT, Vector3.UP * POLE_HEIGHT, POLE_BASE, POLE_TOP, 8, CONCRETE)
		# The cross arm, at a right angle to the street.
		_box(form, Vector3.UP * ARM_HEIGHT, out * ARM_LENGTH * 0.5, Vector3.UP * 0.05, Vector3.BACK * 0.05, ARM_COLOR)
		# The rack of the bundle of cables, and on some poles a box of the phone lines.
		_box(form, Vector3.UP * BUNDLE_HEIGHT, out * 0.35, Vector3.UP * 0.04, Vector3.BACK * 0.04, ARM_COLOR)
		if box:
			_box(form, Vector3.UP * 3.2 - out * 0.22, out * 0.08, Vector3.UP * 0.25, Vector3.BACK * 0.18, BOX_COLOR)
		if lamp:
			_lamp_arm(form, Vector3.UP * POLE_LAMP_HEIGHT - out * POLE_BASE * 0.6, -out, 1.4))


func _add_lamp(base: Vector3, along: Vector3, side: float) -> void:
	_add_form("lamp %s" % side, base, along, func(form: Parts) -> void:
		_cylinder(form, Vector3.DOWN * FOOT, Vector3.UP * LAMP_HEIGHT, 0.1, 0.055, 8, STEEL)
		_cylinder(form, Vector3.ZERO, Vector3.UP * 0.5, 0.16, 0.14, 8, STEEL)
		_lamp_arm(form, Vector3.UP * (LAMP_HEIGHT - 0.3), Vector3(-side, 0.0, 0.0), LAMP_ARM))


## An arm that goes up and over the road from the point, with the lamp at its end.
func _lamp_arm(form: Parts, from: Vector3, toward: Vector3, length: float) -> void:
	var points: Array[Vector3] = []
	for k in 5:
		var t := float(k) / 4.0
		points.append(from + toward * (length * t) + Vector3.UP * (0.55 * sin(t * PI * 0.5)))
	for k in 4:
		_cylinder(form, points[k], points[k + 1], 0.04, 0.035, 5, STEEL)
	var head := points[4] + toward * 0.25 - Vector3.UP * 0.02
	var side := toward.cross(Vector3.UP).normalized()
	_box(form, head, toward * 0.32, Vector3.UP * 0.06, side * 0.13, LAMP_COLOR)


## The light of a lamp at "height" over the base, "reach" from the pole toward the
## road: its pool, and the face of the lamp.
func _add_light(base: Vector3, along: Vector3, toward: Vector3, reach: float, height: float) -> void:
	var light: Parts = _job.light
	var middle := base + toward * (reach + 0.25)
	add_pool(light, _world, middle, along, toward, height, _origin(_job.key))
	var head := middle + Vector3.UP * (height - 0.09) - _origin(_job.key)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		light.vertices.append(head + toward * (corner.x * 0.3) + along * (corner.y * 0.12))
		light.uvs.append(Vector2.ZERO)
		light.uvs2.append(Vector2.ONE)


## The pool of a lamp "height" over a point of the ground: 2 x 4 flat parts that follow the ground. "shape": the length
## and the width of the pool, in parts of the height.
static func add_pool(light: Parts, world: VungTau, middle: Vector3, along: Vector3, toward: Vector3, height: float, origin: Vector3,
		shape := Vector2(POOL_LENGTH, POOL_WIDTH)) -> void:
	var points: Array[Vector3] = []
	var places: Array[Vector2] = []
	for i in 5:
		for j in 3:
			var uv := Vector2(float(i) * 0.5 - 1.0, float(j) - 1.0)
			var at := middle + along * (uv.x * height * shape.x) + toward * (uv.y * height * shape.y)
			at.y = (world.ground_height(at.x, at.z) if world else middle.y) + POOL_LIFT
			points.append(at - origin)
			places.append(uv)
	for i in 4:
		for j in 2:
			var a := i * 3 + j
			for k: int in [a, a + 1, a + 4, a, a + 4, a + 3]:
				light.vertices.append(points[k])
				light.uvs.append(places[k])
				light.uvs2.append(Vector2.ZERO)


# --- The wires --------------------------------------------------------------------

## The wires from pole a to pole b: power wires at the cross arms, and a bundle of
## count cables lower down.
func _add_span(a: Dictionary, b: Dictionary, count: int, seed: int) -> void:
	var pa: Vector3 = a.base
	var pb: Vector3 = b.base
	var length := pa.distance_to(pb)
	var out_a: Vector3 = a.out
	var out_b: Vector3 = b.out
	for k in 3:
		var at := (float(k) - 1.0) * ARM_LENGTH * 0.4
		_wire(pa + Vector3.UP * (ARM_HEIGHT + 0.06) + out_a * at, pb + Vector3.UP * (ARM_HEIGHT + 0.06) + out_b * at,
				0.012 * length, WIRE_WIDTH)
	for k in count:
		var h := BUNDLE_HEIGHT - 0.12 * float(k)
		var lateral := 0.08 * float(k) - 0.12
		var sag := (0.028 + 0.012 * float((seed >> k) & 3)) * length
		_wire(pa + Vector3.UP * h + out_a * lateral, pb + Vector3.UP * h + out_b * lateral, sag, CABLE_WIDTH)


## The end i of the wires at the front of a house: HOUSE_WIRE_HEIGHT over the ground there.
func end_of(i: int) -> Vector3:
	return Vector3(_ends[i * END_ROW + 1], _ends[i * END_ROW + 2] + HOUSE_WIRE_HEIGHT, _ends[i * END_ROW + 3])


## Wires from a pole to an end at the front of a house.
func _add_drop(a: Dictionary, to: Vector3, wires: int, sag: float) -> void:
	var pa: Vector3 = a.base
	for k in wires:
		var from := pa + Vector3.UP * (BUNDLE_HEIGHT - 0.1 - 0.15 * float(k))
		_wire(from, to + Vector3.UP * (0.25 * float(k)), sag + 0.2 * float(k), WIRE_WIDTH)


## One wire from a to b with a sag in the middle (m): a parabola of
## WIRE_STEPS parts, each part two thin quads across each other (a wire looks
## the same from the side and from below). All the wires are one form with
## another transform.
func _wire(a: Vector3, b: Vector3, sag: float, width: float) -> void:
	if _wire_points.is_empty():
		_make_wire_form()
	var arrays: Parts = _job.wire
	var flat := b - a
	flat.y = 0.0
	var length := maxf(flat.length(), 0.01)
	var along := flat / length if flat.length() > 0.01 else Vector3.FORWARD
	arrays.vertices.append_array(Transform3D(Basis(b - a, Vector3.DOWN * sag, Vector3.ZERO), a - _origin(_job.key)) * _wire_points)
	# The second quad is at a right angle to the wire: it goes along with the slope.
	var slope := (b.y - a.y) / length
	var half := width * 0.5 / sqrt(1.0 + slope * slope)
	var offsets := Transform3D(Basis(Vector3.UP.cross(along) * width * 0.5, (along * slope - Vector3.UP) * half,
			along * (-4.0 * sag / length * half)), Vector3.ZERO) * _wire_offsets
	arrays.offsets.append_array(offsets.to_byte_array().to_float32_array())


## The points of a wire: (t, 4 t (1 - t), 0) with t from 0 to 1 along it. The
## shader moves each point from the center line by its offset (one pixel at
## least): (the side, 0, 0) in the first quad of a part, and (0, the side, the side
## x (1 - 2 t)) in the second one.
func _make_wire_form() -> void:
	for k in WIRE_STEPS:
		var t0 := float(k) / float(WIRE_STEPS)
		var t1 := float(k + 1) / float(WIRE_STEPS)
		for across: Vector3 in [Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 1.0 - t0 - t1)]:
			for corner: Array in [[t0, -1.0], [t0, 1.0], [t1, 1.0], [t0, -1.0], [t1, 1.0], [t1, -1.0]]:
				var t: float = corner[0]
				_wire_points.append(Vector3(t, 4.0 * t * (1.0 - t), 0.0))
				_wire_offsets.append(across * float(corner[1]))


# --- The meshes -----------------------------------------------------------------

## The middle of a tile: the place of its meshes.
static func _origin(key: Vector2i) -> Vector3:
	return Vector3((key.x + 0.5) * TILE, 0.0, (key.y + 0.5) * TILE)


## A tapered tube from a to b with the radii, of the sides.
func _cylinder(arrays: Parts, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, color: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.FORWARD if absf(axis.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	for k in sides:
		var a0 := TAU * float(k) / float(sides)
		var a1 := TAU * float(k + 1) / float(sides)
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		var n := (d0 + d1).normalized()
		_quad(arrays, [a + d0 * ra, a + d1 * ra, b + d1 * rb, b + d0 * rb], n, color)
	# The top.
	for k in sides:
		var a0 := TAU * float(k) / float(sides)
		var a1 := TAU * float(k + 1) / float(sides)
		_triangle(arrays, b, b + (u * cos(a1) + v * sin(a1)) * rb, b + (u * cos(a0) + v * sin(a0)) * rb, axis, color)


## A box with the center and the half axes.
func _box(arrays: Parts, center: Vector3, x: Vector3, y: Vector3, z: Vector3, color: Color) -> void:
	for axis: Array in [[x, y, z], [y, z, x], [z, x, y]]:
		var n: Vector3 = axis[0]
		var e1: Vector3 = axis[1]
		var e2: Vector3 = axis[2]
		for s: float in [1.0, -1.0]:
			var c := center + n * s
			var quad := [c - e1 - e2, c + e1 - e2, c + e1 + e2, c - e1 + e2]
			if s < 0.0:
				quad.reverse()
			_quad(arrays, quad, n.normalized() * s, color)


## Two triangles, each with its front to the normal.
func _quad(arrays: Parts, q: Array, n: Vector3, color: Color) -> void:
	_triangle(arrays, q[0], q[1], q[2], n, color)
	_triangle(arrays, q[0], q[2], q[3], n, color)


func _triangle(arrays: Parts, a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	# Godot uses clockwise front faces.
	var clockwise := (b - a).cross(c - a).dot(n) < 0.0
	arrays.vertices.append(a)
	arrays.vertices.append(b if clockwise else c)
	arrays.vertices.append(c if clockwise else b)
	for k in 3:
		arrays.normals.append(n)
		arrays.colors.append(color)


## The meshes of a tile, in the tree: the poles, the wires, and the light of the lamps.
func _commit(key: Vector2i, solid: Parts, wire: Parts, light: Parts) -> Array:
	var nodes := []
	for arrays: Parts in [solid, wire]:
		if arrays.vertices.is_empty():
			continue
		var is_solid := arrays == solid
		var mesh_arrays := []
		mesh_arrays.resize(Mesh.ARRAY_MAX)
		mesh_arrays[Mesh.ARRAY_VERTEX] = arrays.vertices
		var flags := 0
		if is_solid:
			mesh_arrays[Mesh.ARRAY_NORMAL] = arrays.normals
			mesh_arrays[Mesh.ARRAY_COLOR] = arrays.colors
		else:
			mesh_arrays[Mesh.ARRAY_CUSTOM0] = arrays.offsets
			flags = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays, [], {}, flags)
		var node := MeshInstance3D.new()
		node.name = "%s_%d_%d" % ["Poles" if is_solid else "Wires", key.x, key.y]
		node.mesh = mesh
		node.material_override = _solid_material if is_solid else _wire_material
		node.position = _origin(key)
		node.visibility_range_end = POLE_RANGE if is_solid else wire_range(WorldModel.preset)
		node.visibility_range_end_margin = 10.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_solid \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		nodes.append(node)
	if not light.vertices.is_empty():
		nodes.append(_commit_light(key, light))
	return nodes


## The material of the light of the lamps (shaders/lamp_light.gdshader).
static func light_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/lamp_light.gdshader")
	material.set_shader_parameter("far_m", POOL_RANGE)
	return material


static func light_mesh(light: Parts) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = light.vertices
	arrays[Mesh.ARRAY_TEX_UV] = light.uvs
	arrays[Mesh.ARRAY_TEX_UV2] = light.uvs2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _commit_light(key: Vector2i, light: Parts) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Light_%d_%d" % [key.x, key.y]
	node.mesh = light_mesh(light)
	node.material_override = _light_material
	node.position = _origin(key)
	node.visible = _lamps_on
	node.visibility_range_end = POOL_RANGE + TILE
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
