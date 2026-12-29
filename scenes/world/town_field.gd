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
const MAX_APPLY_PER_FRAME := 2
## With a slow draw: a chunk more for each TASK_FRAME_MS of the last frame, MOST_TASKS at most.
const MOST_TASKS := 8
const TASK_FRAME_MS := 60.0
## The part of an outline that other parts of the world cover when the box is
## left out (report 0009, D-0009-13).
const KEEP_OUT_SHARE := 0.3
## About this number of points measures the cover of an outline.
const COVER_SAMPLES := 64
## The size of a cell of the grid of the kept parts (m, keep_out_grid()).
const KEEP_OUT_CELL := 32.0
## The most distance from the middle of a box to its corner (m, boxes_near()).
const BOX_REACH := 160.0
## Plan 0036, R5: a chunk this much farther than the range of the town goes out of the memory.
const FREE_MARGIN := 500.0
const FREE_EVERY_S := 1.0
## Plan 0036, R6: the walls nearer than this to the player are solid, and they
## change when the player went this far.
const SOLID_RADIUS := 32.0
const SOLID_MOVE := 6.0
## The solid wall is this much in front of the wall of the box: the front of the house (TownParts.FRONT).
const SOLID_OUT := 0.2
const FENCE_HIGH := 2.1
## The trunk of a street tree is solid to this height (m), with this many sides (plan 0037, step 3).
const TRUNK_HIGH := 3.0
const TRUNK_SIDES := 6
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
var _material: ShaderMaterial
## Plan 0036: the choices of the lots (town/lots.png), and the parts of the
## houses near the camera with the same choices.
var lots: ImageTexture
var fronts: TownFronts
## The paved ground near the camera (plan 0036, step 3).
var ground: TownGround
## Plan 0036, R12: the parked motorbikes at the shops.
var scooters: TownScooters
## Plan 0036, R12: the people who walk on the streets. Null with --look=old, as the motorbikes.
var people: TownPeople
## Plan 0038, step 3: the groups that wait for a taxi.
var taxi_groups: TaxiGroups
## The stand-ins of the known places with no model (plan 0036, step 5).
var stand_ins: StandIns
## True until the first frame of the game shows: then the known places build.
var _places_wait := false
## True after the first _prepare_places() (the start of the game).
var _prepared := false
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
## The time (µs) of all the builds of chunks in the tasks, and of the longest one.
var build_us := 0
var most_build_us := 0
var _frame_usec := 0
var _keep_out_ready := false
## The keep-out areas are read, also when those of the showcase are not there yet.
var _keep_out_read := false
## The start of the web build (start_pending()): the count of the drawn frames when the
## houses near the start came (-1: not yet), and the small box that draws the walls one time.
var _start_drawn := -1
var _start_box: MeshInstance3D
## True when the houses of the lots stand in the place of the boxes under them.
var _with_lots := false
var _showcase_area := PackedVector2Array()
var _showcase_box := Rect2()
var _focus := Vector3.ZERO
var _solid: StaticBody3D
var _solid_shape: ConcavePolygonShape3D
var _solid_at := Vector2(INF, INF)
var _solid_chunks := -1
var _free_wait := 0.0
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
	_with_lots = w.data_lots != null
	if w.showcase:
		_showcase_area = w.showcase.outline
		if not _showcase_area.is_empty():
			_showcase_box = Rect2(_showcase_area[0], Vector2.ZERO)
			for p in _showcase_area:
				_showcase_box = _showcase_box.expand(p)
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
	var tall_path := w.data.root.path_join(FOLDER).path_join("tall.json")
	var tall: Variant = JSON.parse_string(GeoData.read_text(tall_path)) if GeoData.has_file(tall_path) else null
	if tall is Dictionary:
		# One mesh for each square of TALL_TILE x TALL_TILE chunks (fewer draw calls).
		for entry: Dictionary in tall.get("chunks", []):
			var chunk := Vector2i(int(entry.x), int(entry.z))
			var tile := Vector2i(floori(float(chunk.x) / TALL_TILE), floori(float(chunk.y) / TALL_TILE))
			if not _tall.has(tile):
				_tall[tile] = {"records": [], "chunks": []}
			(_tall[tile].records as Array).append_array(records_of(entry, _with_lots))
			(_tall[tile].chunks as Array).append(chunk)
	_material = _make_material(index)
	fronts = TownFronts.new()
	fronts.name = "Fronts"
	add_child(fronts)
	fronts.setup(w, lots)
	ground = TownGround.new()
	if _with_lots:
		scooters = TownScooters.new()
		scooters.name = "ParkedMotorbikes"
		add_child(scooters)
		scooters.setup(w, fronts)
		stand_ins = StandIns.new()
		stand_ins.name = "StandIns"
		add_child(stand_ins)
		stand_ins.setup(w.data, w.ground_height)
		people = TownPeople.new()
		people.name = "People"
		add_child(people)
		people.places = stand_ins
		people.setup(w, fronts, scooters)
		taxi_groups = TaxiGroups.new()
		taxi_groups.name = "TaxiGroups"
		add_child(taxi_groups)
		if not taxi_groups.setup(w, people):
			taxi_groups.queue_free()
			taxi_groups = null
	_set_ground()
	return true


