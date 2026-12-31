extends RefCounted
# A trial, not for main: the same Cub and xích lô on Lê Lợi, as they are now and with the finishing step.
# phase: --renderer=compatibility --world=vung_tau --start=le_loi --start-time=09:00 --quality=low --traffic=off --shade=on
# phase: --renderer=forward_plus --world=vung_tau --start=le_loi --start-time=09:00 --quality=medium --traffic=off --shade=on

const AT := Vector2(41.45, -1141.41)
const ALONG := Vector2(-0.172, 0.985)


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	await d.wait_ground(200.0)
	d.hold_clock()
	var side := Vector2(-ALONG.y, ALONG.x)
	var best := AT
	var eye := Vector3(AT.x, 0.0, AT.y)
	w.prepare_at(eye, VungTau.ground_detail.mid)
	w.town.prepare_at(eye, TownField.range_end)
	await d.wait_frames(5)
	var y := func(p: Vector2) -> float: return w.ground_height(p.x, p.y)
	var put := func(node: Node3D, along: float, across: float, turn: float) -> void:
		var p := best + ALONG * along + side * across
		w.add_child(node)
		node.global_position = Vector3(p.x, y.call(p) + 0.02, p.y)
		node.rotation.y = atan2(ALONG.x, ALONG.y) + turn
		for mesh: Node in node.find_children("*", "MeshInstance3D", true, false) + [node]:
			if mesh is MeshInstance3D:
				(mesh as MeshInstance3D).layers |= SunShade.LAYER
				(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var old_x := MeshInstance3D.new()
	old_x.mesh = WideModel.of("xich_lo").body
	var old_c := WorldModel.make("cub_50", Color("#7a1f1c"))
	var new_x := (load("res://trial/xich_lo.glb") as PackedScene).instantiate() as Node3D
	var new_c := (load("res://trial/cub.glb") as PackedScene).instantiate() as Node3D
	put.call(old_x, 0.0, 0.0, 0.0)
	put.call(new_x, 0.0, 0.0, PI)
	put.call(old_c, 2.6, 0.1, 0.35)
	put.call(new_c, 2.6, 0.1, 0.35)
	var views := {
		"both": [3.6, 3.4, 1.55, 1.0, 0.0, 0.62],
		"xich_lo": [2.2, 2.1, 1.45, 0.1, 0.0, 0.72],
		"cub": [4.3, 1.5, 1.2, 2.6, 0.1, 0.55],
		"other": [3.6, -3.2, 1.55, 1.0, 0.0, 0.62],
	}
	for id: String in views:
		var v: Array = views[id]
		var a := best + ALONG * float(v[0]) + side * float(v[1])
		var b := best + ALONG * float(v[3]) + side * float(v[4])
		await d.fly_to(Vector3(a.x, y.call(a) + v[2], a.y), Vector3(b.x, y.call(b) + v[5], b.y))
		await d.wait_ground(120.0)
		w.sun_shade.prepare_at(Vector3(a.x, y.call(a) + v[2], a.y))
		for kind: String in ["now", "finished"]:
			for n: Node3D in [old_x, old_c]:
				n.visible = kind == "now"
			for n: Node3D in [new_x, new_c]:
				n.visible = kind == "finished"
			await d.wait_frames(10)
			await d.screenshot("%s_%s" % [id, kind])
	d.fly_end()
