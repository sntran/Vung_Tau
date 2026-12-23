class_name DataLots
extends Node3D
## The houses of the streets of the old center from the data of 2019
## (data/geo/build/lots.json, tools/city/lots.py), next to the houses of World
## of plan 0009 (StreetHouses). They are the default look of the Vũng Tàu world
## (plan 0032, Q3). With the argument --look=old (on the web, the URL parameter
## look=old), the game shows the boxes of the town in their place, with no
## poles and no traffic.
##
## Each lot has its own house of the house kit (TubeHouse, plan 0004): its
## width, depth, and height come from the data, and its front from the rules of
## the kit with the id of the lot as the seed. The streets are in pieces of
## about 150 m. The game builds the houses of a piece when the camera comes
## nearer than BUILD_RANGE, one side of a piece after the other, and frees them
## past FREE_RANGE. The build of a side goes in steps of at most STEP_MS in a
## frame (a house in each step, then each merged mesh), and the side shows
## when all its steps are done. While the world builds its start, the steps
## take VungTau.lots_time_ms() of a frame (VungTau.builds_start()); the first frame
## does not wait for them, and the start waits only for the near houses
## (pending_near()). A house keeps its own nodes (its solid body, its shutter,
## its sign, its lamps) only near the camera (detail_range()); farther it is
## only in the merged meshes, the parts, and the occluder of its side
## (report 0032, D-0032-02: the 538 houses near Ba Cu had 21 000 nodes and
## made the first frame 10 s later). From far, each lot is a box in the color of its paint (in tiles
## of FAR_TILE m); the boxes go away nearer than NEAR_RANGE, where the houses
## show. A sidewalk with a curb goes from the road to the front of the houses.
## The town leaves out its boxes under the lots (footprints), and the street
## trees leave out the lots (has_lot_at()).

const FILE := "lots.json"
## outside_point(): the gap out of a lot (m), and the most lots to go out of.
const OUTSIDE_GAP := 0.05
const OUTSIDE_TRIES := 3
## on_line(): the distance between two looks (m).
const LINE_STEP := 2.0
const TubeHouseScene := preload("res://scenes/world/tube_house.tscn")
## The far boxes go away nearer than this (m); the houses show to it.
const NEAR_RANGE := 75.0
## The merged meshes of a part of a side (HouseMerge.CHUNK long) show to this
## distance of their middle (m): their nearest point can be a half chunk nearer.
const MERGED_RANGE := NEAR_RANGE + 30.0
## The game builds the houses of a piece nearer than this (m), and frees them past FREE_RANGE.
const BUILD_RANGE := 170.0
const FREE_RANGE := 260.0
## The time between two looks at the distances (s).
const CHECK_TIME := 0.25
## The time of the build of the houses in a frame (ms): the game does the next
## step of a side only before this time.
const STEP_MS := 4.0
## Report 0009, D-0009-30: on Low the boxes come nearer, and the merged houses
## and their small parts end nearer (ranges_for()). With the ranges of the
## other presets the houses drew up to 116 000 triangles of a frame of the ride
## on Ba Cu, and the frame was over the budget of Low (PT-69: 300 000).
const LOW_NEAR_RANGE := 55.0
const LOW_SMALL_RANGE := 30.0
## Report 0035, D-0035-05: on Low the repeated parts (HouseParts: the bars of the
## rails, the balusters, the pots) end at this distance (m), not at
## HouseParts.VISIBLE_RANGE. With the 12 m of Ba Cu, the ride came to 300 042 of
## 300 000 triangles, and the parts made up to 20 000 of them.
const LOW_PARTS_RANGE := 45.0
## The size of a tile of the far boxes and of the sidewalks (m).
const FAR_TILE := 256.0
## The sidewalks show to this distance of the middle of their tile (m).
const SIDEWALK_RANGE := 450.0
## The top of the sidewalk over the ground (m).
const SIDEWALK_HEIGHT := 0.16
const SIDEWALK_COLOR := Color("#958D80")
## The range of the small parts of the houses, which the merge does not take (m).
const SMALL_RANGE := 45.0
## Report 0032, D-0032-02: a house gets its own nodes nearer than the end of
## its small parts and this margin (m), and loses them past detail_range() and
## DETAIL_KEEP, so that a house at the edge is not built and freed again and again.
const DETAIL_MARGIN := 15.0
const DETAIL_KEEP := 10.0
## The faces of a box of an occluder: the corners are 0 to 7, with x in bit 0,
## y in bit 1, and z in bit 2.
const BOX_FACES := [[0, 2, 6, 4], [1, 5, 7, 3], [0, 4, 5, 1], [2, 3, 7, 6], [0, 1, 3, 2], [4, 6, 7, 5]]
## A shop is open from OPEN_FROM to OPEN_TO (minutes of the day).
const OPEN_FROM := 6 * 60 + 30
const OPEN_TO := 21 * 60 + 30
const CURB_COLOR := Color("#C9C6BD")
const ROOF_COLOR := Color("#8C8A84")
## The step along the street of the sidewalk (m).
const SIDEWALK_STEP := 2.0
## The far box is this much smaller than its lot (m): it stays in the house.
const FAR_INSET := 0.2
## The size of a cell of the lookup of the lots (m).
const LOOKUP_CELL := 20.0

