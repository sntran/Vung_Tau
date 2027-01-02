extends RefCounted
# PT-114 finished_models (plan 0040, R2, R4, R9): the finished models in the street, near and far, in the sun and in the shade.
# Each run puts a Super Cub and a xích lô in an empty part of a street at 14:00, and it takes a picture of each at 2 m, 5 m, 15 m, and 40 m.
# The test fails when a surface has no picture, when a lamp is black, or when metal in the shade is blue.
# sizes: 1280x720
# phase: --renderer=compatibility --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=low --traffic=off --shade=on --at=sun
# phase: --renderer=compatibility --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=low --traffic=off --shade=on --at=shade
# phase: --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=medium --traffic=off --shade=on --at=sun
# phase: --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=medium --traffic=off --shade=on --at=shade

const TownRide := preload("res://playtests/town_ride.gd")
## The roads of the pictures: the eye goes back along the lane, so that nothing stands between it and the vehicle.
const PLACES := {
	"sun": [["Nguyễn Trãi", 140, 94], ["Nguyễn Trãi", 260, 122]],
	"shade": [["Lê Lợi", 11, -657], ["Lê Lợi", 31, -233]],
}
## The vehicle is this far along that way, and the eye goes back from there (m).
const AT_M := {"sun": 62.0, "shade": 129.0}
const DISTANCES: Array[float] = [2.0, 5.0, 15.0, 40.0]
## The front of a vehicle looks this far to the side of the eye (degrees).
const TURN := 38.0
## The least number of frames before a picture.
const LEAST_FRAMES := 10
const MIDDLE := {"cub_50": 0.55, "xich_lo": 0.72}
## At 2 m from a model, the eye is farther from a long one.
const MORE := {"cub_50": 0.1, "xich_lo": 0.6}
const PAINT := {"cub_50": Color("#2f5d4a"), "xich_lo": Color("#2f5480")}
## R4: the metal in the shade is grey: its b* is in this range. A lamp has at least this light (L*).
const GREY := Vector2(-8.0, 8.0)
const LAMP_LIGHT := 22.0

## Draws the metal of the near form in MARK, and the other things black.
const MASK := """shader_type spatial;
render_mode unshaded, cull_back;
#include "res://shaders/color_space.gdshaderinc"
#include "res://shaders/finished.gdshaderinc"
uniform sampler2D shine_picture;
void vertex() {
	#include "res://shaders/finished_vertex.gdshaderinc"
}
void fragment() { ALBEDO = vec3(1.0, 0.0, 1.0) * step(0.6, texture(shine_picture, UV).b); }
"""


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	await d.wait_ground(120.0)
	d.hold_clock()
	# The point in the middle of the screen would cover the vehicle at 40 m.
	d.main().center_dot.visible = false
	var id := GameState.arg_value("at")
	var route := TownRide.route_of(w, PLACES[id], false)
	var on_way := func(back: float) -> Vector3:
		var p := PlaytestDriver.route_point(route, float(AT_M[id]) - back)
		p.y = w.ground_height(p.x, p.z)
		return p
	var at: Vector3 = on_way.call(0.0)
	var to_eye: Vector3 = ((on_way.call(5.0) as Vector3) - at).normalized()
	var turned := Transform3D(Basis(Vector3.UP, atan2(to_eye.x, to_eye.z) + deg_to_rad(TURN)), at)
	w.prepare_at(at, VungTau.ground_detail.mid)
	w.town.prepare_at(at, TownField.range_end)
	await d.fly_to(at + to_eye * 5.0 + Vector3.UP * 1.6, at)
	await d.wait_ground(120.0)
	w.sun_shade.prepare_at(at)
	await d.wait_seconds(1.0)
	# The vehicles of the picture: a parked Cub in a row, and a xích lô with its driver in a view of the traffic.
	var row := ParkedRows.new_row("finished_row")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	row.add("cub_50", turned, PAINT.cub_50, Parked.pose(rng, "cub_50"))
	row.build()
	w.add_child(row)
	w.parked.rows["finished"] = {"node": row, "points": [at]}
	var view := TrafficView.new()
	w.add_child(view)
	view.setup(["scooter_tay_ga_1", "cub_50", "xich_lo"], ["rider_1"], 4)
	var near: Node = w.get("near_forms")
	if near != null:
		near.sources.append(view)
	for model: String in ["cub_50", "xich_lo"]:
		row.visible = model == "cub_50"
		for far in DISTANCES:
			var middle := at + Vector3.UP * float(MIDDLE[model])
			var eye: Vector3 = on_way.call(far + float(MORE[model])) + Vector3.UP * (1.25 if far < 4.0 else 1.6)
			await d.fly_to(eye, middle)
			var show := func() -> void:
				view.show_vehicles([{"at": turned, "kind": 2, "paint": PAINT.xich_lo, "still": -1}] if model == "xich_lo" else [], eye, GameState.arg_value("quality"))
			# 40 frames, or on a slow computer 2 s: a frame of Medium in CI is 0.8 s (2027-01-02: run 3 was longer than 300 s).
			var start := Time.get_ticks_msec()
			for frame in 40:
				if frame >= LEAST_FRAMES and Time.get_ticks_msec() - start > 2000:
					break
				show.call()
				await d.wait_frames(1)
			var name := "%s_%s_%02d" % [model, id, int(far)]
			await d.screenshot(name)
			if near != null:
				print("finished_models: %s: %s" % [name, near.shown.map(func(one: Dictionary) -> String: return "%s at %.1f m" % [one.id, one.distance])])
				if far < 4.0:
					await _check(d, near, model, id, name, show)


