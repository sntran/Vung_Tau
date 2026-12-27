class_name TownParts
extends RefCounted
## Plan 0036, step 1 (R3): the shared parts of the houses of the town. A house is
## one ground floor, one part for each upper floor, and one roof (D2). Each part
## is one small mesh with one material (town_part.gdshader), and TownFronts puts
## it in front of the wall of each lot near the camera with a MultiMesh.
##
## A part is made for a lot of LOT_W m and a floor of FLOOR_H m. The mesh has x from
## -0.5 to 0.5 and y from 0 to 1, and the instance gives the width of the lot and
## the height of the floor. z is in meters: 0 is the wall of the box of the
## town, and the front wall of the part stands FRONT m in front of it, so that the
## windows and the doors are behind the front wall, as in the house kit (plan 0004).
##
## CUSTOM0 of a vertex is a tint, and its alpha is the look (Look) of the
## surface: the shader has the paint, the shutters, the windows, the bars, the open
## shops, and the signs. UV is the place on the surface from 0 to 1. The tint is not in
## COLOR: when a MultiMesh has custom data and no colors, the Compatibility renderer
## (the web) multiplies COLOR by a color that is not white.

const LOT_W := 4.8
const FLOOR_H := 3.4
const FRONT := 0.2
const PANE := 0.85
## The format of CUSTOM0 in the meshes.
const LOOKS := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

## The names in the order of the choices of the tool (tools/geo/geodata/fronts.py).
const GROUNDS: Array[String] = ["shop", "glass", "cafe", "eatery", "shutter", "gate", "door", "lobby", "workshop", "veranda",
		"arcade", "roller", "porch", "wall"]
const UPPERS: Array[String] = ["louver", "window", "bars", "steel", "loggia", "fins", "glass", "rooms", "strip", "villa",
		"sheet", "corner"]
const ROOFS: Array[String] = ["parapet", "rail", "tank", "canopy", "room", "crown", "metal", "tiles", "plain", "board"]
## The parts that a lot can have with its house: the goods of a shop, the wall
## and the gate of a villa, a vertical sign, an air conditioner, and plants.
const EXTRAS: Array[String] = ["goods_shop", "goods_cafe", "goods_eatery", "goods_workshop", "fence", "sign_v", "ac", "plants"]

## The looks of the surfaces: the numbers of the shader (LOOK_* in town_look.gdshaderinc).
enum Look { PAINT, TRIM, ACCENT, PLAIN, WINDOW, LOUVER, BARS, SHUTTER, ROOM, SIGN, SHEET, TILES, LATTICE, BALUSTER, BREEZE,
		LEAVES, DOOR, ROOF_TILES, GOODS, SIGN_V, SHEET_WALL, BAGS }
## The rooms behind an open front (the red of the tint of Look.ROOM, in 1/16).
enum Room { SHOP, GLASS, CAFE, EATERY, HOME, LOBBY, WORKSHOP, CORRIDOR }

const WHITE := Color(1, 1, 1)
const CONCRETE := Color(0.62, 0.61, 0.58)
const IRON := Color(0.16, 0.17, 0.17)
const STEEL := Color(0.72, 0.74, 0.75)
const WOOD := Color(0.36, 0.22, 0.14)
const RED := Color(0.66, 0.17, 0.13)
const BLUE := Color(0.18, 0.34, 0.56)
const GREEN := Color(0.24, 0.42, 0.16)
const CLAY := Color(0.55, 0.27, 0.18)
const SHADE := Color(0.62, 0.62, 0.62)

static var _meshes: Dictionary = {}

var _vertex := PackedVector3Array()
var _normal := PackedVector3Array()
var _color := PackedColorArray()
var _uv := PackedVector2Array()
var _index := PackedInt32Array()


## All the names, in the order of the numbers of TownFronts.
static func names() -> Array[String]:
	var out: Array[String] = []
	for name in GROUNDS:
		out.append("g_" + name)
	for name in UPPERS:
		out.append("u_" + name)
	for name in ROOFS:
		out.append("t_" + name)
	for name in EXTRAS:
		out.append("x_" + name)
	return out


## The mesh of a part ("g_shop", "u_louver", "t_tank", "x_fence").
static func mesh(name: String) -> ArrayMesh:
	if not _meshes.has(name):
		var parts := TownParts.new()
		var arrays := parts._make(name)
		var made := ArrayMesh.new()
		if not (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, LOOKS)
		_meshes[name] = made
	return _meshes[name]


## Plan 0037, R2: the awning or the balcony of a part as a thin box, for the shade of the
## sun (SunShade), in the frame of the part: [the half width, the low side, the high side,
## the depth]. A part with none makes no shade.
const SHADES := {"g_shop": [2.25, 2.22, 2.6, 0.85], "g_cafe": [2.35, 2.17, 2.62, 1.3], "g_eatery": [2.3, 2.28, 2.58, 1.0],
		"g_door": [2.0, 2.34, 2.64, 0.9], "g_glass": [2.3, 2.62, 2.7, 0.55], "u_bars": [2.3, -0.12, 0.05, 0.95],
		"u_steel": [2.3, -0.12, 0.05, 0.85], "u_villa": [1.35, -0.12, 0.05, 1.0]}


static func shade_mesh(name: String) -> ArrayMesh:
	var s: Array = SHADES[name]
	var x: float = float(s[0]) / LOT_W
	# An awning goes down to the street: its high side is at the wall.
	var awning := name.begins_with("g_") and name != "g_glass"
	var low: float = float(s[1]) / FLOOR_H
	var high: float = float(s[2]) / FLOOR_H
	var thick := 0.05 / FLOOR_H
	var out: float = FRONT + float(s[3])
	var y := [high - thick, high, low - thick, low] if awning else [low, high, low, high]
	var v := PackedVector3Array([Vector3(-x, y[0], 0.0), Vector3(x, y[0], 0.0), Vector3(x, y[2], out), Vector3(-x, y[2], out),
			Vector3(-x, y[1], 0.0), Vector3(x, y[1], 0.0), Vector3(x, y[3], out), Vector3(-x, y[3], out)])
	return SunShade.closed_mesh(v)


## The triangles of a part.
static func triangles(name: String) -> int:
	var made := mesh(name)
	return made.surface_get_array_index_len(0) / 3 if made.get_surface_count() > 0 else 0


## The two pictures of a side wall for the far walls: a small window, or holes for the air.
static func side(name: String) -> ArrayMesh:
	var parts := TownParts.new()
	parts._side(name)
	var arrays := parts._arrays(FLOOR_H)
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, LOOKS)
	return made


static func clear_cache() -> void:
	_meshes = {}


