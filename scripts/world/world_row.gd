class_name WorldRow
extends Node3D
## A row of models of World in MultiMeshes (plan 0023, D5, R8): the parked
## scooters on a sidewalk, the boats far out, a crowd far away.
##
## add() puts a model with its transform, its paint, and its pose. build()
## groups the models in cells of CELL meters. Each cell has a MultiMesh for
## each mesh of the near level and of the mid level, and one MultiMesh of
## cards for the impostor (tools/world/impostors.py). A model with no
## impostor (a piece of a wall) has its far level in place of the cards. The
## visibility ranges of the cells come from the quality preset
## (WorldModel.ranges): the near level to ranges.x, the mid level to
## ranges.y, then the impostor (or the far level) to ranges.z.

const CELL := 6.0
## Report 0009, D-0009-30: a joint of the merged mid level (merge_mid) that the
## copies of a cell do not share snaps to this step (degrees).
const MID_POSE_STEP := 25.0
## The angles of ImporterMesh.generate_lods() for simpler() (degrees).
const SIMPLER_MERGE_DEG := 25.0
const SIMPLER_SPLIT_DEG := 60.0
const IMPOSTORS := "res://assets/world/impostors.json"
const SHADER := "res://shaders/world_impostor.gdshader"
const ROW_LEVELS: Array[String] = ["near", "mid"]
const GROUP := &"world_rows"

static var _impostors: Dictionary = {}
static var _impostor_materials: Dictionary = {}
static var _meshes: Dictionary = {}  # model/level/node -> Mesh with the materials of the game
static var _templates: Dictionary = {}  # model -> WorldModel, not in a tree

## The size of a cell (m): larger cells give fewer draw calls (a row of the
## pieces of a wall).
var cell_size := CELL
## The set of materials of the models of the row ("house": the houses of plan
## 0009, R7a).
var material_set := ""
## The ranges of the levels for each preset (preset name -> Vector3), over
## WorldModel.ranges. A near range of 0 hides the near level (the pieces of a
## wall on Low, as the buildings of plan 0026, D6).
var custom_ranges: Dictionary = {}
## Plan 0031, D14: false when the cells cast no shadow (also a cell made again).
var shadow := true
## Report 0009, D-0009-30: true when the mid level of each model of a cell is
## one mesh for each pose (merged_mid()): the parts of the model in a few
## surfaces, not a MultiMesh for each part with a surface for each material. A
## row of the motorbikes of plan 0009 (R13) had 36 draw calls for each model
## in a cell at the mid level.
var merge_mid := false
## Report 0035, D-0035-05: with merge_mid, the part of the triangles of the
## merged mid level that stays on Low (simpler()); 0 keeps the mid level as it is.
## Plan 0037, R1 (PT-85, 2026-12-26): then, on Low, the near level is the merged mid level as it is ("close"). The near level of
## a motorbike of World now has 44 000 to 48 000 triangles, and two of them at the curb of Ba Cu made a frame of 300 000 with no shade.
var low_mid_share := 0.0
## For merge_mid: model -> joint -> true when each copy of the model in the
## row has the same value of the joint (build()).
var _shared_joints: Dictionary = {}
var _items: Array[Dictionary] = []
## Plan 0040, R2: the vehicles of the row with a finished surface (FinishedModel). Each of them has its low form to ranges.y, and
## NearForms shows the near form of the nearest ones.
var finished: Array[Dictionary] = []
## The entries stay the same (TrafficView has a new number in each frame).
var finished_stamp := 0
## The cells: {"near": [MultiMeshInstance3D], "near_high": [...], "close": [...], "mid": [...], "mid_whole": [...], "impostor": [...]}.
## "near_high": the near level of a model that has a "close" one on Low (low_mid_share).
var cells: Array[Dictionary] = []


## Puts a model in the row. "at" is in the frame of the row.
func add(model_id: String, at: Transform3D, paint := WorldMaterials.DEFAULT_PAINT, pose := {}) -> void:
	_items.append({"id": model_id, "at": at, "paint": paint, "pose": pose, "index": _items.size(), "slots": []})


