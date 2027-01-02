extends RefCounted
# PT-115 near_forms (plan 0040, R2, R3): the near forms of the finished models while I go past the vehicles of the town at 17:00.
# Run 1: I ride up Ba Cu. Run 2: I walk along the curb of Lê Lợi. In each run I pass at least 10 vehicles that show their near form, at
# most 3 at the same time on Low, in the room of the plan (triangles and draw calls), and no vehicle shows two forms.
# Run 3: a Super Cub and a xích lô at the distance where the form changes: the test takes a picture of each form, and it compares
# the mean color (CIELAB) and the outline. The wheels turn in each form.
# Run 4: I stand in front of three of the parked Super Cubs of that street, as a person sees them (R9), and each of them has its near form.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --ride
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on
# phase: --renderer=compatibility --world=vung_tau --start=truong_cong_dinh --start-time=14:00 --quality=low --traffic=off --shade=on
# phase: --renderer=compatibility --world=vung_tau --start=truong_cong_dinh --start-time=17:00 --quality=low --traffic=off --shade=on

const TownRide := preload("res://playtests/town_ride.gd")
const Rider := preload("res://scripts/playtest_rider.gd")
const Waiting := preload("res://playtests/parked_and_waiting.gd")
const Finished := preload("res://playtests/finished_models.gd")
const BA_CU := [["Ba Cu", 261, -662], ["Ba Cu", 1138, -1227]]
const KMH := 30.0
const RIDE_M := 420.0
const PASSED := 10
## Plan 0040, section 6, on Low.
const MOST := 3
const ROOM := {"triangles": 36000, "draw_calls": 12}
## The change of a form (status Check): the mean color of the vehicle (CIELAB), and the part of the area in its outline.
const COLOR_CHANGE := 6.0
const OUTLINE_CHANGE := 0.05
## A pixel of the vehicle is this different from the street behind it (the sum of the three colors, 0 to 3).
const DIFFERENT := 0.06
const FILL := 3
## The place on Lê Lợi of run 2 and run 4, from the quán cóc: along the street, and from the wall to the curb.
const ALONG_M := 40.0
const CURB_M := 2.45

var _seen: Dictionary = {}
var _at_once := 0
var _cost := {"triangles": 0, "draw_calls": 0}
var _wrong := 0
var _frames := 0


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null and w.near_forms != null, "the world has the near forms"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	match d.phase:
		1:
			await _ride(d, w)
		2:
			await _walk(d, w)
		3:
			await _change(d, w)
			return
		4:
			await _in_the_row(d, w)
			return
	print("near_forms: %d frames, %d vehicles with a near form (%s), at most %d at the same time, at most %d triangles and %d draw calls"
			% [_frames, _seen.size(), _kinds(), _at_once, _cost.triangles, _cost.draw_calls])
	d.expect(_seen.size() >= PASSED, "I pass at least %d vehicles with a near form: %d" % [PASSED, _seen.size()])
	d.expect(_at_once <= MOST, "at most %d near forms show at the same time: %d" % [MOST, _at_once])
	d.expect(_cost.triangles <= ROOM.triangles and _cost.draw_calls <= ROOM.draw_calls, "the near forms are in their room: %s" % [_cost])
	d.expect(_wrong == 0, "no near form is farther away than its limit, and none shows two times: %d frames" % _wrong)


func _kinds() -> String:
	var out := {}
	for id: String in _seen.values():
		out[id] = int(out.get(id, 0)) + 1
	return str(out)


## Looks at the near forms of this frame.
func _watch(near: NearForms) -> void:
	_frames += 1
	_at_once = maxi(_at_once, near.shown.size())
	var cost := near.cost()
	for key: String in cost:
		_cost[key] = maxi(_cost[key], cost[key])
	var places := {}
	for one in near.shown:
		_seen[one.key] = one.id
		places[one.key] = true
		if one.distance > NearForms.REACH.low:
			_wrong += 1
	if places.size() != near.shown.size():
		_wrong += 1


func _ride(d: PlaytestDriver, w: VungTau) -> void:
	var route := TownRide.route_of(w, BA_CU, false)
	w.town.prepare_at(route[0], TownField.range_end)
	var next := PlaytestDriver.route_point(route, 6.0)
	await d.start_at(route[0], rad_to_deg(atan2(-(next - route[0]).x, -(next - route[0]).z)))
	await d.wait_ground(120.0)
	await d.wait_seconds(1.0)
	var rider: Object = Rider.new(w, d.main().player, route, KMH)
	var ok := await d.ride_along(route, RIDE_M * 0.5, KMH, _watch.bind(w.near_forms), false, 170.0, Callable(), "ride", false, rider.speed, rider.aside)
	ok = ok and await d.ride_along(route, RIDE_M, KMH, _watch.bind(w.near_forms), true, 170.0, Callable(), "ride_end", false, rider.speed, rider.aside)
	d.expect(ok, "I ride %.0f m up Ba Cu" % RIDE_M)