func _make(name: String) -> Array:
	call("_" + name)
	# From meters to the lot and the floor. The roofs, the fence, and the extras keep their heights.
	return _arrays(FLOOR_H if name.begins_with("g_") or name.begins_with("u_") else 1.0)


func _arrays(high: float) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis.from_scale(Vector3(1.0 / LOT_W, 1.0 / high, 1.0)), Vector3.ZERO) * _vertex
	arrays[Mesh.ARRAY_NORMAL] = _normal
	var looks := PackedByteArray()
	looks.resize(_color.size() * 4)
	for i in _color.size():
		looks.encode_u32(i * 4, _color[i].clamp().to_abgr32())
	arrays[Mesh.ARRAY_CUSTOM0] = looks
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_INDEX] = _index
	return arrays


# --- The shapes -----------------------------------------------------------------

## A quad: a (low left), b (low right), c (high right), d (high left), seen from its front.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, look: Look, tint := WHITE, low := 1.0, uv := Rect2(0, 0, 1, 1)) -> void:
	var start := _vertex.size()
	var normal := (b - a).cross(d - a).normalized()
	_vertex.append_array([a, b, c, d])
	_normal.append_array([normal, normal, normal, normal])
	var top := Color(tint.r, tint.g, tint.b, float(look) / 32.0)
	var foot := Color(tint.r * low, tint.g * low, tint.b * low, top.a)
	_color.append_array([foot, foot, top, top])
	_uv.append_array([Vector2(uv.position.x, uv.end.y), uv.end, Vector2(uv.end.x, uv.position.y), uv.position])
	_index.append_array([start, start + 2, start + 1, start, start + 3, start + 2])


## A quad on the front (it faces the street) from x0 to x1 and y0 to y1 at z.
func _face(x0: float, x1: float, y0: float, y1: float, z: float, look: Look, tint := WHITE, low := 1.0) -> void:
	_quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), look, tint, low)


## A window with panes of about PANE m: the green of the tint has the count of the panes (in 1/16).
func _window(x0: float, x1: float, y0: float, y1: float, z: float, shade := WHITE, low := 1.0) -> void:
	_face(x0, x1, y0, y1, z, Look.WINDOW, Color(shade.r, 0, 0), low)
	var panes := clampi(roundi((x1 - x0) / PANE), 1, 15)
	for i in 4:
		_color[_color.size() - 1 - i].g = panes / 16.0


## The two sides of a quad that people see from both sides (a rail, an awning).
func _both(a: Vector3, b: Vector3, c: Vector3, d: Vector3, look: Look, tint := WHITE) -> void:
	_quad(a, b, c, d, look, tint)
	_quad(b, a, d, c, look, tint * Color(0.75, 0.75, 0.75))


## A box from x0..x1, y0..y1, z0..z1. "faces": f (front), l, r (sides), t (top), b (bottom), k (back).
func _box(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, look: Look, tint := WHITE, faces := "flrt") -> void:
	if faces.contains("f"):
		_face(x0, x1, y0, y1, z1, look, tint)
	if faces.contains("k"):
		_quad(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), look, tint)
	if faces.contains("l"):
		_quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), look, tint)
	if faces.contains("r"):
		_quad(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), look, tint)
	if faces.contains("t"):
		_quad(Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), look, tint)
	if faces.contains("b"):
		_quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), look, tint * SHADE)


## The front wall of a floor from y0 to y1 with openings [x0, x1, y0, y1], the
## faces in the depth of each opening, and the two sides of the wall. "foot" is
## the depth of the wall under the ground (a slope).
func _wall(openings: Array, y0 := 0.0, y1 := FLOOR_H, look := Look.PAINT, back := 0.0) -> void:
	var half := LOT_W / 2.0
	var x := -half
	for o: Array in openings:
		if o[0] > x:
			_face(x, o[0], y0, y1, FRONT, look)
		if o[2] > y0:
			_face(o[0], o[1], y0, o[2], FRONT, look)
		if o[3] < y1:
			_face(o[0], o[1], o[3], y1, FRONT, look)
		# The depth of the opening.
		_quad(Vector3(o[0], o[2], FRONT), Vector3(o[0], o[2], back), Vector3(o[0], o[3], back), Vector3(o[0], o[3], FRONT), look, SHADE)
		_quad(Vector3(o[1], o[2], back), Vector3(o[1], o[2], FRONT), Vector3(o[1], o[3], FRONT), Vector3(o[1], o[3], back), look, SHADE)
		_quad(Vector3(o[0], o[3], back), Vector3(o[1], o[3], back), Vector3(o[1], o[3], FRONT), Vector3(o[0], o[3], FRONT), look, SHADE * SHADE)
		if o[2] > y0 + 0.02:
			_quad(Vector3(o[0], o[2], FRONT), Vector3(o[1], o[2], FRONT), Vector3(o[1], o[2], back), Vector3(o[0], o[2], back), Look.TRIM)
		x = o[1]
	if x < half:
		_face(x, half, y0, y1, FRONT, look)
	for side: float in [-1.0, 1.0]:
		var a := Vector3(side * half, y0, 0.0 if side < 0.0 else FRONT)
		var b := Vector3(side * half, y0, FRONT if side < 0.0 else 0.0)
		_quad(a, b, Vector3(b.x, y1, b.z), Vector3(a.x, y1, a.z), look, Color(0.92, 0.92, 0.92))


## The line of a floor: a band that sticks out of the front wall.
func _band(y: float, high := 0.12, out := 0.07) -> void:
	_box(-LOT_W / 2.0, LOT_W / 2.0, y, y + high, FRONT, FRONT + out, Look.TRIM, WHITE, "ftb")


## A cylinder along x ("x") or along y ("y") with a cap at the front end.
func _tank(center: Vector3, radius: float, long: float, axis: String, look: Look, tint: Color, segments := 10) -> void:
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var p0 := Vector2(cos(a0), sin(a0)) * radius
		var p1 := Vector2(cos(a1), sin(a1)) * radius
		if axis == "x":
			_quad(center + Vector3(-long / 2.0, p1.y, p1.x), center + Vector3(-long / 2.0, p0.y, p0.x),
					center + Vector3(long / 2.0, p0.y, p0.x), center + Vector3(long / 2.0, p1.y, p1.x), look, tint)
		else:
			_quad(center + Vector3(p1.x, -long / 2.0, p1.y), center + Vector3(p0.x, -long / 2.0, p0.y),
					center + Vector3(p0.x, long / 2.0, p0.y), center + Vector3(p1.x, long / 2.0, p1.y), look, tint)


# --- The ground floors -------------------------------------------------------------