## Plan 0018, R4: the models of the row with this id, each {"index", "at"
## (in the world), "paint", "pose", "hidden"}.
func items_of(model_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in _items:
		if item.id == model_id:
			out.append({"index": item.index, "at": global_transform * (item.at as Transform3D),
					"paint": item.paint, "pose": item.pose, "hidden": item.get("hidden", false)})
	return out


## Plan 0018, R4: hides a model of the row (a scooter that the player rides)
## or shows it again. Each MultiMesh of its cell gives it a transform of size 0.
func set_hidden(index: int, hidden: bool) -> void:
	if index < 0 or index >= _items.size():
		return
	var item: Dictionary = _items[index]
	item.hidden = hidden
	_show_slots(item, hidden)
	if not hidden and item.get("near", false):
		set_near(index, true)


func is_hidden(index: int) -> bool:
	return _items[index].get("hidden", false)


## Plan 0040, R2: the vehicles of the row with a finished surface near a point of the world, as entries of NearForms.
func finished_near(point: Vector3, reach: float) -> Array:
	var out: Array = []
	for item in finished:
		var at: Transform3D = global_transform * (item.at as Transform3D)
		if not item.get("hidden", false) and at.origin.distance_squared_to(point) < reach * reach:
			out.append([at.origin, item.id, at, finished_color(item), Color(item.paint.r, item.paint.g, item.paint.b, 0.0), self, int(item.index)])
	return out


## Hides the low form of an entry while NearForms shows its near form.
func hide_finished(entry: Array, hidden: bool) -> void:
	set_near(entry[6], hidden)


func set_near(index: int, near: bool) -> void:
	var item: Dictionary = _items[index]
	item.near = near
	if item.get("hidden", false):
		return
	for slot: Array in item.slots:
		var multimesh: MultiMesh = slot[0]
		if multimesh.use_custom_data:
			var t: Transform3D = slot[2]
			RenderingServer.multimesh_instance_set_transform(multimesh.get_rid(), slot[1], Transform3D(Basis.from_scale(Vector3.ZERO), t.origin) if near else t)


func _show_slots(item: Dictionary, hidden: bool) -> void:
	for slot: Array in item.slots:
		var multimesh: MultiMesh = slot[0]
		var t: Transform3D = slot[2]
		if hidden:
			t = Transform3D(Basis().scaled(Vector3.ZERO), t.origin)
		# The buffer, as _multimesh_node(): the headless renderer does not keep
		# set_instance_transform() (AGENTS.md, section 5).
		var buffer := multimesh.buffer
		var at := (20 if multimesh.use_custom_data else 16) * int(slot[1])
		for row in 3:
			buffer[at + 4 * row] = t.basis.x[row]
			buffer[at + 4 * row + 1] = t.basis.y[row]
			buffer[at + 4 * row + 2] = t.basis.z[row]
			buffer[at + 4 * row + 3] = t.origin[row]
		multimesh.buffer = buffer


## The number of models in the row.
func count() -> int:
	return _items.size()


## Makes the MultiMeshes of the cells. Call it one time, after add().
func build() -> void:
	_shared_joints = shared_joints(_items)
	var by_cell := {}
	for item in _items:
		var origin: Vector3 = item.at.origin
		var key := Vector2i(floori(origin.x / cell_size), floori(origin.z / cell_size))
		if not by_cell.has(key):
			by_cell[key] = []
		by_cell[key].append(item)
	for key: Vector2i in by_cell:
		cells.append(_build_cell(key, by_cell[key]))
	_free_templates()
	add_to_group(GROUP)
	apply_ranges()


## The templates are nodes outside the tree: free them, or they stay at the quit.
static func _free_templates() -> void:
	for model_id: String in _templates:
		if is_instance_valid(_templates[model_id]):
			(_templates[model_id] as Node).free()
	_templates.clear()


## Plan 0031, D14: true when a model of a cell has more levels now than when
## the cell was made (a pack of the web build came).
func cell_needs_upgrade(index: int) -> bool:
	var built: Dictionary = cells[index].built
	for model_id: String in built:
		if WorldModel.levels_of(model_id).size() > int(built[model_id]):
			return true
	return false


func needs_upgrade() -> bool:
	for index in cells.size():
		if cell_needs_upgrade(index):
			return true
	return false


## Plan 0031, D14: makes a cell again with the levels that came, and then frees
## the old cell (no frame with no cell). The hidden models stay hidden.
func upgrade_cell(index: int) -> bool:
	if index < 0 or index >= cells.size() or not cell_needs_upgrade(index):
		return true
	var old: Dictionary = cells[index]
	# Plan 0031, D18: the files of the models load first, one model in a call
	# (in other threads; on the web, with no threads, in the call), and the cell
	# changes when they are there: the templates of the cell then make no load
	# on the main thread (846 ms for one cell in the measure of the web build).
	for item: Dictionary in old.items:
		if WorldModel.request(str(item.id)) > 0:
			return false
	for item: Dictionary in old.items:
		if not WorldModel.is_loaded(str(item.id)):
			return false
	for item: Dictionary in old.items:
		item.slots = []
	var entry := _build_cell(old.key, old.items)
	_free_templates()
	cells[index] = entry
	for item: Dictionary in old.items:
		if item.get("hidden", false):
			set_hidden(int(item.index), true)
		elif item.get("near", false):
			set_near(int(item.index), true)
	(old.node as Node).queue_free()
	_apply_cell_ranges(entry, custom_ranges.get(WorldModel.preset, WorldModel.ranges))
	_apply_mid_meshes(entry)
	return true


## Makes the next cell that waits for its better levels (a unit test).
func upgrade_next() -> bool:
	for index in cells.size():
		if cell_needs_upgrade(index):
			return upgrade_cell(index)
	return true


func _build_cell(key: Vector2i, items: Array) -> Dictionary:
	var cell := Node3D.new()
	cell.name = "cell_%d_%d" % [key.x, key.y]
	var center := Vector3.ZERO
	for item: Dictionary in items:
		center += item.at.origin
	center /= float(items.size())
	cell.position = center
	add_child(cell)
	# "mid_whole": the mid level of a model with no near file (plan 0031, D4:
	# the web pack has no near level of a building), from 0 m.
	# "far_whole" (D14): the far level of a model whose mid and near levels are
	# in a pack that is not there yet, from 0 m (no hole), with no card.
	# "merged": [node, mesh, share on Low] of each merged mesh of the mid level (merge_mid).
	var entry := {"finished": [], "near": [], "near_high": [], "close": [], "mid": [], "mid_whole": [], "far_whole": [], "impostor": [], "merged": [], "node": cell,
			"key": key, "items": items, "built": {}}
	var far_only := {}
	# For each level and each mesh node: the transform of each model.
	var batches := {}  # "level/model/node" -> {"mesh", "transforms", "colors"}
	for id: String in _finished_ids(items):
		_add_finished(entry, cell, id, items.filter(func(one: Dictionary) -> bool: return one.id == id), center)
	for item: Dictionary in items:
		if merge_mid and FinishedModel.low_is_there(item.id):
			continue
		var template := _template(item.id, material_set)
		if template == null:
			continue
		entry.built[item.id] = WorldModel.levels_of(item.id).size()
		if template.level("near") == null and template.level("mid") == null:
			far_only[item.id] = true
		template.set_pose(_rest_pose(template))
		template.set_pose(item.pose)
		var local_at := Transform3D(item.at.basis, item.at.origin - center)
		var levels := ROW_LEVELS.duplicate()
		var has_close := false
		if merge_mid and template.level("near") != null and template.level("mid") != null:
			levels.erase("mid")
			has_close = low_mid_share > 0.0
			var pose := _mid_pose(item, _shared_joints)
			var pose_key := "%s/%s/%s" % [item.id, material_set, JSON.stringify(pose)]
			for kind: String in ["paint", "rest"]:
				var mesh: Mesh = merged_mid(item.id, material_set, pose)[0 if kind == "paint" else 1]
				if mesh == null:
					continue
				var batch_key := "mid/merged/%s/%s" % [kind, pose_key]
				if not batches.has(batch_key):
					batches[batch_key] = {"level": "mid", "mesh": mesh, "transforms": [], "colors": [], "items": [], "whole": false,
							"merged": true, "id": item.id}
				batches[batch_key].transforms.append(local_at)
				batches[batch_key].colors.append(item.paint if kind == "paint" else Color.WHITE)
				batches[batch_key].items.append(item)
		if impostor_values(item.id).is_empty() or far_only.has(item.id):
			levels.append("far")
		for level: String in levels:
			var level_node := template.level(level)
			if level_node == null:
				continue
			for node in level_node.find_children("*", "MeshInstance3D", true, false):
				var m := node as MeshInstance3D
				# A collision box of a house shows nothing (WorldModel).
				if not m.visible:
					continue
				var batch_key := "%s/%s/%s/%s" % [level, item.id, material_set, template.level(level).get_path_to(m)]
				if not batches.has(batch_key):
					batches[batch_key] = {"level": level, "mesh": _row_mesh(batch_key, m, material_set),
							"transforms": [], "colors": [], "items": [],
							"whole": (level == "mid" and template.level("near") == null) or (level == "far" and far_only.has(item.id)),
							"high": level == "near" and has_close}
				batches[batch_key].transforms.append(local_at * template._global_of(m))
				batches[batch_key].colors.append(item.paint)
				batches[batch_key].items.append(item)
	for batch_key: String in batches:
		var batch: Dictionary = batches[batch_key]
		var node := _multimesh_node(batch.mesh, batch.transforms, batch.colors)
		node.name = batch_key.replace("/", "_")
		if not shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cell.add_child(node)
		for i in batch.items.size():
			(batch.items[i].slots as Array).append([node.multimesh, i, batch.transforms[i]])
		# The far level of a model with no impostor takes the range of the cards.
		var part: String = batch.level
		if batch.level == "far":
			part = "far_whole" if batch.whole else "impostor"
		elif batch.whole:
			part = "mid_whole"
		elif batch.get("high", false):
			part = "near_high"
		entry[part].append(node)
		if batch.get("merged", false):
			entry.merged.append([node, batch.mesh, low_mid_share])
			if low_mid_share > 0.0:
				var close := _multimesh_node(batch.mesh, batch.transforms, batch.colors)
				close.name = node.name + "_close"
				close.cast_shadow = node.cast_shadow
				cell.add_child(close)
				for i in batch.items.size():
					(batch.items[i].slots as Array).append([close.multimesh, i, batch.transforms[i]])
				entry.close.append(close)
	# The impostor: one card for each model.
	var by_model := {}
	for item: Dictionary in items:
		if not by_model.has(item.id):
			by_model[item.id] = []
		by_model[item.id].append(item)
	for model_id: String in by_model:
		var values := impostor_values(model_id)
		if values.is_empty() or far_only.has(model_id):
			continue
		var size := float(values.size)
		var quad := QuadMesh.new()
		quad.size = Vector2(size, size)
		quad.center_offset = Vector3(0.0, size / 2.0, 0.0)
		quad.material = impostor_material(model_id)
		var transforms := []
		var colors := []
		for item: Dictionary in by_model[model_id]:
			transforms.append(Transform3D(item.at.basis, item.at.origin - center))
			colors.append(item.paint)
		var card := _multimesh_node(quad, transforms, colors)
		for i in by_model[model_id].size():
			(by_model[model_id][i].slots as Array).append([card.multimesh, i, transforms[i]])
		card.name = "impostor_" + model_id
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cell.add_child(card)
		entry.impostor.append(card)
	return entry


static func _rest_pose(template: WorldModel) -> Dictionary:
	var pose := {}
	for joint_name: String in template.joints:
		pose[joint_name] = 0.0
	return pose


## Report 0009, D-0009-30: for each model of the items, the joints that each
## copy of the model has at the same value (the stand of a motorbike): model ->
## joint -> true or false.
static func shared_joints(items: Array) -> Dictionary:
	var first := {}  # model -> joint -> the first value
	var shared := {}
	for item: Dictionary in items:
		if not first.has(item.id):
			first[item.id] = {}
			shared[item.id] = {}
		for joint: String in item.pose:
			var value := float(item.pose[joint])
			if not first[item.id].has(joint):
				first[item.id][joint] = value
				shared[item.id][joint] = true
			elif not is_equal_approx(float(first[item.id][joint]), value):
				shared[item.id][joint] = false
	return shared


## Report 0009, D-0009-30: the pose of the merged mid level of an item: a
## joint that each copy of the model in the row has at the same value keeps it
## (the stand of a motorbike), and the other joints snap to MID_POSE_STEP (the
## turn of the front wheel), also for a copy alone in its cell, so that the
## cells share a few merged meshes.
static func _mid_pose(item: Dictionary, shared: Dictionary) -> Dictionary:
	var pose := {}
	var of_model: Dictionary = shared.get(item.id, {})
	for joint: String in item.pose:
		var value := float(item.pose[joint])
		pose[joint] = value if bool(of_model.get(joint, false)) else snappedf(value, MID_POSE_STEP)
	return pose


## Report 0009, D-0009-30: the mid level of a model in a pose as two meshes in
## the space of the model, [the paint, the rest] (null when a mesh has no
## surface). The paint mesh has the painted surfaces of all the parts in one
## surface (the paint of each copy is its instance color). The rest mesh has
## the other opaque surfaces in one surface for each kind (metal or not), with
## the color of each surface at its points, as the far level of a person
## (WorldModel._merged_mesh()), the surfaces with alpha blending in one surface
## (the glass and the lights, with the alpha at the points), and each other
## transparent surface as it is.
func _finished_ids(items: Array) -> Array[String]:
	var out: Array[String] = []
	for item: Dictionary in items:
		if merge_mid and not out.has(item.id) and FinishedModel.low_is_there(item.id):
			out.append(item.id)
	return out


## Plan 0040, R2: the low form of the vehicles of a finished model in a cell: one MultiMesh, with the front wheel and the stand of
## each vehicle in its color and with its paint in its custom data.
func _add_finished(entry: Dictionary, cell: Node3D, id: String, items: Array, center: Vector3) -> void:
	var node := MultiMeshInstance3D.new()
	node.name = "finished_" + id
	node.multimesh = FinishedModel.multimesh(FinishedModel.low_mesh(id), items.size())
	# The copy of the instances on the processor: with it, set_near() does not read them back from the graphics card.
	RenderingServer.multimesh_instance_set_transform(node.multimesh.get_rid(), 0, Transform3D())
	var buffer := PackedFloat32Array()
	for i in items.size():
		var item: Dictionary = items[i]
		var t := Transform3D(item.at.basis, item.at.origin - center)
		var c := finished_color(item)
		for row in 3:
			buffer.append_array([t.basis.x[row], t.basis.y[row], t.basis.z[row], t.origin[row]])
		buffer.append_array([c.r, c.g, c.b, c.a, item.paint.r, item.paint.g, item.paint.b, 0.0])
		(item.slots as Array).append([node.multimesh, i, t])
		if not item.get("finished", false):
			item.finished = true
			finished.append(item)
	node.multimesh.buffer = buffer
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cell.add_child(node)
	entry.finished.append(node)


## The color of the copy of a finished vehicle: its front wheel and its stand (FinishedModel.copy_color()).
static func finished_color(item: Dictionary) -> Color:
	return FinishedModel.copy_color(float(item.pose.get("fork", 0.0)), float(item.pose.get("stand", 0.0)))


static func merged_mid(model_id: String, set_name: String, pose: Dictionary) -> Array:
	var key := "merged_mid/%s/%s/%s" % [model_id, set_name, JSON.stringify(pose)]
	if _meshes.has(key):
		return _meshes[key]
	var template := _template(model_id, set_name)
	var out := [null, null]
	if template == null or template.level("mid") == null:
		_meshes[key] = out
		return out
	template.set_pose(_rest_pose(template))
	template.set_pose(pose)
	# group -> {"vertices", "normals", "colors", "indices", "material", "metallic", "roughness", "count"}
	var groups := {}
	var kept: Array = []  # [arrays, material]
	for node in template.level("mid").find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var at := template._global_of(mi)
		for i in mi.mesh.get_surface_count():
			var material := mi.get_active_material(i)
			var arrays := mi.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var moved := PackedVector3Array()
			moved.resize(points.size())
			for k in points.size():
				moved[k] = at * points[k]
			var normals := PackedVector3Array()
			var n: Variant = arrays[Mesh.ARRAY_NORMAL]
			if n != null:
				var basis := at.basis.inverse().transposed()
				normals.resize((n as PackedVector3Array).size())
				for k in normals.size():
					normals[k] = (basis * (n as PackedVector3Array)[k]).normalized()
			var standard := material as StandardMaterial3D
			var glass := standard != null and standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			if standard == null or (standard.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not glass) \
					or mi.mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
				var copy := arrays.duplicate()
				copy[Mesh.ARRAY_VERTEX] = moved
				copy[Mesh.ARRAY_NORMAL] = normals if not normals.is_empty() else null
				copy[Mesh.ARRAY_TANGENT] = null
				kept.append([copy, material])
				continue
			var painted := standard.resource_name != "" and WorldMaterials.shared().is_paint(standard.resource_name, set_name)
			var group := "glass" if glass else ("paint" if painted else ("metal" if standard.metallic >= 0.5 else "matte"))
			if not groups.has(group):
				groups[group] = {"vertices": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(),
						"indices": PackedInt32Array(), "material": standard, "metallic": 0.0, "roughness": 0.0, "count": 0,
						"cull": BaseMaterial3D.CULL_BACK}
			var g: Dictionary = groups[group]
			# A packed array out of a dictionary is a copy: each one goes back after the change.
			var vertices: PackedVector3Array = g.vertices
			var group_normals: PackedVector3Array = g.normals
			var colors: PackedColorArray = g.colors
			var indices: PackedInt32Array = g.indices
			var start := vertices.size()
			vertices.append_array(moved)
			if normals.size() == moved.size():
				group_normals.append_array(normals)
			var base := standard.albedo_color.srgb_to_linear()
			var c: Variant = arrays[Mesh.ARRAY_COLOR]
			for k in moved.size():
				var color := Color.WHITE if painted else base
				if c != null and standard.vertex_color_use_as_albedo:
					var v: Color = (c as PackedColorArray)[k]
					color *= v.srgb_to_linear() if standard.vertex_color_is_srgb else v
				colors.append(Color(color.r, color.g, color.b, standard.albedo_color.a if glass else 1.0).linear_to_srgb())
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			if index == null:
				for k in moved.size():
					indices.append(start + k)
			else:
				for k: int in index:
					indices.append(start + k)
			g.vertices = vertices
			g.normals = group_normals
			g.colors = colors
			g.indices = indices
			g.metallic += standard.metallic * moved.size()
			g.roughness += standard.roughness * moved.size()
			g.count += moved.size()
			if standard.cull_mode == BaseMaterial3D.CULL_DISABLED:
				g.cull = BaseMaterial3D.CULL_DISABLED
	for group: String in groups:
		var g: Dictionary = groups[group]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g.vertices
		if (g.normals as PackedVector3Array).size() == (g.vertices as PackedVector3Array).size():
			arrays[Mesh.ARRAY_NORMAL] = g.normals
		arrays[Mesh.ARRAY_COLOR] = g.colors
		arrays[Mesh.ARRAY_INDEX] = g.indices
		var index := 0 if group == "paint" else 1
		if out[index] == null:
			out[index] = ArrayMesh.new()
		var mesh: ArrayMesh = out[index]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material: StandardMaterial3D
		if group == "paint":
			material = row_paint_material(g.material as StandardMaterial3D)
		else:
			material = StandardMaterial3D.new()
			material.resource_name = "merged_mid_" + group
			material.vertex_color_use_as_albedo = true
			material.vertex_color_is_srgb = true
			material.metallic = g.metallic / maxf(float(g.count), 1.0)
			material.roughness = g.roughness / maxf(float(g.count), 1.0)
			material.cull_mode = g.cull
			if group == "glass":
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	for entry: Array in kept:
		if out[1] == null:
			out[1] = ArrayMesh.new()
		var mesh: ArrayMesh = out[1]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, entry[0])
		mesh.surface_set_material(mesh.get_surface_count() - 1, entry[1])
	template.set_pose(_rest_pose(template))
	_meshes[key] = out
	return out


