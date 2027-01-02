class_name TownScooters
extends Node3D
## The parked motorbikes at the shops, the cafés, and the hotels of the town
## (plan 0036, step 4, R12). ParkedRows has the rows that I placed by hand; this
## node makes the others from the lots of TownFronts, near the camera.
##
## Each lot has its motorbikes from its number: the same ones each time. They
## stand on the free ground between the front and the road (nothing on the
## asphalt), at the side of the curb, and leave a way to the door. On a wide
## place they stand side by side, nearly at right angles to the wall.
##
## Two forms: a card (the impostor of WorldRow, 2 triangles), and for the nearest
## ones the meshes that the traffic has too (TrafficView). All the
## motorbikes of a model are one MultiMesh for each form, so that a street costs at
## most CARDS + 2 * models draw calls.

## The ground floors (TownParts.GROUNDS) with motorbikes: [least, most, share of the lots].
const AT := {
	"shop": [1, 3, 0.6], "glass": [1, 3, 0.6], "cafe": [2, 7, 0.95], "eatery": [2, 7, 0.95], "lobby": [2, 6, 0.8],
	"workshop": [1, 4, 0.9], "shutter": [1, 1, 0.15], "gate": [1, 1, 0.2], "door": [1, 1, 0.2], "roller": [1, 1, 0.15],
	"porch": [1, 2, 0.3], "arcade": [1, 3, 0.5],
}
## The part of the lots that keeps its motorbikes when the shops are closed.
const NIGHT_SHARE := 0.25
## The end of the cards and of the meshes (m), and the most meshes, for each preset.
const RANGES := {"low": Vector3i(90, 16, 8), "medium": Vector3i(120, 30, 16), "high": Vector3i(140, 45, 28), "ultra": Vector3i(160, 60, 40)}
const MOVE_M := 2.0
const BUDGET_US := 800
## The free ground from the curb to a motorbike, and from it to the wall (m).
const CURB_M := 0.3
const WALL_M := 0.1
## Goods stand this far out of the wall of their lot (m).
const GOODS_M := 1.5
## With this free ground, the motorbikes stand side by side.
const WIDE_M := 3.2
const WIDE_ANGLES := Vector2(62.0, 78.0)
const WIDE_STEP := 0.82
## The most distance from the wall of a house far from the road (m).
const OUT_MOST := 3.0
## The way to the door (m).
const DOOR_M := 1.1
## No motorbike this near to a tree or a pole, or to a row of ParkedRows (m).
const TREE_M := 0.95
## Half the width of a motorbike (m).
const SIDE_M := 0.3
const ROW_M := 9.0
const STRIDE := 16
## The turn of the front wheel of each mesh (degrees).
const STEER := 25.0
## The level of the near meshes on each preset: on Low the light level of the traffic
## (tools/world/low_level.py, about 2 000 triangles), or else the mid level.
const LEVEL := {"low": "low"}
const FLAG_FENCE := 32
const FLAG_GOODS := 64

static var preset := "low"

## The number of cards and meshes of the last place(), and its time (µs).
var cards := 0
var meshes := 0
var last_us := 0
var slowest_us := 0

var _world: VungTau
var _fronts: TownFronts
var _models: Array[String] = []
var _cards: Dictionary = {}  # model -> MultiMeshInstance3D
var _near: Dictionary = {}  # model -> [MultiMeshInstance3D of the paint, of the rest], when the mid level is there
var _near_preset := ""
## Plan 0040, R2: the motorbikes with their finished low form of the last place(), for NearForms (its entries), and a number that
## changes with each place().
var finished_here: Array = []
var finished_stamp := 0
var _finished: Dictionary = {}  # model -> true, for the models with a finished low form
## Cell -> {"count": the chunks of the cell, "open", "items": {model -> PackedFloat32Array of STRIDE numbers each}}.
var _made: Dictionary = {}
var _rows := PackedVector2Array()
## The roads of the world, and the parts of the roads of each chunk (_roads_near()).
var data: GeoData
var _segments: Dictionary = {}
var _eye := Vector3(INF, 0.0, 0.0)
var _dirty := true
## On the web: a frame has at most one new kind of material (FirstDraw).
var one_kind := false
var _cards_drew := false


