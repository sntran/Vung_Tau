class_name VungTau
extends Node3D
## The real ground of Vũng Tàu (plan 0005): ground chunks, the sea with the
## tide, the sky, the sun, the roads, the trees (plan 0020), and the landmark markers.
##
## The ground is in chunks of 256 m. Each chunk with data has a far mesh from
## the overview grid all the time, so there is never a hole. Near the player,
## a worker thread makes a finer mesh, and the far mesh hides when the fine
## mesh is ready. Near chunks also have collision, roads, and trees.
##
## The ground has detail levels by distance (report 0005, D-0005-10): a near
## chunk is 4 x 4 patches of 64 m, each with a grid of 2 m, 4 m, or 8 m by its
## distance; a mid chunk has a grid of 8 m; and a far tile has a grid of 16 m,
## 32 m, or 64 m. The skirts of the meshes hide the gaps between the levels.
## The sun shadow uses a mesh of 8 m for each near chunk.

## The detail of a chunk: the far mesh only, the mid mesh (8 m), or the near mesh (2 m).
enum Detail { FAR, MID, NEAR }

## The near chunks (collision, roads, and trees) are nearer than this.
const NEAR_DISTANCE := 300.0
## The distance at which a chunk goes back to less detail, so that it does not change at each step.
const HYSTERESIS := 60.0
const MID_STRIDE := 4
## A near chunk has PATCHES x PATCHES patches.
const PATCHES := 4
## A patch changes its grid back to a coarser one only this much farther than the limit.
const PATCH_HYSTERESIS := 20.0
## A far tile has FAR_TILE x FAR_TILE chunks.
const FAR_TILE := 4
## The ground detail of each quality preset (D-0005-10): the distances (m) to
## which a near patch has a grid of 2 m and of 4 m (then 8 m), the distance of
## the mid chunks (a grid of 8 m), and the distances to which a far tile has a
## grid of 16 m and of 32 m (then 64 m). Low uses the coarser grids sooner,
## and has a third far limit: past it, a far tile has a grid of 128 m. The far
## ground was the largest part of the triangles on the streets of Ba Cu.
const GROUND_DETAIL := {
	"low": {"near": [50.0, 140.0], "mid": 400.0, "far": [400.0, 1000.0, 2500.0]},
	"medium": {"near": [100.0, 250.0], "mid": 800.0, "far": [2000.0, 4000.0]},
	"high": {"near": [150.0, 400.0], "mid": 1000.0, "far": [2500.0, 5000.0]},
	"ultra": {"near": [150.0, 400.0], "mid": 1000.0, "far": [3000.0, 6000.0]},
}

## The ground detail now (Quality.apply() sets it with set_ground_detail()).
static var ground_detail: Dictionary = GROUND_DETAIL.high
static var ground_preset := "high"
## The boulders stay this far from the line of the Hòn Bà path (more than
## their size) and from the shrine of Hòn Bà (m), so that the player walks there
## and sees the islet at the end of the path.
const PATH_CLEAR := 4.0
## On the islet and near it, the walk along the path is narrower (m more than the size of the boulders).
const ISLAND_PATH_CLEAR := 0.5
## The boulders of a small island also lie on the low rocks (rock mask
## LOW_ROCK_MIN or more) up to this distance from it (m).
const ISLAND_REACH := 10.0
const LOW_ROCK_MIN := 0.3
const SHRINE_CLEAR := 12.0
## The boulders stay this far from the trunk of a hill tree, more than their radius (m).
const TRUNK_CLEAR := 1.0
## The player cannot walk into water deeper than this (R13).
const MAX_WATER_DEPTH := 0.5
## A point at this distance or less from the line of the Hòn Bà ridge is on
## the ridge, when its ground is not higher than the ridge top plus RIDGE_ABOVE.
const RIDGE_MARGIN := 1.0
const RIDGE_ABOVE := 0.3
const MAX_TASKS := 2
const MAX_APPLY_PER_FRAME := 1
## Trees and scrub do not grow lower than this.
const FOREST_LOWEST := 2.0
## A point is tree ground when the tree cover (cover.png, R) is more than this.
const FOREST_COVER := 0.5
## The calm water around Bãi Trước: little foam (report 0005, D-0005-07).
const CALM_BAY_RADIUS := 1200.0
const NIGHT_AMBIENT := Color("#373C4F")
const TWILIGHT_AMBIENT := Color("#C8A48E")
## The ambient light of the day: a warm grey (the warm and sunny look of
## data/look/grading.json). With the blue #BCD0E2, the trees in the shade were
## blue green.
const DAY_AMBIENT := Color("#CECDC8")
const MARKER_HEIGHT := 30.0
const MARKER_SPACING := 120.0
const MARKER_STACK := 16.0
const TEXTURE_ROOT := "res://assets/textures/ground/"
## The looks of shaders/street.gdshader.
const STREET_LOOKS := {"asphalt": 0, "concrete": 1, "lines": 2, "sidewalk": 3}
## _line_is_open(): the distance between two looks (m).
const SIGHT_STEP := 4.0
## The tiles of the footways (report 0026, D-0026-17): the side of the texture
## (m), the tiles on a side, and the colors of the tiles and of the joints.
const PAVING_TEXTURE_M := 1.6
const PAVING_TILES := 4
const PAVING_COLOR := Color("#9a7562")
const PAVING_JOINT := Color("#6f5a4e")
## The light of the haze of the far land at night, of its light in the day (D-0026-15).
const FAR_HAZE_NIGHT := 0.08
const TEXTURE_COLORS := {"sand": Color("#D9C79E"), "grass": Color("#6E8A47"), "rock": Color("#7D766C"),
		"town": Color("#B3ADA3"), "wood": Color("#3F5A2C"), "asphalt": Color("#4A4A4C"),
		"concrete": Color("#A9A59C")}

var data: GeoData
var sun: DirectionalLight3D
## The sun that the sky shows. It gives no light to the land.
var sun_in_sky: DirectionalLight3D
var moon: DirectionalLight3D
var environment: Environment
var sea: MeshInstance3D
## The tide model (D12), or null when tide.json is not there.
var tide: TideModel
## The highest sea level of the last 12 hours.
## The clock time (minutes) and the day of the last update_time().
var time_shown := Vector2i(0, 1)
var last_high := -100.0
## The sea level now, in meters above mean sea level.
var sea_level := 0.0
## The line of the Hòn Bà ridge in game coordinates, its top height, and its width (R8h).
var ridge_points := PackedVector2Array()
var ridge_top := -INF
var ridge_width := 4.0
## The load time in milliseconds of each near chunk, for PT-37.
var load_times: Array[float] = []
## The parts of the load of each near chunk, for PT-37 (ms): {"key", "ms" (from the question
## to the frame that shows it), "queue" (the wait for a thread), "build" (the
## work of the thread), "show" (the wait for the main thread)}.
var loads: Array[Dictionary] = []
var _ground_material: ShaderMaterial
var _sea_material: ShaderMaterial
## The colors of the sea of shaders/water.gdshader, before the grading of the hour.
const SEA_DEEP := Color(0.04, 0.22, 0.32)
const SEA_SHALLOW := Color(0.16, 0.48, 0.5)
var _road_materials: Dictionary = {}
## The band of rocks around the Hòn Bà path (R8h): polygons in game X, Z.
var band_polygons: Array[PackedVector2Array] = []
var street_trees: StreetTrees
## The poles, the wires, and the lamps of the old center, or null (--look=old).
var street_poles: StreetPoles
## Plan 0037, R19: the quán cóc at the corners and in the shade, or null.
var quan_coc: QuanCoc
## Plan 0037, step 5: the places of the things that stand at the curb, or null.
var standing: Standing
## All trees in their three forms (plan 0020).
var trees: TreeField
## The far form of the hill trees (D-0005-01).
var canopy: HillCanopy
## The outlines of the small islands in game X, Z, and their bounds.
var _islands: Array[PackedVector2Array] = []
var _island_bounds: Array[Rect2] = []
## The hill tree values (data/trees/types.json, "hills"), their areas, and
## the sizes of the variants of each hill type: type -> [[height, radius], ...].
var _hill_settings: Dictionary = {}
var _hill_areas: Array = []
var _hill_sizes: Dictionary = {}
## The land cover (cover.png: R tree cover, G bushes, B grass, A bare ground),
## the canopy heights (canopy.png) and their place, and the tree tops of the
## canopy map in each near chunk: Vector2i -> PackedFloat32Array of x, z,
## height, crown radius (report 0005, D-0005-09; plan 0020, R10a).
var _cover_image: Image
var _canopy_image: Image
var _canopy_place: Dictionary = {}
var _canopy_trees: Dictionary = {}
var sea_objects: SeaObjects
var roadworks: Roadworks
## The known places of plan 0008: the stand-ins, the stairs, and the jetty.
var places: KnownPlaces
## The name labels of the landmarks (plan 0005, R15). Plan 0008 (D5, R4): they
## show only with the debug key F3.
var markers: Array[Label3D] = []
## The rows of parked scooters (plan 0023, R9a).
var parked: ParkedRows
## The morning exercise at Bãi Trước (plan 0023, R9d).
var exercise: MorningExercise
## The showcase of Bãi Trước (plan 0026): the median, the sidewalks, the walls, and the stand-ins.
var showcase: Showcase
## The rare sights of the streets (plan 0038, R12).
var sights: StreetSights
## Plan 0009, phase 2: the boxes of the buildings of the town.
var town: TownField
## Report 0009, D-0009-16: the water of the land.
var inland_water: InlandWater
## Plan 0009, phase 3: the houses of World on the streets.
var houses: StreetHouses
## The houses of the streets of the old center from the data of 2019, or null (--look=old).
var data_lots: DataLots
## Plan 0032, R7: the traffic of the streets, or null (--look=old).
var traffic: Traffic
## Plan 0040, R2: the near forms of the vehicles round me.
var near_forms: NearForms
## Report 0009, Q14: the land around the play area on the horizon.
var mainland: MainlandFar
## The showcase builds its parts when the view is nearer than this to its area
## (m), some in each frame (ms), so that the start of the world does not wait
## for them (report 0026, D-0026-12).
const SHOWCASE_NEAR_M := 600.0
## Plan 0031, D19 (D7): the player can move when the start within this
## distance is ready (start_ready()); the rest of the world builds after.
const START_M := 150.0
## Plan 0031, D19: the time of each frame for the far stairs after "can move"
## in the start of the web build (ms). A computer makes a whole stairs in a
## frame, as before (stairs_budget_ms()).
const STAIRS_FRAME_MS := 8.0
const SHOWCASE_FRAME_MS := 8.0
## Plan 0031, D12: the load by time. While the player cannot move (Main sets
## "starting"), the world builds the start with at least this time of each
## frame (ms): the ground and the steps of the showcase (D19: the town, the far
## tiles, and the far stairs come after "can move"). Then the world builds the
## rest with a small part of each frame, as before.
const START_FRAME_MS := 100.0
## Plan 0031, D19: the start of the web build takes the time of the last frame
## for its work (all the time of each frame, D12), at most this (ms). On the web
## of the workspace a frame took about 1.4 s, and 100 ms of work in each frame
## made the start mostly frames. Before "can move", a computer keeps START_FRAME_MS: in CI the
## first frames of a run with no shader cache took 28 s to 37 s more with the
## time of the last frame (report 0031, round 4, run 492).
const START_FRAME_MAX_MS := 1000.0
## Plan 0037, step 3: between the first frame and "can move", the work of the web build takes this
## many times the time of the last draw. The player cannot move yet, so fewer draws come before it.
const START_DRAW_TIMES := 3.0
## The end of the work of the start in the last frame (Time.get_ticks_usec()), or -1.
var _start_frame_usec := -1
## The end of the time of the start in this frame (Time.get_ticks_msec()).
var _start_end_msec := 0.0
## Plan 0031, D19: true when the world was settled one time after the start
## (a computer builds the rest of the world with the passes of the start until then).
var _settled_once := false
var starting := false
## The count of the things that the world started or applied (the ground and
## the town), so that the start knows when a pass did nothing.
var _work := 0
## The season values of the game day (R12a), from Season.of_day().
var season: Dictionary = {}
var _season_day := -1
var _surface_image: Image
## The rock mask (1 for the bare rock of the rocky coasts and the islands).
var _rock_image: Image
## The preset of the far boulders now.
var _boulder_preset := ""
var _chunks: Dictionary = {}  # Vector2i -> {"detail", "wanted", "far", "tile", "fine", "busy", "asked", "patches", "heights", "changed_frame"}
var _far_tiles: Dictionary = {}  # Vector2i -> MeshInstance3D
## Plan 0037, R2: the shade of the sun.
var sun_shade: SunShade
## Plan 0037, R1: what the eye in a street does not see (null: no table).
var hidden: HiddenParts
## The groups of the still parts of the showcase (_group_showcase_parts()).
var _showcase_parts: Array[Dictionary] = []
var _far_dirty: Dictionary = {}  # Vector2i -> true: a far tile that shows other chunks now
var _far_parts: Dictionary = {}  # Vector2i -> the vertices of a far tile and the indices of each of its chunks
var _far_strides: Dictionary = {}  # Vector2i -> the grid step of the tile now, in overview samples
## The preset of the far clumps of the hill trees now.
var _canopy_preset := ""
## The preset of the mesh of the mainland now (report 0009, Q14).
var _mainland_preset := ""
var _done: Array = []
var _mutex := Mutex.new()
var _tasks := 0
## Plan 0031, D17: the first prepare_at() (the start) marks its parts.
var _profiled := false
## The handles of the tasks in other threads (D-0031-06).
var _task_ids: Array[int] = []
var _focus := Vector3.ZERO