## A mesh with fewer triangles: for each surface, of the levels that
## ImporterMesh.generate_lods() makes, the one with the fewest triangles that
## still has "share" of them. A surface with no such level stays as it is, and
## the mesh itself comes back when no surface changes.
static func simpler(mesh: Mesh, share: float) -> Mesh:
	var out := ArrayMesh.new()
	var changed := false
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var primitive := (mesh as ArrayMesh).surface_get_primitive_type(i) if mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		if primitive == Mesh.PRIMITIVE_TRIANGLES and index != null and (index as PackedInt32Array).size() >= 30:
			var count := (index as PackedInt32Array).size()
			var source := ImporterMesh.new()
			source.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
			source.generate_lods(SIMPLER_MERGE_DEG, SIMPLER_SPLIT_DEG, [])
			var best := PackedInt32Array()
			for k in source.get_surface_lod_count(0):
				var fewer := source.get_surface_lod_indices(0, k)
				if fewer.size() >= count * share and fewer.size() < count and (best.is_empty() or fewer.size() < best.size()):
					best = fewer
			if not best.is_empty():
				# The levels are on the points of the surface after generate_lods().
				arrays = source.get_surface_arrays(0)
				arrays[Mesh.ARRAY_INDEX] = best
				changed = true
		out.add_surface_from_arrays(primitive, arrays)
		out.surface_set_material(i, mesh.surface_get_material(i))
	return out if changed else mesh