## The foot of a ground floor: the front wall goes down under the ground (a slope).
const FOOT := -0.9
## The sign over an open front: the same place on each ground floor, so that the
## far wall can show the sign too (SIGN_* in town_look.gdshaderinc).
const SIGN := Rect2(-2.2, 2.74, 4.4, 0.52)


func _sign(z := FRONT + 0.1) -> void:
	_face(SIGN.position.x, SIGN.end.x, SIGN.position.y, SIGN.end.y, z, Look.SIGN)
	# The edge of the board: the shader hides it when the lot has no sign.
	_box(SIGN.position.x, SIGN.end.x, SIGN.position.y, SIGN.end.y, FRONT, z, Look.SIGN, Color(0.4, 0.0, 0.0), "lrtb")


func _step() -> void:
	_box(-LOT_W / 2.0, LOT_W / 2.0, -0.4, 0.08, FRONT, FRONT + 0.3, Look.TILES, WHITE, "flrt")


## An awning of cloth or metal: it goes down to the street.
func _awning(x0: float, x1: float, y: float, out: float, down := 0.38, look := Look.ACCENT) -> void:
	_both(Vector3(x0, y - down, FRONT + out), Vector3(x1, y - down, FRONT + out), Vector3(x1, y, FRONT), Vector3(x0, y, FRONT), look)
	_both(Vector3(x0, y - down - 0.16, FRONT + out), Vector3(x1, y - down - 0.16, FRONT + out),
			Vector3(x1, y - down, FRONT + out), Vector3(x0, y - down, FRONT + out), look, Color(0.88, 0.88, 0.88))


func _open_front(room: Room, x: float, top: float) -> void:
	_wall([[-x, x, 0.0, top]], 0.0)
	_box(-LOT_W / 2.0, LOT_W / 2.0, FOOT, 0.0, 0.0, FRONT, Look.PAINT, SHADE, "flr")
	_face(-x, x, 0.0, top, 0.01, Look.ROOM, Color((room + 0.5) / 16.0, 0, 0))


func _g_shop() -> void:
	_open_front(Room.SHOP, 2.15, 2.6)
	_box(-2.15, 2.15, 2.36, 2.6, 0.02, 0.17, Look.PLAIN, STEEL * Color(0.8, 0.8, 0.8), "fb")
	_awning(-2.25, 2.25, 2.68, 0.85)
	_sign()
	_step()


func _g_glass() -> void:
	_open_front(Room.GLASS, 2.1, 2.6)
	_box(-0.03, 0.03, 0.0, 2.6, 0.04, 0.1, Look.PLAIN, STEEL, "flr")
	for x: float in [-1.05, 1.05]:
		_box(x - 0.03, x + 0.03, 0.0, 2.6, 0.04, 0.1, Look.PLAIN, STEEL, "flr")
	_box(-2.1, 2.1, 2.1, 2.16, 0.04, 0.1, Look.PLAIN, STEEL, "fb")
	_box(-2.3, 2.3, 2.62, 2.7, FRONT, FRONT + 0.55, Look.TRIM, WHITE, "flrtb")
	_sign()
	_step()


func _g_cafe() -> void:
	_open_front(Room.CAFE, 2.15, 2.6)
	_awning(-2.35, 2.35, 2.7, 1.3, 0.45)
	_sign()
	_step()
	# Boxes with plants at the two sides of the open front.
	for x: float in [-1.95, 1.95]:
		_box(x - 0.3, x + 0.3, 0.0, 0.45, FRONT, FRONT + 0.3, Look.PLAIN, WOOD)
		_plant(x, 0.45, FRONT + 0.16, 0.7, 0.75)


func _g_eatery() -> void:
	_open_front(Room.EATERY, 2.2, 2.6)
	_awning(-2.3, 2.3, 2.66, 1.0, 0.3, Look.SHEET)
	_sign()
	_step()


func _g_shutter() -> void:
	_wall([[-2.1, 2.1, 0.0, 2.6]], 0.0)
	_box(-LOT_W / 2.0, LOT_W / 2.0, FOOT, 0.0, 0.0, FRONT, Look.PAINT, SHADE, "flr")
	_face(-2.1, 2.1, 0.0, 2.6, 0.07, Look.SHUTTER)
	_box(-2.1, 2.1, 2.42, 2.6, 0.07, 0.17, Look.PLAIN, STEEL * Color(0.8, 0.8, 0.8), "fb")
	_sign()
	_step()


func _g_gate() -> void:
	_wall([[-2.05, 2.05, 0.0, 2.4]], 0.0)
	_box(-LOT_W / 2.0, LOT_W / 2.0, FOOT, 0.0, 0.0, FRONT, Look.PAINT, SHADE, "flr")
	_face(-2.05, 2.05, 0.0, 2.4, 0.01, Look.ROOM, Color((Room.HOME + 0.5) / 16.0, 0, 0))
	_face(-2.05, 2.05, 0.02, 2.36, 0.13, Look.LATTICE)
	_box(-2.05, 2.05, 2.34, 2.4, 0.1, 0.17, Look.PLAIN, IRON, "fb")
	_box(-1.5, 1.5, 2.72, 3.08, FRONT, FRONT + 0.02, Look.BREEZE, WHITE, "f")
	_box(-2.4, 2.4, 2.5, 2.58, FRONT, FRONT + 0.5, Look.TRIM, WHITE, "flrtb")
	_step()


func _g_door() -> void:
	_wall([[-1.65, -0.35, 0.0, 2.35], [0.45, 1.85, 0.9, 2.35]], 0.0)
	_box(-LOT_W / 2.0, LOT_W / 2.0, FOOT, 0.0, 0.0, FRONT, Look.PAINT, SHADE, "flr")
	_face(-1.65, -0.35, 0.0, 2.35, 0.05, Look.DOOR)
	_window(0.45, 1.85, 0.9, 2.35, 0.03)
	_face(0.45, 1.85, 0.9, 2.35, 0.13, Look.BARS, IRON)
	_box(0.35, 1.95, 0.84, 0.9, FRONT, FRONT + 0.08, Look.TRIM, WHITE, "flrt")
	_awning(-2.0, 2.1, 2.72, 0.9, 0.3, Look.SHEET)
	_box(-0.1, 0.15, 1.45, 1.8, FRONT, FRONT + 0.1, Look.PLAIN, Color(0.55, 0.57, 0.53), "flrt")
	_step()


