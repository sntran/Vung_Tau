class_name TownFronts
extends Node3D
## Plan 0036, step 1 (R3): the parts of the houses of the town near the camera
## (TownParts): the ground floor, the upper floors, the roof, the sign, and the
## things in front of each lot, with the choices of the lot in town/lots.png. The
## far wall (TownField, town_wall.gdshader) shows the same house as a picture.
##
## The lots are in cells of TownWalls.CELL m. The buffers of a cell (one for
## each part) are made one time, a few cells in a frame. There is one MultiMesh
## for each part for the whole town, and it gets the buffers of the cells in the
## range and in the view when the camera moved or turned. So a view has at most one
## draw call for each part.

## The distance (m) to which the parts show, for each preset. After it the wall shows its picture.
const RANGES := {"low": 45.0, "medium": 70.0, "high": 90.0, "ultra": 120.0}
## The goods, the plants, and the other small things show to this share of the range.
const EXTRA_SHARE := 0.7
## The camera moves or turns this much before the parts change.
const MOVE_M := 3.0
const TURN_COS := 0.985
## The extra angle of the view (radians): the camera can turn before the parts change.
const VIEW_MARGIN := 0.3
## The cells nearer than this are there in each direction.
const AROUND_M := 14.0
## The most time to make cells in one frame (the budget of plan 0036 is 4 ms for all).
const BUDGET_US := 1500
const STRIDE := 16
const OPENS := 6 * 60 + 30
const CLOSES := 21 * 60 + 30

static var near_end: float = RANGES.low

## The instances of one part. (A packed array in an Array or in a Dictionary is a copy.)
class Rows:
	var data := PackedFloat32Array()

	func add(more: PackedFloat32Array) -> void:
		data.append_array(more)

var world: VungTau
## The time (µs) of the last frame that made cells or placed parts, and the cells that it made (PT-99).
var last_us := 0
var last_cells: Array[Vector2i] = []
## Report 0035, D-0035-13: the nearest place in the view with only its painted
## fronts after the start (PT-85), and the most time of place() in a frame (µs).
var nearest_painted := {"distance": INF, "block": "", "at": []}
var slowest_us := 0
## The instances and the triangles that the MultiMeshes have now.
var instances := 0
var triangles := 0

var _choices: Image
var _signs_v := PackedInt32Array()
var _names: Array[String] = []
var _nodes: Array[MultiMeshInstance3D] = []
var _meshes: Array[MultiMesh] = []
var _part_triangles := PackedInt32Array()
var _is_extra := PackedByteArray()
## Plan 0037, R2: the shapes of the awnings and the balconies for the shade, or null for each part.
var _shades: Array[MultiMeshInstance3D] = []
var _material: ShaderMaterial
var _applied_range := -1.0
## The name of a chunk -> {"fronts", "cells"}.
var _chunks: Dictionary = {}
## The cell -> the names of the chunks that have lots in it.
var _cells: Dictionary = {}
## The cell -> {the number of the part: Rows}.
var _made: Dictionary = {}
var _eye := Vector3(INF, 0.0, 0.0)
var _look := Vector3.ZERO
var _dirty := true
var _open := true


static func set_preset(preset: String) -> void:
	near_end = float(RANGES.get(preset, RANGES.low))


## True while the shops of the town are open.
static func shops_open(minutes: int) -> bool:
	return minutes >= OPENS and minutes < CLOSES


## True when the shutter of this lot is down at night (the same rule as in town_wall.gdshader).
static func closed(ground: int, lot: int) -> bool:
	return (ground < 4 or ground == 8) and lot % 7 != 0


func setup(w: VungTau, lots: ImageTexture) -> void:
	world = w
	_choices = lots.get_image()
	_material = ShaderMaterial.new()
	_material.shader = load("res://scenes/world/parts/town_part.gdshader")
	TownLook.set_values(_material, lots)
	_names = TownParts.names()
	for name in _names:
		var node := MultiMeshInstance3D.new()
		node.name = name
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_custom_data = true
		mesh.mesh = TownParts.mesh(name)
		mesh.custom_aabb = AABB(Vector3(-20000, -200, -20000), Vector3(40000, 800, 40000))
		node.multimesh = mesh
		node.material_override = _material
		# The shader of the parts takes the place of the camera, and that is the sun in the
		# map of the shade: thin boxes make the shade of the awnings and the balconies (SunShade).
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		_nodes.append(node)
		_meshes.append(mesh)
		_shades.append(_new_shade(name) if TownParts.SHADES.has(name) else null)
		_part_triangles.append(TownParts.triangles(name))
		_is_extra.append(1 if name.begins_with("x_") and name != "x_sign_v" and name != "x_fence" else 0)
	_read_signs()