static func _template(model_id: String, set_name := "") -> WorldModel:
	var key := model_id + "/" + set_name
	if not _templates.has(key):
		_templates[key] = WorldModel.make(model_id, WorldMaterials.DEFAULT_PAINT, set_name)
	return _templates[key]


## The mesh of a node of a template with the materials of the game for a
## MultiMesh: the paint takes the color of each instance.
static func _row_mesh(key: String, node: MeshInstance3D, set_name := "") -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var mesh := node.mesh.duplicate() as Mesh
	var painted: Array[int] = []
	for i in mesh.get_surface_count():
		var material := node.get_surface_override_material(i)
		if material is StandardMaterial3D and material.resource_name != "" \
				and WorldMaterials.shared().is_paint(material.resource_name, set_name):
			material = row_paint_material(material as StandardMaterial3D)
			painted.append(i)
		mesh.surface_set_material(i, material)
	# A house of World (the set "house") has vertex colors that are not its
	# paint: the painted surfaces drop them, so the paint of each copy shows.
	if set_name == "house" and not painted.is_empty() and mesh is ArrayMesh:
		mesh = _without_colors(mesh as ArrayMesh, painted)
	_meshes[key] = mesh
	return mesh


## The mesh with no vertex colors on the surfaces of the list.
static func _without_colors(mesh: ArrayMesh, surfaces: Array[int]) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		if surfaces.has(i):
			arrays[Mesh.ARRAY_COLOR] = null
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(i), arrays)
		out.surface_set_material(i, mesh.surface_get_material(i))
	return out


