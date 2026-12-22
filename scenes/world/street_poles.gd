class_name StreetPoles
extends Node3D
## The electric poles, the wires, and the street lamps of the streets of the
## old center (data/geo/build/street_poles.json, tools/city/poles.py), with
## the houses of the data (DataLots, not with --look=old).
##
## A power pole is a round concrete pole with a cross arm. Its wires go to
## the next pole of the street: a few thin power wires at the cross arm, and a
## bundle of thick black cables (the phone and the TV lines) lower down, with
## more sag. Some wires go across the street to the front of a house, and
## each pole has wires to the houses near it. A steel lamp has one arm over
## the road. The game takes the ground height of each pole. All the parts of a
## tile (TILE m) are two meshes: the poles and the lamps (vertex colors), and
## the wires. The wires show to WIRE_RANGE, the poles to POLE_RANGE. The
## poles have no collision: they stand at the edge of the road, out of the way.

const FILE := "street_poles.json"
const TILE := 128.0
const WIRE_RANGE := 160.0
const POLE_RANGE := 320.0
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
const BOX_COLOR := Color("#8E9599")
const WIRE_COLOR := Color("#161616")

## The number of the poles by source ("photo", "estimated") and by kind.
var counts: Dictionary = {}
var _world: VungTau
## tile -> {"solid": Parts, "wire": Parts}
var _tiles: Dictionary = {}
## True when the meshes of the tiles are in the tree.
var _shown := false


## The triangles of one mesh.
class Parts:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	## For the wires: the half width toward the side of each vertex (3 numbers
	## for each vertex, CUSTOM0 of the wire shader).
	var offsets := PackedFloat32Array()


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
	for street: Dictionary in parsed.get("streets", []):
		_add_street(street)
	RenderingServer.frame_post_draw.connect(_after_first_draw, CONNECT_ONE_SHOT)
	return true


## Report 0032, D-0032-02 (CI run of 2eec53dc): the poles and the wires show
## after the first frame. The wire shader is not in the look of today. With
## no cache of the driver, the pipelines of the look of the data made the
## first frame 41 % later in CI.
func _after_first_draw() -> void:
	_show.call_deferred()


func _show() -> void:
	if not _shown and is_inside_tree():
		_commit()
		_shown = true


## The end of the wires on a quality preset (m).
static func wire_range(preset: String) -> float:
	return LOW_WIRE_RANGE if preset == "low" else WIRE_RANGE


## WorldModel.set_ranges() calls this on the nodes of WorldRow.GROUP: the
## quality preset changed.
func apply_ranges() -> void:
	for node: Node in find_children("Wires_*", "MeshInstance3D", false, false):
		(node as MeshInstance3D).visibility_range_end = wire_range(WorldModel.preset)


## 1 until the poles and the wires show (after the first frame), else 0.
func pending() -> int:
	return 0 if _shown else 1


func _add_street(street: Dictionary) -> void:
	var poles: Array = []
	for p: Array in street.get("poles", []):
		var base := Vector3(float(p[0]), 0.0, float(p[1]))
		base.y = _world.ground_height(base.x, base.z)
		var yaw := deg_to_rad(float(p[3]))
		var along := Vector3(sin(yaw), 0.0, cos(yaw))
		# The normal to the side of the pole (as tools/city/poles.py): out of the road.
		var out := Vector3(along.z, 0.0, -along.x) * float(p[4])
		var kind := str(p[2])
		var pole := {"base": base, "along": along, "out": out, "kind": kind}
		poles.append(pole)
		counts[str(p[5])] = int(counts.get(str(p[5]), 0)) + 1
		counts[kind] = int(counts.get(kind, 0)) + 1
		var seed := hash("%s/%d" % [street.id, poles.size()])
		if kind == "lamp":
			_add_lamp(base, out, seed)
		else:
			_add_power_pole(base, along, out, kind == "power_lamp", seed)
	for wire: Array in street.get("wires", []):
		var a: Dictionary = poles[int(wire[0])]
		var b: Dictionary = poles[int(wire[1])]
		_add_span(a, b, int(wire[2]), hash("%s/w%d" % [street.id, int(wire[0])]))
	for across: Array in street.get("across", []):
		var a: Dictionary = poles[int(across[0])]
		_add_drop(a, Vector2(float(across[1]), float(across[2])), 2, 1.1)
	for drop: Array in street.get("drops", []):
		var a: Dictionary = poles[int(drop[0])]
		_add_drop(a, Vector2(float(drop[1]), float(drop[2])), 1, 0.5)