## Sets the ground detail for a quality preset (D-0005-10).
static func set_ground_detail(preset: String) -> void:
	ground_preset = preset if GROUND_DETAIL.has(preset) else "low"
	ground_detail = GROUND_DETAIL[ground_preset]


## Builds the world. Returns false when the geodata is not there.
func setup(folder := GeoData.ROOT) -> bool:
	data = GeoData.open(folder)
	if data == null:
		push_error("VungTau: no geodata in %s. Run the geodata workflow." % folder)
		return false
	tide = TideModel.open(data.root.path_join("tide.json"))
	var ridge: Dictionary = data.world.get("hon_ba_ridge", {})
	for p: Array in ridge.get("points", []):
		ridge_points.append(Vector2(p[0], p[1]))
	ridge_top = float(ridge.get("top_m", -INF))
	ridge_width = float(ridge.get("width_m", 4.0))
	for polygon: Dictionary in ridge.get("band", {}).get("polygons", []):
		var points := PackedVector2Array()
		for p: Array in polygon.get("outline", []):
			points.append(Vector2(p[0], p[1]))
		band_polygons.append(points)
	for island: Dictionary in data.world.get("islands", []):
		var outline := PackedVector2Array()
		for p: Array in island.get("outline", []):
			outline.append(Vector2(p[0], p[1]))
		if outline.size() < 3:
			continue
		var bounds := Rect2(outline[0], Vector2.ZERO)
		for p: Vector2 in outline:
			bounds = bounds.expand(p)
		_islands.append(outline)
		_island_bounds.append(bounds)
	StartProfile.mark("setup(): the data of the build")
	_make_environment()
	StartProfile.mark("setup(): the environment")
	_read_cover()
	StartProfile.mark("setup(): the cover")
	_make_materials()
	StartProfile.mark("setup(): the materials")
	_make_sea()
	StartProfile.mark("setup(): the sea")
	hidden = HiddenParts.open(folder, data.chunk_size)
	_make_far_ground()
	StartProfile.mark("setup(): the far ground")
	_make_markers()
	StartProfile.mark("setup(): the markers")
	canopy = HillCanopy.new()
	canopy.name = "HillCanopy"
	add_child(canopy)
	canopy.setup(self)
	set_canopy(true)
	StartProfile.mark("setup(): the canopy of the hills")
	trees = TreeField.new()
	trees.name = "Trees"
	add_child(trees)
	trees.setup(TreeLibrary.shared())
	_read_hill_settings()
	StartProfile.mark("setup(): the tree field")
	# The lots of the data (not with --look=old) come before the street trees: no tree
	# stands in a house.
	if DataLots.wanted():
		data_lots = DataLots.new()
		data_lots.name = "DataLots"
		add_child(data_lots)
		if not data_lots.setup(self):
			data_lots.queue_free()
			data_lots = null
		StartProfile.mark("setup(): the lots of the data")
	if data_lots:
		street_poles = StreetPoles.new()
		street_poles.name = "StreetPoles"
		add_child(street_poles)
		if not street_poles.setup(self):
			street_poles.queue_free()
			street_poles = null
		StartProfile.mark("setup(): the poles and the wires of the streets")
	street_trees = StreetTrees.new()
	if data_lots:
		street_trees.skip = data_lots.has_lot_at
	street_trees.setup(data.root.path_join("trees.json"), trees)
	StartProfile.mark("setup(): the street trees")
	sea_objects = SeaObjects.new()
	sea_objects.name = "SeaObjects"
	add_child(sea_objects)
	sea_objects.setup(data.root.path_join("sea_objects.json"))
	StartProfile.mark("setup(): the sea objects")
	roadworks = Roadworks.new()
	roadworks.name = "Roadworks"
	add_child(roadworks)
	if not roadworks.setup(data.root.path_join("roadworks.json")):
		roadworks.queue_free()
		roadworks = null
	StartProfile.mark("setup(): the roadworks")
	places = KnownPlaces.new()
	places.name = "KnownPlaces"
	add_child(places)
	# Plan 0031, D17: the stairs come in prepare_at() (near the point) and in the passes of the start.
	places.setup(self, KnownPlaces.CONFIG, true)
	StartProfile.mark("setup(): the known places")
	parked = ParkedRows.new()
	parked.name = "ParkedRows"
	add_child(parked)
	parked.setup(self)
	StartProfile.mark("setup(): the parked rows")
	# Plan 0032, R7: the traffic on the streets of the data (Q3: not with --look=old).
	if data_lots:
		standing = Standing.load_file()
		_make_traffic()
		_make_quan_coc()
		StartProfile.mark("setup(): the traffic")
	exercise = MorningExercise.new()
	exercise.name = "MorningExercise"
	add_child(exercise)
	exercise.setup(self)
	StartProfile.mark("setup(): the morning exercise")
	showcase = Showcase.new()
	showcase.name = "Showcase"
	add_child(showcase)
	showcase.built.connect(_group_showcase_parts)
	showcase.setup(self)
	StartProfile.mark("setup(): the showcase")
	# Plan 0009, phase 3: the houses of World on the streets, before the town
	# (the town leaves out its boxes under their lots).
	houses = StreetHouses.new()
	houses.name = "StreetHouses"
	add_child(houses)
	if not houses.setup(self):
		houses.queue_free()
		houses = null
	elif parked:
		parked.add_houses(self, houses)
	StartProfile.mark("setup(): the street houses")
	town = TownField.new()
	town.name = "Town"
	add_child(town)
	if not town.setup(self):
		town.queue_free()
		town = null
	elif town.people != null and traffic != null:
		town.people.vehicles = traffic.near
		town.people.wide = traffic.wide_near
		town.people.my_ride = traffic.my_ride
		town.people.riders = traffic.sidewalk_riders
		traffic.people_on_road = town.people.on_road
		traffic.sidewalk = town.people.ride_way
		traffic.walkers = town.people.near
		traffic.ground = func(p: Vector2) -> float: return ground_height(p.x, p.y)
		sights = StreetSights.new()
		sights.name = "StreetSights"
		add_child(sights)
		if not sights.setup(traffic, town.taxi_groups, func() -> bool: return starting):
			sights.queue_free()
			sights = null
	StartProfile.mark("setup(): the town")
	near_forms = NearForms.new()
	if traffic != null and traffic.view != null:
		near_forms.sources.append(traffic.view)
	if town != null and town.scooters != null:
		near_forms.sources.append(town.scooters)
	add_child(near_forms)
	sun_shade = SunShade.new()
	sun_shade.name = "SunShade"
	add_child(sun_shade)
	sun_shade.setup(self)
	inland_water = InlandWater.new()
	inland_water.name = "InlandWater"
	add_child(inland_water)
	if not inland_water.setup(self):
		inland_water.queue_free()
		inland_water = null
	StartProfile.mark("setup(): the water of the land")
	mainland = MainlandFar.new()
	mainland.name = "MainlandFar"
	add_child(mainland)
	if not mainland.setup(self):
		mainland.queue_free()
		mainland = null
	StartProfile.mark("setup(): the mainland")
	return true


## F3 shows and hides the name labels with the debug overlay (plan 0008, R4).
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_F3:
		set_markers_visible(not markers_visible())


func set_markers_visible(on: bool) -> void:
	for label in markers:
		label.visible = on


func markers_visible() -> bool:
	return not markers.is_empty() and markers[0].visible


## Builds the near chunks around the point at once (not in a worker thread), so
## that the ground has collision before the player stands on it. Near the
## showcase, also all its parts when "with_showcase" (they have collision too).
func prepare_at(point: Vector3, radius := 64.0, with_showcase := true, town_radius := INF) -> void:
	_focus = point
	if with_showcase and _showcase_wanted(point):
		showcase.build_all()
	# Plan 0031, D17: the stairs of the known places near the point (they show
	# nearer than KnownPlaces.NEAR_END); the others come after the first frame.
	if places:
		places.build_stairs_near(point, maxf(radius, KnownPlaces.NEAR_END))
	_profile("prepare_at(): the stairs near the point")
	# Each chunk in the radius at the detail that the world wants for it now: a
	# near chunk with its patches, a mid chunk with its mid grid. (A near build of
	# all chunks in the radius was built again at the mid detail after it; on
	# High in CI a shot then waited more than 120 s for the ground, PT-76.)
	_update_wanted()
	for key: Vector2i in _chunks:
		var state: Dictionary = _chunks[key]
		if _distance_to_chunk(key) > radius or state.busy or state.wanted == Detail.FAR \
				or state.detail == state.wanted:
			continue
		state.asked = Time.get_ticks_msec()
		state.busy = true
		_tasks += 1
		var detail := int(state.wanted)
		_build_chunk(key, detail, _patch_strides(key) if detail == Detail.NEAR else {})
	_apply_all_done()
	_profile("prepare_at(): the chunks")
	# The patches of a chunk that was near before have the grids of the point
	# before. The world built them again one in each frame: 71 patches took 73
	# frames, more than 60 s on High in CI (PT-76, the CI of 52e373a).
	for key: Vector2i in _chunks:
		var state: Dictionary = _chunks[key]
		if _distance_to_chunk(key) > radius or state.busy or not state.has("heights"):
			continue
		var patches: Dictionary = state.get("patches", {})
		for at: Vector2i in patches:
			var patch: Dictionary = patches[at]
			var stride := _patch_stride(key, at, patch.stride)
			if patch.busy or stride == patch.stride:
				continue
			patch.busy = true
			_tasks += 1
			_build_patch(key, at, stride, state.heights)
	_apply_all_done()
	_profile("prepare_at(): the patches")
	_update_hidden()
	# The far tiles with the grids of the point. The world makes one again in
	# each frame, so a measure soon after a fly saw the finer grids of the
	# point before (S2 of PT-73: 323 000 triangles, not 288 000).
	for tile: Vector2i in _far_tiles:
		var stride := _far_stride(tile)
		if stride != _far_strides[tile] or _far_dirty.has(tile):
			_far_strides[tile] = stride
			_rebuild_far_tile(tile)
	_profile("prepare_at(): the far tiles")
	# Plan 0009, phase 2: the boxes of the town in the range of the preset.
	# Plan 0031, D17: at the start only the chunks in town_radius; the other
	# chunks come after the first frame in the tasks of the town (D12).
	if town:
		town.prepare_at(point, minf(town_radius, TownField.range_end))
	_profile("prepare_at(): the town")
	# Report 0032, D-0032-02: the sidewalks of the old center, at once, after the
	# start (the jump of a play test). At the start they build after the first
	# frame, and "can move" waits for the near ones.
	if data_lots and _profiled:
		data_lots.build_all()
	_profiled = true


## Shows each finished build now, not some in each frame.
func _apply_all_done() -> void:
	while true:
		_mutex.lock()
		var left := _done.size()
		_mutex.unlock()
		if left == 0:
			break
		_apply_done()


# --- Queries -----------------------------------------------------------------

## The ground height at a game point (exact near the player).
func ground_height(x: float, z: float) -> float:
	return data.height_at(x, z, true)


## True when the player can stand at the point: the water is not deeper than
## 0.5 m (R13). On the Hòn Bà ridge, the ridge must be dry. A step from the
## point "from" that does not go into deeper water is also allowed, so that
## the player can always walk back out of the water (the floor of the data is
## almost flat in places, and the tide can rise under the player). On the
## floor of a known place (the deck of the jetty, plan 0008), the player can
## always stand.
func can_stand(point: Vector3, from := Vector3.INF) -> bool:
	if places != null:
		# floor_at() is -INF where no place has a floor.
		var floor_y := places.floor_at(point.x, point.z)
		if floor_y > -INF and point.y >= floor_y - 0.5:
			return true
	var ground := ground_height(point.x, point.z)
	if is_on_ridge(point) and ground <= ridge_top + RIDGE_ABOVE:
		return sea_level < ground
	if ground >= sea_level - MAX_WATER_DEPTH:
		return true
	return from != Vector3.INF and ground >= ground_height(from.x, from.z)


## True when the point is on the Hòn Bà rock path: on its line or in its band of rocks.
func is_on_ridge(point: Vector3) -> bool:
	if ridge_points.size() < 2:
		return false
	var at := Vector2(point.x, point.z)
	for polygon: PackedVector2Array in band_polygons:
		if Geometry2D.is_point_in_polygon(at, polygon):
			return true
	for i in ridge_points.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(at, ridge_points[i], ridge_points[i + 1])
		if closest.distance_to(at) <= ridge_width / 2.0 + RIDGE_MARGIN:
			return true
	return false


## True when the Hòn Bà ridge is dry: the sea is below the ridge top.
func is_ridge_dry() -> bool:
	return sea_level < ridge_top


## The road at a game point, or {}.
func road_at(point: Vector3) -> Dictionary:
	return data.road_at(point.x, point.z)


