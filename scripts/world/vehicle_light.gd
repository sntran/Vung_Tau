class_name VehicleLight
extends RefCounted
## The lights of a vehicle at night (plan 0037, step 4): the lamp in front, the red lamp at the back, and the light on the
## road in front of it. The vehicles of the traffic share one MultiMesh (TrafficView), and my scooter has its own
## node. shaders/vehicle_light.gdshader puts the parts in their places.

## The height of the lamps (m): a motorbike, a car, and a truck, a van, or a three-wheeler.
const TWO := 0.85
const CAR := 0.68
const LARGE := 0.8
## The distance between the two lamps of a wide vehicle, as a part of its width.
const APART := 0.74
## The vehicles with no lights: a bicycle, and a xích lô.
const DARK: Array[String] = ["xe_dap", "xich_lo"]

static var _mesh: ArrayMesh


## A lamp is a square that looks at the eye (UV: its corner; UV2: 1, and 1 in front or -1 at the back), and the light on
## the road is two squares (UV: across -1 to 1, along 0 to 1; UV2.x: 0).
static func mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uvs2 := PackedVector2Array()
	for way: float in [1.0, -1.0]:
		for x: float in [-0.5, 0.5]:
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				vertices.append(Vector3(x, 1.0, 0.5 * way))
				uvs.append(corner)
				uvs2.append(Vector2(1.0, way))
	for part in 2:
		for corner: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			vertices.append(Vector3(0.0, 0.0, 0.0))
			uvs.append(Vector2(corner.x, (corner.y + part) * 0.5))
			uvs2.append(Vector2(0.0, 1.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uvs2
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/vehicle_light.gdshader")
	_mesh.surface_set_material(0, material)
	return _mesh


## The scale of the instance for a vehicle with a size (m).
static func scale_of(size: Vector3, wide: bool) -> Vector3:
	if not wide:
		return Vector3(0.01, TWO, size.z)
	return Vector3(size.x * APART, LARGE if size.y > 1.6 else CAR, size.z)


## The light of my scooter: a node for its model (+Z to its front).
static func node_for(size: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Light"
	node.mesh = mesh()
	node.scale = scale_of(size, false)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The light on the road goes past the box of the mesh.
	node.custom_aabb = AABB(Vector3(-300.0, -2.0, -2.0), Vector3(600.0, 4.0, 10.0))
	return node
