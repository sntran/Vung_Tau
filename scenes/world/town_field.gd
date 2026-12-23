class_name TownField
extends Node3D
## Plan 0009, phase 2 (R6, R10): the far level of the whole town. Each building
## of buildings_2019 is a box of its outline and its height, with a roof (a flat
## terrace, a metal roof, or a hip roof of tiles), from data/geo/build/town/
## (tools/geo/build.py, geodata/town.py). The boxes of a chunk of 256 m are one
## mesh with vertex colors, made in a worker thread when the view comes in the
## range of the preset (RANGES). A wall that a neighbor hides (a row of houses)
## draws only its part over the neighbor.
##
## A building that another part of the world already draws is left out: a
## model or a stand-in of the showcase (plan 0026), or a known place (plan
## 0008, R3), stands in its outline, or these parts and the parts of the
## showcase that a player walks on (its lawns and its paving) cover more than
## KEEP_OUT_SHARE of its outline (report 0009, D-0009-13). The other buildings
## in the area of the showcase keep their boxes. So a chunk that touches the
## area of the showcase waits for it.

const FOLDER := "town"
## The distance (m) to which the boxes of a chunk show, for each preset (R10).
const RANGES := {"low": 1000.0, "medium": 3500.0, "high": 5000.0, "ultra": 6000.0}
## On Low, the range when the camera is high over the ground (on a hill): from
## the top of Núi Lớn, the town is far below, and 1 km shows too little of it.
const HIGH_RANGES := {"low": 1500.0}
## The camera is high above HIGH_EYE.x m, and low again below HIGH_EYE.y m.
const HIGH_EYE := Vector2(40.0, 30.0)
## A chunk is made when the view is this much nearer than its range.
const MARGIN := 200.0
## Report 0009, D-0009-14: the boxes of the tall buildings (town/tall.json, 25 m
## or more) show to the end of the view of the camera (main.gd) on each preset.
const TALL_RANGE := 6000.0
## The tall boxes are in one mesh for each square of this many chunks on a side.
const TALL_TILE := 4
const MAX_TASKS := 2
## Each chunk has PARTS x PARTS meshes.
const PARTS := 1
const MAX_APPLY_PER_FRAME := 2
const ROOF_TERRACE := 0
const ROOF_METAL := 1
const ROOF_TILES := 2
## The part of an outline that other parts of the world cover when the box is
## left out (report 0009, D-0009-13).
const KEEP_OUT_SHARE := 0.3
## About this number of points measures the cover of an outline.
const COVER_SAMPLES := 64
## The size of a cell of the grid of the kept parts (m, keep_out_grid()).
const KEEP_OUT_CELL := 32.0
## The cell of the grid of the roofs that the count of the boxes that show uses.
const TOP_CELL := 4.0

static var range_end: float = RANGES.high
static var _low_range: float = RANGES.high
static var _high_range: float = RANGES.high

var world: VungTau
## The count of buildings in each chunk (Vector2i -> int), from the index.
var counts: Dictionary = {}
## The numbers of the boxes now: the buildings made, left out, and the triangles.
var made := 0
var left_out := 0
var triangles := 0
var _chunks: Dictionary = {}  # Vector2i -> {"state": 0 none, 1 busy, 2 done, "node": MeshInstance3D}
var _done: Array = []
var _mutex := Mutex.new()
var _tasks := 0
## The ids of the tasks of the worker threads that are not waited for yet. A
## task that runs when the game quits read the freed world ("Bad address
## index" at the end of a run of tree_budget in CI), so the field waits for
## its tasks when it leaves the tree.
var _task_ids: Array[int] = []
var _material: StandardMaterial3D
var spike_fronts: Dictionary = {}
var spike_shader: ShaderMaterial
## The parts that draw their own buildings ([outline, its box, its middle]) on
## a grid (keep_out_grid()).
var _keep_out: Dictionary = {}
## The roofs on a grid of TOP_CELL m: cell -> [the highest top, the tag of its building].
var _tops: Dictionary = {}
## The tall buildings by square of TALL_TILE chunks (town/tall.json): tile ->
## {"records", "chunks"}, and the squares that are made: tile -> {"middles", "boxes", "nodes"}.
var _tall: Dictionary = {}
var _tall_made: Dictionary = {}
## The mean color of the boxes seen from far (index.json): the far town of the ground takes it.
var far_color := Color(0.5, 0.5, 0.5)
## The cost of the tall boxes (PT-69): their triangles and their meshes (one draw call each when it shows).
var tall_triangles := 0
var tall_meshes := 0
## The shade of the street at the foot of a wall (index.json, from data/world/palette.json).
var foot_shade := 1.0
var _keep_out_ready := false
var _showcase_area := PackedVector2Array()
var _focus := Vector3.ZERO
var _applied_range := -1.0


