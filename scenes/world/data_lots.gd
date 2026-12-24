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
## about 150 m, and the lots of a side of a piece are in blocks of
## HouseMerge.CHUNK m. The game builds a block when the camera comes nearer than
## BUILD_RANGE, the nearest block first, and frees it past FREE_RANGE. The build
## goes in steps of at most STEP_MS in a frame (a house in each step, then each
## merged mesh), and the block shows when all its steps are done.
##
## Report 0035, D-0035-13: the start waits only for the blocks nearer than
## SEEN_RANGE; the other blocks come after "can move", and so do the sidewalks
## and the far boxes that are farther. A block that is not built yet shows its
## boxes at each distance, so no street has a hole. A block nearer than
## SEEN_RANGE does not change from its boxes to its houses in the middle of the
## view: it waits until the player looks away (_may_show()).
##
## While the world builds its start, the steps take VungTau.lots_time_ms() of a
## frame (VungTau.builds_start()); the first frame does not wait for them. The
## houses of a block are only in its merged meshes, its parts, and its occluder.
## A house gets its own nodes (its solid body, its shutter, its sign, its lamps)
## only near the camera (detail_range(); report 0032, D-0032-02: the 538 houses
## near Ba Cu had 21 000 nodes and made the first frame 10 s later). From far,
## each lot is a box in the color of its paint (in tiles of FAR_TILE m); the
## boxes go away nearer than NEAR_RANGE, where the houses show. A sidewalk with a
## curb goes from the road to the front of the houses. The town leaves out its
## boxes under the lots (footprints), and the street trees leave out the lots
## (has_lot_at()).

const FILE := "lots.json"
## outside_point(): the gap out of a lot (m), and the most lots to go out of.
const OUTSIDE_GAP := 0.05
const OUTSIDE_TRIES := 3
## on_line(): the distance between two looks (m).
const LINE_STEP := 2.0
const TubeHouseScene := preload("res://scenes/world/tube_house.tscn")
## The far boxes go away nearer than this (m); the houses show to it.
const NEAR_RANGE := 75.0
## The merged meshes of a block (HouseMerge.CHUNK long) show to this
## distance of their middle (m): their nearest point can be a half chunk nearer.
const MERGED_RANGE := NEAR_RANGE + 30.0
## The game builds the houses of a block nearer than this (m), and frees them past FREE_RANGE.
const BUILD_RANGE := 170.0
const FREE_RANGE := 260.0
## Report 0035, D-0035-13: the start waits for the houses nearer than this (m),
## and no block nearer than this changes in the middle of the view. On Low the
## boxes have the full look from 59 m (LOW_NEAR_RANGE and the fade): thus in the
## view of the start each place with a house has its house. The start on Ba Cu
## takes the same time on the web with 20, 30, 45, 60, and 85 m (30.8, 29.9,
## 30.2, 27.8, and 28.8 s to "can move"): the nearest houses build while the
## ground and the poles build.
const SEEN_RANGE := 60.0
## A block that is not built gets its own boxes nearer than the start of the far
## boxes and this margin (m).
const BOX_MARGIN := 20.0
## The camera goes farther than this in a frame only when the player goes to
## another place: then the blocks of the new place show as soon as they are built (m).
const JUMP := 20.0
## The time between two looks at the distances (s).
const CHECK_TIME := 0.25
## The time of the build of the houses in a frame (ms): the game does the next
## step of a block only before this time.
const STEP_MS := 4.0
## The part of a long frame that the build can take: a frame gets at most this
## much longer (_frame_ms()).
const STEP_SHARE := 0.05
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
## The start waits for the tiles of the far boxes nearer than this (m), as for the ground
## (VungTau.START_M). The others come just after "can move", with the far chunks of the town.
const FAR_WAIT_M := 150.0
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
## A sidewalk keeps its top this far over the ground (m), else it goes along the
## ground in bands this wide (m; sidewalk_tops()).
const WALK_CLEAR := 0.05
const WALK_BAND := 1.0
## The size of a cell of the lookup of the lots (m).
const LOOKUP_CELL := 20.0

