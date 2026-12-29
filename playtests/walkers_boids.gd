extends RefCounted
# walkers_boids. PT-93 (plan 0032, R8, D10): the walkers of the showcase move
# by boids, and they are there in the walks (no clear_walkers()). Runs 1 to 4:
# I walk with the joystick through each opening of the low wall of the beach
# (the walk of PT-77), down to the sand and back up to the walk, at 17:00 with
# the clock held. Runs 5 and 6: the first RUN_M m of each of two parts of the
# walk of PT-74 (the walk of the sea and the paths of the park), at six times
# the speed (long frames of game time, as in CI). In each frame the run counts:
# - a walker that holds me: I push the joystick, I go less than MOVE_M in
#   HOLD_S, and a walker is within NEAR_M of me (at most HOLD_S; the time
#   when the driver turns the view and I stand does not count);
# - two walkers that meet (nearer than MEET_M, from the front): they pass each
#   other (a turn at the end of a way does not count);
# - a walker in a wall, a bench, a tree, or another solid thing (a shape query
#   of its body on Layers.SOLID), or in my body;
# - the longest time that a walker stands (at most HOLD_S and one second), in
#   the steps of the simulation of the walkers (each TownSim.TICK_MS, or a
#   step of at most ShowcasePeople.MAX_DT in a long frame), and not in the
#   frames. Report 0035 (D-0035-02, CI run 50567614179, part 8): in run 6 a
#   frame was 1.58 s of game time, and a stand of at most 2.5 s (WAIT_MAX_S)
#   can touch three frames: 4.8 s.
# sizes: 1280x720
# phase: --world=vung_tau --start-time=17:00 --quality=low
# phase: --world=vung_tau --start-time=17:00 --quality=low
# phase: --world=vung_tau --start-time=17:00 --quality=low
# phase: --world=vung_tau --start-time=17:00 --quality=low
# phase: --world=vung_tau --start-time=17:00 --quality=low
# phase: --world=vung_tau --start-time=17:00 --quality=low

const OPENING_RUNS := 4
## The walk of PT-74 in runs 5 and 6: the start of each part, and its length (m).
const PARTS := [0.0, 170.0]
const RUN_M := 160.0
const TIME_SCALE := 6.0
const PHYSICS_STEPS := 48
## A frame of runs 5 and 6 has at most this time of the game (s): with longer frames, the time goes slower. In a frame I stand at one
## place for the walkers. With 0.5 s for a frame, that was 3 s of the game: I stood like a post beside a trunk, and a walker turned
## back, as it does after HOLD_S (2026-12-28, two frames in a second on my computer).
const FRAME_MOST_S := 1.6
## The walk through an opening (PT-77): from the walk WALK_BACK m before the
## opening to SAND_OUT m past the wall (m).
const WALK_BACK := 3.0
const SAND_OUT := 4.5
## D10: the longest hold of me by a walker, and of a walker that stands (s).
const HOLD_S := 3.0
## A hold: I go less than MOVE_M (m) while a walker is within NEAR_M (m).
const MOVE_M := 0.5
const NEAR_M := 1.5
## A walker that goes less than STILL_SPEED (m/s) stands. A gap of more than
## GAP_S (s) between two steps of a walker ends its stand.
const STILL_SPEED := 0.15
const GAP_S := 1.0
## The body of a walker for the shape query: a little smaller than its body,
## and from LIFT_M over its feet (the curbs and the steps of the ground do not
## count).
const QUERY_MARGIN := 0.05
const LIFT_M := 0.15


func run(d: PlaytestDriver) -> void:
	d.hold_clock()
	var w := d.world()
	if not d.expect(w != null and w.showcase != null, "the Vũng Tàu world has the showcase"):
		return
	if not await d.wait_showcase():
		return
	var people: ShowcasePeople = w.showcase.people
	if not d.expect(people != null and people.walkers.size() > 0, "the showcase has its walkers"):
		return
	var shown := 0
	for entry: Dictionary in people.walkers:
		shown += 1 if bool(entry.in_sim) else 0
	d.step("%d walkers, %d of them walk at 17:00" % [people.walkers.size(), shown])
	var stats := _new_stats()
	var player: Player = d.main().player
	var tree := d.main().get_tree()
	var check := func() -> void:
		_check_frame(d, w, people, player, stats)
	tree.process_frame.connect(check)
	# The stands of the walkers, after each step of the simulation.
	var sim: TownSim = people._the_sim()
	var game_step: Callable = sim.after_step
	sim.after_step = func(id: Variant, b: BoidsBoid) -> void:
		game_step.call(id, b)
		_check_step(id, b.pos, sim.time, stats)
	if d.phase <= OPENING_RUNS:
		await _openings(d, w, stats)
	else:
		await _walk(d, w, stats)
	sim.after_step = game_step
	tree.process_frame.disconnect(check)
	_report(d, stats)
	d.fly_end()