## Sets the range of the boxes for a quality preset (Quality.apply()).
static func set_preset(preset: String) -> void:
	_low_range = float(RANGES.get(preset, RANGES.low))
	_high_range = float(HIGH_RANGES.get(preset, _low_range))
	range_end = _low_range


## Sets the range for the height of the camera (HIGH_RANGES).
static func _set_range_for_height(y: float) -> void:
	if range_end == _low_range and y > HIGH_EYE.x:
		range_end = _high_range
	elif range_end == _high_range and y < HIGH_EYE.y:
		range_end = _low_range


func setup(w: VungTau) -> bool:
	world = w
	if w.showcase:
		_showcase_area = w.showcase.outline
	var path := w.data.root.path_join(FOLDER).path_join("index.json")
	if not GeoData.has_file(path):
		return false
	var index: Variant = JSON.parse_string(GeoData.read_text(path))
	if not index is Dictionary:
		push_error("TownField: %s cannot be read." % path)
		return false
	for entry: Array in index.get("chunks", []):
		counts[Vector2i(int(entry[0]), int(entry[1]))] = int(entry[2])
	far_color = Color(str(index.get("far_color", "#808080")))
	foot_shade = float(index.get("foot_shade", 1.0))
	var tall_path := w.data.root.path_join(FOLDER).path_join("tall.json")
	var tall: Variant = JSON.parse_string(GeoData.read_text(tall_path)) if GeoData.has_file(tall_path) else null
	if tall is Dictionary:
		# One mesh for each square of TALL_TILE x TALL_TILE chunks (fewer draw calls).
		for entry: Array in tall.get("chunks", []):
			var chunk := Vector2i(int(entry[0]), int(entry[1]))
			var tile := Vector2i(floori(float(chunk.x) / TALL_TILE), floori(float(chunk.y) / TALL_TILE))
			if not _tall.has(tile):
				_tall[tile] = {"records": [], "chunks": []}
			(_tall[tile].records as Array).append_array(entry[2])
			(_tall[tile].chunks as Array).append(chunk)
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	# The colors of the palette are sRGB (as in sea_objects.gd and roadworks.gd):
	# read as linear colors, each wall shows almost white.
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.92
	var fronts_text := GeoData.read_text(w.data.root.path_join("town_fronts.json"))
	spike_fronts = JSON.parse_string(fronts_text)
	spike_shader = ShaderMaterial.new()
	spike_shader.shader = load("res://shaders/spike_facade.gdshader")
	_set_ground()
	return true


## The far town of the ground shader: the mean color of the boxes past their range.
func _set_ground() -> void:
	if world and world._ground_material:
		world._ground_material.set_shader_parameter("town_box_color", far_color)
		world._ground_material.set_shader_parameter("town_box_range", range_end)


## The chunks of the boxes in the range that are not made yet (is_settled()).
func pending() -> int:
	var n := 0
	for key: Vector2i in counts:
		if _distance_to(key) < range_end and _state(key) != 2 and _can_make(key):
			n += 1
	for key: Vector2i in _tall:
		if not _tall_made.has(key) and _tall_ready(key):
			n += 1
	return n


## Makes the boxes of each chunk in the radius at once (prepare_at()).
func prepare_at(point: Vector3, radius: float) -> void:
	_focus = point
	_read_keep_out()
	for key: Vector2i in counts:
		if _distance_to(key) < minf(radius, range_end) and _state(key) == 0 and _can_make(key):
			_chunks[key] = {"state": 1}
			_show(_build(key))
	_make_tall()


## Makes the boxes of the tall buildings that can be made (on the main
## thread: there are about 200 of them).
func _make_tall() -> void:
	for key: Vector2i in _tall:
		if _tall_made.has(key) or not _tall_ready(key):
			continue
		var result := _make(key, _tall[key].records, world.data.chunk_size * TALL_TILE)
		_tall_made[key] = {"middles": result.middles, "boxes": result.boxes, "rings": result.rings, "nodes": []}
		_tops.merge(result.tops, true)
		made += int(result.made)
		left_out += int(result.left_out)
		triangles += int(result.triangles)
		tall_triangles += int(result.triangles)
		for part: Dictionary in result.parts:
			_tall_made[key].nodes.append(_add_mesh(key, part, TALL_RANGE, "Tall"))
			tall_meshes += 1


## A square of tall boxes is made when each of its chunks can be made, and one is in TALL_RANGE.
func _tall_ready(key: Vector2i) -> bool:
	var near := false
	for chunk: Vector2i in _tall[key].chunks:
		if not _can_make(chunk):
			return false
		near = near or _distance_to(chunk) < TALL_RANGE
	return near