# --- The poles and the lamps ----------------------------------------------------

func _add_power_pole(base: Vector3, along: Vector3, out: Vector3, lamp: bool, seed: int) -> void:
	var tile := _tile(base)
	_cylinder(tile, base, base + Vector3.UP * POLE_HEIGHT, POLE_BASE, POLE_TOP, 8, CONCRETE)
	# The cross arm, at a right angle to the street.
	var arm := base + Vector3.UP * ARM_HEIGHT
	_box(tile, arm, out * ARM_LENGTH * 0.5, Vector3.UP * 0.05, along * 0.05, ARM_COLOR)
	# The rack of the bundle of cables, and on some poles a box of the phone lines.
	_box(tile, base + Vector3.UP * BUNDLE_HEIGHT, out * 0.35, Vector3.UP * 0.04, along * 0.04, ARM_COLOR)
	if seed % 3 == 0:
		var box := base + Vector3.UP * 3.2 - out * 0.22
		_box(tile, box, out * 0.08, Vector3.UP * 0.25, along * 0.18, BOX_COLOR)
	if lamp:
		_lamp_arm(tile, base + Vector3.UP * POLE_LAMP_HEIGHT - out * POLE_BASE * 0.6, -out, 1.4)


func _add_lamp(base: Vector3, out: Vector3, _seed: int) -> void:
	var tile := _tile(base)
	_cylinder(tile, base, base + Vector3.UP * LAMP_HEIGHT, 0.1, 0.055, 8, STEEL)
	_cylinder(tile, base, base + Vector3.UP * 0.5, 0.16, 0.14, 8, STEEL)
	_lamp_arm(tile, base + Vector3.UP * (LAMP_HEIGHT - 0.3), -out, LAMP_ARM)


## An arm that goes up and over the road from the point, with the lamp at its end.
func _lamp_arm(tile: Vector2i, from: Vector3, toward: Vector3, length: float) -> void:
	var points: Array[Vector3] = []
	for k in 5:
		var t := float(k) / 4.0
		points.append(from + toward * (length * t) + Vector3.UP * (0.55 * sin(t * PI * 0.5)))
	for k in 4:
		_cylinder(tile, points[k], points[k + 1], 0.04, 0.035, 5, STEEL)
	var head := points[4] + toward * 0.25 - Vector3.UP * 0.02
	var side := toward.cross(Vector3.UP).normalized()
	_box(tile, head, toward * 0.32, Vector3.UP * 0.06, side * 0.13, LAMP_COLOR)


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


## The end of the wires at the front of a house (game x, z): HOUSE_WIRE_HEIGHT
## over the ground there.
func drop_end(front: Vector2) -> Vector3:
	var to := Vector3(front.x, 0.0, front.y)
	to.y = _world.ground_height(to.x, to.z) + HOUSE_WIRE_HEIGHT
	return to


## Wires from a pole to the front of a house (game x, z) at HOUSE_WIRE_HEIGHT.
func _add_drop(a: Dictionary, front: Vector2, count: int, sag: float) -> void:
	var pa: Vector3 = a.base
	var to := drop_end(front)
	for k in count:
		var from := pa + Vector3.UP * (BUNDLE_HEIGHT - 0.1 - 0.15 * float(k))
		_wire(from, to + Vector3.UP * (0.25 * float(k)), sag + 0.2 * float(k), WIRE_WIDTH)


