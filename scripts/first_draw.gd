class_name FirstDraw
extends RefCounted
## D-0035-19 and plan 0036, step 4: the browser compiles a shader at its first use, and that
## takes 0.1 s to 0.3 s for each kind of material. The things that come after "can move" (the
## traffic, the parked motorbikes) ask here before a new kind draws. All of them together
## have one new kind in a frame.

static var _kinds := {}
static var _frame := -1


## True when a thing with this kind of material can draw in this frame. When false, ask again
## in the next frame.
static func may_draw(kind: String) -> bool:
	if _kinds.has(kind):
		return true
	var now := Engine.get_process_frames()
	if now == _frame:
		return false
	_frame = now
	_kinds[kind] = true
	return true


## True when a kind drew already.
static func has(kind: String) -> bool:
	return _kinds.has(kind)


## The kind of the materials of a mesh: two meshes of one kind have the same shaders.
static func kind_of(mesh: Mesh) -> String:
	var kinds := PackedStringArray()
	for s in mesh.get_surface_count():
		var material := mesh.surface_get_material(s)
		if material is BaseMaterial3D:
			var m := material as BaseMaterial3D
			kinds.append("%d %d %d %s %s %s %s" % [m.transparency, m.cull_mode, m.shading_mode,
					m.vertex_color_use_as_albedo, m.normal_enabled, m.emission_enabled, m.albedo_texture != null])
		elif material is ShaderMaterial:
			kinds.append(str((material as ShaderMaterial).shader.get_instance_id()))
	return "|".join(kinds)


## Forgets all the kinds (a unit test).
static func clear() -> void:
	_kinds = {}
	_frame = -1
