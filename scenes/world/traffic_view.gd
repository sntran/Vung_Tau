class_name TrafficView
extends Node3D
## The vehicles of the traffic (plan 0032, D8, R6): the three two-wheelers of
## the game, each with a rider of World, in a few MultiMeshes.
##
## setup() makes the parts one time. For each kind of vehicle and each level
## of the preset (mid and far, or "low" on Low; levels_for()): the body in two
## meshes ("paint", white times the paint color
## of each vehicle, and "rest", the colors of the materials in the points) and
## each wheel in a mesh of its own, in the frame of its joint, so that it
## turns about its axle. For each rider and each level: one mesh in the
## colors of its materials, in the pose of its skeleton (the pose "ride":
## _binds() and _posed() pose the points of the skin, and a MultiMesh has no
## skeleton). Then a card (the impostor of World) for each kind
## and each rider, and a dark patch for the ground. Each part is one
## MultiMesh: the parts of one kind and level are one MultiMesh for all the
## vehicles of that kind (D8: "one MultiMesh for each kind and level").
##
## show_vehicles() puts the vehicles of a frame in the MultiMeshes. The
## nearest MESH_COUNT vehicles of the preset have meshes (the mid level to
## LEVEL_ENDS.x, then the far level; on Low the level "low"), and the others
## have cards to CARD_END:
## a crowd of meshes is over the budget of Low (D11: a vehicle with its rider
## is about 6 000 triangles at the far level and 15 000 at the mid level). On
## Low the traffic casts no shadow (a shadow pass doubles the draw calls), so
## each vehicle has a patch; on the other presets the vehicles with meshes
## cast shadows, and only the cards have a patch.
##
## Plan 0037, R16: the other vehicles (bicycles, three-wheelers, cars, trucks, vans)
## have the meshes of WideModel at all the presets: the body with its wheels and its
## pedals (the shader turns them), and the driver. Far away, one card shows the vehicle
## with its driver.
##
## The riders sit at the seat of the scooter of World (the order of each
## rider: the scene "ride" of the blueprint traveler, the person alone). The
## seats of the motorbikes of the game are a little higher or lower: each kind
## lifts its rider by the height of its seat over the seat of the scooter
## (seat_lift()).

const VEHICLES: Array[String] = ["scooter_tay_ga_1", "cub_50", "dream_100", "xe_dap", "xich_lo", "xe_ba_gac", "xe_lam", "xe_tai_nho",
		"xe_con_sedan", "xe_con_nho", "xe_7_cho", "xe_16_cho", "xe_dien_du_lich"]
## Plan 0037, R13: the persons who ride with the rider: the group of assets/world/wide_level.json.
const WITH := "di_cung"
## On Low, the persons with a rider have at most this many triangles for each number of them (0: a load), so that a
## scooter with its people has at most LOW_MESH_TRIANGLES and this (plan 0038, section 7: 3 900 for three people,
## 4 800 for four, and 6 500 for six).
const LOW_WITH_TRIANGLES: Array[int] = [800, 800, 950, 1850, 3550, 3550]
## Plan 0037, R16: on Low, a three-wheeler with its people has at most 3 000 triangles, and its goods 800.
const LOW_WIDE_TRIANGLES := 3800
const RIDERS: Array[String] = ["rider_1", "rider_2", "rider_3", "rider_4", "rider_5", "rider_6"]
const LEVELS: Array[String] = ["mid", "far"]
const WHEELS: Array[String] = ["front_wheel", "rear_wheel"]
## The most vehicles with meshes (the nearest) of each preset.
const MESH_COUNT := {"low": 5, "medium": 8, "high": 12, "ultra": 16}
## The end of the mid level (x) and of the far level (y) of each preset, m.
## Low has no mid level: all its vehicles with meshes have the level "low".
const LEVEL_ENDS := {"low": Vector2(0.0, 40.0), "medium": Vector2(15.0, 50.0), "high": Vector2(30.0, 80.0),
		"ultra": Vector2(40.0, 110.0)}
## The end of the cards (D4: the boids are within 250 m of the player).
const CARD_END := 250.0
## The triangles of a vehicle with no meshes: the card of the vehicle, the
## card of its rider, and its patch.
const CARD_TRIANGLES := 6
## D11, PT-69: on Low the vehicles with meshes have the level "low" of
## tools/world/low_level.py (WorldModel.add_low()): the fork, the handlebar,
## the mirrors, the two tires, and the helmet stay (report 0035, D-0035-12). A
## vehicle with its rider and its patch has at most LOW_MESH_TRIANGLES. The
## traffic gives a vehicle a card when the frame has no room for it (Traffic.LOW_TRIANGLES).
const LOW_MESH_TRIANGLES := 2950
## The presets on which the vehicles with meshes cast shadows.
const SHADOW_PRESETS: Array[String] = ["medium", "high", "ultra"]
## The card of a rider is nearer to the camera than the card of its vehicle by
## this distance, so the two cards do not cut each other (m).
const RIDER_CARD_AHEAD := 0.45
## The card of the persons with the rider is nearer than that or farther by this part of it.
const WITH_AHEAD := 0.25
## The patch on the ground: its width and its length (m), and its darkness.
const PATCH_SIZE := Vector2(1.0, 2.2)
const PATCH_ALPHA := 0.45
## PT-94: a patch with less than about one pixel in its height does not show: past the distance d with d * d = PATCH_FAR * the height of the
## eye over the ground (at least 1 m): 80 m for a person who stands. A patch of a wide vehicle is longer.
const PATCH_FAR := 3700.0
const WIDE_PATCH_FAR := 8000.0
## The box of the parts goes with the eye in steps of this length (m), so that the renderer does not get a new box in each frame.
const BOX_STEP := 32.0
## The seat of the scooter of World: the point under the hips of a rider, in
## x and z of the frame of the model (+Z to the front).
const SEAT_POINT := Vector2(0.0, -0.33)

## The dark patch under a wide vehicle: its size as a part of the box of the vehicle, and its darkness.
const WIDE_PATCH := Vector2(1.3, 1.12)
## Plan 0037, R20: the shade of the goods of an open vehicle: a box from this height (m), with this part of its
## length, and this far (m) from its middle: to the front on a xích lô, and to the back on a xe ba gác.
const GOODS_FROM := 0.6
const GOODS_LONG := 0.4
const GOODS_AHEAD := 0.45
const WIDE_PATCH_ALPHA := 0.78
## The part of that patch with the full dark, from its middle.
const WIDE_PATCH_FULL := 0.6
## Under an open vehicle (a xích lô, a xe ba gác), the patch has this part of the size and of the darkness.
const OPEN_PATCH := Vector2(0.85, 0.6)
## The vehicles whose shade is a box. The others have the shape of a two-wheeler with its rider.
const CLOSED: Array[String] = ["xe_lam", "xe_tai_nho", "xe_con_sedan", "xe_con_nho", "xe_7_cho", "xe_16_cho", "xe_dien_du_lich"]

## The ids of the kinds and the riders of setup().
var vehicle_ids: Array[String] = []
var rider_ids: Array[String] = []
var capacity := 0
## True when all the parts are there (setup(), or begin() and build_step()).
var built := false
## True when a model has no files.
var failed := false