## The pieces of the file: {id, name, line, sides: {side: [lots]}, middle,
## radius, built: {side: Node3D}}.
var pieces: Array[Dictionary] = []
## All the lots.
var lots: Array[Dictionary] = []
## The outline of each lot (game x, z): the town leaves out its boxes there.
var footprints: Array[PackedVector2Array] = []
## The houses that have their own nodes now (near the camera), by "Lot_" and
## the id of the lot.
var houses: Dictionary = {}
## The number of the sides of pieces that the game built, the most time of the
## build of one (ms, all its steps), and the most time of the build in one frame (ms).
var sides_built := 0
var slowest_side_ms := 0.0
var slowest_frame_ms := 0.0
## The asphalt of the roads near the streets, only in setup().
var _roads: RoadCut = null
## The side that the game builds now, in steps: {piece, side, group, parts,
## merge, row, lots, next, occluder_vertices, occluder_indices, work_usec}, or {}.
var _job: Dictionary = {}
## The sides to build, the nearest first: [[piece, side]].
var _wanted: Array = []
## The lots whose houses get their nodes again: [[distance, piece, side, lot]],
## the nearest last.
var _details: Array = []
## The camera (x, z) at the last look at the distances.
var _eye := Vector2.INF
var _lookup: Dictionary = {}
## The box of each footprint (PT-94: lot_at() tests the box first).
var _boxes: Array[Rect2] = []
var _world: VungTau
var _wait := 0.0
var _first := true
## The tiles of the far boxes and of the sidewalks until they show after the
## first frame: [far tiles, sidewalk tiles], or [].
var _later: Array = []


func _exit_tree() -> void:
	# The houses of a side that the build did not add yet are not in the tree.
	# Free them, or they keep their materials after the game stops.
	if not _job.is_empty():
		var row: Array[TubeHouse] = _job.row
		for i in range(_job.next, row.size()):
			row[i].free()
		_job = {}
	HouseMerge.clear_cache()
	HouseMaterials.clear_cache()


## The ranges of a quality preset: (the start of the far boxes, the end of the
## merged houses, the end of the small parts), in meters.
static func ranges_for(preset: String) -> Vector3:
	if preset == "low":
		return Vector3(LOW_NEAR_RANGE, LOW_NEAR_RANGE + (MERGED_RANGE - NEAR_RANGE), LOW_SMALL_RANGE)
	return Vector3(NEAR_RANGE, MERGED_RANGE, SMALL_RANGE)


## The end of the repeated parts of the houses (HouseParts) on a quality preset (m).
static func parts_range(preset: String) -> float:
	return LOW_PARTS_RANGE if preset == "low" else HouseParts.VISIBLE_RANGE


## True when the world shows the houses of the data: always, but not with --look=old.
static func wanted() -> bool:
	return GameState.arg_value("look") != "old"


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
	var far_tiles := {}
	var walk_tiles := {}
	_roads = RoadCut.new()
	_roads.add_chunks(w.data, chunks_of(parsed.get("streets", []), w.data))
	for street: Dictionary in parsed.get("streets", []):
		var piece := _read_piece(street)
		if piece.is_empty():
			continue
		pieces.append(piece)
		for side: String in piece.sides:
			_add_far_boxes(far_tiles, piece.sides[side])
		for sidewalk: Dictionary in street.get("sidewalks", []):
			_add_sidewalk(walk_tiles, sidewalk, piece.line, own_ways(street))
	_roads = null
	_later = [far_tiles, walk_tiles]
	RenderingServer.frame_post_draw.connect(_after_first_draw, CONNECT_ONE_SHOT)
	return true