## The paint material of a row: white, times the color of each instance.
static func row_paint_material(paint: StandardMaterial3D) -> StandardMaterial3D:
	var key := "paint/%d" % paint.get_instance_id()
	if not _meshes.has(key):
		var m := paint.duplicate() as StandardMaterial3D
		m.albedo_color = Color.WHITE
		m.vertex_color_use_as_albedo = true
		_meshes[key] = m
	return _meshes[key]


static func _multimesh_node(mesh: Mesh, transforms: Array, colors: Array) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	# The buffer, not set_instance_transform(): the headless renderer does not
	# keep the instance transforms (AGENTS.md, section 5). For each instance:
	# 12 floats of the transform (a row of the basis and the origin at a
	# time), then 4 floats of the color.
	var buffer := PackedFloat32Array()
	buffer.resize(16 * transforms.size())
	for i in transforms.size():
		var t: Transform3D = transforms[i]
		var c: Color = colors[i]
		for row in 3:
			buffer[16 * i + 4 * row] = t.basis.x[row]
			buffer[16 * i + 4 * row + 1] = t.basis.y[row]
			buffer[16 * i + 4 * row + 2] = t.basis.z[row]
			buffer[16 * i + 4 * row + 3] = t.origin[row]
		buffer[16 * i + 12] = c.r
		buffer[16 * i + 13] = c.g
		buffer[16 * i + 14] = c.b
		buffer[16 * i + 15] = c.a
	multimesh.buffer = buffer
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	return node