func _process(_delta: float) -> void:
	if world == null or counts.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	if camera:
		_focus = camera.global_position
	_set_range_for_height(_focus.y)
	if not _keep_out_ready and (world.showcase == null or world.showcase.is_built()):
		_read_keep_out()
	if _applied_range != range_end:
		apply_range()
	# Plan 0031, D19: in the start of the web build the town builds after "can
	# move" (on the web its tasks run on the main thread and took the time of
	# the start). On a computer the passes of the start build it (build_start()).
	if world.starting and GameState.web_start():
		return
	if _keep_out_ready and _tall_made.size() < _tall.size():
		_make_tall()
	_start_tasks()
	_apply_done()


func _state(key: Vector2i) -> int:
	return int(_chunks.get(key, {}).get("state", 0))


func _distance_to(key: Vector2i) -> float:
	var size := world.data.chunk_size
	var dx := maxf(maxf(key.x * size - _focus.x, _focus.x - (key.x + 1) * size), 0.0)
	var dz := maxf(maxf(key.y * size - _focus.z, _focus.z - (key.y + 1) * size), 0.0)
	return Vector2(dx, dz).length()


## A chunk that touches the area of the showcase waits until the showcase is
## built: its models and stand-ins leave out the buildings of the town there.
func _can_make(key: Vector2i) -> bool:
	if world.showcase == null or world.showcase.is_built():
		return true
	var size := world.data.chunk_size
	var rect := Rect2(key.x * size, key.y * size, size, size)
	for p: Vector2 in world.showcase.outline:
		if rect.grow(64.0).has_point(p):
			return false
	return true


## The count of the chunks of boxes that are made (plan 0031, D17: PT-37 counts
## them at the first frame).
func made_chunks() -> int:
	var n := 0
	for key: Vector2i in _chunks:
		if int(_chunks[key].get("state", 0)) == 2:
			n += 1
	return n


## True while chunks build in other threads (plan 0031, D12).
func busy() -> bool:
	return _tasks > 0


## Plan 0031, D12: one pass of the start (VungTau.starting) on a computer: the
## new tasks and all the chunks that are done. Gives the count of the chunks
## that it started or applied.
func build_start() -> int:
	if world == null or counts.is_empty():
		return 0
	var before := _tasks
	_start_tasks()
	var started := _tasks - before
	_mutex.lock()
	var ready := _done.duplicate()
	_done.clear()
	_mutex.unlock()
	for result: Dictionary in ready:
		_tasks -= 1
		_show(result)
	return started + ready.size()


func _start_tasks() -> void:
	# Each task must be waited for once (WorkerThreadPool): the done tasks now.
	var running: Array[int] = []
	for id in _task_ids:
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
		else:
			running.append(id)
	_task_ids = running
	while _tasks < MAX_TASKS:
		var best := Vector2i.ZERO
		var best_distance := INF
		for key: Vector2i in counts:
			if _state(key) != 0:
				continue
			var d := _distance_to(key)
			if d < range_end + MARGIN and d < best_distance and _can_make(key):
				best_distance = d
				best = key
		if best_distance == INF:
			return
		_chunks[best] = {"state": 1}
		_tasks += 1
		# The web build has no threads: --no-threads does the same on a computer.
		if GameState.has_arg("no-threads"):
			_task.call(best)
		else:
			_task_ids.append(WorkerThreadPool.add_task(_task.bind(best), false, "town chunk"))


func _exit_tree() -> void:
	for id in _task_ids:
		WorkerThreadPool.wait_for_task_completion(id)
	_task_ids.clear()


func _task(key: Vector2i) -> void:
	var result := _build(key)
	_mutex.lock()
	_done.append(result)
	_mutex.unlock()


func _apply_done() -> void:
	_mutex.lock()
	var ready := _done.slice(0, MAX_APPLY_PER_FRAME)
	_done = _done.slice(MAX_APPLY_PER_FRAME)
	_mutex.unlock()
	for result: Dictionary in ready:
		_tasks -= 1
		_show(result)


## The middle of the top of each box that is made (PT-68).
## Report 0009, D-0009-24: the buildings of TALL_M or more: for each,
## {"base", "top", "outline" (PackedVector2Array of x, z), "color"}.
func towers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key: Vector2i in _tall:
		for record: Array in _tall[key].records:
			var flat: Array = record[6]
			var ring := PackedVector2Array()
			for i in range(0, flat.size() - 1, 2):
				ring.append(Vector2(float(flat[i]), float(flat[i + 1])))
			out.append({"base": float(record[1]), "top": float(record[2]), "outline": ring, "color": str(record[4])})
	return out