## The pieces of the file: {id, name, line, sides: {side: [lots]},
## ways: the ids of its ways, chunks: of the ground}.
var pieces: Array[Dictionary] = []
## The blocks: {name, lots, at: the transform of its node, middle, radius,
## distance: from the last look, node: Node3D or null, shown, boxes: the node of
## its own boxes, or null}. The node has the merged houses; it shows with "shown".
var blocks: Array[Dictionary] = []
## All the lots.
var lots: Array[Dictionary] = []
## The outline of each lot (game x, z): the town leaves out its boxes there.
var footprints: Array[PackedVector2Array] = []
## The houses that have their own nodes now (near the camera), by "Lot_" and
## the id of the lot.
var houses: Dictionary = {}
## The number of the blocks that the game built, the most time of the build of
## one (ms, all its steps), and the most time of the build in one frame (ms).
var blocks_built := 0
var slowest_block_ms := 0.0
var slowest_frame_ms := 0.0
## The nearest block in the view with only its boxes since the start (_record_boxes()).
var nearest_boxes := {"distance": BUILD_RANGE, "block": "", "at": []}
## The asphalt of the roads near the sidewalks that are built.
var _roads := RoadCut.new()
## The block that the game builds now, in steps: {block, parts, merge, next,
## occluder_vertices, occluder_indices, work_usec}, or {}.
var _job: Dictionary = {}
## The blocks to build, the nearest first.
var _wanted: Array = []
## The blocks that are built and do not show yet (_may_show()).
var _ready_blocks: Array = []
## The lots whose houses get their nodes again: [[distance, block, lot]], the
## nearest last.
var _details: Array = []
## The camera (x, z) at the last look at the distances, and in the last frame.
var _eye := Vector2.INF
var _last_eye := Vector2.INF
## True after a jump of the camera until each block nearer than SEEN_RANGE shows.
var _new_place := true
var _lookup: Dictionary = {}
## The box of each footprint (PT-94: lot_at() tests the box first).
var _boxes: Array[Rect2] = []
var _world: VungTau
var _wait := 0.0
var _frame_s := 0.0
var _first := true
## False until the first frame is on the screen.
var _drawn := false
## The tiles to build after the first frame: tile -> [lots] of the far boxes, and
## tile -> {entries: [[piece, sidewalk]], box: of their lines, tool: SurfaceTool or
## null, distance: from the last look} of the sidewalks.
var _far_tiles: Dictionary = {}
var _walk_tiles: Dictionary = {}
var _far_material: StandardMaterial3D
var _box_material: StandardMaterial3D
var _walk_material: StandardMaterial3D


func _exit_tree() -> void:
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
	for street: Dictionary in parsed.get("streets", []):
		var piece := _read_piece(street)
		if piece.is_empty():
			continue
		pieces.append(piece)
		for side: String in piece.sides:
			for lot: Dictionary in piece.sides[side]:
				var key := _tile_of(_middle_of(lot.ring))
				if not _far_tiles.has(key):
					_far_tiles[key] = []
				_far_tiles[key].append(lot)
		var line: PackedVector2Array = piece.line
		for sidewalk: Dictionary in street.get("sidewalks", []):
			var key := _tile_of(line[line.size() / 2])
			if not _walk_tiles.has(key):
				_walk_tiles[key] = {"entries": [], "box": Rect2(line[0], Vector2.ZERO), "tool": null, "distance": INF}
			_walk_tiles[key].entries.append([piece, sidewalk])
			for p in line:
				_walk_tiles[key].box = (_walk_tiles[key].box as Rect2).expand(p)
	_box_material = _color_material(0.92)
	_far_material = _color_material(0.92)
	_walk_material = _color_material(0.95)
	# Nearer than NEAR_RANGE the houses show, and the boxes go (each pixel).
	_far_material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	var near_range := ranges_for(WorldModel.preset).x
	_far_material.distance_fade_min_distance = near_range - 4.0
	_far_material.distance_fade_max_distance = near_range + 4.0
	RenderingServer.frame_post_draw.connect(_after_first_draw, CONNECT_ONE_SHOT)
	return true