func _new_shade(part: String) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = "Shade_" + part
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true
	node.multimesh.mesh = TownParts.shade_mesh(part)
	node.multimesh.custom_aabb = AABB(Vector3(-20000, -200, -20000), Vector3(40000, 800, 40000))
	node.visible = false
	SunShade.as_shape(node)
	add_child(node)
	return node


## The vertical sign of a kind of shop has the id of its horizontal sign and "_v".
func _read_signs() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/town_signs.json"))
	var list: Array = parsed.get("signs", []) if parsed is Dictionary else []
	var number_of := {}
	for i in list.size():
		number_of[str(list[i].id)] = i + 1
	_signs_v.resize(list.size() + 1)
	for i in list.size():
		_signs_v[i + 1] = int(number_of.get(str(list[i].id) + "_v", 0))


## The distance (m) of the wall of a villa from the house.
static func fence_out(free: float) -> float:
	return clampf(free - 2.5, 2.0, 5.0)


## The walls and the gates of the villas near a point (game x, z): the left end, the right end, and the ground of each one.
func fences_near(at: Vector2, radius: float) -> Array:
	var out: Array = []
	var reach := ceili(radius / TownWalls.CELL)
	var middle := Vector2i(floori(at.x / TownWalls.CELL), floori(at.y / TownWalls.CELL))
	for z in range(middle.y - reach, middle.y + reach + 1):
		for x in range(middle.x - reach, middle.x + reach + 1):
			for chunk: String in _cells.get(Vector2i(x, z), []):
				var fronts: PackedFloat32Array = _chunks[chunk].fronts
				var list: PackedInt32Array = _chunks[chunk].cells[Vector2i(x, z)]
				for i in range(0, list.size(), 2):
					var f := list[i]
					var lot := int(fronts[f + 8]) + list[i + 1]
					var second := _choices.get_pixel(lot % 512 * 2 + 1, lot / 512)
					if second.a8 & 32 == 0:
						continue
					var a := Vector2(fronts[f], fronts[f + 1])
					var step := (Vector2(fronts[f + 2], fronts[f + 3]) - a) / fronts[f + 9]
					var out_m := Vector2(-step.y, step.x).normalized() * fence_out(second.b8 * 0.05)
					var left := a + step * list[i + 1] + out_m
					out.append([left, left + step, world.ground_height(left.x + step.x * 0.5, left.y + step.y * 0.5)])
	return out


func add_chunk(chunk: String, fronts: PackedFloat32Array, cells: Dictionary) -> void:
	_chunks[chunk] = {"fronts": fronts, "cells": cells}
	for cell: Vector2i in cells:
		if not _cells.has(cell):
			_cells[cell] = [] as Array[String]
		(_cells[cell] as Array).append(chunk)
		_made.erase(cell)
	_dirty = true


## The fronts of a chunk (TownWalls.fronts), or an empty array.
func fronts_of(chunk: String) -> PackedFloat32Array:
	return _chunks[chunk].fronts if _chunks.has(chunk) else PackedFloat32Array()


func remove_chunk(chunk: String) -> void:
	if not _chunks.has(chunk):
		return
	for cell: Vector2i in _chunks[chunk].cells:
		(_cells[cell] as Array).erase(chunk)
		if (_cells[cell] as Array).is_empty():
			_cells.erase(cell)
		_made.erase(cell)
	_chunks.erase(chunk)
	_dirty = true


func update_time(night: float, open: bool) -> void:
	_material.set_shader_parameter("night", night)
	_material.set_shader_parameter("open_now", 1.0 if open else 0.0)
	if open != _open:
		_open = open
		_made.clear()
		_dirty = true


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or world == null or (world.starting and GameState.web_start()):
		return
	if _applied_range != near_end:
		_apply_range()
	var eye := camera.global_position
	var look := -camera.global_transform.basis.z
	if not _dirty and eye.distance_squared_to(_eye) < MOVE_M * MOVE_M and look.dot(_look) > TURN_COS:
		return
	place(camera)


## The start of the web build: all the parts near the camera at once, and the shader of the
## parts draws one time also when no house is near (TownField.start_pending()).
const START_BOX_M := 0.02


## The place of the small things that draw a shader one time: in front of the camera.
static func start_place(camera: Camera3D) -> Vector3:
	return camera.global_position - camera.global_transform.basis.z * 3.0


