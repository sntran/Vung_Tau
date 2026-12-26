extends RefCounted
# PT-37 geo_chunks. Walk 2 km with tap to walk. At each frame, a ray down from
# the camera hits the ground or the sea. Record the time to load each chunk. No
# chunk takes more than 2 s under lavapipe. Each near chunk shows its ground
# (all its patches, report 0005, D-0005-10), also the chunks of the start point.
# The walk is on Thùy Vân, the road along Bãi Sau. The game runs 5 times
# faster, and the walk is in 4 runs of 500 m, so that each run is shorter than
# 180 s under lavapipe. Each run starts where the last run stops (a setup step).
# The start of the world (report 0026, D-0026-12): the build of the world takes
# at most 20 s, and the first frame comes at most 26.4 s after the start of the
# engine. In the workspace: 3.4 s and 11 s (13 s with no shader cache); in CI,
# with no shader cache, the first frame came at 45 s. With a showcase that
# waited for all its parts: 33 s and 46 s in the workspace (more than 300 s for
# a whole run in CI). Plan 0031, R17: at most 26.4 s, 1.5 times the first
# frame after the cuts of D17 (17.6 s in the workspace). PT-37 also checks the
# cuts of D17: at most 16 chunks of the town and no far stairs of the known
# places before the first frame; on a computer the test street and the town
# of the start stay before the first frame (only the web build cuts them).
# Run 5 takes the start of the web build (--web-start, plan 0031, R20): no
# test street, and at most 16 chunks of the town before the first frame. It
# checks the start only.
# The check of the first frame is in runs 2 to 5, the second and later starts of
# the world in the part of CI (report 0009, section 11.5, way a: my decision of
# 2026-12-10). Run 1 is the first start in the part, with no cache of the
# graphics driver: lavapipe compiles each pipeline with LLVM (45 s to 52 s). It
# gives the time of its first frame and does not check it.
# Report 0034, D-0034-04: one CI run had one frame with no ground under the eye,
# and the cause is not known. The first RECORDED_MISSES misses of a run go in
# log.json and in the log of the run, with the values that can give the cause.
# The rule stays: no miss.
# Report 0035, audit 3: one CI run had a chunk that took 3 577 ms, and the other
# chunks took 0.5 s or less. The test now writes the parts of the slowest load
# (the wait for a thread, the build, the wait for the main thread) and the
# longest frame of the walk.
# Plan 0037, step 4 (CI run 51992174877): I walk in the middle of the street, and a taxi stopped before me. I tapped on it until
# the test had no taps left. Now I go to its side with the joystick when two taps do not move me, as a person does.
# sizes: 1280x720
# phase: --world=vung_tau --start-time=10:00
# phase: --world=vung_tau --start-time=10:00
# phase: --world=vung_tau --start-time=10:00
# phase: --world=vung_tau --start-time=10:00
# phase: --world=vung_tau --start-time=10:00 --web-start