## The chunks of the ground with the lines of the streets.
static func chunks_of(streets: Array, data: GeoData) -> Array:
	var keys := {}
	for street: Dictionary in streets:
		for p: Array in street.get("line", []):
			keys[data.chunk_of(float(p[0]), float(p[1]))] = true
	return keys.keys()


## The ids of the ways of a street.
static func own_ways(street: Dictionary) -> Dictionary:
	var ways := {}
	for id: float in street.get("ways", []):
		ways[int(id)] = true
	return ways


## Report 0032, D-0032-02 (CI run of 2eec53dc): the far boxes and the
## sidewalks show after the first frame. The fade of the far boxes is a shader
## that the houses of today do not have. With no cache of the driver, the
## pipelines of the look of the data made the first frame 41 % later in CI
## (20.9 s and 14.8 s; in my workspace with no caches 19.6 s and 13.6 s).
func _after_first_draw() -> void:
	_show_later.call_deferred()


func _show_later() -> void:
	if _later.is_empty() or not is_inside_tree():
		return
	_commit_far_boxes(_later[0])
	_commit_sidewalks(_later[1])
	_later = []


## Reads a piece: the line, the lots of each side with their ground height,
## paint, and outline.
func _read_piece(street: Dictionary) -> Dictionary:
	var line := PackedVector2Array()
	for p: Array in street.get("line", []):
		line.append(Vector2(p[0], p[1]))
	if line.size() < 2:
		return {}
	var middle := Vector2.ZERO
	for p in line:
		middle += p / line.size()
	var radius := 0.0
	for p in line:
		radius = maxf(radius, p.distance_to(middle))
	var sides := {}
	for side: String in ["left", "right"]:
		var side_lots: Array = street.lots.filter(func(l: Dictionary) -> bool: return l.side == side)
		if side_lots.is_empty():
			continue
		side_lots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.s) < float(b.s))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(str(street.id) + side)
		var paints := HousePalette.row(side_lots.size(), rng, "street")
		for i in side_lots.size():
			var lot: Dictionary = side_lots[i]
			lot["base"] = _world.ground_height(float(lot.front[0]), float(lot.front[1]))
			lot["paint"] = paints[i]
			var ring := PackedVector2Array()
			for p: Array in lot.outline:
				ring.append(Vector2(p[0], p[1]))
			lot["ring"] = ring
			_add_lookup(lots.size(), ring)
			footprints.append(ring)
			lots.append(lot)
		sides[side] = side_lots
	return {"id": str(street.id), "name": str(street.get("name", "")), "line": line, "sides": sides,
			"middle": middle, "radius": radius + 30.0, "built": {}}


func _process(delta: float) -> void:
	if _has_work():
		var started := Time.get_ticks_usec()
		var budget := _frame_ms() * 1000.0
		while _has_work() and Time.get_ticks_usec() - started < budget:
			_next_work()
		slowest_frame_ms = maxf(slowest_frame_ms, (Time.get_ticks_usec() - started) / 1000.0)
	_wait -= delta
	if _wait > 0.0 and not _first:
		return
	_wait = CHECK_TIME
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_first = false
	_look(Vector2(camera.global_position.x, camera.global_position.z))


## Looks at the distances from a point: frees the far sides, and lists the
## sides to build and the houses that get their nodes.
func _look(eye: Vector2) -> void:
	_eye = eye
	var wanted: Array = []
	for piece: Dictionary in pieces:
		var distance := _piece_distance(piece, eye)
		for side: String in piece.sides:
			var built: bool = piece.built.has(side)
			if distance > FREE_RANGE and built:
				_free_side(piece, side)
			elif distance < BUILD_RANGE and not built:
				wanted.append([distance, piece, side])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_wanted = wanted.map(func(entry: Array) -> Array: return [entry[1], entry[2]])
	_update_details()


func _has_work() -> bool:
	return not _details.is_empty() or not _job.is_empty() or not _wanted.is_empty()


## The next step of the work: the nodes of a near house, a step of the side that
## builds, or the start of the next side.
func _next_work() -> void:
	if not _details.is_empty():
		_build_detail(_details.pop_back())
	elif not _job.is_empty():
		_step()
	elif not _wanted.is_empty():
		var next: Array = _wanted.pop_front()
		if not (next[0] as Dictionary).built.has(next[1]):
			_start_side(next[0], next[1])


## The time of the build in a frame (ms): STEP_MS, or the time of the start that
## is left in the frame while the world builds its start (plan 0031, D12).
func _frame_ms() -> float:
	if _world != null and _world.builds_start():
		return _world.lots_time_ms()
	return STEP_MS