## Plan 0036, step 1 (R2): one material for the walls and the roofs of all the boxes.
func _make_material(index: Dictionary) -> ShaderMaterial:
	var image := Image.new()
	var error := image.load_png_from_buffer(FileAccess.get_file_as_bytes(w_path(TownLook.LOTS)))
	if error != OK:
		push_error("TownField: %s cannot be read." % w_path(TownLook.LOTS))
		image = Image.create_empty(1024, 1, false, Image.FORMAT_RGBA8)
	lots = ImageTexture.create_from_image(image)
	var material := ShaderMaterial.new()
	material.shader = load("res://scenes/world/parts/town_wall.gdshader")
	TownLook.set_values(material, lots)
	material.set_shader_parameter("fronts", load("res://assets/town/fronts.png"))
	material.set_shader_parameter("fronts_more", load("res://assets/town/fronts_more.png"))
	material.set_shader_parameter("foot_shade", clampf(float(index.get("foot_shade", 1.0)) + 0.2, 0.0, 1.0))
	return material


func w_path(file: String) -> String:
	return world.data.root.path_join(file)


## Plan 0036: the light of the windows, and the hours of the shops.
func update_time(minutes: int) -> void:
	var on := 1.0 if DayLight.lamps_on(minutes) else 0.0
	var open := TownFronts.shops_open(minutes)
	_material.set_shader_parameter("night", on)
	_material.set_shader_parameter("open_now", 1.0 if open else 0.0)
	fronts.update_time(on, open)
	if _with_lots:
		scooters.refresh()
		people.update_time(minutes)


## The far town of the ground shader: the mean color of the boxes past their range.
func _set_ground() -> void:
	if world and world._ground_material:
		world._ground_material.set_shader_parameter("town_box_color", far_color)
		world._ground_material.set_shader_parameter("town_box_range", range_end)
		world._ground_material.set_shader_parameter("paved_mask", ground.texture)
		for material: ShaderMaterial in [world._ground_material, world._road_materials.sidewalk]:
			material.set_shader_parameter("yard_mask", ground.yards)
			material.set_shader_parameter("paved_side", float(TownGround.SIDE * TownGround.CHUNKS))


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
			_show(_build(key, _keep_out))
	_make_tall()
	if stand_ins:
		_prepare_places(point, radius)


## PT-95: the known places come after the first frame of the game, as the poles of
## the streets. Their shader and their signs made eight more pipelines in it (1.4 s).
## After the start, a jump of a play test builds them at once.
func _prepare_places(point: Vector3, radius: float) -> void:
	if _prepared:
		stand_ins.prepare_at(point, radius)
		return
	_prepared = true
	_places_wait = true
	RenderingServer.frame_post_draw.connect(func() -> void: _places_wait = false, CONNECT_ONE_SHOT)