func _g_lobby() -> void:
	_open_front(Room.LOBBY, 2.1, 2.66)
	for x: float in [-0.7, 0.7]:
		_box(x - 0.03, x + 0.03, 0.0, 2.66, 0.04, 0.1, Look.PLAIN, STEEL, "flr")
	_box(-2.35, 2.35, 2.68, 3.3, FRONT, FRONT + 1.3, Look.TRIM, WHITE, "flrtb")
	_face(SIGN.position.x, SIGN.end.x, SIGN.position.y, SIGN.end.y, FRONT + 1.32, Look.SIGN)
	for x: float in [-2.2, 2.2]:
		_box(x - 0.14, x + 0.14, FOOT, 2.68, FRONT + 0.98, FRONT + 1.26, Look.TRIM, WHITE, "flrk")
	_box(-2.35, 2.35, FOOT, 0.12, FRONT, FRONT + 1.3, Look.TILES, WHITE, "flrt")


func _g_workshop() -> void:
	_open_front(Room.WORKSHOP, 2.25, 2.66)
	_box(-2.25, 2.25, 2.4, 2.66, 0.02, 0.17, Look.PLAIN, STEEL * Color(0.7, 0.7, 0.7), "fb")
	_sign()


func _g_veranda() -> void:
	# A low old house (nhà cấp 4): a double door, two small windows, and a roof of
	# metal sheets on two posts.
	_wall([[-1.95, -1.05, 0.95, 2.1], [-0.65, 0.65, 0.0, 2.2], [1.05, 1.95, 0.95, 2.1]], 0.0)
	_box(-LOT_W / 2.0, LOT_W / 2.0, FOOT, 0.0, 0.0, FRONT, Look.PAINT, SHADE, "flr")
	_face(-0.65, 0.65, 0.0, 2.2, 0.06, Look.DOOR)
	for x: float in [-1.5, 1.5]:
		_face(x - 0.45, x + 0.45, 0.95, 2.1, 0.08, Look.LOUVER)
	_both(Vector3(-2.4, 2.35, FRONT + 1.35), Vector3(2.4, 2.35, FRONT + 1.35), Vector3(2.4, 2.85, FRONT), Vector3(-2.4, 2.85, FRONT), Look.SHEET)
	for x: float in [-2.25, 2.25]:
		_box(x - 0.05, x + 0.05, FOOT, 2.36, FRONT + 1.2, FRONT + 1.3, Look.PLAIN, WOOD, "flrk")
	_box(-2.4, 2.4, FOOT, 0.06, FRONT, FRONT + 1.3, Look.TILES, WHITE, "flrt")


func _g_arcade() -> void:
	# The corridor of a school or an office behind columns.
	_open_front(Room.CORRIDOR, 2.05, 2.9)
	_box(-LOT_W / 2.0, -2.05, FOOT, FLOOR_H, FRONT, FRONT + 0.18, Look.TRIM, WHITE, "flr")
	_box(2.05, LOT_W / 2.0, FOOT, FLOOR_H, FRONT, FRONT + 0.18, Look.TRIM, WHITE, "flr")
	_face(-2.05, 2.05, 0.0, 0.85, 0.16, Look.BALUSTER, WHITE)
	_sign()


func _g_roller() -> void:
	_wall([[-2.0, 2.0, 0.0, 3.0]], 0.0, FLOOR_H, Look.SHEET_WALL)
	_box(-LOT_W / 2.0, LOT_W / 2.0, FOOT, 0.35, FRONT - 0.2, FRONT + 0.03, Look.PLAIN, CONCRETE, "flrt")
	_face(-2.0, 2.0, 0.0, 3.0, 0.07, Look.SHUTTER)
	_sign(FRONT + 0.06)


func _g_porch() -> void:
	# The ground floor of a villa: a wide window, a door, and a porch on two columns.
	_wall([[-2.0, -0.35, 0.55, 2.4], [0.45, 1.75, 0.0, 2.45]], 0.0)
	_box(-LOT_W / 2.0, LOT_W / 2.0, FOOT, 0.0, 0.0, FRONT, Look.PAINT, SHADE, "flr")
	_window(-2.0, -0.35, 0.55, 2.4, 0.04)
	_box(-2.1, -0.25, 0.48, 0.55, FRONT, FRONT + 0.1, Look.TRIM, WHITE, "flrt")
	_face(0.45, 1.75, 0.0, 2.45, 0.05, Look.DOOR)
	_box(-0.1, 2.3, 2.75, 2.95, FRONT, FRONT + 1.5, Look.TRIM, WHITE, "flrtb")
	for x: float in [0.05, 2.15]:
		_box(x - 0.12, x + 0.12, FOOT, 2.75, FRONT + 1.2, FRONT + 1.44, Look.TRIM, WHITE, "flrk")
	_box(-0.1, 2.3, FOOT, 0.14, FRONT, FRONT + 1.6, Look.TILES, WHITE, "flrt")
	_plant(-1.5, 0.0, FRONT + 0.35, 1.3, 0.7)


func _g_wall() -> void:
	_wall([[-1.5, -0.4, 1.05, 2.25], [0.75, 1.65, 0.0, 2.25]], 0.0)
	_box(-LOT_W / 2.0, LOT_W / 2.0, FOOT, 0.0, 0.0, FRONT, Look.PAINT, SHADE, "flr")
	_window(-1.5, -0.4, 1.05, 2.25, 0.03)
	_face(-1.5, -0.4, 1.05, 2.25, 0.13, Look.BARS, IRON)
	_box(-1.6, -0.3, 0.98, 1.05, FRONT, FRONT + 0.08, Look.TRIM, WHITE, "flrt")
	_face(0.75, 1.65, 0.0, 2.25, 0.05, Look.DOOR)
	_box(-1.7, -0.2, 2.42, 2.48, FRONT, FRONT + 0.45, Look.TRIM, WHITE, "flrtb")
	_box(0.6, 1.8, 2.42, 2.48, FRONT, FRONT + 0.45, Look.TRIM, WHITE, "flrtb")


# --- The upper floors ---------------------------------------------------------------

## The slab and the rail of a balcony from -x to x, "out" m deep.
func _balcony(x: float, out: float, rail: Look, tint := IRON) -> void:
	_box(-x, x, -0.12, 0.05, FRONT, FRONT + out, Look.TRIM, WHITE, "flrtb")
	var z := FRONT + out - 0.05
	_both(Vector3(-x, 0.05, z), Vector3(x, 0.05, z), Vector3(x, 1.0, z), Vector3(-x, 1.0, z), rail, tint)
	for side: float in [-1.0, 1.0]:
		var at := side * (x - 0.03)
		_quad(Vector3(at, 0.05, FRONT if side < 0.0 else z), Vector3(at, 0.05, z if side < 0.0 else FRONT),
				Vector3(at, 1.0, z if side < 0.0 else FRONT), Vector3(at, 1.0, FRONT if side < 0.0 else z), rail, tint, 1.0, Rect2(0, 0, 0.2, 1))
	_box(-x, x, 1.0, 1.06, z - 0.03, z + 0.03, Look.TRIM if rail == Look.BALUSTER else Look.PLAIN, WHITE if rail == Look.BALUSTER else tint, "ftb")