## The distance from a point to the nearest part of a piece (m).
static func _piece_distance(piece: Dictionary, point: Vector2) -> float:
	return maxf(point.distance_to(piece.middle) - float(piece.radius), 0.0)


## The distance from the camera within which a house has its own nodes (m).
static func detail_range() -> float:
	return ranges_for(WorldModel.preset).z + DETAIL_MARGIN


## Report 0032, D-0032-02: the houses nearer than detail_range() to the camera
## get their nodes (_details), and the houses farther than detail_range() and
## DETAIL_KEEP lose them. The side that builds now gives its houses their
## nodes in _step().
func _update_details() -> void:
	var reach := detail_range()
	for key: String in houses.keys():
		var house: TubeHouse = houses[key]
		if not is_instance_valid(house):
			houses.erase(key)
			continue
		if _eye.distance_to(Vector2(house.global_position.x, house.global_position.z)) > reach + DETAIL_KEEP:
			house.queue_free()
			houses.erase(key)
	_details.clear()
	var job_group: Node = null if _job.is_empty() else _job.group
	for piece: Dictionary in pieces:
		if _piece_distance(piece, _eye) > reach:
			continue
		for side: String in piece.built:
			if piece.built[side] == job_group:
				continue
			for lot: Dictionary in piece.sides[side]:
				var distance := _eye.distance_to(Vector2(lot.front[0], lot.front[1]))
				if distance < reach and not houses.has("Lot_%s" % lot.id):
					_details.append([distance, piece, side, lot])
	_details.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])


## Builds the house of a lot of a built side again, with only its own nodes:
## its main meshes are in the merged meshes of the side, its small parts in the
## parts of the side, and its occluder in the occluder of the side.
func _build_detail(entry: Array) -> void:
	var piece: Dictionary = entry[1]
	var side: String = entry[2]
	var lot: Dictionary = entry[3]
	var key := "Lot_%s" % lot.id
	if houses.has(key) or not piece.built.has(side) or not lot.has("at"):
		return
	var house := _make_house(lot, lot.paint)
	house.transform = lot.at
	house.left_neighbor_height = lot.left_height
	house.right_neighbor_height = lot.right_height
	house.own_occluder = false
	house.merged = true
	# The parts of the side have the small parts of this house already.
	var parts := HouseParts.new()
	house.parts = parts
	(piece.built[side] as Node3D).add_child(house)
	house.parts = null
	parts.free()
	_set_range(house)
	houses[key] = house


## The number of the lots in the built sides (their houses are in the merged
## meshes of the side).
func built_count() -> int:
	var count := 0
	for piece: Dictionary in pieces:
		for side: String in piece.built:
			count += (piece.sides[side] as Array).size()
	return count


## The number of the builds that wait near the camera: the sides within
## BUILD_RANGE that are not built, the side that builds now, and the near
## houses with no nodes (pending_near()).
func pending() -> int:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return 0 if _job.is_empty() else 1
	return pending_near(Vector2(camera.global_position.x, camera.global_position.z), BUILD_RANGE)


## The number of the builds that wait within the distance of a point: the
## far boxes and the sidewalks until they show, the sides that are not built,
## the side that builds now, and the houses with no nodes nearer than the end
## of their small parts. The builds go by the
## camera, and the camera is less than DETAIL_MARGIN from the point.
func pending_near(point: Vector2, distance: float) -> int:
	var count := (0 if _job.is_empty() else 1) + (0 if _later.is_empty() else 1)
	var reach := minf(distance, ranges_for(WorldModel.preset).z)
	var job_group: Node = null if _job.is_empty() else _job.group
	for piece: Dictionary in pieces:
		var to_piece := _piece_distance(piece, point)
		if to_piece >= minf(distance, BUILD_RANGE):
			continue
		for side: String in piece.sides:
			if not piece.built.has(side):
				count += 1
			elif to_piece < reach and piece.built[side] != job_group:
				for lot: Dictionary in piece.sides[side]:
					if point.distance_to(Vector2(lot.front[0], lot.front[1])) < reach and not houses.has("Lot_%s" % lot.id):
						count += 1
	return count


## Builds the houses of all the pieces near a point now (for the start of the
## game and for the play tests).
func build_near(x: float, z: float) -> void:
	_eye = Vector2(x, z)
	while not _job.is_empty():
		_step()
	for piece: Dictionary in pieces:
		if _piece_distance(piece, _eye) < BUILD_RANGE:
			for side: String in piece.sides:
				if not piece.built.has(side):
					_build_side(piece, side)
	_update_details()
	while not _details.is_empty():
		_build_detail(_details.pop_back())