## The start point of the player: on the coast road near Bãi Trước, facing the beach.
## The start point: a start of data/geo/starts.json (plan 0009, R16), else
## the point of the coast road nearest to the middle of the box.
func spawn(start_id := "") -> Dictionary:
	if start_id != "":
		var start := start_point(start_id)
		if not start.is_empty():
			return start
		push_warning("VungTau: no start %s in data/geo/starts.json" % start_id)
	var coast: String = data.homestay.get("coast_road", "")
	var best := Vector3.ZERO
	var best_distance := INF
	for road: Dictionary in data.roads:
		if coast == "" or road.name != coast:
			continue
		for p: Array in road.points:
			var d := Vector2(p[0], p[2]).length()
			if d < best_distance:
				best_distance = d
				best = Vector3(p[0], p[1], p[2])
	var beach := data.landmark("bai_truoc")
	var look := Vector2.ZERO
	if not beach.is_empty():
		look = Vector2(beach.position[0], beach.position[1])
	var to := look - Vector2(best.x, best.z)
	var yaw := rad_to_deg(atan2(-to.x, -to.y)) if to.length() > 1.0 else 0.0
	best.y = ground_height(best.x, best.z) + 0.05
	return {"position": best, "yaw": yaw}


## The roads that a start can stand on.
const START_ROAD_TYPES := ["primary", "secondary", "tertiary", "residential", "unclassified",
		"living_street", "pedestrian", "service", "alley"]