func show_start(camera: Camera3D) -> void:
	place(camera, true)
	if instances > 0:
		return
	var at := start_place(camera)
	var row := PackedFloat32Array([0.001, 0, 0, at.x, 0, 0.001, 0, at.y, 0, 0, 0.001, at.z, 0, 0, 0, 0])
	if _meshes[0].instance_count < 1:
		_meshes[0].instance_count = 8
	row.resize(_meshes[0].instance_count * STRIDE)
	_meshes[0].buffer = row
	_meshes[0].visible_instance_count = 1
	_nodes[0].visible = true
	_dirty = true


func _apply_range() -> void:
	_applied_range = near_end
	_material.set_shader_parameter("part_end", near_end)
	_material.set_shader_parameter("extra_end", near_end * EXTRA_SHARE)
	_dirty = true


## Puts the parts for this camera. With "all", it makes each cell at once (prepare_at(), a picture).
func place(camera: Camera3D, all := false) -> void:
	var start := Time.get_ticks_usec()
	if _applied_range != near_end:
		_apply_range()
	_eye = camera.global_position
	_look = -camera.global_transform.basis.z
	_dirty = false
	var list := _cells_in_view(camera)
	# The new cells first, the nearest first, in as many frames as they need (one cell a
	# frame at least). The parts go into the world in a frame of their own.
	var new_cells: Array[Vector2i] = []
	for entry: Vector3i in list:
		var cell := Vector2i(entry.x, entry.y)
		if _made.has(cell):
			continue
		if not all and not new_cells.is_empty() and Time.get_ticks_usec() - start > BUDGET_US:
			break
		_made[cell] = _make_cell(cell)
		new_cells.append(cell)
	last_cells = new_cells
	_record_painted(list)
	if not new_cells.is_empty() and not all:
		_dirty = true
		last_us = Time.get_ticks_usec() - start
		slowest_us = maxi(slowest_us, last_us)
		return
	var buffers: Array[Rows] = []
	for part in _names.size():
		buffers.append(Rows.new())
	var extra := near_end * EXTRA_SHARE + TownWalls.CELL * 0.75
	for entry: Vector3i in list:
		var made: Dictionary = _made[Vector2i(entry.x, entry.y)]
		for part: int in made:
			if _is_extra[part] == 0 or entry.z < extra:
				buffers[part].add((made[part] as Rows).data)
	instances = 0
	triangles = 0
	for part in buffers.size():
		var data := buffers[part].data
		var count := data.size() / STRIDE
		_nodes[part].visible = count > 0
		if _shades[part] != null:
			_shades[part].visible = count > 0
		if count == 0:
			continue
		var mesh := _meshes[part]
		if mesh.instance_count < count:
			mesh.instance_count = nearest_po2(maxi(count, 8))
		data.resize(mesh.instance_count * STRIDE)
		mesh.buffer = data
		mesh.visible_instance_count = count
		if _shades[part] != null:
			var shade := _shades[part].multimesh
			if shade.instance_count != mesh.instance_count:
				shade.instance_count = mesh.instance_count
			shade.buffer = data
			shade.visible_instance_count = count
		instances += count
		triangles += count * _part_triangles[part]
	# A ride of some hours does not keep each cell of the town.
	if _made.size() > 1500:
		_made.clear()
	last_us = Time.get_ticks_usec() - start
	slowest_us = maxi(slowest_us, last_us)


## Keeps the nearest cell of the view that has no parts yet.
func _record_painted(list: Array[Vector3i]) -> void:
	if world == null or world.builds_start():
		return
	for entry in list:
		if not _made.has(Vector2i(entry.x, entry.y)):
			if float(entry.z) < float(nearest_painted.distance):
				nearest_painted = {"distance": float(entry.z), "block": "the cell (%d, %d)" % [entry.x, entry.y],
						"at": [roundi(_eye.x), roundi(_eye.z)]}
			return


## Does the work of the last frame again, and gives its time (µs). A test compares the two
## times: another program on the computer can take the time of one of them.
func again(camera: Camera3D) -> int:
	for cell in last_cells:
		_made.erase(cell)
	place(camera)
	return last_us