## Builds the houses of one side of a piece now (all the steps).
func _build_side(piece: Dictionary, side: String) -> void:
	_start_side(piece, side)
	while not _job.is_empty():
		_step()


## Starts the build of the houses of one side of a piece. They share one
## HouseParts; the group turns so that its x runs along the street (the parts
## are in chunks along x). The group is hidden until the last step.
func _start_side(piece: Dictionary, side: String) -> void:
	var started := Time.get_ticks_usec()
	var side_lots: Array = piece.sides[side]
	var line: PackedVector2Array = piece.line
	var group := Node3D.new()
	group.name = "%s_%s" % [piece.id, side]
	var along := (line[line.size() - 1] - line[0]).normalized()
	group.transform = Transform3D(Basis(Vector3.UP, atan2(-along.y, along.x)), Vector3(line[0].x, 0.0, line[0].y))
	group.visible = false
	add_child(group)
	var parts := HouseParts.new()
	parts.name = "HouseParts"
	parts.visible_range = parts_range(WorldModel.preset)
	group.add_child(parts)
	var row: Array[TubeHouse] = []
	var by_id := {}
	for lot: Dictionary in side_lots:
		var house := _make_house(lot, lot.paint)
		house.parts = parts
		house.own_occluder = false
		var at := Transform3D(Basis(Vector3.UP, deg_to_rad(float(lot.yaw))), Vector3(lot.front[0], lot.base, lot.front[1]))
		house.transform = group.transform.affine_inverse() * at
		row.append(house)
		by_id[lot.id] = house
	# The side walls over a shorter neighbor are bare (plan 0004, R9). The
	# left of a house is its -x.
	for lot: Dictionary in side_lots:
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
		# For the build of its nodes again near the camera (_build_detail()).
		lot["at"] = house.transform
		lot["left_height"] = house.left_neighbor_height
		lot["right_height"] = house.right_neighbor_height
	# One mesh for each material and each part of the side (HouseMerge): the
	# web build has room for the values of about 50 houses of the kit, and each
	# mesh of a house is a draw call.
	piece.built[side] = group
	_job = {"piece": piece, "side": side, "group": group, "parts": parts, "merge": HouseMerge.new(), "row": row,
			"lots": side_lots, "next": 0, "occluder_vertices": PackedVector3Array(),
			"occluder_indices": PackedInt32Array(), "work_usec": Time.get_ticks_usec() - started}


## One step of the build of the side of _job: the next house, or the merge
## when all the houses are built.
func _step() -> void:
	var started := Time.get_ticks_usec()
	var row: Array[TubeHouse] = _job.row
	var group: Node3D = _job.group
	if _job.next < row.size():
		var house := row[_job.next]
		var lot: Dictionary = _job.lots[_job.next]
		_job.next += 1
		group.add_child(house)
		(_job.merge as HouseMerge).add(house)
		_add_occluder(_job, house)
		# Report 0032, D-0032-02: a house far from the camera is only in the
		# merged meshes, the parts, and the occluder of the side.
		if _eye.distance_to(Vector2(lot.front[0], lot.front[1])) < detail_range():
			_set_range(house)
			houses["Lot_%s" % lot.id] = house
		else:
			house.free()
		_job.work_usec += Time.get_ticks_usec() - started
		return
	# Then the merged meshes, one in each step.
	var node := (_job.merge as HouseMerge).commit_next(group)
	if node != null:
		node.visibility_range_end = ranges_for(WorldModel.preset).y
		node.visibility_range_end_margin = 5.0
		_job.work_usec += Time.get_ticks_usec() - started
		return
	(_job.parts as HouseParts).commit()
	_commit_occluder(_job)
	group.visible = true
	sides_built += 1
	slowest_side_ms = maxf(slowest_side_ms, (_job.work_usec + Time.get_ticks_usec() - started) / 1000.0)
	_job = {}


func _free_side(piece: Dictionary, side: String) -> void:
	var group: Node3D = piece.built[side]
	if not _job.is_empty() and _job.group == group:
		# The houses that the build did not add yet are not in the tree.
		var row: Array[TubeHouse] = _job.row
		for i in range(_job.next, row.size()):
			row[i].free()
		_job = {}
	for lot: Dictionary in piece.sides[side]:
		houses.erase("Lot_%s" % lot.id)
		lot.erase("at")
	group.queue_free()
	piece.built.erase(side)


