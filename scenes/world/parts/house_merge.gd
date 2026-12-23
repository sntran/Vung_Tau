class_name HouseMerge
extends RefCounted
## Joins the meshes of many houses of the kit into one mesh for each material
## and each part of the street (CHUNK meters).
##
## A house of the kit has a mesh for each material, and its own values (the
## paint, the age, the seed) are instance uniforms of the shaders. The
## Compatibility renderer (the web build) has room for the instance uniforms of
## about 250 meshes in the whole world (16 places of 4 numbers for each mesh,
## 4096 places), thus about 50 houses. And each mesh is one draw call.
##
## Here the values of each house go into the vertices: CUSTOM0 to CUSTOM3 (16
## numbers), and the place of the house goes into UV (x, z) and UV2 (y, the
## turn). A copy of each shader reads them from there (the instance uniforms
## become varyings), and gets the position of the vertex in the space of its house.
## Thus the houses of a part of the street are one draw call for each material.
##
## Report 0035, D-0035-13: the values of a house are the same at each vertex, so
## the merge is a few operations on whole arrays, not a loop over the vertices.

## The length of a part of the street along x of the parent (m).
const CHUNK := 40.0

## The copies of the shaders, by the path of the shader.
static var _shaders: Dictionary = {}
## The copies of the materials, by the material key.
static var _materials: Dictionary = {}

## The arrays of one material in one part of the street.
class Part:
	var material: Material
	var uses_values := false
	var vertex := PackedVector3Array()
	var normal := PackedVector3Array()
	var color := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var custom0 := PackedFloat32Array()
	var custom1 := PackedFloat32Array()
	var custom2 := PackedFloat32Array()
	var custom3 := PackedFloat32Array()

## material key -> chunk -> Part
var _parts: Dictionary = {}
## The number of the shapes of a material that the merge took.
var shapes_in := 0


## Frees the copies of the shaders and of the materials. Call it when the
## world goes: a copy that stays to the exit of the game is a leak of the
## renderer (its textures and shaders).
static func clear_cache() -> void:
	_shaders = {}
	_materials = {}


## Takes the shapes of a built house (TubeHouse.shapes: material key ->
## MeshBatch.Shapes) into the merge. The transform of the house is in the space
## of the parent of the merge.
func add(house: TubeHouse) -> void:
	var to_parent := house.transform
	var turned := Transform3D(to_parent.basis, Vector3.ZERO)
	var turn := to_parent.basis.get_euler().y
	var chunk := floori(to_parent.origin.x / CHUNK)
	var materials := HouseMaterials.all()
	for key: String in house.shapes:
		var shapes: MeshBatch.Shapes = house.shapes[key]
		var info := _instance_info(materials[key])
		if not _parts.has(key):
			_parts[key] = {}
		if not _parts[key].has(chunk):
			_parts[key][chunk] = Part.new()
			_parts[key][chunk].material = materials[key]
			_parts[key][chunk].uses_values = not info.is_empty()
		var part: Part = _parts[key][chunk]
		part.vertex.append_array(to_parent * shapes.vertex)
		part.normal.append_array(turned * shapes.normal)
		part.color.append_array(shapes.color)
		if part.uses_values:
			var count := shapes.vertex.size()
			part.uv.append_array(_same2(Vector2(to_parent.origin.x, to_parent.origin.z), count))
			part.uv2.append_array(_same2(Vector2(to_parent.origin.y, turn), count))
			var values := _values(house.shape_values.get(key, {}), info)
			part.custom0.append_array(_same4(values, 0, count))
			part.custom1.append_array(_same4(values, 4, count))
			part.custom2.append_array(_same4(values, 8, count))
			part.custom3.append_array(_same4(values, 12, count))
		shapes_in += 1
	house.shapes = {}