static func _color_material(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	return material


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
	set_deferred("_drawn", true)


## Reads a piece: the line, the lots of each side with their ground height,
## paint, and outline.
func _read_piece(street: Dictionary) -> Dictionary:
	var line := PackedVector2Array()
	for p: Array in street.get("line", []):
		line.append(Vector2(p[0], p[1]))
	if line.size() < 2:
		return {}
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
		_add_blocks("%s_%s" % [street.id, side], line, side_lots)
	return {"id": str(street.id), "name": str(street.get("name", "")), "line": line, "sides": sides,
			"ways": own_ways(street), "chunks": chunks_of([street], _world.data)}


## Adds the blocks of one side of a piece. The x of a block runs along the
## street, so that HouseMerge makes one mesh of it for each material. Each lot
## gets the place of its house in the space of its block ("at"), and the heights
## of the houses at its left and at its right.
func _add_blocks(side_name: String, line: PackedVector2Array, side_lots: Array) -> void:
	var along := (line[line.size() - 1] - line[0]).normalized()
	var at := Transform3D(Basis(Vector3.UP, atan2(-along.y, along.x)), Vector3(line[0].x, 0.0, line[0].y))
	var to_block := at.affine_inverse()
	var by_id := {}
	var by_part := {}
	for lot: Dictionary in side_lots:
		var place := Transform3D(Basis(Vector3.UP, deg_to_rad(float(lot.yaw))), Vector3(lot.front[0], lot.base, lot.front[1]))
		lot["at"] = to_block * place
		by_id[lot.id] = lot
		var part := floori((lot.at as Transform3D).origin.x / HouseMerge.CHUNK)
		if not by_part.has(part):
			by_part[part] = []
		by_part[part].append(lot)
	# The side walls over a shorter neighbor are bare (plan 0004, R9). The
	# left of a house is its -x.
	for lot: Dictionary in side_lots:
		lot["left_height"] = 0.0
		lot["right_height"] = 0.0
		for key: String in ["previous", "next"]:
			if lot.has(key) and by_id.has(lot[key]):
				var other: Dictionary = by_id[lot[key]]
				var toward: Vector3 = (other.at as Transform3D).origin - (lot.at as Transform3D).origin
				lot["right_height" if toward.dot((lot.at as Transform3D).basis.x) > 0.0 else "left_height"] = _top(other)
	for part: int in by_part:
		var middle := Vector2.ZERO
		for lot: Dictionary in by_part[part]:
			middle += Vector2(lot.front[0], lot.front[1]) / by_part[part].size()
		var radius := 0.0
		for lot: Dictionary in by_part[part]:
			radius = maxf(radius, middle.distance_to(Vector2(lot.front[0], lot.front[1])) + float(lot.width) / 2.0)
		blocks.append({"name": "%s_%d" % [side_name, part], "lots": by_part[part], "at": at, "middle": middle,
				"radius": radius, "distance": INF, "node": null, "shown": false, "boxes": null})


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	if eye.distance_to(_last_eye) > JUMP:
		_new_place = true
		_wait = 0.0
	_last_eye = eye
	_frame_s = delta
	if _drawn and _has_work():
		var started := Time.get_ticks_usec()
		var budget := _frame_ms() * 1000.0
		while _has_work() and Time.get_ticks_usec() - started < budget:
			_next_work()
		slowest_frame_ms = maxf(slowest_frame_ms, (Time.get_ticks_usec() - started) / 1000.0)
	for block: Dictionary in _ready_blocks.duplicate():
		if _may_show(block, camera):
			_show_block(block)
	_wait -= delta
	if _wait > 0.0 and not _first:
		return
	_wait = CHECK_TIME
	_first = false
	_look(eye)
	_record_boxes(camera)


## Keeps the nearest block in the view that shows only its boxes, after the start
## (nearest_boxes): the street in front of me has its houses to that distance.
func _record_boxes(camera: Camera3D) -> void:
	if _new_place or (_world != null and _world.builds_start()):
		return
	for block: Dictionary in blocks:
		if block.shown or float(block.get("distance", INF)) >= float(nearest_boxes.distance):
			continue
		if _in_view(camera, block.lots):
			nearest_boxes = {"distance": snappedf(block.distance, 0.1), "block": str(block.name),
					"at": [roundi(_eye.x), roundi(_eye.y)]}


## True when a front of a lot is in the width of the view of a camera.
static func _in_view(camera: Camera3D, some_lots: Array) -> bool:
	var to_view := camera.global_transform.affine_inverse()
	var half := half_width(camera)
	for lot: Dictionary in some_lots:
		var q := to_view * Vector3(lot.front[0], camera.global_position.y, lot.front[1])
		if q.z < -0.1 and absf(q.x / q.z) < half:
			return true
	return false


## Looks at the distances from a point: frees the far blocks, and lists the
## blocks to build and the houses that get their nodes.
func _look(eye: Vector2) -> void:
	_eye = eye
	var box_range := ranges_for(WorldModel.preset).x + BOX_MARGIN
	var waits := false
	_wanted.clear()
	for block: Dictionary in blocks:
		block.distance = _block_distance(block, eye)
		if block.distance > FREE_RANGE:
			if block.node != null:
				_free_block(block)
		elif block.distance < BUILD_RANGE and block.node == null:
			_wanted.append(block)
		if not block.shown:
			if block.distance < box_range and block.boxes == null and _drawn:
				_add_boxes(block)
			waits = waits or block.distance < SEEN_RANGE
	for key: Vector2i in _walk_tiles:
		_walk_tiles[key].distance = _box_distance(_walk_tiles[key].box, eye)
	_wanted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	if _drawn and not waits:
		_new_place = false
	_update_details()


func _has_work() -> bool:
	return not _details.is_empty() or not _job.is_empty() or not _wanted.is_empty() \
			or not _far_tiles.is_empty() or not _walk_tiles.is_empty()


## The next step of the work: the far boxes; then the nodes of a near house, a
## step of the block that builds, or the start of the next block; then the
## sidewalks. The sidewalks nearer than the next block go before it.
func _next_work() -> void:
	var far := _nearest_far_tile(_eye)
	var others := not (_details.is_empty() and _job.is_empty() and _walk_tiles.is_empty() and _wanted.is_empty())
	var starting := _world != null and _world.starting
	if not far.is_empty() and (float(far[1]) < FAR_WAIT_M or not starting or not others):
		_build_far_tile(far[0])
	elif not _details.is_empty():
		_build_detail(_details.pop_back())
	elif not _job.is_empty():
		_step()
	else:
		var walk := _nearest_walk()
		if not walk.is_empty() and (_wanted.is_empty() or float(walk[1].distance) <= float(_wanted[0].distance)):
			_step_sidewalks(walk[0])
		else:
			var next: Dictionary = _wanted.pop_front()
			if next.node == null:
				_start_block(next)


## The nearest tile of the far boxes that is not built, [key, distance]. [] when all are built.
func _nearest_far_tile(point: Vector2) -> Array:
	var best := []
	for key: Vector2i in _far_tiles:
		var distance := _far_distance(key, point)
		if best.is_empty() or distance < float(best[1]):
			best = [key, distance]
	return best


static func _far_distance(key: Vector2i, point: Vector2) -> float:
	return _box_distance(Rect2(Vector2(key) * FAR_TILE, Vector2(FAR_TILE, FAR_TILE)), point)


## The tile of the sidewalks to build next, [key, tile]: the one with a part, or
## the nearest one. [] when all are built.
func _nearest_walk() -> Array:
	var best := []
	for key: Vector2i in _walk_tiles:
		var tile: Dictionary = _walk_tiles[key]
		if tile.tool != null:
			return [key, tile]
		if best.is_empty() or tile.distance < best[1].distance:
			best = [key, tile]
	return best


## The time of the build in a frame (ms): STEP_MS, or the time of the start that
## is left in the frame while the world builds its start (plan 0031, D12). On a
## slow computer a frame is long, and a rider goes far in it: there the build
## takes STEP_SHARE of the frame before.
func _frame_ms() -> float:
	if _world != null and _world.builds_start():
		return _world.lots_time_ms()
	return maxf(STEP_MS, _frame_s * 1000.0 * STEP_SHARE)


## The distance from a point to the front of the nearest lot of a block (m).
## Far away, the distance to the circle round the block.
static func _block_distance(block: Dictionary, point: Vector2) -> float:
	var to_circle := maxf(point.distance_to(block.middle) - float(block.radius), 0.0)
	if to_circle > BUILD_RANGE:
		return to_circle
	var best := INF
	for lot: Dictionary in block.lots:
		best = minf(best, point.distance_to(Vector2(lot.front[0], lot.front[1])) - float(lot.width) / 2.0)
	return maxf(best, 0.0)


## True when a block that is built can show now. After "can move", a block nearer
## than SEEN_RANGE does not change in the middle of the view (a third of its
## width): it waits until the player looks away. In a new place it shows at once.
func _may_show(block: Dictionary, camera: Camera3D) -> bool:
	if _new_place or (_world != null and _world.builds_start()):
		return true
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	return _block_distance(block, eye) >= SEEN_RANGE \
			or not in_middle(camera.global_transform, half_width(camera), block.lots)


## The tangent of the half of the horizontal angle of view of a camera.
static func half_width(camera: Camera3D) -> float:
	var size := camera.get_viewport().get_visible_rect().size
	var half := tan(deg_to_rad(camera.fov) / 2.0)
	return half * size.x / size.y if camera.keep_aspect == Camera3D.KEEP_HEIGHT else half


## True when a part of a lot is in the middle third of the width of a view.
static func in_middle(view: Transform3D, half: float, some_lots: Array) -> bool:
	var to_view := view.affine_inverse()
	for lot: Dictionary in some_lots:
		var least := INF
		var most := -INF
		for p: Vector2 in lot.ring:
			var q := to_view * Vector3(p.x, view.origin.y, p.y)
			# A point behind the camera is at the edge of the view on its side.
			var across := q.x / -q.z if q.z < -0.1 else signf(q.x) * 1000.0
			least = minf(least, across)
			most = maxf(most, across)
		if least < half / 3.0 and most > -half / 3.0 and (least > -1000.0 or most < 1000.0):
			return true
	return false


## The distance from the camera within which a house has its own nodes (m).
static func detail_range() -> float:
	return ranges_for(WorldModel.preset).z + DETAIL_MARGIN


## Report 0032, D-0032-02: the houses nearer than detail_range() to the camera
## get their nodes (_details), and the houses farther than detail_range() and
## DETAIL_KEEP lose them.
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
	for block: Dictionary in blocks:
		if not block.shown or float(block.distance) > reach:
			continue
		for lot: Dictionary in block.lots:
			var distance := _eye.distance_to(Vector2(lot.front[0], lot.front[1]))
			if distance < reach and not houses.has("Lot_%s" % lot.id):
				_details.append([distance, block, lot])
	_details.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])


