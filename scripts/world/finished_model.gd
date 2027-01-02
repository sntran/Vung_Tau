class_name FinishedModel
extends RefCounted
## The forms of a model with a finished surface (plan 0040): the files of assets/finished/ that
## tools/finish/finish.py makes.
##
## - The near form: at most 12 000 triangles and three pictures. NearForms shows it for the nearest
##   vehicles, and loads its files one after the other when I come near.
## - The low form: one small picture with the same colors. The traffic (TrafficView) and the rows of
##   parked vehicles (WorldRow) draw it.
##
## Each form is one mesh for a MultiMesh with colors and custom data: the shader turns the wheels,
## the pedals, the front wheel, and the stand (shaders/finished.gdshaderinc).

const ROOT := "res://assets/finished/"
const FACTS := ROOT + "finished.json"
const NEAR_SHADER := "res://shaders/finished_near.gdshader"
const LOW_SHADER := "res://shaders/finished_low.gdshader"
const PICTURES: Array[String] = ["color", "shine", "normal"]
## The kind of a part that turns in the facts (tools/finish/finish.py).
const WHEEL := 1
const PARTS := 8

static var _facts: Dictionary = {}
static var _low: Dictionary = {}  # id -> {the name of the mesh -> Mesh}
static var _near: Dictionary = {}  # id -> {"mesh", "pictures": {name -> Texture2D}}, and "done" when all of them are there


static func ids() -> Array:
	facts_of("")
	return _facts.keys()


static func facts_of(id: String) -> Dictionary:
	if _facts.is_empty() and FileAccess.file_exists(FACTS):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FACTS))
		if parsed is Dictionary:
			_facts = parsed.get("models", {})
	return _facts.get(id, {})


static func has(id: String) -> bool:
	return not facts_of(id).is_empty()


## The places of the wheels, the front one first.
static func wheels_of(id: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for part: Dictionary in facts_of(id).get("parts", []):
		if int(part.kind) == WHEEL:
			out.append(Vector3(part.at[0], part.at[1], part.at[2]))
	out.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
	return out


static func triangles_of(id: String, form: String) -> int:
	return int(facts_of(id)[form].triangles)


## The color of a copy: the turn of its front wheel and of its stand (degrees), and the number of its thing that shows (1: the
## first one of the facts "things", the roof of a xích lô over its seat).
static func copy_color(steer := 0.0, stand := 0.0, thing := 1) -> Color:
	return Color(1.0 + deg_to_rad(steer), 1.0 + deg_to_rad(stand), float(thing))


static func low_is_there(id: String) -> bool:
	return _is_there(ROOT + id + ".low.glb") and _is_there(ROOT + id + ".low.png")


static func near_is_there(id: String) -> bool:
	return _is_there(ROOT + id + ".near.glb") and _is_there(ROOT + id + ".near.normal.png")


static func _is_there(path: String) -> bool:
	return ResourceLoader.exists(path) and not WebPacks.hides(path)


## The low form, or null when its file is in a pack that is not there yet. "name": "body", or "body_open" for the form with the
## second thing of the facts "things" (the folded roof of a xích lô).
static func low_mesh(id: String, name := "body") -> Mesh:
	if not _low.has(id):
		if not low_is_there(id):
			return null
		var meshes := _meshes_of(ROOT + id + ".low.glb")
		var m := _material(id, LOW_SHADER)
		m.set_shader_parameter("color_picture", load(ROOT + id + ".low.png"))
		for mesh: Mesh in meshes.values():
			mesh.surface_set_material(0, m)
		_low[id] = meshes
	return _low[id].get(name)


## A small mesh with the shader of the near form and no pictures: its first draw makes the shader (NearForms).
static func first_mesh(id: String) -> Mesh:
	var mesh := low_mesh(id).duplicate() as Mesh
	mesh.surface_set_material(0, _material(id, NEAR_SHADER))
	return mesh


## The near form, or null while near_step() did not load all its files.
static func near_mesh(id: String) -> Mesh:
	return _near[id].mesh if _near.has(id) and _near[id].get("done", false) else null


## Loads the next file of a near form: one for each call, because a picture of 1 024 pixels takes some
## milliseconds on the web. True when all of them are there.
static func near_step(id: String) -> bool:
	if not near_is_there(id):
		return false
	var some: Dictionary = _near.get_or_add(id, {"mesh": null, "pictures": {}})
	if some.get("done", false):
		return true
	for name in PICTURES:
		if not some.pictures.has(name):
			some.pictures[name] = load("%s%s.near.%s.png" % [ROOT, id, name])
			return false
	var mesh: Mesh = _meshes_of(ROOT + id + ".near.glb").body
	var m := _material(id, NEAR_SHADER)
	for name: String in some.pictures:
		m.set_shader_parameter(name + "_picture", some.pictures[name])
	mesh.surface_set_material(0, m)
	some.mesh = mesh
	some.done = true
	return true


static func _meshes_of(path: String) -> Dictionary:
	var scene := (load(path) as PackedScene).instantiate()
	var out := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		out[String(node.name)] = node.mesh
	scene.free()
	return out


static func _material(id: String, shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = "finished"
	m.shader = load(shader) as Shader
	var at := PackedVector4Array()
	var axes := PackedVector4Array()
	at.resize(PARTS)
	axes.resize(PARTS)
	var parts: Array = facts_of(id).parts
	for i in parts.size():
		var p: Dictionary = parts[i]
		at[i] = Vector4(p.at[0], p.at[1], p.at[2], p.kind)
		axes[i] = Vector4(p.axis[0], p.axis[1], p.axis[2], p.with)
	m.set_shader_parameter("part_at", at)
	m.set_shader_parameter("part_axis", axes)
	return m


## A MultiMesh for copies of a form, all of them straight, with the stand up and the first thing.
static func multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var out := MultiMesh.new()
	out.transform_format = MultiMesh.TRANSFORM_3D
	out.use_colors = true
	out.use_custom_data = true
	out.mesh = mesh
	out.instance_count = count
	for i in count:
		out.set_instance_color(i, copy_color())
	return out