## Makes the boxes of the tall buildings that can be made (on the main
## thread: there are about 200 of them).
func _make_tall() -> void:
	for key: Vector2i in _tall:
		if _tall_made.has(key) or not _tall_ready(key):
			continue
		var result := _make(key, _tall[key].records, _keep_out, world.data.chunk_size * TALL_TILE)
		_tall_made[key] = {"middles": result.middles, "boxes": result.boxes, "rings": result.rings, "nodes": []}
		_tops.merge(result.tops, true)
		made += int(result.made)
		left_out += int(result.left_out)
		triangles += int(result.triangles)
		tall_triangles += int(result.triangles)
		fronts.add_chunk("tall_%d_%d" % [key.x, key.y], result.fronts, result.cells)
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


func _process(delta: float) -> void:
	if world == null or counts.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	if camera:
		_focus = camera.global_position
	_set_range_for_height(_focus.y)
	if not _keep_out_read or (not _keep_out_ready and (world.showcase == null or world.showcase.is_built())):
		_read_keep_out()
	if _applied_range != range_end:
		apply_range()
	# Plan 0031, D19: in the start of the web build the town builds after "can
	# move" (on the web its tasks run on the main thread and took the time of
	# the start), but for the houses near the start (start_pending()). On a computer
	# the passes of the start build it (build_start()).
	if world.starting and GameState.web_start():
		if camera != null and Engine.get_frames_drawn() > 0:
			_show_start(camera)
		return
	if _start_box != null:
		_start_box.queue_free()
		_start_box = null
	if _tall_made.size() < _tall.size():
		_make_tall()
	if stand_ins and not _places_wait:
		stand_ins.update(_focus)
	var now := Time.get_ticks_usec()
	var at_once := chunks_at_once((now - _frame_usec) / 1000.0, GameState.web_start())
	_frame_usec = now
	if GameState.web_start():
		_start_tasks()
		_apply_done()
	else:
		# The done chunks first: they make room for new tasks in the same frame.
		_apply_done(at_once)
		_start_tasks(at_once)
	ground.update(_focus, paved_of)
	_free_wait -= delta
	if _free_wait <= 0.0:
		_free_wait = FREE_EVERY_S
		_free_far()


## The paved ground of a chunk (TownGround.parts_of()), or null when the chunk is not loaded.
func paved_of(key: Vector2i) -> Variant:
	if not counts.has(key):
		return TownGround.parts_of({})
	return _chunks[key].paved if _state(key) == 2 else null


func _physics_process(_delta: float) -> void:
	if world == null or counts.is_empty():
		return
	# The camera is at the player or some meters behind.
	var at := Vector2(_focus.x, _focus.z)
	if at.distance_to(_solid_at) > SOLID_MOVE or _solid_chunks != _chunks.size() + _tall_made.size():
		_make_solid(at)


## Plan 0036, R6: the walls of the boxes near the player are solid, on foot and
## on the scooter. A wall stops only from outside: a player who is in a box can go out.
func _make_solid(at: Vector2) -> void:
	_solid_at = at
	_solid_chunks = _chunks.size() + _tall_made.size()
	if _solid == null:
		_solid = StaticBody3D.new()
		_solid.name = "TownSolid"
		_solid.collision_layer = Layers.SOLID
		_solid.collision_mask = 0
		_solid.add_to_group(Player.WALLS_GROUP)
		_solid_shape = ConcavePolygonShape3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = _solid_shape
		_solid.add_child(shape)
		add_child(_solid)
	var faces := solid_faces(boxes_near(at, SOLID_RADIUS), fronts.fences_near(at, SOLID_RADIUS), at, SOLID_RADIUS)
	if world.street_trees != null:
		faces.append_array(trunk_faces(world.street_trees.trunks_near(at, SOLID_RADIUS)))
	_solid_shape.set_faces(faces)