var _kinds: Array[Dictionary] = []
var _riders: Array[Dictionary] = []
var _patch: _Part
## Plan 0037, R2: on Low, four boxes for each vehicle near the eye cast its shade (SunShade).
var _shape: _Part
## Plan 0037, R16: the patch and the box of the shade of the wide vehicles, and the sign of a taxi.
var _wide_patch: _Part
## The lights of the vehicles (VehicleLight), and the time when they are on.
var _light: _Part
var lights_on := false
var _box_shape: _Part
var _taxi_sign: _Part
var _parts: Array[_Part] = []
## The parts of _parts that drew one time (draw_new()).
var _drawn := 0
var _shadows := false
## The levels that the parts have (LEVEL_IDS).
var _made: Array[String] = []
## D-0035-04: the shadows that the parts cast now (-1: not set yet).
var _shadows_set := -1
var _mesh_vehicles: Array[int] = []
## The nearest vehicles of the last meshes_within(), and the size of its list (-1: used).
var _nearest_ones: Array[int] = []
var _nearest_of := -1
var _wheel_at: Dictionary = {}
var _counts := {}
var _pending: Array = []
## mesh_triangles() of each preset.
var _mesh_triangles := {}
## D-0035-04: the parts of the kinds and the riders in arrays for
## show_vehicles() (_index()), so that a frame does not look for them by name
## in the dictionaries. A level is MID, FAR, or LOW (LEVEL_IDS).
var _kind_levels: Array = []
var _kind_lift := PackedFloat32Array()
var _kind_cards: Array = []
## The _Wide of each kind, or null for a two-wheeler with a rider of World.
var _kind_wide: Array = []
var _kind_lit: Array[bool] = []
var _kind_light: Array[Vector3] = []
var _rider_parts: Array = []
var _rider_cards: Array = []
## Plan 0037, R13: the persons who ride with a rider. "drivers" has a part for each row of WideModel.people_of().
var _with: _Wide
var _rider_low := PackedFloat32Array()
## D-0035-04: the parts with instances in the last frame.
var _used: Array[_Part] = []
## Plan 0040, R2: the vehicles with meshes of the last frame that have a near form (FinishedModel): the entries of NearForms, with
## the part of the low form and the number of the copy in it. "finished_stamp" changes in each frame.
var finished_here: Array = []
var finished_stamp := 0
var _kind_finished: Array[String] = []

const MID := 0
const FAR := 1
const LOW := 2
const LEVEL_IDS := {"mid": MID, "far": FAR, "low": LOW}


## One vehicle of show_vehicles(). PT-94: the traffic changes and reads 60 of them in each frame, and the fields of an object cost less
## than the keys of a dictionary.
class Shown:
	## Its ground point and its heading (+Z to the front), in the frame of the view.
	var at := Transform3D()
	## The numbers of its model and of its rider (vehicle_ids, rider_ids).
	var kind := 0
	var rider := 0
	## The turn of its wheels (degrees).
	var wheel := 0.0
	var paint := Color.WHITE
	## The persons or the load with a rider (WideModel.people_of()), and the goods (WideModel.goods_of()), or -1.
	var with := -1
	var goods := -1
	## How much longer than a motorbike it is at each end (m), and how much lower it stands on its wheels (m).
	var longer := 0.0
	var low := 0.0
	## The number of its driver when it stands at its place, or -1.
	var still := -1


	## An entry from a dictionary with the same names (the tests).
	static func from_dictionary(d: Dictionary) -> Shown:
		var out := Shown.new()
		for key: String in d:
			out.set(key, d[key])
		return out


## One MultiMesh of the view.
class _Part:
	var node: MultiMeshInstance3D
	var multimesh: MultiMesh
	## The MultiMesh in the RenderingServer (_put()).
	var rid: RID
	## The view gives a color to each instance (false: no colors, or white in
	## each instance from _new_part()).
	var colors := false
	## The color goes in the custom data of the instance (INSTANCE_CUSTOM).
	var customs := false
	var count := 0
	## The visible instances that the MultiMesh has now.
	var shown := 0
	## The node shows now, and its box (show_vehicles()).
	var on := false
	var box := AABB()
	## The most instances: MESH_COUNT of the presets for a part with meshes.
	var capacity := 0
	var triangles := 0
	var surfaces := 0
	## "mesh", "card", or "patch": a part with meshes casts the shadows of the preset.
	var group := "mesh"


## The parts of one level of a kind (_index()).
class _Level:
	## The motorbike with its wheels: the shader turns them (_one_mesh()).
	var body: _Part
	## The places of the front wheel and the rear wheel.
	var wheels: Array[Vector3] = []


## The parts of a vehicle of WideModel (plan 0037, R16).
class _Wide:
	## Null while the near file is in a pack that is not there yet.
	var body: _Part
	var asked := false
	## The places of the wheels. Their meshes are in the body.
	var wheels: Array[Vector3] = []
	var pedals := false
	var drivers: Array[_Part] = []
	var still: Array[_Part] = []
	## Plan 0037, R20: the goods, the facts of each one (WideModel.goods_of()), and the body with its roof folded.
	var loads: Array[_Part] = []
	var goods: Array = []
	var body_open: _Part
	var card: _Part
	var rows := 1
	var roof := Vector3.ZERO
	var size := Vector3.ONE
	var closed := true
	var triangles := 0
	## PT-94: the transforms in the box of the vehicle with no goods (row 0) and with each of its goods: the patch, the simple shape
	## for the shade, the shape of the goods, and the middle of the body. To make them for each vehicle in each frame took
	## 2 microseconds.
	var patches: Array[Transform3D] = []
	var shapes: Array[Transform3D] = []
	var goods_shapes: Array[Transform3D] = []
	var bodies: Array[Transform3D] = []

	func measure() -> void:
		for g in range(-1, goods.size()):
			var box := size if g < 0 else Vector3(goods[g].size[0], goods[g].size[1], goods[g].size[2])
			var flat := Vector3(box.x * WIDE_PATCH.x, 1.0, box.z * WIDE_PATCH.y)
			if not closed:
				flat = Vector3(flat.x * OPEN_PATCH.x, OPEN_PATCH.y, flat.z * OPEN_PATCH.x)
			patches.append(Transform3D(Basis.from_scale(flat), Vector3(0.0, 0.03, 0.0)))
			shapes.append(Transform3D(Basis.from_scale(box if closed else Vector3(maxf(box.x / 0.75, 1.0), 1.0, box.z / 1.9)), Vector3.ZERO))
			# The goods over the seat or over the bed: _put_wide() adds GOODS_AHEAD.
			goods_shapes.append(Transform3D(Basis.from_scale(Vector3(box.x * 0.85, box.y - GOODS_FROM, box.z * GOODS_LONG)), Vector3(0.0, GOODS_FROM, 0.0)))
			bodies.append(Transform3D(Basis(), Vector3(0.0, 0.0, 0.0 if g < 0 else -float(goods[g].middle))))


## Makes the parts of all the levels at once. False when a model has no files.
func setup(vehicles: Array[String] = VEHICLES, riders: Array[String] = RIDERS, most := 150) -> bool:
	begin(vehicles, riders, most)
	while not built and not failed:
		build_step()
	return built


## Starts to make the parts: build_step() makes one model each call (about
## 40 ms on a computer), so that the game can make them in some frames. With a
## preset, only the levels that it shows (levels_for()).
func begin(vehicles: Array[String] = VEHICLES, riders: Array[String] = RIDERS, most := 150, preset := "") -> void:
	vehicle_ids = vehicles.duplicate()
	rider_ids = riders.duplicate()
	capacity = most
	built = false
	failed = false
	_shadows_set = -1
	_pending.clear()
	_made = levels_for(preset)
	for id: String in vehicle_ids:
		_pending.append(["kind", id])
	for id: String in rider_ids:
		_pending.append(["rider", id])
	_pending.append(["patch", ""])