## The cells with a lot in the range and in the view: (x, z, the distance in m), the nearest first.
func _cells_in_view(camera: Camera3D) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	var ahead := Vector2(_look.x, _look.z)
	var size := camera.get_viewport().get_visible_rect().size
	var half := deg_to_rad(camera.fov) * 0.5
	if camera.keep_aspect == Camera3D.KEEP_HEIGHT and size.y > 0.0:
		half = atan(tan(half) * size.x / size.y)
	# A camera that looks up or down sees more to its sides.
	var around := ahead.length() < 0.5
	ahead = ahead.normalized()
	var reach := ceili((near_end + TownWalls.CELL) / TownWalls.CELL)
	var middle := Vector2i(floori(eye.x / TownWalls.CELL), floori(eye.y / TownWalls.CELL))
	for z in range(middle.y - reach, middle.y + reach + 1):
		for x in range(middle.x - reach, middle.x + reach + 1):
			var cell := Vector2i(x, z)
			if not _cells.has(cell):
				continue
			var at := (Vector2(cell) + Vector2(0.5, 0.5)) * TownWalls.CELL
			var far := at.distance_to(eye)
			if far > near_end + TownWalls.CELL * 0.75:
				continue
			if far > AROUND_M and not around:
				var angle := absf(ahead.angle_to(at - eye))
				if angle > half + VIEW_MARGIN + asin(minf(TownWalls.CELL * 0.75 / far, 1.0)):
					continue
			out.append(Vector3i(x, z, int(far)))
	out.sort_custom(func(p: Vector3i, q: Vector3i) -> bool: return p.z < q.z)
	return out


## The buffers of the parts of the lots of a cell.
func _make_cell(cell: Vector2i) -> Dictionary:
	var out := {}
	for chunk: String in _cells[cell]:
		var fronts: PackedFloat32Array = _chunks[chunk].fronts
		var list: PackedInt32Array = _chunks[chunk].cells[cell]
		for i in range(0, list.size(), 2):
			_add_lot(out, fronts, list[i], list[i + 1])
	return out


func _add_lot(out: Dictionary, fronts: PackedFloat32Array, at: int, k: int) -> void:
	var count := fronts[at + 9]
	var lot := int(fronts[at + 8]) + k
	var t := (k + 0.5) / count
	var a := Vector2(fronts[at], fronts[at + 1])
	var b := Vector2(fronts[at + 2], fronts[at + 3])
	var along := (b - a) / count
	var width := along.length()
	var middle := a.lerp(b, t)
	var ground := lerpf(fronts[at + 4], fronts[at + 5], t)
	var top := fronts[at + 6]
	var floors := maxi(int(fronts[at + 7]), 1)
	var high := (top - ground) / floors
	var column := lot % 512
	var row := lot / 512
	var first := _choices.get_pixel(column * 2, row)
	var second := _choices.get_pixel(column * 2 + 1, row)
	var part := first.g8
	var upper := first.b8
	var number := 255 - first.a8
	var flags := second.a8
	var free := second.b8 * 0.05
	if not _open and closed(part, lot):
		part = 4
	var normal := Vector2(-along.y, along.x) / width
	# x along the wall, y up, z out of the wall (Transform3D in rows, then the custom data).
	var base := PackedFloat32Array([along.x, 0.0, normal.x, middle.x, 0.0, high, 0.0, ground, along.y, 0.0, normal.y, middle.y,
			column, row, 0.0, 0.0])
	_put(out, part, base)
	for level in range(1, floors):
		base[7] = ground + high * level
		base[14] = level
		_put(out, TownParts.GROUNDS.size() + upper, base)
	var roofs := TownParts.GROUNDS.size() + TownParts.UPPERS.size()
	var extras := roofs + TownParts.ROOFS.size()
	base[5] = 1.0
	base[7] = top
	base[14] = 64.0
	_put(out, roofs + second.r8, base)
	# The things in front of the house.
	var pick := lot * 7919 % 1000
	base[7] = ground
	base[14] = 128.0
	if flags & 64 and _open and free >= 1.6:
		var goods := [0, 0, 1, 2, -1, -1, -1, -1, 3]
		if part < goods.size() and goods[part] >= 0:
			_put(out, extras + int(goods[part]), base)
	elif number == 0 and free >= 1.0 and pick < 350 and part in [5, 6, 13]:
		_put(out, extras + 7, base)
	if flags & 32:
		# The wall of a villa is at the edge of its lot, and people walk between it and the road.
		var out_m := fence_out(free)
		base[3] = middle.x + normal.x * out_m
		base[11] = middle.y + normal.y * out_m
		base[7] = world.ground_height(base[3], base[11])
		_put(out, extras + 4, base)
		base[3] = middle.x
		base[11] = middle.y
	if floors >= 2 and pick % 10 < 3 and width > 3.0 and upper != 7:
		var level := 1 + pick % (floors - 1)
		var side := 0.36 if pick % 2 == 0 else -0.36
		base[3] = middle.x + along.x * side
		base[11] = middle.y + along.y * side
		base[7] = ground + high * level + 0.15
		_put(out, extras + 6, base)
		base[3] = middle.x
		base[11] = middle.y
	if number > 0 and number < _signs_v.size() and _signs_v[number] > 0 and floors >= 3 and pick % 3 != 0:
		base[5] = minf(high * (floors - 1) - 0.4, 5.5) / 4.2
		base[7] = ground + high + 0.2
		base[14] = 192.0
		base[15] = _signs_v[number]
		_put(out, extras + 5, base)