func middles() -> PackedVector3Array:
	var out := PackedVector3Array()
	for made_parts: Dictionary in [_chunks, _tall_made]:
		for key: Vector2i in made_parts:
			out.append_array(made_parts[key].get("middles", PackedVector3Array()))
	return out


## Report 0035, D-0035-05: the boxes that the game shows (made, and not left
## out) with a part nearer than "radius" to the point (game x, z): [outline,
## base, top] each.
func boxes_near(at: Vector2, radius: float) -> Array:
	var out: Array = []
	for made_parts: Dictionary in [_chunks, _tall_made]:
		for key: Vector2i in made_parts:
			var boxes: PackedFloat32Array = made_parts[key].get("boxes", PackedFloat32Array())
			var rings: Array = made_parts[key].get("rings", [])
			for i in rings.size():
				var k := i * BOX_STRIDE
				if at.distance_to(Vector2(boxes[k], boxes[k + 1])) < radius + boxes[k + 5]:
					out.append([rings[i], boxes[k + 2], boxes[k + 3]])
	return out


func _show(result: Dictionary) -> void:
	var key: Vector2i = result.key
	_chunks[key] = {"state": 2, "middles": result.middles, "boxes": result.boxes, "rings": result.rings, "nodes": []}
	_tops.merge(result.tops, true)
	made += int(result.made)
	left_out += int(result.left_out)
	triangles += int(result.triangles)
	for part: Dictionary in result.parts:
		_chunks[key].nodes.append(_add_mesh(key, part, range_end, "Town"))
	# Report 0031, D-0031-06: only apply_range() sets _applied_range. A chunk that
	# came after a change of the preset and before _process() set it here, so
	# the range of the ground (the far town) and of the nodes before stayed old.


func _add_mesh(key: Vector2i, part: Dictionary, end: float, prefix: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.arrays)
	mesh.surface_set_material(0, spike_shader)
	var node := MeshInstance3D.new()
	node.name = "%s_%d_%d_%d" % [prefix, key.x, key.y, get_child_count()]
	node.mesh = mesh
	node.position = part.origin
	node.visibility_range_end = end
	node.visibility_range_end_margin = MARGIN * 0.5
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	# A far level casts no shadow (R10).
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	SpikeFacade.show_cells(self, part.get("cells", {}))
	return node


## Sets the range of the chunks that are made (after a change of preset).
func apply_range() -> void:
	_applied_range = range_end
	_set_ground()
	for key: Vector2i in _chunks:
		for node: MeshInstance3D in _chunks[key].get("nodes", []):
			node.visibility_range_end = range_end


## The outlines and circles of the parts that draw their own buildings.
func _read_keep_out() -> void:
	var rings: Array[PackedVector2Array] = []
	if world.places:
		for id: String in world.places.places:
			var entry: Dictionary = world.places.places[id]
			var record: Dictionary = entry.record
			var ring := PackedVector2Array()
			for p: Array in record.get("outline", []):
				ring.append(Vector2(p[0], p[1]))
			if ring.size() < 3 and record.has("position"):
				ring = _circle(Vector2(record.position[0], record.position[1]), float(entry.get("radius", 15.0)))
			if ring.size() >= 3:
				rings.append(ring)
	# Plan 0009, phase 3: the lots of the houses of World.
	if world.houses:
		for ring in world.houses.footprints:
			rings.append(ring)
	if world.data_lots:
		for ring in world.data_lots.footprints:
			rings.append(ring)
	if world.showcase and world.showcase.is_built():
		for entry: Dictionary in world.showcase.models:
			rings.append(entry.footprint)
		for entry: Dictionary in world.showcase.stand_ins:
			rings.append(entry.outline)
	var kept := []
	for ring in rings:
		var box := Rect2(ring[0], Vector2.ZERO)
		var middle := Vector2.ZERO
		for p in ring:
			box = box.expand(p)
			middle += p / ring.size()
		kept.append([ring, box, middle])
	# One assignment: a worker thread reads the old grid or the new one.
	_keep_out = keep_out_grid(kept)
	_keep_out_ready = true


## The kept parts ([outline, its box, its middle]) on a grid of KEEP_OUT_CELL
## m: {"parts": the parts, "cells": {cell: PackedInt32Array of the indices of
## the parts whose box meets the cell}}. Report 0032, D-0032-02: with the 1 440
## lots of the data, a test of each box of the town against all the kept parts
## made the town of the start 2.5 s longer.
static func keep_out_grid(kept: Array) -> Dictionary:
	var cells := {}
	for i in kept.size():
		var box: Rect2 = kept[i][1]
		for cz in range(floori(box.position.y / KEEP_OUT_CELL), floori(box.end.y / KEEP_OUT_CELL) + 1):
			for cx in range(floori(box.position.x / KEEP_OUT_CELL), floori(box.end.x / KEEP_OUT_CELL) + 1):
				var cell := Vector2i(cx, cz)
				if not cells.has(cell):
					cells[cell] = PackedInt32Array()
				var list: PackedInt32Array = cells[cell]
				list.append(i)
				cells[cell] = list
	return {"parts": kept, "cells": cells}