static func _same2(value: Vector2, count: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(count)
	out.fill(value)
	return out


## "count" times the 4 numbers from "at": a color is 4 floats.
static func _same4(values: PackedFloat32Array, at: int, count: int) -> PackedFloat32Array:
	var out := PackedColorArray()
	out.resize(count)
	out.fill(Color(values[at], values[at + 1], values[at + 2], values[at + 3]))
	return out.to_byte_array().to_float32_array()


## Makes one MeshInstance3D for each material and each part, and adds them to
## the parent. Returns them.
func commit(parent: Node3D, prefix := "Merged") -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for key: String in _parts:
		for chunk: int in _parts[key]:
			result.append(_commit_part(parent, prefix, key, chunk))
	_parts = {}
	return result


## As commit(), but one mesh in each call, so that a build can go in small
## steps over frames: returns the new mesh, or null when all are made (then the
## merge is empty).
func commit_next(parent: Node3D, prefix := "Merged") -> MeshInstance3D:
	for key: String in _parts:
		for chunk: int in _parts[key]:
			var instance := _commit_part(parent, prefix, key, chunk)
			_parts[key].erase(chunk)
			if (_parts[key] as Dictionary).is_empty():
				_parts.erase(key)
			return instance
	return null


func _commit_part(parent: Node3D, prefix: String, key: String, chunk: int) -> MeshInstance3D:
	var part: Part = _parts[key][chunk]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = part.vertex
	arrays[Mesh.ARRAY_NORMAL] = part.normal
	arrays[Mesh.ARRAY_COLOR] = part.color
	var flags := 0
	var material: Material = part.material
	if part.uses_values:
		arrays[Mesh.ARRAY_TEX_UV] = part.uv
		arrays[Mesh.ARRAY_TEX_UV2] = part.uv2
		var custom := [part.custom0, part.custom1, part.custom2, part.custom3]
		for c in 4:
			arrays[Mesh.ARRAY_CUSTOM0 + c] = custom[c]
			flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
		material = merged_material(key, part.material)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	var instance := MeshInstance3D.new()
	instance.name = "%s_%s_%d" % [prefix, key, chunk]
	instance.mesh = mesh
	instance.material_override = material
	parent.add_child(instance)
	return instance


## The instance uniforms of the shader of a material, in order:
## [{name, type, color, default}]. [] when it has none.
static func _instance_info(material: Material) -> Array:
	if not material is ShaderMaterial or (material as ShaderMaterial).shader == null:
		return []
	var shader := (material as ShaderMaterial).shader
	if _shaders.has(shader.resource_path + "#info"):
		return _shaders[shader.resource_path + "#info"]
	var info := []
	var regex := RegEx.create_from_string(
			"instance uniform (vec4|float) (\\w+)( : source_color)?(?: = ([^;]+))?;")
	for m in regex.search_all(shader.code):
		var default: Variant = 0.0
		var text := m.get_string(4).strip_edges()
		if m.get_string(1) == "vec4":
			var numbers := text.trim_prefix("vec4(").trim_suffix(")").split(",")
			default = Color(float(numbers[0]), float(numbers[1]), float(numbers[2]), float(numbers[3])) \
					if numbers.size() == 4 else Color(0, 0, 0, 0)
		elif text != "":
			default = float(text)
		info.append({"type": m.get_string(1), "name": m.get_string(2), "color": m.get_string(3) != "",
				"default": default})
	_shaders[shader.resource_path + "#info"] = info
	return info


## The 16 numbers of the values of a house (name -> value), in the order of the uniforms.
static func _values(of_house: Dictionary, info: Array) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	for entry: Dictionary in info:
		var value: Variant = of_house.get(entry.name, entry.default)
		if entry.type == "vec4":
			var c: Color
			if value is Vector4:
				var v: Vector4 = value
				c = Color(v.x, v.y, v.z, v.w)
			else:
				c = value
			# A source_color uniform is in sRGB: the renderer makes it linear.
			if entry.color:
				var alpha := c.a
				c = Color(c.r, c.g, c.b).srgb_to_linear()
				c.a = alpha
			values.append_array([c.r, c.g, c.b, c.a])
		else:
			values.append(float(value))
	if values.size() > 16:
		push_error("HouseMerge: the shader has more than 16 numbers of instance uniforms.")
	values.resize(16)
	return values


## A copy of the material whose shader reads the values of each house from
## its vertices.
static func merged_material(key: String, material: Material) -> Material:
	if _materials.has(key):
		return _materials[key]
	var original := material as ShaderMaterial
	var copy := ShaderMaterial.new()
	copy.shader = _merged_shader(original.shader)
	for uniform: Dictionary in original.shader.get_shader_uniform_list():
		var value: Variant = original.get_shader_parameter(uniform.name)
		if value != null:
			copy.set_shader_parameter(uniform.name, value)
	_materials[key] = copy
	return copy


static func _merged_shader(shader: Shader) -> Shader:
	if _shaders.has(shader.resource_path):
		return _shaders[shader.resource_path]
	var info := []
	var material := ShaderMaterial.new()
	material.shader = shader
	info = _instance_info(material)
	var code := shader.code
	var regex := RegEx.create_from_string("instance uniform (vec4|float) (\\w+)[^;]*;")
	code = regex.sub(code, "varying $1 $2;", true)
	var unpack := ""
	var at := 0
	for entry: Dictionary in info:
		var parts := PackedStringArray()
		for k in (4 if entry.type == "vec4" else 1):
			parts.append("CUSTOM%d.%s" % [at / 4, "xyzw"[at % 4]])
			at += 1
		unpack += "\t%s = %s(%s);\n" % [entry.name, entry.type, ", ".join(parts)]
	code = code.replace("void vertex() {\n", "void vertex() {\n" + unpack)
	# The position and the normal in the space of the house: from its place, and the turn of the house back.
	code = code.replace("local_pos = VERTEX;", "vec3 from_house = VERTEX - vec3(UV.x, UV2.x, UV.y);\n"
			+ "\tlocal_pos = vec3(cos(UV2.y) * from_house.x - sin(UV2.y) * from_house.z, from_house.y, "
			+ "sin(UV2.y) * from_house.x + cos(UV2.y) * from_house.z);")
	code = code.replace("local_normal = NORMAL;", "local_normal = vec3(cos(UV2.y) * NORMAL.x - sin(UV2.y) * NORMAL.z, "
			+ "NORMAL.y, sin(UV2.y) * NORMAL.x + cos(UV2.y) * NORMAL.z);")
	var copy := Shader.new()
	copy.code = code
	_shaders[shader.resource_path] = copy
	return copy
