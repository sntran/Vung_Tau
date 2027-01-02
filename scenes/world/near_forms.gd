class_name NearForms
extends Node3D
## The near forms of the finished models (plan 0040, R2): in each frame the nearest vehicles that have one show it, and the
## others show their low form. TrafficView, TownScooters, and WorldRow give the vehicles near the eye, and they hide the low
## form of a vehicle while its near form shows. The riders, the drivers, and the goods stay as they are.
##
## A vehicle is an entry: [its key, its id, its place in the world, its color and its custom data (FinishedModel), the node that
## has its low form, and the numbers of that node]. That node has hide_finished() and the number finished_stamp: with a new
## number, its low forms show again.
##
## On Low at most 3 near forms show, at most 12 m from the eye (plan 0040, section 6). The pictures of a model load when the
## first vehicle of its kind comes near, one file in each frame.

const MOST := {"low": 3, "medium": 8, "high": 14, "ultra": 20}
## A vehicle gets its near form at ENTER of this distance from the eye (m), and it loses it at this distance, so that a
## vehicle at the limit does not change in each frame.
const REACH := {"low": 12.0, "medium": 20.0, "high": 30.0, "ultra": 40.0}
const ENTER := 0.92
## A vehicle that shows its near form keeps it before another one that is this much nearer (the part of the distance).
const STAYS := 0.88
## The files load when a vehicle is this much farther away than the reach.
const LOAD_FROM := 1.7
## The list of the parked vehicles round the eye changes after this way of the eye (m) or this time (s).
const LOOK_AGAIN_M := 1.5
const LOOK_AGAIN_S := 0.5
## The presets on which the near forms cast a shade. On the others the simple shapes of SunShade do it.
const SHADOW_PRESETS: Array[String] = TrafficView.SHADOW_PRESETS

## The nodes with a list "finished_here": the traffic and the scooters of the houses.
var sources: Array[Node] = []
## False: no near form shows (a play test compares the forms).
var on := true
## The eye, or null for the camera of the game (a test).
var eye: Variant = null

## The near forms of the last frame: {"key", "id", "at", "distance", "of": the node with its low form}.
var shown: Array[Dictionary] = []

var _nodes: Dictionary = {}  # id -> MultiMeshInstance3D
var _parked: Array = []  # the entries of the rows near the eye
var _looked_at := Vector3.INF
var _looked := 0.0
var _hidden: Dictionary = {}  # the key of a vehicle with its near form -> [its entry, the number of its node then]
var _first: MultiMeshInstance3D  # the first draw of the shader (_draw_first())
var _drew := false


func _init() -> void:
	name = "NearForms"
	# After the traffic put its vehicles.
	process_priority = 100


func _process(delta: float) -> void:
	_looked += delta
	var from: Variant = eye
	if from == null:
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			return
		from = camera.global_position
	show_near(from)


## Puts the near forms round an eye.
func show_near(from: Vector3) -> void:
	var preset := WorldModel.preset
	var reach: float = REACH.get(preset, REACH.low)
	var most: int = MOST.get(preset, MOST.low) if on else 0
	if _looked > LOOK_AGAIN_S or _looked_at.distance_to(from) > LOOK_AGAIN_M:
		_look(from, reach * LOAD_FROM + LOOK_AGAIN_M)
	_draw_first(from)
	var some: Array = []  # [the distance for the order, the distance, the entry]
	var asked: Dictionary = {}
	for source in sources:
		if is_instance_valid(source) and (source as Node3D).is_visible_in_tree():
			_add(some, asked, from, reach, source.get("finished_here"))
	_add(some, asked, from, reach, _parked)
	for id: String in asked:
		if not FinishedModel.near_step(id):
			break
	some.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if some.size() > most:
		some.resize(most)
	shown.clear()
	var counts: Dictionary = {}
	var before := _hidden
	_hidden = {}
	for one: Array in some:
		var entry: Array = one[2]
		var node := node_of(entry[1])
		var n: int = counts.get(entry[1], 0)
		counts[entry[1]] = n + 1
		var rid := node.multimesh.get_rid()
		RenderingServer.multimesh_instance_set_transform(rid, n, entry[2])
		RenderingServer.multimesh_instance_set_color(rid, n, entry[3])
		RenderingServer.multimesh_instance_set_custom_data(rid, n, entry[4])
		var source: Node = entry[5]
		var stamp: int = source.get("finished_stamp")
		if not before.has(entry[0]) or before[entry[0]][1] != stamp:
			source.call("hide_finished", entry, true)
		_hidden[entry[0]] = [entry, stamp]
		shown.append({"key": entry[0], "id": entry[1], "at": entry[2], "distance": one[1], "of": source})
	for key: Variant in before:
		var source: Variant = before[key][0][5]
		if not _hidden.has(key) and is_instance_valid(source) and source.get("finished_stamp") == before[key][1]:
			source.call("hide_finished", before[key][0], false)
	for id: String in _nodes:
		_show(_nodes[id], counts.get(id, 0), from, reach, preset)