## The kept parts of the grid whose box meets the box (each one time, in the
## order of the list).
static func keep_out_near(grid: Dictionary, box: Rect2) -> Array:
	var cells: Dictionary = grid.get("cells", {})
	var parts: Array = grid.get("parts", [])
	var found := {}
	for cz in range(floori(box.position.y / KEEP_OUT_CELL), floori(box.end.y / KEEP_OUT_CELL) + 1):
		for cx in range(floori(box.position.x / KEEP_OUT_CELL), floori(box.end.x / KEEP_OUT_CELL) + 1):
			var cell := Vector2i(cx, cz)
			if not cells.has(cell):
				continue
			for i: int in cells[cell]:
				if not found.has(i) and (parts[i][1] as Rect2).intersects(box, true):
					found[i] = true
	var indices := found.keys()
	indices.sort()
	var near := []
	for i: int in indices:
		near.append(parts[i])
	return near


static func _circle(c: Vector2, r: float) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in 12:
		ring.append(c + Vector2.from_angle(TAU * i / 12.0) * r)
	return ring


## True when a part of the world already draws the building of this outline.
func _kept(ring: PackedVector2Array, middle: Vector2) -> bool:
	var on_walk := Callable()
	if world.showcase and _showcase_area.size() >= 3:
		on_walk = _on_walk
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	return is_left_out(ring, middle, keep_out_near(_keep_out, box), on_walk)


## True on a part of the showcase that a player walks on: a lawn, the paving,
## or a bed of its ground mask (plan 0026, R3).
func _on_walk(p: Vector2) -> bool:
	if not Geometry2D.is_point_in_polygon(p, _showcase_area):
		return false
	var c := world.showcase.ground_at(p.x, p.y)
	return c.r > 0.5 or c.g > 0.5 or c.b > 0.5


## Report 0009, D-0009-13: a box is left out when a kept part (a model, a
## stand-in, or a known place: [ring, its box, its middle]) has its middle in
## the outline, or when the kept parts and the walk (on_walk(point), when it is
## valid) cover more than KEEP_OUT_SHARE of the outline.
static func is_left_out(ring: PackedVector2Array, middle: Vector2, keep_out: Array, on_walk := Callable()) -> bool:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	var near := []
	for other: Array in keep_out:
		if (other[1] as Rect2).intersects(box, true):
			if Geometry2D.is_point_in_polygon(other[2], ring):
				return true
			near.append(other)
	if near.is_empty() and not on_walk.is_valid():
		return false
	return cover_share(ring, box, near, on_walk) > KEEP_OUT_SHARE


## The part of the outline (by about COVER_SAMPLES points on a grid) that the
## kept parts or the walk cover.
static func cover_share(ring: PackedVector2Array, box: Rect2, keep_out: Array, on_walk := Callable()) -> float:
	var step := maxf(sqrt(box.get_area() / COVER_SAMPLES), 0.25)
	var inside := 0
	var covered := 0
	var y := box.position.y + step * 0.5
	while y < box.end.y:
		var x := box.position.x + step * 0.5
		while x < box.end.x:
			var p := Vector2(x, y)
			if Geometry2D.is_point_in_polygon(p, ring):
				inside += 1
				var hit := on_walk.is_valid() and bool(on_walk.call(p))
				if not hit:
					for other: Array in keep_out:
						if (other[1] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, other[0]):
							hit = true
							break
				if hit:
					covered += 1
			x += step
		y += step
	return float(covered) / maxf(inside, 1.0)


## The cells of the grid of the roofs under an outline (at least the cell of its middle).
static func _rasterize(ring: PackedVector2Array, middle: Vector2, top: float, tag: int, tops: Dictionary) -> void:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	var cells: Array[Vector2i] = [Vector2i(floori(middle.x / TOP_CELL), floori(middle.y / TOP_CELL))]
	for cz in range(floori(box.position.y / TOP_CELL), floori(box.end.y / TOP_CELL) + 1):
		for cx in range(floori(box.position.x / TOP_CELL), floori(box.end.x / TOP_CELL) + 1):
			if Geometry2D.is_point_in_polygon(Vector2((cx + 0.5) * TOP_CELL, (cz + 0.5) * TOP_CELL), ring):
				cells.append(Vector2i(cx, cz))
	for cell in cells:
		var old: Array = tops.get(cell, [-INF, 0])
		if top > float(old[0]):
			tops[cell] = [top, tag]