## The triangles of the walls nearer than "radius" of the boxes [ring, base, top], and
## of the walls of the villas [left end, right end, ground]. The front of a triangle is outside.
static func solid_faces(some_boxes: Array, fences: Array, at: Vector2, radius: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for box: Array in some_boxes:
		var ring: PackedVector2Array = box[0]
		for e in ring.size():
			var p := ring[e]
			var q := ring[(e + 1) % ring.size()]
			if p.distance_squared_to(q) < 0.01 or at.distance_to(Geometry2D.get_closest_point_to_segment(at, p, q)) > radius:
				continue
			var normal := Vector2(p.y - q.y, q.x - p.x).normalized() * SOLID_OUT
			_solid_quad(out, p + normal, q + normal, box[1], box[2])
	for fence: Array in fences:
		_solid_quad(out, fence[0], fence[1], float(fence[2]) - 1.0, float(fence[2]) + FENCE_HIGH)
		_solid_quad(out, fence[1], fence[0], float(fence[2]) - 1.0, float(fence[2]) + FENCE_HIGH)
	return out


## The sides of the trunks (x, y, z, radius). The front of a triangle is outside.
static func trunk_faces(trunks: PackedVector4Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for trunk in trunks:
		var middle := Vector2(trunk.x, trunk.z)
		var before := middle + Vector2(trunk.w, 0.0)
		for i in TRUNK_SIDES:
			var next := middle + Vector2.from_angle(-TAU * (i + 1) / TRUNK_SIDES) * trunk.w
			_solid_quad(out, before, next, trunk.y - 0.5, trunk.y + TRUNK_HIGH)
			before = next
	return out


static func _solid_quad(out: PackedVector3Array, p: Vector2, q: Vector2, low: float, high: float) -> void:
	var a := Vector3(p.x, low, p.y)
	var b := Vector3(q.x, low, q.y)
	var c := Vector3(q.x, high, q.y)
	var d := Vector3(p.x, high, p.y)
	out.append_array(PackedVector3Array([a, d, c, a, c, b]))


## Plan 0036, R5: frees the chunks far behind. They build again when the player comes back.
func _free_far() -> void:
	var far: Array[Vector2i] = []
	for key: Vector2i in _chunks:
		if _state(key) == 2 and _distance_to(key) > range_end + FREE_MARGIN:
			far.append(key)
	for key in far:
		var chunk: Dictionary = _chunks[key]
		for node: MeshInstance3D in chunk.nodes:
			node.queue_free()
		var tops: Dictionary = chunk.tops
		for cell: Vector2i in tops:
			if is_same(_tops.get(cell), tops[cell]):
				_tops.erase(cell)
		made -= int(chunk.made)
		left_out -= int(chunk.left_out)
		triangles -= int(chunk.triangles)
		fronts.remove_chunk("%d_%d" % [key.x, key.y])
		_chunks.erase(key)


func _state(key: Vector2i) -> int:
	return int(_chunks.get(key, {}).get("state", 0))


func _distance_to(key: Vector2i) -> float:
	return _distance_from(key, _focus)


func _distance_from(key: Vector2i, point: Vector3) -> float:
	var size := world.data.chunk_size
	var dx := maxf(maxf(key.x * size - point.x, point.x - (key.x + 1) * size), 0.0)
	var dz := maxf(maxf(key.y * size - point.z, point.z - (key.y + 1) * size), 0.0)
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


## Plan 0036, step 2 (R8): the start of the web build makes the houses nearer than
## START_NEAR_M before "can move". Without them, I stood in an empty street, and the first
## frame with the walls took 2.3 s: the browser compiles a shader at its first use. So
## "can move" also waits for their first draw.
const START_NEAR_M := 100.0


## The chunks nearer to the point than "radius" that can be made and are not made.
func pending_near(point: Vector3, radius: float) -> int:
	var n := 0
	for key: Vector2i in counts:
		if _state(key) != 2 and _distance_from(key, point) < minf(radius, range_end) and _can_make(key):
			n += 1
	return n


## Makes the nearest chunk of pending_near() on the main thread. False: there is none.
func build_near(point: Vector3, radius := START_NEAR_M) -> bool:
	var best := Vector2i.ZERO
	var best_distance := minf(radius, range_end)
	var found := false
	for key: Vector2i in counts:
		var d := _distance_from(key, point)
		if d < best_distance and _state(key) == 0 and _can_make(key):
			best_distance = d
			best = key
			found = true
	if not found:
		return false
	if not _keep_out_read:
		_read_keep_out()
	_chunks[best] = {"state": 1}
	_show(_build(best, _keep_out))
	return true


## True while "can move" waits for the houses near the start (the web build).
func start_pending(point: Vector3) -> bool:
	return not counts.is_empty() and (_start_drawn < 0 or Engine.get_frames_drawn() <= _start_drawn
			or pending_near(point, START_NEAR_M) > 0)


## The first draws of the town in the start of the web build: the parts near the camera, and
## a box of START_BOX_M in front of it, too small to see (at Bãi Trước no chunk is near).
func _show_start(camera: Camera3D) -> void:
	if pending_near(_focus, START_NEAR_M) > 0:
		_start_drawn = -1
		return
	if _start_drawn >= 0:
		return
	_start_drawn = Engine.get_frames_drawn()
	fronts.show_start(camera)
	var at := TownFronts.start_place(camera)
	var ring: Array = []
	for corner: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]:
		ring.append_array([at.x + corner.x * TownFronts.START_BOX_M, at.z + corner.y * TownFronts.START_BOX_M])
	var record := ["start", at.y, at.y + 0.1, "flat", "#808080", "#808080", ring, [0, 0, 0, 0], 0.0, [0, 0, 1, at.y, at.y], 0, 1]
	var made_box := _make(Vector2i.ZERO, [record], {})
	if not made_box.parts.is_empty():
		_start_box = _add_mesh(Vector2i.ZERO, made_box.parts[0], 0.0, "Start")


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


## The chunks that the town builds at the same time, by the time of the last frame.
## Report 0036: with 2 chunks and frames of 500 ms (CI), a view from Núi Lớn waited
## 49 s for its 60 chunks. At 60 frames each second it stays at MAX_TASKS. The tasks of
## the web build ("web") run on the main thread: always MAX_TASKS.
static func chunks_at_once(frame_ms: float, web: bool) -> int:
	return MAX_TASKS if web else clampi(int(frame_ms / TASK_FRAME_MS), MAX_TASKS, MOST_TASKS)


func _start_tasks(at_once := MAX_TASKS) -> void:
	# Each task must be waited for once (WorkerThreadPool): the done tasks now.
	var running: Array[int] = []
	for id in _task_ids:
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
		else:
			running.append(id)
	_task_ids = running
	while _tasks < at_once:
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
			_task.call(best, _keep_out)
		else:
			_task_ids.append(WorkerThreadPool.add_task(_task.bind(best, _keep_out), false, "town chunk"))


func _exit_tree() -> void:
	for id in _task_ids:
		WorkerThreadPool.wait_for_task_completion(id)
	_task_ids.clear()


func _task(key: Vector2i, keep_out: Dictionary) -> void:
	var start := Time.get_ticks_usec()
	var result := _build(key, keep_out)
	most_build_us = maxi(most_build_us, Time.get_ticks_usec() - start)
	build_us += Time.get_ticks_usec() - start
	_mutex.lock()
	_done.append(result)
	_mutex.unlock()


func _apply_done(at_most := MAX_APPLY_PER_FRAME) -> void:
	_mutex.lock()
	var ready := _done.slice(0, at_most)
	_done = _done.slice(at_most)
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
		var size := world.data.chunk_size * (TALL_TILE if made_parts == _tall_made else 1)
		for key: Vector2i in made_parts:
			# (A box has its middle in its chunk; the largest one reaches less than BOX_REACH m.)
			if not Rect2(Vector2(key) * size, Vector2(size, size)).grow(radius + BOX_REACH).has_point(at):
				continue
			var boxes: PackedFloat32Array = made_parts[key].get("boxes", PackedFloat32Array())
			var rings: Array = made_parts[key].get("rings", [])
			for i in rings.size():
				var k := i * BOX_STRIDE
				if at.distance_to(Vector2(boxes[k], boxes[k + 1])) < radius + boxes[k + 5]:
					out.append([rings[i], boxes[k + 2], boxes[k + 3]])
	return out


## Plan 0036, PT-99: the walls of the town that face the point and are nearer than
## "radius", with nothing between: {"fronts", "sides", "plain"} (a side wall with a
## window is no plain wall), and the middle of each plain one.
func walls_that_face(eye: Vector2, radius: float) -> Dictionary:
	var out := {"fronts": 0, "sides": 0, "plain": 0, "where": []}
	var size := world.data.chunk_size
	var near := boxes_near(eye, radius)
	for key: Vector2i in _chunks:
		if not Rect2(Vector2(key) * size, Vector2(size, size)).grow(radius + BOX_REACH).has_point(eye):
			continue
		var some: PackedFloat32Array = _chunks[key].get("sides", PackedFloat32Array())
		for i in range(0, some.size(), TownWalls.SIDE_STRIDE):
			if _faces(eye, Vector2(some[i], some[i + 1]), Vector2(some[i + 2], some[i + 3]), radius, near):
				out.sides += 1
				if some[i + 4] < 0.5:
					out.plain += 1
					out.where.append(Vector2(some[i] + some[i + 2], some[i + 1] + some[i + 3]) * 0.5)
		some = fronts.fronts_of("%d_%d" % [key.x, key.y])
		for i in range(0, some.size(), TownWalls.FRONT_STRIDE):
			if _faces(eye, Vector2(some[i], some[i + 1]), Vector2(some[i + 2], some[i + 3]), radius, near):
				out.fronts += 1
	return out


## True when the wall a -> b is nearer than "radius", turns at most 60 degrees away
## from the point, and no box is between.
static func _faces(eye: Vector2, a: Vector2, b: Vector2, radius: float, near: Array) -> bool:
	var middle := (a + b) * 0.5
	var to := eye - middle
	var far := to.length()
	if far > radius or far < 0.5:
		return false
	var normal := Vector2(a.y - b.y, b.x - a.x).normalized()
	if normal.dot(to / far) < 0.5:
		return false
	var from := middle + normal * 0.3
	for box: Array in near:
		var ring: PackedVector2Array = box[0]
		for e in ring.size():
			if Geometry2D.segment_intersects_segment(from, eye, ring[e], ring[(e + 1) % ring.size()]) != null:
				return false
	return true


func _show(result: Dictionary) -> void:
	var key: Vector2i = result.key
	_chunks[key] = {"state": 2, "middles": result.middles, "boxes": result.boxes, "rings": result.rings, "nodes": [],
			"tops": result.tops, "made": result.made, "left_out": result.left_out, "triangles": result.triangles,
			"sides": result.sides, "paved": result.paved}
	_tops.merge(result.tops, true)
	made += int(result.made)
	left_out += int(result.left_out)
	triangles += int(result.triangles)
	fronts.add_chunk("%d_%d" % [key.x, key.y], result.fronts, result.cells)
	for part: Dictionary in result.parts:
		_chunks[key].nodes.append(_add_mesh(key, part, range_end, "Town"))
		(_chunks[key].nodes[-1] as Node3D).visible = world.hidden == null or not world.hidden.chunk_hidden(key)
	# Report 0031, D-0031-06: only apply_range() sets _applied_range. A chunk that
	# came after a change of the preset and before _process() set it here, so
	# the range of the ground (the far town) and of the nodes before stayed old.


func _add_mesh(key: Vector2i, part: Dictionary, end: float, prefix: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.arrays, [], {}, TownWalls.FORMAT)
	mesh.surface_set_material(0, _material)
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
	return node


## Plan 0037, R1: hides the chunks that the eye does not see (HiddenParts). The tall
## buildings show always.
func show_seen() -> void:
	for key: Vector2i in _chunks:
		var seen := not world.hidden.chunk_hidden(key)
		for node: MeshInstance3D in _chunks[key].get("nodes", []):
			node.visible = seen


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
	# A task has the grid of its start (_start_tasks()): a read in a worker thread
	# during this assignment stopped the game (PT-100, plan 0036).
	_keep_out = keep_out_grid(kept)
	_keep_out_read = true
	_keep_out_ready = world.showcase == null or world.showcase.is_built()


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
func _kept(ring: PackedVector2Array, middle: Vector2, grid: Dictionary) -> bool:
	var on_walk := Callable()
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	# (A box out of the area of the showcase needs no test of its points.)
	if world.showcase and _showcase_area.size() >= 3 and _showcase_box.intersects(box):
		on_walk = _on_walk
	return is_left_out(ring, middle, keep_out_near(grid, box), on_walk)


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
	var most := maxf(step, TOP_CELL)
	# PT-94: the roofs come first. They stop most of the lines in the town, and the height of the ground costs much more.
	var points := PackedVector3Array()
	while d < length - 1.0:
		var p := eye.lerp(target, d / length)
		var roof: Variant = _tops.get(Vector2i(floori(p.x / TOP_CELL), floori(p.z / TOP_CELL)))
		if roof == null:
			points.append(p)
		elif int(roof[1]) != tag:
			if p.y < float(roof[0]):
				return false
			points.append(p)
		d += clampf(d * 0.01, step, most)
	return not world.data.is_under_ground(points)


## Runs in a worker thread (or at once in prepare_at()): the mesh arrays of the
## boxes of a chunk.
func _build(key: Vector2i, keep_out: Dictionary) -> Dictionary:
	var path := world.data.root.path_join(FOLDER).path_join("%d_%d.json" % [key.x, key.y])
	var parsed: Variant = JSON.parse_string(GeoData.read_text(path))
	var result := _make(key, records_of(parsed, _with_lots) if parsed is Dictionary else [], keep_out)
	result.paved = TownGround.parts_of(parsed if parsed is Dictionary else {})
	return result


## Plan 0036, step 2 (R7): the records of a chunk that the game shows. With the lots
## of the streets of the old center (DataLots), the boxes under them ("replaced") are
## out, and the houses on the lots ("lots", tools/geo/geodata/town_lots.py) are in.
static func records_of(chunk: Dictionary, with_lots: bool) -> Array:
	var all: Array = chunk.get("buildings", [])
	if not with_lots or not chunk.has("lots"):
		return all
	var gone := {}
	for i: float in chunk.replaced:
		gone[int(i)] = true
	var out: Array = []
	for i in all.size():
		if not gone.has(i):
			out.append(all[i])
	return out + (chunk.lots as Array)


## The mesh arrays of the boxes of these records of a chunk. cell_m: a larger cell (the tall boxes).
func _make(key: Vector2i, records: Array, keep_out: Dictionary, cell_m := 0.0) -> Dictionary:
	var size := cell_m if cell_m > 0.0 else world.data.chunk_size
	# The mesh is at the middle of its chunk: a visibility range is measured
	# from the origin of the node.
	var origin := Vector3((key.x + 0.5) * size, 0.0, (key.y + 0.5) * size)
	var walls := TownWalls.new(origin)
	var tops := {}
	var boxes := PackedFloat32Array()
	var middles := PackedVector3Array()
	var rings := []
	var count := 0
	var out := 0
	for b: Array in records:
		var flat := PackedFloat32Array(b[6])
		var ring := PackedVector2Array()
		ring.resize(flat.size() / 2)
		var middle := Vector2.ZERO
		for i in ring.size():
			ring[i] = Vector2(flat[i * 2], flat[i * 2 + 1])
			middle += ring[i]
		if ring.size() < 3:
			continue
		middle /= ring.size()
		if _kept(ring, middle, keep_out):
			out += 1
			continue
		var base := float(b[1])
		var top := float(b[2])
		walls.add(b, ring, middle)
		count += 1
		middles.append(Vector3(middle.x, top, middle.y))
		# 24 bits: a float of 32 bits keeps it exactly.
		var tag := str(b[0]).hash() & 0xFFFFFF
		# The reach of the outline from its middle (boxes_seen(): the face toward the eye).
		var reach := 0.0
		for p in ring:
			reach = maxf(reach, p.distance_to(middle))
		boxes.append_array(PackedFloat32Array([middle.x, middle.y, base, top, tag, reach]))
		rings.append(ring)
		_rasterize(ring, middle, top, tag, tops)
	var parts := []
	if walls.triangles() > 0:
		parts.append({"origin": origin, "arrays": walls.arrays()})
	return {"key": key, "parts": parts, "made": count, "left_out": out, "triangles": walls.triangles(), "middles": middles,
			"boxes": boxes, "rings": rings, "tops": tops, "fronts": walls.fronts, "cells": walls.cells,
			"sides": walls.sides}