## Gives the house of a lot of a built block its own nodes: its main shapes are in
## the merged meshes of the block, its small parts in the parts of the block, and
## its occluder in the occluder of the block.
func _build_detail(entry: Array) -> void:
	var block: Dictionary = entry[1]
	var lot: Dictionary = entry[2]
	var key := "Lot_%s" % lot.id
	if houses.has(key) or block.node == null:
		return
	var house := _make_house(lot)
	house.own_occluder = false
	house.merged = true
	# The parts of the block have the small parts of this house already.
	var parts := HouseParts.new()
	house.parts = parts
	(block.node as Node3D).add_child(house)
	house.parts = null
	parts.free()
	_set_range(house)
	houses[key] = house


## The number of the lots in the blocks that show (their houses are in the
## merged meshes of the block).
func built_count() -> int:
	var count := 0
	for block: Dictionary in blocks:
		count += (block.lots as Array).size() if block.shown else 0
	return count


## The number of the builds that wait near the camera: the far boxes, the
## sidewalks, the blocks within BUILD_RANGE that do not show, and the near houses
## with no nodes (pending_near()).
func pending() -> int:
	var count := _far_tiles.size() + _walk_tiles.size()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		count += pending_near(Vector2(camera.global_position.x, camera.global_position.z), BUILD_RANGE)
	return count