## Report 0009, D-0009-18: the count of the boxes in the frame of the camera,
## nearer than max_distance, that show: a ray from the eye to the middle of the
## roof or to the middle of the box does not go under the ground or under the
## roof of another box (the grid of the roofs). The trees are not in the test.
## With "frame" (a part of the frame, from 0 to 1), only the boxes whose point
## that shows is in that part.
## The numbers of each box in the array "boxes" of a chunk: the middle (x, z), the base, the top, the tag, and the reach.
const BOX_STRIDE := 6
## boxes_seen(): the points in front of the faces, out from the wall and over the base (m).
const FACE_OUT_M := 2.5
const FACE_UP_M := 2.0


func boxes_seen(camera: Camera3D, max_distance: float, frame := Rect2(0, 0, 1, 1)) -> int:
	var eye := camera.global_position
	var size := camera.get_viewport().get_visible_rect().size
	var n := 0
	# The tall boxes show to TALL_RANGE: with the range of the preset (or more), they count to it.
	var tall_end := maxf(max_distance, TALL_RANGE) if max_distance >= range_end else max_distance
	var all_boxes: Array = []
	for key: Vector2i in _chunks:
		all_boxes.append([_chunks[key].get("boxes", PackedFloat32Array()), max_distance, _chunks[key].get("rings", [])])
	for key: Vector2i in _tall_made:
		all_boxes.append([_tall_made[key].get("boxes", PackedFloat32Array()), tall_end, _tall_made[key].get("rings", [])])
	for entry: Array in all_boxes:
		var boxes: PackedFloat32Array = entry[0]
		var end: float = entry[1]
		var rings: Array = entry[2]
		for i in range(0, boxes.size(), BOX_STRIDE):
			var base := boxes[i + 2]
			var top := boxes[i + 3]
			var roof := Vector3(boxes[i], top, boxes[i + 1])
			if eye.distance_to(roof) > end + boxes[i + 5]:
				continue
			var middle := Vector3(boxes[i], (base + top) * 0.5, boxes[i + 1])
			# Report 0009, D-0009-22: points in front of each face (FACE_OUT_M out
			# from the middle and the ends of each wall, FACE_UP_M over the base):
			# along a street of boxes, the middle of a box at the street is behind
			# the roofs of its neighbors, though its front fills a part of the frame.
			var points: Array[Vector3] = [roof, middle]
			var ring: PackedVector2Array = rings[i / BOX_STRIDE] if i / BOX_STRIDE < rings.size() else PackedVector2Array()
			var y := base + minf(FACE_UP_M, (top - base) * 0.5)
			for e in ring.size() - 1:
				var a := ring[e]
				var b := ring[e + 1]
				var along := b - a
				if along.length() < 1.0:
					continue
				var out := Vector2(along.y, -along.x).normalized()
				if out.dot(Vector2(middle.x, middle.z) - a) > 0.0:
					out = -out
				for f: float in [0.15, 0.5, 0.85]:
					var at := a.lerp(b, f) + out * FACE_OUT_M
					points.append(Vector3(at.x, y, at.y))
			var tag := int(boxes[i + 4])
			for p: Vector3 in points:
				if eye.distance_to(p) > end or not camera.is_position_in_frustum(p) or not frame.has_point(camera.unproject_position(p) / size):
					continue
				if _clear(eye, p, tag):
					n += 1
					break
	return n


## True when the ray from the eye to the point stays over the ground and over
## the roofs of the boxes (PT-68: the water of the land shows). It looks each
## "step" m near the eye, and each 1 % of the distance farther.
func clear_line(eye: Vector3, target: Vector3, step := 1.0) -> bool:
	return _clear(eye, target, -1, step)


## True when the ray from the eye to the point stays over the ground and over
## the roofs of the other boxes.
func _clear(eye: Vector3, target: Vector3, tag: int, step := 1.0) -> bool:
	var length := eye.distance_to(target)
	var d := 1.0
	while d < length - 1.0:
		var p := eye.lerp(target, d / length)
		var cell := Vector2i(floori(p.x / TOP_CELL), floori(p.z / TOP_CELL))
		var roof: Array = _tops.get(cell, [-INF, 0])
		if int(roof[1]) == tag:
			pass
		elif p.y < float(roof[0]) or p.y < world.ground_height(p.x, p.z):
			return false
		d += clampf(d * 0.01, step, maxf(step, TOP_CELL))
	return true