## Adds the box of the occluder of a house to the occluder of its side.
func _add_occluder(job: Dictionary, house: TubeHouse) -> void:
	var box := house.occluder_box()
	if box.size == Vector3.ZERO:
		return
	var vertices: PackedVector3Array = job.occluder_vertices
	var indices: PackedInt32Array = job.occluder_indices
	var start := vertices.size()
	for i in 8:
		var corner := box.position + box.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
		vertices.append(house.transform * corner)
	for face: Array in BOX_FACES:
		for k: int in [0, 1, 2, 0, 2, 3]:
			indices.append(start + int(face[k]))
	job.occluder_vertices = vertices
	job.occluder_indices = indices


## One occluder for all the houses of the side (a node for each house was 538
## nodes near Ba Cu).
func _commit_occluder(job: Dictionary) -> void:
	var vertices: PackedVector3Array = job.occluder_vertices
	if vertices.is_empty():
		return
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(vertices, job.occluder_indices)
	var occluder := OccluderInstance3D.new()
	occluder.name = "Occluders"
	occluder.occluder = shape
	(job.group as Node3D).add_child(occluder)


## The other parts of a house (the shutter, the signs, the lamps, the room of
## a shop) show only near, with no shadow: each is a draw call.
func _set_range(node: Node) -> void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).visibility_range_end = ranges_for(WorldModel.preset).z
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


## The height of the top of the house of a lot over its base, as
## TubeHouse.top_height() gives it (with no house).
static func _top(lot: Dictionary) -> float:
	var roof := str(lot.roof)
	return int(lot.floors) * float(lot.floor_height) + (1.0 if roof == "flat" else 0.45) \
			+ (1.6 if roof == "tiles" else 0.0)


static func _tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / FAR_TILE), floori(p.y / FAR_TILE))


static func _tile_tool(tiles: Dictionary, key: Vector2i) -> SurfaceTool:
	if not tiles.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tiles[key] = tool
	return tiles[key]


## Adds a box for each lot to the tile of its middle: the walls in the paint,
## a flat grey roof. The positions are from the middle of the tile.
func _add_far_boxes(tiles: Dictionary, side_lots: Array) -> void:
	for lot: Dictionary in side_lots:
		var ring: PackedVector2Array = lot.ring
		var middle := Vector2.ZERO
		for p in ring:
			middle += p / ring.size()
		var key := _tile_of(middle)
		var origin := (Vector2(key) + Vector2(0.5, 0.5)) * FAR_TILE
		var tool := _tile_tool(tiles, key)
		var base := float(lot.base)
		var top := base + _top(lot) - 0.1
		var pts: Array[Vector3] = []
		for p in ring:
			var q := p + (middle - p).normalized() * FAR_INSET - origin
			pts.append(Vector3(q.x, 0.0, q.y))
		# Each wall faces out: the ring turns one way or the other.
		var area := 0.0
		for e in pts.size():
			area += pts[e].x * pts[(e + 1) % pts.size()].z - pts[(e + 1) % pts.size()].x * pts[e].z
		if area > 0.0:
			pts.reverse()
		var paint: Color = lot.paint.color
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


func _commit_far_boxes(tiles: Dictionary) -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.92
	# Nearer than NEAR_RANGE the houses show, and the boxes go (each pixel).
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	var near_range := ranges_for(WorldModel.preset).x
	material.distance_fade_min_distance = near_range - 4.0
	material.distance_fade_max_distance = near_range + 4.0
	for key: Vector2i in tiles:
		var tool: SurfaceTool = tiles[key]
		tool.generate_normals()
		var node := MeshInstance3D.new()
		node.name = "Far_%d_%d" % [key.x, key.y]
		node.mesh = tool.commit()
		node.material_override = material
		node.position = Vector3((key.x + 0.5) * FAR_TILE, 0.0, (key.y + 0.5) * FAR_TILE)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = TownField.range_end
		add_child(node)