func _walk(d: PlaytestDriver, w: VungTau) -> void:
	var best := -1
	for i in w.standing.stalls.size():
		if w.standing.stalls[i][2] == "Lê Lợi" and best < 0:
			best = i
	if not d.expect(best >= 0, "a quán cóc is on Lê Lợi"):
		return
	var place := w.quan_coc.place_of(best)
	var along := place.basis.x
	var from := place * Vector3(-40.0, 0.0, 2.45)
	w.town.prepare_at(from, TownField.range_end)
	await d.start_at(from, rad_to_deg(atan2(-along.x, -along.z)))
	await d.wait_ground(120.0)
	await d.wait_seconds(1.5)
	var way: PackedVector3Array = Waiting.new()._around(w, PackedVector3Array([d.state().player, place * Vector3(-3.0, 0.0, 2.45), place * Vector3(40.0, 0.0, 2.45)]))
	var look := _watch.bind(w.near_forms)
	w.get_tree().process_frame.connect(look)
	var half := PlaytestDriver.route_length(way) * 0.5
	var ok := await d.stick_along(way, half, Callable(), Waiting.AHEAD_M)
	await d.screenshot("walk")
	ok = ok and await d.stick_along(way, half * 2.0, Callable(), Waiting.AHEAD_M)
	w.get_tree().process_frame.disconnect(look)
	await d.screenshot("walk_end")
	d.expect(ok, "I walk %.0f m along Lê Lợi" % (half * 2.0))


func _in_the_row(d: PlaytestDriver, w: VungTau) -> void:
	var stalls := range(w.standing.stalls.size()).filter(func(i: int) -> bool: return w.standing.stalls[i][2] == "Lê Lợi")
	if not d.expect(not stalls.is_empty(), "a quán cóc is on Lê Lợi"):
		return
	var place := w.quan_coc.place_of(stalls[0])
	var along := place.basis.x
	w.town.prepare_at(place.origin, TownField.range_end)
	await d.start_at(place * Vector3(-3.0, 0.0, CURB_M), rad_to_deg(atan2(-along.x, -along.z)))
	await d.wait_ground(120.0)
	await d.wait_seconds(1.5)
	# I look along the curb, and I keep the Super Cubs that show their near form.
	var found := {}
	for k in 9:
		var eye := place * Vector3(-ALONG_M * 0.5 + k * ALONG_M / 8.0, 0.0, CURB_M)
		eye.y = w.ground_height(eye.x, eye.z) + 1.6
		await d.fly_to(eye, eye + along)
		await d.wait_frames(4)
		for one in w.near_forms.shown:
			if one.id == "cub_50":
				found[one.key] = one.at
	d.expect(found.size() >= 3, "at least 3 parked Super Cubs have a near form on Lê Lợi: %d" % found.size())
	var number := 0
	var before := Vector3.INF
	for key: Variant in found:
		var at: Transform3D = found[key]
		if number == 3 or before.distance_to(at.origin) < 1.5:
			continue
		before = at.origin
		number += 1
		var local := place.affine_inverse() * at.origin
		var eye := place * Vector3(local.x - 1.3, 0.0, CURB_M)
		eye.y = w.ground_height(eye.x, eye.z) + 1.6
		await d.fly_to(eye, at.origin + Vector3.UP * 0.6)
		await d.wait_frames(40)
		d.expect(w.near_forms.shown.any(func(one: Dictionary) -> bool: return one.key == key), "the Super Cub %d has its near form" % number)
		await d.screenshot("row_%d" % number)


func _change(d: PlaytestDriver, w: VungTau) -> void:
	var route := TownRide.route_of(w, Finished.PLACES.sun, false)
	var at := PlaytestDriver.route_point(route, Finished.AT_M.sun)
	at.y = w.ground_height(at.x, at.z)
	var eye := PlaytestDriver.route_point(route, Finished.AT_M.sun - NearForms.REACH.low * NearForms.ENTER + 0.3)
	eye.y = w.ground_height(eye.x, eye.z) + 1.6
	w.prepare_at(at, VungTau.ground_detail.mid)
	w.town.prepare_at(at, TownField.range_end)
	await d.fly_to(eye, at + Vector3.UP * 0.6)
	await d.wait_ground(120.0)
	w.sun_shade.prepare_at(at)
	await d.wait_seconds(1.0)
	var view := TrafficView.new()
	w.add_child(view)
	view.setup(["scooter_tay_ga_1", "cub_50", "xich_lo"], ["rider_1"], 4)
	var near := w.near_forms
	near.sources.assign([view])
	# The persons and the other vehicles stand still, and the test looks only at the part of the picture with the vehicle.
	near.process_mode = Node.PROCESS_MODE_ALWAYS
	w.get_tree().paused = true
	var to_eye := eye - at
	for model: String in ["cub_50", "xich_lo"]:
		for turn: float in [38.0, 90.0, 200.0]:
			var on := Transform3D(Basis(Vector3.UP, atan2(to_eye.x, to_eye.z) + deg_to_rad(turn)), at)
			var pictures := {}
			for form: String in ["near", "low", "none", "near_turned", "low_turned"]:
				near.on = form.begins_with("near")
				var one := {"at": on, "kind": view.vehicle_ids.find(model), "paint": Finished.PAINT[model], "wheel": 11.0 if form.ends_with("turned") else 0.0}
				for frame in (24 if pictures.is_empty() else 4):
					view.show_vehicles([one], eye, "low")
					if form == "none":
						view.hide_finished(view.finished_here[0], true)
					await d.wait_frames(1)
				if form.begins_with("near") and near.shown.size() != 1:
					d.expect(false, "%s: the near form shows at the limit" % model)
					return
				pictures[form] = d.viewport().get_texture().get_image().get_region(_window(d, model, on))
				if turn == 38.0 and form in ["near", "low"]:
					await d.screenshot("%s_%s" % [model, form])
			_compare(d, "%s from %d degrees" % [model, int(turn)], pictures)
	w.get_tree().paused = false


