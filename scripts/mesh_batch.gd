class_name MeshBatch
extends RefCounted
## Collects many boxes and cylinders into a few meshes, one for each material
## (plan 0004, R13). Each shape has its color in the vertex colors, so one
## material draws many parts in one draw call.
##
## The vertex positions stay in the local space of the parent, so a shader can
## use them for the patterns of a wall.
##
## Report 0035, D-0035-13: a shape is a few operations on whole arrays (a unit
## box or a unit cylinder times a transform), not a call for each vertex. A
## house of the streets has about 130 boxes, and the web build made 500 houses
## before the player could move.

## The arrays of one material.
class Shapes:
	var vertex := PackedVector3Array()
	var normal := PackedVector3Array()
	var color := PackedColorArray()

	func add(points: PackedVector3Array, normals: PackedVector3Array, tint: Color) -> void:
		vertex.append_array(points)
		normal.append_array(normals)
		var colors := PackedColorArray()
		colors.resize(points.size())
		colors.fill(tint)
		color.append_array(colors)

## The corners of a quad in the order of its two triangles. Godot uses
## clockwise front faces: each triangle is in the reverse order.
const QUAD: Array[int] = [0, 2, 1, 0, 3, 2]

## The unit box and the unit cylinders: [vertices, normals].
static var _unit_box: Array[PackedVector3Array] = []
static var _unit_cylinders := {}

## With skip, the batch takes no shape: the main meshes of a house that the
## game builds again near the camera are in the merged meshes of its side
## (DataLots, report 0032, D-0032-02).
var skip := false
## With no uv, the meshes have none (the materials of the houses use none).
var with_uv := true
## material key -> Shapes
var _shapes: Dictionary = {}


func _of(key: String) -> Shapes:
	if not _shapes.has(key):
		_shapes[key] = Shapes.new()
	return _shapes[key]


## True when no shape uses the material key.
func is_empty(key: String) -> bool:
	return not _shapes.has(key)


## The material keys with a shape.
func keys() -> Array:
	return _shapes.keys()


## Gives the arrays of the materials (key -> Shapes), and keeps no shape.
func take() -> Dictionary:
	var out := _shapes
	_shapes = {}
	return out


## A box with the center and the size, turned by the basis.
func box(key: String, size: Vector3, center: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	if skip:
		return
	if _unit_box.is_empty():
		_make_unit_box()
	_of(key).add(Transform3D(basis.scaled_local(size), center) * _unit_box[0],
			_unit_box[1] if basis == Basis.IDENTITY else Transform3D(basis, Vector3.ZERO) * _unit_box[1], color)


## A quad with four corners in counterclockwise order, seen from the front.
func quad(key: String, points: Array[Vector3], color: Color) -> void:
	if skip:
		return
	_quad(key, points, (points[1] - points[0]).cross(points[2] - points[0]).normalized(), color)


## An upright cylinder (or a cylinder along the basis Y axis).
func cylinder(key: String, radius: float, height: float, center: Vector3, color: Color, segments := 10,
		basis := Basis.IDENTITY, caps := true) -> void:
	if skip:
		return
	var id := segments * 2 + int(caps)
	if not _unit_cylinders.has(id):
		_unit_cylinders[id] = _make_unit_cylinder(segments, caps)
	var unit: Array[PackedVector3Array] = _unit_cylinders[id]
	_of(key).add(Transform3D(basis.scaled_local(Vector3(radius, height, radius)), center) * unit[0],
			unit[1] if basis == Basis.IDENTITY else Transform3D(basis, Vector3.ZERO) * unit[1], color)


## A tube along a line of points (for example a sagging cable).
func tube(key: String, line: PackedVector3Array, radius: float, color: Color, segments := 4) -> void:
	if skip:
		return
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var axis := (b - a).normalized()
		var side := axis.cross(Vector3.UP)
		if side.length() < 0.01:
			side = axis.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(axis).normalized()
		for s in segments:
			var a0 := TAU * s / segments
			var a1 := TAU * (s + 1) / segments
			var d0 := side * cos(a0) + up * sin(a0)
			var d1 := side * cos(a1) + up * sin(a1)
			var points: Array[Vector3] = [a + d0 * radius, b + d0 * radius, b + d1 * radius, a + d1 * radius]
			_quad(key, points, ((d0 + d1) / 2.0).normalized(), color)


func _quad(key: String, points: Array[Vector3], normal: Vector3, color: Color) -> void:
	var normals := PackedVector3Array()
	normals.resize(6)
	normals.fill(normal)
	_of(key).add(PackedVector3Array([points[0], points[2], points[1], points[0], points[3], points[2]]), normals, color)


static func _make_unit_box() -> void:
	var h := 0.5
	# Each face: the normal, then the four corners in the order of a quad.
	var faces := [
		[Vector3(0, 0, 1), [Vector3(-h, -h, h), Vector3(h, -h, h), Vector3(h, h, h), Vector3(-h, h, h)]],
		[Vector3(0, 0, -1), [Vector3(h, -h, -h), Vector3(-h, -h, -h), Vector3(-h, h, -h), Vector3(h, h, -h)]],
		[Vector3(1, 0, 0), [Vector3(h, -h, h), Vector3(h, -h, -h), Vector3(h, h, -h), Vector3(h, h, h)]],
		[Vector3(-1, 0, 0), [Vector3(-h, -h, -h), Vector3(-h, -h, h), Vector3(-h, h, h), Vector3(-h, h, -h)]],
		[Vector3(0, 1, 0), [Vector3(-h, h, h), Vector3(h, h, h), Vector3(h, h, -h), Vector3(-h, h, -h)]],
		[Vector3(0, -1, 0), [Vector3(-h, -h, -h), Vector3(h, -h, -h), Vector3(h, -h, h), Vector3(-h, -h, h)]],
	]
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for face: Array in faces:
		for i in QUAD:
			points.append(face[1][i])
			normals.append(face[0])
	_unit_box = [points, normals]


## A cylinder with the radius 1 and the height 1 round its center.
static func _make_unit_cylinder(segments: int, caps: bool) -> Array[PackedVector3Array]:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var half := Vector3(0, 0.5, 0)
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var corners: Array[Vector3] = [d1 - half, d0 - half, d0 + half, d1 + half]
		for k in QUAD:
			points.append(corners[k])
			normals.append(((d0 + d1) / 2.0).normalized())
		if caps:
			points.append_array([half, corners[2], corners[3], -half, corners[0], corners[1]])
			normals.append_array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN])
	return [points, normals]


## Makes one MeshInstance3D for each material key and adds it to the parent.
## Returns them by key. The batch keeps no shape after it: report 0032,
## D-0032-02, each house kept its SurfaceTools, 485 MB for the 538 houses of
## the data at Ba Cu.
func commit(parent: Node3D, materials: Dictionary, prefix := "Batch") -> Dictionary:
	var result := {}
	var all := take()
	for key: String in all:
		var shapes: Shapes = all[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = shapes.vertex
		arrays[Mesh.ARRAY_NORMAL] = shapes.normal
		arrays[Mesh.ARRAY_COLOR] = shapes.color
		if with_uv:
			var uv := PackedVector2Array()
			uv.resize(shapes.vertex.size())
			for i in uv.size():
				var p := shapes.vertex[i]
				uv[i] = Vector2(p.x + p.z, p.y)
			arrays[Mesh.ARRAY_TEX_UV] = uv
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var instance := MeshInstance3D.new()
		instance.name = "%s_%s" % [prefix, key]
		instance.mesh = mesh
		if materials.has(key):
			instance.material_override = materials[key]
		parent.add_child(instance)
		result[key] = instance
	return result