## The values of the impostor of a model (assets/world/impostors.json): the
## size of a cell in meters and the views. {} when the model has none.
static func impostor_values(model_id: String) -> Dictionary:
	if _impostors.is_empty() and FileAccess.file_exists(IMPOSTORS):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(IMPOSTORS))
		if parsed is Dictionary:
			_impostors = parsed.get("models", {})
	return _impostors.get(model_id, {})


static func impostor_material(model_id: String) -> ShaderMaterial:
	if not _impostor_materials.has(model_id):
		var values := impostor_values(model_id)
		var m := ShaderMaterial.new()
		m.shader = load(SHADER) as Shader
		m.set_shader_parameter("impostor", load(WorldModel.ROOT + model_id + "_impostor.png"))
		m.set_shader_parameter("impostor_normal", load(WorldModel.ROOT + model_id + "_impostor_normal.png"))
		m.set_shader_parameter("views", float(values.get("views", 8)))
		m.set_shader_parameter("cell_size", float(values.get("size", 2.0)))
		_impostor_materials[model_id] = m
	return _impostor_materials[model_id]


## Sets the visibility ranges of the cells from the ranges of the preset.
func apply_ranges() -> void:
	var r: Vector3 = custom_ranges.get(WorldModel.preset, WorldModel.ranges)
	for entry in cells:
		_apply_cell_ranges(entry, r)
		_apply_mid_meshes(entry)


