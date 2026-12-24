class_name TrialCorner
extends Node3D
## A trial of the look: a small quán cóc on the sidewalk under the trees.
## All its things are one mesh with vertex colors.

var _st := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()


static func make(at: Vector3, turn: float) -> TrialCorner:
	var node := TrialCorner.new()
	node.position = at
	node.rotation.y = turn
	node._build()
	return node


func _build() -> void:
	_rng.seed = 2019
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var red := Color("#B3261E")
	var blue := Color("#1F5FA8")
	var green := Color("#2F7D4F")
	# The table of the drinks, and the low tables with their stools.
	_table(Vector3(0, 0, 0), 0.62, 0.42, Color("#A9AEB2"))
	_glass(Vector3(-0.14, 0.44, 0.1), Color("#B9803A"), 0.13, 0.034)
	_phin(Vector3(0.12, 0.44, 0.02))
	_glass(Vector3(0.2, 0.44, 0.2), Color("#C58F45"), 0.13, 0.034)
	_paper(Vector3(-0.1, 0.443, -0.14), 0.3)
	_stool(Vector3(-0.66, 0, 0.1), red, 0.1, 0.52)
	for s: Array in [[Vector3(0.6, 0, 0.18), blue], [Vector3(0.08, 0, 0.66), red], [Vector3(0.1, 0, -0.68), green]]:
		_stool(s[0], s[1], _rng.randf_range(-0.4, 0.4))
	var b := Vector3(-1.75, 0, 1.25)
	_table(b, 0.56, 0.42, Color("#8D2A22"))
	_glass(b + Vector3(0.08, 0.44, 0.06), Color("#C58F45"), 0.13, 0.034)
	_glass(b + Vector3(-0.12, 0.44, -0.1), Color("#5A3216"), 0.1, 0.036)
	_stool(b + Vector3(0.6, 0, -0.1), blue, 0.0, 0.52)
	for s: Array in [[Vector3(-0.58, 0, 0.05), blue], [Vector3(0.05, 0, 0.6), red]]:
		_stool(b + s[0], s[1], _rng.randf_range(-0.4, 0.4))
	# A stack of stools.
	for i in 5:
		_stool(Vector3(0.62, 0.075 * i, 1.72), red if i % 2 == 0 else blue, 0.1 * i)
	# The counter: a cabinet with a glass front, a jar, the thermos, the ice box.
	var c := Vector3(0.62, 0, 2.55)
	_box(c + Vector3(0, 0.36, 0), Vector3(0.95, 0.72, 0.48), Color("#7B4A28"))
	_box(c + Vector3(0, 0.36, -0.245), Vector3(0.86, 0.6, 0.01), Color("#5C351B"))
	_box(c + Vector3(0, 0.735, 0), Vector3(1.02, 0.03, 0.54), Color("#9A6238"))
	_box(c + Vector3(-0.2, 0.93, 0.02), Vector3(0.48, 0.36, 0.34), Color("#8FA3A6"))
	for k in 3:
		for j in 5:
			_box(c + Vector3(-0.38 + 0.09 * j, 0.8 + 0.115 * k, -0.155), Vector3(0.07, 0.09, 0.02),
					[Color("#C9302C"), Color("#E9E4D4"), Color("#2B5C9E"), Color("#D9A12B")][_rng.randi() % 4])
	_lathe(c + Vector3(0.24, 0.75, 0.05), [[0.0, 0.0], [0.075, 0.0], [0.08, 0.2], [0.07, 0.27], [0.045, 0.31], [0.045, 0.35], [0.0, 0.35]], Color("#C33A32"))
	_lathe(c + Vector3(0.4, 0.75, -0.06), [[0.0, 0.0], [0.06, 0.0], [0.065, 0.14], [0.05, 0.17], [0.055, 0.19], [0.0, 0.19]], Color("#D8C48E"))
	_box(Vector3(-0.28, 0.2, 2.5), Vector3(0.52, 0.4, 0.36), Color("#2E6DA8"))
	_box(Vector3(-0.28, 0.43, 2.5), Vector3(0.56, 0.06, 0.4), Color("#E6E6E0"))
	# The umbrella.
	_umbrella(Vector3(0.35, 0, 0.95), 1.5, 2.35)
	# The hoa giấy in its pot, and pots of vạn thọ for Tết.
	_mai(Vector3(-1.75, 0, -2.35))
	for p: Vector3 in [Vector3(-1.2, 0, -2.75), Vector3(-1.62, 0, -2.95), Vector3(-2.2, 0, -2.75), Vector3(1.2, 0, 2.2)]:
		_flower_pot(p)
	_sandals(Vector3(-0.95, 0, -0.35), 0.5)
	_broom(Vector3(1.28, 0, 2.75))
	var mesh := _st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.55
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	add_child(node)
	print("LOOK corner: %d triangles" % (mesh.surface_get_array_len(0) / 3))


