extends RefCounted
# PT-113 sights. Plan 0038, R12 and R13: the rare sights of the streets go past me.
# The clock goes SPEED times as fast as the streets until it is time for a sight, and then as fast as the streets: a xích lô goes
# 60 m past me in 25 s, and that was 2.5 minutes of a fast clock. And a sight looks for its way each 1.5 s: with the fast clock it
# had only five tries before the end (2026-12-30). In each of the runs 1 to 4, 7 minutes of the clock pass on another
# street, and two sights go past me (one at the minute 1, and one 3 to 5 minutes later; a third one can come in the last moment):
# that is 6 to 10 in 30 minutes. None appears where I see it. I look at each one when it is near, and the Lens app shows its card.
# Runs 5 and 6: each sight of the list one time on Ba Cu, with a picture from near.
# The runs are short: a slow computer needs more than two seconds for a second of the game, and a run stops after 300 s.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --part=ba_cu
# phase: --world=vung_tau --start=ba_cu --start-time=07:00 --quality=low --traffic=some --shade=on --part=truong_cong_dinh
# phase: --world=vung_tau --start=ba_cu --start-time=16:30 --quality=low --traffic=some --shade=on --part=thuy_van
# phase: --world=vung_tau --start=ba_cu --start-time=14:00 --quality=low --traffic=some --shade=on --part=le_loi
# phase: --world=vung_tau --start=ba_cu --start-time=16:00 --quality=low --traffic=some --shade=on --part=each --half=0
# phase: --world=vung_tau --start=ba_cu --start-time=16:00 --quality=low --traffic=some --shade=on --part=each --half=1

const PLACES := {"ba_cu": ["Ba Cu", Vector2(60, -560)], "each": ["Ba Cu", Vector2(60, -560)],
		"truong_cong_dinh": ["Trương Công Định", Vector2(838, -486)], "thuy_van": ["Thùy Vân", Vector2(2300, 40)],
		"le_loi": ["Lê Lợi", Vector2(56, -1204)]}
const SPEED := 16.0
const MINUTES := 7.0
## I turn to a sight when it is nearer than this (m), and take its picture when it is nearer than PICTURE_M, or goes away.
const LOOK_M := 40.0
const PICTURE_M := 14.0
## I wait this long for a sight to go past me (s). This counts the time in which the vehicles go: in one frame, a vehicle goes on for at
## most FRAME_MOST_S (TownSim: max_dt). CI, 2027-01-01: with frames of more than 0.4 s, a xích lô was still 19 m from me when 70 s of the
## clock had passed. The slowest one needs about 66 s for 115 m, and the farthest start that I saw is 126 m.
const FOLLOW_S := 100.0
const FRAME_MOST_S := 0.4

var _sights: StreetSights
var _count := 0
var _in_view := 0
var _first := {}
var _seconds := 0.0


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	var part := GameState.arg_value("part")
	_sights = w.sights
	if not d.expect(_sights != null, "the list of the sights is there"):
		return
	_sights._next = INF
	var at := _curb(w, PLACES[part][0], PLACES[part][1])
	w.town.prepare_at(at[0], TownField.range_end)
	await d.start_at(at[0], rad_to_deg(atan2(-at[1].x, -at[1].y)))
	await d.wait_ground(120.0)
	await d.wait_seconds(8.0)
	if part == "each":
		await _each(d, w)
		return
	_sights._minutes = 0.0
	_sights._next = 1.0
	var start := GameState.minutes
	d.main().get_tree().process_frame.connect(_run_clock)
	while GameState.minutes < start + MINUTES:
		await _wait(d, func() -> bool: return not _sights.now.is_empty() or GameState.minutes >= start + MINUTES)
		if not _sights.now.is_empty():
			await _follow(d, w)
			# It goes away, and I do not look after it.
			_sights.now = {}
	d.main().get_tree().process_frame.disconnect(_run_clock)
	var ids := _sights.came.map(func(one: Array) -> String: return one[0])
	d.step("%d sights in %.0f minutes of the clock on %s: %s" % [ids.size(), MINUTES, PLACES[part][0], _sights.came])
	d.expect(ids.size() >= 2 and ids.size() <= 3, "two or three sights in %.0f minutes" % MINUTES)
	d.expect(_in_view == 0, "no sight appears where I see it")
	d.expect(_count >= 2, "at least two go past me nearer than 25 m")