const Rider := preload("res://scripts/playtest_rider.gd")
const LENGTH := 2000.0
const RUNS := 4
const STEP := 14.0
## I walk to the side of a vehicle for this time (s of the game).
const ASIDE_S := 1.6
const MAX_LOAD_MS := 2000.0
const MAX_BUILD_MS := 20000
## Plan 0031, R17: the first frame at most 1.5 times the time after the cuts
## of D17 (16.4 s and 18.7 s in the workspace on 2026-11-27; 14 s in CI before the cuts).
const MAX_FIRST_FRAME_MS := 26400
## The first run with the check of the first frame (way a, above).
const FIRST_FRAME_CHECK_RUN := 2
## Plan 0031, D17: on the web, before the first frame the town makes only the
## chunks near the start (at most this count); on a computer all of them.
const MAX_FIRST_FRAME_TOWN_CHUNKS := 16
## Report 0034, D-0034-04: the misses of a run that get a record.
const RECORDED_MISSES := 5
const DETAILS := ["far", "mid", "near"]


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	var main := d.main()
	d.step("the world is built in %.1f s, and the first frame comes %.1f s after the start of the engine" % [
			main.world_build_ms / 1000.0, main.first_frame_ms / 1000.0])
	d.expect(main.world_build_ms >= 0 and main.world_build_ms <= MAX_BUILD_MS,
			"the build of the world takes at most %d s: %.1f s" % [MAX_BUILD_MS / 1000, main.world_build_ms / 1000.0])
	if d.phase >= FIRST_FRAME_CHECK_RUN:
		d.expect(main.first_frame_ms >= 0 and main.first_frame_ms <= MAX_FIRST_FRAME_MS,
				"the first frame comes at most %d s after the start: %.1f s" % [MAX_FIRST_FRAME_MS / 1000, main.first_frame_ms / 1000.0])
	else:
		d.step("run 1 is the first start of the world in its part of CI: its first frame (%.1f s) is not checked (runs %d to 5 check it)" % [
				main.first_frame_ms / 1000.0, FIRST_FRAME_CHECK_RUN])
	if GameState.has_arg("web-start"):
		# Plan 0031, R20 (run 5): the start of the web build on a computer
		# (--web-start): no test street, and only the town near the start
		# before the first frame.
		d.expect(Hem.builds == 0, "with the start of the web build the Vũng Tàu world does not build the test street: %d builds" % Hem.builds)
		d.expect(main.first_frame_town_chunks >= 0 and main.first_frame_town_chunks <= MAX_FIRST_FRAME_TOWN_CHUNKS,
				"with the start of the web build the town makes at most %d chunks before the first frame (the chunks near the start): %d" % [
				MAX_FIRST_FRAME_TOWN_CHUNKS, main.first_frame_town_chunks])
		# Plan 0037, R1: the ground of the start had the grids of High on each preset, and Low then made one tile again in each frame.
		d.expect(w.far_tiles_to_change() == 0, "the far ground of the start has the grids of the preset: %d tiles must change" % w.far_tiles_to_change())
	else:
		# Plan 0031, D17: only the web build leaves out the test street. On a computer
		# the world without it drew each frame about 20 % slower (Hem._ready()).
		d.expect(Hem.builds == 1, "on a computer the Vũng Tàu world builds the test street one time: %d builds" % Hem.builds)
		# Only the web build makes the town of the start after the first frame. On a
		# computer the tasks of the town then waited for the compile of the
		# pipelines: the first wait of PT-33 took more than 30 s in CI.
		d.expect(main.first_frame_town_chunks > MAX_FIRST_FRAME_TOWN_CHUNKS,
				"on a computer the town makes the chunks of the start before the first frame: %d chunks" % main.first_frame_town_chunks)
	d.expect(main.first_frame_far_stairs == 0,
			"before the first frame the known places build no stairs farther than %d m from the start (they do not show): %d" % [
			int(KnownPlaces.NEAR_END), main.first_frame_far_stairs])
	# A slow computer of CI needed more than 30 s for the stairs of the known places (report 0037).
	await d.wait_ground(90.0)
	if d.phase > RUNS:
		# The run of R20 checks the start only; the walk is in runs 1 to RUNS.
		d.expect(w.chunks_without_ground().is_empty(), "with the start of the web build, each near chunk shows its ground: %s have no patches" % [
				w.chunks_without_ground()])
		await d.screenshot("web_start")
		return
	var beach := w.data.landmark("bai_sau")
	var near_beach := Vector3(beach.position[0], 0.0, beach.position[1])
	# The route starts at one end of the road.
	var whole := d.road_route("Thùy Vân", near_beach, 100000.0)
	var route := d.road_route("Thùy Vân", whole[whole.size() - 1], LENGTH + 50.0) if whole.size() > 1 else whole
	if not d.expect(PlaytestDriver._length(route) >= LENGTH, "Thùy Vân is %.0f m long, not 2 km" % PlaytestDriver._length(route)):
		return
	var from := LENGTH * (d.phase - 1) / RUNS
	var to := LENGTH * d.phase / RUNS
	var point := PlaytestDriver.route_point(route, from)
	var next := PlaytestDriver.route_point(route, from + 5.0)
	await d.start_at(point, rad_to_deg(atan2(-(next.x - point.x), -(next.z - point.z))))
	w.loads.clear()
	# The chunks of the start point are made at once, not in a worker thread.
	d.expect(w.chunks_without_ground().is_empty(), "at the start, each near chunk shows its ground: %s have no patches" % [
			w.chunks_without_ground()])
	var space: PhysicsDirectSpaceState3D = d.main().get_world_3d().direct_space_state
	var misses := [0]
	var frames := [0]
	var frame_ms := [0.0]
	# The longest frame: [its time (ms), the time of the run at its end (ms)].
	var longest := [0.0, 0]
	var last_frame := [Time.get_ticks_msec()]
	var physics_before := [Engine.get_physics_frames()]
	var check := func() -> void:
		var eye: Vector3 = d.state().eye
		frames[0] += 1
		var now := Time.get_ticks_msec()
		if now - last_frame[0] > longest[0]:
			longest[0] = now - last_frame[0]
			longest[1] = now
		last_frame[0] = now
		frame_ms[0] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		# The physics steps since the frame before (D-0034-04).
		var physics_steps: int = Engine.get_physics_frames() - physics_before[0]
		physics_before[0] = Engine.get_physics_frames()
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye - Vector3(0, 500, 0),
				Layers.FLOOR))
		var ground := w.ground_height(eye.x, eye.z)
		var over_sea := eye.y > w.sea_level and ground < w.sea_level
		if hit.is_empty() and not over_sea:
			misses[0] += 1
			if misses[0] <= RECORDED_MISSES:
				_record_miss(d, w, misses[0], eye, ground, physics_steps)
	d.main().get_tree().process_frame.connect(check)
	d.set_time_scale(5.0)
	var taps := 0
	var still := 0
	var aside := 0
	while true:
		var here := PlaytestDriver.route_distance(route, d.state().player)
		if here >= to - 2.0:
			break
		var me: Vector3 = d.state().player
		if still >= 2:
			var on := PlaytestDriver.route_point(route, here)
			var way := PlaytestDriver.route_point(route, here + 2.0) - on
			var beside: Vector3 = Rider.walk_target(w, route, me)
			var right := (beside - me).dot(Vector3(-way.z, 0.0, way.x)) if beside != Vector3.INF else 0.0
			await d.hold_stick(Vector2(signf(right) if right != 0.0 else (1.0 if aside % 2 == 0 else -1.0), 0.0), ASIDE_S)
			aside += 1
			still = 0
			me = d.state().player
		var target := PlaytestDriver.route_point(route, minf(here + STEP, to))
		var view := d.world_to_view(target + Vector3(0, 0.05, 0))
		var camera: Camera3D = d.main().player.camera
		if camera.is_position_behind(target) or not Rect2(Vector2(40, 140), d.state().view_size - Vector2(80, 180)).has_point(view):
			await d.look_at_point(target + Vector3(0, 0.05, 0), 6.0, 15.0)
			view = d.world_to_view(target + Vector3(0, 0.05, 0))
		await d.tap(d.to_screen(view))
		taps += 1
		await d.wait_until(func() -> bool: return not d.state().walking, 20.0, "the tap walk ends")
		still = still + 1 if (d.state().player as Vector3).distance_to(me) < 0.5 else 0
		if taps > 200:
			d.fail("too many taps")
			break
	d.set_time_scale(1.0)
	d.main().get_tree().process_frame.disconnect(check)
	var walked := PlaytestDriver.route_distance(route, d.state().player) - from
	d.step("%d taps, and I go %d times to the side of a vehicle" % [taps, aside])
	d.expect(walked >= (to - from) - 3.0, "the player walks %.0f m with tap to walk: %.0f m in %d taps" % [to - from, walked, taps])
	d.expect(misses[0] == 0, "a ray down from the camera hits the ground or the sea at each frame: %d of %d frames miss" % [misses[0], frames[0]])
	var slowest := {"key": Vector2i.ZERO, "ms": 0, "queue": 0, "build": 0, "show": 0}
	for entry: Dictionary in w.loads:
		if entry.ms > slowest.ms:
			slowest = entry
	d.step("chunk load times: %d chunks, slowest %d ms (chunk %s: %d ms to a thread, %d ms the build, %d ms to the main thread); the longest frame of the walk %d ms, at %d ms of the run" % [
			w.loads.size(), slowest.ms, slowest.key, slowest.queue, slowest.build, slowest.show, longest[0], longest[1]])
	# The frame time under lavapipe, only for a comparison between builds (R16).
	d.step("frame time under lavapipe: %.0f fps, %.1f ms of process time in a frame" % [
			Engine.get_frames_per_second(), frame_ms[0] / maxf(frames[0], 1.0)])
	d.expect(slowest.ms <= MAX_LOAD_MS, "no chunk takes more than 2 s to load: %d ms" % slowest.ms)
	await d.wait_ground(60.0)
	d.expect(w.chunks_without_ground().is_empty(), "at the end, each near chunk shows its ground: %s have no patches" % [
			w.chunks_without_ground()])
	await d.screenshot("end_%d" % d.phase)


