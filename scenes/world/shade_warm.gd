class_name ShadeWarm
extends Node
## Plan 0037, R4: before "auto" turns the shade of the sun off, this node draws each
## material near the eye in a very small picture that has a sun with no shade.
##
## The Compatibility renderer (the web) has one shader for a sun with shade and
## another one for a sun without it, and it builds a shader when it draws it for the
## first time. Without this node, one frame builds all of them: 24 shaders, and a
## stop of 5 s on the computer of the tests. With it, a frame builds A_FRAME at most.

signal done

## The materials for one frame.
const A_FRAME := 1
const NEAR_M := 160.0

var _items: Array = []  # [the mesh, its surface, the material, the MultiMesh or null] each
var _next := 0
var _picture: SubViewport
var _shown: Array[Node] = []


func start(world: Node3D, environment: Environment, eye: Vector3) -> void:
	_items = items_of(world, eye)
	_picture = SubViewport.new()
	_picture.size = Vector2i(4, 4)
	_picture.own_world_3d = true
	_picture.world_3d = World3D.new()
	_picture.world_3d.environment = environment
	_picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_picture)
	var camera := Camera3D.new()
	_picture.add_child(camera)
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = false
	_picture.add_child(sun)


func _process(_delta: float) -> void:
	for node: Node in _shown:
		node.queue_free()
	_shown.clear()
	if _next >= _items.size():
		done.emit()
		queue_free()
		return
	for i in mini(A_FRAME, _items.size() - _next):
		_show(_items[_next])
		_next += 1


func count() -> int:
	return _items.size()


func _show(item: Array) -> void:
	var node: GeometryInstance3D
	var from: MultiMesh = item[3]
	if from == null:
		var one := MeshInstance3D.new()
		one.mesh = item[0]
		node = one
	else:
		var many := MultiMeshInstance3D.new()
		many.multimesh = MultiMesh.new()
		many.multimesh.transform_format = from.transform_format
		many.multimesh.use_colors = from.use_colors
		many.multimesh.use_custom_data = from.use_custom_data
		many.multimesh.mesh = item[0]
		many.multimesh.instance_count = 1
		many.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
		node = many
	node.material_override = item[2]
	# The camera sees it at each place.
	node.extra_cull_margin = 16384.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(0.0, 0.0, -3.0)
	_picture.add_child(node)
	_shown.append(node)


## One item for each shader that the scene draws near the eye, alone and in a MultiMesh.
static func items_of(world: Node, eye: Vector3) -> Array:
	var out: Array = []
	var known: Dictionary = {}
	var keys: Dictionary = {}  # material -> its key
	for node: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree() or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var many: MultiMesh = (node as MultiMeshInstance3D).multimesh if node is MultiMeshInstance3D else null
		var mesh: Mesh = many.mesh if many != null else ((node as MeshInstance3D).mesh if node is MeshInstance3D else null)
		if mesh == null or (many == null and node.global_position.distance_to(eye) > NEAR_M + mesh.get_aabb().size.length()):
			continue
		for surface in mesh.get_surface_count():
			var material: Material = node.material_override
			if material == null and node is MeshInstance3D:
				material = (node as MeshInstance3D).get_surface_override_material(surface)
			if material == null:
				material = mesh.surface_get_material(surface)
			if material == null:
				continue
			if not keys.has(material):
				keys[material] = key_of(material)
			var key := "%s %s" % [keys[material], many != null]
			if known.has(key):
				continue
			known[key] = true
			out.append([mesh, surface, material, many])
	return out


## Two materials with the same key have the same shader.
static func key_of(material: Material) -> String:
	if material is ShaderMaterial:
		var shader := (material as ShaderMaterial).shader
		return str(shader.get_instance_id()) if shader != null else ""
	var parts := PackedStringArray()
	for property: Dictionary in material.get_property_list():
		if property.type == TYPE_BOOL or (property.type == TYPE_INT and property.hint == PROPERTY_HINT_ENUM):
			parts.append(str(material.get(property.name)))
	return "".join(parts)