func _put(out: Dictionary, part: int, row: PackedFloat32Array) -> void:
	if not out.has(part):
		out[part] = Rows.new()
	(out[part] as Rows).add(row)


## The number of the chunks with lots in a cell of TownWalls.CELL m.
func chunks_of(cell: Vector2i) -> int:
	return (_cells.get(cell, []) as Array).size()


## True when the shops are open now.
func is_open() -> bool:
	return _open


## The cells with lots within "radius" of a point (game x, z), the nearest first.
func cells_near(at: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reach := ceili((radius + TownWalls.CELL) / TownWalls.CELL)
	var middle := Vector2i(floori(at.x / TownWalls.CELL), floori(at.y / TownWalls.CELL))
	for z in range(middle.y - reach, middle.y + reach + 1):
		for x in range(middle.x - reach, middle.x + reach + 1):
			var cell := Vector2i(x, z)
			if _cells.has(cell) and ((Vector2(cell) + Vector2(0.5, 0.5)) * TownWalls.CELL).distance_to(at) <= radius:
				out.append(cell)
	var far := func(cell: Vector2i) -> float: return ((Vector2(cell) + Vector2(0.5, 0.5)) * TownWalls.CELL).distance_squared_to(at)
	out.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return far.call(p) < far.call(q))
	return out


## The lots of a cell (plan 0036, R12): [{"lot": its number, "ground" (TownParts.GROUNDS), "free": the free ground
## in front of it (m), "flags", "middle" and "normal" of its front (game x, z), "along" (to its right end), "width",
## "ground_y"}].
func lots_of(cell: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for chunk: String in _cells.get(cell, []):
		var fronts: PackedFloat32Array = _chunks[chunk].fronts
		var list: PackedInt32Array = _chunks[chunk].cells[cell]
		for i in range(0, list.size(), 2):
			var f := list[i]
			var lot := int(fronts[f + 8]) + list[i + 1]
			var t := (list[i + 1] + 0.5) / fronts[f + 9]
			var a := Vector2(fronts[f], fronts[f + 1])
			var b := Vector2(fronts[f + 2], fronts[f + 3])
			var along := (b - a).normalized()
			var second := _choices.get_pixel(lot % 512 * 2 + 1, lot / 512)
			out.append({"lot": lot, "ground": _choices.get_pixel(lot % 512 * 2, lot / 512).g8, "free": second.b8 * 0.05,
					"flags": second.a8, "middle": a.lerp(b, t), "along": along, "normal": Vector2(-along.y, along.x),
					"width": a.distance_to(b) / fronts[f + 9], "ground_y": lerpf(fronts[f + 4], fronts[f + 5], t)})
	return out


## The nearest lot to a point (game x, z) with this ground floor and at least "free" m of
## free ground in front of it: {"middle", "normal", "lot", "width", "top", "chunk"}, or {}.
## With "eye_m", no building is at the point eye_m in front of the lot.
func nearest_lot(ground: int, from: Vector2, free := 0.0, eye_m := 0.0) -> Dictionary:
	var best := INF
	var out := {}
	for chunk: String in _chunks:
		var fronts: PackedFloat32Array = _chunks[chunk].fronts
		for at in range(0, fronts.size(), TownWalls.FRONT_STRIDE):
			var a := Vector2(fronts[at], fronts[at + 1])
			if a.distance_to(from) > best + 60.0:
				continue
			var b := Vector2(fronts[at + 2], fronts[at + 3])
			for k in int(fronts[at + 9]):
				var middle := a.lerp(b, (k + 0.5) / fronts[at + 9])
				var far := middle.distance_to(from)
				var lot := int(fronts[at + 8]) + k
				if far < best and _choices.get_pixel(lot % 512 * 2, lot / 512).g8 == ground \
						and _choices.get_pixel(lot % 512 * 2 + 1, lot / 512).b8 * 0.05 >= free:
					var along := (b - a).normalized()
					if eye_m > 0.0 and not world.town.boxes_near(middle + Vector2(-along.y, along.x) * eye_m, 1.0).is_empty():
						continue
					best = far
					out = {"middle": Vector3(middle.x, lerpf(fronts[at + 4], fronts[at + 5], (k + 0.5) / fronts[at + 9]), middle.y),
							"normal": Vector3(-along.y, 0.0, along.x), "lot": lot, "width": a.distance_to(b) / fronts[at + 9],
							"top": fronts[at + 6], "chunk": chunk}
	return out
