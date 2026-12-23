class_name SpikeFacade
extends Node3D
## A trial for plan 0036 (the whole town with fronts). Not for main.
##
## Far: each wall that faces a street (data/geo/build/town_fronts.json,
## tools/geo/spike_fronts.py) is cut into lots of about 4.8 m. Each lot is a quad
## with its paint, and shaders/spike_facade.gdshader paints its shop or gate, its
## windows, and its floor lines. The colors, the kind of the ground floor, and
## the kind of the upper floors come from the id of the building.
## Near (end_m): the same lot gets parts in relief from 11 shared meshes: one
## for the ground floor, one for each upper floor, and one for the roof. Each
## part is 1 x 1 m, and the instance gives it the width of the lot and the height
## of the floor. A cell of CELL m has one MultiMesh for each mesh.
## The walls and the parts use the same choice, so a house keeps its look when
## I come nearer.
const CELL := 48.0
const NAMES := ["g_shop", "g_shutter", "g_gate", "g_door", "u_balcony", "u_window", "u_loggia", "u_fins", "t_parapet", "t_canopy", "t_tank"]
const PAINTS := ["#E9DFC8", "#F1E3B4", "#D9E4E8", "#C9D9C4", "#EBD3C2", "#F4F1EA", "#E6C98F", "#B9CFDB", "#DDB9A4", "#EFE9DC", "#CFC7B8", "#F3D9A0"]
static var meshes: Array[Mesh] = []
static var material: ShaderMaterial
static var me: SpikeFacade
static var placed := 0
static var ms := 0.0
static var end_m := 60.0
var cells := {}
var live := {}

