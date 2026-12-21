extends RefCounted
# PT-12 fp_collision. Push into each house wall, each cart, each palm tree, and
# the beach wall for 3 s. After each push, the capsule must not intersect a
# collision shape. The player must stay on the floor. Look at a wall from
# 0.3 m. The screenshot must not show the inside of the wall.
# Run 1: the bánh mì cart (06:00), after the intro. Runs 2, 3, 10, and 11:
# the house walls of the hẻm (06:00), one wall in each run. Run 4: the beach wall; run 15: the palm
# trees; run 12: the water (report 0031, round 4: run 4 with the water took 180.1 s of game time on a
# slow computer of CI, run 491, and 131.5 s in run 488. Report 0035, D-0035-02: run 4 with the beach
# wall and the two palm trees took more than 180 s at 2400×1080 in CI run 50568212692, part 2, and
# 120.5 s in its attempt 2. Run 15 starts on the sand, where the walk of run 12 comes onto it: with
# the walk along the hẻm, it took more than 180 s at 2400×1080 with PLAYTEST_MAX_FPS=3. Run 15
# is at 12:00: at dawn the exercisers stand on the sand, and at 3 frames per second the walk to the
# first palm stopped at one of them. Before each push, the player taps the sand at the start of the
# push (PALM_SIDE): at 3 frames per second the joystick stopped 0.69 m from it, and the push went past
# the palm). Runs 5 and 6: the carts of 15:00 (nước mía, hột vịt lộn) and of
# 18:30 (hủ tiếu gõ). Runs 7, 8, and 13: the other walls. Runs 9 and 14: the stools of the
# cà phê cóc (06:00); before each push the player taps the floor at the start of
# the push, in front of the stool (STOOL_SIDE). Each run has few pushes, so that it is shorter than
# 180 s at 2400×1080 on a slow computer (run 1 has the intro too, D-0004-01). Report 0032: run 8
# with the shutter and the open room took more than 180 s of game time on a slow computer of CI,
# run 540, and 95.3 s in run 539; run 9 with the two stools took 153.0 s in run 539. The open room
# is in run 13, and stool 2 is in run 14.
# phase: --start-time=06:00
# phase: --start-time=06:00 --fresh-save
# phase: --start-time=06:00 --fresh-save
# phase: --start-time=06:00 --fresh-save
# phase: --start-time=15:00 --fresh-save
# phase: --start-time=18:30 --fresh-save
# phase: --start-time=12:00 --fresh-save
# phase: --start-time=12:00 --fresh-save
# phase: --start-time=06:00 --fresh-save
# phase: --start-time=06:00 --fresh-save
# phase: --start-time=06:00 --fresh-save
# phase: --start-time=06:00 --fresh-save
# phase: --start-time=12:00 --fresh-save
# phase: --start-time=06:00 --fresh-save
# phase: --start-time=12:00 --fresh-save

const CARTS := {1: ["banhmi"], 5: ["mia", "hvl"], 6: ["go"]}
## The house walls of the main row (not the open shops) in runs 10, 2, 11, and 3.
const WALL_RUNS := {10: [0, 1], 2: [1, 2], 11: [2, 3], 3: [3, 99]}
## Run 9: the push into a stool (0.32 m wide) starts at most this far to the side of the stool. In CI
## run 534 the player slid along stool 1 onto the tiled step of the next house (y 0.09). In my probes this
## comes when the push starts 0.42 m or more to the right of the stool: the push turns 15° or more from the
## front of the stool (the wall_min_slide_angle of Godot). From 0.38 m (14°) the player stops at the stool.
## stick_to() stops at 0.6 m or less from its point.
const STOOL_SIDE := 0.15
## Run 15: the most distance (m) to the side of a palm tree at the start of its push.
const PALM_SIDE := 0.15
## The stools of the cà phê cóc in runs 9 and 14 (0: stool 1).
const STOOL_RUNS := {9: [0], 14: [1]}