## Report 0035, D-0035-14: the levels of the meshes that a preset shows ("": all
## of them). To load and to make the mid and the far level is about 13 times the
## work of the level "low", and the web build made them in the first seconds
## after "can move" (3.1 s in 10 frames), with no use on Low.
static func levels_for(preset: String) -> Array[String]:
	if preset == "":
		return ["mid", "far", "low"]
	if _far_level(preset) == "low":
		return ["low"]
	return ["mid", "far"]


## The player can change the preset: true when the parts have its levels. Else
## it adds the missing levels to the work of build_step(). Until they are
## there, the vehicles show the levels that the parts have.
func has_levels_of(preset: String) -> bool:
	var missing: Array[String] = levels_for(preset)
	for level in _made:
		missing.erase(level)
	if missing.is_empty():
		return _pending.is_empty()
	_made.append_array(missing)
	for i in vehicle_ids.size():
		_pending.append(["kind_levels", i, missing])
	for i in rider_ids.size():
		_pending.append(["rider_levels", i, missing])
	return false


## Makes the next model of begin() or of has_levels_of(). True when all the
## parts are there.
func build_step() -> bool:
	if failed or _pending.is_empty():
		return built
	var item: Array = _pending.pop_front()
	match item[0]:
		"kind":
			var kind := _make_kind(item[1])
			if kind.is_empty():
				failed = true
				return false
			# The lift of the rider: the seat of this kind over the seat of the scooter of World (the first kind).
			if not kind.has("wide"):
				kind.lift = kind.seat_top - (_kinds[0].seat_top if not _kinds.is_empty() else kind.seat_top)
			_kinds.append(kind)
		"rider":
			var rider := _make_rider(item[1])
			if rider.is_empty():
				failed = true
				return false
			_riders.append(rider)
		"patch":
			_patch = _new_part(_patch_mesh(), false, "patch")
			_shape = _new_part(SunShade.rider_shape(), false, "shape")
			SunShade.as_shape(_shape.node)
			_wide_patch = _new_part(_wide_patch_mesh(), false, "patch")
			_light = _new_part(VehicleLight.mesh(), false, "light")
			_box_shape = _new_part(SunShade.boxes_mesh([[Vector3(0.0, 0.57, 0.0), Vector3(0.92, 0.84, 0.95)]]), false, "shape")
			SunShade.as_shape(_box_shape.node)
			_taxi_sign = _new_part(WideModel.taxi_sign(), false, "mesh")
			_make_with()
		"with_near":
			_make_with_near()
		"wide_near":
			_make_wide_near(_kinds[item[1]])
		"kind_levels":
			_add_kind_levels(_kinds[item[1]], item[2])
		"rider_levels":
			_add_rider_levels(_riders[item[1]], item[2])
	built = built or _pending.is_empty()
	if _pending.is_empty():
		_mesh_triangles.clear()
		_index()
	return _pending.is_empty()


## D-0035-19: true when a part did not draw yet.
func has_new_parts() -> bool:
	return _drawn < _parts.size()


## Draws each new part one time in the next frame, too small to see. The browser compiles
## a shader at its first use: with all the parts in the first frame with vehicles, that
## frame took 1.2 s to 1.5 s at Bãi Trước. Now a frame has at most one new kind of material
## (FirstDraw).
func draw_new(at: Vector3) -> void:
	# In the build, show_vehicles() does not run: the parts of the last frame go here.
	for part in _used:
		part.count = 0
		part.node.visible = false
		part.on = false
	_used = []
	var box := AABB(at - Vector3.ONE, Vector3.ONE * 2.0)
	while _drawn < _parts.size():
		var part := _parts[_drawn]
		if not FirstDraw.may_draw(FirstDraw.kind_of(part.multimesh.mesh)):
			return
		_drawn += 1
		_put(part, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), at), Color.WHITE)
		part.multimesh.visible_instance_count = part.count
		part.shown = part.count
		part.node.custom_aabb = box
		part.box = box
		part.node.visible = true
		part.on = true


## D-0035-04: puts the parts of the kinds and the riders in the arrays of
## show_vehicles().
func _index() -> void:
	_kind_levels.clear()
	_kind_lift.clear()
	_kind_cards.clear()
	_kind_wide.clear()
	_kind_lit.clear()
	_kind_light.clear()
	_kind_finished.clear()
	for kind: Dictionary in _kinds:
		_kind_finished.append(kind.id if FinishedModel.has(kind.id) else "")
		var wide: _Wide = kind.get("wide")
		_kind_wide.append(wide)
		_kind_lit.append(not VehicleLight.DARK.has(str(kind.id)))
		_kind_light.append(VehicleLight.scale_of(wide.size if wide != null else Traffic.BODY_SIZE, wide != null))
		for level: String in LEVEL_IDS:
			if not kind.parts.has(level):
				_kind_levels.append(null)
				continue
			var parts: Dictionary = kind.parts[level]
			var l := _Level.new()
			l.body = parts.body
			l.wheels = parts.wheels
			_kind_levels.append(l)
		_kind_lift.append(float(kind.lift))
		_kind_cards.append(kind.card)
	_rider_parts.clear()
	_rider_cards.clear()
	_rider_low.clear()
	for rider: Dictionary in _riders:
		for level: String in LEVEL_IDS:
			_rider_parts.append(rider.parts.get(level, _any_level(rider.parts)))
		_rider_cards.append(rider.card)
		_rider_low.append(float(rider.low))


## The parts of the least detailed level that a kind or a rider has.
static func _any_level(parts: Dictionary) -> Variant:
	for level: String in ["far", "low", "mid"]:
		if parts.has(level):
			return parts[level]
	return null


## The box of the mesh of a rider at a level, in the frame of its vehicle.
func rider_box(rider: int, level := "far") -> AABB:
	var part: _Part = _riders[rider].parts[level]
	return part.multimesh.mesh.get_aabb()


## The lift of the rider of a kind over the seat of the scooter of World (m).
func seat_lift(kind: int) -> float:
	return _kinds[kind].lift


## The radius of the front wheel of a kind (m): the turn of the wheel is the way over the radius.
func wheel_radius(kind: int) -> float:
	return _kinds[kind].radius


## The vehicles as Shown: the same list, or new entries for a list of dictionaries (a test).
static func _entries(vehicles: Array) -> Array:
	return vehicles.map(Shown.from_dictionary) if not vehicles.is_empty() and vehicles[0] is Dictionary else vehicles