## Report 0034, D-0034-04: the record of a frame where the ray down from the eye
## hits nothing, in log.json and in the log of the run. The chunk is the chunk
## under the eye; "frames_since_change" counts the frames since its last
## _show_fine() or _show_far() (-1 when it did not change). The check runs at
## the start of a frame, after the physics steps of the frame and before the
## chunks change in it: a change in the frame before gives 1.
func _record_miss(d: PlaytestDriver, w: VungTau, count: int, eye: Vector3, ground: float, physics_steps: int) -> void:
	var frame := Engine.get_process_frames()
	var chunk: Dictionary = w.chunk_record(eye)
	var changed: int = chunk.changed_frame
	var since := frame - changed if changed >= 0 else -1
	var key: Vector2i = chunk.key
	var record := {"miss": count, "frame": frame, "eye": [snappedf(eye.x, 0.01), snappedf(eye.y, 0.01), snappedf(eye.z, 0.01)],
			"chunk": [key.x, key.y], "detail": _detail_name(chunk.detail), "wanted": _detail_name(chunk.wanted),
			"frames_since_change": since, "physics_steps": physics_steps,
			"over_sea": {"eye_y": snappedf(eye.y, 0.01), "sea_level": snappedf(w.sea_level, 0.01),
				"ground_height": snappedf(ground, 0.01), "eye_over_sea_level": eye.y > w.sea_level,
				"ground_under_sea_level": ground < w.sea_level}}
	d.step("miss %d: frame %d, eye (%.2f, %.2f, %.2f), chunk (%d, %d) with the detail %s (it needs %s), %s, %d physics steps in the frame; over_sea is false: the eye at %.2f m %s the sea level %.2f m, the ground height %.2f m %s it" % [
			count, frame, eye.x, eye.y, eye.z, key.x, key.y, record.detail, record.wanted,
			("the frames since its last _show_fine() or _show_far(): %d" % since) if since >= 0 else "no _show_fine() or _show_far() of it",
			physics_steps, eye.y, "over" if eye.y > w.sea_level else "not over", w.sea_level, ground,
			"under" if ground < w.sea_level else "not under"])
	(d.steps[d.steps.size() - 1] as Dictionary)["record"] = record


static func _detail_name(detail: int) -> String:
	return DETAILS[detail] if detail >= 0 and detail < DETAILS.size() else "none (no chunk)"