## A start of data/geo/starts.json: on the nearest point of its road (or of
## any street) to its landmark, facing the landmark; or on the middle of its
## road (or of its OSM way), facing along the road; or, with "at" (game x, z),
## on the point of its road nearest to "at", facing along the road. {} when
## the start or its parts are not there.
func start_point(start_id: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(GeoData.read_text("res://data/geo/starts.json"))
	if not parsed is Dictionary:
		return {}
	var start: Dictionary = {}
	for record: Dictionary in parsed.get("starts", []):
		if record.id == start_id:
			start = record
	if start.is_empty():
		return {}
	var road_name: String = start.get("road", "")
	var way := int(start.get("way", 0))
	var target := Vector2.INF
	if start.has("at"):
		target = Vector2(float(start.at[0]), float(start.at[1]))
	elif start.has("landmark"):
		var mark := data.landmark(start.landmark)
		if mark.is_empty():
			return {}
		target = Vector2(mark.position[0], mark.position[1])
	var best := Vector3.INF
	var best_distance := INF
	var ahead := Vector3.ZERO
	for road: Dictionary in data.roads:
		if road_name != "" and road.name != road_name:
			continue
		if way != 0 and int(road.id) != way:
			continue
		if road_name == "" and not START_ROAD_TYPES.has(road.type):
			continue
		var points: Array = road.points
		if target == Vector2.INF:
			# The middle of the road.
			var i := points.size() / 2
			var p: Array = points[i]
			var q: Array = points[mini(i + 1, points.size() - 1)]
			best = Vector3(p[0], p[1], p[2])
			ahead = Vector3(q[0], q[1], q[2])
			break
		for i in points.size():
			var p: Array = points[i]
			var d := target.distance_to(Vector2(p[0], p[2]))
			if d < best_distance:
				best_distance = d
				best = Vector3(p[0], p[1], p[2])
				if start.has("at"):
					var q: Array = points[mini(i + 1, points.size() - 1)]
					ahead = Vector3(q[0], q[1], q[2])
	if start.has("at") and best != Vector3.INF:
		target = Vector2.INF
	if best == Vector3.INF:
		return {}
	var to := (target - Vector2(best.x, best.z)) if target != Vector2.INF else Vector2(ahead.x - best.x, ahead.z - best.z)
	var yaw := rad_to_deg(atan2(-to.x, -to.y)) if to.length() > 0.5 else 0.0
	best.y = ground_height(best.x, best.z) + 0.05
	return {"position": best, "yaw": yaw}


## The fine ground mask of the showcase (plan 0026, R3, R4): R the lawns, G the
## paving, over the box from origin (x, z of the game) of size (m).
func set_showcase_ground(mask: Texture2D, origin: Vector2, size: Vector2) -> void:
	_ground_material.set_shader_parameter("detail_mask", mask)
	_ground_material.set_shader_parameter("detail_origin", origin)
	_ground_material.set_shader_parameter("detail_size", size)
	_ground_material.set_shader_parameter("detail_on", 1.0 if mask != null else 0.0)


## The texture of the paving of the showcase ground (plan 0026, R12): its side (m) and its tint.
func set_showcase_paving(texture: Texture2D, size_m: float, tint: Color, mean: Color, gain := 1.0) -> void:
	_ground_material.set_shader_parameter("paving_texture", texture)
	_ground_material.set_shader_parameter("paving_textured", texture != null)
	_ground_material.set_shader_parameter("paving_size", size_m)
	_ground_material.set_shader_parameter("paving_tint", tint)
	_ground_material.set_shader_parameter("paving_gain", gain)
	_ground_material.set_shader_parameter("paving_color", mean)
	_ground_material.set_shader_parameter("paving_color_b", mean)


## Shows or hides the far form of the hill trees: the clumps, and the canopy
## and the tree cover of the ground (D-0005-01). PT-33 compares the hills
## with it and without it (then the ground under the trees is grass).
func set_canopy(on: bool) -> void:
	canopy.visible = on
	_ground_material.set_shader_parameter("tree_cover", 1.0 if on else 0.0)
	_ground_material.set_shader_parameter("canopy_near", (HillCanopy.NEAR_HIDE - 80.0) if on else 1.0e9)
	_ground_material.set_shader_parameter("canopy_far", (HillCanopy.NEAR_HIDE + 120.0) if on else 2.0e9)


## The detail of the chunk at a game point, for the tests.
func detail_at(point: Vector3) -> int:
	var state: Dictionary = _chunks.get(data.chunk_of(point.x, point.z), {})
	return state.get("detail", -1)


## The chunk at a game point, for the record of a miss of PT-37 (report 0034,
## D-0034-04): its key, its detail (-1 when there is no chunk), the detail that
## it needs, and the frame (Engine.get_process_frames()) of its last change by
## _show_fine() or _show_far() (-1 when it did not change).
func chunk_record(point: Vector3) -> Dictionary:
	var key := data.chunk_of(point.x, point.z)
	var state: Dictionary = _chunks.get(key, {})
	return {"key": key, "detail": int(state.get("detail", -1)), "wanted": int(state.get("wanted", -1)),
			"changed_frame": int(state.get("changed_frame", -1))}


## True when each chunk, each patch of a near chunk, and each far tile has the
## detail that it needs, and no worker is busy.
func is_settled() -> bool:
	if _tasks > 0:
		return false
	for key: Vector2i in _chunks:
		var state: Dictionary = _chunks[key]
		if state.wanted != state.detail:
			return false
		var patches: Dictionary = state.get("patches", {})
		for at: Vector2i in patches:
			if patches[at].stride != _patch_stride(key, at, patches[at].stride):
				return false
	for tile: Vector2i in _far_tiles:
		if _far_strides[tile] != _far_stride(tile):
			return false
	if not _far_dirty.is_empty():
		return false
	if town and town.pending() > 0:
		return false
	if places and places.pending_stairs() > 0:
		return false
	# Report 0032, D-0032-02: the sidewalks of the old center build after the
	# first frame, and the poles and the wires show after it.
	if data_lots and data_lots.pending() > 0:
		return false
	if street_poles and street_poles.pending() > 0:
		return false
	return true


## The far tiles that must still get another grid: 0 when the start made them right.
func far_tiles_to_change() -> int:
	var count := 0
	for tile: Vector2i in _far_tiles:
		count += int(_far_strides[tile] != _far_stride(tile))
	return count


## What is_settled() still waits for, in words (empty when it is settled), for
## the message of a play test (report 0031, D-0031-06: in CI the ground of a
## view of PT-54 did not settle in 90 s, and the screenshot showed it whole).
func unsettled_reason() -> String:
	var parts: Array[String] = []
	if _tasks > 0:
		parts.append("%d tasks of the ground" % _tasks)
	var chunks := 0
	var patches := 0
	for key: Vector2i in _chunks:
		var state: Dictionary = _chunks[key]
		if state.wanted != state.detail:
			chunks += 1
		var chunk_patches: Dictionary = state.get("patches", {})
		for at: Vector2i in chunk_patches:
			if chunk_patches[at].stride != _patch_stride(key, at, chunk_patches[at].stride):
				patches += 1
	var tiles := 0
	for tile: Vector2i in _far_tiles:
		if _far_strides[tile] != _far_stride(tile) or _far_dirty.has(tile):
			tiles += 1
	if chunks > 0:
		parts.append("%d chunks" % chunks)
	if patches > 0:
		parts.append("%d patches" % patches)
	if tiles > 0:
		parts.append("%d far tiles" % tiles)
	if town and town.pending() > 0:
		parts.append("%d chunks of the town" % town.pending())
	if places and places.pending_stairs() > 0:
		parts.append("%d stairs of the known places" % places.pending_stairs())
	if data_lots and data_lots.pending() > 0:
		parts.append("%d tiles of the sidewalks" % data_lots.pending())
	if street_poles and street_poles.pending() > 0:
		parts.append("the poles and the wires of the streets")
	return ", ".join(parts)


func loaded_counts() -> Dictionary:
	var counts := {"far": 0, "mid": 0, "near": 0, "busy": _tasks}
	for state: Dictionary in _chunks.values():
		counts[["far", "mid", "near"][state.detail]] += 1
	return counts


# --- Time and light ----------------------------------------------------------

## Sets the sun and the sky for the clock time (D9, R14).
func update_time(minutes: int, day: int) -> void:
	time_shown = Vector2i(minutes, day)
	if tide:
		var now := GameCalendar.unix_time(day, minutes)
		sea_level = tide.level(now)
		# The highest water of the last 12 hours: the sand below it is still wet (D-0005-09).
		var high := sea_level
		for i in range(1, 25):
			high = maxf(high, tide.level(now - i * 1800.0))
		last_high = high
	sea.position.y = sea_level
	_ground_material.set_shader_parameter("sea_level", sea_level)
	_ground_material.set_shader_parameter("last_high", last_high)
	if day != _season_day:
		_apply_season(day)
	if town:
		town.update_time(minutes)
	if street_poles:
		street_poles.update_time(minutes)
	if roadworks:
		roadworks.update_time(minutes)
	if traffic:
		traffic.minute = minutes
	if quan_coc:
		quan_coc.update_time(minutes)
	if parked:
		parked.update_time(minutes)
	if exercise:
		exercise.update_time(minutes)
	if showcase:
		showcase.update_time(minutes)
	if not Wind.held:
		var wind := Wind.of_time(TreeLibrary.shared().settings.get("wind", {}), minutes)
		Wind.apply(wind.direction, wind.strength)
	var origin: Dictionary = data.world.get("origin", {})
	var sun_now := SunPosition.at(float(origin.get("lat", 10.35)), float(origin.get("lon", 107.08)),
			GameCalendar.day_of_year(day), minutes)
	var elevation: float = sun_now.elevation
	var direction := SunPosition.direction(elevation, sun_now.azimuth)
	_point_light(sun, direction)
	# The light starts before sunrise: at civil twilight (-6 degrees), people see well.
	var sun_up := smoothstep(-3.0, 6.0, elevation)
	var twilight := smoothstep(-9.0, 1.0, elevation)
	var high := smoothstep(4.0, 25.0, elevation)
	sun.visible = elevation > -3.0
	sun.light_energy = 1.2 * sun_up
	sun.light_color = Color("#FFA45C").lerp(Color("#FFF6E8"), high)
	moon.visible = elevation < 2.0
	moon.light_energy = 0.15 * (1.0 - twilight)
	# The physical sky gives almost no light near sunrise, so the ambient light
	# is a color: blue at night, warm in the twilight, the sky color in the day.
	var ambient := NIGHT_AMBIENT.lerp(TWILIGHT_AMBIENT, twilight).lerp(DAY_AMBIENT, high)
	environment.ambient_light_color = ambient
	environment.ambient_light_energy = lerpf(0.35, 0.75, twilight)
	environment.tonemap_exposure = lerpf(1.5, 1.0, high)
	environment.fog_light_color = ambient.darkened(0.15)
	environment.fog_light_energy = lerpf(0.25, 1.0, twilight)
	# The light of the haze of the far land (report 0026, D-0026-15).
	var haze_light := lerpf(FAR_HAZE_NIGHT, 1.0, twilight)
	_ground_material.set_shader_parameter("far_haze_light", haze_light)
	if canopy:
		for each: ShaderMaterial in [canopy.material, canopy.dense_material]:
			if each:
				each.set_shader_parameter("far_haze_light", haze_light)
	var colors := sky_colors(elevation)
	# The beauty pass (plan 0026, R13): the grading of the hour.
	var grade := Grading.at(minutes, Quality.current_renderer(), sun.shadow_enabled)
	if not grade.is_empty():
		environment.tonemap_exposure *= float(grade.exposure)
		# Plan 0037, R3: the sun is strong and almost white, and the shade is dark and cool.
		sun.light_energy = float(grade.sun) * sun_up
		sun.light_color = Color("#FFA45C").lerp(grade.sun_day, high)
		ambient = NIGHT_AMBIENT.lerp(TWILIGHT_AMBIENT, twilight).lerp(grade.shade_day, high)
		environment.ambient_light_energy = float(grade.ambient)
		environment.ambient_light_sky_contribution = clampf(float(grade.sky_light), 0.0, 1.0)
		var day_mix := clampf(float(grade.day_mix), 0.0, 1.0)
		colors[0] = colors[0].lerp(grade.day_sky_top, day_mix)
		colors[1] = colors[1].lerp(grade.day_sky_horizon, day_mix)
		environment.fog_light_color = environment.fog_light_color.lerp(grade.day_haze, day_mix)
		environment.adjustment_enabled = true
		environment.adjustment_saturation = float(grade.saturation)
		environment.adjustment_contrast = float(grade.contrast)
		environment.adjustment_brightness = float(grade.brightness)
		environment.tonemap_agx_contrast = float(grade.agx_contrast)
		environment.tonemap_agx_white = float(grade.agx_white)
		environment.adjustment_color_correction = Grading.tint_texture(grade)
		sun.light_color = sun.light_color.lerp(grade.sun_color, clampf(float(grade.sun_warmth), 0.0, 1.0))
		var mix := clampf(float(grade.sky_mix), 0.0, 1.0)
		colors[0] = colors[0].lerp(grade.sky_top, mix)
		colors[1] = colors[1].lerp(grade.sky_horizon, mix)
		# The shade of the golden hour takes the blue of the sky (with no SDFGI).
		environment.ambient_light_color = ambient.lerp(grade.ambient_color, clampf(float(grade.ambient_mix), 0.0, 1.0))
		# Low has no glow by day: with the renderer of the web it takes 11 % of a frame, and the
		# picture stays almost the same (plan 0037, step 1).
		environment.glow_enabled = float(grade.glow) > 0.0 and (ground_preset != "low" or high < 0.5)
		environment.glow_intensity = float(grade.glow)
		environment.fog_density = float(grade.haze)
		# The far forest keeps the saturation of the day in the golden hour of the
		# Mobile renderer (report 0026, D-0026-23, audit 6).
		var far_saturation := 1.0 + float(grade.get("far_saturation", 0.0))
		_ground_material.set_shader_parameter("far_saturation", far_saturation)
		if canopy:
			for each: ShaderMaterial in [canopy.material, canopy.dense_material]:
				if each:
					each.set_shader_parameter("far_saturation", far_saturation)
		environment.fog_light_color = environment.fog_light_color.lerp(grade.haze_color, mix)
		# The sea is a grey blue, not cyan (report 0026, D-0026-06).
		if _sea_material:
			var sea := clampf(float(grade.sea_mix), 0.0, 1.0)
			_sea_material.set_shader_parameter("deep_color", SEA_DEEP.lerp(grade.sea_deep, sea))
			_sea_material.set_shader_parameter("shallow_color", SEA_SHALLOW.lerp(grade.sea_shallow, sea))
			_sea_material.set_shader_parameter("gloss_roughness", lerpf(Grading.SEA_ROUGHNESS, float(grade.sea_roughness), sea))
			_sea_material.set_shader_parameter("gloss_specular", lerpf(Grading.SEA_SPECULAR, float(grade.sea_specular), sea))
	sun_in_sky.visible = sun.visible
	sun_in_sky.global_basis = sun.global_basis
	sun_in_sky.light_color = sun.light_color
	# In the renderer of the web, the sun with shade has little energy (Grading._for_web()): the low sun was
	# a dark spot in the bright sky at 17:00 (2026-12-25).
	sun_in_sky.light_energy = sun.light_energy if grade.is_empty() else lerpf(float(grade.sun_in_sky) * sun_up, sun.light_energy, high)
	var sky_material := environment.sky.sky_material as ProceduralSkyMaterial
	sky_material.sky_top_color = colors[0]
	sky_material.sky_horizon_color = colors[1]
	sky_material.ground_horizon_color = colors[1].darkened(0.2)
	sky_material.ground_bottom_color = colors[0].darkened(0.6)
	if not grade.is_empty():
		# The light that comes back from the ground in the sun. The horizon keeps the
		# color of the sky: it shows as a line between the sea and the sky.
		sky_material.ground_bottom_color = sky_material.ground_bottom_color.lerp((grade.day_bounce as Color).darkened(0.25), high)


## The plants follow the season of the game date (R12a): the hill grass, the
## hill trees, and the street trees.
func _apply_season(day: int) -> void:
	_season_day = day
	season = Season.of_day(day)
	_ground_material.set_shader_parameter("dryness", season.dryness)
	TreeLibrary.shared().apply_season(day)
	if canopy:
		canopy.apply_season(season)


## The colors of the sky (the top and the horizon) for the sun elevation in degrees.
## The sky of the day is a soft blue, paler at the horizon (the warm and sunny
## look). The old top #4C8BD0 was too strong a blue, and the pale #9FC0E2 of
## the hazy photos of 2025 made the town grey.
static func sky_colors(elevation: float) -> Array[Color]:
	var keys := [
		[-12.0, Color("#03070F"), Color("#0A1324")],
		[-6.0, Color("#16234A"), Color("#4B4A6A")],
		[-1.0, Color("#33528A"), Color("#E0875A")],
		[6.0, Color("#4D7DBE"), Color("#F0B07C")],
		[20.0, Color("#6FA4DC"), Color("#D8E5EE")],
	]
	if elevation <= keys[0][0]:
		return [keys[0][1], keys[0][2]]
	for i in range(1, keys.size()):
		if elevation <= keys[i][0]:
			var t: float = (elevation - keys[i - 1][0]) / (keys[i][0] - keys[i - 1][0])
			return [(keys[i - 1][1] as Color).lerp(keys[i][1], t), (keys[i - 1][2] as Color).lerp(keys[i][2], t)]
	return [keys[-1][1], keys[-1][2]]


static func _point_light(light: DirectionalLight3D, toward_light: Vector3) -> void:
	var up := Vector3.UP if absf(toward_light.y) < 0.99 else Vector3.FORWARD
	light.basis = Basis.looking_at(-toward_light, up)


## Plan 0032, R7: the traffic, when the routes of the traffic are there.
func _make_traffic() -> void:
	var routes := TrafficRoutes.load_file()
	if routes == null:
		push_warning("VungTau: no routes of the traffic (%s)" % TrafficRoutes.PATH)
		return
	traffic = Traffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.minute = GameState.minutes
	traffic.preset = ground_preset
	if not traffic.setup(routes, Content.traffic, {"seed": GameState.day, "ways": WideWays.load_file(), "standing": standing}):
		traffic.queue_free()
		traffic = null
		return
	# Some lots of the data go into a road: their houses are solid.
	traffic.keep_out = data_lots.outside_point
	traffic.sees = _line_is_open
	# R7: the arguments (on the web, the URL: traffic=off|some|town) can give the level.
	if Traffic.LEVELS.has(GameState.arg_value("traffic")):
		traffic.level = GameState.arg_value("traffic")


func _make_quan_coc() -> void:
	quan_coc = QuanCoc.new()
	quan_coc.name = "QuanCoc"
	add_child(quan_coc)
	if not quan_coc.setup(standing):
		quan_coc.queue_free()
		quan_coc = null
		return
	quan_coc.minute = GameState.minutes
	quan_coc.floor_of = func(at: Vector3) -> float:
		return ParkedRows.floor_at(self, at, RoadBuilder.carriageway_parts(data, data.chunk_of(at.x, at.z)))


## D-0032-04: true when no lot, no box of the town, and no ground is on the line
## from an eye to a point. It looks each SIGHT_STEP m (D11: the traffic asks for
## many lines). The corner of a house between two looks counts as open: then a
## vehicle stays, or comes at another place.
func _line_is_open(eye: Vector3, at: Vector3) -> bool:
	# The table of the hidden parts answers for the far places at once (PT-94: a line of 250 m has 60 steps).
	if hidden and eye.distance_squared_to(_focus) < 0.01 and hidden.place_hidden(at.x, at.z):
		return false
	return (data_lots == null or not data_lots.on_line(Vector2(eye.x, eye.z), Vector2(at.x, at.z), SIGHT_STEP)) \
			and (town == null or town.clear_line(eye, at, SIGHT_STEP))


# --- Streaming ---------------------------------------------------------------

func _process(delta: float) -> void:
	if data == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera:
		_focus = camera.global_position
	_update_hidden()
	sea.global_position = Vector3(snappedf(_focus.x, 64.0), sea_level, snappedf(_focus.z, 64.0))
	if sea_objects:
		sea_objects.update_sea(sea_level, delta)
	if canopy and _canopy_preset != ground_preset:
		_canopy_preset = ground_preset
		canopy.set_preset(ground_preset)
	if mainland and _mainland_preset != ground_preset:
		_mainland_preset = ground_preset
		mainland.set_preset(ground_preset)
	if _boulder_preset != ground_preset:
		_boulder_preset = ground_preset
		for key: Vector2i in _chunks:
			if _chunks[key].fine:
				BoulderBuilder.set_preset(_chunks[key].fine, ground_preset)
	# After the first frame (report 0026, D-0026-12).
	# The steps of the showcase wait while the ground builds chunks: the loads
	# of the models of World in other threads made the first ground of PT-33
	# slower than 30 s in CI.
	if starting:
		_build_start()
		return
	_start_frame_usec = -1
	if traffic and camera:
		traffic.preset = ground_preset
		traffic.update(camera.global_position, -camera.global_basis.z, delta)
	# Plan 0031, D19: on a computer the rest of the world builds with the passes
	# of the start until the world is settled, as before D19; only the clock and
	# the scooter do not wait for it.
	var web := GameState.web_start()
	if not web and not _settled_once:
		_settled_once = is_settled()
	if rest_in_start_passes(web, _settled_once):
		_build_start()
		return
	if _showcase_wanted(_focus) and Engine.get_frames_drawn() > 0 and _tasks == 0:
		showcase.build_some(SHOWCASE_FRAME_MS)
	_update_wanted()
	_start_tasks()
	_update_patches()
	_update_far_strides()
	_apply_done()
	# Plan 0031, D17 and D19: the stairs that wait, after "can move". The web
	# build makes them in steps of STAIRS_FRAME_MS in each frame (a whole stairs
	# took 0.7 s on a computer); a computer makes a whole stairs in a frame.
	if places and Engine.get_frames_drawn() > 0:
		places.build_next_stairs(stairs_budget_ms(GameState.web_start()))


func _profile(part: String) -> void:
	if not _profiled:
		StartProfile.mark(part)


## Report 0031, D-0031-06: starts a task in another thread and keeps its
## handle, so that the world can wait for it (a task of a world that the game
## frees ran on freed memory: an abort at the quit in CI).
func add_task(task: Callable, description: String) -> void:
	_task_ids = _task_ids.filter(func(id: int) -> bool:
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			return false
		return true)
	# The web build has no threads: --no-threads does the same on a computer.
	if GameState.has_arg("no-threads"):
		task.call()
		return
	_task_ids.append(WorkerThreadPool.add_task(task, false, description))


## The tasks of the world that are not waited for yet.
func task_count() -> int:
	return _task_ids.size()


func _exit_tree() -> void:
	for id in _task_ids:
		WorkerThreadPool.wait_for_task_completion(id)
	_task_ids.clear()


## Plan 0031, D12: the passes of the start in one frame, for START_FRAME_MS at
## least (80 % of the frame with a limit of the frame rate). When a pass does nothing while work of other threads goes on (the
## ground, the town, the files of a model of the showcase), the frame waits for
## it, to the end of START_FRAME_MS: at 1 frame each second, a frame that ends
## at once costs one second. On the web the tasks run on the main thread, so
## each pass builds a part.
func _build_start() -> void:
	_build_start_passes()
	_start_frame_usec = Time.get_ticks_usec()


## Plan 0031, D12 and D19: the time of the work of the start in a frame (ms).
## In the start of the web build ("web"): the time of the last frame (the frame
## of the work before and its draw), START_FRAME_MS at least and
## START_FRAME_MAX_MS at most. On a computer: START_FRAME_MS, as before. With a
## limit of the frame rate the engine sleeps for the rest of each frame: the
## start takes that time too (80 % of a frame at least). The caller gives
## takes_draw_time() for "web", and START_DRAW_TIMES for "times" in the start of the web build.
static func start_budget_ms(last_frame_ms: float, max_fps: int, web := true, times := 1.0) -> float:
	var budget := clampf(last_frame_ms * times, START_FRAME_MS, START_FRAME_MAX_MS * times) if web else START_FRAME_MS
	if max_fps > 0:
		budget = maxf(budget, 0.8 * 1000.0 / max_fps)
	return budget


## True when the work of the start takes as long as the draw of the last frame: on
## the web, and on a computer for the rest after "can move" (report 0036: in CI a
## frame took 700 ms, so 100 ms of work in each frame made the rest take 32 s).
## With a draw of less than START_FRAME_MS nothing changes.
static func takes_draw_time(web: bool, before_can_move: bool) -> bool:
	return web or not before_can_move


## True when a pass of the start can build a step of the showcase: before "can move",
## or when the ground is ready. A step can hold a frame for some seconds in CI, and the
## chunks of the town near the showcase come after its last step (report 0036).
static func showcase_may_build(before_can_move: bool, ground_ready: bool) -> bool:
	return before_can_move or ground_ready


## The time of the showcase in one pass of the start (ms). On a computer: one step or
## SHOWCASE_FRAME_MS, so that the next pass comes in the same frame. With all the time
## that is left ("left_ms"), a frame had one pass only, with one far tile and one patch
## (report 0036). The passes of the web build have no far tiles: all the time, as before.
static func showcase_pass_ms(left_ms: float, web: bool) -> float:
	return left_ms if web else minf(left_ms, SHOWCASE_FRAME_MS)


## The time of the sidewalks and the poles in a frame of the start (ms): the part of
## start_budget_ms() that the passes left ("left_ms"), START_FRAME_MS at least.
## With 100 ms in each frame of 600 ms, the start of the web build on Ba Cu was
## mostly frames (report 0035, audit 4). A computer: START_FRAME_MS, as before.
static func lots_budget_ms(left_ms: float, web: bool) -> float:
	return maxf(left_ms, START_FRAME_MS) if web else START_FRAME_MS


## The time that the sidewalks and the poles have in this frame (ms).
func lots_time_ms() -> float:
	return lots_budget_ms(_start_end_msec - Time.get_ticks_msec(), GameState.web_start())


## Plan 0031, D19: the time of each frame for the far stairs after "can move"
## (ms): STAIRS_FRAME_MS in the start of the web build ("web"), INF on a
## computer (a whole stairs in a frame, as before).
static func stairs_budget_ms(web: bool) -> float:
	return STAIRS_FRAME_MS if web else INF


## True while the world builds with the passes of the start: before "can move"
## ("starting"), and on a computer until the world is settled one time. The
## sidewalks and the poles take lots_time_ms() of a frame then (report 0032, D-0032-02).
func builds_start() -> bool:
	return starting or rest_in_start_passes(GameState.web_start(), _settled_once)


## Plan 0031, D19: true when the world builds the rest after "can move" (the
## far tiles, the town, the far stairs) with the passes of the start: on a
## computer, until the world is settled one time, as before D19 (report 0031,
## round 4: with one pass in each frame, 28 far tiles held PT-38 for 60 s in
## CI). The start of the web build ("web") makes them with a small part of each frame.
static func rest_in_start_passes(web: bool, settled_once: bool) -> bool:
	return not web and not settled_once


func _build_start_passes() -> void:
	var now := Time.get_ticks_usec()
	var last_frame_ms := (now - _start_frame_usec) / 1000.0 if _start_frame_usec >= 0 else 0.0
	var web := GameState.web_start()
	var budget := start_budget_ms(last_frame_ms, Engine.max_fps, takes_draw_time(web, starting),
			START_DRAW_TIMES if web and starting and Engine.get_frames_drawn() > 0 else 1.0)
	var end := Time.get_ticks_msec() + budget
	_start_end_msec = end
	while true:
		var before := _work
		var steps := showcase.steps_left() if showcase != null else 0
		# Plan 0031, D19: the start of the web build builds only what the player
		# needs to move (the ground and the showcase near the start). Its far
		# tiles, town, and far stairs build after "can move", with a small part
		# of each frame. A computer builds them in these passes, as before D19.
		_update_wanted()
		_start_tasks()
		_update_patches()
		if not web:
			_update_far_strides()
		_apply_all_done()
		if not web:
			if town:
				_work += town.build_start()
			# Plan 0031, D17: one stairs of the known places in each pass, after the first frame.
			if places and Engine.get_frames_drawn() > 0 and places.build_next_stairs():
				_work += 1
		elif town and Engine.get_frames_drawn() > 0 and _tasks == 0 and town.build_near(_focus):
			# Plan 0036, step 2 (R8): the houses near the start, the nearest first.
			_work += 1
		var left := end - Time.get_ticks_msec()
		if _showcase_wanted(_focus) and Engine.get_frames_drawn() > 0 and _tasks == 0 and left > 0 \
				and showcase_may_build(starting, starting or is_settled()):
			showcase.build_some(showcase_pass_ms(left, web))
		var moved := _work != before or (showcase != null and showcase.steps_left() != steps)
		if Time.get_ticks_msec() >= end:
			return
		if not moved:
			var others := _tasks > 0 or (not web and town != null and town.busy()) \
					or (showcase != null and showcase.waits_for_files() and _showcase_wanted(_focus))
			if not others:
				return
			OS.delay_usec(2000)


## True when the point is on stairs: the stairs of the known places and the
## steps in the openings of the low wall of the beach (plan 0018, D5).
func on_stairs(point: Vector3) -> bool:
	if places != null and places.stairs_at(point):
		return true
	return showcase != null and showcase.on_steps(point)


## The level of the water of the land at a point, or -INF (plan 0018, D5).
func inland_level_at(x: float, z: float) -> float:
	return inland_water.level_at(x, z) if inland_water != null else -INF


## True when the sand of the surface mask is at the point and the fine mask
## of the showcase has no paving, lawn, or bed there (the walk of the sea
## next to the beach is on cells of sand of the coarse mask: report 0018,
## D-0018-04).
func sand_at(x: float, z: float) -> bool:
	if surface_at(x, z).r < 0.5:
		return false
	if showcase != null:
		var fine := showcase.ground_at(x, z)
		if fine.r >= 0.5 or fine.g >= 0.5 or fine.b >= 0.5:
			return false
	return true


## True while the showcase near the point is not built yet: its parts come
## in steps after the first frame (plan 0018, report 0018, D-0018-03: a
## scooter waits for them).
func showcase_pending(point: Vector3) -> bool:
	# Plan 0031, D19: only the steps of the showcase within START_M of the point.
	return showcase != null and not showcase.is_built() and showcase.pending_near(point, START_M)


## Plan 0031, D19 (D7): true when the start at the point is ready: the ground
## and the roads of each chunk within START_M (at the detail that the world
## wants, with its patches), the stairs of the known places and the steps of
## the showcase within START_M, and on the web the houses of the town within
## TownField.START_NEAR_M. The rest of the town, the far tiles, the far stairs, and
## the far part of the showcase build after it. The play tests keep
## is_settled() for their waits.
func start_ready(point: Vector3) -> bool:
	return start_waits_for(point).is_empty()


## What start_ready() still waits for, in words (empty when it is ready).
func start_waits_for(point: Vector3) -> String:
	var parts: Array[String] = []
	var chunks := 0
	var patches := 0
	for key: Vector2i in _chunks:
		if _distance_from(key, point) >= START_M:
			continue
		var state: Dictionary = _chunks[key]
		if state.busy or state.wanted != state.detail:
			chunks += 1
		var chunk_patches: Dictionary = state.get("patches", {})
		for at: Vector2i in chunk_patches:
			if chunk_patches[at].busy or chunk_patches[at].stride != _patch_stride(key, at, chunk_patches[at].stride):
				patches += 1
	if chunks > 0:
		parts.append("%d chunks of the ground" % chunks)
	if patches > 0:
		parts.append("%d patches" % patches)
	if places and places.stairs_pending_near(point, START_M):
		parts.append("the stairs of the known places")
	if showcase_pending(point):
		parts.append("the showcase")
	# Report 0035, D-0035-13: only the sidewalks that the player sees near the start.
	if data_lots and data_lots.pending_near(Vector2(point.x, point.z), DataLots.SEEN_RANGE) > 0:
		parts.append("the sidewalks")
	if street_poles and not street_poles.is_shown():
		parts.append("the poles and the wires of the streets")
	# Plan 0036, step 2 (R8): on a computer the passes of the start build the town.
	if town and GameState.web_start() and town.start_pending(point):
		parts.append("the houses near the start")
	return ", ".join(parts)


## True when the showcase has parts to build and the point is near its area.
func _showcase_wanted(point: Vector3) -> bool:
	return showcase != null and not showcase.is_built() and showcase.distance_to(point) < SHOWCASE_NEAR_M


func _distance_to_chunk(key: Vector2i) -> float:
	return _distance_from(key, _focus)


func _distance_from(key: Vector2i, point: Vector3) -> float:
	var size := data.chunk_size
	var dx := maxf(maxf(key.x * size - point.x, point.x - (key.x + 1) * size), 0.0)
	var dz := maxf(maxf(key.y * size - point.z, point.z - (key.y + 1) * size), 0.0)
	return Vector2(dx, dz).length()


func _update_wanted() -> void:
	for key: Vector2i in _chunks:
		var state: Dictionary = _chunks[key]
		var distance := _distance_to_chunk(key)
		var margin := HYSTERESIS if state.detail != Detail.FAR else 0.0
		var wanted := Detail.FAR
		if distance < NEAR_DISTANCE + (margin if state.detail == Detail.NEAR else 0.0):
			wanted = Detail.NEAR
		elif distance < float(ground_detail.mid) + margin:
			wanted = Detail.MID
		state.wanted = wanted
		state.distance = distance
		if wanted == Detail.FAR and state.detail != Detail.FAR:
			_show_far(key)


func _start_tasks() -> void:
	if _tasks >= MAX_TASKS:
		return
	# The nearest chunk that needs a finer mesh goes first.
	var best := Vector2i.ZERO
	var best_distance := INF
	for key: Vector2i in _chunks:
		var state: Dictionary = _chunks[key]
		if state.busy or state.wanted == Detail.FAR or state.wanted == state.detail:
			continue
		if state.distance < best_distance:
			best_distance = state.distance
			best = key
	if best_distance == INF:
		return
	var state: Dictionary = _chunks[best]
	state.busy = true
	state.asked = Time.get_ticks_msec()
	_tasks += 1
	_work += 1
	var strides := _patch_strides(best) if state.wanted == Detail.NEAR else {}
	add_task(_build_chunk.bind(best, int(state.wanted), strides), "ground chunk")


## Runs in a worker thread: decodes the heights and makes the mesh arrays. A
## near chunk gets its patches with the grids of "strides" (patch -> samples),
## and a shadow mesh of 8 m.
func _build_chunk(key: Vector2i, detail: int, strides: Dictionary) -> void:
	var result := {"key": key, "detail": detail, "started": Time.get_ticks_msec()}
	var heights := data.chunk_heights(key)
	if not heights.is_empty():
		var n := data.samples
		var count := (n - 1) / MID_STRIDE + 1
		result.ground = TerrainBuilder.arrays(heights, n, n, 0, 0, count, MID_STRIDE, data.grid)
		if detail == Detail.NEAR:
			result.heights = heights
			result.strides = strides
			result.patches = {}
			for at: Vector2i in strides:
				result.patches[at] = _patch_arrays(key, heights, at, strides[at])
			result.shape = TerrainBuilder.height_shape(heights, n, data.grid)
			var origin := Vector3(key.x * data.chunk_size, 0.0, key.y * data.chunk_size)
			result.roads = RoadBuilder.build(data, key, origin)
			result.trees = _tree_transforms(key, heights)
			result.boulders = _boulder_transforms(key, heights, result.trees)
	result.built = Time.get_ticks_msec()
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
		_work += 1
		if result.has("patch"):
			_show_patch(result)
			continue
		var key: Vector2i = result.key
		var state: Dictionary = _chunks[key]
		state.busy = false
		if not result.has("ground") or state.wanted != result.detail:
			continue
		_show_fine(key, result)
		if result.detail == Detail.NEAR:
			var now := Time.get_ticks_msec()
			load_times.append(now - float(state.asked))
			loads.append({"key": key, "ms": now - int(state.asked), "queue": int(result.started) - int(state.asked),
					"build": int(result.built) - int(result.started), "show": now - int(result.built)})


func _show_fine(key: Vector2i, result: Dictionary) -> void:
	var state: Dictionary = _chunks[key]
	if state.fine:
		state.fine.queue_free()
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [key.x, key.y]
	node.position = Vector3(key.x * data.chunk_size, 0.0, key.y * data.chunk_size)
	add_child(node)
	var ground := MeshInstance3D.new()
	ground.mesh = TerrainBuilder.mesh(result.ground, _ground_material)
	node.add_child(ground)
	state.patches = {}
	state.erase("heights")
	if result.has("patches"):
		# The mesh of 8 m only casts the sun shadow, and the patches show the ground.
		ground.name = "Shadow"
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		state.heights = result.heights
		for at: Vector2i in result.patches:
			var patch := MeshInstance3D.new()
			patch.name = "Ground_%d_%d" % [at.x, at.y]
			patch.position = Vector3(at.x, 0.0, at.y) * (data.chunk_size / PATCHES)
			patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			patch.mesh = TerrainBuilder.mesh(result.patches[at], _ground_material)
			node.add_child(patch)
			state.patches[at] = {"node": patch, "stride": int(result.strides[at]), "busy": false}
	else:
		ground.name = "Ground"
		ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if result.has("shape"):
		var body := StaticBody3D.new()
		body.name = "Collision"
		body.collision_layer = Layers.FLOOR
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.shape = result.shape
		var half := data.chunk_size / 2.0
		shape.position = Vector3(half, 0.0, half)
		shape.scale = Vector3.ONE * data.grid
		body.add_child(shape)
		node.add_child(body)
		_add_roads(node, body, result.roads)
		_add_trees(key, result.trees)
		for boulders: MultiMeshInstance3D in BoulderBuilder.nodes(result.boulders, node.position, ground_preset):
			node.add_child(boulders)
	else:
		trees.remove_source(key)
	var was_far: bool = state.detail == Detail.FAR
	state.fine = node
	state.detail = result.detail
	_show_seen(key)
	# Only for the record of a miss of PT-37 (report 0034, D-0034-04).
	state.changed_frame = Engine.get_process_frames()
	if was_far:
		_rebuild_far_tile(state.tile)


## The grid of a patch (in samples of 2 m: 1, 2, or 4) for its distance from
## the view. "current" is the grid now: a patch goes back to a coarser grid only
## PATCH_HYSTERESIS farther than the limit.
func _patch_stride(key: Vector2i, at: Vector2i, current: int) -> int:
	var size := data.chunk_size / PATCHES
	var x0 := key.x * data.chunk_size + at.x * size
	var z0 := key.y * data.chunk_size + at.y * size
	var dx := maxf(maxf(x0 - _focus.x, _focus.x - (x0 + size)), 0.0)
	var dz := maxf(maxf(z0 - _focus.z, _focus.z - (z0 + size)), 0.0)
	var distance := Vector2(dx, dz).length()
	var limits: Array = ground_detail.near
	var stride := 4
	for level in limits.size():
		var limit := float(limits[level])
		# Keep a finer grid a little farther than its limit.
		if current != 0 and current <= (1 << level):
			limit += PATCH_HYSTERESIS
		if distance < limit:
			stride = 1 << level
			break
	return stride


## The grids of all patches of a near chunk now: patch -> samples.
func _patch_strides(key: Vector2i) -> Dictionary:
	var strides := {}
	for j in PATCHES:
		for i in PATCHES:
			strides[Vector2i(i, j)] = _patch_stride(key, Vector2i(i, j), 0)
	return strides


## The near chunks that show no ground (a near chunk must have all its
## patches), for the tests (report 0005, D-0005-10).
func chunks_without_ground() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for key: Vector2i in _chunks:
		var state: Dictionary = _chunks[key]
		if state.detail == Detail.NEAR and state.get("patches", {}).size() != PATCHES * PATCHES:
			result.append(key)
	return result


## Runs in a worker thread: the mesh arrays of a patch with a grid of "stride" samples.
func _patch_arrays(key: Vector2i, heights: PackedFloat32Array, at: Vector2i, stride: int) -> Array:
	var cells := (data.samples - 1) / PATCHES
	return TerrainBuilder.arrays(data.heights_for(key, stride, heights), data.samples, data.samples, at.x * cells, at.y * cells, cells / stride + 1,
			stride, data.grid)


## Starts a worker for each patch that needs another grid, the nearest first.
func _update_patches() -> void:
	if _tasks >= MAX_TASKS:
		return
	var best_key := Vector2i.ZERO
	var best_at := Vector2i.ZERO
	var best_stride := 0
	var best_distance := INF
	for key: Vector2i in _chunks:
		var state: Dictionary = _chunks[key]
		var patches: Dictionary = state.get("patches", {})
		if patches.is_empty() or state.busy:
			continue
		for at: Vector2i in patches:
			var patch: Dictionary = patches[at]
			var stride := _patch_stride(key, at, patch.stride)
			if patch.busy or stride == patch.stride:
				continue
			# The patches that need a finer grid go first.
			var order: float = float(stride) * 1000.0 + float(state.distance)
			if order < best_distance:
				best_distance = order
				best_key = key
				best_at = at
				best_stride = stride
	if best_distance == INF:
		return
	var state: Dictionary = _chunks[best_key]
	state.patches[best_at].busy = true
	_tasks += 1
	_work += 1
	add_task(_build_patch.bind(best_key, best_at, best_stride, state.heights), "ground patch")


## Runs in a worker thread.
func _build_patch(key: Vector2i, at: Vector2i, stride: int, heights: PackedFloat32Array) -> void:
	var result := {"key": key, "patch": at, "stride": stride, "ground": _patch_arrays(key, heights, at, stride)}
	_mutex.lock()
	_done.append(result)
	_mutex.unlock()


func _show_patch(result: Dictionary) -> void:
	var state: Dictionary = _chunks.get(result.key, {})
	var patches: Dictionary = state.get("patches", {})
	if not patches.has(result.patch):
		return
	var patch: Dictionary = patches[result.patch]
	patch.busy = false
	patch.stride = result.stride
	(patch.node as MeshInstance3D).mesh = TerrainBuilder.mesh(result.ground, _ground_material)


## Plan 0037, R1: takes the table of the cell of the eye, and shows and hides the
## parts of the ground and of the town by it. The far tiles that change are made
## again in the next frames (_update_far_strides()).
func _update_hidden() -> void:
	if hidden == null or not hidden.look(_focus, data.height_at(_focus.x, _focus.z)):
		return
	for key: Vector2i in _chunks:
		var state: Dictionary = _chunks[key]
		var hide := hidden.chunk_hidden(key)
		if state.get("hide", false) != hide:
			state.hide = hide
			if state.detail == Detail.FAR:
				_far_dirty[state.tile] = true
		if state.fine:
			_show_seen(key)
	if town:
		town.show_seen()
	_show_seen_parts()


## Plan 0037, R1: the still parts of the showcase in chunks that the eye does not see do not show. From Ba Cu, the walls and
## the curbs of Bãi Trước, 800 m away, had 10 000 to 20 000 triangles (PT-85, 2026-12-26). They have no layer then, because other code
## uses "visible".
func _show_seen_parts() -> void:
	for group: Dictionary in _showcase_parts:
		var hide: bool = hidden != null and hidden.chunks_hidden(group.first, group.last)
		if hide == group.hide:
			continue
		group.hide = hide
		for node: GeometryInstance3D in group.nodes:
			if is_instance_valid(node):
				node.layers = 0 if hide else 1


## The still parts of the showcase, in groups with the same first and last chunk (after the showcase is built).
func _group_showcase_parts() -> void:
	var groups := {}
	for node in showcase.still_parts():
		var box := node.global_transform * node.get_aabb()
		var first := Vector2i(floori(box.position.x / data.chunk_size), floori(box.position.z / data.chunk_size))
		var last := Vector2i(floori(box.end.x / data.chunk_size), floori(box.end.z / data.chunk_size))
		var group: Dictionary = groups.get_or_add([first, last], {"first": first, "last": last, "hide": false, "nodes": []})
		(group.nodes as Array).append(node)
	_showcase_parts.assign(groups.values())
	_show_seen_parts()


## Shows the finer mesh of a chunk, and the patches of a near chunk, that the eye can see.
func _show_seen(key: Vector2i) -> void:
	if hidden == null:
		return
	var state: Dictionary = _chunks[key]
	(state.fine as Node3D).visible = not hidden.chunk_hidden(key)
	var size := data.chunk_size / PATCHES
	for at: Vector2i in state.get("patches", {}):
		(state.patches[at].node as Node3D).visible = not hidden.patch_hidden(key.x * data.chunk_size + at.x * size,
				key.y * data.chunk_size + at.y * size)


func _show_far(key: Vector2i) -> void:
	var state: Dictionary = _chunks[key]
	if state.fine:
		state.fine.queue_free()
		state.fine = null
	state.patches = {}
	state.erase("heights")
	trees.remove_source(key)
	state.detail = Detail.FAR
	# Only for the record of a miss of PT-37 (report 0034, D-0034-04).
	state.changed_frame = Engine.get_process_frames()
	_rebuild_far_tile(state.tile)


func _add_roads(node: Node3D, body: StaticBody3D, roads: Dictionary) -> void:
	for kind: String in ["asphalt", "concrete", "dirt", "paving", "sidewalk", "lines"]:
		if roads[kind] == null:
			continue
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, roads[kind])
		mesh.surface_set_material(0, _road_materials[kind])
		var instance := MeshInstance3D.new()
		instance.name = "Road_" + kind
		instance.mesh = mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(instance)
	var faces: PackedVector3Array = roads.collision
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var collision := CollisionShape3D.new()
		collision.name = "Sidewalks"
		collision.shape = shape
		body.add_child(collision)


