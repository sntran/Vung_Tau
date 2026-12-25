class_name WideModel
extends RefCounted
## The meshes of a vehicle that is not a motorbike (plan 0037, R16): the file
## assets/world/ID.low.glb of tools/world/wide_level.py, with the materials of the
## game. The traffic (TrafficView) and the parked vehicles use it.

const ROOT := "res://assets/world/"
const FACTS := "res://assets/world/wide_level.json"
const BODY_SHADER := "res://shaders/vehicle.gdshader"
const DRIVER_SHADER := "res://shaders/vehicle_driver.gdshader"
const CARD_SHADER := "res://shaders/vehicle_card.gdshader"
const SIGN := "res://assets/world/taxi_sign.png"
## The pedals turn one time for this many turns of the wheel.
const GEAR := 2.5

static var _facts: Dictionary = {}
static var _models: Dictionary = {}
static var _materials: Dictionary = {}

var id := ""
var body: Mesh
## The places of the wheels, and their meshes: [mesh, [place, ...]] for each mesh.
var wheels: Array = []
var radius := 0.3
var crank: Mesh
var crank_at := Vector3.ZERO
var drivers: Array[Mesh] = []
## The driver in the front seat of a xích lô that waits (plan 0037, R18).
var still: Array[Mesh] = []
## Plan 0037, R20: the goods, and the body with its roof folded (a xích lô with high goods).
var loads: Array[Mesh] = []
var body_open: Mesh
## Plan 0037, R13: the persons who ride with the rider of a motorbike, a mesh for each row of people_of().
var people: Array[Mesh] = []
## The place of the sign of a taxi.
var roof := Vector3.ZERO


## The facts of a vehicle (assets/world/wide_level.json), or {}.
static func facts_of(model_id: String) -> Dictionary:
	if _facts.is_empty() and FileAccess.file_exists(FACTS):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FACTS))
		if parsed is Dictionary:
			_facts = parsed.get("models", {})
	return _facts.get(model_id, {})


## True when a vehicle has the file of this class.
static func has(model_id: String) -> bool:
	return not facts_of(model_id).is_empty()


## Plan 0031, D14: true when the near file of a vehicle is in the game. On the web it is in the pack "models":
## until that pack comes, the vehicle shows its far picture.
static func near_is_there(model_id: String) -> bool:
	var path := ROOT + model_id + ".low.glb"
	return ResourceLoader.exists(path) and not WebPacks.hides(path)


## The box of the body of a vehicle (m), also with no near file.
static func size_of(model_id: String) -> Vector3:
	var some: Array = facts_of(model_id).get("size", [1.0, 1.0, 1.0])
	return Vector3(some[0], some[1], some[2])


## Plan 0037, R20: the arrangements of the goods of a vehicle: "name", "triangles", "part" (how often it comes),
## "open" (the roof is folded), "size" (the box of the vehicle with its goods), and "middle" (how far the middle
## of that box is in front of the middle of the vehicle, m).
static func goods_of(model_id: String) -> Array:
	return facts_of(model_id).get("loads", [])


## Plan 0037, R13: the rows of a group of people of tools/world/wide_level.py: "name", "count" (the persons),
## "triangles", and "part" (how often it comes).
static func people_of(group: String) -> Array:
	return facts_of(group).get("people", [])


## The box of a vehicle (its width, its height, and its length) with some goods: the box "size" of
## data/traffic.json, larger where the goods are larger than the body.
static func size_with(model_id: String, size: Vector3, goods: int) -> Vector3:
	var body := size_of(model_id)
	var some: Array = goods_of(model_id)[goods].size
	return Vector3(size.x + maxf(some[0] - body.x, 0.0), maxf(size.y, some[1]), size.z + maxf(some[2] - body.z, 0.0))