## Adds the sidewalk of one side of a piece to its tile: a strip from the road
## to the front line of the houses, SIDEWALK_HEIGHT over the ground, with a curb
## face. The strip stops at the asphalt of the other roads, with a curb there
## too (report 0035, D-0035-08). Only a look: the player walks over it on the
## ground (the curb is low).
func _add_sidewalk(tiles: Dictionary, sidewalk: Dictionary, line: PackedVector2Array, own: Dictionary) -> void:
	var steps := sidewalk_steps(line, sidewalk, _roads, own)
	if steps.is_empty():
		return
	var middle: PackedVector2Array = steps[steps.size() / 2].corners
	var key := _tile_of(middle[0])
	var origin := (Vector2(key) + Vector2(0.5, 0.5)) * FAR_TILE
	var center := Vector3(origin.x, 0.0, origin.y)
	var tool := _tile_tool(tiles, key)
	for step: Dictionary in steps:
		# The top of the strip at its four corners: edge, edge, front, front.
		var corners: PackedVector2Array = step.corners
		var tops: Array[Vector3] = []
		for k in 2:
			tops.append(_on_ground(corners[k], SIDEWALK_HEIGHT))
		for k in [2, 3]:
			var p := _on_ground(corners[k], SIDEWALK_HEIGHT)
			p.y = maxf(p.y, tops[3 - k].y - 0.3)
			tops.append(p)
		for piece: PackedVector2Array in step.pieces:
			var points: Array[Vector3] = []
			for p in piece:
				points.append(_on_step(p, tops))
			for i in range(1, points.size() - 1):
				for p: Vector3 in [points[0], points[i], points[i + 1]]:
					tool.set_color(SIDEWALK_COLOR)
					tool.add_vertex(p - center)
		for curb: Array in step.curbs:
			var a := _on_step(curb[0], tops)
			var b := _on_step(curb[1], tops)
			var a_low := _on_ground(curb[0], -0.05)
			var b_low := _on_ground(curb[1], -0.05)
			for p: Vector3 in [a_low, b_low, b, a_low, b, a]:
				tool.set_color(CURB_COLOR)
				tool.add_vertex(p - center)


func _on_ground(p: Vector2, over: float) -> Vector3:
	return Vector3(p.x, _world.ground_height(p.x, p.y) + over, p.y)


## A point of a step on its top: the step is the two triangles of its corners
## 0, 1, 2 and 0, 2, 3.
static func _on_step(p: Vector2, tops: Array[Vector3]) -> Vector3:
	var best := tops[0].y
	var least := -INF
	for k in [1, 2]:
		var a := Vector2(tops[0].x, tops[0].z)
		var b := Vector2(tops[k].x, tops[k].z) - a
		var c := Vector2(tops[k + 1].x, tops[k + 1].z) - a
		var whole := b.cross(c)
		if absf(whole) < 1e-6:
			continue
		var u := (p - a).cross(c) / whole
		var v := b.cross(p - a) / whole
		var inside := minf(minf(u, v), 1.0 - u - v)
		if inside > least:
			least = inside
			best = tops[0].y + u * (tops[k].y - tops[0].y) + v * (tops[k + 1].y - tops[0].y)
	return Vector3(p.x, best, p.y)


## The sidewalk of one side of a piece in steps of SIDEWALK_STEP: [{corners:
## the two points at the road and the two at the front, pieces: the convex parts
## out of the asphalt of the roads, curbs: [[from, to], ...]}]. All in game x, z,
## with a positive area. "roads" is null for the strip with no cut, and "own" has
## the ids of the ways of the street. The curb of the sidewalk is [[s, m], ...]:
## the distance from the line at s (m along the line), straight between two
## entries (plan 0032, Q9 to Q13: the line of the lots stays when the street moves).
static func sidewalk_steps(line: PackedVector2Array, sidewalk: Dictionary, roads: RoadCut, own: Dictionary) -> Array:
	var result: Array = []
	var sign := 1.0 if str(sidewalk.side) == "left" else -1.0
	var curb := PackedVector2Array()
	for p: Array in sidewalk.curb:
		curb.append(Vector2(p[0], p[1]))
	var front := float(sidewalk.front_m)
	var points := _resample(_part_of(line, curb[0].x, curb[curb.size() - 1].x), SIDEWALK_STEP)
	var rows: Array = []
	var at := curb[0].x
	var entry := 0
	for i in points.size():
		var a := points[maxi(i - 1, 0)]
		var b := points[mini(i + 1, points.size() - 1)]
		var d := (b - a).normalized()
		# The normal to the left of the way (as in tools/city/lots.py).
		var n := Vector2(d.y, -d.x) * sign
		at += points[i].distance_to(a)
		while entry < curb.size() - 2 and curb[entry + 1].x < at:
			entry += 1
		var edge := remap(clampf(at, curb[entry].x, curb[entry + 1].x), curb[entry].x, curb[entry + 1].x,
				curb[entry].y, curb[entry + 1].y)
		rows.append([points[i] + n * edge, points[i] + n * maxf(front, edge)])
	for i in rows.size() - 1:
		if maxf((rows[i][0] as Vector2).distance_to(rows[i][1]), (rows[i + 1][0] as Vector2).distance_to(rows[i + 1][1])) < 0.5:
			continue
		# On the left side, the strip goes back along the line: the area stays positive.
		var from: Array = rows[i] if sign < 0.0 else rows[i + 1]
		var to: Array = rows[i + 1] if sign < 0.0 else rows[i]
		var corners := PackedVector2Array([from[0], to[0], to[1], from[1]])
		var others: Array[PackedVector2Array] = []
		if roads != null:
			others = roads.near(corners, own)
		var pieces := RoadCut.cut(corners, others)
		# The curb is at the road, at the two ends of the strip, and at each cut.
		var lines: Array = [[from[0], to[0]]]
		if i == 0:
			lines.append(rows[0])
		if i == rows.size() - 2:
			lines.append(rows[i + 1])
		var curbs: Array = []
		for piece in pieces:
			curbs.append_array(RoadCut.shared_edges(piece, others))
			for each: Array in lines:
				curbs.append_array(RoadCut.edges_on(piece, each[0], each[1]))
		result.append({"corners": corners, "pieces": pieces, "curbs": curbs})
	return result