## Puts the vehicles of a frame in the MultiMeshes (Shown, or a dictionary with the same names). "most_triangles" is the
## budget of the triangles of the traffic (-1: no budget), and "most_meshes"
## the most vehicles with meshes (-1: MESH_COUNT of the preset).
func show_vehicles(vehicles: Array, eye: Vector3, preset: String, most_triangles := -1, most_meshes := -1) -> void:
	var ends: Vector2 = LEVEL_ENDS.get(preset, LEVEL_ENDS.low)
	vehicles = _entries(vehicles)
	# The traffic asked meshes_within() for this list, and gives its own number: the nearest are known.
	if most_meshes < 0 or _nearest_of != vehicles.size():
		most_meshes = mini(meshes_within(preset, most_triangles, vehicles, eye), most_meshes if most_meshes >= 0 else 1000)
	_set_shadows(SHADOW_PRESETS.has(preset))
	# D-0035-04: only the parts of the last frame have instances.
	var last := _used
	_used = []
	finished_here.clear()
	finished_stamp += 1
	for part in last:
		part.count = 0
	_mesh_vehicles = _nearest_ones.slice(0, most_meshes)
	_nearest_of = -1
	var with_mesh := PackedByteArray()
	with_mesh.resize(vehicles.size())
	for i in _mesh_vehicles:
		with_mesh[i] = 1
	_wheel_at.clear()
	# PT-94 (D11): the counts in numbers, and each entry read one time.
	var meshes := 0
	var cards := 0
	var mids := 0
	var rider_cards := 0
	var patches := 0
	var card_end_sq := CARD_END * CARD_END
	var mid_end_sq := ends.x * ends.x
	var lift_patch := Vector3(0.0, 0.03, 0.0)
	var rider_count := _riders.size()
	var far_level: int = LEVEL_IDS[_far_level(preset)]
	var shape_end_sq := SunShade.PEOPLE_M * SunShade.PEOPLE_M if SunShade.is_on() and not _shadows else -1.0
	var i := -1
	for v: Shown in vehicles:
		i += 1
		var at := v.at
		var o := at.origin
		var d_sq := eye.distance_squared_to(o)
		if d_sq > card_end_sq:
			continue
		var k := v.kind
		if lights_on and _kind_lit[k] and v.still < 0:
			_put(_light, Transform3D(at.basis * Basis.from_scale(_kind_light[k]), o), Color.WHITE)
		if _kind_wide[k] != null:
			var near := with_mesh[i] == 1 and (_kind_wide[k] as _Wide).body != null
			var patch := (not near or not _shadows) and d_sq < WIDE_PATCH_FAR * maxf(eye.y - o.y, 1.0)
			_put_wide(_kind_wide[k], i, v, near, d_sq < shape_end_sq, patch)
			# The driver is in the picture of the vehicle.
			if near:
				meshes += 1
			else:
				cards += 1
				rider_cards += 1
			if patch:
				patches += 1
			continue
		if d_sq < shape_end_sq:
			_put(_shape, at, Color.WHITE)
		var r := v.rider % rider_count
		var b := at.basis
		var lifted_origin := o + b.y * _kind_lift[k]
		if with_mesh[i] == 1:
			var level := MID if d_sq < mid_end_sq and _kind_levels[k * 3 + MID] != null else far_level
			if _kind_levels[k * 3 + level] == null:
				level = FAR if _kind_levels[k * 3 + FAR] != null else LOW
			var parts: _Level = _kind_levels[k * 3 + level]
			var degrees := v.wheel
			var paint := v.paint
			var own := Color(paint.r, paint.g, paint.b, fposmod(degrees / 360.0 / WideModel.TURNS, 1.0))
			_put(parts.body, at, own)
			if _kind_finished[k] != "":
				finished_here.append([v, _kind_finished[k], at, Color.WHITE, own, self, parts.body, parts.body.count - 1])
			_wheel_at[i] = [at, parts.wheels, degrees]
			_put(_rider_parts[r * 3 + level], Transform3D(b, lifted_origin), Color.WHITE)
			var with := v.with
			if with >= 0 and _with != null and with < _with.drivers.size():
				_put(_with.drivers[with], Transform3D(b, lifted_origin), Color(0.0, 0.0, 0.0, 0.0))
			meshes += 1
			mids += 1 if level == MID else 0
			if not _shadows:
				_put(_patch, Transform3D(b, o + lift_patch), Color.WHITE)
				patches += 1
			continue
		var card: Variant = _kind_cards[k]
		if card != null:
			# PT-94: _put() with no call for the cards and the patches of the far vehicles. A call makes a new copy of each transform.
			var part: _Part = card
			var n := part.count
			if n < part.capacity:
				if n == 0:
					_used.append(part)
				var rid := part.rid
				RenderingServer.multimesh_instance_set_transform(rid, n, at)
				RenderingServer.multimesh_instance_set_color(rid, n, v.paint)
				part.count = n + 1
		var rider_card: Variant = _rider_cards[r]
		if rider_card != null:
			var to_eye := eye - o
			to_eye.y = 0.0
			var way := to_eye.normalized() if to_eye.length_squared() > 0.0001 else Vector3.ZERO
			var ahead := way * RIDER_CARD_AHEAD
			var part: _Part = rider_card
			var n := part.count
			if n < part.capacity:
				if n == 0:
					_used.append(part)
				RenderingServer.multimesh_instance_set_transform(part.rid, n, Transform3D(b, lifted_origin + b.y * _rider_low[r] + ahead))
				part.count = n + 1
			rider_cards += 1
			var with := v.with
			if with >= 0 and _with != null and with < _with.rows:
				# The person behind is nearer to me than the rider when I am behind them.
				var behind := ahead * (1.0 - WITH_AHEAD * b.z.dot(way))
				_put(_with.card, Transform3D(b, lifted_origin + behind), Color(1.0, 1.0, 1.0, (float(with) + 0.5) / float(_with.rows)))
		cards += 1
		if d_sq > PATCH_FAR * maxf(eye.y - o.y, 1.0):
			continue
		if _patch.count < _patch.capacity:
			if _patch.count == 0:
				_used.append(_patch)
			RenderingServer.multimesh_instance_set_transform(_patch.rid, _patch.count, Transform3D(b, o + lift_patch))
			_patch.count += 1
		patches += 1
	var counts := {"meshes": meshes, "cards": cards, "mid": mids, "far": meshes - mids, "rider_meshes": meshes,
			"rider_cards": rider_cards, "patches": patches}
	_counts = counts
	var reach := Vector3(CARD_END, 60.0, CARD_END) + Vector3.ONE * BOX_STEP
	var box := AABB(eye.snappedf(BOX_STEP) - reach, reach * 2.0)
	for part in last:
		if part.count == 0:
			part.node.visible = false
			part.on = false
	for part in _used:
		if not part.on:
			part.node.visible = true
			part.on = true
		if part.shown != part.count:
			part.multimesh.visible_instance_count = part.count
			part.shown = part.count
		if part.box != box:
			part.node.custom_aabb = box
			part.box = box


## Puts a vehicle of WideModel in its parts (R16).
func _put_wide(wide: _Wide, index: int, v: Shown, near: bool, shade: bool, patch: bool) -> void:
	var at := v.at
	var paint := v.paint
	var goods := v.goods
	if goods >= wide.goods.size():
		goods = -1
	# Plan 0037, R21: "at" is the middle of the box of the vehicle with its goods.
	var row := goods + 1
	if shade:
		if wide.closed:
			_put(_box_shape, at * wide.shapes[row], Color.WHITE)
		else:
			_put(_shape, at * wide.shapes[row], Color.WHITE)
			if goods >= 0:
				_put(_box_shape, at.translated_local(Vector3(0.0, 0.0, GOODS_AHEAD if wide.pedals else -GOODS_AHEAD)) * wide.goods_shapes[row], Color.WHITE)
	if patch:
		_put(_wide_patch, at * wide.patches[row], Color.WHITE)
	if goods >= 0:
		at = at * wide.bodies[row]
	if not near:
		if wide.rows > 1:
			# The first rows are the drivers, and then there is one for each arrangement of the goods.
			var drivers := wide.rows - wide.goods.size()
			paint.a = (float(drivers + goods if goods >= 0 else v.rider % drivers) + 0.5) / float(wide.rows)
		_put(wide.card, at, paint)
		return
	# Plan 0038, R9: with many people in it, a taxi stands lower on its wheels.
	var low := v.low
	var on := at.translated_local(Vector3.DOWN * low) if low > 0.0 else at
	var degrees := v.wheel
	# The shader turns the wheels and the crank. A red of less than 0 is a taxi in white and green.
	var own := Color(paint.r if paint.a >= 0.7 else -1.0, paint.g, paint.b, fposmod(degrees / 360.0 / WideModel.TURNS, 1.0))
	var open: bool = goods >= 0 and wide.goods[goods].open and wide.body_open != null
	var body := wide.body_open if open else wide.body
	_put(body, on, own)
	if _kind_finished[v.kind] != "":
		finished_here.append([v, _kind_finished[v.kind], on, FinishedModel.copy_color(0.0, 0.0, 2 if open else 1), own, self, body, body.count - 1])
	if goods >= 0:
		_put(wide.loads[goods], at, Color.WHITE)
	_wheel_at[index] = [at, wide.wheels, degrees]
	var crank_turn := deg_to_rad(degrees / WideModel.GEAR)
	if v.still >= 0:
		# Plan 0037, R18: the driver of a xích lô that waits sleeps or sits in his front seat. A parked car is empty.
		if not wide.still.is_empty():
			_put(wide.still[v.still % wide.still.size()], at, Color.WHITE)
	elif not wide.drivers.is_empty():
		_put(wide.drivers[v.rider % wide.drivers.size()], on, Color(crank_turn, 0.0, 0.0, 0.0))
	if paint.a < 0.9:
		_put(_taxi_sign, on * Transform3D(Basis(), wide.roof), Color.WHITE)