func _show(node: MultiMeshInstance3D, count: int, from: Vector3, reach: float, preset: String) -> void:
	if node.multimesh.visible_instance_count != count:
		node.multimesh.visible_instance_count = count
	node.visible = count > 0
	if count > 0:
		node.custom_aabb = AABB(from - Vector3.ONE * (reach + 4.0), Vector3.ONE * 2.0 * (reach + 4.0))
		var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if SHADOW_PRESETS.has(preset) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node.cast_shadow != cast:
			node.cast_shadow = cast


## The triangles and the draw calls of the near forms of the last frame, with no shade.
func cost() -> Dictionary:
	var triangles := 0
	var ids: Dictionary = {}
	for one in shown:
		triangles += FinishedModel.triangles_of(one.id, "near")
		ids[one.id] = true
	return {"triangles": triangles, "draw_calls": ids.size()}


func _add(some: Array, asked: Dictionary, from: Vector3, reach: float, entries: Array) -> void:
	for entry: Array in entries:
		var d := from.distance_to((entry[2] as Transform3D).origin)
		if d > reach * LOAD_FROM:
			continue
		asked[entry[1]] = true
		var stays := _hidden.has(entry[0])
		if d > reach * (1.0 if stays else ENTER) or FinishedModel.near_mesh(entry[1]) == null:
			continue
		some.append([d * (STAYS if stays else 1.0), d, entry])


## The parked vehicles of the rows round the eye.
func _look(from: Vector3, reach: float) -> void:
	_looked = 0.0
	_looked_at = from
	_parked.clear()
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(WorldRow.GROUP):
		var row := node as WorldRow
		if row != null and not row.finished.is_empty() and row.is_visible_in_tree():
			_parked.append_array(row.finished_near(from, reach))


## The browser makes a shader at its first draw, and that takes 0.1 s to 0.3 s (FirstDraw): a copy that is too small to see draws
## it in its own frame after the start, and not the first vehicle that comes near.
func _draw_first(from: Vector3) -> void:
	if _first != null:
		_first.queue_free()
		_first = null
	if _drew:
		return
	for id: String in FinishedModel.ids():
		if FinishedModel.near_is_there(id) and FinishedModel.low_is_there(id):
			var mesh := FinishedModel.first_mesh(id)
			if not FirstDraw.may_draw(FirstDraw.kind_of(mesh)):
				return
			_first = MultiMeshInstance3D.new()
			_first.multimesh = FinishedModel.multimesh(mesh, 1)
			_first.multimesh.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), from))
			_first.custom_aabb = AABB(from - Vector3.ONE, Vector3.ONE * 2.0)
			_first.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_first)
			_drew = true
			return


## The node with the near forms of a model.
func node_of(id: String) -> MultiMeshInstance3D:
	if not _nodes.has(id):
		var node := MultiMeshInstance3D.new()
		node.name = id
		node.multimesh = FinishedModel.multimesh(FinishedModel.near_mesh(id), MOST.ultra)
		# The copy of the instances on the processor: made now, not while I ride.
		RenderingServer.multimesh_instance_set_transform(node.multimesh.get_rid(), 0, Transform3D())
		node.multimesh.visible_instance_count = 0
		add_child(node)
		_nodes[id] = node
	return _nodes[id]
