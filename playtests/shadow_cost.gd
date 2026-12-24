extends RefCounted
# A trial, not for main: what the sun shadow costs on Low with the renderer of the web, for each kind of thing
# that casts it (plan 0037, section 3). Each view is measured with no shadow, with one kind of caster at a time, and with all.
# phase: --world=vung_tau --start=bai_truoc --start-time=14:00 --quality=low --traffic=off --renderer=compatibility
const VIEWS := [{"id": "bai_truoc", "eye": [-36, -246], "to": [-10, -300]}, {"id": "tcd", "eye": [1218.4, -1309.3], "to": [1234.7, -1334.5]}, {"id": "le_loi", "eye": [52, -1200], "to": [62, -1185]}, {"id": "ba_cu", "eye": [426, -761], "to": [450, -790]}]
const KINDS := {"boxes": "town_field", "fronts": "town_fronts", "trees": "tree_field", "ground": "vung_tau", "other": ""}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	await d.wait_ground(200.0)
	d.hold_clock()
	for v: Dictionary in VIEWS:
		var eye := Vector3(v.eye[0], 0.0, v.eye[1])
		var to := Vector3(v.to[0], 0.0, v.to[1])
		w.prepare_at(eye, VungTau.ground_detail.mid)
		w.town.prepare_at(eye, TownField.range_end)
		eye.y = w.ground_height(eye.x, eye.z) + 1.7
		to.y = w.ground_height(to.x, to.z) + 2.4
		await d.fly_to(eye, to)
		await d.wait_ground(120.0)
		await d.wait_seconds(1.5)
		w.update_time(840, GameState.day)
		var nodes := {}
		for kind: String in KINDS:
			nodes[kind] = []
		for n: Node in w.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				continue
			nodes[_kind(g)].append([g, g.cast_shadow, g.visible])
		for only: String in ["none", "boxes", "fronts", "trees", "ground", "other", "all"]:
			w.sun.shadow_enabled = only != "none"
			for kind: String in nodes:
				for e: Array in nodes[kind]:
					if not is_instance_valid(e[0]):
						continue
					var on: bool = only == "all" or only == kind
					var g := e[0] as GeometryInstance3D
					if int(e[1]) == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
						g.visible = on and bool(e[2])
					else:
						g.cast_shadow = (int(e[1]) if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) as GeometryInstance3D.ShadowCastingSetting
			await d.wait_frames(4)
			var t := Time.get_ticks_usec()
			await d.wait_frames(6)
			print("COST %s %s: %.0f ms, draws %d, triangles %d, casters %d" % [v.id, only, (Time.get_ticks_usec() - t) / 6000.0,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
					nodes[only].size() if nodes.has(only) else 0])
		await _parts(d, w, str(v.id))
		await d.screenshot(str(v.id))
	d.fly_end()


## What each kind of thing draws, with no shadow: the frame with it less the frame with it hidden.
func _parts(d: PlaytestDriver, w: VungTau, id: String) -> void:
	w.sun.shadow_enabled = false
	await d.wait_frames(4)
	var groups := {}
	for n: Node in w.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var name := _owner_name(g)
		if not groups.has(name):
			groups[name] = []
		groups[name].append(g)
	for name: String in groups:
		var before := _count()
		for g: GeometryInstance3D in groups[name]:
			if is_instance_valid(g):
				g.visible = false
		await d.wait_frames(3)
		var after := _count()
		for g: GeometryInstance3D in groups[name]:
			if is_instance_valid(g):
				g.visible = true
		await d.wait_frames(3)
		if before[1] - after[1] > 1500:
			print("PART %s %s: draws %d, triangles %d" % [id, name, before[0] - after[0], before[1] - after[1]])


func _count() -> Array[int]:
	return [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]


func _owner_name(n: Node) -> String:
	var p := n
	while p != null:
		var s := p.get_script() as Script
		if s != null and s.resource_path.get_file().get_basename() != "":
			return s.resource_path.get_file().get_basename() + "/" + str(p.name).left(18)
		p = p.get_parent()
	return "none"


## The kind of a thing: the script of the nearest parent that has one.
func _kind(n: Node) -> String:
	var p := n
	while p != null:
		var s := p.get_script() as Script
		if s != null:
			for kind: String in KINDS:
				if KINDS[kind] != "" and s.resource_path.get_file().get_basename() == str(KINDS[kind]):
					return kind
			return "other"
		p = p.get_parent()
	return "other"