# --- Trees -------------------------------------------------------------------

## True when trees grow at the point (h is the ground height): where the land
## cover has trees (ESA WorldCover and the canopy height maps, report 0005,
## D-0005-09), not on sand or in the water. The far forms (HillCanopy) and
## the ground shader use this rule. Safe in a worker thread.
func is_forest(x: float, z: float, h: float, _slope := 0.0) -> bool:
	if _cover_image == null or h < FOREST_LOWEST:
		return false
	return cover_at(x, z).r > FOREST_COVER and _mask_at(Vector2(x, z)).r <= 0.3


## The land cover at a point: R the part of tree cover, G of bushes, B of
## grass, A of bare ground. Safe in a worker thread.
func cover_at(x: float, z: float) -> Color:
	if _cover_image == null:
		return Color(0, 0, 0, 0)
	return _pixel(_cover_image, data.surface, x, z)


## The canopy height (m) at a point: the highest value of its cell of 4 m. Safe in a worker thread.
func canopy_height_at(x: float, z: float) -> float:
	if _canopy_image == null:
		return 0.0
	return _pixel(_canopy_image, _canopy_place, x, z).r * 255.0 * float(_canopy_place.get("scale_m", 0.2))


## The pixel of an image on a grid (x0 and z0 are the center of the first pixel).
static func _pixel(image: Image, place: Dictionary, x: float, z: float) -> Color:
	var step := float(place.get("step", 8.0))
	var col := roundi((x - float(place.get("x0", 0.0))) / step)
	var row := roundi((z - float(place.get("z0", 0.0))) / step)
	if col < 0 or row < 0 or col >= image.get_width() or row >= image.get_height():
		return Color(0, 0, 0, 0)
	return image.get_pixel(col, row)


