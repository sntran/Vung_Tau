class_name DataLots
extends Node3D
## The houses of the test streets from the data of 2019 (data/geo/build/lots.json,
## tools/city/lots.py). The game builds them only with the argument
## --look=data (on the web, the URL parameter look=data): it is a test of the
## look, next to the houses of World of plan 0009 (StreetHouses).
##
## Each lot has its own house of the house kit (TubeHouse, plan 0004): its
## width, depth, and height come from the data, and its front from the rules of
## the kit with the id of the lot as the seed. Near the player the game draws
## the houses; past NEAR_RANGE each lot is a box in the color of its paint. A
## sidewalk with a curb goes from the edge of the road to the front of the
## houses. The town leaves out its boxes under the lots (footprints).

const FILE := "lots.json"
const TubeHouseScene := preload("res://scenes/world/tube_house.tscn")
## The houses of the kit show to this distance (m); the boxes show past it.
const NEAR_RANGE := 100.0
## The top of the sidewalk over the ground (m).
const SIDEWALK_HEIGHT := 0.16
const SIDEWALK_COLOR := Color("#958D80")
## The width of the sidewalk of the road builder in the road (m). The sidewalk
## of the lots starts there, thus it covers that strip.
const ROAD_SIDEWALK := 2.0
## The range of the small parts of the houses, which the merge does not take (m).
const SMALL_RANGE := 45.0
## A shop is open from OPEN_FROM to OPEN_TO (minutes of the day).
const OPEN_FROM := 6 * 60 + 30
const OPEN_TO := 21 * 60 + 30
const CURB_COLOR := Color("#C9C6BD")
const ROOF_COLOR := Color("#8C8A84")
## The step along the street of the sidewalk (m).
const SIDEWALK_STEP := 2.0

## The streets of the file.
var streets: Array = []
## The lots that the game builds.
var lots: Array[Dictionary] = []
## The outline of each lot (game x, z): the town leaves out its boxes there.
var footprints: Array[PackedVector2Array] = []
## The houses by the id of the lot.
var houses: Dictionary = {}
var far_boxes: Array[MeshInstance3D] = []
var _world: VungTau


## True when the argument --look=data asks for the houses of the data.
static func wanted() -> bool:
	return GameState.arg_value("look") == "data"


func setup(w: VungTau) -> bool:
	_world = w
	var path := w.data.root.path_join(FILE)
	if not GeoData.has_file(path):
		push_warning("DataLots: %s is not there (tools/city/lots.py makes it)." % path)
		return false
	var parsed: Variant = JSON.parse_string(GeoData.read_text(path))
	if not parsed is Dictionary:
		push_error("DataLots: %s cannot be read." % path)
		return false
	streets = parsed.get("streets", [])
	for street: Dictionary in streets:
		_build_street(street)
	return true


func _build_street(street: Dictionary) -> void:
	var line := PackedVector2Array()
	for p: Array in street.get("line", []):
		line.append(Vector2(p[0], p[1]))
	if line.size() < 2:
		return
	for side: String in ["left", "right"]:
		var side_lots: Array = street.lots.filter(func(l: Dictionary) -> bool: return l.side == side)
		if side_lots.is_empty():
			continue
		side_lots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.s) < float(b.s))
		_build_side(str(street.id), side, side_lots, line)
	for sidewalk: Dictionary in street.get("sidewalks", []):
		_build_sidewalk(str(street.id), sidewalk, line)