## The part of the picture with a vehicle and its rider.
func _window(d: PlaytestDriver, model: String, on: Transform3D) -> Rect2i:
	var size: Array = FinishedModel.facts_of(model).size
	var half := Vector3(size[0], 0.0, size[2]) * 0.55
	var camera := d.viewport().get_camera_3d()
	var scale := Vector2(d.viewport().get_texture().get_size()) / Vector2(d.viewport().get_visible_rect().size)
	var out := Rect2(camera.unproject_position(on * Vector3(0.0, 0.5, 0.0)) * scale, Vector2.ZERO)
	for x: float in [-half.x, half.x]:
		for z: float in [-half.z, half.z]:
			for y: float in [-0.05, float(size[1]) + 0.1]:
				out = out.expand(camera.unproject_position(on * Vector3(x, y, z)) * scale)
	return Rect2i(out).intersection(Rect2i(Vector2i.ZERO, d.viewport().get_texture().get_size()))


## Compares the two forms of a vehicle.
func _compare(d: PlaytestDriver, name: String, pictures: Dictionary) -> void:
	var size: Vector2i = pictures.none.get_size()
	var mean := {"near": Vector3.ZERO, "low": Vector3.ZERO}
	var count := {"near": 0, "low": 0}
	var empty := PackedByteArray()
	empty.resize(size.x * size.y)
	var masks := {"near": empty.duplicate(), "low": empty.duplicate()}
	var turned := {"near": 0, "low": 0}
	for x in size.x:
		for y in size.y:
			var behind: Color = pictures.none.get_pixel(x, y)
			for form: String in mean:
				var c: Color = pictures[form].get_pixel(x, y)
				if _far(c, behind) > DIFFERENT:
					masks[form][y * size.x + x] = 1
					mean[form] += Vector3(c.srgb_to_linear().r, c.srgb_to_linear().g, c.srgb_to_linear().b)
					count[form] += 1
				turned[form] += int(_far(c, pictures[form + "_turned"].get_pixel(x, y)) > DIFFERENT)
	var labs := {}
	for form: String in mean:
		var m: Vector3 = mean[form] / maxf(count[form], 1.0)
		labs[form] = Finished.lab(Color(m.x, m.y, m.z).linear_to_srgb())
	var color: float = (labs.near as Vector3).distance_to(labs.low)
	var area := {}
	for form: String in masks:
		area[form] = _filled(masks[form], size).count(1)
	var outline := absf(area.near - area.low) / maxf(area.near, 1.0)
	print("near_forms: %s: %d and %d pixels, the color changes by %.1f, the area in the outline by %.1f %% (%d and %d); the wheels: %d and %d pixels"
			% [name, count.near, count.low, color, outline * 100.0, area.near, area.low, turned.near, turned.low])
	d.expect(color <= COLOR_CHANGE, "%s: the mean color changes by %.1f" % [name, color])
	d.expect(outline <= OUTLINE_CHANGE, "%s: the outline changes by %.1f %%" % [name, outline * 100.0])
	d.expect(turned.near >= 20 and turned.low >= 20, "%s: the wheels turn in each form: %d and %d pixels" % [name, turned.near, turned.low])


## The area in the outline: the holes of less than 2 * FILL pixels (between two spokes) are part of it.
static func _filled(mask: PackedByteArray, size: Vector2i) -> PackedByteArray:
	for grow: int in [1, 0]:
		for along: int in [1, size.x]:
			var out := mask.duplicate()
			for i in mask.size():
				if mask[i] == grow:
					for k in range(-FILL, FILL + 1):
						var at := i + k * along
						if at >= 0 and at < mask.size() and (along != 1 or at / size.x == i / size.x):
							out[at] = grow
			mask = out
	return mask


static func _far(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