## True when the point is on a small island (for example Hòn Bà).
func is_on_island(x: float, z: float) -> bool:
	var at := Vector2(x, z)
	for i in _islands.size():
		if _island_bounds[i].has_point(at) and Geometry2D.is_point_in_polygon(at, _islands[i]):
			return true
	return false


## Runs in a worker thread. Returns type -> transforms in world space: a hill
## tree on each tree top of the canopy map in the chunk, with the height of
## the map and the type with the shape of the crown (plan 0020, R10a), and the
## scrub where the canopy and the cover map have a bush and, less dense, under
## the trees (report 0005, D-0005-09). Not on sand, grass, bare ground, in the
## water, or on roads.
func _tree_transforms(key: Vector2i, heights: PackedFloat32Array) -> Dictionary:
	var result := {}
	if _cover_image == null or _surface_image == null:
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var origin := Vector2(key.x * data.chunk_size, key.y * data.chunk_size)
	var scale_range: Array = _hill_settings.get("scale", [0.5, 2.0])
	var tops: PackedFloat32Array = _canopy_trees.get(key, PackedFloat32Array())
	for i in range(0, tops.size(), 4):
		var world := Vector2(tops[i], tops[i + 1])
		var ground := _ground_at(heights, world - origin)
		var height := tops[i + 2] + rng.randf_range(-0.5, 0.5)
		var value := rng.randf()
		var turn := rng.randf() * TAU
		if ground.x < FOREST_LOWEST or _mask_at(world).r > 0.3 or not data.road_at(world.x, world.y).is_empty():
			continue
		var type := hill_type(world, height, tops[i + 3], value)
		var size: Array = _hill_sizes[type][TreeField.variant_at(Vector3(world.x, 0.0, world.y), _hill_sizes[type].size())]
		_add_place(result, type, world, ground.x, clampf(height / size[0], scale_range[0], scale_range[1]), turn)
	var scrub: Dictionary = _hill_settings.get("scrub", {})
	var spacing := float(scrub.get("spacing_m", 3.5))
	var density := float(scrub.get("density", 0.6))
	var under_trees := float(scrub.get("under_trees", 0.25))
	var max_slope := float(scrub.get("max_slope", 0.85))
	var bush_min := float(_canopy_place.get("bush_min_m", 0.6))
	var tree_min := float(_canopy_place.get("tree_min_m", 3.0))
	var scrub_height: float = _hill_sizes.get("scrub", [[2.2, 1.6]])[0][0]
	var count := int(data.chunk_size / spacing)
	for j in count:
		for i in count:
			var local := Vector2((i + rng.randf()) * spacing, (j + rng.randf()) * spacing)
			var value := rng.randf()
			var size := rng.randf_range(0.7, 1.3)
			var turn := rng.randf() * TAU
			var world := origin + local
			var canopy_m := canopy_height_at(world.x, world.y)
			# Only on the bushes and the trees of the cover map: grass and bare
			# ground show the ground (R10a), also with a low canopy on them.
			var cover := cover_at(world.x, world.y)
			var chance := 0.0
			if canopy_m >= bush_min and canopy_m < tree_min and cover.g > 0.3:
				chance = density
			elif canopy_m >= tree_min and cover.r > FOREST_COVER:
				chance = under_trees
			if value > chance:
				continue
			var ground := _ground_at(heights, local)
			if ground.x < FOREST_LOWEST or ground.y > max_slope or _mask_at(world).r > 0.3:
				continue
			if not data.road_at(world.x, world.y).is_empty():
				continue
			if canopy_m < tree_min:
				# A bush has the height of the map.
				size = clampf(canopy_m / scrub_height, 0.5, 1.4)
			_add_place(result, "scrub", world, ground.x, size, turn)
	return result