func setup(world: VungTau, fronts: TownFronts) -> void:
	_world = world
	_fronts = fronts
	one_kind = GameState.web_start()
	if world != null:
		data = world.data
	for model_id: String in Parked.MODELS:
		if WorldRow.impostor_values(model_id).is_empty():
			continue
		_models.append(model_id)
		var size := float(WorldRow.impostor_values(model_id).size)
		var quad := QuadMesh.new()
		quad.size = Vector2(size, size)
		quad.center_offset = Vector3(0.0, size / 2.0, 0.0)
		quad.material = WorldRow.impostor_material(model_id)
		_cards[model_id] = _node("Cards_" + model_id, quad, false)
	if world != null and world.parked != null:
		for row: Dictionary in world.parked.rows.values():
			for p: Vector3 in row.points:
				_rows.append(Vector2(p.x, p.z))


func _node(node_name: String, mesh: Mesh, shadow: bool) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.custom_aabb = AABB(Vector3(-20000, -200, -20000), Vector3(40000, 800, 40000))
	node.multimesh = multimesh
	node.visible = false
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _world == null or _world.starting:
		return
	var eye := camera.global_position
	last_us = 0
	if not _dirty and eye.distance_squared_to(_eye) < MOVE_M * MOVE_M and _near_preset == preset:
		return
	place(eye)


## The town changed (TownFronts: the hour of the shops).
func refresh() -> void:
	_dirty = true


## The near meshes of each model, when their files are there (on the web they
## come with a pack): the paint in one mesh, and the rest in one mesh.
func _make_near() -> void:
	var level: String = LEVEL.get(preset, "mid")
	if _near_preset != preset:
		for nodes: Array in _near.values():
			for node: Node in nodes:
				node.queue_free()
		_near.clear()
		_finished.clear()
		finished_here.clear()
		_near_preset = preset
	for model_id in _models:
		if FinishedModel.has(model_id):
			if not _near.has(model_id) and FinishedModel.low_is_there(model_id):
				var node := _node("Near_" + model_id, FinishedModel.low_mesh(model_id), false)
				node.multimesh.use_custom_data = true
				_near[model_id] = [node]
				_finished[model_id] = true
				_dirty = true
				return
			continue
		var some := TrafficView._with_file(model_id, [level] as Array[String])
		if _near.has(model_id) or some.is_empty():
			continue
		var model := WorldModel.make(model_id, WorldMaterials.DEFAULT_PAINT, "", {}, some)
		var nodes := []
		if model != null and model.level(some[0]) != null:
			model.set_pose({"stand": Parked.stand_angle(model_id), "fork": STEER})
			var groups: Dictionary = TrafficView._bake(model, some[0], [], false).groups
			for key: String in groups:
				nodes.append(_node("Near_%s_%s" % [model_id, key], groups[key], false))
		if model != null:
			model.free()
		_near[model_id] = nodes
		# One model in a frame: it takes some ms.
		_dirty = true
		return