func _check(d: PlaytestDriver, near: Node, model: String, id: String, name: String, show: Callable) -> void:
	var image := d.viewport().get_texture().get_image()
	if not d.expect(near.shown.size() == 1, "%s: the near form shows" % name):
		return
	for form: String in ["near", "low"]:
		var m := (FinishedModel.near_mesh(model) if form == "near" else FinishedModel.low_mesh(model)).surface_get_material(0) as ShaderMaterial
		for picture: String in ["color_picture", "shine_picture", "normal_picture"] if form == "near" else ["color_picture"]:
			var there: Texture2D = m.get_shader_parameter(picture)
			d.expect(there != null and there.get_width() >= 128, "%s: the %s form has its picture %s" % [model, form, picture])
	var camera := d.viewport().get_camera_3d()
	var on: Transform3D = near.shown[0].at
	for lamp: Dictionary in FinishedModel.facts_of(model).get("lamps", []):
		var p: Vector3 = on * Vector3(lamp.at[0], lamp.at[1], lamp.at[2])
		var way: Vector3 = on.basis * Vector3(lamp.out[0], lamp.out[1], lamp.out[2])
		if way.dot((camera.global_position - p).normalized()) < 0.5:
			continue
		var light := lab(_mean(image, camera.unproject_position(p) * Vector2(image.get_size()) / Vector2(d.viewport().get_visible_rect().size), 3)).x
		print("finished_models: %s: the lamp %s has L* %.0f" % [name, lamp.look, light])
		d.expect(light >= LAMP_LIGHT, "%s: the lamp %s is not black: L* %.0f" % [name, lamp.look, light])
	# R4: the metal. The test draws the metal alone, and it reads the same pixels of the picture.
	var node: MultiMeshInstance3D = near.node_of(model)
	var own := FinishedModel.near_mesh(model).surface_get_material(0) as ShaderMaterial
	var mask := ShaderMaterial.new()
	mask.shader = Shader.new()
	mask.shader.code = MASK
	for uniform: Dictionary in mask.shader.get_shader_uniform_list():
		mask.set_shader_parameter(uniform.name, own.get_shader_parameter(uniform.name))
	node.material_override = mask
	for frame in 4:
		show.call()
		await d.wait_frames(1)
	var metal := d.viewport().get_texture().get_image()
	node.material_override = null
	var sum := Vector3.ZERO
	var count := 0
	var blue := 0
	for x in image.get_width():
		for y in image.get_height():
			var m := metal.get_pixel(x, y)
			# Medium makes strong colors paler.
			if m.r - m.g > 0.15 and m.b - m.g > 0.15:
				var c := lab(image.get_pixel(x, y))
				sum += c
				count += 1
				blue += int(c.z < GREY.x)
	if not d.expect(count > 500, "%s: the picture shows metal: %d pixels" % [name, count]):
		return
	sum /= count
	print("finished_models: %s: the metal (%d pixels) has L* %.0f, a* %.1f, b* %.1f; %.0f %% of it is bluer than b* %.0f" % [name, count, sum.x, sum.y, sum.z, 100.0 * blue / count, GREY.x])
	if id == "shade":
		d.expect(sum.z >= GREY.x and sum.z <= GREY.y, "%s: the metal in the shade is grey: b* %.1f" % [name, sum.z])


static func _mean(image: Image, at: Vector2, half: int) -> Color:
	var sum := Color(0.0, 0.0, 0.0)
	for x in range(-half, half + 1):
		for y in range(-half, half + 1):
			sum += image.get_pixel(clampi(int(at.x) + x, 0, image.get_width() - 1), clampi(int(at.y) + y, 0, image.get_height() - 1))
	return sum / float((2 * half + 1) * (2 * half + 1))


## A color of the screen in CIELAB (D65).
static func lab(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	var x := (0.4124 * l.r + 0.3576 * l.g + 0.1805 * l.b) / 0.9505
	var y := 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b
	var z := (0.0193 * l.r + 0.1192 * l.g + 0.9505 * l.b) / 1.089
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
	return Vector3(116.0 * f.call(y) - 16.0, 500.0 * (f.call(x) - f.call(y)), 200.0 * (f.call(y) - f.call(z)))