## Runs in a worker thread. Returns cell -> transforms in world space: the
## granite boulders on the bare rock of the rocky coasts and the small
## islands (_boulder_ground(); report 0005, D-0005-03 and D-0005-05),
## BoulderBuilder.PER_CELL in each cell of the mask. A cell is
## a square of BoulderBuilder.CELL meters of the chunk. A boulder lies on the
## slope of the ground. Not at the trunk of a hill tree of "trees_placed" (from
## _tree_transforms()), on roads, on the Hòn Bà path, or near the shrine of Hòn Bà.
func _boulder_transforms(key: Vector2i, heights: PackedFloat32Array, trees_placed: Dictionary) -> Dictionary:
	var result := {}
	if _rock_image == null:
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + 7
	var origin := Vector2(key.x * data.chunk_size, key.y * data.chunk_size)
	var step := float(data.surface.get("step", 8.0))
	var trunks := PackedVector2Array()
	for type: String in trees_placed:
		if type != "scrub":
			for t: Transform3D in trees_placed[type]:
				trunks.append(Vector2(t.origin.x, t.origin.z))
	var shrine := data.landmark("mieu_hon_ba")
	var shrine_at := Vector2(shrine.position[0], shrine.position[1]) if not shrine.is_empty() else Vector2.INF
	var count := int(data.chunk_size / step)
	for j in count:
		for i in count:
			var center := origin + Vector2(i + 0.5, j + 0.5) * step
			if not _boulder_ground(center) and not _boulder_ground(center + Vector2(step, step) * 0.45) \
					and not _boulder_ground(center - Vector2(step, step) * 0.45):
				continue
			for k in BoulderBuilder.PER_CELL:
				var local := Vector2(i + rng.randf(), j + rng.randf()) * step
				# More small boulders than large ones.
				var radius := lerpf(BoulderBuilder.RADIUS.x, BoulderBuilder.RADIUS.y, pow(rng.randf(), 1.3))
				var turn := rng.randf() * TAU
				var tilt := rng.randf_range(-0.2, 0.2)
				var stretch := Vector3(rng.randf_range(0.8, 1.3), rng.randf_range(0.7, 1.25), rng.randf_range(0.8, 1.3))
				var world := origin + local
				if not _boulder_ground(world) or _near_trunk(trunks, world, radius + TRUNK_CLEAR):
					continue
				var extent := radius * maxf(stretch.x, stretch.z)
				# A boulder can reach a little over the edge of a road (the steps to the shrine of Hòn Bà are narrow).
				if world.distance_to(shrine_at) < SHRINE_CLEAR or _near_road(world, extent * 0.5):
					continue
				var clear := ISLAND_PATH_CLEAR if _island_distance(world) <= ISLAND_REACH else PATH_CLEAR
				if _near_ridge_line(world, extent + clear, shrine_at):
					continue
				# The boulder lies on the slope: its base is parallel to the ground,
				# and a part of it is in the ground.
				var h := _height_at(heights, local)
				var normal := Vector3(_height_at(heights, local - Vector2.RIGHT) - _height_at(heights, local + Vector2.RIGHT), 2.0,
						_height_at(heights, local - Vector2.DOWN) - _height_at(heights, local + Vector2.DOWN)).normalized()
				var lift := normal * radius * (BoulderBuilder.BASE * stretch.y - BoulderBuilder.SINK)
				var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, tilt) \
						* Basis.from_scale(stretch * radius)
				var cell := Vector2i(int(local.x / BoulderBuilder.CELL), int(local.y / BoulderBuilder.CELL))
				if not result.has(cell):
					result[cell] = [] as Array[Transform3D]
				(result[cell] as Array[Transform3D]).append(Transform3D(basis, Vector3(world.x, h, world.y) + lift))
	return result


## True when a boulder can lie at the point: the bare rock of the rocky coasts
## and the islands (rock mask BoulderBuilder.MASK_MIN or more), all of a small
## island (the mask of 8 m is lower at its edge), and the low rocks near a
## small island, where the Hòn Bà path ends in the boulders of the islet. Safe
## in a worker thread.
func _boulder_ground(at: Vector2) -> bool:
	var value := rock_at(at.x, at.y)
	return value >= BoulderBuilder.MASK_MIN or (value >= LOW_ROCK_MIN and _island_distance(at) <= ISLAND_REACH)


## The distance (m) from the point to the nearest small island, 0 on an island,
## or INF when no island is nearer than ISLAND_REACH. Safe in a worker thread.
func _island_distance(at: Vector2) -> float:
	var best := INF
	for i in _islands.size():
		if not _island_bounds[i].grow(ISLAND_REACH).has_point(at):
			continue
		var outline := _islands[i]
		if Geometry2D.is_point_in_polygon(at, outline):
			return 0.0
		for k in outline.size():
			var closest := Geometry2D.get_closest_point_to_segment(at, outline[k], outline[(k + 1) % outline.size()])
			best = minf(best, closest.distance_to(at))
	return best


## The rock mask at a point: 1 for the bare rock of the rocky coasts and the
## islands, about 0.55 for the low rocks of the Hòn Bà path. Safe in a worker thread.
func rock_at(x: float, z: float) -> float:
	if _rock_image == null:
		return 0.0
	return _pixel(_rock_image, data.surface, x, z).r


## The ground height at a local point of a chunk, between the samples. Safe in a worker thread.
func _height_at(heights: PackedFloat32Array, local: Vector2) -> float:
	return GeoData._bilinear(heights, data.samples, data.samples, local.x / data.grid, local.y / data.grid)


## True when the point is nearer than "margin" to a point of "trunks".
static func _near_trunk(trunks: PackedVector2Array, at: Vector2, margin: float) -> bool:
	for trunk in trunks:
		if trunk.distance_squared_to(at) < margin * margin:
			return true
	return false


## True when the point is nearer than "margin" to the line of the Hòn Bà path,
## but not beyond its end on the islet: there the boulders start (the islet
## end of the line is the end nearer to the shrine).
func _near_ridge_line(at: Vector2, margin: float, shrine_at := Vector2.INF) -> bool:
	var count := ridge_points.size()
	if count < 2:
		return false
	var last := count - 1
	var step := -1
	if shrine_at != Vector2.INF and ridge_points[0].distance_to(shrine_at) < ridge_points[last].distance_to(shrine_at):
		last = 0
		step = 1
	var end := ridge_points[last]
	var before := ridge_points[last + step]
	if (at - end).dot(end - before) > 0.0:
		return false
	for i in count - 1:
		if Geometry2D.get_closest_point_to_segment(at, ridge_points[i], ridge_points[i + 1]).distance_to(at) < margin:
			return true
	return false


## True when a road is at the point or at "extent" from it in one of the four directions. Safe in a worker thread.
func _near_road(at: Vector2, extent: float) -> bool:
	for offset: Vector2 in [Vector2.ZERO, Vector2(extent, 0.0), Vector2(-extent, 0.0), Vector2(0.0, extent), Vector2(0.0, -extent)]:
		if not data.road_at(at.x + offset.x, at.y + offset.y).is_empty():
			return true
	return false


## The hill type of a tree top: in an area with extra types (teak on Núi Lớn),
## a part of the tall trees is of the extra type; else the type whose crown
## has the shape of the canopy patch (crown radius / height), and a height
## near the type height. value is a random value from 0 to 1. Safe in a worker thread.
func hill_type(world: Vector2, height: float, radius: float, value: float) -> String:
	for area: Dictionary in _hill_areas:
		if world.distance_to(area.center) > area.radius or height < area.min_height:
			continue
		for type: String in area.extra:
			if value < float(area.extra[type]):
				return type
			value -= float(area.extra[type])
	var p := Vector3(world.x, 0.0, world.y)
	var ratio := maxf(radius, 0.5) / maxf(height, 1.0)
	var weight := float(_hill_settings.get("height_weight", 0.5))
	var best := ""
	var best_score := INF
	for type: String in _hill_settings.get("types", ["hill_a"]):
		var sizes: Array = _hill_sizes.get(type, [])
		if sizes.is_empty():
			continue
		var size: Array = sizes[TreeField.variant_at(p, sizes.size())]
		var score := absf(log(ratio * size[0] / size[1])) + weight * absf(log(height / size[0]))
		if score < best_score:
			best_score = score
			best = type
	return best


## The height and the slope (rise for each meter) of the ground at a local point of a chunk.
func _ground_at(heights: PackedFloat32Array, local: Vector2) -> Vector2:
	var n := data.samples
	var col := clampi(int(local.x / data.grid), 1, n - 2)
	var row := clampi(int(local.y / data.grid), 1, n - 2)
	var h := heights[row * n + col]
	var slope := maxf(absf(heights[row * n + col + 1] - heights[row * n + col - 1]),
			absf(heights[(row + 1) * n + col] - heights[(row - 1) * n + col])) / (2.0 * data.grid)
	return Vector2(h, slope)


static func _add_place(result: Dictionary, type: String, world: Vector2, h: float, size: float, turn: float) -> void:
	if not result.has(type):
		result[type] = [] as Array[Transform3D]
	var basis := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
	(result[type] as Array[Transform3D]).append(Transform3D(basis, Vector3(world.x, h - 0.1, world.y)))


func _read_hill_settings() -> void:
	var library := TreeLibrary.shared()
	_hill_settings = library.settings.get("hills", {})
	_hill_areas.clear()
	for area: Dictionary in _hill_settings.get("areas", []):
		var landmark := data.landmark(str(area.get("landmark", "")))
		if landmark.is_empty():
			continue
		var p: Array = landmark.position
		_hill_areas.append({"center": Vector2(p[0], p[1]), "radius": float(area.radius_m), "extra": area.get("extra", {}),
				"min_height": float(area.get("extra_min_height_m", 0.0))})
	_hill_sizes.clear()
	for type: String in _hill_settings.get("types", []) + ["scrub"] + _extra_types():
		if not library.has_type(type):
			continue
		var sizes := []
		for v in library.variants(type):
			var info := library.variant_info(type, v)
			sizes.append([maxf(float(info.height), 0.5), maxf(float(info.radius), 0.5)])
		_hill_sizes[type] = sizes


func _extra_types() -> Array:
	var result := []
	for area: Dictionary in _hill_areas:
		result.append_array(area.extra.keys())
	return result


## The land cover, the canopy heights, and the tree tops of the canopy map.
func _read_cover() -> void:
	var cover: Dictionary = data.world.get("cover", {})
	var cover_path := data.root.path_join(str(cover.get("file", "cover.png")))
	if not GeoData.has_file(cover_path):
		push_warning("VungTau: no %s. Run tools/geo/landcover.py and tools/geo/build.py." % cover_path)
		return
	_cover_image = Image.new()
	_cover_image.load_png_from_buffer(FileAccess.get_file_as_bytes(cover_path))
	_canopy_place = cover.get("canopy", {})
	var canopy_path := data.root.path_join(str(_canopy_place.get("file", "canopy.png")))
	if GeoData.has_file(canopy_path):
		_canopy_image = Image.new()
		_canopy_image.load_png_from_buffer(FileAccess.get_file_as_bytes(canopy_path))
	var trees_path := data.root.path_join(str(cover.get("trees", "canopy_trees.json")))
	var parsed: Variant = JSON.parse_string(GeoData.read_text(trees_path)) if GeoData.has_file(trees_path) else null
	if not parsed is Dictionary:
		push_warning("VungTau: no tree tops in %s." % trees_path)
		return
	# A packed array in a container is a copy when it changes, so the lists grow in an Array first.
	var lists := {}
	var flat: Array = parsed.get("trees", [])
	for i in range(0, flat.size() - 3, 4):
		var key := Vector2i(floori(float(flat[i]) / data.chunk_size), floori(float(flat[i + 1]) / data.chunk_size))
		if not lists.has(key):
			lists[key] = []
		lists[key].append_array([flat[i], flat[i + 1], flat[i + 2], flat[i + 3]])
	for key: Vector2i in lists:
		_canopy_trees[key] = PackedFloat32Array(lists[key])


## The surface mask at a point: R sand, G town, B wood, A the distance to the coast.
func surface_at(x: float, z: float) -> Color:
	return _mask_at(Vector2(x, z))


func _mask_at(world: Vector2) -> Color:
	var step: float = float(data.surface.get("step", 8.0))
	var x := int((world.x - float(data.surface.get("x0", 0.0))) / step)
	var y := int((world.y - float(data.surface.get("z0", 0.0))) / step)
	if x < 0 or y < 0 or x >= _surface_image.get_width() or y >= _surface_image.get_height():
		return Color(0, 0, 0, 0)
	return _surface_image.get_pixel(x, y)


## The trees of a near chunk go into the tree field, in place of the trees before.
func _add_trees(key: Vector2i, placed: Dictionary) -> void:
	trees.remove_source(key)
	for type: String in placed:
		trees.add_trees(key, type, placed[type])


# --- Setup -------------------------------------------------------------------

func _make_environment() -> void:
	# The physical sky is black at sunrise and sunset under the Mobile renderer,
	# so the sky is procedural, with colors for the real sun elevation.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sun_angle_max = 20.0
	sky_material.sun_curve = 0.1
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.background_color = Color("#0B1426")
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.0
	environment.fog_enabled = true
	environment.fog_density = 0.00004
	environment.fog_sky_affect = 0.0
	var world_environment := WorldEnvironment.new()
	world_environment.name = "Environment"
	world_environment.environment = environment
	add_child(world_environment)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = SunShade.is_on()
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)
	sun_in_sky = DirectionalLight3D.new()
	sun_in_sky.name = "SunInSky"
	sun_in_sky.shadow_enabled = false
	sun_in_sky.sky_mode = DirectionalLight3D.SKY_MODE_SKY_ONLY
	add_child(sun_in_sky)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color("#9DB4E8")
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_point_light(moon, Vector3(0.3, 0.8, 0.5).normalized())
	add_child(moon)