func _new_stats() -> Dictionary:
	return {"frames": 0, "time": 0.0, "walking": false, "anchor": Vector3.INF, "anchor_time": 0.0,
			"longest_hold": 0.0, "hold_at": Vector3.ZERO, "hold_walker": Vector2.ZERO, "in_me": 0, "least_gap": INF,
			"gap_note": "",
			"in_solid": 0, "solid_names": {}, "solid_at": Vector3.ZERO, "still": {}, "longest_still": 0.0,
			"last": {}, "still_most": {}, "meetings": WalkerMeetings.new(),
			"ends": 0, "holds": 0, "turns_at_start": {}}


# --- The walks ---------------------------------------------------------------


## Runs 1 to 4: the openings of this run, down to the sand and back up.
func _openings(d: PlaytestDriver, w: VungTau, stats: Dictionary) -> void:
	var openings: Array = w.showcase.wall_openings
	if not d.expect(openings.size() > 0, "the low wall of the beach has openings: %d" % openings.size()):
		return
	var per_run := ceili(float(openings.size()) / OPENING_RUNS)
	var first := (d.phase - 1) * per_run
	for k in range(first, mini(first + per_run, openings.size())):
		var opening: Dictionary = openings[k]
		var at: Vector3 = opening.at
		var sand: Vector3 = opening.get("sand", Vector3.ZERO)
		if not d.expect(sand != Vector3.ZERO, "opening %d knows its side of the sand" % k):
			continue
		var walk_point := at - sand * WALK_BACK
		var sand_point := at + sand * SAND_OUT
		walk_point.y = w.ground_height(walk_point.x, walk_point.z)
		sand_point.y = w.ground_height(sand_point.x, sand_point.z)
		await d.start_at(walk_point, rad_to_deg(atan2(-sand.x, -sand.z)))
		await d.wait_frames(6)
		for way: PackedVector3Array in [PackedVector3Array([walk_point, at, sand_point]), PackedVector3Array([sand_point, at, walk_point])]:
			_walk_from(stats, d.state().player)
			var reached: bool = await d.stick_along(way, PlaytestDriver._length(way), Callable(), 6.0, false, 8.0, true)
			stats.walking = false
			d.expect(reached, "opening %d: I walk through the opening %s with the walkers there" % [
					k, "down to the sand" if way[0] == walk_point else "back up to the walk"])
		await d.screenshot("opening_%02d" % k)


## Runs 5 and 6: a part of the walk of PT-74, at six times the speed.
func _walk(d: PlaytestDriver, w: VungTau, stats: Dictionary) -> void:
	var walk_test: RefCounted = load("res://playtests/showcase_walk.gd").new()
	var route: PackedVector3Array = walk_test.call("_route", w)
	var from: float = PARTS[d.phase - OPENING_RUNS - 1]
	var to := minf(from + RUN_M, PlaytestDriver._length(route) - 1.0)
	d.step("run %d: the walk of PT-74 from %.0f m to %.0f m, at %.0f times the speed" % [d.phase, from, to, TIME_SCALE])
	var start := PlaytestDriver.route_point(route, from)
	var ahead := PlaytestDriver.route_point(route, from + 4.0)
	await d.start_at(start, rad_to_deg(atan2(-(ahead.x - start.x), -(ahead.z - start.z))))
	await d.wait_frames(10)
	var steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = PHYSICS_STEPS
	d.set_time_scale(TIME_SCALE)
	_walk_from(stats, d.state().player)
	var reached: bool = await d.stick_along(route, to, Callable(), 30.0, false, 25.0, true)
	stats.walking = false
	d.set_time_scale(1.0)
	Engine.max_physics_steps_per_frame = steps
	d.expect(reached, "run %d: I walk from %.0f m to %.0f m with the joystick, with the walkers there (at %.0f m)" % [
			d.phase, from, to, PlaytestDriver.route_distance(route, d.state().player)])
	await d.wait_frames(4)
	await d.screenshot("walk_%04d" % roundi(to))