## Hides the low form of an entry of finished_here while NearForms shows its near form. (The next frame puts each vehicle again.)
func hide_finished(entry: Array, hidden: bool) -> void:
	var at: Transform3D = entry[2]
	RenderingServer.multimesh_instance_set_transform((entry[6] as _Part).rid, entry[7], Transform3D(Basis.from_scale(Vector3.ZERO), at.origin) if hidden else at)


## D11, PT-69: the most vehicles with meshes on a preset, when the traffic has a budget of
## "most_triangles" (-1: no budget). Each vehicle has at least its cards (CARD_TRIANGLES). The nearest
## vehicles get meshes, one after the other, while the triangles of each one (triangles_of()) fit.
func meshes_within(preset: String, most_triangles: int, vehicles: Array, eye: Vector3) -> int:
	var most: int = MESH_COUNT.get(preset, MESH_COUNT.low)
	vehicles = _entries(vehicles)
	_nearest_ones = _nearest(vehicles, eye, mini(most, vehicles.size()), (LEVEL_ENDS.get(preset, LEVEL_ENDS.low) as Vector2).y)
	_nearest_of = vehicles.size()
	if most_triangles < 0 or not built:
		return most
	var rest := most_triangles - vehicles.size() * CARD_TRIANGLES
	for n in _nearest_ones.size():
		rest -= triangles_of(preset, vehicles[_nearest_ones[n]])
		if rest < 0:
			return n
	return most


## The triangles that the meshes of a vehicle of show_vehicles() add to its cards on a preset. A plain
## motorbike with its rider is 3 000 triangles on Low, and a xích lô with goods 4 000: with the largest
## number for each one, fewer vehicles near me had meshes.
func triangles_of(preset: String, vehicle: Variant) -> int:
	var v: Shown = Shown.from_dictionary(vehicle) if vehicle is Dictionary else vehicle
	var wide: _Wide = _kind_wide[v.kind]
	if wide != null:
		var goods := v.goods
		return maxi(0, wide.triangles + (wide.loads[goods].triangles if goods >= 0 and goods < wide.loads.size() else 0))
	var with := v.with
	return mesh_triangles(preset) + (_with.drivers[with].triangles if with >= 0 and _with != null and with < _with.drivers.size() else 0)


## The most triangles that the meshes of a motorbike and its rider alone add to their
## cards on a preset (the largest kind and the largest rider, at the mid level
## when the preset has it, and the patch on a preset with no shadows).
func mesh_triangles(preset: String) -> int:
	if _mesh_triangles.has(preset):
		return _mesh_triangles[preset]
	var level := "mid" if float((LEVEL_ENDS.get(preset, LEVEL_ENDS.low) as Vector2).x) > 0.0 else _far_level(preset)
	var vehicle := 0
	for kind: Dictionary in _kinds:
		if kind.has("wide"):
			continue
		var parts: Dictionary = kind.parts.get(level, _any_level(kind.parts))
		var sum := 0
		vehicle = maxi(vehicle, (parts.body as _Part).triangles)
	var rider := 0
	for r: Dictionary in _riders:
		rider = maxi(rider, (r.parts.get(level, _any_level(r.parts)) as _Part).triangles)
	var patch := 0 if SHADOW_PRESETS.has(preset) else 2
	_mesh_triangles[preset] = vehicle + rider + patch - CARD_TRIANGLES
	return _mesh_triangles[preset]


## The most vehicles with meshes of all the presets.
static func _most_meshes() -> int:
	var most := 0
	for preset: String in MESH_COUNT:
		most = maxi(most, int(MESH_COUNT[preset]))
	return most


## The level of the vehicles with meshes past the mid level: "low" on Low.
static func _far_level(preset: String) -> String:
	return "low" if preset == "low" else "far"


## The counts of the last frame: "meshes", "cards", "mid", "far",
## "rider_meshes", "rider_cards", and "patches".
func counts() -> Dictionary:
	return _counts


## The cost of the last frame: "draw_calls" (each surface of each MultiMesh
## that shows, and again for its shadow), "triangles", "shadow_casters", and
## "shade_triangles" (the simple shapes that only cast the shade of the sun, plan
## 0037, R2: they have the budget of the shade, not the budget of the traffic).
func cost() -> Dictionary:
	var calls := 0
	var triangles := 0
	var casters := 0
	var shade := 0
	for part in _parts:
		if part.count == 0:
			continue
		if part.group == "shape":
			shade += part.triangles * part.count
			continue
		calls += part.surfaces
		triangles += part.triangles * part.count
		if part.node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			casters += 1
			calls += part.surfaces
	return {"draw_calls": calls, "triangles": triangles, "shadow_casters": casters, "shade_triangles": shade}


## The indices of the vehicles with meshes in the last frame, in their order.
func mesh_vehicles() -> Array[int]:
	var out := _mesh_vehicles.duplicate()
	out.sort()
	return out


## The transform of a wheel ("front" or "rear") of a vehicle with meshes in the last frame.
func wheel_transform(index: int, wheel: String) -> Transform3D:
	if not _wheel_at.has(index):
		return Transform3D()
	var places: Array[Vector3] = _wheel_at[index][1]
	var place := places[0]
	for one in places:
		if (one.z > place.z) == (wheel == "front") and one.z != place.z:
			place = one
	return (_wheel_at[index][0] as Transform3D) * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(_wheel_at[index][2])), place)


## The indices of the nearest "most" vehicles within "end" m, nearest first.
static func _nearest(vehicles: Array, eye: Vector3, most: int, end: float) -> Array[int]:
	var best: Array[int] = []
	var best_d: Array[float] = []
	if most <= 0:
		return best
	var end_sq := end * end
	var i := -1
	for v: Shown in vehicles:
		i += 1
		var d := eye.distance_squared_to(v.at.origin)
		if v.longer > 0.0:
			# Plan 0037, R16: the end of a long vehicle is nearer than its middle.
			var end_of := maxf(sqrt(d) - v.longer, 0.0)
			d = end_of * end_of
		if d > end_sq or (best.size() == most and d >= best_d[most - 1]):
			continue
		var k := best.size()
		while k > 0 and best_d[k - 1] > d:
			k -= 1
		best.insert(k, i)
		best_d.insert(k, d)
		if best.size() > most:
			best.resize(most)
			best_d.resize(most)
	return best