## Runs in a worker thread (or at once in prepare_at()): the mesh arrays of the
## boxes of a chunk.
func _build(key: Vector2i) -> Dictionary:
	var path := world.data.root.path_join(FOLDER).path_join("%d_%d.json" % [key.x, key.y])
	var parsed: Variant = JSON.parse_string(GeoData.read_text(path))
	return _make(key, parsed.get("buildings", []) if parsed is Dictionary else [])


## The mesh arrays of the boxes of these records of a chunk.
func _make(key: Vector2i, records: Array, cell_m := 0.0) -> Dictionary:
	var result := {"key": key, "parts": [], "made": 0, "left_out": 0, "triangles": 0, "middles": PackedVector3Array(),
			"boxes": PackedFloat32Array(), "rings": [], "tops": {}}
	# PARTS x PARTS parts of a chunk (one part: four parts of 128 m saved few
	# triangles for many draw calls in S5 of PT-73). cell_m: a larger cell (the tall boxes).
	var size := cell_m if cell_m > 0.0 else world.data.chunk_size
	var part_m := size / PARTS
	var parts := []
	for i in PARTS * PARTS:
		parts.append({"verts": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(),
				"uv": PackedVector2Array(), "uv2": PackedVector2Array(), "cells": {}})
	for b: Array in records:
		var flat: Array = b[6]
		var ring := PackedVector2Array()
		for i in range(0, flat.size(), 2):
			ring.append(Vector2(flat[i], flat[i + 1]))
		if ring.size() < 3:
			continue
		var middle := Vector2.ZERO
		for p in ring:
			middle += p / ring.size()
		if _kept(ring, middle):
			result.left_out += 1
			continue
		var px := clampi(int(floor((middle.x - key.x * size) / part_m)), 0, PARTS - 1)
		var pz := clampi(int(floor((middle.y - key.y * size) / part_m)), 0, PARTS - 1)
		var part: Dictionary = parts[pz * PARTS + px]
		var verts: PackedVector3Array = part.verts
		var normals: PackedVector3Array = part.normals
		var colors: PackedColorArray = part.colors
		var base := float(b[1])
		var top := float(b[2])
		var roof := int(b[3])
		var wall := Color(str(b[4]))
		var roof_color := Color(str(b[5]))
		var hidden: Array = b[7]
		var front_edges := {}
		for fe: Array in spike_fronts.get(str(b[0]), []):
			front_edges[int(fe[0])] = int(fe[1])
		var uva: PackedVector2Array = part.uv
		var uvb: PackedVector2Array = part.uv2
		SpikeFacade.walls(ring, hidden, base, top, wall, verts, normals, colors, uva, uvb, foot_shade, front_edges, str(b[0]).hash(), part.cells, cell_m > 0.0)
		match roof:
			ROOF_TILES:
				_hip(ring, top, float(b[8]) if b.size() > 8 else 1.5, roof_color, verts, normals, colors)
			_:
				# A terrace and a metal roof are flat from far: only their colors differ.
				_cap(ring, top, roof_color, verts, normals, colors)
		# (The packed arrays are copies: put them back, AGENTS.md section 5.)
		part.verts = verts
		part.normals = normals
		part.colors = colors
		var fill := PackedVector2Array()
		fill.resize(verts.size() - uva.size())
		fill.fill(Vector2(-1.0, -1.0))
		uva.append_array(fill)
		part.uv = uva
		uvb.append_array(fill)
		part.uv2 = uvb
		result.made += 1
		result.middles.append(Vector3(middle.x, top, middle.y))
		# 24 bits: a float of 32 bits keeps it exactly.
		var tag := str(b[0]).hash() & 0xFFFFFF
		# The reach of the outline from its middle (boxes_seen(): the face toward the eye).
		var reach := 0.0
		for p in ring:
			reach = maxf(reach, p.distance_to(middle))
		var boxes: PackedFloat32Array = result.boxes
		boxes.append_array(PackedFloat32Array([middle.x, middle.y, base, top, tag, reach]))
		(result.rings as Array).append(ring)
		result.boxes = boxes
		_rasterize(ring, middle, top, tag, result.tops)
	result.parts = []
	for i in parts.size():
		var part: Dictionary = parts[i]
		var verts: PackedVector3Array = part.verts
		if verts.is_empty():
			continue
		# The mesh is at the middle of its part: a visibility range is measured
		# from the origin of the node.
		var origin := Vector3(key.x * size + (i % PARTS + 0.5) * part_m, 0.0, key.y * size + (i / PARTS + 0.5) * part_m)
		for v in verts.size():
			verts[v] -= origin
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = part.normals
		arrays[Mesh.ARRAY_COLOR] = part.colors
		arrays[Mesh.ARRAY_TEX_UV] = part.uv
		arrays[Mesh.ARRAY_TEX_UV2] = part.uv2
		result.parts.append({"origin": origin, "arrays": arrays, "cells": part.cells})
		result.triangles += verts.size() / 3
	return result