func _make_materials() -> void:
	var mask_path := data.root.path_join("surface.png")
	if GeoData.has_file(mask_path):
		_surface_image = Image.new()
		_surface_image.load_png_from_buffer(FileAccess.get_file_as_bytes(mask_path))
	var mask_texture: Texture2D = ImageTexture.create_from_image(_surface_image) if _surface_image else null
	var origin := Vector2(float(data.surface.get("x0", 0.0)), float(data.surface.get("z0", 0.0)))
	var step := float(data.surface.get("step", 8.0))
	var size := Vector2(float(data.surface.get("columns", 1)) * step, float(data.surface.get("rows", 1)) * step)
	# The mask pixels are samples at their centers.
	var mask_origin := origin - Vector2(step, step) / 2.0
	_ground_material = ShaderMaterial.new()
	_ground_material.shader = load("res://shaders/terrain.gdshader")
	for kind: String in ["sand", "grass", "rock", "town", "wood"]:
		var texture_kind: String = {"town": "concrete", "wood": "grass"}.get(kind, kind)
		_ground_material.set_shader_parameter(kind + "_texture", _texture_or_color(texture_kind, kind))
	_ground_material.set_shader_parameter("surface_mask", mask_texture)
	var rock_path := data.root.path_join(str(data.surface.get("rock", "rock.png")))
	var rock_texture: Texture2D = null
	if GeoData.has_file(rock_path):
		_rock_image = Image.new()
		_rock_image.load_png_from_buffer(FileAccess.get_file_as_bytes(rock_path))
		rock_texture = ImageTexture.create_from_image(_rock_image)
		_ground_material.set_shader_parameter("rock_mask", rock_texture)
	_ground_material.set_shader_parameter("mask_origin", mask_origin)
	_ground_material.set_shader_parameter("mask_size", size)
	if _cover_image:
		_ground_material.set_shader_parameter("cover_mask", ImageTexture.create_from_image(_cover_image))
	if _canopy_image:
		var canopy_step := float(_canopy_place.get("step", 4.0))
		_ground_material.set_shader_parameter("canopy_heights", ImageTexture.create_from_image(_canopy_image))
		_ground_material.set_shader_parameter("canopy_origin", Vector2(float(_canopy_place.x0), float(_canopy_place.z0)) - Vector2.ONE * canopy_step / 2.0)
		_ground_material.set_shader_parameter("canopy_size", Vector2(_canopy_image.get_width(), _canopy_image.get_height()) * canopy_step)
		_ground_material.set_shader_parameter("canopy_unit", 255.0 * float(_canopy_place.get("scale_m", 0.2)))
		_ground_material.set_shader_parameter("tree_min", float(_canopy_place.get("tree_min_m", 3.0)))
	_ground_material.set_shader_parameter("roof_colors", roof_colors())
	_sea_material = ShaderMaterial.new()
	_sea_material.shader = load("res://shaders/water.gdshader")
	_sea_material.set_shader_parameter("surface_mask", mask_texture)
	_sea_material.set_shader_parameter("mask_origin", mask_origin)
	_sea_material.set_shader_parameter("mask_size", size)
	_sea_material.set_shader_parameter("coast_range", float(data.surface.get("coast_range_m", 64.0)))
	_sea_material.set_shader_parameter("wave_normal_a", _noise_texture(1, 0.012, true))
	_sea_material.set_shader_parameter("wave_normal_b", _noise_texture(2, 0.03, true))
	_sea_material.set_shader_parameter("foam_noise", _noise_texture(3, 0.02, false))
	_sea_material.set_shader_parameter("rock_mask", rock_texture)
	# Bãi Trước is a calm bay: no white surf at the swimming beach (my photos, D-0005-07).
	var bay := data.landmark("bai_truoc")
	if not bay.is_empty():
		_sea_material.set_shader_parameter("calm_center", Vector2(bay.position[0], bay.position[1]))
		_sea_material.set_shader_parameter("calm_radius", CALM_BAY_RADIUS)
	# The threads that make the roads read the looks of the streets.
	RoadBuilder.looks()
	for kind: String in ["dirt", "paving"]:
		var material := StandardMaterial3D.new()
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.roughness = 0.9
		if kind == "dirt":
			material.albedo_color = Color("#9C8462")
		else:
			# The square tiles of the paths of the park (report 0026,
			# D-0026-17; park_paths_2014.jpg: tiles of about 40 cm, brown red
			# against the grey granite of the borders).
			material.albedo_texture = _tile_texture()
			var repeat := RoadBuilder.TEXTURE_M / PAVING_TEXTURE_M
			material.uv1_scale = Vector3(repeat, repeat, 1.0)
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_road_materials[kind] = material
	# Plan 0037, R6 and R7: the asphalt, the concrete of the hẻm, the lines, and the sidewalks.
	var noise := HouseMaterials.noise_textures()
	for kind: String in STREET_LOOKS:
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/street.gdshader")
		material.set_shader_parameter("look", STREET_LOOKS[kind])
		material.set_shader_parameter("grain_texture", _texture_or_color("asphalt", "asphalt"))
		material.set_shader_parameter("noise_smooth", noise[0])
		material.set_shader_parameter("noise_detail", noise[1])
		_road_materials[kind] = material
	var rock_ridge: Dictionary = data.world.get("hon_ba_ridge", {})
	_ground_material.set_shader_parameter("pool_level", float(rock_ridge.get("top_m", -100.0)) - 0.12)


## Eight roof colors of data/world/palette.json for the town seen from far
## (D-0005-09): the tiles, the metal sheets, and one concrete terrace.
static func roof_colors() -> Array[Color]:
	var result: Array[Color] = []
	var file := "res://data/world/palette.json"
	var palette: Variant = JSON.parse_string(GeoData.read_text(file)) if GeoData.has_file(file) else null
	if palette is Dictionary:
		for hex: String in (palette.roof_tiles.colors as Array).slice(0, 2):
			result.append(Color(hex))
		var metal: Array = palette.metal_roofs.colors.duplicate()
		metal.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Color(a.color).s > Color(b.color).s)
		for entry: Dictionary in metal.slice(0, 5):
			result.append(Color(str(entry.color)))
		result.append(Color(str(palette.terraces.colors[0].color)))
	while result.size() < 8:
		result.append(Color("#B28469"))
	return result


## A texture of square tiles with joints (PAVING_TILES on a side), each tile a
## little lighter or darker.
static func _tile_texture() -> Texture2D:
	const SIZE := 256
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var cell := SIZE / PAVING_TILES
	for ty in PAVING_TILES:
		for tx in PAVING_TILES:
			var tile := PAVING_COLOR * rng.randf_range(0.9, 1.08)
			for y in cell:
				for x in cell:
					var joint := x < 2 or y < 2
					var grain := rng.randf_range(0.96, 1.04)
					var c := PAVING_JOINT if joint else tile * grain
					image.set_pixel(tx * cell + x, ty * cell + y, Color(c.r, c.g, c.b))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _texture_or_color(texture_kind: String, color_kind: String) -> Texture2D:
	var path := TEXTURE_ROOT.path_join(texture_kind).path_join("diffuse.jpg")
	if ResourceLoader.exists(path):
		return load(path)
	var image := Image.create(1, 1, false, Image.FORMAT_RGB8)
	image.fill(TEXTURE_COLORS.get(color_kind, Color.GRAY))
	return ImageTexture.create_from_image(image)


static func _noise_texture(seed_value: int, frequency: float, normal_map: bool) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = 3
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.as_normal_map = normal_map
	texture.bump_strength = 6.0
	texture.generate_mipmaps = true
	texture.noise = noise
	return texture


func _make_sea() -> void:
	var plane := PlaneMesh.new()
	# To the coast of the mainland on the horizon (report 0009, Q14: to 32 km).
	plane.size = Vector2(80000, 80000)
	plane.material = _sea_material
	sea = MeshInstance3D.new()
	sea.name = "Sea"
	sea.mesh = plane
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)


## The far ground, from the overview grid (16 m). The far meshes of 4 x 4
## chunks are one mesh (a tile), so that there are few draw calls. A tile
## leaves out the chunks that have a finer mesh.
func _make_far_ground() -> void:
	var overview := data.overview
	if overview.is_empty():
		return
	var step := float(overview.step)
	var per := int(data.chunk_size / step)
	for key: Vector2i in data.chunks:
		var col0 := int(roundf((key.x * data.chunk_size - float(overview.x0)) / step))
		var row0 := int(roundf((key.y * data.chunk_size - float(overview.z0)) / step))
		# The far mesh with a grid of 1, 2, 4, and 8 overview samples (16 m to 128 m).
		var arrays := {}
		for stride: int in [1, 2, 4, 8]:
			arrays[stride] = TerrainBuilder.arrays(overview.heights, overview.width, overview.height, col0, row0,
					per / stride + 1, stride, step)
		var tile := Vector2i(floori(float(key.x) / FAR_TILE), floori(float(key.y) / FAR_TILE))
		_chunks[key] = {"detail": Detail.FAR, "wanted": Detail.FAR, "far": arrays, "tile": tile, "fine": null,
				"busy": false, "asked": 0, "distance": INF}
		if not _far_tiles.has(tile):
			var instance := MeshInstance3D.new()
			instance.name = "Far_%d_%d" % [tile.x, tile.y]
			instance.position = Vector3(tile.x * FAR_TILE * data.chunk_size, 0.0, tile.y * FAR_TILE * data.chunk_size)
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(instance)
			_far_tiles[tile] = instance
	for tile: Vector2i in _far_tiles:
		_far_strides[tile] = _far_stride(tile)
		_rebuild_far_tile(tile)


## The grid of a far tile (in overview samples: 1, 2, 4, or 8) for its distance from the view.
func _far_stride(tile: Vector2i) -> int:
	var size := FAR_TILE * data.chunk_size
	var dx := maxf(maxf(tile.x * size - _focus.x, _focus.x - (tile.x + 1) * size), 0.0)
	var dz := maxf(maxf(tile.y * size - _focus.z, _focus.z - (tile.y + 1) * size), 0.0)
	var distance := Vector2(dx, dz).length()
	var limits: Array = ground_detail.far
	for level in limits.size():
		if distance < float(limits[level]):
			return 1 << level
	return 1 << limits.size()


## Makes the far tiles again whose grid must change, or that show other chunks now
## (one each frame).
func _update_far_strides() -> void:
	for tile: Vector2i in _far_tiles:
		var stride := _far_stride(tile)
		if stride != _far_strides[tile] or _far_dirty.has(tile):
			_far_strides[tile] = stride
			_rebuild_far_tile(tile)
			_work += 1
			return


## Makes the mesh of a far tile from the far arrays of its chunks that show no finer
## mesh and that the eye can see. The vertices are those of all its chunks, so a new
## mesh for another set of chunks only puts lists of indices together.
func _rebuild_far_tile(tile: Vector2i) -> void:
	_far_dirty.erase(tile)
	var instance: MeshInstance3D = _far_tiles[tile]
	var stride: int = _far_strides.get(tile, 1)
	var indices := PackedInt32Array()
	var parts: Dictionary = _far_parts.get(tile, {})
	if parts.get("stride", 0) != stride:
		parts = _make_far_parts(tile, stride)
		_far_parts[tile] = parts
	for key: Vector2i in parts.indices:
		var state: Dictionary = _chunks[key]
		if state.detail == Detail.FAR and not state.get("hide", false):
			indices.append_array(parts.indices[key])
	if indices.is_empty():
		instance.mesh = null
		return
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = parts.vertices
	result[Mesh.ARRAY_NORMAL] = parts.normals
	result[Mesh.ARRAY_INDEX] = indices
	instance.mesh = TerrainBuilder.mesh(result, _ground_material)


## The vertices and the normals of all chunks of a far tile, and the indices of each chunk.
func _make_far_parts(tile: Vector2i, stride: int) -> Dictionary:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := {}
	for j in FAR_TILE:
		for i in FAR_TILE:
			var key := Vector2i(tile.x * FAR_TILE + i, tile.y * FAR_TILE + j)
			if not _chunks.has(key):
				continue
			var arrays: Array = _chunks[key].far[stride]
			var first := vertices.size()
			vertices.append_array(Transform3D(Basis.IDENTITY, Vector3(i, 0.0, j) * data.chunk_size)
					* (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			normals.append_array(arrays[Mesh.ARRAY_NORMAL])
			var some: PackedInt32Array = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
			for k in some.size():
				some[k] += first
			indices[key] = some
	return {"stride": stride, "vertices": vertices, "normals": normals, "indices": indices}


func _make_markers() -> void:
	var font: Font = load("res://assets/fonts/BeVietnamPro-SemiBold.ttf")
	var placed: Array[Vector3] = []
	for record: Dictionary in data.landmarks:
		if not record.get("found", false):
			continue
		var label := Label3D.new()
		label.name = "Marker_" + str(record.id)
		label.text = record.name_vi
		label.font = font
		label.font_size = 48
		label.outline_size = 12
		label.modulate = Color("#FFF8E0")
		label.outline_modulate = Color("#3A2A1A")
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.pixel_size = 0.0006
		label.set_meta("test_id", "marker." + str(record.id))
		label.visible = GameState.all_args().has("--debug")
		markers.append(label)
		var pos: Array = record.position
		var height := float(record.get("height", data.overview_height(pos[0], pos[1])))
		label.position = Vector3(pos[0], maxf(height, 0.0) + MARKER_HEIGHT, pos[1])
		# Two landmarks at the same place (the lighthouse on the top of Núi Nhỏ):
		# the second label is higher.
		for other: Vector3 in placed:
			if Vector2(other.x - label.position.x, other.z - label.position.z).length() < MARKER_SPACING \
					and absf(other.y - label.position.y) < MARKER_STACK:
				label.position.y = other.y + MARKER_STACK
		placed.append(label.position)
		add_child(label)