## D-0035-04: the RenderingServer keeps the instances of a MultiMesh, and
## sends to the GPU only the instances that changed. Before, the view wrote
## each instance in a buffer of the script (12 or 16 numbers, each a step of
## the script) and gave all the buffer to the renderer at each frame.
func _put(part: _Part, t: Transform3D, c: Color) -> void:
	if part.count >= part.capacity:
		return
	if part.count == 0:
		_used.append(part)
	RenderingServer.multimesh_instance_set_transform(part.rid, part.count, t)
	if part.colors:
		RenderingServer.multimesh_instance_set_color(part.rid, part.count, c)
	elif part.customs:
		RenderingServer.multimesh_instance_set_custom_data(part.rid, part.count, c)
	part.count += 1


## D-0035-04: the shadows change only with the preset. A change of
## cast_shadow is a call to the RenderingServer for each part (64), and the
## view made it at each frame.
func _set_shadows(on: bool) -> void:
	_shadows = on
	if _shadows_set == int(on):
		return
	_shadows_set = int(on)
	for part in _parts:
		if part.group == "shape":
			continue
		var cast := on and part.group == "mesh"
		part.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## "white": each instance of the part is white (the view gives no color). "customs": the color goes in the
## custom data. The colors of the instances are white then: with custom data and no colors, the web renderer (Compatibility)
## makes the color of each point black.
func _new_part(mesh: Mesh, colors: bool, group: String, white := false, customs := false) -> _Part:
	var part := _Part.new()
	part.multimesh = MultiMesh.new()
	part.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	part.multimesh.use_colors = colors or customs
	part.multimesh.use_custom_data = customs
	part.multimesh.mesh = mesh
	# PT-94 (D11): only the vehicles with meshes have a part with meshes. The
	# renderer sends the instances of a part to the GPU at each frame.
	part.capacity = mini(capacity, _most_meshes()) if group == "mesh" else capacity
	part.multimesh.instance_count = part.capacity
	part.multimesh.visible_instance_count = 0
	part.rid = part.multimesh.get_rid()
	# The RenderingServer keeps a copy of the instances on the CPU from the
	# first instance that the view puts: it makes the copy here, while the
	# view is built, not in the first frame with the traffic.
	RenderingServer.multimesh_instance_set_transform(part.rid, 0, Transform3D())
	if (colors and white) or customs:
		for i in part.capacity:
			RenderingServer.multimesh_instance_set_color(part.rid, i, Color.WHITE)
	part.colors = colors and not white
	part.customs = customs
	part.group = group
	part.surfaces = mesh.get_surface_count()
	for s in mesh.get_surface_count():
		if mesh is ArrayMesh:
			# The lengths only: the arrays come back from the GPU, and the web build waits for the frame before.
			var indices := (mesh as ArrayMesh).surface_get_array_index_len(s)
			part.triangles += (indices if indices > 0 else (mesh as ArrayMesh).surface_get_array_len(s)) / 3
		else:
			part.triangles += ((mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]) as PackedInt32Array).size() / 3
	part.node = MultiMeshInstance3D.new()
	part.node.name = "%s_%d" % [group, _parts.size()]
	part.node.multimesh = part.multimesh
	part.node.visible = false
	part.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part.node)
	_parts.append(part)
	return part


## The parts of a vehicle of WideModel (R16). {} when it has no files. With its near file in a pack
## of the web build that is not there yet, it has only its far picture: has_new_files() adds the rest.
func _make_wide(id: String) -> Dictionary:
	if not WideModel.has(id):
		push_error("TrafficView: the vehicle \"%s\" has no file of tools/world/wide_level.py." % id)
		return {}
	var wide := _Wide.new()
	var kind := {"id": id, "wide": wide, "parts": {}, "card": null, "radius": 0.3, "seat_top": 0.0, "lift": 0.0}
	wide.card = _new_part(WideModel.card(id), false, "card", false, true)
	wide.rows = int(WideModel.facts_of(id).card.rows)
	wide.size = WideModel.size_of(id)
	wide.goods = WideModel.goods_of(id)
	wide.closed = CLOSED.has(id)
	wide.measure()
	if WideModel.near_is_there(id):
		_make_wide_near(kind)
	return kind


func _make_wide_near(kind: Dictionary) -> void:
	var wide: _Wide = kind.wide
	var model := WideModel.of(kind.id)
	if model == null or wide.body != null:
		return
	wide.body = _new_part(model.body, false, "mesh", false, true)
	wide.triangles = wide.body.triangles
	wide.wheels = model.wheels
	wide.pedals = model.pedals
	var most := 0
	for mesh in model.drivers:
		var part := _new_part(mesh, false, "mesh", false, true)
		wide.drivers.append(part)
		most = maxi(most, part.triangles)
	for mesh in model.still:
		wide.still.append(_new_part(mesh, false, "mesh", false, true))
	wide.triangles += most
	if model.body_open != null:
		wide.body_open = _new_part(model.body_open, false, "mesh", false, true)
	for mesh in model.loads:
		wide.loads.append(_new_part(mesh, false, "mesh", false, true))
	wide.roof = model.roof
	kind.radius = model.radius


## True while a vehicle has only its far picture.
func waits_for_files() -> bool:
	for wide: _Wide in _kind_wide.filter(func(one: Variant) -> bool: return one != null):
		if wide.body == null and not wide.asked:
			return true
	return _with != null and _with.drivers.is_empty() and not _with.asked


## True when the near files of a vehicle came after the view was built (a pack of the web
## build): build_step() makes their parts then.
func has_new_files() -> bool:
	var some := false
	for i in _kinds.size():
		var wide: _Wide = _kinds[i].get("wide")
		if wide != null and wide.body == null and not wide.asked and WideModel.near_is_there(_kinds[i].id):
			wide.asked = true
			some = true
			_pending.append(["wide_near", i])
	if _with != null and _with.drivers.is_empty() and not _with.asked and WideModel.near_is_there(WITH):
		_with.asked = true
		some = true
		_pending.append(["with_near", 0])
	return some


## Plan 0037, R13: the far picture of the persons who ride with a rider, and their near forms when the file is there.
func _make_with() -> void:
	if not WideModel.has(WITH):
		return
	_with = _Wide.new()
	_with.card = _new_part(WideModel.card(WITH), false, "card", false, true)
	_with.rows = WideModel.people_of(WITH).size()
	if WideModel.near_is_there(WITH):
		_with.asked = true
		_make_with_near()


func _make_with_near() -> void:
	var model := WideModel.of(WITH)
	if model == null or not _with.drivers.is_empty():
		return
	for mesh in model.people:
		var part := _new_part(mesh, false, "mesh", false, true)
		_with.drivers.append(part)


func _make_kind(id: String) -> Dictionary:
	if WideModel.has(id):
		return _make_wide(id)
	var kind := {"id": id, "parts": {}, "card": null, "radius": 0.3, "seat_top": 0.0, "lift": 0.0}
	if not _add_kind_levels(kind, _made):
		return {}
	if not WorldRow.impostor_values(id).is_empty():
		kind.card = _new_part(_card(id), true, "card")
	return kind