func _commit_sidewalks(tiles: Dictionary) -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for key: Vector2i in tiles:
		var tool: SurfaceTool = tiles[key]
		tool.generate_normals()
		var node := MeshInstance3D.new()
		node.name = "Sidewalks_%d_%d" % [key.x, key.y]
		node.mesh = tool.commit()
		node.material_override = material
		node.position = Vector3((key.x + 0.5) * FAR_TILE, 0.0, (key.y + 0.5) * FAR_TILE)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = SIDEWALK_RANGE
		add_child(node)


## The part of a line from s0 to s1 (m along the line).
static func _part_of(line: PackedVector2Array, s0: float, s1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var s := 0.0
	for i in line.size() - 1:
		var length := line[i].distance_to(line[i + 1])
		if s + length > s0 and s < s1:
			if out.is_empty():
				out.append(line[i].lerp(line[i + 1], clampf((s0 - s) / length, 0.0, 1.0)))
			out.append(line[i].lerp(line[i + 1], clampf((s1 - s) / length, 0.0, 1.0)))
		s += length
	return out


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


func _add_lookup(index: int, ring: PackedVector2Array) -> void:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	if _boxes.size() <= index:
		_boxes.resize(index + 1)
	_boxes[index] = box.grow(0.001)
	for cx in range(floori(box.position.x / LOOKUP_CELL), floori(box.end.x / LOOKUP_CELL) + 1):
		for cz in range(floori(box.position.y / LOOKUP_CELL), floori(box.end.y / LOOKUP_CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _lookup.has(key):
				_lookup[key] = []
			_lookup[key].append(index)


## The index of the lot that has the point (game x, z), or -1.
func lot_at(x: float, z: float) -> int:
	var p := Vector2(x, z)
	for index: int in _lookup.get(Vector2i(floori(x / LOOKUP_CELL), floori(z / LOOKUP_CELL)), []):
		if _boxes[index].has_point(p) and Geometry2D.is_point_in_polygon(p, footprints[index]):
			return index
	return -1


## Plan 0032, R7: the point itself when no lot has it, else the nearest point
## of the outline of its lot, OUTSIDE_GAP m out of it (a house is solid for
## the traffic: a vehicle slides on its edge). A lot in a row has lots at its
## sides: the point goes out of the next lot too, a few times at most.
func outside_point(p: Vector2) -> Vector2:
	for i in OUTSIDE_TRIES:
		var index := lot_at(p.x, p.y)
		if index < 0:
			return p
		var ring: PackedVector2Array = footprints[index]
		var best := p
		var best_d := INF
		for k in ring.size():
			var c := Geometry2D.get_closest_point_to_segment(p, ring[k], ring[(k + 1) % ring.size()])
			var d := c.distance_to(p)
			if d < best_d:
				best_d = d
				best = c + (c - p).normalized() * OUTSIDE_GAP if d > 0.0 else c
		p = best
	return p


## True when a lot is on the line from a to b (a look each "step" m).
func on_line(a: Vector2, b: Vector2, step := LINE_STEP) -> bool:
	var steps := ceili(a.distance_to(b) / step)
	for k in range(1, steps):
		var p := a.lerp(b, float(k) / steps)
		if lot_at(p.x, p.y) >= 0:
			return true
	return false


## True when a lot has the point (game x, z): the street trees leave it out.
func has_lot_at(x: float, z: float) -> bool:
	return lot_at(x, z) >= 0