func _plant(x: float, y: float, z: float, high: float, wide: float) -> void:
	_quad(Vector3(x - wide / 2.0, y, z), Vector3(x + wide / 2.0, y, z), Vector3(x + wide / 2.0, y + high, z),
			Vector3(x - wide / 2.0, y + high, z), Look.LEAVES, WHITE, 0.6)
	_both(Vector3(x, y, z + wide / 2.0), Vector3(x, y, z - wide / 2.0), Vector3(x, y + high, z - wide / 2.0),
			Vector3(x, y + high, z + wide / 2.0), Look.LEAVES)


func _u_louver() -> void:
	_wall([[-1.0, 1.0, 0.9, 2.5]])
	_face(-1.0, 1.0, 0.9, 2.5, 0.06, Look.LOUVER)
	_box(-1.12, 1.12, 0.82, 0.9, FRONT, FRONT + 0.12, Look.TRIM, WHITE, "flrtb")
	_box(-1.15, 1.15, 2.56, 2.64, FRONT, FRONT + 0.35, Look.TRIM, WHITE, "flrtb")
	_band(0.0)


func _u_window() -> void:
	_wall([[-1.15, 1.15, 0.9, 2.5]])
	_window(-1.15, 1.15, 0.9, 2.5, 0.04)
	# An iron cage in front of the window (chuồng cọp).
	var z := FRONT + 0.35
	_face(-1.2, 1.2, 0.8, 2.55, z, Look.BARS, IRON)
	_quad(Vector3(-1.2, 0.8, FRONT), Vector3(-1.2, 0.8, z), Vector3(-1.2, 2.55, z), Vector3(-1.2, 2.55, FRONT), Look.BARS, IRON, 1.0, Rect2(0, 0, 0.15, 1))
	_quad(Vector3(1.2, 0.8, z), Vector3(1.2, 0.8, FRONT), Vector3(1.2, 2.55, FRONT), Vector3(1.2, 2.55, z), Look.BARS, IRON, 1.0, Rect2(0, 0, 0.15, 1))
	_box(-1.25, 1.25, 0.74, 0.8, FRONT, z + 0.03, Look.PLAIN, IRON, "flrtb")
	_both(Vector3(-1.3, 2.58, z + 0.15), Vector3(1.3, 2.58, z + 0.15), Vector3(1.3, 2.78, FRONT), Vector3(-1.3, 2.78, FRONT), Look.SHEET)
	_band(0.0)


func _u_bars() -> void:
	_wall([[-1.1, 1.1, 0.05, 2.5]])
	_face(-1.1, 1.1, 0.05, 2.5, 0.05, Look.LOUVER)
	_box(-1.25, 1.25, 2.56, 2.63, FRONT, FRONT + 0.25, Look.TRIM, WHITE, "flrtb")
	_balcony(2.3, 0.95, Look.BARS)


func _u_steel() -> void:
	_wall([[-1.6, 1.6, 0.05, 2.6]])
	_window(-1.6, 1.6, 0.05, 2.6, 0.04)
	_balcony(2.3, 0.85, Look.BARS, STEEL)
	_box(-2.4, 2.4, 2.85, 3.28, FRONT, FRONT + 0.12, Look.ACCENT, WHITE, "flrtb")


func _u_loggia() -> void:
	_wall([[-2.0, 2.0, 0.0, 2.75]])
	_window(-2.0, 2.0, 0.0, 2.75, 0.02, Color(0.8, 0.8, 0.8), 0.7)
	var z := FRONT + 0.9
	_box(-2.35, 2.35, -0.14, 0.92, FRONT, z, Look.PAINT, Color(1.04, 1.04, 1.04), "flrb")
	_quad(Vector3(-2.35, 0.92, z), Vector3(2.35, 0.92, z), Vector3(2.35, 0.92, FRONT), Vector3(-2.35, 0.92, FRONT), Look.PLAIN, CONCRETE * SHADE)
	_box(-2.35, 2.35, 0.92, 1.0, z - 0.14, z + 0.03, Look.TRIM, WHITE, "flrt")
	_plant(-1.4, 0.98, z - 0.1, 0.5, 1.1)
	_plant(1.2, 0.98, z - 0.1, 0.4, 0.8)


func _u_fins() -> void:
	_wall([[-2.0, 2.0, 0.35, 3.0]])
	_window(-2.0, 2.0, 0.35, 3.0, 0.02, SHADE)
	for i in 7:
		var x := -1.8 + 0.6 * i
		_box(x - 0.05, x + 0.05, 0.3, 3.05, 0.05, FRONT + 0.22, Look.TRIM, WHITE, "flr")
	_box(-2.15, 2.15, 0.25, 0.35, FRONT, FRONT + 0.25, Look.TRIM, WHITE, "flrtb")
	_box(-2.15, 2.15, 3.0, 3.1, FRONT, FRONT + 0.25, Look.TRIM, WHITE, "flrtb")


func _u_glass() -> void:
	_wall([[-2.15, 2.15, 0.25, 3.1]])
	_window(-2.15, 2.15, 0.25, 3.1, 0.08, WHITE)
	for x: float in [-0.72, 0.72]:
		_box(x - 0.04, x + 0.04, 0.25, 3.1, 0.08, 0.15, Look.PLAIN, STEEL, "flr")
	_band(-0.05, 0.22, 0.12)


func _u_rooms() -> void:
	# A floor of a hotel: a window, and a door with a small balcony.
	_wall([[-1.85, -0.75, 0.95, 2.4], [0.65, 1.75, 0.05, 2.4]])
	_window(-1.85, -0.75, 0.95, 2.4, 0.04)
	_window(0.65, 1.75, 0.05, 2.4, 0.04)
	_box(-1.95, -0.65, 0.88, 0.95, FRONT, FRONT + 0.1, Look.TRIM, WHITE, "flrt")
	_box(0.35, 2.05, -0.1, 0.05, FRONT, FRONT + 0.6, Look.TRIM, WHITE, "flrtb")
	var z := FRONT + 0.56
	_face(0.35, 2.05, 0.05, 1.0, z, Look.BARS, IRON)
	for x: float in [0.37, 2.03]:
		var a := Vector3(x, 0.05, FRONT if x < 1.0 else z)
		var b := Vector3(x, 0.05, z if x < 1.0 else FRONT)
		_quad(a, b, Vector3(b.x, 1.0, b.z), Vector3(a.x, 1.0, a.z), Look.BARS, IRON, 1.0, Rect2(0, 0, 0.2, 1))
	_box(-0.45, 0.35, 0.35, 0.9, FRONT, FRONT + 0.3, Look.PLAIN, Color(0.85, 0.85, 0.82), "flrt")
	_band(0.0, 0.1)