func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	for p: Vector3 in [a, b, c]:
		_st.set_normal(n)
		_st.set_color(color)
		_st.add_vertex(p)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, normal := Vector3.ZERO) -> void:
	var n := normal if normal != Vector3.ZERO else (c - a).cross(b - a).normalized()
	_tri(a, b, c, n, color)
	_tri(a, c, d, n, color)


func _box(m: Vector3, s: Vector3, color: Color, basis_ := Basis.IDENTITY) -> void:
	var h := s * 0.5
	for f: Array in [[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD], [Vector3.RIGHT, Vector3.BACK, Vector3.UP],
			[Vector3.LEFT, Vector3.FORWARD, Vector3.UP], [Vector3.BACK, Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]:
		var o: Vector3 = f[0] * h
		var u: Vector3 = f[1] * h
		var v: Vector3 = f[2] * h
		_quad(m + basis_ * (o - u - v), m + basis_ * (o - u + v), m + basis_ * (o + u + v), m + basis_ * (o + u - v), color, basis_ * (f[0] as Vector3))


## A body of rotation. profile: [[radius, height], ...]
func _lathe(m: Vector3, profile: Array, color: Color, sides := 12, color2 := Color(0, 0, 0, 0)) -> void:
	for i in profile.size() - 1:
		var r0: float = profile[i][0]
		var y0: float = profile[i][1]
		var r1: float = profile[i + 1][0]
		var y1: float = profile[i + 1][1]
		var slope := Vector2(y1 - y0, r0 - r1).normalized()
		for k in sides:
			var a := TAU * k / sides
			var b := TAU * (k + 1) / sides
			var da := Vector3(cos(a), 0, sin(a))
			var db := Vector3(cos(b), 0, sin(b))
			var col := color2 if color2.a > 0.0 and k % 2 == 1 else color
			var pts := [m + da * r0 + Vector3.UP * y0, m + da * r1 + Vector3.UP * y1, m + db * r1 + Vector3.UP * y1, m + db * r0 + Vector3.UP * y0]
			var na := (da * slope.x + Vector3.UP * slope.y).normalized()
			var nb := (db * slope.x + Vector3.UP * slope.y).normalized()
			for t: Array in [[0, na], [1, na], [2, nb], [0, na], [2, nb], [3, nb]]:
				_st.set_normal(t[1])
				_st.set_color(col)
				_st.add_vertex(pts[t[0]])


func _tube(a: Vector3, b: Vector3, r0: float, r1: float, color: Color, sides := 5) -> void:
	var dir := (b - a).normalized()
	var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := dir.cross(u)
	for k in sides:
		var p := TAU * k / sides
		var q := TAU * (k + 1) / sides
		var dp := u * cos(p) + v * sin(p)
		var dq := u * cos(q) + v * sin(q)
		for t: Array in [[a + dp * r0, dp], [b + dp * r1, dp], [b + dq * r1, dq], [a + dp * r0, dp], [b + dq * r1, dq], [a + dq * r0, dq]]:
			_st.set_normal(t[1])
			_st.set_color(color)
			_st.add_vertex(t[0])


## The low plastic stool (ghế nhựa lùn): 28 cm high, legs that go out.
func _stool(at: Vector3, color: Color, turn: float, high := 0.28) -> void:
	var up := high - 0.28
	var floor_at := at
	at.y += up
	var r := Basis(Vector3.UP, turn)
	var worn := color.lerp(Color("#C9BFAE"), _rng.randf_range(0.0, 0.14))
	_box(at + Vector3(0, 0.268, 0), Vector3(0.25, 0.024, 0.25), worn, r)
	_box(at + Vector3(0, 0.245, 0), Vector3(0.27, 0.03, 0.27), worn.darkened(0.08), r)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var top := at + r * Vector3(0.105 * x, 0.24, 0.105 * z)
			var foot := floor_at + r * Vector3((0.15 + up * 0.1) * x, 0.0, (0.15 + up * 0.1) * z)
			_tube(top, foot, 0.034, 0.024, worn.darkened(0.12), 4)
	for s: Array in [[Vector3(1, 0, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 0, 1)], [Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, 0, -1), Vector3(1, 0, 0)]]:
		_box(at + r * (s[0] * 0.128 + Vector3.UP * 0.2), (s[1] as Vector3) * 0.2 + (s[0] as Vector3).abs() * 0.012 + Vector3.UP * 0.07, worn.darkened(0.15), r)