## The houses of one side of a street. They share one HouseParts; the group
## turns so that its x runs along the street (the parts are in chunks along x).
func _build_side(street_id: String, side: String, side_lots: Array, line: PackedVector2Array) -> void:
	var group := Node3D.new()
	group.name = "%s_%s" % [street_id, side]
	var along := (line[line.size() - 1] - line[0]).normalized()
	group.transform = Transform3D(Basis(Vector3.UP, atan2(-along.y, along.x)), Vector3(line[0].x, 0.0, line[0].y))
	add_child(group)
	var parts := HouseParts.new()
	parts.name = "HouseParts"
	group.add_child(parts)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(street_id + side)
	var paints := HousePalette.row(side_lots.size(), rng, "homes")
	var row: Array[TubeHouse] = []
	var by_id := {}
	for i in side_lots.size():
		var lot: Dictionary = side_lots[i]
		var house := _make_house(lot, paints[i])
		house.parts = parts
		var base := _world.ground_height(float(lot.front[0]), float(lot.front[1]))
		var at := Transform3D(Basis(Vector3.UP, deg_to_rad(float(lot.yaw))), Vector3(lot.front[0], base, lot.front[1]))
		house.transform = group.transform.affine_inverse() * at
		lot["base"] = base
		lot["paint"] = paints[i].color
		row.append(house)
		by_id[lot.id] = house
		var ring := PackedVector2Array()
		for p: Array in lot.outline:
			ring.append(Vector2(p[0], p[1]))
		footprints.append(ring)
		lots.append(lot)
	# The side walls over a shorter neighbor are bare (plan 0004, R9). The
	# left of a house is its -x.
	for i in side_lots.size():
		var lot: Dictionary = side_lots[i]
		var house: TubeHouse = by_id[lot.id]
		var right := house.transform.basis.x
		house.left_neighbor_height = 0.0
		house.right_neighbor_height = 0.0
		for key: String in ["previous", "next"]:
			if not lot.has(key) or not by_id.has(lot[key]):
				continue
			var other: TubeHouse = by_id[lot[key]]
			var toward := other.transform.origin - house.transform.origin
			if toward.dot(right) > 0.0:
				house.right_neighbor_height = other.top_height()
			else:
				house.left_neighbor_height = other.top_height()
	# One mesh for each material and each part of the side (HouseMerge): the
	# web build has room for the values of about 50 houses of the kit, and each
	# mesh of a house is a draw call.
	var merge := HouseMerge.new()
	for house in row:
		group.add_child(house)
		merge.add(house)
		_set_range(house)
		houses[house.name] = house
	for node in merge.commit(group):
		node.visibility_range_end = NEAR_RANGE
		node.visibility_range_end_margin = 5.0
	parts.commit()
	_build_far_boxes(group.name, side_lots)


## The other parts of a house (the shutter, the signs, the lamps, the room of
## a shop) show to NEAR_RANGE too.
func _set_range(node: Node) -> void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			# The small parts (the shutter, the room, the lamps, the signs): each
			# is a draw call, thus only near, and with no shadow.
			(child as GeometryInstance3D).visibility_range_end = SMALL_RANGE
			(child as GeometryInstance3D).visibility_range_end_margin = 5.0
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_set_range(child)


func _make_house(lot: Dictionary, paint: Dictionary) -> TubeHouse:
	var house: TubeHouse = TubeHouseScene.instantiate()
	house.name = "Lot_%s" % lot.id
	house.width = float(lot.width)
	house.depth = float(lot.depth)
	house.floors = int(lot.floors)
	house.floor_height = float(lot.floor_height)
	house.kind = str(lot.kind)
	house.style = str(lot.style)
	house.paint = paint.color
	if paint.stripe != null:
		house.stripe = paint.stripe
	house.paint_age = float(lot.paint_age)
	house.seed = int(lot.seed)
	house.roof = str(lot.roof)
	house.balcony = bool(lot.balcony)
	house.ground = str(lot.ground)
	# A shop is open in the day: its shutter is up (as in the hems).
	if house.ground == "shop" and GameState.minutes >= OPEN_FROM and GameState.minutes < OPEN_TO:
		house.shutter = TubeHouse.Shutter.OPEN
	if lot.has("sign"):
		house.sign_text = str(lot.sign.text)
		house.sign_bg = Color(str(lot.sign.bg))
		house.sign_fg = Color(str(lot.sign.fg))
	return house