func _walk_from(stats: Dictionary, at: Vector3) -> void:
	stats.walking = true
	stats.anchor = at
	stats.anchor_time = stats.time


# --- The checks of each frame ------------------------------------------------


func _check_frame(d: PlaytestDriver, w: VungTau, people: ShowcasePeople, player: Player, stats: Dictionary) -> void:
	var dt := d.main().get_process_delta_time()
	stats.frames += 1
	stats.time += dt
	if d.phase > OPENING_RUNS and bool(stats.walking) and dt > 0.0:
		d.set_time_scale(clampf(FRAME_MOST_S * Engine.time_scale / dt, 1.0, TIME_SCALE))
	var me := player.global_position
	var me2 := Vector2(me.x, me.z)
	var space := w.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = ShowcasePeople.BODY_RADIUS - QUERY_MARGIN
	capsule.height = ShowcasePeople.BODY_HEIGHT - LIFT_M
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = Layers.SOLID
	var nearest := INF
	var nearest_at := Vector2.ZERO
	var places := {}
	for entry: Dictionary in people.walkers:
		if not bool(entry.in_sim):
			continue
		var id := int(entry.id)
		var model: WorldModel = entry.model
		var p := model.global_position
		var p2 := Vector2(p.x, p.z)
		places[id] = p2
		var gap := p2.distance_to(me2)
		if gap < nearest:
			nearest = gap
			nearest_at = p2
		if gap < stats.least_gap:
			stats.least_gap = gap
			stats.gap_note = _gap_note(id, entry, p2, me2, player)
		if gap < Player.RADIUS + ShowcasePeople.BODY_RADIUS - QUERY_MARGIN:
			stats.in_me += 1
		query.transform = Transform3D(Basis(), p + Vector3(0, LIFT_M + capsule.height / 2.0, 0))
		var hits := space.intersect_shape(query, 4)
		if not hits.is_empty():
			if stats.in_solid == 0:
				stats.solid_at = p
			stats.in_solid += 1
			for hit: Dictionary in hits:
				var collider := hit.collider as Node
				if collider != null:
					var parent := collider.get_parent()
					stats.solid_names["%s/%s" % [str(parent.name) if parent else "", str(collider.name)]] = true
		var walk: Variant = entry.walk
		if not stats.turns_at_start.has(id):
			stats.turns_at_start[id] = [walk.ends, walk.holds]
	# A walker that holds me while I walk.
	if bool(stats.walking):
		# Only while the joystick is pushed: the driver turns the view between
		# two holds of the joystick, and I stand then.
		var stick: Joystick = d.main().joystick
		var pushed := stick.visible and not stick.resting and stick.knob.length() > 0.5
		if not pushed or me.distance_to(stats.anchor) > MOVE_M or nearest > NEAR_M:
			stats.anchor = me
			stats.anchor_time = stats.time
		elif stats.time - float(stats.anchor_time) > float(stats.longest_hold):
			stats.longest_hold = stats.time - float(stats.anchor_time)
			stats.hold_at = me
			# The nearest walker then: m in front of my eye, and m to its right.
			var camera := d.main().get_viewport().get_camera_3d()
			var front := -camera.global_basis.z if camera else Vector3.FORWARD
			var f2 := Vector2(front.x, front.z).normalized()
			var rel := nearest_at - me2
			stats.hold_walker = Vector2(rel.dot(f2), rel.dot(Vector2(-f2.y, f2.x)))
	_check_meetings(people, places, stats, dt)


## A walker that stands, after each of its steps in the simulation (at "time",
## s of the simulation): it went less than STILL_SPEED in the time from its
## last step. After a gap of more than GAP_S (the walker was not in the
## simulation) the count starts again.
func _check_step(id: Variant, at: Vector2, time: float, stats: Dictionary) -> void:
	if not id is int:
		return
	var last: Array = stats.last.get(id, [])
	stats.last[id] = [time, at]
	if last.is_empty():
		return
	var dt: float = time - float(last[0])
	if dt <= 0.0:
		return
	if dt <= GAP_S and at.distance_to(last[1]) < STILL_SPEED * dt:
		stats.still[id] = float(stats.still.get(id, 0.0)) + dt
		stats.longest_still = maxf(stats.longest_still, stats.still[id])
	else:
		stats.still[id] = 0.0
	stats.still_most[id] = maxf(float(stats.still_most.get(id, 0.0)), stats.still[id])