## The number of the builds that wait within the distance of a point: the
## tiles of the far boxes nearer than FAR_WAIT_M (a street with no far box is a hole),
## the tiles of the sidewalks, the blocks that do not show, and the houses with
## no nodes nearer than the end of their small parts. The builds go by the
## camera, and the camera is less than DETAIL_MARGIN from the point.
func pending_near(point: Vector2, distance: float) -> int:
	var count := 0
	for key: Vector2i in _far_tiles:
		count += 1 if _far_distance(key, point) < maxf(distance, FAR_WAIT_M) else 0
	for key: Vector2i in _walk_tiles:
		count += 1 if _box_distance(_walk_tiles[key].box, point) < distance else 0
	var reach := minf(distance, ranges_for(WorldModel.preset).z)
	for block: Dictionary in blocks:
		var to_block := _block_distance(block, point)
		if to_block >= minf(distance, BUILD_RANGE):
			continue
		if not block.shown:
			count += 1
		elif to_block < reach:
			for lot: Dictionary in block.lots:
				if point.distance_to(Vector2(lot.front[0], lot.front[1])) < reach and not houses.has("Lot_%s" % lot.id):
					count += 1
	return count


## Builds the houses of all the blocks near a point now, and all the tiles (for
## the play tests).
func build_near(x: float, z: float) -> void:
	_eye = Vector2(x, z)
	while not _far_tiles.is_empty():
		_build_far_tile(_far_tiles.keys()[0])
	while not _walk_tiles.is_empty():
		_step_sidewalks(_walk_tiles.keys()[0])
	while not _job.is_empty():
		_step()
	for block: Dictionary in blocks:
		block.distance = _block_distance(block, _eye)
		if block.distance < BUILD_RANGE and block.node == null:
			_build_block(block)
	for block: Dictionary in _ready_blocks.duplicate():
		_show_block(block)
	_update_details()
	while not _details.is_empty():
		_build_detail(_details.pop_back())