## The ring is counterclockwise on the map (x east, y north), so in the game
## (x, z = -north) it is clockwise seen from above. The front of a face has its
## corners clockwise seen from outside (AGENTS.md, section 5f).
static func _walls(ring: PackedVector2Array, hidden: Array, base: float, top: float, color: Color,
		verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, foot_shade := 1.0) -> void:
	var n := ring.size()
	for e in n:
		var a := ring[e]
		var c := ring[(e + 1) % n]
		var bottom := maxf(base, float(hidden[e]) if e < hidden.size() else base)
		if bottom >= top - 0.05:
			continue
		var edge := c - a
		if edge.length() < 0.05:
			continue
		var normal := Vector3(-edge.y, 0.0, edge.x).normalized()
		var a0 := Vector3(a.x, bottom, a.y)
		var a1 := Vector3(a.x, top, a.y)
		var c0 := Vector3(c.x, bottom, c.y)
		var c1 := Vector3(c.x, top, c.y)
		# The shade of the street at the foot of a wall from the street (not over a neighbor).
		var foot := color * Color(foot_shade, foot_shade, foot_shade, 1.0) if bottom <= base + 0.05 else color
		for p: Array in [[a0, foot], [a1, color], [c1, color], [a0, foot], [c1, color], [c0, foot]]:
			verts.append(p[0])
			normals.append(normal)
			colors.append(p[1])


static func _tri(p: Vector3, q: Vector3, r: Vector3, normal: Vector3, color: Color,
		verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray) -> void:
	# The order of the corners: clockwise seen from the side of the normal.
	if (q - p).cross(r - p).dot(normal) > 0.0:
		var t := q
		q = r
		r = t
	verts.append_array([p, q, r])
	normals.append_array([normal, normal, normal])
	colors.append_array([color, color, color])


static func _cap(ring: PackedVector2Array, y: float, color: Color,
		verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray) -> void:
	var indices := Geometry2D.triangulate_polygon(ring)
	for i in range(0, indices.size(), 3):
		var p := ring[indices[i]]
		var q := ring[indices[i + 1]]
		var r := ring[indices[i + 2]]
		_tri(Vector3(p.x, y, p.y), Vector3(q.x, y, q.y), Vector3(r.x, y, r.y), Vector3.UP, color, verts, normals, colors)


## A hip roof: a rectangle has a ridge along its long side; another outline a
## point over its middle.
static func _hip(ring: PackedVector2Array, top: float, rise: float, color: Color,
		verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray) -> void:
	var middle := Vector2.ZERO
	for p in ring:
		middle += p / ring.size()
	var ridge := [middle, middle]
	if ring.size() == 4:
		var long_axis := ring[1] - ring[0]
		var short := (ring[2] - ring[1]).length()
		if long_axis.length() < short:
			long_axis = ring[2] - ring[1]
			short = (ring[1] - ring[0]).length()
		var half := maxf(long_axis.length() * 0.5 - short * 0.5, 0.0)
		ridge = [middle - long_axis.normalized() * half, middle + long_axis.normalized() * half]
	var n := ring.size()
	for e in n:
		var a := ring[e]
		var c := ring[(e + 1) % n]
		# The nearer end of the ridge to this side.
		var mid := (a + c) * 0.5
		var r0: Vector2 = ridge[0]
		var r1: Vector2 = ridge[1]
		var pa := Vector3(a.x, top, a.y)
		var pc := Vector3(c.x, top, c.y)
		var q0 := Vector3(r0.x, top + rise, r0.y)
		var q1 := Vector3(r1.x, top + rise, r1.y)
		var normal := (pc - pa).cross(q0 - pa)
		if normal.y < 0.0:
			normal = -normal
		if r0.distance_to(r1) < 0.05 or absf((c - a).normalized().dot((r1 - r0).normalized())) < 0.7:
			var q := q0 if mid.distance_to(r0) <= mid.distance_to(r1) else q1
			normal = (pc - pa).cross(q - pa)
			if normal.y < 0.0:
				normal = -normal
			_tri(pa, pc, q, normal.normalized(), color, verts, normals, colors)
		else:
			# A long side: a trapezoid to the whole ridge.
			var near_a := q0 if a.distance_to(r0) <= a.distance_to(r1) else q1
			var near_c := q1 if near_a == q0 else q0
			normal = (pc - pa).cross(near_a - pa)
			if normal.y < 0.0:
				normal = -normal
			_tri(pa, pc, near_c, normal.normalized(), color, verts, normals, colors)
			_tri(pa, near_c, near_a, normal.normalized(), color, verts, normals, colors)