## On Low, the merged mid level of the cell with fewer triangles (low_mid_share);
## on the other presets, the merged mid level as it is. The simpler mesh is made
## when Low needs it the first time, and the rows share it.
func _apply_mid_meshes(entry: Dictionary) -> void:
	if low_mid_share <= 0.0:
		return
	for item: Array in entry.merged:
		var multimesh: MultiMesh = (item[0] as MultiMeshInstance3D).multimesh
		var mesh: Mesh = item[1]
		if WorldModel.preset == "low":
			var key := "simpler/%d/%.2f" % [mesh.get_instance_id(), item[2]]
			if not _meshes.has(key):
				_meshes[key] = simpler(mesh, item[2])
			mesh = _meshes[key]
		if multimesh.mesh != mesh:
			multimesh.mesh = mesh


static func _apply_cell_ranges(entry: Dictionary, r: Vector3) -> void:
	var low := WorldModel.preset == "low"
	_set_range(entry.finished, 0.0, r.y)
	_set_range(entry.near, 0.0, r.x)
	_set_range(entry.near_high, 0.0, 0.0 if low else r.x)
	_set_range(entry.close, 0.0, r.x if low else 0.0)
	_set_range(entry.mid, r.x, r.y)
	_set_range(entry.mid_whole, 0.0, r.y)
	_set_range(entry.far_whole, 0.0, r.z)
	_set_range(entry.impostor, r.y, r.z)


static func _set_range(nodes: Array, begin: float, end: float) -> void:
	for node: GeometryInstance3D in nodes:
		# An end of 0 is no end in Godot: a level with no range does not show.
		node.visible = end > begin
		node.visibility_range_begin = begin
		node.visibility_range_end = end
		node.visibility_range_begin_margin = WorldModel.fade_m() if begin > 0.0 else 0.0
		node.visibility_range_end_margin = WorldModel.fade_m()
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## The level that a cell shows at a distance: "near", "mid", "impostor", or "".
static func level_at(distance: float) -> String:
	var r := WorldModel.ranges
	if distance < r.x:
		return "near"
	if distance < r.y:
		return "mid"
	if distance < r.z:
		return "impostor"
	return ""