## Builds the houses of a block now (all the steps).
func _build_block(block: Dictionary) -> void:
	_start_block(block)
	while not _job.is_empty():
		_step()


## Starts the build of the houses of a block. They share one HouseParts and one
## HouseMerge: the web build has room for the values of about 50 houses of the
## kit, and each mesh of a house is a draw call. The node is hidden until
## _show_block().
func _start_block(block: Dictionary) -> void:
	var node := Node3D.new()
	node.name = block.name
	node.transform = block.at
	node.visible = false
	add_child(node)
	var parts := HouseParts.new()
	parts.name = "HouseParts"
	parts.visible_range = parts_range(WorldModel.preset)
	node.add_child(parts)
	block.node = node
	_job = {"block": block, "parts": parts, "merge": HouseMerge.new(), "next": 0,
			"occluder_vertices": PackedVector3Array(), "occluder_indices": PackedInt32Array(), "work_usec": 0}


## One step of the build of the block of _job: the next house, then the merged
## meshes, one in each step, then the parts and the occluder.
func _step() -> void:
	var started := Time.get_ticks_usec()
	var block: Dictionary = _job.block
	var node: Node3D = block.node
	if _job.next < block.lots.size():
		var house := _make_house(block.lots[_job.next])
		_job.next += 1
		house.only_shapes = true
		house.parts = _job.parts
		house.build()
		(_job.merge as HouseMerge).add(house)
		_add_occluder(_job, house)
		house.free()
		_job.work_usec += Time.get_ticks_usec() - started
		return
	var mesh := (_job.merge as HouseMerge).commit_next(node)
	if mesh != null:
		mesh.visibility_range_end = ranges_for(WorldModel.preset).y
		mesh.visibility_range_end_margin = 5.0
		_job.work_usec += Time.get_ticks_usec() - started
		return
	(_job.parts as HouseParts).commit()
	_commit_occluder(_job)
	blocks_built += 1
	slowest_block_ms = maxf(slowest_block_ms, (_job.work_usec + Time.get_ticks_usec() - started) / 1000.0)
	_ready_blocks.append(block)
	_job = {}


## The houses of a block show, and its own boxes go.
func _show_block(block: Dictionary) -> void:
	_ready_blocks.erase(block)
	(block.node as Node3D).visible = true
	block.shown = true
	if block.boxes != null:
		(block.boxes as Node).queue_free()
		block.boxes = null
	_wait = 0.0


func _free_block(block: Dictionary) -> void:
	if not _job.is_empty() and _job.block == block:
		_job = {}
	_ready_blocks.erase(block)
	for lot: Dictionary in block.lots:
		houses.erase("Lot_%s" % lot.id)
	(block.node as Node).queue_free()
	block.node = null
	block.shown = false


## Adds the box of the occluder of a house to the occluder of its block.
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


## One occluder for all the houses of the block (a node for each house was 538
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
	(job.block.node as Node3D).add_child(occluder)


## The other parts of a house (the shutter, the signs, the lamps, the room of
## a shop) show only near, with no shadow: each is a draw call.
func _set_range(node: Node) -> void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).visibility_range_end = ranges_for(WorldModel.preset).z
			(child as GeometryInstance3D).visibility_range_end_margin = 5.0
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_set_range(child)


func _make_house(lot: Dictionary) -> TubeHouse:
	var paint: Dictionary = lot.paint
	var house: TubeHouse = TubeHouseScene.instantiate()
	house.transform = lot.at
	house.left_neighbor_height = lot.left_height
	house.right_neighbor_height = lot.right_height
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


static func _tile_center(key: Vector2i) -> Vector3:
	return Vector3((key.x + 0.5) * FAR_TILE, 0.0, (key.y + 0.5) * FAR_TILE)


static func _box_distance(box: Rect2, point: Vector2) -> float:
	return point.distance_to(point.clamp(box.position, box.end))


static func _middle_of(ring: PackedVector2Array) -> Vector2:
	var middle := Vector2.ZERO
	for p in ring:
		middle += p / ring.size()
	return middle