## One wire from a to b with a sag in the middle (m): a parabola of
## WIRE_STEPS parts, each part two thin quads across each other (a wire looks
## the same from the side and from below).
func _wire(a: Vector3, b: Vector3, sag: float, width: float) -> void:
	var tile := _tile(a.lerp(b, 0.5))
	var arrays: Parts = _tiles[tile].wire
	var flat := b - a
	flat.y = 0.0
	var side := Vector3.UP.cross(flat).normalized() if flat.length() > 0.01 else Vector3.RIGHT
	var points: Array[Vector3] = []
	for k in WIRE_STEPS + 1:
		var t := float(k) / float(WIRE_STEPS)
		points.append(a.lerp(b, t) - Vector3.UP * (sag * 4.0 * t * (1.0 - t)))
	for k in WIRE_STEPS:
		var p0 := points[k]
		var p1 := points[k + 1]
		var dir := (p1 - p0).normalized()
		var up := side.cross(dir).normalized()
		for across: Vector3 in [side * width * 0.5, up * width * 0.5]:
			_wire_quad(arrays, p0, p1, across)


## Two triangles of a wire from p0 to p1. The vertices are on the center line
## and the shader moves them by their offset (one pixel at least).
func _wire_quad(arrays: Parts, p0: Vector3, p1: Vector3, across: Vector3) -> void:
	for corner: Array in [[p0, -1.0], [p0, 1.0], [p1, 1.0], [p0, -1.0], [p1, 1.0], [p1, -1.0]]:
		arrays.vertices.append(corner[0])
		var offset: Vector3 = across * float(corner[1])
		arrays.offsets.append_array([offset.x, offset.y, offset.z])


# --- The meshes -----------------------------------------------------------------

func _tile(p: Vector3) -> Vector2i:
	var key := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if not _tiles.has(key):
		_tiles[key] = {
			"solid": Parts.new(),
			"wire": Parts.new(),
		}
	return key


## A tapered tube from a to b with the radii, of the sides.
func _cylinder(tile: Vector2i, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, color: Color) -> void:
	var arrays: Parts = _tiles[tile].solid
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
func _box(tile: Vector2i, center: Vector3, x: Vector3, y: Vector3, z: Vector3, color: Color) -> void:
	var arrays: Parts = _tiles[tile].solid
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


## Two triangles. The material draws both faces: the order does not matter.
func _quad(arrays: Parts, q: Array, n: Vector3, color: Color) -> void:
	_triangle(arrays, q[0], q[1], q[2], n, color)
	_triangle(arrays, q[0], q[2], q[3], n, color)


func _triangle(arrays: Parts, a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	arrays.vertices.append(a)
	arrays.vertices.append(b)
	arrays.vertices.append(c)
	for k in 3:
		arrays.normals.append(n)
		arrays.colors.append(color)


func _commit() -> void:
	var solid := StandardMaterial3D.new()
	solid.vertex_color_use_as_albedo = true
	solid.vertex_color_is_srgb = true
	solid.roughness = 0.85
	solid.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wire := ShaderMaterial.new()
	wire.shader = load("res://shaders/street_wire.gdshader")
	wire.set_shader_parameter("color", WIRE_COLOR)
	for key: Vector2i in _tiles:
		var origin := Vector3((key.x + 0.5) * TILE, 0.0, (key.y + 0.5) * TILE)
		for form: String in ["solid", "wire"]:
			var arrays: Parts = _tiles[key][form]
			var vertices := arrays.vertices
			if vertices.is_empty():
				continue
			for i in vertices.size():
				vertices[i] -= origin
			var mesh_arrays := []
			mesh_arrays.resize(Mesh.ARRAY_MAX)
			mesh_arrays[Mesh.ARRAY_VERTEX] = vertices
			var flags := 0
			if form == "solid":
				mesh_arrays[Mesh.ARRAY_NORMAL] = arrays.normals
				mesh_arrays[Mesh.ARRAY_COLOR] = arrays.colors
			else:
				mesh_arrays[Mesh.ARRAY_CUSTOM0] = arrays.offsets
				flags = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays, [], {}, flags)
			var node := MeshInstance3D.new()
			node.name = "%s_%d_%d" % ["Poles" if form == "solid" else "Wires", key.x, key.y]
			node.mesh = mesh
			node.material_override = solid if form == "solid" else wire
			node.position = origin
			node.visibility_range_end = POLE_RANGE if form == "solid" else wire_range(WorldModel.preset)
			node.visibility_range_end_margin = 10.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if form == "solid" \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
	_tiles = {}