func _table(at: Vector3, side: float, high: float, color: Color) -> void:
	_box(at + Vector3(0, high, 0), Vector3(side, 0.025, side), color)
	_box(at + Vector3(0, high - 0.025, 0), Vector3(side - 0.04, 0.03, side - 0.04), color.darkened(0.35))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_tube(at + Vector3(x, 0, z) * (side * 0.36) + Vector3.UP * high, at + Vector3(x, 0, z) * (side * 0.45), 0.013, 0.013, Color("#7C8082"))


func _glass(at: Vector3, drink: Color, high: float, r: float) -> void:
	_lathe(at, [[0.0, 0.0], [r * 0.8, 0.0], [r, high * 0.78]], drink, 10)
	_lathe(at, [[r, high * 0.78], [r * 1.03, high]], Color("#D7DEDC"), 10)
	_lathe(at + Vector3.UP * high * 0.78, [[r, 0.0], [0.0, 0.0]], drink.lightened(0.25), 10)
	_box(at + Vector3(0.006, high * 0.8, 0.004), Vector3(0.028, 0.026, 0.026), Color("#E9F0EF"), Basis(Vector3(1, 1, 0).normalized(), 0.7))
	_tube(at + Vector3(0.01, high * 0.6, 0), at + Vector3(0.03, high * 1.45, 0.01), 0.003, 0.003, Color("#E4E4DE"), 4)


func _phin(at: Vector3) -> void:
	_lathe(at, [[0.0, 0.0], [0.028, 0.0], [0.034, 0.075]], Color("#3B1E0D"), 10)
	_lathe(at, [[0.0, 0.002], [0.029, 0.002], [0.031, 0.022]], Color("#E7D6B0"), 10)
	_lathe(at + Vector3.UP * 0.078, [[0.045, 0.0], [0.045, 0.005], [0.032, 0.008], [0.034, 0.055], [0.036, 0.058], [0.0, 0.066]], Color("#C6CACC"), 12)


func _paper(at: Vector3, turn: float) -> void:
	var r := Basis(Vector3.UP, turn)
	_box(at, Vector3(0.3, 0.006, 0.2), Color("#D9D3C1"), r)
	_box(at + r * Vector3(0, 0.004, -0.075), Vector3(0.24, 0.002, 0.022), Color("#8E1F1B"), r)
	for i in 4:
		_box(at + r * Vector3(-0.07 if i % 2 == 0 else 0.075, 0.004, -0.03 + 0.045 * (i / 2)), Vector3(0.12, 0.002, 0.034), Color("#8F8B80"), r)
	# The glasses of the reader.
	for x: float in [-0.028, 0.028]:
		for k in 8:
			var a := TAU * k / 8.0
			var b := TAU * (k + 1) / 8.0
			_tube(at + r * Vector3(x + cos(a) * 0.022, 0.012, 0.05 + sin(a) * 0.02), at + r * Vector3(x + cos(b) * 0.022, 0.012, 0.05 + sin(b) * 0.02), 0.002, 0.002, Color("#1B1B1D"), 3)


func _umbrella(at: Vector3, r: float, high: float) -> void:
	_lathe(at, [[0.0, 0.0], [0.24, 0.0], [0.24, 0.07], [0.05, 0.12], [0.0, 0.12]], Color("#7E7B73"), 12)
	_tube(at, at + Vector3.UP * (high + 0.35), 0.022, 0.018, Color("#B9BCBC"), 6)
	_lathe(at + Vector3.UP * high, [[r, 0.0], [r * 0.52, 0.27], [0.0, 0.42]], Color("#B23A2C"), 10, Color("#D9B24A"))
	_lathe(at + Vector3.UP * (high - 0.13), [[r * 1.0, 0.0], [r, 0.13]], Color("#9C3024"), 10, Color("#C49C3B"))