## The boxes of the lots: the walls in the paint, a flat grey roof. The positions
## are from "center".
static func boxes_mesh(some_lots: Array, center: Vector3) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for lot: Dictionary in some_lots:
		var ring: PackedVector2Array = lot.ring
		var middle := _middle_of(ring)
		var base := float(lot.base) - center.y
		var top := base + _top(lot) - 0.1
		var pts := PackedVector2Array()
		for p in ring:
			pts.append(p + (middle - p).normalized() * FAR_INSET - Vector2(center.x, center.z))
		# Each wall faces out: the ring turns one way or the other.
		if Geometry2D.is_polygon_clockwise(pts):
			pts.reverse()
		var paint: Color = lot.paint.color
		var low := paint.darkened(0.25)
		for e in pts.size():
			var a := pts[e]
			var b := pts[(e + 1) % pts.size()]
			var a_low := Vector3(a.x, base, a.y)
			var b_low := Vector3(b.x, base, b.y)
			var a_top := Vector3(a.x, top, a.y)
			var b_top := Vector3(b.x, top, b.y)
			var out := Vector3(a.y - b.y, 0.0, b.x - a.x).normalized()
			vertices.append_array([a_low, b_top, b_low, a_low, a_top, b_top])
			colors.append_array([low, paint, low, low, paint, paint])
			for k in 6:
				normals.append(out)
		for e in range(1, pts.size() - 1):
			for p: Vector2 in [pts[0], pts[e + 1], pts[e]]:
				vertices.append(Vector3(p.x, top, p.y))
				normals.append(Vector3.UP)
				colors.append(ROOF_COLOR)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_tile(node_name: String, mesh: Mesh, material: Material, center: Vector3, range_end: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.position = center
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = range_end
	add_child(node)
	return node


func _build_far_tile(key: Vector2i) -> void:
	_add_tile("Far_%d_%d" % [key.x, key.y], boxes_mesh(_far_tiles[key], _tile_center(key)), _far_material,
			_tile_center(key), TownField.range_end)
	_far_tiles.erase(key)


## The own boxes of a block that is not built: the far boxes with no fade near the
## camera. Where the far boxes show too, the two are the same.
func _add_boxes(block: Dictionary) -> void:
	var center := _tile_center(_tile_of(block.middle))
	var range_end := ranges_for(WorldModel.preset).x + BOX_MARGIN + 2.0 * float(block.radius)
	block.boxes = _add_tile("Boxes_%s" % block.name, boxes_mesh(block.lots, center), _box_material, center, 0.0)
	(block.boxes as MeshInstance3D).visibility_range_end = range_end


## Adds the sidewalk of one side of a piece to its tile: a strip from the road
## to the front line of the houses, SIDEWALK_HEIGHT over the ground, with a curb
## face. The strip stops at the asphalt of the other roads, with a curb there
## too (report 0035, D-0035-08). Only a look: the player walks over it on the
## ground (the curb is low).
func _add_sidewalk(tool: SurfaceTool, center: Vector3, sidewalk: Dictionary, line: PackedVector2Array, own: Dictionary) -> void:
	var steps := sidewalk_steps(line, sidewalk, _roads, own)
	var tops := sidewalk_tops(steps, _world.ground_height)
	for i in steps.size():
		var step: Dictionary = steps[i]
		var quads: Array = tops[i]
		for piece: PackedVector2Array in step.pieces:
			for quad: Array[Vector3] in quads:
				var points: Array[Vector3] = []
				for p in _in_band(piece, quad) if quads.size() > 1 else piece:
					points.append(_on_quads(p, [quad]))
				for k in range(1, points.size() - 1):
					for p: Vector3 in [points[0], points[k], points[k + 1]]:
						tool.set_color(SIDEWALK_COLOR)
						tool.add_vertex(p - center)
		for curb: Array in step.curbs:
			var a := _on_quads(curb[0], quads)
			var b := _on_quads(curb[1], quads)
			var a_low := _on_ground(curb[0], -0.05)
			var b_low := _on_ground(curb[1], -0.05)
			for p: Vector3 in [a_low, b_low, b, a_low, b, a]:
				tool.set_color(CURB_COLOR)
				tool.add_vertex(p - center)


func _on_ground(p: Vector2, over: float) -> Vector3:
	return Vector3(p.x, _world.ground_height(p.x, p.y) + over, p.y)


## The tops of the steps of a sidewalk (sidewalk_steps()): for each step, its
## quads [edge, edge, front, front] as points (Vector3). "height" gives the
## ground at x, z.
##
## Report 0035, audit 5: a step is one quad when the ground under it is flat. At
## a line across where the ground comes nearer than WALK_CLEAR to the top, the top
## goes along the ground in bands of WALK_BAND, and the two steps at that line get
## the bands. Two steps have the same heights at their common line.
static func sidewalk_tops(steps: Array, height: Callable) -> Array:
	var widest := 0.0
	for step: Dictionary in steps:
		var c: PackedVector2Array = step.corners
		widest = maxf(widest, maxf(c[0].distance_to(c[3]), c[1].distance_to(c[2])))
	var bands := maxi(ceili(widest / WALK_BAND), 1)
	var lines := {}
	var result: Array = []
	for step: Dictionary in steps:
		var c: PackedVector2Array = step.corners
		var from: Array = _line_across(c[0], c[3], bands, height, lines)
		var to: Array = _line_across(c[1], c[2], bands, height, lines)
		var quads: Array = []
		if from[1] or to[1]:
			for k in bands:
				quads.append([from[0][k], to[0][k], to[0][k + 1], from[0][k + 1]] as Array[Vector3])
		else:
			quads.append([from[0][0], to[0][0], to[0][bands], from[0][bands]] as Array[Vector3])
		result.append(quads)
	return result


## The top of a sidewalk along a line across it, from the edge at the road to the
## front: [bands + 1 points, true when they are not on one line]. "lines" keeps them.
static func _line_across(edge: Vector2, front: Vector2, bands: int, height: Callable, lines: Dictionary) -> Array:
	if lines.has(edge):
		return lines[edge]
	var first := float(height.call(edge.x, edge.y)) + SIDEWALK_HEIGHT
	var last := maxf(float(height.call(front.x, front.y)) + SIDEWALK_HEIGHT, first - 0.3)
	var points: Array[Vector3] = []
	var bent := false
	var on_ground: Array[Vector3] = []
	var along := (front - edge).orthogonal().normalized() * SIDEWALK_STEP / 2.0
	for k in bands + 1:
		var t := float(k) / bands
		var p := edge.lerp(front, t)
		var y := lerpf(first, last, t)
		points.append(Vector3(p.x, y, p.y))
		var top := y
		if k > 0:
			# The ground can be higher between this line and the next one.
			var ground := float(height.call(p.x, p.y))
			var beside := maxf(float(height.call(p.x + along.x, p.y + along.y)), float(height.call(p.x - along.x, p.y - along.y)))
			bent = bent or y - maxf(ground, beside) < WALK_CLEAR
			top = maxf(y, maxf(ground + SIDEWALK_HEIGHT, beside + WALK_CLEAR))
		on_ground.append(Vector3(p.x, top, p.y))
	lines[edge] = [on_ground if bent else points, bent]
	return lines[edge]


## The part of a convex piece of a step in one of its quads (with a positive area).
static func _in_band(piece: PackedVector2Array, quad: Array[Vector3]) -> PackedVector2Array:
	var part := piece
	for k: int in [0, 2]:
		if part.size() >= 3:
			part = RoadCut.half_of(part, Vector2(quad[k].x, quad[k].z), Vector2(quad[k + 1].x, quad[k + 1].z))
	return part


## A point of a step on its top. A quad is the two triangles of its corners 0,
## 1, 2 and 0, 2, 3: the point is on the triangle that has it, or on the nearest one.
static func _on_quads(p: Vector2, quads: Array) -> Vector3:
	var best := 0.0
	var least := -INF
	for tops: Array[Vector3] in quads:
		var a := Vector2(tops[0].x, tops[0].z)
		for k in [1, 2]:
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


## One step of the build of a tile of the sidewalks: the sidewalk of one side of a
## piece, then the mesh.
func _step_sidewalks(key: Vector2i) -> void:
	var tile: Dictionary = _walk_tiles[key]
	if tile.tool == null:
		tile.tool = SurfaceTool.new()
		(tile.tool as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	if not tile.entries.is_empty():
		var entry: Array = tile.entries.pop_back()
		var piece: Dictionary = entry[0]
		_roads.add_chunks(_world.data, piece.chunks)
		_add_sidewalk(tile.tool, _tile_center(key), entry[1], piece.line, piece.ways)
		return
	(tile.tool as SurfaceTool).generate_normals()
	_add_tile("Sidewalks_%d_%d" % [key.x, key.y], (tile.tool as SurfaceTool).commit(), _walk_material,
			_tile_center(key), SIDEWALK_RANGE)
	_walk_tiles.erase(key)
	if _walk_tiles.is_empty():
		_roads = null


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
