extends RefCounted
# PT-103 hidden_parts. Plan 0037, step 1 (R1): in a street, the world does not draw the
# ground and the town that the houses hide (HiddenParts). At points of eight
# streets and four alleys, the picture with the table is the same as the picture with
# all the parts. The game time stands still and the trees and the people do not show, so
# only the hidden parts can change it. The shade of the sun is off: the depth of its map
# fits the parts that show, so its edges move.
# sizes: 640x360
# phase: --world=vung_tau --start=ba_cu --start-time=14:00 --quality=low --traffic=off --shade=off --part=0
# phase: --world=vung_tau --start=ba_cu --start-time=14:00 --quality=low --traffic=off --shade=off --part=1
# phase: --world=vung_tau --start=ba_cu --start-time=14:00 --quality=low --traffic=off --shade=off --part=2
# phase: --world=vung_tau --start=ba_cu --start-time=14:00 --quality=low --traffic=off --shade=off --part=3
# phase: --world=vung_tau --start=ba_cu --start-time=14:00 --quality=low --traffic=off --shade=off --part=4
# phase: --world=vung_tau --start=ba_cu --start-time=14:00 --quality=low --traffic=off --shade=off --part=5

## [street, x, z, x and z of a point that the view looks to] (points of roads.json).
const POINTS := [
	["Lê Lợi", 26.5, -362.5, 26.6, -358.5],
	["Ba Cu", 237.9, -641.3, 234.6, -639.2],
	["Trương Công Định", 84.9, 207.3, 87.8, 209.3],
	["Quang Trung", 101.2, 110.8, 100.6, 114.2],
	["Trần Hưng Đạo", 412.6, 212.7, 412.0, 215.5],
	["Nguyễn An Ninh", 1681.4, -2446.8, 1678.0, -2448.4],
	["Lê Hồng Phong", 1369.3, -1094.0, 1371.0, -1092.8],
	["Hoàng Hoa Thám", 1060.6, 448.2, 1063.7, 448.9],
	["hẻm", 263.6, -482.8, 264.8, -479.1],
	["hẻm", 636.7, -722.1, 639.1, -719.6],
	["hẻm", 964.2, -1249.0, 961.9, -1252.0],
	["hẻm", 599.2, -728.7, 597.9, -732.4],
]
## The pixels that can change: the edges far away.
const MOST_PIXELS := 40
const STEP := 0.06
## The game time almost stands still in the pictures: the limit of the time of a test divides by it (Playtest).
const STILL := 0.001


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null and w.hidden != null, "the world has the table of the hidden parts"):
		return
	await d.wait_ground()
	await d.wait_showcase()
	d.hold_clock()
	# No trees, no people, and no parked scooters: they move or they come later, and they can hide a
	# missing part.
	w.trees.visible = false
	if w.town.people:
		w.town.people.visible = false
	if w.town.scooters:
		w.town.scooters.visible = false
	var part := int(GameState.arg_value("part"))
	var saved := 0
	var pictures := 0
	for i in range(part, POINTS.size(), 6):
		var p: Array = POINTS[i]
		var at := Vector3(p[1], 0.0, p[2])
		var to := Vector3(p[3], 0.0, p[4])
		w.prepare_at(at, VungTau.ground_detail.mid)
		w.town.prepare_at(at, TownField.range_end)
		at.y = w.ground_height(at.x, at.z) + 1.6
		var along := (Vector3(to.x, at.y, to.z) - at).normalized()
		for turn: float in [0.0, 130.0]:
			w.hidden.on = true
			await d.fly_to(at, at + along.rotated(Vector3.UP, deg_to_rad(turn)) * 20.0)
			await d.wait_ground(60.0)
			for person in d.main().get_tree().get_nodes_in_group(WorldModel.PEOPLE):
				(person as Node3D).visible = false
			Engine.time_scale = STILL
			var with_table := await _picture(d)
			var less := _triangles()
			w.hidden.on = false
			await d.wait_ground(60.0)
			var with_all := await _picture(d)
			var all := _triangles()
			var other := _other_pixels(with_table, with_all)
			var name := "%s %.0f, %.0f, turn %.0f" % [p[0], at.x, at.z, turn]
			if other > MOST_PIXELS:
				# A part of the town can come between the two pictures, on a slow computer. A part that the table hides by mistake is
				# also not there in the next picture. CI run 52725307818 (2026-12-30): the first picture had 52 triangles less than in
				# each other run, and 43 other pixels.
				w.hidden.on = true
				await d.wait_ground(60.0)
				with_table = await _picture(d)
				d.step("%s: %d other pixels, and %d triangles; the next picture has %d triangles" % [name, other, less, _triangles()])
				less = _triangles()
				other = _other_pixels(with_table, with_all)
			Engine.time_scale = 1.0
			print("hidden_parts: %s: %d pixels, %d triangles in place of %d" % [name, other, less, all])
			if not d.expect(other <= MOST_PIXELS, "%s: the picture is the same without the hidden parts: %d other pixels" % [name, other]):
				with_table.save_png(d.out_dir.path_join("%d_%d_with_table.png" % [i, turn]))
				with_all.save_png(d.out_dir.path_join("%d_%d_with_all.png" % [i, turn]))
			saved += all - less
			pictures += 1
	if part == 0:
		_look_at_heights(d, w)
	d.fly_end()
	print("hidden_parts: %d pictures, %d triangles less in the middle" % [pictures, saved / maxi(pictures, 1)])
	d.expect(saved / maxi(pictures, 1) > 10000, "a street has at least 10 000 triangles less: %d" % (saved / maxi(pictures, 1)))
	await d.screenshot("last")


func _picture(d: PlaytestDriver) -> Image:
	await d.wait_frames(4)
	await RenderingServer.frame_post_draw
	return d.viewport().get_texture().get_image()


func _triangles() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)


## The pixels that have another color with all the parts. A row with the same bytes has none.
func _other_pixels(a: Image, b: Image) -> int:
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	var first := a.get_data()
	var second := b.get_data()
	var row := a.get_width() * 3
	var most := int(STEP * 255.0)
	var count := 0
	for y in a.get_height():
		var c := first.slice(y * row, (y + 1) * row)
		var e := second.slice(y * row, (y + 1) * row)
		if c == e:
			continue
		for x in range(0, row, 3):
			if absi(c[x] - e[x]) + absi(c[x + 1] - e[x + 1]) + absi(c[x + 2] - e[x + 2]) > most:
				count += 1
	return count


## The still parts of the showcase that can hide are at most 2 m above the ground: the table knows no higher thing there.
func _look_at_heights(d: PlaytestDriver, w: VungTau) -> void:
	var high := []
	var parts := 0
	for node in w.showcase.still_parts():
		if not node is MeshInstance3D:
			continue
		parts += 1
		for p: Vector3 in (node as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if p.y - w.ground_height(p.x, p.z) > Showcase.STILL_HEIGHT:
				high.append("%s at %s" % [node.name, p])
				break
	d.expect(parts > 20 and high.is_empty(), "%d parts of the showcase can hide, and none is higher than %.0f m: %s" % [parts, Showcase.STILL_HEIGHT, high])