func run(d: PlaytestDriver) -> void:
	await d.skip_intro()
	var hem: Node = d.main().hem
	var half: float = hem.hem_width / 2.0
	for spot_id: String in CARTS.get(d.phase, []):
		var cart: Node3D = hem.carts[spot_id]
		var from := Vector3(cart.global_position.x, 0, 0.6)
		await _push(d, "cart " + spot_id, from, cart.global_position + Vector3(0, 1.0, 0))
	if d.phase == 4:
		await _beach_wall(d)
	if d.phase == 15:
		await _palms(d)
	if d.phase == 12:
		await _water(d)
	if WALL_RUNS.has(d.phase):
		# The house walls of the main row (not the open shops).
		var walls: Array = Content.layout.lots.filter(func(lot: Dictionary) -> bool:
			return not (lot.has("spot") and lot.ground == "shop"))
		var part: Array = WALL_RUNS[d.phase]
		for lot: Dictionary in walls.slice(part[0], part[1]):
			var x: float = hem.lot_x[lot.id]
			await _push(d, "wall of " + lot.id, Vector3(x + 0.8, 0, 0), Vector3(x + 0.8, 1.6, -half))
	if STOOL_RUNS.has(d.phase):
		# The stools of the cà phê cóc (open at 06:00): the player walks into
		# them but does not step up on them (they are higher than a step).
		var stall: Node3D = hem.get_node("StallOpen_coc")
		var width := 0.0
		for lot: Dictionary in Content.layout.lots:
			if lot.id == "coc":
				width = float(lot.width)
		for i in STOOL_RUNS[d.phase]:
			var stool := stall.global_position + Vector3(-width / 2.0 + 0.8 + i * 0.85, 0, 0.45)
			var from := Vector3(stool.x, 0, 0.6)
			# With the joystick to the free lane in front of the stool, then a tap at the start of the push.
			await d.stick_to(Vector3(stool.x, 0, hem.helper_z - 0.6))
			await _line_up(d, from)
			var side := float(d.state().player.x) - stool.x
			d.expect(absf(side) <= STOOL_SIDE, "stool %d: the push starts in front of the stool: %.2f m to the side" % [
					i + 1, side])
			await _push_here(d, "stool %d" % (i + 1), stool + Vector3(0, 0.2, 0))
			var at: Vector3 = d.state().player
			d.expect(at.y < 0.05, "stool %d: the player does not stand on the stool: y %.2f at (%.2f, %.2f)" % [
					i + 1, at.y, at.x - stool.x, at.z - stool.z])
	if d.phase == 7:
		# The opposite row and the end wall.
		var opposite_x: float = hem.start_x + 6.0
		await _push(d, "opposite wall", Vector3(opposite_x, 0, 0), Vector3(opposite_x, 1.6, half))
		await _push(d, "end wall", Vector3(hem.start_x + 1.5, 0, 0), Vector3(hem.start_x - 1.0, 1.6, 0))
	if d.phase == 8:
		# A closed shutter.
		var pho_x: float = hem.lot_x["pho_co_sau"]
		await _push(d, "closed shutter", Vector3(pho_x - 1.0, 0, 0), Vector3(pho_x - 1.0, 1.6, -half))
	if d.phase != 13:
		return
	# The back wall of an open shop room.
	var banhkhot_x: float = hem.lot_x["banhkhot"]
	await _push(d, "back of open room", Vector3(banhkhot_x - 0.6, 0, 0), Vector3(banhkhot_x - 0.6, 1.6, -half - 6.0))
	# Look at a wall from 0.3 m: the camera does not go into the wall.
	var s := d.state()
	var to_wall := d.view_distance_to_solid()
	d.expect(to_wall >= Player.RADIUS - 0.05, "the eyes stay out of the wall: %.3f m" % to_wall)
	await d.screenshot("wall_close")


## Run 4: from the hẻm to the beach road, and into the beach wall.
func _beach_wall(d: PlaytestDriver) -> void:
	var hem: Node = d.main().hem
	var road_x: float = hem.end_x + 4.5
	await d.stick_to(Vector3(road_x, 0, 0))
	var wall_x: float = hem.end_x + hem.beach.road_width
	await _push(d, "beach wall", Vector3(road_x, 0, 4.0), Vector3(wall_x + 1.0, 1.0, 4.0))