## Makes the parts of some levels of a kind. False when the model has no files.
func _add_kind_levels(kind: Dictionary, levels: Array[String]) -> bool:
	if kind.has("wide"):
		return true
	var id: String = kind.id
	if FinishedModel.has(id):
		return _add_finished(kind, levels)
	var some := _with_file(id, levels)
	var model := WorldModel.make(id, WorldMaterials.DEFAULT_PAINT, "", {}, some)
	if model == null:
		return false
	for level: String in some:
		var baked := _bake(model, level, WHEELS, false)
		var wheels: Array[Vector3] = []
		for wheel: String in WHEELS:
			if baked.apart.has(wheel):
				wheels.append((baked.apart[wheel].pivot as Transform3D).origin)
				if wheel == "front_wheel":
					kind.radius = baked.apart[wheel].radius
		kind.parts[level] = {"body": _new_part(_one_mesh(baked), false, "mesh", false, true), "wheels": wheels}
		# The seat of the first level that the game makes: they are within 1 cm.
		if kind.parts.size() == 1:
			kind.seat_top = baked.seat_top
	model.free()
	if kind.parts.is_empty():
		push_error("TrafficView: the model \"%s\" has no level of %s." % [id, levels])
	return not kind.parts.is_empty()


## Plan 0040: the low form of a finished model is each level of its kind. NearForms shows the near form over it.
func _add_finished(kind: Dictionary, levels: Array[String]) -> bool:
	var mesh := FinishedModel.low_mesh(kind.id)
	if mesh == null:
		push_error("TrafficView: the finished model \"%s\" has no low form." % kind.id)
		return false
	var facts := FinishedModel.facts_of(kind.id)
	var part: _Part = (kind.parts.values()[0] as Dictionary).body if not kind.parts.is_empty() else _new_part(mesh, false, "mesh", false, true)
	for level in levels:
		kind.parts[level] = {"body": part, "wheels": FinishedModel.wheels_of(kind.id)}
	kind.radius = float(facts.radius)
	kind.seat_top = float(facts.seat_top)
	return true