static func walls(ring: PackedVector2Array, hidden: Array, base: float, top: float, color: Color, verts: PackedVector3Array,
		normals: PackedVector3Array, colors: PackedColorArray, uv: PackedVector2Array, uv2: PackedVector2Array, foot_shade: float,
		fronts: Dictionary, seed_: int, out: Dictionary, tall: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var floors := maxi(1, roundi((top - base) / 3.4))
	var fh := (top - base) / floors
	for e in ring.size():
		var a := ring[e]
		var c := ring[(e + 1) % ring.size()]
		var bottom := maxf(base, float(hidden[e]) if e < hidden.size() else base)
		if bottom >= top - 0.05 or a.distance_to(c) < 0.05:
			continue
		var edge := c - a
		var len_m := edge.length()
		var normal := Vector3(-edge.y, 0.0, edge.x).normalized()
		var n := 1
		var front := fronts.has(e)
		if front:
			n = maxi(1, roundi(len_m / 4.8))
		var w := len_m / n
		for i in n:
			var p := a.lerp(c, float(i) / n)
			var q := a.lerp(c, float(i + 1) / n)
			var paint := color
			var v := -1.0
			var g := 1
			var u := 0
			if front:
				if n > 1 and floors < 8:
					paint = Color(PAINTS[rng.randi() % PAINTS.size()])
				g = (rng.randi() % 2) if fronts[e] == 1 else 1 + rng.randi() % 3
				u = rng.randi() % 4 if floors < 8 else 1
				v = fh + 10.0 * (g + 4 * u)
			var foot := paint * Color(foot_shade, foot_shade, foot_shade, 1.0) if bottom <= base + 0.05 and not front else paint
			for s: Array in [[p, bottom, foot, 1.0], [p, top, paint, 1.0], [q, top, paint, -1.0], [p, bottom, foot, 1.0], [q, top, paint, -1.0], [q, bottom, foot, -1.0]]:
				verts.append(Vector3(s[0].x, s[1], s[0].y))
				normals.append(normal)
				colors.append(s[2])
				uv.append(Vector2(s[3] * w * 0.5, s[1] - base) if front else Vector2(-1, -1))
				uv2.append(Vector2(w, v) if front else Vector2(-1, -1))
			if front and floors < 8 and not tall:
				var m := (p + q) * 0.5
				var key := Vector2i(floori(m.x / CELL), floori(m.y / CELL))
				if not out.has(key):
					out[key] = []
				(out[key] as Array).append([m, normal, w, base, fh, floors, g, u, rng.randi() % 3, paint])

static func show_cells(town: Node3D, more: Dictionary) -> void:
	if me == null or not is_instance_valid(me):
		me = SpikeFacade.new()
		town.add_child(me)
		_make_meshes()
	for key: Vector2i in more:
		if not me.cells.has(key):
			me.cells[key] = []
		(me.cells[key] as Array).append_array(more[key])

func _process(_d: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := Vector2(cam.global_position.x, cam.global_position.z)
	for key: Vector2i in cells:
		var mid := (Vector2(key) + Vector2(0.5, 0.5)) * CELL
		var d := mid.distance_to(eye)
		if d < end_m + 34.0 + 20.0 and not live.has(key):
			_place(key, mid)
		elif d > end_m + 34.0 + 50.0 and live.has(key):
			live[key].queue_free()
			live.erase(key)

func _place(key: Vector2i, mid: Vector2) -> void:
	var t := Time.get_ticks_usec()
	var buffers: Array = []
	for i in NAMES.size():
		buffers.append(PackedFloat32Array())
	for h: Array in cells[key]:
		var o: Vector2 = h[0]
		var nrm: Vector3 = h[1]
		var w: float = h[2]
		var fh: float = h[4]
		var x := Vector3.UP.cross(nrm) * w
		for f in int(h[5]):
			_add(buffers[h[6] if f == 0 else 4 + int(h[7])], x, fh, nrm, Vector3(o.x - mid.x, h[3] + f * fh, o.y - mid.y), h[9])
		_add(buffers[8 + int(h[8])], x, 1.0, nrm, Vector3(o.x - mid.x, h[3] + int(h[5]) * fh, o.y - mid.y), h[9])
		placed += 1
	var node := Node3D.new()
	node.position = Vector3(mid.x, 0, mid.y)
	for i in NAMES.size():
		var b: PackedFloat32Array = buffers[i]
		if b.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = meshes[i]
		mm.instance_count = b.size() / 16
		mm.buffer = b
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = material
		mi.visibility_range_end = end_m + 34.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	add_child(node)
	live[key] = node
	ms += (Time.get_ticks_usec() - t) / 1000.0

static func _add(b: PackedFloat32Array, x: Vector3, sy: float, z: Vector3, o: Vector3, c: Color) -> void:
	b.append_array(PackedFloat32Array([x.x, 0.0, z.x, o.x, x.y, sy, z.y, o.y, x.z, 0.0, z.z, o.z, c.r, c.g, c.b, 1.0]))

static func _make_meshes() -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/spike_module.gdshader")
	var P := Color(1, 1, 1, 1)
	var S := Color(0.8, 0.8, 0.8, 1)
	var W := Color(0.92, 0.92, 0.9, 0)
	var D := Color(0.17, 0.2, 0.23, 0)
	var M := Color(0.55, 0.57, 0.58, 0)
	var K := Color(0.2, 0.22, 0.24, 0)
	var G := Color(0.25, 0.42, 0.22, 0)
	# Each box: the middle (x of 1 lot width, y of 1 floor, z in m), the size, the color. Module: 1 x 1 x m.
	var bars := func(y0: float, y1: float, z: float, n: int, half: float) -> Array:
		var r := []
		for i in n:
			r.append([Vector3(-half + 2.0 * half * i / (n - 1), (y0 + y1) / 2, z), Vector3(0.008, y1 - y0, 0.03), K])
		return r
	var defs := {}
	var pil := [[Vector3(-0.475, 0.5, 0.06), Vector3(0.05, 1.0, 0.12), S], [Vector3(0.475, 0.5, 0.06), Vector3(0.05, 1.0, 0.12), S]]
	defs.g_shop = pil + [[Vector3(0, 0.9, 0.1), Vector3(0.92, 0.17, 0.12), Color(0.78, 0.2, 0.15, 0)], [Vector3(0, 0.79, 0.75), Vector3(0.94, 0.02, 1.4), Color(0.16, 0.42, 0.62, 0)],
		[Vector3(0, 0.75, 1.43), Vector3(0.94, 0.06, 0.03), Color(0.9, 0.9, 0.88, 0)], [Vector3(-0.28, 0.16, 0.45), Vector3(0.3, 0.3, 0.7), M], [Vector3(-0.28, 0.38, 0.45), Vector3(0.28, 0.12, 0.6), Color(0.85, 0.6, 0.2, 0)],
		[Vector3(0.3, 0.12, 0.35), Vector3(0.16, 0.22, 0.4), Color(0.75, 0.16, 0.14, 0)]]
	defs.g_shutter = pil + [[Vector3(0, 0.87, 0.14), Vector3(0.94, 0.1, 0.28), M], [Vector3(0, 0.98, 0.35), Vector3(1.0, 0.05, 0.7), S]]
	for i in 7:
		defs.g_shutter.append([Vector3(0, 0.08 + i * 0.11, 0.04), Vector3(0.88, 0.03, 0.05), M])
	defs.g_gate = pil + [[Vector3(0, 0.97, 0.5), Vector3(1.0, 0.05, 1.0), S], [Vector3(0, 0.8, 0.08), Vector3(0.9, 0.03, 0.05), K], [Vector3(0, 0.04, 0.08), Vector3(0.9, 0.03, 0.05), K]] + bars.call(0.05, 0.8, 0.08, 12, 0.43)
	defs.g_door = pil + [[Vector3(-0.2, 0.36, 0.04), Vector3(0.3, 0.72, 0.06), Color(0.4, 0.25, 0.15, 0)], [Vector3(0.24, 0.45, 0.03), Vector3(0.34, 0.4, 0.05), D], [Vector3(0, 0.84, 0.5), Vector3(0.96, 0.03, 1.0), Color(0.62, 0.3, 0.22, 0)], [Vector3(0.24, 0.1, 0.25), Vector3(0.3, 0.12, 0.35), G]]
	defs.u_balcony = [[Vector3(0, 0.02, 0.45), Vector3(0.96, 0.05, 0.9), S], [Vector3(0, 0.3, 0.88), Vector3(0.94, 0.018, 0.05), K], [Vector3(0, 0.36, 0.03), Vector3(0.38, 0.68, 0.05), W], [Vector3(-0.09, 0.36, 0.05), Vector3(0.16, 0.6, 0.05), D], [Vector3(0.09, 0.36, 0.05), Vector3(0.16, 0.6, 0.05), D],
		[Vector3(-0.46, 0.17, 0.45), Vector3(0.012, 0.28, 0.85), K], [Vector3(0.46, 0.17, 0.45), Vector3(0.012, 0.28, 0.85), K], [Vector3(0.36, 0.1, 0.7), Vector3(0.12, 0.14, 0.25), G]] + bars.call(0.04, 0.3, 0.88, 12, 0.46)
	defs.u_window = [[Vector3(0, 0.5, 0.03), Vector3(0.42, 0.48, 0.06), W], [Vector3(-0.1, 0.5, 0.05), Vector3(0.17, 0.42, 0.06), D], [Vector3(0.1, 0.5, 0.05), Vector3(0.17, 0.42, 0.06), D], [Vector3(0, 0.78, 0.2), Vector3(0.5, 0.03, 0.4), S], [Vector3(0.36, 0.3, 0.16), Vector3(0.17, 0.17, 0.3), W], [Vector3(0, 0.0, 0.05), Vector3(1.0, 0.05, 0.1), S]]
	defs.u_loggia = [[Vector3(0, 0.02, 0.5), Vector3(1.0, 0.06, 1.0), S], [Vector3(0, 0.16, 0.95), Vector3(1.0, 0.26, 0.1), P], [Vector3(-0.47, 0.5, 0.5), Vector3(0.05, 1.0, 1.0), P], [Vector3(0.47, 0.5, 0.5), Vector3(0.05, 1.0, 1.0), P], [Vector3(0, 0.36, 0.03), Vector3(0.8, 0.68, 0.04), D], [Vector3(0, 0.36, 0.05), Vector3(0.02, 0.68, 0.04), W], [Vector3(-0.2, 0.32, 0.9), Vector3(0.4, 0.08, 0.2), G]]
	defs.u_fins = [[Vector3(0, 0.45, 0.03), Vector3(0.5, 0.62, 0.05), D], [Vector3(0, 0.0, 0.1), Vector3(1.0, 0.06, 0.2), W]]
	for i in 6:
		defs.u_fins.append([Vector3(-0.4 + 0.16 * i, 0.5, 0.15), Vector3(0.03, 0.95, 0.3), W])
	defs.t_parapet = [[Vector3(0, 0.45, 0.0), Vector3(1.0, 0.9, 0.14), P], [Vector3(0, 0.93, 0.03), Vector3(1.02, 0.08, 0.24), S]]
	defs.t_canopy = [[Vector3(0, 0.45, 0.05), Vector3(0.96, 0.03, 0.04), K], [Vector3(0, 0.9, 0.05), Vector3(0.96, 0.03, 0.04), K], [Vector3(-0.45, 1.2, -0.1), Vector3(0.015, 2.4, 0.06), M], [Vector3(0.45, 1.2, -0.1), Vector3(0.015, 2.4, 0.06), M], [Vector3(0, 2.42, -1.8), Vector3(1.0, 0.05, 4.2), Color(0.3, 0.42, 0.5, 0)]] + bars.call(0.0, 0.9, 0.05, 10, 0.45)
	defs.t_tank = [[Vector3(0, 0.45, 0.0), Vector3(1.0, 0.9, 0.14), P], [Vector3(0.1, 1.9, -3.0), Vector3(0.34, 1.1, 1.1), Color(0.78, 0.8, 0.82, 0)], [Vector3(0.1, 0.7, -3.0), Vector3(0.3, 1.3, 1.0), K]]
	meshes.clear()
	for name_: String in NAMES:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for bx: Array in defs[name_]:
			_box(st, bx[0], bx[1], bx[2])
		meshes.append(st.commit())
		print("SPIKE mesh %s: %d triangles" % [name_, (defs[name_] as Array).size() * 10])

static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	# No back face (at the wall).
	for f: Array in [[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)], [Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)]]:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var q := []
		for k: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
			q.append(c + (n + u * k.x + v * k.y) * h)
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(q[i])