func _u_strip() -> void:
	# A row of windows of an office or a school, with a slab against the sun.
	_wall([[-2.25, 2.25, 1.0, 2.7]])
	_window(-2.25, 2.25, 1.0, 2.7, 0.04)
	_box(-LOT_W / 2.0, LOT_W / 2.0, 2.78, 2.88, FRONT, FRONT + 0.55, Look.TRIM, WHITE, "ftb")
	_box(-LOT_W / 2.0, LOT_W / 2.0, 0.9, 1.0, FRONT, FRONT + 0.12, Look.TRIM, WHITE, "ftb")
	_box(-0.1, 0.1, 1.0, 2.78, 0.05, FRONT + 0.1, Look.TRIM, WHITE, "flr")


func _u_villa() -> void:
	_wall([[-1.95, -1.05, 0.9, 2.45], [-0.75, 0.75, 0.05, 2.5], [1.05, 1.95, 0.9, 2.45]])
	_window(-0.75, 0.75, 0.05, 2.5, 0.05)
	for x: float in [-1.5, 1.5]:
		_face(x - 0.45, x + 0.45, 0.9, 2.45, 0.05, Look.LOUVER)
		_box(x - 0.55, x + 0.55, 2.5, 2.6, FRONT, FRONT + 0.12, Look.TRIM, WHITE, "flrtb")
	_balcony(1.35, 1.0, Look.BALUSTER, WHITE)
	_band(-0.1, 0.16, 0.08)


func _u_sheet() -> void:
	_wall([], 0.0, FLOOR_H, Look.SHEET_WALL)
	_face(-2.1, 2.1, 2.3, 2.9, FRONT + 0.02, Look.BREEZE, WHITE)


func _u_corner() -> void:
	_wall([[-0.55, 0.55, 1.0, 2.3]])
	_face(-0.55, 0.55, 1.0, 2.3, 0.05, Look.LOUVER)
	_box(-0.65, 0.65, 0.93, 1.0, FRONT, FRONT + 0.1, Look.TRIM, WHITE, "flrt")
	_band(0.0)


# --- The roofs ----------------------------------------------------------------------

## The parapet over the front: the wall goes "high" m over the roof, with a cap.
func _parapet(high: float) -> void:
	_box(-LOT_W / 2.0, LOT_W / 2.0, 0.0, high, -0.12, FRONT, Look.PAINT, WHITE, "flrk")
	_box(-LOT_W / 2.0, LOT_W / 2.0, high, high + 0.1, -0.18, FRONT + 0.08, Look.TRIM, WHITE, "flrtbk")


func _t_parapet() -> void:
	_parapet(0.9)
	_box(-1.4, 1.4, 0.25, 0.65, FRONT, FRONT + 0.02, Look.BREEZE, WHITE, "f")


func _t_rail() -> void:
	_parapet(0.3)
	_both(Vector3(-2.35, 0.4, 0.05), Vector3(2.35, 0.4, 0.05), Vector3(2.35, 1.1, 0.05), Vector3(-2.35, 1.1, 0.05), Look.BARS, IRON)
	_box(-2.35, 2.35, 1.1, 1.16, 0.02, 0.08, Look.PLAIN, IRON, "ft")
	_plant(-1.2, 0.35, -0.4, 1.1, 1.3)
	_plant(1.4, 0.35, -0.5, 0.8, 1.0)


func _t_tank() -> void:
	_parapet(0.9)
	_tank(Vector3(0.7, 2.3, -2.2), 0.52, 1.5, "x", Look.PLAIN, STEEL)
	for x: float in [0.05, 1.35]:
		_box(x - 0.05, x + 0.05, 0.0, 1.85, -2.6, -1.8, Look.PLAIN, IRON, "flr")


func _t_canopy() -> void:
	# A roof of metal sheets over the terrace.
	_parapet(0.9)
	_both(Vector3(-2.4, 2.45, FRONT + 0.4), Vector3(2.4, 2.45, FRONT + 0.4), Vector3(2.4, 2.95, -4.6), Vector3(-2.4, 2.95, -4.6), Look.SHEET)
	_box(-2.4, 2.4, 2.36, 2.46, FRONT + 0.36, FRONT + 0.42, Look.PLAIN, STEEL, "f")
	for x: float in [-2.3, 2.3]:
		_box(x - 0.04, x + 0.04, 1.0, 2.45, -0.04, 0.04, Look.PLAIN, IRON, "flr")


func _t_room() -> void:
	# The room of the stairs on the terrace (tum), behind the front.
	_parapet(0.9)
	_box(-0.6, 2.4, 0.0, 2.7, -5.6, -2.4, Look.PAINT, Color(0.95, 0.95, 0.95), "flr")
	_box(-0.75, 2.4, 2.7, 2.85, -5.7, -2.1, Look.TRIM, WHITE, "flrtb")
	_face(0.1, 0.95, 0.0, 2.0, -2.38, Look.DOOR)
	_window(1.3, 2.1, 0.9, 1.9, -2.38)
	_box(-1.6, -1.56, 0.0, 3.4, -3.0, -2.96, Look.PLAIN, STEEL, "flr")
	for i in 3:
		_box(-1.95 + 0.06 * i, -1.2 - 0.06 * i, 2.7 + 0.25 * i, 2.73 + 0.25 * i, -3.0, -2.97, Look.PLAIN, STEEL, "ft")


func _t_crown() -> void:
	# The stepped top of an old front.
	_parapet(0.7)
	_box(-1.3, 1.3, 0.8, 1.35, -0.1, FRONT, Look.PAINT, WHITE, "flrk")
	_box(-1.4, 1.4, 1.35, 1.45, -0.16, FRONT + 0.08, Look.TRIM, WHITE, "flrtbk")
	_box(-0.55, 0.55, 1.45, 1.8, -0.08, FRONT, Look.PAINT, WHITE, "flrk")
	_box(-0.65, 0.65, 1.8, 1.88, -0.14, FRONT + 0.06, Look.TRIM, WHITE, "flrtbk")
	_box(-0.8, 0.8, 0.35, 1.0, FRONT, FRONT + 0.05, Look.TRIM, WHITE, "flrt")