## Run 15: the two palm trees on the sand. A setup step puts the player on the sand, where the walk
## of run 12 comes onto it (as the second half of hem_walk). Before each push, the player taps
## the sand at the start of the push, in front of the palm tree.
func _palms(d: PlaytestDriver) -> void:
	var hem: Node = d.main().hem
	var wall_x: float = hem.end_x + hem.beach.road_width
	var sand := Vector3(wall_x + 3.5, Beach.SAND_Y, 0.0)
	d.main().player.place(sand + Vector3(0, 0.01, 0), d.main().player.yaw)
	await d.wait_frames(5)
	d.step("the setup: the player stands on the sand at (%.2f, %.2f), where the walk of run 12 comes onto it" % [
			sand.x, sand.z])
	var number := 0
	for palm: Vector3 in [Vector3(wall_x + 1.7, Beach.SAND_Y, -3.2), Vector3(wall_x + 2.3, Beach.SAND_Y, 3.6)]:
		number += 1
		var from := Vector3(wall_x + 4.0, Beach.SAND_Y, palm.z)
		await d.stick_to(from)
		await _line_up(d, from)
		var side := float(d.state().player.z) - palm.z
		d.expect(absf(side) <= PALM_SIDE, "palm %d: the push starts in front of the palm tree: %.2f m to the side" % [
				number, side])
		await _push_here(d, "palm", palm + Vector3(0, 1.6, 0))


## Run 12: over the sand to the edge of the water.
func _water(d: PlaytestDriver) -> void:
	var hem: Node = d.main().hem
	var road_x: float = hem.end_x + 4.5
	var wall_x: float = hem.end_x + hem.beach.road_width
	await d.stick_to(Vector3(road_x, 0, 0))
	await d.stick_to(Vector3(wall_x + 0.5, 0, 0))
	await d.stick_to(Vector3(wall_x + 3.5, Beach.SAND_Y, 0))
	await _push(d, "water edge", Vector3(wall_x + 11.0, Beach.SAND_Y, 0.0),
			Vector3(wall_x + 40.0, Beach.SAND_Y + 1.6, 0.0))
	var s := d.state()
	d.expect(s.player.x < wall_x + hem.beach.sand_width, "the player cannot walk into the sea")


## Comes to the point with a tap on the floor there. stick_to() stops at 0.6 m or less from its point,
## and at a low frame rate the shortest push of the joystick (2 or 3 frames) walks more than 0.15 m.
## The walk of a tap slows down in its last physics step and stops at 0.12 m or less from the point
## (Player._check_arrival()), at each frame rate.
func _line_up(d: PlaytestDriver, point: Vector3) -> void:
	for attempt in 3:
		var at: Vector3 = d.state().player
		if Vector2(point.x - at.x, point.z - at.z).length() <= 0.12:
			return
		await d.look_at_point(point + Vector3(0, 0.05, 0), 3.0)
		if not await d.tap_floor(point):
			return
		await d.wait_idle()


## Walks to "from" with the joystick, looks at "target", and pushes with the joystick for 3 s.
func _push(d: PlaytestDriver, what: String, from: Vector3, target: Vector3) -> void:
	await d.stick_to(from)
	await _push_here(d, what, target)


## Looks at "target" from where the player is, and pushes with the joystick for 3 s.
func _push_here(d: PlaytestDriver, what: String, target: Vector3) -> void:
	await d.look_at_point(target, 3.0)
	await d.hold_stick(Vector2(0, -1), 3.0)
	await d.wait_idle()
	var s := d.state()
	var overlaps := d.player_overlaps()
	d.expect(overlaps.is_empty(), "%s: the capsule goes into %s" % [what, overlaps])
	d.expect(s.on_floor, "%s: the player is on the floor" % what)
	d.expect(d.view_distance_to_solid() >= Player.RADIUS - 0.05, "%s: the eyes are too near the wall" % what)
	await d.screenshot("push_" + what.replace(" ", "_"))