func _each(d: PlaytestDriver, w: VungTau) -> void:
	var half := int(GameState.arg_value("half"))
	var each := _sights.sights.filter(func(one: Dictionary) -> bool: return not one.has("group"))
	for i in each.size():
		if i % 2 != half:
			continue
		var one: Dictionary = each[i]
		if not await d.wait_until_game(func() -> bool: return _sights.start(one.id), 60.0, "%s comes" % one.id):
			continue
		await _follow(d, w)
		_sights.now = {}
	d.expect(_in_view == 0, "no sight appears where I see it")


## A sight comes: I turn to it when it is near, take its picture, and read its card.
func _follow(d: PlaytestDriver, w: VungTau) -> void:
	var id: String = _sights.now.id
	var camera := d.main().get_viewport().get_camera_3d()
	var from := _sights.place()
	if _sights.now.has("vehicle"):
		var first: Transform3D = _sights.now.from
		var ahead := -camera.global_basis.z
		from = first.origin
		if w.traffic._in_sight(camera.global_position, Vector2(ahead.x, ahead.z).normalized(), from, Vector2(first.basis.z.x, first.basis.z.z)):
			_in_view += 1
			d.step("%s came at %s, where I see it" % [id, from])
	var taken := false
	var start := w.traffic.clock
	var clock := start
	var went := 0.0
	while not _sights.now.is_empty() and _sights.now.id == id and went < FOLLOW_S:
		await d.wait_frames(1)
		went += minf(w.traffic.clock - clock, FRAME_MOST_S)
		clock = w.traffic.clock
		var at := _sights.place()
		if at == Vector3.INF:
			break
		var far := at.distance_to(camera.global_position)
		if taken and (far > float(_sights.now.nearest) + 6.0 or GameState.arg_value("part") == "each"):
			break
		if far > LOOK_M:
			continue
		d.turn_now(at + Vector3.UP * 0.9)
		if OS.get_environment("TRACE") != "":
			d.step("%s at %.1f m, %s; the view %s, %s" % [id, far, at, d.main().player.yaw, -camera.global_basis.z])
		if not taken and (far < PICTURE_M or far > float(_sights.now.nearest) + 0.5):
			taken = true
			_count += 1
			await d.screenshot("%s_%s" % [GameState.arg_value("part"), id])
			var card := d.main().lens_card() as Dictionary
			d.expect(card.get("id", "") == "sight." + id and str(card.get("text", "")) != "", "the Lens app has the card of %s" % id)
	d.step("%s: from %.0f m, the nearest %.1f m, in %.0f s (%.0f s of its way)" % [id, from.distance_to(camera.global_position) if from != Vector3.INF else -1.0,
			float(_sights.came[-1][3]), w.traffic.clock - start, went])


func _run_clock() -> void:
	_seconds += d_delta() * (SPEED if _sights.now.is_empty() and _sights._minutes < _sights._next else 1.0)
	if _seconds >= 60.0:
		_seconds -= 60.0
		GameState.set_minutes(GameState.minutes + 1)


func d_delta() -> float:
	return (Engine.get_main_loop() as SceneTree).root.get_process_delta_time()


func _wait(d: PlaytestDriver, check: Callable) -> void:
	while not check.call():
		await d.wait_frames(1)


## A place on the sidewalk of the street near a point, and the view along the street.
func _curb(w: VungTau, street: String, near: Vector2) -> Array:
	var routes := w.traffic.routes
	var best := [INF, Vector3.ZERO, Vector2.ZERO]
	for sample: Array in routes.samples_in(near, 0.0, 250.0):
		var edge := int(sample[0])
		var s := float(sample[1])
		if routes.name_of(edge) != street or s < 15.0 or s > routes.length(edge) - 15.0:
			continue
		var p := routes.point_at(edge, s)
		if p.distance_to(near) < float(best[0]):
			var along := routes.tangent_at(edge, s)
			var me := p + Vector2(-along.y, along.x) * (routes.half_of(edge) + 0.7)
			best = [p.distance_to(near), Vector3(me.x, w.ground_height(me.x, me.y), me.y), -along]
	return [best[1], best[2]]