func _t_metal() -> void:
	# The eave of a roof of metal sheets, with its gutter.
	_both(Vector3(-2.4, 0.02, FRONT + 0.5), Vector3(2.4, 0.02, FRONT + 0.5), Vector3(2.4, 0.3, -0.6), Vector3(-2.4, 0.3, -0.6), Look.SHEET)
	_box(-2.4, 2.4, -0.1, 0.03, FRONT + 0.42, FRONT + 0.55, Look.PLAIN, STEEL, "flrb")


func _t_tiles() -> void:
	_quad(Vector3(-2.4, -0.08, FRONT + 0.45), Vector3(2.4, -0.08, FRONT + 0.45), Vector3(2.4, 0.28, -0.3), Vector3(-2.4, 0.28, -0.3), Look.ROOF_TILES)
	_box(-2.4, 2.4, -0.2, -0.08, FRONT, FRONT + 0.44, Look.PLAIN, WOOD, "fb")


func _t_plain() -> void:
	_box(-LOT_W / 2.0, LOT_W / 2.0, 0.0, 0.25, -0.1, FRONT + 0.06, Look.TRIM, WHITE, "flrtk")


func _t_board() -> void:
	# The roof of a hotel or an office.
	_parapet(1.0)
	_box(-LOT_W / 2.0, LOT_W / 2.0, -0.1, 0.15, FRONT, FRONT + 0.25, Look.TRIM, WHITE, "ftb")


# --- The extras -----------------------------------------------------------------------

## A trial (plan 0039): the front of a grocery as in the photos: steps with boxes, crates
## of bottles, bags on strings from the awning, a stand of cards, stools, and a second sign.
func _x_goods_shop() -> void:
	# Steps with goods at the left side.
	for k in 4:
		_box(-2.2, -0.95, 0.24 * k, 0.24 * k + 0.24, 0.35, 1.25 - 0.22 * k, Look.GOODS, Color(0.08 + 0.17 * k, 0, 0))
	# Crates of bottles in a stack, one of them turned.
	for k in 4:
		_box(1.25 + 0.03 * (k % 2), 1.7 + 0.03 * (k % 2), 0.27 * k, 0.27 * k + 0.25, 0.4, 0.74, Look.PLAIN, [RED, RED, BLUE, Color(0.75, 0.6, 0.1)][k])
	for k in 3:
		_box(1.76, 2.2, 0.27 * k, 0.27 * k + 0.25, 0.44, 0.78, Look.PLAIN, [Color(0.15, 0.4, 0.2), RED, RED][k])
	# Sacks and tubs on the ground.
	_box(-0.8, -0.4, 0.0, 0.3, 0.45, 0.85, Look.PLAIN, Color(0.75, 0.72, 0.62))
	_box(0.75, 1.1, 0.0, 0.34, 0.5, 0.85, Look.PLAIN, Color(0.2, 0.45, 0.62))
	# Bags on strings: they hang from the edge of the awning.
	for x: float in [-2.15, -1.55, 1.0, 1.6]:
		_both(Vector3(x, 1.15, 1.0), Vector3(x + 0.55, 1.15, 1.0), Vector3(x + 0.55, 2.2, 1.0), Vector3(x, 2.2, 1.0), Look.BAGS, Color(0.1 + 0.2 * absf(x), 0, 0))
	_both(Vector3(-2.2, 1.0, 0.95), Vector3(-2.2, 1.0, 0.3), Vector3(-2.2, 2.2, 0.3), Vector3(-2.2, 2.2, 0.95), Look.BAGS, Color(0.6, 0, 0))
	_both(Vector3(2.2, 1.1, 0.95), Vector3(2.2, 1.1, 0.3), Vector3(2.2, 2.2, 0.3), Vector3(2.2, 2.2, 0.95), Look.BAGS, Color(0.3, 0, 0))
	# Two plastic stools, and a small sign across the sidewalk.
	for p: Vector2 in [Vector2(0.15, 1.1), Vector2(0.5, 1.35)]:
		_box(p.x - 0.13, p.x + 0.13, 0.27, 0.31, p.y - 0.13, p.y + 0.13, Look.PLAIN, RED, "flrt")
		_box(p.x - 0.11, p.x + 0.11, 0.0, 0.27, p.y - 0.11, p.y + 0.11, Look.PLAIN, RED * SHADE, "flr")


## Low tables and chairs, as in a café on a sidewalk.
func _x_goods_cafe() -> void:
	for x: float in [-1.3, 0.9]:
		_box(x - 0.28, x + 0.28, 0.42, 0.46, 0.75, 1.3, Look.PLAIN, STEEL, "flrt")
		_box(x - 0.04, x + 0.04, 0.0, 0.42, 1.0, 1.06, Look.PLAIN, IRON, "flr")
		for side: float in [-1.0, 1.0]:
			var c := x + side * 0.55
			var tint := RED if side * x > 0.0 else BLUE
			_box(c - 0.18, c + 0.18, 0.22, 0.27, 0.8, 1.16, Look.PLAIN, tint, "flrt")
			_box(c - 0.17, c + 0.17, 0.0, 0.22, 0.82, 1.14, Look.PLAIN, tint * SHADE, "flr")
			_box(c + side * 0.15 - 0.02, c + side * 0.15 + 0.02, 0.27, 0.58, 0.8, 1.16, Look.PLAIN, tint, "flrtk")