func _mai(at: Vector3) -> void:
	_lathe(at, [[0.0, 0.0], [0.2, 0.0], [0.31, 0.2], [0.36, 0.42], [0.39, 0.44], [0.39, 0.49], [0.33, 0.49]], Color("#2F6E73"), 16)
	_lathe(at + Vector3.UP * 0.46, [[0.34, 0.0], [0.0, 0.03]], Color("#4A3524"), 16)
	_branch(at + Vector3.UP * 0.45, Vector3(0.12, 1, 0.05).normalized(), 0.5, 0.05, 0)


func _branch(from: Vector3, dir: Vector3, long: float, r: float, level: int) -> void:
	var bend := Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.05, 0.25), _rng.randf_range(-0.35, 0.35))
	var mid := from + dir * long * 0.5
	var d2 := (dir + bend).normalized()
	var end := mid + d2 * long * 0.5
	_tube(from, mid, r, r * 0.85, Color("#5B4636"), 6)
	_tube(mid, end, r * 0.85, r * 0.65, Color("#5B4636"), 6)
	if level >= 2:
		for i in 13 if level == 3 else 6:
			var p := mid.lerp(end, _rng.randf()) + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.085
			_blossom(p)
	if level == 3:
		return
	for i in 3 if level > 0 else 4:
		var side := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.25, 0.9), _rng.randf_range(-1, 1)).normalized()
		_branch(mid.lerp(end, _rng.randf_range(0.2, 1.0)), (d2 * 0.55 + side).normalized(), long * 0.68, r * 0.55, level + 1)


func _blossom(p: Vector3) -> void:
	var n := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.0, 1), _rng.randf_range(-1, 1)).normalized()
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := n.cross(u)
	var size := _rng.randf_range(0.03, 0.05)
	var c := Color("#B81E63").lerp(Color("#E2508F"), _rng.randf())
	if _rng.randf() < 0.42:
		c = Color("#3E6B26").lerp(Color("#6E9A3C"), _rng.randf())
		size *= 1.25
	for k in 5:
		var a := TAU * k / 5.0
		var b := a + 0.95
		_tri(p, p + (u * cos(a) + v * sin(a)) * size, p + (u * cos(b) + v * sin(b)) * size, (n + Vector3.UP * 0.4).normalized(), c)


func _flower_pot(at: Vector3) -> void:
	_lathe(at, [[0.0, 0.0], [0.1, 0.0], [0.14, 0.2], [0.155, 0.21], [0.155, 0.235], [0.12, 0.235]], Color("#9B4F30"), 12)
	for i in 70:
		var a := _rng.randf() * TAU
		var h := _rng.randf()
		var p := at + Vector3(cos(a) * 0.17 * sqrt(1.0 - h * h * 0.8), 0.25 + h * 0.2, sin(a) * 0.17 * sqrt(1.0 - h * h * 0.8))
		var out := (p - at - Vector3.UP * 0.25).normalized()
		if i % 5 < 3:
			_tri(p, p + Vector3(_rng.randf_range(-0.05, 0.05), 0.03, 0.05), p + Vector3(0.05, _rng.randf_range(-0.03, 0.04), -0.02), out, Color("#3C6B2A").lightened(_rng.randf() * 0.15))
		else:
			_lathe(p, [[0.0, -0.01], [0.032, 0.006], [0.022, 0.026], [0.0, 0.03]], Color("#E8941A").lerp(Color("#F4C02A"), _rng.randf()), 6)


func _sandals(at: Vector3, turn: float) -> void:
	for x: float in [-0.06, 0.07]:
		var r := Basis(Vector3.UP, turn + x * 2.0)
		_box(at + Vector3(x, 0.012, x * 0.4), Vector3(0.085, 0.02, 0.23), Color("#3A5F7A"), r)
		_box(at + Vector3(x, 0.035, x * 0.4) + r * Vector3(0, 0, -0.04), Vector3(0.08, 0.02, 0.03), Color("#22384A"), r)


func _broom(at: Vector3) -> void:
	_tube(at + Vector3(0, 0.25, 0), at + Vector3(0.12, 1.15, 0.1), 0.012, 0.012, Color("#B79A63"), 5)
	for i in 9:
		_tube(at + Vector3(0, 0.3, 0), at + Vector3(-0.13 + 0.03 * i, 0.0, -0.05 + 0.02 * _rng.randf()), 0.012, 0.018, Color("#A8874C").darkened(_rng.randf() * 0.2), 4)