## Two walkers that come near from the front, and if they pass each other
## (WalkerMeetings).
func _check_meetings(people: ShowcasePeople, places: Dictionary, stats: Dictionary, dt: float) -> void:
	var list: Array = []
	for id: int in places:
		var entry: Dictionary = people.walkers[id]
		list.append({"id": id, "at": places[id], "front": _front(entry.model), "ends": int(entry.walk.ends),
				"holds": int(entry.walk.holds), "still": float(stats.still_most.get(id, 0.0))})
	stats.still_most.clear()
	(stats.meetings as WalkerMeetings).observe(dt, list)


## The walker nearest to me (CI run 533, run 2: a walker came 0.48 m to me):
## where it was, where I was in its frame, and its walk.
func _gap_note(id: int, entry: Dictionary, p2: Vector2, me2: Vector2, player: Player) -> String:
	var f := _front(entry.model)
	var rel := me2 - p2
	var walk: Variant = entry.walk
	var dy := player.global_position.y - (entry.model as Node3D).global_position.y
	return "walker %d at (%.1f, %.1f); I am %.2f m in front of it, %.2f m to its right, and %.2f m higher, at %.1f m/s; its lane %.2f m, %.2f m in its band of %.2f m, waiting %s" % [
			id, p2.x, p2.y, rel.dot(f), rel.dot(Vector2(-f.y, f.x)), dy, Vector2(player.velocity.x, player.velocity.z).length(),
			walk.lane, walk.now, walk.room, walk.waiting]


static func _front(model: Node3D) -> Vector2:
	var z := model.global_transform.basis.z
	return Vector2(z.x, z.z).normalized()


func _report(d: PlaytestDriver, stats: Dictionary) -> void:
	var meetings: WalkerMeetings = stats.meetings
	var holds := 0
	var ends := 0
	for entry: Dictionary in d.world().showcase.people.walkers:
		var id := int(entry.id)
		if stats.turns_at_start.has(id):
			ends += int(entry.walk.ends) - int(stats.turns_at_start[id][0])
			holds += int(entry.walk.holds) - int(stats.turns_at_start[id][1])
	d.step("run %d: %d frames, %.0f s of game time; %d turns at the end of a way, %d turns of a walker that did not go on; the nearest walker %.2f m from me; the longest hold of me %.1f s; %d of %d meetings passed; a walker stood %.1f s at most; %d times a walker in a solid thing" % [
			d.phase, stats.frames, stats.time, ends, holds, stats.least_gap, stats.longest_hold, meetings.passed, meetings.met,
			stats.longest_still, stats.in_solid])
	d.expect(stats.longest_hold <= HOLD_S, "run %d: no walker holds me for more than %.0f s: %.1f s at most (at %.0f, %.0f; the nearest walker %.2f m in front of me, %.2f m to the right)" % [
			d.phase, HOLD_S, stats.longest_hold, stats.hold_at.x, stats.hold_at.z, stats.hold_walker.x, stats.hold_walker.y])
	d.expect(meetings.not_passed.is_empty(), "run %d: two walkers that meet pass each other: %d of %d meetings%s" % [
			d.phase, meetings.passed, meetings.met, "" if meetings.not_passed.is_empty() else " (not: %s)" % ", ".join(PackedStringArray(meetings.not_passed.slice(0, 5)))])
	d.expect(stats.in_me == 0, "run %d: no walker comes into my body: %d times, the nearest %.2f m (the two bodies %.2f m; %s)" % [
			d.phase, stats.in_me, stats.least_gap, Player.RADIUS + ShowcasePeople.BODY_RADIUS, stats.gap_note])
	var names: Array = stats.solid_names.keys()
	d.expect(stats.in_solid == 0, "run %d: no walker goes through a wall, a bench, a tree, or a solid thing: %d times%s" % [
			d.phase, stats.in_solid, "" if names.is_empty() else ", the first at (%.1f, %.1f): %s" % [
				stats.solid_at.x, stats.solid_at.z, ", ".join(names.slice(0, 6))]])
	d.expect(stats.longest_still <= HOLD_S + 1.0, "run %d: no walker stands for more than %.0f s (in the steps of the simulation): %.1f s at most" % [
			d.phase, HOLD_S + 1.0, stats.longest_still])