## A box for each lot from far: the walls in the paint, a flat grey roof.
func _build_far_boxes(group_name: String, side_lots: Array) -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.92
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector2.ZERO
	for lot: Dictionary in side_lots:
		center += Vector2(lot.front[0], lot.front[1]) / side_lots.size()
	for lot: Dictionary in side_lots:
		var house: TubeHouse = houses.get("Lot_%s" % lot.id)
		var top := float(lot.base) + (house.top_height() if house else float(lot.height))
		var pts: Array[Vector3] = []
		for p: Array in lot.outline:
			pts.append(Vector3(float(p[0]) - center.x, 0.0, float(p[1]) - center.y))
		# Each wall faces out: the ring turns one way or the other.
		var area := 0.0
		for e in pts.size():
			area += pts[e].x * pts[(e + 1) % pts.size()].z - pts[(e + 1) % pts.size()].x * pts[e].z
		if area > 0.0:
			pts.reverse()
		var paint: Color = lot.paint
		var base := float(lot.base)
		for e in pts.size():
			var a := pts[e]
			var b := pts[(e + 1) % pts.size()]
			var quad := [Vector3(a.x, base, a.z), Vector3(b.x, base, b.z), Vector3(b.x, top, b.z), Vector3(a.x, top, a.z)]
			for k: int in [0, 2, 1, 0, 3, 2]:
				tool.set_color(paint.darkened(0.25) if k < 2 else paint)
				tool.add_vertex(quad[k])
		for e in range(1, pts.size() - 1):
			for p: Vector3 in [pts[0], pts[e + 1], pts[e]]:
				tool.set_color(ROOF_COLOR)
				tool.add_vertex(Vector3(p.x, top, p.z))
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "Far_%s" % group_name
	node.mesh = tool.commit()
	node.material_override = material
	node.position = Vector3(center.x, 0.0, center.y)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin = NEAR_RANGE
	node.visibility_range_begin_margin = 5.0
	node.visibility_range_end = TownField.range_end
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(node)
	far_boxes.append(node)


## The sidewalk of one side: a strip from the edge of the road to the front
## line of the houses, SIDEWALK_HEIGHT over the ground, with a curb face. Only
## a look: the player walks over it on the ground (the curb is low).
func _build_sidewalk(street_id: String, sidewalk: Dictionary, line: PackedVector2Array) -> void:
	var sign := 1.0 if str(sidewalk.side) == "left" else -1.0
	var edge := maxf(float(sidewalk.edge_m) - ROAD_SIDEWALK, 0.0)
	var front := float(sidewalk.front_m)
	if front - edge < 0.5:
		return
	var points := _resample(line, SIDEWALK_STEP)
	var center := Vector3(points[0].x, 0.0, points[0].y)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	for i in points.size():
		var a := points[maxi(i - 1, 0)]
		var b := points[mini(i + 1, points.size() - 1)]
		var d := (b - a).normalized()
		# The normal to the left of the way (as in tools/city/lots.py).
		var n := Vector2(d.y, -d.x) * sign
		var e := points[i] + n * edge
		var f := points[i] + n * front
		var ye := _world.ground_height(e.x, e.y) + SIDEWALK_HEIGHT
		var yf := maxf(_world.ground_height(f.x, f.y) + SIDEWALK_HEIGHT, ye - 0.3)
		var y0 := _world.ground_height(e.x, e.y) - 0.05
		rows.append([Vector3(e.x, ye, e.y) - center, Vector3(f.x, yf, f.y) - center, Vector3(e.x, y0, e.y) - center])
	for i in rows.size() - 1:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		var top := [r0[0], r1[0], r1[1], r0[1]]
		var curb := [r0[2], r1[2], r1[0], r0[0]]
		for quad_color: Array in [[top, SIDEWALK_COLOR], [curb, CURB_COLOR]]:
			var quad: Array = quad_color[0]
			var order: Array = [0, 1, 2, 0, 2, 3] if sign < 0.0 else [0, 2, 1, 0, 3, 2]
			for k: int in order:
				tool.set_color(quad_color[1])
				tool.add_vertex(quad[k])
	tool.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.name = "Sidewalk_%s_%s" % [street_id, sidewalk.side]
	node.mesh = tool.commit()
	node.material_override = material
	node.position = center
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## The points of the line every step (m).
static func _resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	var left := step
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var length := a.distance_to(b)
		var t := left
		while t <= length:
			out.append(a.lerp(b, t / length))
			t += step
		left = t - length
	if out[out.size() - 1].distance_to(line[line.size() - 1]) > 0.1:
		out.append(line[line.size() - 1])
	return out


## The index of the lot that has the point (game x, z), or -1.
func lot_at(x: float, z: float) -> int:
	var p := Vector2(x, z)
	for i in footprints.size():
		if Geometry2D.is_point_in_polygon(p, footprints[i]):
			return i
	return -1