## The levels of a model that have a file. A model with no level "low" has its far level in place of it.
static func _with_file(id: String, levels: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for level: String in levels:
		var with_file := level if ResourceLoader.exists(WorldModel.ROOT + id + WorldModel.SUFFIX[level]) else "far"
		if not out.has(with_file):
			out.append(with_file)
	return out


func _make_rider(id: String) -> Dictionary:
	var rider := {"id": id, "parts": {}, "card": null, "low": 0.0}
	if not _add_rider_levels(rider, _made):
		return {}
	if not WorldRow.impostor_values(id).is_empty():
		rider.card = _new_part(_card(id), true, "card", true)
	return rider


## Makes the parts of some levels of a rider. False when the model has no files.
func _add_rider_levels(rider: Dictionary, levels: Array[String]) -> bool:
	var id: String = rider.id
	var some := _with_file(id, levels)
	var model := WorldModel.make(id, WorldMaterials.DEFAULT_PAINT, "", {}, some)
	if model == null:
		return false
	for level: String in some:
		var baked := _bake(model, level, [], true)
		if baked.groups.has("rest"):
			var mesh: ArrayMesh = baked.groups.rest
			rider.parts[level] = _new_part(mesh, false, "mesh")
			# The feet of the rider over the ground, in the frame of the vehicle:
			# the bottom of the card of the rider (impostors.py puts the lowest
			# point of the pose at the bottom of the picture).
			rider.low = mesh.get_aabb().position.y
	model.free()
	if rider.parts.is_empty():
		push_error("TrafficView: the rider \"%s\" has no level of %s." % [id, levels])
	return not rider.parts.is_empty()


static func _card(id: String) -> QuadMesh:
	var size := float(WorldRow.impostor_values(id).size)
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.center_offset = Vector3(0.0, size / 2.0, 0.0)
	quad.material = WorldRow.impostor_material(id)
	return quad


static func _patch_mesh() -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = PATCH_SIZE
	plane.material = _patch_material(PATCH_ALPHA, 0.0, false)
	return plane


## The patch under a wide vehicle: dark under its body, and soft at its edge.
static func _wide_patch_mesh() -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = _patch_material(WIDE_PATCH_ALPHA, WIDE_PATCH_FULL, true)
	return plane


static func _patch_material(dark: float, full: float, square: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = "traffic_patch"
	material.shader = load("res://shaders/vehicle_patch.gdshader")
	material.set_shader_parameter("dark", dark)
	material.set_shader_parameter("full", full)
	material.set_shader_parameter("square", float(square))
	return material


## The meshes of a level of a model, in the frame of the model (+Z to the
## front, the ground at y = 0): {"groups": {"paint", "rest"} (ArrayMesh),
## "apart": {joint: {"mesh", "pivot", "axis", "radius"}} for the meshes under
## each joint of "apart" (in the frame of the joint), and "seat_top"}. A
## person ("person" true) is in the frame of its vehicle: the lift of
## WorldModel goes, and its transparent surfaces (the lashes) go.
static func _bake(model: WorldModel, level_name: String, apart: Array, person: bool) -> Dictionary:
	var level := model.level(level_name)
	var unlift := Transform3D(Basis(), Vector3(0.0, -level.position.y, 0.0)) if person else Transform3D()
	var groups := {}
	var joints := {}
	var seat_top := -INF
	for name: String in apart:
		var joint := level.find_child(name, true, false) as Node3D
		if joint != null:
			joints[name] = {"node": joint, "at": _in_model(model, joint),
					"axis": (model.joints.get(name, {}).get("axis", Vector3.RIGHT) as Vector3).normalized(), "radius": 0.0}
	for node in level.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var owner_joint := ""
		var up: Node = mi
		while up != null and up != level:
			if joints.has(String(up.name)):
				owner_joint = String(up.name)
				break
			up = up.get_parent()
		var at: Transform3D = unlift * _in_model(model, mi)
		if owner_joint != "":
			at = (joints[owner_joint].at as Transform3D).affine_inverse() * at
		var mesh: Mesh = mi.mesh
		var binds: Array[Transform3D] = _binds(model, mi) if person else ([] as Array[Transform3D])
		var is_seat := String(mi.name) == "seat"
		for s in mesh.get_surface_count():
			var material := mi.get_active_material(s) as StandardMaterial3D
			if material == null or mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			if person and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var painted := not person and owner_joint == "" and material.resource_name != "" \
					and WorldMaterials.shared().is_paint(material.resource_name, "")
			var key := owner_joint if owner_joint != "" else ("paint" if painted else "rest")
			if not groups.has(key):
				groups[key] = {"vertices": PackedVector3Array(), "normals": PackedVector3Array(),
						"colors": PackedColorArray(), "indices": PackedInt32Array(), "material": material,
						"metallic": 0.0, "roughness": 0.0, "count": 0}
			var arrays := mesh.surface_get_arrays(s)
			if not binds.is_empty():
				arrays = _posed(arrays, binds)
			var top := _add_surface(groups[key], arrays, at, material, painted, owner_joint == "" and is_seat)
			seat_top = maxf(seat_top, top)
			if owner_joint != "":
				joints[owner_joint].radius = maxf(float(joints[owner_joint].radius),
						_radius(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX], at, joints[owner_joint].axis))
	var out := {"groups": {}, "apart": {}, "seat_top": seat_top if seat_top > -INF else 0.0}
	for key: String in groups:
		var mesh := _group_mesh(groups[key], key == "paint", person)
		if joints.has(key):
			out.apart[key] = {"mesh": mesh, "pivot": joints[key].at, "axis": joints[key].axis, "radius": joints[key].radius}
		else:
			out.groups[key] = mesh
	return out


## The groups and the wheels of _bake() in one mesh with the shader of the wide vehicles (shaders/vehicle.gdshader):
## one draw call for a motorbike near me, and not four (D11). The alpha of a color is 1 where the paint of the copy
## shows. UV2 is the axle of a wheel (z, and the height with 10).
static func _one_mesh(baked: Dictionary) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var axles := PackedVector2Array()
	var indices := PackedInt32Array()
	var values := {"rest": [0.0, 0.75], "paint": [0.1, 0.3]}
	var groups: Dictionary = baked.groups.merged(baked.apart)
	for key: String in groups:
		var wheel: bool = baked.apart.has(key)
		var mesh: ArrayMesh = groups[key].mesh if wheel else groups[key]
		var at: Transform3D = groups[key].pivot if wheel else Transform3D()
		if wheel and absf((at.basis.orthonormalized() * (groups[key].axis as Vector3)).x) < 0.99:
			push_error("TrafficView: a wheel does not turn around the x axis.")
		var arrays := mesh.surface_get_arrays(0)
		var start := vertices.size()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var turn := at.basis.inverse().transposed()
		var own: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in points.size():
			vertices.append(at * points[i])
			normals.append((turn * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)[i]).normalized())
			colors.append(Color(own[i].r, own[i].g, own[i].b, 1.0 if key == "paint" else 0.0))
			axles.append(Vector2(at.origin.z, at.origin.y + 10.0) if wheel else Vector2.ZERO)
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(start + i)
		if not wheel:
			var material := mesh.surface_get_material(0) as StandardMaterial3D
			values[key] = [material.metallic, material.roughness]
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = vertices
	all[Mesh.ARRAY_NORMAL] = normals
	all[Mesh.ARRAY_COLOR] = colors
	all[Mesh.ARRAY_TEX_UV2] = axles
	all[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	out.surface_set_material(0, WideModel.motorbike_material(values.paint[0], values.paint[1], values.rest[0], values.rest[1]))
	return out


## The transform of each bone of the skin of a mesh in the pose of its
## skeleton, in the frame of the mesh: the pose of a point is the sum of
## these transforms of the point, each times its weight. [] when the mesh
## has no skin. (bake_mesh_from_current_skeleton_pose() of Godot needs a skin
## that the rendering server keeps, and the headless runs have none.)
static func _binds(model: WorldModel, mi: MeshInstance3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skeleton == null or mi.skin == null:
		return out
	var to_mesh := _in_model(model, mi).affine_inverse() * _in_model(model, skeleton)
	for b in mi.skin.get_bind_count():
		var bone := mi.skin.get_bind_bone(b)
		if bone < 0:
			bone = skeleton.find_bone(mi.skin.get_bind_name(b))
		var pose := skeleton.get_bone_global_pose(bone) if bone >= 0 else Transform3D()
		out.append(to_mesh * pose * mi.skin.get_bind_pose(b))
	return out


## The arrays of a surface of a skinned mesh with its points and its normals
## in the pose of the binds (_binds()).
static func _posed(arrays: Array, binds: Array[Transform3D]) -> Array:
	var bones: Variant = arrays[Mesh.ARRAY_BONES]
	var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if bones == null or weights == null or points.is_empty():
		return arrays
	var b: PackedInt32Array = bones
	var w: PackedFloat32Array = weights
	var per := b.size() / points.size()
	var n: Variant = arrays[Mesh.ARRAY_NORMAL]
	var normals: PackedVector3Array = n if n != null else PackedVector3Array()
	var posed := PackedVector3Array()
	var posed_normals := PackedVector3Array()
	posed.resize(points.size())
	posed_normals.resize(normals.size())
	for k in points.size():
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		for j in per:
			var weight := w[k * per + j]
			if weight <= 0.0:
				continue
			var t := binds[b[k * per + j]]
			p += (t * points[k]) * weight
			if not normals.is_empty():
				q += (t.basis * normals[k]) * weight
		posed[k] = p
		if not normals.is_empty():
			posed_normals[k] = q.normalized()
	var out := arrays.duplicate()
	out[Mesh.ARRAY_VERTEX] = posed
	if not normals.is_empty():
		out[Mesh.ARRAY_NORMAL] = posed_normals
	return out


## The transform of a node of a model in the frame of the model.
static func _in_model(model: WorldModel, node: Node3D) -> Transform3D:
	if node.is_inside_tree():
		return model.global_transform.affine_inverse() * node.global_transform
	return model._global_of(node)


## Adds a surface to a group. Returns the top of the seat (_seat_top()) when
## "seat" is true, else -INF.
static func _add_surface(g: Dictionary, arrays: Array, at: Transform3D, material: StandardMaterial3D, painted: bool,
		seat: bool) -> float:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var vertices: PackedVector3Array = g.vertices
	var normals: PackedVector3Array = g.normals
	var colors: PackedColorArray = g.colors
	var indices: PackedInt32Array = g.indices
	var start := vertices.size()
	var normal_basis := at.basis.inverse().transposed()
	var n: Variant = arrays[Mesh.ARRAY_NORMAL]
	var c: Variant = arrays[Mesh.ARRAY_COLOR]
	var base := Color.WHITE if painted else material.albedo_color.srgb_to_linear()
	if not painted and material.albedo_texture != null:
		base *= WorldModel._map_mean(material.albedo_texture)
	for k in points.size():
		var p := at * points[k]
		vertices.append(p)
		if n != null:
			normals.append((normal_basis * (n as PackedVector3Array)[k]).normalized())
		var color := base
		if c != null and material.vertex_color_use_as_albedo:
			var v: Color = (c as PackedColorArray)[k]
			color *= v.srgb_to_linear() if material.vertex_color_is_srgb else v
		colors.append(Color(color.r, color.g, color.b, 1.0).linear_to_srgb())
	var index: Variant = arrays[Mesh.ARRAY_INDEX]
	if index == null:
		for k in points.size():
			indices.append(start + k)
	else:
		for k: int in index:
			indices.append(start + k)
	var top := _seat_top(vertices, indices.slice(indices.size() - (points.size() if index == null \
			else (index as PackedInt32Array).size()))) if seat else -INF
	g.vertices = vertices
	g.normals = normals
	g.colors = colors
	g.indices = indices
	g.metallic += material.metallic * points.size()
	g.roughness += material.roughness * points.size()
	g.count += points.size()
	return top


## The top of a seat: the highest point where a vertical line through
## SEAT_POINT meets a triangle. -INF when the line meets no triangle.
static func _seat_top(vertices: PackedVector3Array, triangles: PackedInt32Array) -> float:
	var from := Vector3(SEAT_POINT.x, 10.0, SEAT_POINT.y)
	var top := -INF
	for t in range(0, triangles.size() - 2, 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3.DOWN,
				vertices[triangles[t]], vertices[triangles[t + 1]], vertices[triangles[t + 2]])
		if hit != null:
			top = maxf(top, (hit as Vector3).y)
	return top


## The distance of the farthest point of a mesh from the axle of its joint.
static func _radius(points: PackedVector3Array, at: Transform3D, axis: Vector3) -> float:
	var r := 0.0
	for p in points:
		var q := at * p
		r = maxf(r, (q - axis * q.dot(axis)).length())
	return r


static func _group_mesh(g: Dictionary, paint: bool, person: bool) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = g.vertices
	if (g.normals as PackedVector3Array).size() == (g.vertices as PackedVector3Array).size():
		arrays[Mesh.ARRAY_NORMAL] = g.normals
	arrays[Mesh.ARRAY_COLOR] = g.colors
	arrays[Mesh.ARRAY_INDEX] = g.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material: StandardMaterial3D
	if paint:
		material = WorldRow.row_paint_material(g.material as StandardMaterial3D)
	else:
		material = StandardMaterial3D.new()
		material.resource_name = "traffic_rider" if person else "traffic_rest"
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.metallic = float(g.metallic) / maxf(float(g.count), 1.0)
		material.roughness = 0.9 if person else float(g.roughness) / maxf(float(g.count), 1.0)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	return mesh