## The meshes of a vehicle (made one time), or null with no file.
static func of(model_id: String) -> WideModel:
	if _models.has(model_id):
		return _models[model_id]
	var path := ROOT + model_id + ".low.glb"
	if not has(model_id) or not near_is_there(model_id):
		return null
	var scene := (load(path) as PackedScene).instantiate()
	var out := WideModel.new()
	out.id = model_id
	var pictured := ResourceLoader.exists(ROOT + model_id + "_body.png")
	for child in scene.get_children():
		var node := child as Node3D
		if node == null:
			continue
		var name := String(node.name)
		if name == "roof":
			out.roof = node.position
			continue
		var mesh := (node as MeshInstance3D).mesh
		if name == "body":
			mesh.surface_set_material(0, _body_material(model_id if pictured else ""))
			out.body = mesh
		elif name == "body_open":
			mesh.surface_set_material(0, _body_material(""))
			out.body_open = mesh
		elif name.begins_with("load_"):
			mesh.surface_set_material(0, _body_material(""))
			out.loads.append(mesh)
		elif name == "crank":
			mesh.surface_set_material(0, _body_material(""))
			out.crank = mesh
			out.crank_at = node.position
		elif name.begins_with("wheel_"):
			mesh.surface_set_material(0, _body_material(""))
			out._add_wheel(mesh, node.position)
		elif name.begins_with("driver_"):
			mesh.surface_set_material(0, _driver_material(_has_crank(scene)))
			out.drivers.append(mesh)
		elif name.begins_with("still_"):
			mesh.surface_set_material(0, _driver_material(false))
			out.still.append(mesh)
		else:
			mesh.surface_set_material(0, _driver_material(false))
			out.people.append(mesh)
	scene.free()
	_models[model_id] = out
	return out


static func _has_crank(scene: Node) -> bool:
	return scene.has_node("crank")


func _add_wheel(mesh: Mesh, at: Vector3) -> void:
	radius = maxf(mesh.get_aabb().size.y / 2.0, 0.05)
	for row: Array in wheels:
		if row[0] == mesh:
			row[1].append(at)
			return
	wheels.append([mesh, [at]])


func wheel_count() -> int:
	var count := 0
	for row: Array in wheels:
		count += row[1].size()
	return count


static func _body_material(model_id: String) -> ShaderMaterial:
	var key := "body " + model_id
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.resource_name = "vehicle"
		m.shader = load(BODY_SHADER) as Shader
		if model_id != "":
			m.set_shader_parameter("picture", load(ROOT + model_id + "_body.png"))
		else:
			# A frame of tubes, old wood, and cloth have no glass, and an old paint.
			m.set_shader_parameter("paint_rough", 0.6)
			m.set_shader_parameter("glass_rough", 0.75)
		_materials[key] = m
	return _materials[key]


static func _driver_material(pedals: bool) -> ShaderMaterial:
	var key := "driver %s" % pedals
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.resource_name = "vehicle_driver"
		m.shader = load(DRIVER_SHADER) as Shader
		m.set_shader_parameter("pedals", 1.0 if pedals else 0.0)
		_materials[key] = m
	return _materials[key]


## The far picture of a vehicle: a card that turns to the camera.
static func card(model_id: String) -> QuadMesh:
	var facts := facts_of(model_id)
	if facts.is_empty():
		return null
	var size := Vector2(facts.card.size[0], facts.card.size[1])
	var quad := QuadMesh.new()
	quad.size = size
	quad.center_offset = Vector3(0.0, size.y / 2.0, 0.0)
	var m := ShaderMaterial.new()
	m.resource_name = "vehicle_card"
	m.shader = load(CARD_SHADER) as Shader
	m.set_shader_parameter("card", load(ROOT + model_id + "_card.png"))
	m.set_shader_parameter("card_normal", load(ROOT + model_id + "_card_normal.png"))
	m.set_shader_parameter("views", float(facts.card.views))
	m.set_shader_parameter("rows", float(facts.card.rows))
	m.set_shader_parameter("cell_size", size)
	quad.material = m
	return quad


## The sign on the roof of a taxi: the word on its front and on its back.
static func taxi_sign() -> ArrayMesh:
	var half := Vector3(0.17, 0.065, 0.045)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in 5:
		var n: Vector3 = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT, Vector3.UP][face]
		var up := Vector3.UP if n.y == 0.0 else Vector3.FORWARD
		var right := up.cross(n)
		var c := n * half + Vector3(0.0, half.y, 0.0)
		var text := absf(n.z) > 0.5
		for corner: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			st.set_normal(n)
			# The sides and the top have the color of the border of the picture.
			st.set_uv(Vector2(corner.x * 0.5 + 0.5, 0.5 - corner.y * 0.5) if text else Vector2(0.12, 0.2))
			st.add_vertex(c + right * half * corner.x + up * half * corner.y)
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.resource_name = "taxi_sign"
	m.albedo_texture = load(SIGN)
	m.roughness = 0.6
	mesh.surface_set_material(0, m)
	return mesh