## Plan 0037, R2: the places of the motorbikes near a point for their shade (SunShade): 12 numbers each.
func places_near(eye: Vector3, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var at := Vector2(eye.x, eye.z)
	for cell: Vector2i in _fronts.cells_near(at, radius):
		if not _made.has(cell):
			continue
		for data: PackedFloat32Array in (_made[cell].items as Dictionary).values():
			for i in range(0, data.size(), STRIDE):
				if at.distance_squared_to(Vector2(data[i + 3], data[i + 11])) < radius * radius:
					out.append_array(data.slice(i, i + 12))
	return out


## Puts the motorbikes near a point. With "all", it makes each cell at once (a picture, a test).
func place(eye: Vector3, all := false) -> void:
	var start := Time.get_ticks_usec()
	_eye = eye
	_dirty = false
	# On the web the cards draw first: the near meshes come in the frames after that.
	if all or not one_kind or _cards_drew:
		_make_near()
	else:
		_dirty = true
	var range_m: Vector3i = RANGES.get(preset, RANGES.low)
	var at := Vector2(eye.x, eye.z)
	var new := 0
	var far_lists := {}
	var near: Array = []  # [distance, model, cell items, index]
	for model_id in _models:
		far_lists[model_id] = TownFronts.Rows.new()
	for cell: Vector2i in _fronts.cells_near(at, float(range_m.x)):
		if not _is_made(cell):
			if not all and new > 0 and Time.get_ticks_usec() - start > BUDGET_US:
				_dirty = true
				continue
			_made[cell] = _make_cell(cell)
			new += 1
		var items: Dictionary = _made[cell].items
		if items.is_empty():
			continue
		var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * TownWalls.CELL
		if middle.distance_to(at) > range_m.y + TownWalls.CELL:
			for model_id: String in items:
				(far_lists[model_id] as TownFronts.Rows).add(items[model_id])
			continue
		for model_id: String in items:
			var data: PackedFloat32Array = items[model_id]
			for i in range(0, data.size(), STRIDE):
				near.append([at.distance_to(Vector2(data[i + 3], data[i + 11])), model_id, data, i])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var near_lists := {}
	meshes = 0
	finished_here.clear()
	finished_stamp += 1
	for entry: Array in near:
		var model_id: String = entry[1]
		var row := (entry[2] as PackedFloat32Array).slice(entry[3], entry[3] + STRIDE)
		if meshes < range_m.z and float(entry[0]) < range_m.y and not (_near.get(model_id, []) as Array).is_empty():
			if not near_lists.has(model_id):
				near_lists[model_id] = TownFronts.Rows.new()
			if _finished.has(model_id):
				row = _finished_row(model_id, row)
			(near_lists[model_id] as TownFronts.Rows).add(row)
			meshes += 1
		else:
			(far_lists[model_id] as TownFronts.Rows).add(row)
	cards = 0
	for model_id in _models:
		cards += _show_new(_cards[model_id], (far_lists[model_id] as TownFronts.Rows).data, all)
		for node: MultiMeshInstance3D in _near.get(model_id, []):
			_show_new(node, (near_lists[model_id] as TownFronts.Rows).data if near_lists.has(model_id) else PackedFloat32Array(), all)
	# A ride of some hours does not keep each cell of the town.
	if _made.size() > 1500:
		_made.clear()
	last_us = Time.get_ticks_usec() - start
	slowest_us = maxi(slowest_us, last_us)


## Plan 0040, R2: the 20 numbers of a motorbike with a finished surface: its front wheel and its stand are in its color, and its
## paint is in its custom data. The motorbike goes in finished_here too.
func _finished_row(model_id: String, row: PackedFloat32Array) -> PackedFloat32Array:
	var at := Transform3D(Vector3(row[0], row[4], row[8]), Vector3(row[1], row[5], row[9]), Vector3(row[2], row[6], row[10]), Vector3(row[3], row[7], row[11]))
	var color := FinishedModel.copy_color(STEER, Parked.stand_angle(model_id))
	var number := finished_here.filter(func(one: Array) -> bool: return one[1] == model_id).size()
	finished_here.append([at.origin, model_id, at, color, Color(row[12], row[13], row[14], 0.0), self, number])
	return row.slice(0, 12) + PackedFloat32Array([color.r, color.g, color.b, color.a, row[12], row[13], row[14], 0.0])


## Hides the low form of an entry of finished_here while NearForms shows its near form.
func hide_finished(entry: Array, hidden: bool) -> void:
	var node: MultiMeshInstance3D = _near[entry[1]][0]
	var at: Transform3D = entry[2]
	node.multimesh.set_instance_transform(entry[6], Transform3D(Basis.from_scale(Vector3.ZERO), at.origin) if hidden else at)


## D-0035-19, as TrafficView.draw_new(): the browser compiles a shader at its first use. With the
## cards and the two materials of the near meshes in one frame, the first frame after "can move"
## took 2 s on Nguyễn An Ninh. The motorbikes of the next kind come in the next frame.
func _show_new(node: MultiMeshInstance3D, rows: PackedFloat32Array, all: bool) -> int:
	if one_kind and not all and not rows.is_empty():
		if not FirstDraw.may_draw(FirstDraw.kind_of(node.multimesh.mesh)):
			_dirty = true
			node.visible = false
			return 0
		_cards_drew = true
	return _show(node, rows)


static func _show(node: MultiMeshInstance3D, data: PackedFloat32Array) -> int:
	var stride := STRIDE + (4 if node.multimesh.use_custom_data else 0)
	var count := data.size() / stride
	node.visible = count > 0
	if count == 0:
		return 0
	var multimesh := node.multimesh
	if multimesh.instance_count < count:
		multimesh.instance_count = nearest_po2(maxi(count, 8))
	data.resize(multimesh.instance_count * stride)
	multimesh.buffer = data
	multimesh.visible_instance_count = count
	return count


func _is_made(cell: Vector2i) -> bool:
	return _made.has(cell) and int(_made[cell].count) == _fronts.chunks_of(cell) and bool(_made[cell].open) == _fronts.is_open()


func _make_cell(cell: Vector2i) -> Dictionary:
	var lists := {}
	for item: Dictionary in items_of(cell):
		var model_id: String = item.model
		if not lists.has(model_id):
			lists[model_id] = TownFronts.Rows.new()
		var t: Transform3D = item.at
		var c: Color = item.paint
		(lists[model_id] as TownFronts.Rows).add(PackedFloat32Array([
				t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x,
				t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
				t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z,
				c.r, c.g, c.b, 1.0]))
	var items := {}
	for model_id: String in lists:
		items[model_id] = (lists[model_id] as TownFronts.Rows).data
	return {"count": _fronts.chunks_of(cell), "open": _fronts.is_open(), "items": items}


## The motorbikes of a cell as circles on the ground, three for each one: [[the middle, the radius], ...]
## (a person who walks goes around them).
func circles_of(cell: Vector2i) -> Array:
	if not _is_made(cell):
		_made[cell] = _make_cell(cell)
	var out: Array = []
	for data_of: PackedFloat32Array in (_made[cell].items as Dictionary).values():
		for i in range(0, data_of.size(), STRIDE):
			var middle := Vector2(data_of[i + 3], data_of[i + 11])
			var ahead := Vector2(data_of[i + 2], data_of[i + 10]) * 0.6
			for k: float in [-1.0, 0.0, 1.0]:
				out.append([middle + ahead * k, 0.38])
	return out


## The motorbikes of the lots of a cell: [{"model", "at", "paint", "lot"}].
func items_of(cell: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * TownWalls.CELL
	var things := PackedVector2Array()
	var roads: Array = []
	var looked := false
	for lot: Dictionary in _fronts.lots_of(cell):
		var rule: Array = AT.get(TownParts.GROUNDS[lot.ground], [])
		if rule.is_empty() or int(lot.flags) & FLAG_FENCE:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("motorbikes %d" % int(lot.lot))
		if rng.randf() >= float(rule[2]) or (not _fronts.is_open() and rng.randf() >= NIGHT_SHARE):
			continue
		if not looked:
			looked = true
			things = _things_near(middle)
			roads = _roads_near(middle)
			if _world != null and _world.showcase != null and _world.showcase.contains(middle.x, middle.y):
				return out
		out.append_array(_items_of_lot(lot, rng, rng.randi_range(int(rule[0]), int(rule[1])), things, roads))
	return out


## The motorbikes of one lot, in a row along its front.
func _items_of_lot(lot: Dictionary, rng: RandomNumberGenerator, count: int, things: PackedVector2Array,
		roads: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var free: float = lot.free
	var wall_m := GOODS_M if int(lot.flags) & FLAG_GOODS and _fronts.is_open() else WALL_M
	var wide := free - wall_m >= WIDE_M - WALL_M and count > 1
	var angles := WIDE_ANGLES if wide else Vector2(Parked.MIN_ANGLE, Parked.MAX_ANGLE)
	var width: float = lot.width
	var room := width - DOOR_M
	var along: Vector2 = lot.along
	var normal: Vector2 = lot.normal
	var middle: Vector2 = lot.middle
	for p in _rows:
		if p.distance_to(middle) < ROW_M:
			return out
	# In a row, all the motorbikes have nearly the same angle.
	var angle := Parked.pick_angle(rng, angles)
	var step := WIDE_STEP if wide else 1.86 * cos(deg_to_rad(angle)) + 0.45
	count = mini(count, floori(room / step))
	var left := rng.randf_range(0.0, maxf(room - count * step, 0.0)) - width / 2.0
	if rng.randf() < 0.5:
		left += DOOR_M
	for i in count:
		var its := angle + rng.randf_range(-3.0, 3.0)
		var depth := Parked.depth(its)
		var from := minf(free - depth - CURB_M, OUT_MOST) - rng.randf_range(0.0, 0.12)
		if from < wall_m:
			continue
		var foot := middle + along * (left + (i + 0.5) * step) + normal * from
		var at := foot + normal * (depth / 2.0 + 0.05)
		var blocked := false
		for p in things:
			if p.distance_to(at) < TREE_M:
				blocked = true
				break
		for road: Array in roads:
			if blocked or Geometry2D.get_closest_point_to_segment(at, road[0], road[1]).distance_to(at) < road[2]:
				blocked = true
				break
		if blocked:
			continue
		var ground := (_world.ground_height(at.x, at.y) if _world != null else 0.0) + RoadBuilder.walk_lift(at, roads)
		var model_id := Parked.pick_model(rng)
		if not _models.has(model_id):
			continue
		var xform := Parked.transform(Vector3(foot.x, ground, foot.y), Vector3(along.x, 0.0, along.y), Vector3(normal.x, 0.0, normal.y), its)
		out.append({"model": model_id, "at": xform, "paint": Parked.pick_color(rng, model_id), "lot": int(lot.lot)})
	return out


## The parts of the roads and of the hẻm near a cell (RoadBuilder.carriageway_parts()), with
## half a motorbike at each side.
func _roads_near(middle: Vector2) -> Array:
	var out: Array = []
	if data == null:
		return out
	var radius := TownWalls.CELL * 0.75 + 8.0
	var chunk := data.chunk_of(middle.x, middle.y)
	if not _segments.has(chunk):
		if _segments.size() > 40:
			_segments.clear()
		_segments[chunk] = RoadBuilder.carriageway_parts(data, chunk, SIDE_M)
	for road: Array in _segments[chunk]:
		if Geometry2D.get_closest_point_to_segment(middle, road[0], road[1]).distance_to(middle) < radius + float(road[2]):
			out.append(road)
	return out


## The trees and the poles near a cell.
func _things_near(middle: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if _world == null:
		return out
	var radius := TownWalls.CELL * 0.75 + 8.0
	for entry: Array in _world.trees.all_trees_near(Vector3(middle.x, 0.0, middle.y), radius):
		out.append(Vector2(entry[0].x, entry[0].z))
	if _world.street_poles != null:
		out.append_array(_world.street_poles.poles_near(middle, radius))
	return out