## A trial (plan 0039): a cart of an eatery (xe hủ tiếu, xe bún) with a glass box, pots, wheels, and an umbrella, a table, and stools.
func _x_goods_eatery() -> void:
	# The body: a frame of steel with a panel, on two wheels.
	_box(-2.0, -0.7, 0.34, 0.86, 0.4, 0.95, Look.PLAIN, STEEL * Color(0.9, 0.9, 0.9))
	_face(-1.94, -0.76, 0.4, 0.8, 0.957, Look.PLAIN, Color(0.62, 0.14, 0.1))
	_box(-2.06, -0.64, 0.86, 0.9, 0.34, 1.02, Look.PLAIN, STEEL, "flrtb")
	for x: float in [-1.75, -0.95]:
		_tank(Vector3(x, 0.24, 0.98), 0.24, 0.05, "x", Look.PLAIN, Color(0.05, 0.05, 0.05), 8)
	# The glass box: posts, a shelf, and the food behind the glass.
	for x: float in [-2.0, -1.36]:
		for z: float in [0.42, 0.9]:
			_box(x, x + 0.03, 0.9, 1.5, z, z + 0.03, Look.PLAIN, STEEL, "flr")
	_box(-1.97, -1.36, 0.92, 1.12, 0.5, 0.82, Look.GOODS, Color(0.2, 0, 0))
	_box(-1.97, -1.36, 1.2, 1.38, 0.5, 0.82, Look.GOODS, Color(0.55, 0, 0))
	_box(-2.02, -1.31, 1.5, 1.54, 0.38, 0.97, Look.PLAIN, STEEL, "flrtb")
	# Two pots with lids.
	_tank(Vector3(-1.05, 1.06, 0.68), 0.21, 0.32, "y", Look.PLAIN, STEEL, 10)
	_box(-1.2, -0.9, 1.22, 1.25, 0.53, 0.83, Look.PLAIN, STEEL * Color(0.8, 0.8, 0.8), "flrt")
	# An umbrella of cloth.
	_box(-1.38, -1.34, 0.9, 2.55, 0.66, 0.7, Look.PLAIN, IRON, "flr")
	var top := Vector3(-1.36, 2.62, 0.68)
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		var tint := RED if i % 2 == 0 else Color(0.85, 0.75, 0.2)
		_both(top + Vector3(cos(b) * 1.15, -0.42, sin(b) * 1.15), top + Vector3(cos(a) * 1.15, -0.42, sin(a) * 1.15), top, top, Look.PLAIN, tint)
	# A steel table, low stools, and what stands on the table.
	_box(0.5, 1.5, 0.62, 0.66, 0.7, 1.3, Look.PLAIN, STEEL, "flrt")
	for x: float in [0.56, 1.4]:
		for z: float in [0.74, 1.22]:
			_box(x, x + 0.04, 0.0, 0.62, z, z + 0.04, Look.PLAIN, IRON, "flr")
	_box(0.9, 1.0, 0.66, 0.8, 0.9, 1.0, Look.PLAIN, Color(0.8, 0.3, 0.1), "flrt")
	_box(1.06, 1.12, 0.66, 0.88, 0.92, 0.98, Look.PLAIN, Color(0.25, 0.12, 0.05), "flrt")
	for p: Vector2 in [Vector2(0.2, 1.0), Vector2(1.8, 1.0), Vector2(1.0, 1.55), Vector2(0.75, 0.5)]:
		var tint := BLUE if p.x < 0.9 else RED
		_box(p.x - 0.15, p.x + 0.15, 0.4, 0.43, p.y - 0.15, p.y + 0.15, Look.PLAIN, tint, "flrt")
		_box(p.x - 0.12, p.x + 0.12, 0.0, 0.4, p.y - 0.12, p.y + 0.12, Look.PLAIN, tint * SHADE, "flr")


## Tires, a tool box, and a stand of oil in front of a workshop.
func _x_goods_workshop() -> void:
	for i in 3:
		_box(-2.05, -1.45, 0.17 * i, 0.17 * i + 0.14, 0.35, 0.95, Look.PLAIN, Color(0.06, 0.06, 0.06), "flrt")
	_box(1.45, 2.05, 0.0, 0.95, 0.3, 0.65, Look.PLAIN, RED)
	_box(1.5, 2.0, 0.95, 1.2, 0.35, 0.6, Look.GOODS, Color(0.2, 0, 0))
	_box(-0.9, -0.45, 0.0, 0.4, 0.5, 0.85, Look.PLAIN, BLUE)


## The wall and the gate in front of a villa: z = 0 is at the edge of the lot.
func _x_fence() -> void:
	for x: float in [-2.25, 0.55, 2.25]:
		_box(x - 0.15, x + 0.15, FOOT, 2.1, -0.15, 0.15, Look.PAINT, WHITE, "flrk")
		_box(x - 0.2, x + 0.2, 2.1, 2.2, -0.2, 0.2, Look.TRIM, WHITE, "flrtk")
	_box(-2.1, 0.4, FOOT, 0.75, -0.08, 0.08, Look.PAINT, WHITE, "ftk")
	_both(Vector3(-2.1, 0.75, 0.0), Vector3(0.4, 0.75, 0.0), Vector3(0.4, 1.85, 0.0), Vector3(-2.1, 1.85, 0.0), Look.BARS, IRON)
	_both(Vector3(0.7, 0.05, 0.0), Vector3(2.1, 0.05, 0.0), Vector3(2.1, 2.0, 0.0), Vector3(0.7, 2.0, 0.0), Look.LATTICE, WHITE)
	_plant(-1.4, 0.7, -0.5, 1.5, 1.5)
	_plant(0.0, 0.7, -0.5, 1.2, 1.1)


## A vertical sign that sticks out of the front, so that people see it along the street.
func _x_sign_v() -> void:
	var x := 2.15
	_quad(Vector3(x + 0.05, 0.0, FRONT + 0.75), Vector3(x + 0.05, 0.0, FRONT + 0.1), Vector3(x + 0.05, 4.2, FRONT + 0.1),
			Vector3(x + 0.05, 4.2, FRONT + 0.75), Look.SIGN_V)
	_quad(Vector3(x - 0.05, 0.0, FRONT + 0.1), Vector3(x - 0.05, 0.0, FRONT + 0.75), Vector3(x - 0.05, 4.2, FRONT + 0.75),
			Vector3(x - 0.05, 4.2, FRONT + 0.1), Look.SIGN_V)
	_face(x - 0.05, x + 0.05, 0.0, 4.2, FRONT + 0.75, Look.PLAIN, STEEL)


func _x_ac() -> void:
	_box(-0.4, 0.4, 0.0, 0.55, FRONT, FRONT + 0.3, Look.PLAIN, Color(0.86, 0.86, 0.83))
	_face(-0.32, 0.12, 0.06, 0.5, FRONT + 0.305, Look.PLAIN, Color(0.3, 0.32, 0.33))


func _x_plants() -> void:
	for x: float in [-2.0, 2.0]:
		_box(x - 0.16, x + 0.16, 0.0, 0.32, 0.3, 0.62, Look.PLAIN, CLAY, "flrt")
		_plant(x, 0.32, 0.46, 0.75, 0.6)


# --- The side walls (only for the far pictures) -------------------------------------------

func _side(name: String) -> void:
	_face(-LOT_W / 2.0, LOT_W / 2.0, 0.0, FLOOR_H, 0.0, Look.PAINT)
	if name == "side_window":
		_box(-0.62, 0.62, 1.0, 2.3, 0.0, 0.02, Look.TRIM, WHITE, "f")
		_window(-0.5, 0.5, 1.1, 2.2, 0.03)
		_face(-0.5, 0.5, 1.1, 2.2, 0.04, Look.BARS, IRON)
		_box(-0.7, 0.7, 2.42, 2.5, 0.0, 0.3, Look.TRIM, WHITE, "ftb")
	else:
		_face(-0.6, 0.6, 2.2, 2.6, 0.02, Look.BREEZE)
