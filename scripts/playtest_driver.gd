class_name PlaytestDriver
extends RefCounted
## The scenario API for the play tests (R34).
##
## A scenario changes the game only through input events. The functions
## state() and ui_report() only read the game.

## The scenario stops at the first failure when this is true.
var stop_on_failure := false
var failures: PackedStringArray = []
var steps: Array = []
var out_dir := ""
var phase := 1

var _tree: SceneTree
var _start_msec := 0
var _shot_count := 0


func _init(tree: SceneTree, output_dir: String, phase_number: int) -> void:
	_tree = tree
	out_dir = output_dir
	phase = phase_number
	_start_msec = Time.get_ticks_msec()
	_shot_count = (phase - 1) * 100


## The main scene node.
func main() -> Node:
	return _tree.get_first_node_in_group("main")


func viewport() -> Viewport:
	return _tree.root


# --- Log -----------------------------------------------------------------

## Records a step in log.json.
func step(text: String, ok := true, message := "") -> void:
	var entry := {"step": steps.size() + 1, "phase": phase, "name": text,
			"time_ms": Time.get_ticks_msec() - _start_msec, "result": "ok" if ok else "fail"}
	if message != "":
		entry.message = message
	steps.append(entry)
	print("[playtest] %s %s%s" % ["ok  " if ok else "FAIL", text, (": " + message) if message else ""])


## Records a failure with the message when the condition is false.
func expect(condition: bool, message: String) -> bool:
	if condition:
		return true
	fail(message)
	return false


func fail(message: String) -> void:
	failures.append(message)
	step("expect", false, message)


# --- Waits ---------------------------------------------------------------

func wait_frames(n: int) -> void:
	for i in n:
		await _tree.process_frame


func wait_seconds(seconds: float) -> void:
	await _tree.create_timer(seconds).timeout


## Waits until "check" returns true. Records a failure at the timeout.
## Returns true when the check passed.
func wait_until(check: Callable, timeout_s := 10.0, what := "") -> bool:
	var end := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < end:
		if check.call():
			return true
		await _tree.process_frame
	if check.call():
		return true
	fail("wait timed out after %.1f s%s" % [timeout_s, (": " + what) if what else ""])
	return false


## Waits until "check" returns true, for at most game_s seconds of game time
## (the time of the frames: at a low frame rate a frame gives at most eight
## physics steps, so the game time is slower than the real time), and at most
## wall_s seconds of real time. Records a failure at the timeout.
func wait_until_game(check: Callable, game_s: float, what := "", wall_s := 120.0) -> bool:
	var game := 0.0
	var end := Time.get_ticks_msec() + int(wall_s * 1000.0)
	while game < game_s and Time.get_ticks_msec() < end:
		if check.call():
			return true
		await _tree.process_frame
		game += _tree.root.get_process_delta_time()
	if check.call():
		return true
	fail("wait timed out after %.1f s of game time (%.1f s wanted)%s" % [game, game_s, (": " + what) if what else ""])
	return false


## The limit of real time of a wait in game time: the lines and the steps of a
## talk run in game time, which is slower than the real time at a low frame rate.
static func _guard(game_s: float) -> float:
	return maxf(120.0, game_s * 6.0)


## Waits until the player stops walking and the view stops turning.
## The view must be still for 5 frames in a row: a new panel needs some
## frames for its height.
func wait_idle(timeout_s := 30.0) -> bool:
	var still := [0]
	return await wait_until(func() -> bool:
		var s := state()
		still[0] = still[0] + 1 if s.view_settled else 0
		return still[0] >= 5, timeout_s, "the player and the view stop")


## The wait between two turns of a loop that turns the view to a point: as
## wait_idle(), but its time limit is not a failure. The loop checks the view
## itself and fails when the view does not come to the point (report 0031,
## D-0031-06: on a slow computer of CI, 5 still frames took more than 15 s in
## the first turn of PT-80 run 1, and the next turn came to the scooter).
func _wait_still(timeout_s: float) -> void:
	var still := [0]
	var end := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < end and still[0] < 5:
		still[0] = still[0] + 1 if state().view_settled else 0
		await _tree.process_frame


# --- Input ---------------------------------------------------------------

## Converts a point in viewport (base) coordinates to a screen (window) pixel position.
func to_screen(viewport_pos: Vector2) -> Vector2:
	return viewport().get_final_transform() * viewport_pos


## Converts a screen (window) pixel position to viewport (base) coordinates.
func to_viewport(screen_pos: Vector2) -> Vector2:
	return viewport().get_final_transform().affine_inverse() * screen_pos


## Sends an InputEventScreenTouch press and release at a screen (window) pixel position.
## The press and the release go in the same frame: under lavapipe, one frame
## can take longer than the tap time limit (0.25 s).
func tap(pos: Vector2) -> void:
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.position = pos
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.position = pos
	release.pressed = false
	Input.parse_input_event(release)
	await wait_frames(2)


## A drag with a drag event at each frame (plan 0002, R26). "from" and "to"
## are screen (window) pixel positions.
func drag(from: Vector2, to: Vector2, seconds: float, index := 0) -> void:
	await drag_path([from, to], seconds, index)


## Sends a drag along the points (screen pixel positions), at the same speed
## on each part, during the seconds. The first point is the press, the last
## point is the release.
func drag_path(points: Array[Vector2], seconds: float, index := 0) -> void:
	var press := InputEventScreenTouch.new()
	press.index = index
	press.position = points[0]
	press.pressed = true
	Input.parse_input_event(press)
	await wait_frames(1)
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	var start := Time.get_ticks_msec()
	var last := points[0]
	while true:
		var t := clampf((Time.get_ticks_msec() - start) / maxf(seconds * 1000.0, 1.0), 0.0, 1.0)
		var pos := _point_on_path(points, total * t)
		var event := InputEventScreenDrag.new()
		event.index = index
		event.position = pos
		event.relative = pos - last
		event.screen_relative = event.relative
		Input.parse_input_event(event)
		last = pos
		await wait_frames(1)
		if t >= 1.0:
			break
	var release := InputEventScreenTouch.new()
	release.index = index
	release.position = points[points.size() - 1]
	release.pressed = false
	Input.parse_input_event(release)
	await wait_frames(1)


func _point_on_path(points: Array[Vector2], distance: float) -> Vector2:
	var left := distance
	for i in range(1, points.size()):
		var part := points[i - 1].distance_to(points[i])
		if left <= part and part > 0.0:
			return points[i - 1].lerp(points[i], left / part)
		left -= part
	return points[points.size() - 1]


## The middle of each grip in the frame of the scooter (the front to +Z): the
## near level of scooter_tay_ga_1 has the ends of its grips at x ±0.34 m,
## 1.04 m up, 0.19 m in front of its middle.
const GRIPS := [Vector3(-0.28, 1.04, 0.19), Vector3(0.28, 1.04, 0.19)]


## On a scooter: the grips of the handlebars in viewport coordinates, or an
## empty array when the player does not ride. D3: the grips show at the
## bottom of the view.
func grips_on_screen() -> Array[Vector2]:
	var result: Array[Vector2] = []
	var player: Player = main().player
	if player.ride_model == null:
		return result
	var camera := player.camera
	for grip: Vector3 in GRIPS:
		var point := player.ride_model.global_transform * grip
		if camera.is_position_behind(point):
			continue
		result.append(camera.unproject_position(point))
	return result


## True when both ends of the handlebars are in the view (D3).
func grips_in_view() -> bool:
	var grips := grips_on_screen()
	if grips.size() < 2:
		return false
	var rect := Rect2(Vector2.ZERO, viewport().get_visible_rect().size)
	for g: Vector2 in grips:
		if not rect.has_point(g):
			return false
	return true


## Touches a point on the left half, drags in the direction, holds, then
## releases (plan 0002, R26). A direction of length 1 is full speed. On the
## screen, up is -y: Vector2(0, -1) walks forward (on a scooter: the throttle),
## and Vector2(0, 1) walks back (on a scooter: the brake). With "until", the finger goes up when it is true.
## With "shot", it takes this picture after shot_after s and does not stop the walk: the game stands still for the picture.
## With "steer", the direction comes from it in each frame, and "direction" is only the first one. The caller finds the moment to go
## after free_stick(): the search for a free point takes some frames, and on a slow computer a truck came in this time (PT-109).
func hold_stick(direction: Vector2, seconds: float, until := Callable(), shot := "", shot_after := 0.0, steer := Callable()) -> void:
	var start := _stick_at if _stick_at != Vector2.INF else await _free_point("stick")
	_stick_at = Vector2.INF
	var radius := Joystick.RADIUS
	var target := start + direction.limit_length(1.0) * radius
	var s_start := to_screen(start)
	var s_target := to_screen(target)
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.position = s_start
	press.pressed = true
	Input.parse_input_event(press)
	await wait_frames(1)
	var last := s_start
	var timer: SceneTreeTimer = null
	while timer == null or timer.time_left > 0.0:
		if steer.is_valid():
			s_target = to_screen(start + (steer.call() as Vector2).limit_length(1.0) * radius)
		var event := InputEventScreenDrag.new()
		event.index = 0
		event.position = s_target
		event.relative = s_target - last
		event.screen_relative = event.relative
		Input.parse_input_event(event)
		last = s_target
		await wait_frames(1)
		if until.is_valid() and until.call():
			break
		# The time is game time. It starts when the stick moves the player, not
		# at the press. At a low frame rate, the game time is slower than the
		# real time.
		if timer == null:
			timer = _tree.create_timer(seconds, false, true)
		elif shot != "" and seconds - timer.time_left >= shot_after:
			_tree.paused = true
			await screenshot(shot)
			_tree.paused = false
			shot = ""
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.position = s_target
	release.pressed = false
	Input.parse_input_event(release)
	await wait_frames(1)


## Finds the point of the next hold_stick() now, so that the walk starts at once.
func free_stick() -> void:
	_stick_at = await _free_point("stick")


var _stick_at := Vector2.INF


## Returns a point (base coordinates) in the zone ("stick" or "look") that no control covers.
func _free_point(zone: String) -> Vector2:
	var points: Array[Vector2] = await _free_points(zone)
	if points.is_empty():
		fail("no free point in the %s zone" % zone)
		return main().input_zones()[zone].get_center()
	return points[0]


## Returns the points of a grid in the zone that no control covers.
func _free_points(zone: String) -> Array[Vector2]:
	var rect: Rect2 = main().input_zones()[zone]
	var result: Array[Vector2] = []
	var fractions := [Vector2(0.45, 0.7), Vector2(0.5, 0.4), Vector2(0.3, 0.25), Vector2(0.15, 0.6),
			Vector2(0.7, 0.15), Vector2(0.1, 0.9)]
	if zone == "look":
		fractions = [Vector2(0.5, 0.2), Vector2(0.1, 0.15), Vector2(0.9, 0.1), Vector2(0.1, 0.5),
				Vector2(0.1, 0.85), Vector2(0.5, 0.08), Vector2(0.3, 0.3)]
	for f: Vector2 in fractions:
		var point := rect.position + rect.size * f
		var motion := InputEventMouseMotion.new()
		motion.position = to_screen(point)
		motion.global_position = motion.position
		Input.parse_input_event(motion)
		await wait_frames(1)
		if viewport().gui_get_hovered_control() == null:
			result.append(point)
	return result


## Turns the view with drags on the right half until the 3D point is at the
## center dot (within "tolerance" degrees). Returns true when it is there.
func look_at_point(point: Vector3, tolerance := 2.0, timeout_s := 30.0) -> bool:
	var end := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < end:
		var s := state()
		var to: Vector3 = point - s.eye
		var want_yaw := rad_to_deg(atan2(-to.x, -to.z))
		var want_pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
		var error_yaw: float = wrapf(want_yaw - float(s.yaw), -180.0, 180.0)
		var error_pitch: float = clampf(want_pitch, -Player.PITCH_LIMIT, Player.PITCH_LIMIT) - float(s.pitch)
		if absf(error_yaw) <= tolerance and absf(error_pitch) <= tolerance:
			return true
		var settings: Dictionary = s.settings
		var per_pixel := float(settings.look_sensitivity) * 0.2
		var invert := -1.0 if settings.invert_y else 1.0
		# look(-relative.x * k, -relative.y * k * invert): the drag that gives the error.
		var move := Vector2(-error_yaw / per_pixel, -error_pitch / per_pixel * invert)
		var view := viewport().get_visible_rect().size
		# The drag must end on the world, not on the phone or a button: at a
		# low frame rate, the drag has only its first and last points, and a
		# control under the last point takes the touch.
		var m: Node = main()
		var blocked: Array[Rect2] = [m.phone.button.get_global_rect().grow(10.0)]
		if m.phone.up:
			blocked.append(m.phone.device.get_global_rect().grow(10.0))
		if m.action_button.visible:
			blocked.append(m.action_button.get_global_rect().grow(10.0))
		var free_end := func(end: Vector2) -> Vector2:
			end = end.clamp(Vector2(5, 5), view - Vector2(5, 5))
			for rect: Rect2 in blocked:
				if rect.has_point(end):
					# Out of the control on the shorter way: up, or to the left.
					if end.y - rect.position.y < end.x - rect.position.x:
						end.y = rect.position.y - 1.0
					else:
						end.x = rect.position.x - 1.0
			return end
		# Start at the free point with the most room for the drag.
		var from := Vector2.ZERO
		var best_room := -1.0
		for candidate: Vector2 in await _free_points("look"):
			var drag_end: Vector2 = free_end.call(candidate + move)
			var room := (drag_end - candidate).length()
			if room > best_room:
				best_room = room
				from = candidate
		if best_room < 0.0:
			fail("no free point in the look zone")
			return false
		move = free_end.call(from + move) - from
		# A drag needs more than 12 px to turn the view. The turn is the
		# distance from the press to the release, so a short turn goes out
		# 16 px first and then back to the end point.
		var path: Array[Vector2] = [to_screen(from)]
		if move.length() < 14.0:
			var out := Vector2(0, 16) if from.y + 21.0 < view.y else Vector2(0, -16)
			path.append(to_screen(from + out))
		path.append(to_screen(from + move))
		await drag_path(path, 0.25)
		# 15 s of real time: at about 3 frames per second (CI), with a slow
		# frame when the world loads cells, 5 still frames took more than 5 s
		# (PT-74 run 1 in the CI of 933b45f).
		await _wait_still(15.0)
	fail("the view does not turn to %s" % point)
	return false


## Turns the view until the node with the test ID is at the center dot.
func look_at_id(test_id: String, timeout_s := 30.0) -> bool:
	var node := find(test_id) as Node3D
	if node == null:
		fail("look_at_id: no visible 3D node has the test ID \"%s\"" % test_id)
		return false
	var m: Node = main()
	var point := _node_center(node)
	var parts := test_id.split(".")
	if parts[0] == "spot" and m.hem != null and m.hem.focus_points.has(parts[1]):
		point = m.hem.focus_points[parts[1]]
	return await look_at_point(point, 2.0, timeout_s)


## Sends gyroscope data through the sensor source of the game (plan 0002, R26).
## "rate" is in radians per second: x is the pitch rate, y is the yaw rate.
func gyro(rate: Vector3, seconds: float) -> void:
	var m: Node = main()
	if not m.sensor is ScriptedSensorSource:
		m.sensor = ScriptedSensorSource.new()
		m._apply_settings()
	var source := m.sensor as ScriptedSensorSource
	source.play(Vector2(rate.y, rate.x), seconds)
	# The game reads the source only when the gyroscope setting is on.
	if GameState.settings.gyro:
		while source.playing():
			await wait_frames(1)
	else:
		await wait_seconds(seconds)
	await wait_frames(2)


## Finds the visible node with the test ID. Returns null when there is none.
func find(test_id: String) -> Node:
	return _find_in(_tree.root, test_id)


func _find_in(node: Node, test_id: String) -> Node:
	if node.has_meta("test_id") and node.get_meta("test_id") == test_id and _is_shown(node):
		return node
	for child in node.get_children():
		var found := _find_in(child, test_id)
		if found:
			return found
	return null


func _is_shown(node: Node) -> bool:
	if node is CanvasItem:
		return (node as CanvasItem).is_visible_in_tree()
	if node is Node3D:
		if not (node as Node3D).is_visible_in_tree():
			return false
		var area := node as Area3D
		return area == null or area.collision_layer != 0
	return true


## Returns the screen point of a 3D position, or null when it is behind the camera.
func world_to_screen(pos: Vector3) -> Variant:
	var camera := viewport().get_camera_3d()
	if camera.is_position_behind(pos):
		return null
	return to_screen(camera.unproject_position(pos))


## Finds the node with the test ID and calculates its screen center. Returns
## an empty text and the point, or an error text that tells why the tap is
## not possible: the node is missing, off the screen, or covered.
func locate(test_id: String) -> Dictionary:
	var node := find(test_id)
	if node == null:
		return {"error": "no visible node has the test ID \"%s\"" % test_id}
	var view := viewport().get_visible_rect()
	var point := Vector2.ZERO
	if node is Control:
		var control := node as Control
		var rect := control.get_global_rect()
		point = rect.get_center()
		if not view.has_point(point):
			return {"error": "\"%s\" is off the screen at %s" % [test_id, point]}
		var scroll := _scroll_parent(control)
		if scroll and not scroll.get_global_rect().has_point(point):
			return {"error": "\"%s\" is scrolled out of its scroll area" % test_id}
	elif node is Node3D:
		var center := (node as Node3D).global_position
		for child in node.get_children():
			if child is CollisionShape3D:
				center = (child as CollisionShape3D).global_position
				break
		var camera := viewport().get_camera_3d()
		if camera.is_position_behind(center):
			return {"error": "\"%s\" is behind the camera" % test_id}
		point = camera.unproject_position(center)
		if not view.has_point(point):
			return {"error": "\"%s\" is off the screen at %s" % [test_id, point]}
	else:
		return {"error": "\"%s\" is not a Control or a Node3D" % test_id}
	return {"error": "", "point": point, "node": node}


## Checks that nothing covers the node at the point. Returns an error text or "".
func _check_cover(node: Node, point: Vector2, test_id: String) -> String:
	var motion := InputEventMouseMotion.new()
	motion.position = to_screen(point)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await wait_frames(1)
	if not is_instance_valid(node) or not _is_shown(node):
		return "\"%s\" is gone from the screen" % test_id
	var hovered := viewport().gui_get_hovered_control()
	if node is Control:
		if hovered == null or not (hovered == node or (node as Control).is_ancestor_of(hovered)):
			return "\"%s\" is covered by %s" % [test_id, _describe(hovered)]
		return ""
	if hovered != null:
		return "\"%s\" is covered by the control %s" % [test_id, _describe(hovered)]
	var hit: Dictionary = main().pick(point)
	if hit.get("node") != node:
		return "\"%s\" is covered by %s" % [test_id, _describe(hit.get("node"))]
	return ""


func _describe(node: Variant) -> String:
	if node == null:
		return "nothing"
	var n := node as Node
	if n.has_meta("test_id"):
		return "\"%s\"" % n.get_meta("test_id")
	if n.get_parent() != null:
		return "%s (%s) of %s" % [n.name, n.get_class(), n.get_parent().name]
	return "%s (%s)" % [n.name, n.get_class()]


func _button_parent(control: Control) -> Button:
	var parent := control.get_parent()
	while parent:
		if parent is Button:
			return parent
		parent = parent.get_parent()
	return null


func _scroll_parent(control: Control) -> ScrollContainer:
	var parent := control.get_parent()
	while parent:
		if parent is ScrollContainer:
			return parent
		parent = parent.get_parent()
	return null


## Taps the node with the test ID. Returns an error text, or "" when the tap was sent.
## It does not record a failure. Use tap_id() for a normal step.
func try_tap_id(test_id: String) -> String:
	await _wait_stable(test_id)
	var where: Dictionary = await _tap_point(test_id)
	if where.error != "":
		return where.error
	var m: Node = main()
	var taps: int = m.world_taps
	# A control can go away with the tap (a button that closes its page).
	var in_world: bool = where.node is Node3D
	var target_id: int = (where.node as Object).get_instance_id() if is_instance_valid(where.node) else 0
	await tap(to_screen(where.point))
	# Report 0009, D-0009-33: the game picks in the frame after the tap. When it
	# picks another object than the driver did, the log shows what and where.
	if in_world and m.world_taps == taps:
		step("tap %s: the game had no tap on the world" % test_id)
	elif in_world:
		var hit: Dictionary = m.last_world_tap
		var picked: Variant = hit.get("node")
		var picked_id := (picked as Object).get_instance_id() if is_instance_valid(picked) else 0
		if picked_id != target_id:
			step("tap %s: the game picked %s (%s) at %s, not the point of the driver %s" % [test_id,
					hit.get("kind", ""), _describe(picked if is_instance_valid(picked) else null),
					hit.get("position"), where.point])
	return ""


## Finds a point of the node that no other object or control covers.
## Returns {error, point}. The error is "" when there is a point.
func _tap_point(test_id: String) -> Dictionary:
	var where := locate(test_id)
	if where.error != "":
		return where
	var cover: String = await _check_cover(where.node, where.point, test_id)
	# The check waits some frames. At a low frame rate, the UI can change in that
	# time (for example the phrasebook after a new line).
	if not is_instance_valid(where.node):
		return {"error": "%s is gone" % test_id, "point": Vector2.ZERO}
	if cover != "" and where.node is Node3D:
		# A player taps a part of the object that they can see. Try the center
		# dot and the corners of the shape.
		for point: Vector2 in _other_points(where.node):
			var other: String = await _check_cover(where.node, point, test_id)
			if not is_instance_valid(where.node):
				return {"error": "%s is gone" % test_id, "point": Vector2.ZERO}
			if other == "":
				step("tap %s: %s, so the tap goes to %s" % [test_id, cover, point])
				where.point = point
				cover = ""
				break
	where.error = cover
	return where


## Returns other screen points (base coordinates) on a 3D node: the center of
## the screen, and points between the center and the corners of its box shape.
func _other_points(node: Node3D) -> Array[Vector2]:
	var view := viewport().get_visible_rect()
	var camera := viewport().get_camera_3d()
	var result: Array[Vector2] = [view.get_center()]
	for child in node.get_children():
		var shape := child as CollisionShape3D
		if shape == null or not shape.shape is BoxShape3D:
			continue
		var half: Vector3 = (shape.shape as BoxShape3D).size * 0.35
		for corner: Vector3 in [Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(-1, -1, 1), Vector3(1, -1, 1),
				Vector3(-1, 1, -1), Vector3(1, 1, -1)]:
			var world := shape.global_transform * (corner * half)
			if not camera.is_position_behind(world):
				var point := camera.unproject_position(world)
				if view.has_point(point):
					result.append(point)
	return result


## Waits until a control is shown and its screen position does not change
## in two frames (a new panel needs some frames for its layout), and until
## the point of a 3D node stops (the view turns). It waits not more than 15
## frames, then the tap comes: a player taps a shop also when the camera moves.
func _wait_stable(test_id: String) -> void:
	# A 3D node waits too: at a low frame rate a turn of the view (as the turn
	# to the face of a person in a talk) ends in one frame, and the point of
	# the node moves with it (report 0031, D-0031-06: reply_modes in CI).
	var last := Vector2(-1, -1)
	for i in 15:
		var where := locate(test_id)
		if where.error == "" and where.point.distance_to(last) < 0.5:
			return
		last = where.get("point", Vector2(-1, -1))
		await wait_frames(1)


## Taps the node with the test ID. Records a failure when the node is
## missing, off the screen, or covered by another touchable object or control.
func tap_id(test_id: String) -> bool:
	var error: String = await try_tap_id(test_id)
	if error != "":
		fail("tap_id: " + error)
		return false
	step("tap " + test_id)
	return true


## Taps the floor at a 3D point. Records a failure when the point is off the
## screen, or when a control or a touchable object covers it.
func tap_floor(pos: Vector3) -> bool:
	var error: String = await try_tap_floor(pos)
	if error != "":
		fail("tap_floor: " + error)
		return false
	step("tap floor at (%.2f, %.2f)" % [pos.x, pos.z])
	return true


## With "wait_camera", it first waits (not more than 3 s) until the view
## stops, so that the point on the screen does not move during the tap.
func try_tap_floor(pos: Vector3, wait_camera := true) -> String:
	if wait_camera:
		var end := Time.get_ticks_msec() + 3000
		var still := 0
		while still < 5 and Time.get_ticks_msec() < end:
			still = still + 1 if state().view_settled else 0
			await wait_frames(1)
	var error: String = await check_floor_point(pos)
	if error != "":
		return error
	await tap(to_screen(viewport().get_camera_3d().unproject_position(pos)))
	return ""


## Returns "" when a tap can reach the floor at the 3D point, or the reason why not.
## It does not tap.
func check_floor_point(pos: Vector3) -> String:
	var camera := viewport().get_camera_3d()
	if camera.is_position_behind(pos):
		return "the point %s is behind the camera" % pos
	var point := camera.unproject_position(pos)
	if not viewport().get_visible_rect().has_point(point):
		return "the point %s is off the screen" % pos
	var motion := InputEventMouseMotion.new()
	motion.position = to_screen(point)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await wait_frames(1)
	var hovered := viewport().gui_get_hovered_control()
	if hovered != null:
		return "the point %s is covered by the control %s" % [pos, _describe(hovered)]
	var hit: Dictionary = main().pick(point)
	if hit.kind != "floor":
		return "the point %s is covered by %s" % [pos, _describe(hit.get("node"))]
	return ""


## Walks with tap to walk until the player is at the point (±0.5 m).
## It turns the view to the point with look drags first. Each tap goes not
## farther than "step" meters.
func walk_toward(x: float, z := 0.0, step := 6.0) -> bool:
	var stuck := 0
	for i in 16:
		var pos: Vector3 = state().player
		var to := Vector2(x - pos.x, z - pos.z)
		if to.length() < 0.5:
			return true
		var length := minf(to.length(), step)
		var target := Vector3(pos.x, pos.y, pos.z) + Vector3(to.x, 0, to.y).normalized() * length
		if to.length() > step:
			# On the way, walk on the middle line of the hẻm, away from the carts.
			target.z = clampf(target.z, -0.2, 0.6) if absf(target.x) < 30.0 else target.z
		await look_at_point(target + Vector3(0, 0.05, 0), 6.0, 25.0)
		# A cart or a person can cover the point. Then try a nearer point.
		var tapped := false
		for fraction: float in [1.0, 0.7, 0.45]:
			var point := Vector3(pos.x, pos.y, pos.z).lerp(target, fraction)
			if await check_floor_point(point) == "":
				await tap(to_screen(viewport().get_camera_3d().unproject_position(point)))
				tapped = true
				break
		if not tapped:
			# No floor point is free to tap: walk this part with the joystick.
			# In the hẻm, a cart can be between the player and the point. Then
			# go to the middle line first.
			if absf(pos.x) < 30.0 and absf(pos.z - 0.2) > 0.6:
				await stick_to(Vector3(pos.x, pos.y, 0.2))
			else:
				await stick_to(point_on_way(pos, target))
		await wait_idle()
		var now: Vector3 = state().player
		stuck = stuck + 1 if Vector2(now.x - pos.x, now.z - pos.z).length() < 0.2 else 0
		if stuck >= 3:
			break
	var end: Vector3 = state().player
	fail("the player does not come to (%.2f, %.2f): it stops at (%.2f, %.2f)" % [x, z, end.x, end.z])
	await screenshot("walk_stops")
	return false


## Walks to the point with the joystick only: it turns the view to the point
## with look drags, then holds the joystick forward for the time of the walk.
func stick_to(point: Vector3) -> bool:
	# A long walk along the hẻm goes by the free lane in the middle, as a
	# player steers past the carts and the people at the sides (plan 0004, R11a).
	var hem: Hem = main().hem
	var start: Vector3 = state().player
	var lane_z := hem.helper_z - 0.6
	if absf(point.x - start.x) > 3.0 and start.x < hem.end_x and absf(start.z - lane_z) > 0.3:
		await _stick_straight(Vector3(start.x, start.y, lane_z))
		await _stick_straight(Vector3(clampf(point.x, hem.start_x, hem.end_x - 0.5), start.y, lane_z))
	return await _stick_straight(point)


## Walks straight to the point with the joystick, without the free lane of
## stick_to(). Returns true when the player arrives (±0.6 m).
func stick_straight(point: Vector3) -> bool:
	return await _stick_straight(point)


const STEP_FRAMES := 6.0


func _stick_straight(point: Vector3) -> bool:
	# At four frames in a second, each walk goes past the point or stops before it by some tenths of a meter.
	for attempt in 5:
		var pos: Vector3 = state().player
		var flat := Vector2(point.x - pos.x, point.z - pos.z)
		if flat.length() < 0.4:
			return true
		await look_at_point(Vector3(point.x, pos.y + Player.EYE_HEIGHT, point.z), 1.5)
		# The stick moves the player for two frames more than the time. A short walk at a
		# low frame rate went past the point (PT-91, CI run 51568192921, frames of 0.28 s):
		# it has a slower stick, so that it takes STEP_FRAMES frames.
		var seconds := flat.length() / Player.WALK_SPEED
		var frame_time := Engine.time_scale / maxf(Engine.get_frames_per_second(), 1.0)
		var stick := clampf(seconds / (STEP_FRAMES * frame_time), 0.15, 1.0)
		await hold_stick(Vector2(0, -stick), seconds / stick)
		await wait_idle()
	var end: Vector3 = state().player
	return Vector2(point.x - end.x, point.z - end.z).length() < 0.6


func point_on_way(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x, from.y, to.z)


## Returns the joystick direction that walks in the world direction (on the ground).
func stick_for(world_direction: Vector3) -> Vector2:
	var yaw := deg_to_rad(float(state().yaw))
	var forward := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	# hold_stick() takes screen directions: up (negative y) is forward.
	return Vector2(world_direction.dot(right), -world_direction.dot(forward))


## Turns the view and walks until the node with the test ID is at 12 m or
## less and free to tap.
func bring_into_view(test_id: String) -> bool:
	var last_error := ""
	for i in 8:
		var node := find(test_id) as Node3D
		if node == null:
			break
		var center := _node_center(node)
		var pos: Vector3 = state().player
		var flat := Vector2(center.x - pos.x, center.z - pos.z)
		if flat.length() > 12.0:
			var target := Vector3(pos.x, 0, pos.z) + Vector3(flat.x, 0, flat.y).normalized() * 8.0
			# On the way, walk on the middle line of the hẻm: a point near the
			# house fronts can be behind a cart.
			if target.x < main().hem.end_x:
				target.z = clampf(target.z, -0.2, 0.6)
			if not await walk_toward(target.x, target.z, 8.0):
				return false
			continue
		await look_at_id(test_id)
		var where: Dictionary = await _tap_point(test_id)
		last_error = where.error
		if where.error == "":
			return true
		# Something covers the node: walk to a point in front of it, then try again.
		var main_node: Node = main()
		if center.x < main_node.hem.end_x:
			var front_z := 0.4 if i % 2 == 0 else -0.3
			await walk_toward(center.x + (1.5 if i % 2 == 0 else -1.5), front_z, 6.0)
		else:
			var near := Vector3(pos.x, 0, pos.z) + Vector3(flat.x, 0, flat.y).normalized() * minf(3.0, flat.length() - 2.0)
			await walk_toward(near.x, near.z, 6.0)
	fail("\"%s\" does not come into the view (%s)" % [test_id, last_error])
	return false


func _node_center(node: Node3D) -> Vector3:
	for child in node.get_children():
		if child is CollisionShape3D:
			return (child as CollisionShape3D).global_position
	return node.global_position


## Returns the screen point of a 3D position in viewport (base) coordinates.
func world_to_view(pos: Vector3) -> Vector2:
	return viewport().get_camera_3d().unproject_position(pos)


## Waits at the start of a scenario. The intro of plan 0001 is now the first
## message of cô Nga (plan 0003): it needs no answer.
func skip_intro() -> void:
	await wait_idle()


# --- The phone (plan 0003) -----------------------------------------------

## Raises the phone with a tap on the phone button.
func raise_phone() -> bool:
	if main().phone.up:
		return true
	await tap_id("phone.button")
	return expect(main().phone.up, "the phone is up")


## Lowers the phone with a tap on the phone button.
func lower_phone() -> bool:
	if not main().phone.up:
		return true
	await tap_id("phone.button")
	return expect(not main().phone.up, "the phone is down")


## Raises the phone and opens the app ("listen", "lens", "messages",
## "notebook", "clock", or "settings") from the home screen.
func open_app(app: String) -> bool:
	if not await raise_phone():
		return false
	var phone: Phone = main().phone
	if phone.app == app:
		return true
	if phone.app != "":
		await tap_id("phone.home")
	await tap_id("phone.app." + app)
	await wait_frames(3)
	return expect(phone.app == app, "the app %s is open, not \"%s\"" % [app, phone.app])


## Scrolls the app so that the control with the test ID shows (as a player
## scrolls with a finger).
func show_in_phone(test_id: String) -> void:
	var control := find(test_id) as Control
	if control == null:
		return
	var scroll := _scroll_parent(control)
	if scroll:
		scroll.ensure_control_visible(control)
		await wait_frames(3)


## Taps a control of the phone with the test ID. The phone must be up.
func tap_phone_id(test_id: String) -> bool:
	if not main().phone.up:
		fail("tap_phone_id(%s): the phone is down" % test_id)
		return false
	await show_in_phone(test_id)
	var ok := await tap_id(test_id)
	await wait_frames(3)
	return ok


## The visible subtitle: {speaker, lines, line_id, caption}, or an empty dictionary.
func subtitle() -> Dictionary:
	var subtitles: Subtitles = main().subtitles
	return subtitles.current.duplicate() if subtitles.visible else {}


## The entries of the Listen app: [{speaker, vi, en}] (the speaker as the app shows it).
func transcript() -> Array:
	return main().transcript_view()


## True while the person speaks a line (the audio plays at the head).
func audio_playing(npc_id: String) -> bool:
	var m: Node = main()
	return m.is_speaking(npc_id) and m.hem.npcs[npc_id].voice.playing


## Waits until the person speaks a line. Returns the line ID, or "" at the timeout.
## The introduction of a first talk (report 0003, D-0003-04) is not the
## line that the test waits for: with "skip_intro", it waits for the next line.
func wait_line(npc_id: String, timeout_s := 15.0, skip_intro := true) -> String:
	var m: Node = main()
	if not await wait_until_game(func() -> bool: return m.is_speaking(npc_id), timeout_s, "%s speaks" % npc_id, _guard(timeout_s)):
		return ""
	var line: String = m.speech[npc_id].line
	if skip_intro and Content.line(line).has("introduces"):
		if not await wait_until_game(func() -> bool: return m.is_speaking(npc_id) and m.speech[npc_id].line != line,
				timeout_s, "%s speaks after the introduction" % npc_id, _guard(timeout_s)):
			return ""
		line = m.speech[npc_id].line
	return line


## Waits until the talk waits for an answer (the phrasebook shows the replies).
func wait_answer(timeout_s := 20.0) -> bool:
	var m: Node = main()
	return await wait_until_game(func() -> bool: return not m.talk.is_empty() and m.talk.state == "answer",
			timeout_s, "the person waits for an answer", _guard(timeout_s))


## Turns to the person, taps the person, and waits for the first line.
## Returns the line ID, or "".
func talk_to(npc_id: String) -> String:
	await bring_into_view("npc." + npc_id)
	if not await tap_id("npc." + npc_id):
		return ""
	var line: String = await wait_line(npc_id, 30.0)
	if line == "":
		# Report 0009, D-0009-33: the state of the talk and of the walk.
		var m: Node = main()
		step("no line of %s: the talk %s, the walk target %s, the player at %s, walking %s" % [npc_id, m.talk,
				m._pending, m.player.global_position, m.player.walking])
	return line


## Answers with a reply of the phrasebook: "mode" is "play", "say", or
## "english". For "say", it also taps "I said it". The reply "say_again" is
## the "say again" phrase.
func answer(reply_id: String, mode: String) -> bool:
	if reply_id != "say_again" and not await wait_answer():
		return false
	if not await open_app("listen"):
		return false
	if not await tap_phone_id("reply.%s.%s" % [reply_id, mode]):
		return false
	if mode == "say":
		return await tap_phone_id("said.done")
	return true


## Waits until no person speaks and the talk does not wait for a step.
func wait_quiet(timeout_s := 20.0) -> bool:
	var m: Node = main()
	return await wait_until_game(func() -> bool: return m.speech.is_empty() and m._steps.is_empty(), timeout_s,
			"the people are quiet", _guard(timeout_s))


## Returns the collision objects that the player capsule goes into by more
## than 2 cm. A correct game returns an empty list. It only reads the physics.
func player_overlaps() -> Array:
	var player: Player = main().player
	var capsule := CapsuleShape3D.new()
	capsule.radius = Player.RADIUS - 0.02
	capsule.height = Player.HEIGHT - 0.04
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis(), player.global_position + Vector3(0, Player.HEIGHT / 2.0, 0))
	if player.is_riding():
		# Plan 0018: the capsule along the scooter (a little smaller than the body).
		capsule.radius = Player.RIDE_RADIUS - 0.02
		capsule.height = Player.RIDE_LENGTH - 0.04
		query.transform = player.global_transform * Transform3D(Basis(Vector3.RIGHT, PI / 2.0),
				Vector3(0, Player.RIDE_RADIUS + 0.03, -Player.RIDE_EYE_BACK))
	query.exclude = [player.get_rid()]
	query.collision_mask = Layers.SOLID | Layers.MOVING
	var hits := player.get_world_3d().direct_space_state.intersect_shape(query, 8)
	var names := []
	for hit: Dictionary in hits:
		names.append(str((hit.collider as Node).get_path()))
	return names


## Returns the distance from the eyes to the first solid object in the view
## direction, or INF. It only reads the physics.
func view_distance_to_solid() -> float:
	var player: Player = main().player
	var from := player.eye_position()
	var query := PhysicsRayQueryParameters3D.create(from, from + player.view_forward() * 50.0,
			Layers.SOLID | Layers.MOVING)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return INF
	return from.distance_to(hit.position)


# --- Screenshots ---------------------------------------------------------

## Waits for the frame to draw, then saves a numbered PNG.
func screenshot(shot_name: String) -> void:
	await wait_frames(2)
	await RenderingServer.frame_post_draw
	_shot_count += 1
	var file := "%03d-%s.png" % [_shot_count, shot_name]
	var image := viewport().get_texture().get_image()
	var error := image.save_png(out_dir.path_join(file))
	step("screenshot " + file, error == OK, "" if error == OK else "cannot save: error %d" % error)
	last_image = image


## The picture of the last screenshot.
var last_image: Image
## Report 0026, D-0026-34: a frame where one flat color covers more than this
## part shows nothing (an object just in front of the eye).
const FLAT_LIMIT := 0.5
## The colors within this value (0 to 1, in each channel) of the most common
## color are the same flat color. A sky has a gradient, and a lit surface has
## a texture: both are wider.
const FLAT_STEP := 0.025


## The part of a picture (every 4th pixel) that one flat color covers.
static func flat_part(image: Image) -> float:
	var counts := {}
	var colors: Array[Color] = []
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var c := image.get_pixel(x, y)
			colors.append(c)
			var bucket := Vector3i(int(c.r * 40.0), int(c.g * 40.0), int(c.b * 40.0))
			counts[bucket] = int(counts.get(bucket, 0)) + 1
	var best := Vector3i.ZERO
	var most := -1
	for bucket: Vector3i in counts:
		if counts[bucket] > most:
			most = counts[bucket]
			best = bucket
	var mode := Color((best.x + 0.5) / 40.0, (best.y + 0.5) / 40.0, (best.z + 0.5) / 40.0)
	var same := 0
	for c in colors:
		if absf(c.r - mode.r) <= FLAT_STEP and absf(c.g - mode.g) <= FLAT_STEP and absf(c.b - mode.b) <= FLAT_STEP:
			same += 1
	return float(same) / maxf(1.0, colors.size())


## Fails when one flat color covers more than FLAT_LIMIT of the last screenshot.
func expect_not_flat(what: String) -> bool:
	if last_image == null:
		return expect(false, "%s: no screenshot" % what)
	var part := flat_part(last_image)
	return expect(part <= FLAT_LIMIT, "%s: one flat color covers %.0f %% of the frame (at most %.0f %%)" % [
			what, part * 100.0, FLAT_LIMIT * 100.0])


## My place, for the record of the long frames (LongFrames).
func my_place() -> String:
	var m := main()
	var player: Node3D = m.player if m != null else null
	if player == null or not player.is_inside_tree():
		return ""
	return " at (%.0f, %.0f)" % [player.global_position.x, player.global_position.z]


# --- Read-only state -------------------------------------------------------

## Returns a read-only copy of the game state for the scenario.
func state() -> Dictionary:
	var m: Node = main()
	var player: Node3D = m.player
	var pos := player.global_position
	var hem: Node = m.hem
	var phone: Phone = m.phone
	var talk: Dictionary = m.talk
	var speaking := {}
	for npc_id: String in m.speech:
		speaking[npc_id] = m.speech[npc_id].line
	var result := {
		"world": m.world_name,
		"time": GameState.minutes,
		"time_text": GameClock.format_time(GameState.minutes),
		"day": GameState.day,
		"cards": GameState.cards.duplicate(),
		"player": pos,
		"walking": player.walking,
		"talk_npc": talk.get("npc", ""),
		"talk_state": talk.get("state", ""),
		"talk_line": talk.get("line", ""),
		"speaking": speaking,
		"subtitle": subtitle(),
		"listen_on": m.listen_on,
		"transcript_size": m.transcript.size(),
		"phone_up": phone.up,
		"app": phone.app,
		"phone_rect": phone.device.get_global_rect() if phone.up else Rect2(),
		"phone_button_rect": phone.button.get_global_rect(),
		"phone_dot": phone.has_dot(),
		"notification": phone.last_notification,
		"banner_visible": phone.banner_visible(),
		"messages": GameState.messages.map(func(message: Dictionary) -> String: return message.id),
		"unread": GameState.unread,
		"phrases": GameState.phrases.duplicate(true),
		"met": GameState.met.duplicate(),
		"subtitle_rect": m.subtitles.get_global_rect() if m.subtitles.visible else Rect2(),
		"stick_zone": m.stick_zone(),
		"walked_total_m": GameState.walked_total_m,
		# Plan 0018, R1: the clock in seconds, and the time of the frames of the run.
		"clock_s": GameState.minutes * 60.0 + GameState.seconds,
		"frame_s": Playtest.frame_s,
		"clock_running": GameState.clock_running,
		# Plan 0018: the scooter.
		"riding": player.is_riding(),
		"speed_kmh": player.ride_speed_kmh(),
		"heading": player.ride.heading if player.is_riding() else 0.0,
		"steer": player.ride.steer if player.is_riding() else 0.0,
		"lean": player.ride.lean if player.is_riding() else 0.0,
		"head_offset": player.head_offset,
		"ground_pitch": player.ground_pitch,
		"bumps": m.riding.bumps if m.riding != null else 0,
		"hit_note": m.player.hit_note,
		"climbing": m.player.is_climbing(),
		"touch_mode": m.touch_mode,
		"stick_visible": m.joystick.visible,
		"stick_resting": m.joystick.resting,
		"stick_center": m.joystick.center,
		"stick_rect": Rect2(m.joystick.center - Vector2.ONE * Joystick.RADIUS, Vector2.ONE * Joystick.RADIUS * 2.0) if m.joystick.visible else Rect2(),
		# Plan 0018, D12 and D13: the hint of the first rides and the name of the road.
		"hint_text": m.ride_hint_text(),
		"hint_rect": m.ride_hint_rect(),
		"road_sign": m.road_name_text(),
		"road_sign_rect": m.road_name_rect(),

		"lights_in_view": m.lights_in_view(),
		"view_settled": _view_settled(m),
		"yaw": player.yaw + player.gyro_yaw,
		"pitch": player.pitch + player.gyro_pitch,
		"target_yaw": player.target_yaw,
		"gyro_yaw": player.gyro_yaw,
		"gyro_pitch": player.gyro_pitch,
		"eye": player.eye_position(),
		"on_floor": player.is_on_floor(),
		"focus": m.focus_id,
		"action_visible": m.action_button.visible,
		"action_verb": m.action_button.text if m.action_button.visible else "",
		"joystick_visible": m.joystick.visible,
		"settings": GameState.settings.duplicate(),
		"fov": player.camera.fov,
		"sound": GameState.sound,
		"intro_done": bool(GameState.flag("intro_done")),
		"view_size": viewport().get_visible_rect().size,
		"debug_visible": m.debug_overlay.visible,
		"debug_text": m.debug_overlay.text,
	}
	if hem != null:
		result.merge({
			"clack_count": hem.clack_count,
			"clack_time": hem.clack_time,
			"tv_on": hem.tv.playing,
			"lights_on": hem.lights_on().size(),
			"shutters": _shutters(hem),
			"boats_in": hem.beach.boats_in.visible,
			"exercisers": hem.beach.exercisers.visible,
		})
	var world: VungTau = m.vung_tau
	if world != null:
		var road := world.road_at(pos)
		result.merge({
			"ground": world.ground_height(pos.x, pos.z),
			"road_name": road.get("name", ""),
			"road_type": road.get("type", ""),
			"detail_here": world.detail_at(pos),
			"chunks": world.loaded_counts(),
			"load_times": world.load_times.duplicate(),
			"fps": Engine.get_frames_per_second(),
			"sea_level": world.sea_level,
			"ridge_dry": world.is_ridge_dry(),
			"on_ridge": world.is_on_ridge(pos),
		})
	return result


## True when the player does not walk and the view does not turn.
func _view_settled(m: Node) -> bool:
	var player: Player = m.player
	return not player.walking and player.move_input == Vector2.ZERO \
			and absf(wrapf(player.target_yaw - player.yaw, -180.0, 180.0)) < 0.2 \
			and absf(player.target_pitch - player.pitch) < 0.2 and player.velocity.length() < 0.05


## Returns the shutter position of each shop: "open", "half", or "closed".
func _shutters(hem: Node) -> Dictionary:
	var names := {TubeHouse.Shutter.OPEN: "open", TubeHouse.Shutter.HALF: "half",
			TubeHouse.Shutter.CLOSED: "closed"}
	var result := {}
	for lot: Dictionary in Content.layout.lots:
		if lot.get("ground") == "shop" and lot.has("spot"):
			result[lot.spot] = names[hem.houses[lot.id].shutter]
	return result


## Returns the test IDs of the visible buttons of the open phone app.
func visible_choice_ids() -> Array[String]:
	var result: Array[String] = []
	var phone: Phone = main().phone
	if not phone.up:
		return result
	var controls: Array[Control] = []
	_collect_controls(phone.device, controls)
	for control in controls:
		if control is Button and control.has_meta("test_id"):
			result.append(control.get_meta("test_id"))
	return result


func _visible_controls() -> Array[Control]:
	var result: Array[Control] = []
	var root: Control = main().ui_root
	_collect_controls(root, result)
	return result


func _collect_controls(node: Node, result: Array[Control]) -> void:
	for child in node.get_children():
		if child is Control and (child as Control).is_visible_in_tree():
			result.append(child)
			_collect_controls(child, result)


## Returns the rectangle of each visible control, in viewport (base) coordinates,
## and tells if a label has more lines than it can show.
func ui_report() -> Array[Dictionary]:
	var report: Array[Dictionary] = []
	for control in _visible_controls():
		var entry := {
			"name": str(control.get_path()).get_file(),
			"path": str(control.get_path()),
			"class": control.get_class(),
			"test_id": control.get_meta("test_id", ""),
			"rect": control.get_global_rect(),
			"button": control is Button,
			"hidden_lines": false,
			"trimmed": false,
		}
		var scroll := _scroll_parent(control)
		if scroll:
			entry.scroll_rect = scroll.get_global_rect()
		# The text of a button must be inside the button.
		var button := _button_parent(control)
		if button and (control is Label) and (control as Label).text != "":
			entry.outside_button = not button.get_global_rect().grow(0.5).encloses(control.get_global_rect())
		if control is Label:
			var label := control as Label
			entry.lines = label.get_line_count()
			entry.visible_lines = label.get_visible_line_count()
			entry.hidden_lines = label.text != "" and label.get_visible_line_count() < label.get_line_count()
			if label.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING or label.clip_text:
				var font := label.get_theme_font("font")
				var font_size := label.get_theme_font_size("font_size")
				var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				entry.trimmed = width > label.size.x + 0.5
		elif control is RichTextLabel:
			var rich := control as RichTextLabel
			entry.lines = rich.get_line_count()
			entry.visible_lines = rich.get_visible_line_count()
			entry.hidden_lines = rich.get_visible_line_count() < rich.get_line_count() \
					or rich.get_content_height() > rich.size.y + 1.0
		report.append(entry)
	return report


# --- The Vũng Tàu world (plan 0005) ------------------------------------------

## The world of plan 0005, or null in the hẻm world.
func world() -> VungTau:
	return main().vung_tau


## Waits until each chunk has the detail that it needs at the camera position.
## Returns false at the timeout.
func wait_ground(timeout_s := 30.0) -> bool:
	await wait_frames(2)
	var w := world()
	var ok := await wait_until(func() -> bool:
		return w != null and w.is_settled(), timeout_s, "the ground is ready")
	if not ok and w != null:
		step("the ground waits for: %s" % w.unsettled_reason(), false)
	return ok


# --- Fixed views (plan 0004) --------------------------------------------------

## Makes the area where the player stands ready, with all the parts of the
## showcase of Bãi Trước (report 0026, D-0026-12: the world builds them in
## steps near the area). A setup step, as start_at(): the player is at the
## start point near the area. Returns false when the parts are not there.
func wait_showcase(timeout_s := 120.0) -> bool:
	var w := world()
	if w == null or w.showcase == null:
		return false
	w.prepare_at(main().player.global_position)
	var ok: bool = await wait_until(func() -> bool: return w.showcase.is_built(), timeout_s,
			"the showcase has all its parts")
	if ok:
		step("the showcase has all its parts")
	return ok


## Puts the camera at a fixed viewpoint for a screenshot (PT-25, PT-28, PT-32,
## and PT-33). The player stops: physics does not move it until fly_end(). This
## is a test setup step, the same as --start-time.
func fly_to(eye: Vector3, look_at: Vector3) -> void:
	var player: Player = main().player
	player.set_physics_process(false)
	var to := look_at - eye
	var yaw := rad_to_deg(atan2(-to.x, -to.z))
	var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	player.place(eye - Vector3(0, Player.EYE_HEIGHT, 0), yaw, pitch)
	# I cannot go there in one step in the game. The sidewalks build in steps of
	# 4 ms in a frame, and on High in CI a frame takes 1 s or more (CI run
	# 51133435050, parked_motorbikes).
	if world() != null and world().data_lots != null:
		world().data_lots.build_all()
	await wait_frames(2)


## Turns the view of the player to a point in one step, also to a thing that moves (a test setup step).
func turn_now(point: Vector3) -> void:
	var player: Player = main().player
	var to := point - player.eye_position()
	player.place(player.global_position, rad_to_deg(atan2(-to.x, -to.z)), rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())))


func fly_end() -> void:
	main().player.set_physics_process(true)


## The fixed views of the hẻm for the look review and the budget (PT-25, PT-32):
## [{name, eye, target}].
func hem_views() -> Array[Dictionary]:
	var hem: Hem = main().hem
	var half := hem.hem_width / 2.0
	var mid := (hem.start_x + hem.end_x) / 2.0
	return [
		{"name": "along", "eye": Vector3(hem.start_x + 1.0, 1.6, 0.2), "target": Vector3(hem.end_x, 3.0, -0.2)},
		{"name": "back", "eye": Vector3(hem.end_x - 1.0, 1.6, -0.2), "target": Vector3(hem.start_x, 4.0, 0.2)},
		{"name": "fronts", "eye": Vector3(mid, 1.6, half - 0.4), "target": Vector3(mid + 3.0, 6.0, -half)},
		{"name": "roofs", "eye": Vector3(mid - 14.0, 26.0, 18.0), "target": Vector3(mid, 4.0, 0.0)},
		{"name": "top", "eye": Vector3(mid, 40.0, 7.5), "target": Vector3(mid, 0.0, 0.0)},
	]


# --- Keyboard, mouse, and gamepad (plan 0004) ----------------------------------

## Presses a key. With "hold_s", the key stays down for that time. With
## "alt", the key event has Alt down, as a player who holds Alt and presses the
## key (report 0034, D-0034-01: Alt+Enter).
func key(keycode: Key, hold_s := 0.0, alt := false) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = keycode
	down.keycode = keycode
	down.alt_pressed = alt
	down.pressed = true
	Input.parse_input_event(down)
	if hold_s > 0.0:
		await wait_seconds(hold_s)
	else:
		await wait_frames(2)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await wait_frames(2)
	step("key %s%s" % ["Alt+" if alt else "", OS.get_keycode_string(keycode)])


## A click of a real mouse (not a touch) at a screen point.
func mouse_click(screen: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = pressed
		event.position = screen
		event.global_position = screen
		Input.parse_input_event(event)
		await wait_frames(2)
	step("mouse click %s at (%d, %d)" % ["right" if button == MOUSE_BUTTON_RIGHT else "left", screen.x, screen.y])


## A movement of a real mouse, in pixels.
func mouse_move(relative: Vector2, steps := 6) -> void:
	for i in steps:
		var event := InputEventMouseMotion.new()
		event.device = 0
		event.relative = relative / steps
		event.position = to_screen(viewport().get_visible_rect().size / 2.0)
		Input.parse_input_event(event)
		await wait_frames(1)
	step("mouse move (%d, %d)" % [relative.x, relative.y])


## Presses a gamepad button.
func pad_button(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_frames(2)
	step("gamepad button %d" % button)


## Holds a gamepad stick (left or right) in a direction for a time.
func pad_stick(right: bool, direction: Vector2, seconds: float) -> void:
	var axes := [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y] if right else [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]
	for value: Vector2 in [direction, Vector2.ZERO]:
		for i in 2:
			var event := InputEventJoypadMotion.new()
			event.device = 0
			event.axis = axes[i]
			event.axis_value = value[i]
			Input.parse_input_event(event)
		if value != Vector2.ZERO:
			await wait_seconds(seconds)
	await wait_frames(2)
	step("gamepad %s stick (%.1f, %.1f) for %.1f s" % ["right" if right else "left", direction.x, direction.y, seconds])


## Turns the view with a real mouse (the cursor is captured) until the 3D
## point is at the center dot. Returns true when it is there.
func mouse_look_at(point: Vector3, tolerance := 2.0, timeout_s := 30.0) -> bool:
	var end := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < end:
		var s := state()
		var to: Vector3 = point - s.eye
		var want_yaw := rad_to_deg(atan2(-to.x, -to.z))
		var want_pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
		var error_yaw: float = wrapf(want_yaw - float(s.yaw), -180.0, 180.0)
		var error_pitch: float = clampf(want_pitch, -Player.PITCH_LIMIT, Player.PITCH_LIMIT) - float(s.pitch)
		if absf(error_yaw) <= tolerance and absf(error_pitch) <= tolerance:
			return true
		var per_pixel := float(s.settings.mouse_sensitivity) * DesktopControls.MOUSE_DEG_PER_PIXEL
		var invert := -1.0 if s.settings.invert_y else 1.0
		await mouse_move(Vector2(-error_yaw / per_pixel, -error_pitch / per_pixel * invert))
		await _wait_still(5.0)
	fail("the mouse does not turn the view to %s" % point)
	return false


## The center of a control with the test ID, in screen coordinates.
func screen_center_of(test_id: String) -> Vector2:
	var control := find(test_id) as Control
	return to_screen(control.get_global_rect().get_center()) if control else Vector2(-1, -1)


## Turns the view with the right stick of a gamepad until the 3D point is at
## the center dot. Returns true when it is there.
func pad_look_at(point: Vector3, tolerance := 3.0, timeout_s := 40.0) -> bool:
	var end := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < end:
		var s := state()
		var to: Vector3 = point - s.eye
		var want_yaw := rad_to_deg(atan2(-to.x, -to.z))
		var want_pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
		var error_yaw: float = wrapf(want_yaw - float(s.yaw), -180.0, 180.0)
		var error_pitch: float = clampf(want_pitch, -Player.PITCH_LIMIT, Player.PITCH_LIMIT) - float(s.pitch)
		if absf(error_yaw) <= tolerance and absf(error_pitch) <= tolerance:
			return true
		var speed := float(s.settings.look_sensitivity) * DesktopControls.STICK_DEG_PER_SECOND
		var invert := -1.0 if s.settings.invert_y else 1.0
		# One axis at a time. A small error uses a small push of the stick, so
		# that one frame at a low frame rate does not turn too far.
		var error := error_yaw if absf(error_yaw) > tolerance else error_pitch
		# The turn rate after the deadzone (see DesktopControls._stick()).
		var rate := clampf(absf(error) / 40.0, 0.03, 0.6)
		var push := DesktopControls.STICK_DEADZONE + rate * (1.0 - DesktopControls.STICK_DEADZONE)
		var seconds := absf(error) / (speed * rate)
		if absf(error_yaw) > tolerance:
			await pad_stick(true, Vector2(-signf(error_yaw) * push, 0), seconds)
		else:
			await pad_stick(true, Vector2(0, -signf(error_pitch) * invert * push), seconds)
		await _wait_still(5.0)
	fail("the right stick does not turn the view to %s" % point)
	return false


## Presses the D-pad until the gamepad selects the phone button with the test ID.
func pad_select(test_id: String) -> bool:
	var phone: Phone = main().phone
	for i in phone.pad_buttons().size() + 1:
		var selected := phone.pad_selected()
		if selected != null and selected.get_meta("test_id", "") == test_id:
			return true
		await pad_button(JOY_BUTTON_DPAD_DOWN)
	fail("the D-pad does not select %s" % test_id)
	return false


## Plays the game faster, for the long walks of PT-34 to PT-37 under lavapipe.
## The player walks at the same speed in game time.
func set_time_scale(scale: float) -> void:
	Engine.time_scale = scale


## Plan 0018, R2: a setup step for a play test that needs the world of one
## minute (the clock runs with the frames): the clock stays at its time.
func hold_clock() -> void:
	GameState.clock_held = true


## A setup step, as hold_clock(): the walkers of the showcase stop and go out
## of the world (no model, no body), so that a walk on a fixed way does not
## depend on where they are at the time of the test. They walk with the
## frames, also with the clock held: in CI (report 0031, round 4, run 493) a
## walker stood in opening 4 of PT-77 and waited for the player there. Gives
## the count of the walkers.
func clear_walkers() -> int:
	var w := world()
	if w == null or w.showcase == null or w.showcase.people == null:
		return 0
	var people: ShowcasePeople = w.showcase.people
	people.process_mode = Node.PROCESS_MODE_DISABLED
	for entry: Dictionary in people.walkers:
		var model: WorldModel = entry.model
		model.visible = false
		model.set_animation_active(false)
		if entry.has("shape"):
			(entry.shape as CollisionShape3D).disabled = true
		if entry.has("body"):
			(entry.body as CollisionObject3D).collision_layer = 0
	return people.walkers.size()


## A setup step at the start of a phase: puts the player at the point, makes
## the ground there, and waits until it is ready. It is the same kind of step
## as --start-time: a long walk in phases starts where the last phase stopped.
## On the floor of a known place (the deck of the jetty), the player stands on it.
## "on" is the height of another floor there (for example the walk on the sea
## wall of the showcase), or -INF.
func start_at(point: Vector3, yaw: float, on := -INF) -> void:
	var w := world()
	w.prepare_at(point)
	var floor_y := w.places.floor_at(point.x, point.z) if w.places != null else -INF
	point.y = maxf(maxf(w.ground_height(point.x, point.z), floor_y), on) + 0.05
	main().player.place(point, yaw)
	await wait_ground(60.0)


## A route along the road with the name, from the point nearest to "start",
## in the direction with the longer road. The road can be in more than one OSM way.
func road_route(road_name: String, start: Vector3, length: float) -> PackedVector3Array:
	var lines: Array[PackedVector3Array] = []
	for road: Dictionary in world().data.roads:
		if road.name != road_name:
			continue
		var line := PackedVector3Array()
		for p: Array in road.points:
			line.append(Vector3(p[0], p[1], p[2]))
		lines.append(line)
	if lines.is_empty():
		return PackedVector3Array()
	var best_line := 0
	var best_index := 0
	var best_distance := INF
	for l in lines.size():
		for i in lines[l].size():
			var d := Vector2(lines[l][i].x - start.x, lines[l][i].z - start.z).length()
			if d < best_distance:
				best_distance = d
				best_line = l
				best_index = i
	var forward := _follow(lines, best_line, best_index, 1, length)
	var backward := _follow(lines, best_line, best_index, -1, length)
	return forward if _length(forward) >= _length(backward) else backward


func _follow(lines: Array[PackedVector3Array], line: int, index: int, step: int, length: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	var used := {line: true}
	var current := lines[line]
	var i := index
	while _length(result) < length:
		while i >= 0 and i < current.size():
			result.append(current[i])
			i += step
		# The next way of the road starts or ends at the last point.
		var last := result[result.size() - 1]
		var found := false
		for l in lines.size():
			if used.has(l):
				continue
			var a := lines[l][0]
			var b := lines[l][lines[l].size() - 1]
			if Vector2(a.x - last.x, a.z - last.z).length() < 2.0:
				current = lines[l]
				i = 1
				step = 1
				found = true
			elif Vector2(b.x - last.x, b.z - last.z).length() < 2.0:
				current = lines[l]
				i = current.size() - 2
				step = -1
				found = true
			if found:
				used[l] = true
				break
		if not found:
			break
	return result


## The length of a route on the ground (x, z).
static func route_length(route: PackedVector3Array) -> float:
	return _length(route)


static func _length(line: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, line.size()):
		total += Vector2(line[i].x - line[i - 1].x, line[i].z - line[i - 1].z).length()
	return total


## ride_along() with "stick_only": the up part of the stick in a tight turn.
const STICK_ONLY_TURN_UP := 0.3
## A person on foot sees a trunk this far ahead, and goes past it with this room (m).
const TRUNK_LOOK_M := 8.0
const TRUNK_ROOM_M := 0.3
## So long I stand still when the scooters stop before me on the road (s).
const WAIT_S := 3.0


## Plan 0018, R10: rides the route on the scooter with the joystick (real
## input: one touch on the left half, its drag point moves in each frame), as
## stick_along() walks one. The part of the drag that is up is the speed that
## the rider wants (D10), down is the brake, and to the sides the handlebars.
## The handlebars turn to a point ahead on the route (the pure pursuit of a
## two-wheeler: the turn that takes the wheelbase to the point), and the speed
## is the speed asked, less in a turn (at most 3 m/s² to the side) and, with
## "stop", less near the end (a slowing of 3 m/s²); the brake only when the
## engine (1.5 m/s²) does not slow the scooter enough.
## "check" runs in each frame. Returns true when the scooter is within 1 m of
## the distance "to" along the route, or when "until" returns true. With
## "shot", the screenshot of that name is taken then, before the thumb lets
## go of the stick. With "stick_only" (plan 0018, D10, D11): no brake; the
## stick up gives the speed, and hard to the side makes a turn tight. A play
## test of the town can use it to go far fast. "most_speed" gives the most speed
## that the rider wants now (m/s; PT-98: a vehicle comes into the way of the
## rider). While it is about 0 the rider waits, and the ride does not fail.
func ride_along(route: PackedVector3Array, to: float, speed_kmh := 40.0, check := Callable(),
		stop := false, max_s := 170.0, until := Callable(), shot := "", stick_only := false,
		most_speed := Callable(), aside := Callable()) -> bool:
	if not state().riding:
		fail("ride_along: the player does not ride a scooter")
		return false
	var hook := func() -> void:
		if check.is_valid():
			check.call()
	_tree.process_frame.connect(hook)
	if _ride_finger.is_empty():
		# The search takes some frames. On a scooter that goes, the game stands still for it (PT-99, plan 0037, R10).
		_tree.paused = state().speed_kmh > 1.0
		var free := await _free_point("stick")
		_tree.paused = false
		var press := InputEventScreenTouch.new()
		press.index = 0
		press.position = to_screen(free)
		press.pressed = true
		Input.parse_input_event(press)
		await wait_frames(1)
		_ride_finger = [free, press.position]
	var start: Vector2 = _ride_finger[0]
	var last: Vector2 = _ride_finger[1]
	var timer := _tree.create_timer(max_s, false, true)
	var best := route_distance(route, state().player)
	var still_s := 0.0
	var frame_before: float = Playtest.frame_s
	# The time of the last frame (s of the game).
	var frame := 0.02
	var reached := false
	var waits := false
	while true:
		var s := state()
		if not s.riding:
			fail("ride_along: the player got off the scooter")
			break
		var pos: Vector3 = s.player
		var here := route_distance(route, pos)
		if here >= to - 1.0 or (until.is_valid() and until.call()):
			reached = true
			if shot != "":
				# The screenshot while the thumb still holds the stick (a turn
				# shows its lean: report 0018, D-0018-04). The game stands still for the picture: it takes a
				# second or more, and the scooter went into a tree beside a narrow street (PT-99, plan 0037, R10).
				_tree.paused = true
				await screenshot(shot)
				_tree.paused = false
			break
		var v: float = s.speed_kmh / 3.6
		var front := Basis(Vector3.UP, deg_to_rad(s.heading)) * Vector3(0, 0, -1)
		var right := front.cross(Vector3.UP)
		var ahead := clampf(v * 1.2, 5.0, 16.0)
		var target := route_point(route, minf(here + ahead, to + 2.0))
		if aside.is_valid():
			# Past a slow vehicle, on its left side (scripts/playtest_rider.gd).
			var before := route_point(route, minf(here + ahead, to + 2.0) - 1.0)
			target += Vector3(target.x - before.x, 0.0, target.z - before.z).normalized().cross(Vector3.DOWN) * float(aside.call())
		var flat := Vector3(target.x - pos.x, 0.0, target.z - pos.z)
		var alpha := atan2(flat.dot(right), flat.dot(front))
		var curvature := 2.0 * sin(alpha) / maxf(flat.length(), 1.0)
		var steer := rad_to_deg(atan(ScooterMotion.WHEELBASE * curvature))
		var max_steer := ScooterMotion.max_steer_at(v)
		var steer_input := clampf(steer / max_steer, -1.0, 1.0)
		var beside: int = aside.get_object().beside() if aside.is_valid() and aside.get_object().has_method("beside") else 0
		if absi(beside) == 1:
			# As the scooter there, or away from it.
			var with_it := Vector2(front.x, front.z).angle_to(aside.get_object().beside_way)
			var turn := clampf(rad_to_deg(atan(ScooterMotion.WHEELBASE * 2.0 * sin(with_it) / 5.0)) / max_steer, -1.0, 1.0)
			if steer_input * beside > 0.0 or turn * beside < 0.0:
				steer_input = minf(minf(steer_input, turn), 0.0) if beside > 0 else maxf(maxf(steer_input, turn), 0.0)
			else:
				beside = 0
		elif steer_input * beside > 0.0:
			# A car is there: straight on, and slowly. A scooter: a little slower, and it goes past.
			steer_input = 0.0
		else:
			beside = 0
		# The speed: less in the turns of the next 25 m, and near the end with "stop".
		var want := speed_kmh / 3.6 if beside == 0 else minf(speed_kmh / 3.6, RIDE_BESIDE if absi(beside) == 2 else maxf(v * 0.75, RIDE_BESIDE))
		var knob: Vector2
		if stick_only:
			# Plan 0018, D10, D11: up for the speed, then hard to the side for a
			# turn that the speed now cannot make; no brake.
			if absf(steer_input) >= ScooterMotion.TIGHT_FROM:
				knob = Vector2(signf(steer_input), -STICK_ONLY_TURN_UP).normalized()
			else:
				knob = Vector2(steer_input, -want / ScooterMotion.TOP_SPEED).limit_length(1.0)
		else:
			var bend := _route_bend(route, here, minf(here + 25.0, to))
			if bend > 0.001:
				want = minf(want, sqrt(3.0 / bend))
			if stop:
				want = minf(want, sqrt(2.0 * 3.0 * maxf(to - here, 0.0)))
			if most_speed.is_valid():
				var most: float = most_speed.call()
				want = minf(want, most)
				waits = most < 0.5
			# D10: the up part of the stick is the speed that the rider wants; the
			# engine slows the scooter at 1.5 m/s². The brake (down) only when the
			# scooter must slow more than the engine does.
			var up := clampf(want / ScooterMotion.TOP_SPEED, 0.0, 1.0)
			var y := -up
			# The brake takes at most the speed that is too much in one frame: in a frame of 0.5 s it took the speed from 12 to
			# -2 km/h, and the scooter rolled back into the vehicle behind it (PT-99, 2026-12-27).
			if want < 0.0:
				# The rider pushes the scooter back (scripts/playtest_rider.gd). Going back, the front turns to the other side: with the
				# same turn, the scooter then had the parked vehicle before its front wheel again (PT-99, 2026-12-30, day 186).
				y = 1.0
				steer_input = -steer_input
				# The way starts again here: one push back is not always enough, and the rider had 4 s to be past the old place.
				best = here
			elif v > want + 1.5:
				y = clampf(minf((v - want) * 0.5, (v - want) / (ScooterMotion.BRAKE * frame)), 0.0, 1.0)
			elif want < 0.1 and v > 0.1:
				# A stop: with no brake the scooter rolled on for up to 0.75 m, into the side of a scooter that crossed (PT-98 run 4
				# in CI, 2026-12-26: 4.5 km/h).
				y = minf(v / (ScooterMotion.BRAKE * frame), 1.0)
			# Under 0.8 to the side: the tight turn of D11 is for a turn that the
			# speed now cannot make.
			if absf(steer_input) < 1.0:
				steer_input = clampf(steer_input, -0.79, 0.79)
			knob = Vector2(steer_input, y)
			if knob.length() > 1.0:
				knob = knob.normalized()
		var at := to_screen(start + knob * Joystick.RADIUS)
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = at
		drag.relative = at - last
		drag.screen_relative = drag.relative
		Input.parse_input_event(drag)
		last = at
		await wait_frames(1)
		# A stop: no progress along the route for 4 s of game time.
		var frame_now: float = Playtest.frame_s
		if here > best + 0.3:
			best = here
			still_s = 0.0
		elif waits:
			still_s = 0.0
		else:
			still_s += frame_now - frame_before
		frame = maxf(frame_now - frame_before, 0.001)
		frame_before = frame_now
		if still_s > 4.0:
			fail("ride_along: the scooter does not go on along the route at %.0f m: it stands at %s" % [here, pos])
			await screenshot("ride_stops")
			break
		if timer.time_left <= 0.0:
			fail("ride_along: the ride takes more than %.0f s" % max_s)
			break
	_ride_finger[1] = last
	if not reached or not ride_goes_on:
		await end_ride()
	_tree.process_frame.disconnect(hook)
	return reached


## The speed of the rider beside a car, on the side where the way goes (m/s).
const RIDE_BESIDE := 2.5
## The finger that holds the stick of the scooter: its place, and where it is now (on the screen); empty for no finger.
var _ride_finger: Array = []
## True: ride_along() leaves the finger on the stick at the end of its part, and the next one goes on with it. To let go and
## to touch again takes 8 frames, and the scooter rolled on with no steering: 10 m at 4 frames in a second. It came 1.4 m
## from its line after a corner, and touched a house (PT-99 in CI, 2026-12-25).
var ride_goes_on := false


## Lets go of the stick of the scooter.
func end_ride() -> void:
	if _ride_finger.is_empty():
		return
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.position = _ride_finger[1]
	release.pressed = false
	_ride_finger = []
	Input.parse_input_event(release)
	await wait_frames(1)


## The turn of the route between two distances: the change of its direction
## (rad) for each meter, the largest of its parts of 5 m.
static func _route_bend(route: PackedVector3Array, from: float, to: float) -> float:
	var most := 0.0
	var d := from
	while d + 5.0 <= to:
		var a := route_point(route, d)
		var b := route_point(route, d + 2.5)
		var c := route_point(route, d + 5.0)
		var one := Vector2(b.x - a.x, b.z - a.z)
		var two := Vector2(c.x - b.x, c.z - b.z)
		if one.length() > 0.1 and two.length() > 0.1:
			most = maxf(most, absf(one.angle_to(two)) / 2.5)
		d += 2.5
	return most


## The point of the route at the distance from its start.
static func route_point(route: PackedVector3Array, distance: float) -> Vector3:
	var left := distance
	for i in range(1, route.size()):
		var part := Vector2(route[i].x - route[i - 1].x, route[i].z - route[i - 1].z).length()
		if left <= part and part > 0.0:
			return route[i - 1].lerp(route[i], left / part)
		left -= part
	return route[route.size() - 1]


## The distance along the route of the route point nearest to the point.
static func route_distance(route: PackedVector3Array, point: Vector3) -> float:
	var best := 0.0
	var best_gap := INF
	var walked := 0.0
	var p := Vector2(point.x, point.z)
	for i in range(1, route.size()):
		var a := Vector2(route[i - 1].x, route[i - 1].z)
		var b := Vector2(route[i].x, route[i].z)
		var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
		var gap := p.distance_to(closest)
		if gap < best_gap:
			best_gap = gap
			best = walked + a.distance_to(closest)
		walked += a.distance_to(b)
	return best


## The bodies within 0.25 m of me at the height of my body, each with its place: what stops me on a walk.
func things_beside(player: Player) -> PackedStringArray:
	var shape := CylinderShape3D.new()
	shape.radius = Player.RADIUS + 0.25
	shape.height = 1.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), player.global_position + Vector3(0.0, 0.95, 0.0))
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	var names := PackedStringArray()
	for hit: Dictionary in player.get_world_3d().direct_space_state.intersect_shape(query, 8):
		var body: Node = hit.collider
		var part := ""
		if body is CollisionObject3D and hit.shape >= 0:
			var owner := (body as CollisionObject3D).shape_find_owner(hit.shape)
			var at: Vector3 = ((body as Node3D).global_transform * (body as CollisionObject3D).shape_owner_get_transform(owner)).origin
			part = " shape %d at (%.1f, %.1f, %.1f)" % [hit.shape, at.x, at.y, at.z]
		names.append("%s%s" % [body.get_path(), part])
	var ahead := -player.camera.global_basis.z
	var hit := player.move_and_collide(Vector3(ahead.x, 0.0, ahead.z).normalized() * 0.4, true)
	if hit != null:
		names.append("in front of me %s, %.2f m over my feet, normal %s" % [(hit.get_collider() as Node).get_path(),
				hit.get_position().y - player.global_position.y, hit.get_normal()])
	return names


## A place beside the first trunk between me and a place, on the side where I am, or the place itself: a person sees a
## trunk and goes past it. PT-93 in CI (2026-12-25): a walker put me beside the route, and I pressed against a trunk for
## 6 s, to the end of the hold.
func _past_trunk(from: Vector3, to: Vector3) -> Vector3:
	var w := world()
	if w == null or w.street_trees == null:
		return to
	var at := Vector2(from.x, from.z)
	var way := Vector2(to.x, to.z) - at
	var near := minf(way.length(), TRUNK_LOOK_M)
	if near < 0.1:
		return to
	way = way.normalized()
	var side := Vector2(-way.y, way.x)
	var first := near
	var out := to
	for trunk in w.street_trees.trunks_near(at, near + 1.0):
		var rel := Vector2(trunk.x, trunk.z) - at
		var room := trunk.w + Player.RADIUS + TRUNK_ROOM_M
		var along := rel.dot(way)
		if along < 0.0 or along > first or absf(rel.dot(side)) > room - 0.1:
			continue
		first = along
		var past := Vector2(trunk.x, trunk.z) - side * (room if rel.dot(side) >= 0.0 else -room)
		out = Vector3(past.x, to.y, past.y)
	return out


## True when I press against a trunk.
func _at_a_trunk() -> bool:
	var w := world()
	var player: Player = main().player
	if w == null or w.street_trees == null or player.get_real_velocity().length() > 0.3:
		return false
	var at := Vector2(player.global_position.x, player.global_position.z)
	for trunk in w.street_trees.trunks_near(at, 1.5):
		if at.distance_to(Vector2(trunk.x, trunk.z)) < trunk.w + Player.RADIUS + 0.12:
			return true
	return false


## The vehicles of the traffic near a point, for the record of a walk: the number, the place from me, and the speed.
func _vehicles_near(me: Vector3, far: float) -> String:
	var out := PackedStringArray()
	if world() == null or world().traffic == null:
		return ""
	for v: Dictionary in world().traffic.vehicles():
		var at: Vector3 = v.pos
		if at.distance_to(me) < far + (v.size as Vector3).z / 2.0:
			out.append("%d%s (%.1f, %.1f) %.1f m/s" % [v.id, " wide" if v.wide else "", at.x - me.x, at.z - me.z, (v.vel as Vector2).length()])
	return ", ".join(out)


## True when a vehicle of the traffic that stands or goes slowly is near me.
func _a_vehicle_stops_me(me: Vector3) -> bool:
	if world() == null or world().traffic == null:
		return false
	for v: Dictionary in world().traffic.vehicles():
		if (v.vel as Vector2).length() < 1.5 and (v.pos as Vector3).distance_to(me) < 2.0 + (v.size as Vector3).z / 2.0:
			return true
	return false


## Walks along the route with the joystick from "from" to "to" meters: it turns
## the view to a point "ahead" meters further on the route, then holds the
## joystick forward. "check" runs each frame of the walk. With "may_stop", a
## stop on the way (for example at deep water) is not a failure. "max_hold" is
## the longest hold of the joystick before the view turns again (game seconds).
## With "need_progress", a hold that does not take the player 0.3 m on along
## the route counts as a stop too (a player that slides to and fro).
func stick_along(route: PackedVector3Array, to: float, check := Callable(), ahead := 12.0,
		may_stop := false, max_hold := 8.0, need_progress := false, around := Callable()) -> bool:
	var hook := func() -> void:
		if check.is_valid():
			check.call()
	_tree.process_frame.connect(hook)
	var stuck := 0
	# In the traffic: I go around a scooter that stops before me in small steps of less than 0.5 m (PT-108, CI run 51986953260,
	# 2026-12-26: after four of them the test said that I do not move). After three of them I stand still for WAIT_S, as a person
	# does: the scooters stopped because of me, and now they go on.
	var most_stuck := 12 if around.is_valid() else 4
	# A curb or a wall does not go away. With no slow vehicle near me, four small steps are enough (PT-105, CI run 52014847057), and
	# two when I may stop and walk around it (PT-105, CI run 52343040061: two such stops, and the walk was longer than 180 s).
	var before_a_wall := 0
	var most_at_a_wall := 2 if may_stop else 4
	var reached := false
	while true:
		var pos: Vector3 = state().player
		var here := route_distance(route, pos)
		if here >= to - 1.0:
			reached = true
			break
		# Near a sharp turn (a hairpin), the aim point is near, so that the walk does
		# not cut the corner.
		# After a step without movement, or away from the middle of the route,
		# aim at a near point of the route.
		var now := route_point(route, here)
		var off := Vector2(pos.x - now.x, pos.z - now.z).length()
		# The game time of a frame and the walk in it: at a low frame rate (for
		# example PLAYTEST_MAX_FPS=3 at a time scale of 6), a frame is about 2 s
		# of game time, so a hold ends up to a frame late. The near aim point and
		# the room off the middle of the route grow with the walk of a frame
		# (report 0026, D-0026-01). After a stop, and at a sharp turn, the aim
		# point stays 4 m ahead, so that the walk does not cut a narrow corner
		# (the passage to the jetty of Cầu Đá). At a normal frame rate nothing
		# changes.
		var frame_time := Engine.time_scale / maxf(Engine.get_frames_per_second(), 1.0)
		var frame_walk := minf(Player.WALK_SPEED * frame_time, 3.0)
		var near := maxf(4.0, 3.0 * frame_walk)
		var step := ahead if stuck == 0 and off < maxf(1.0, frame_walk) else (near if stuck == 0 else 4.0)
		var soon := route_point(route, minf(here + 3.0, to))
		while step > 4.0:
			var far := route_point(route, minf(here + step, to))
			var a := Vector2(soon.x - now.x, soon.z - now.z)
			var b := Vector2(far.x - now.x, far.z - now.z)
			if a.length() < 0.1 or b.length() < 0.1 or absf(a.angle_to(b)) < deg_to_rad(20.0):
				break
			step *= 0.5
		var target := route_point(route, minf(here + step, to))
		if around.is_valid():
			# Around a vehicle that stands in the way (scripts/playtest_rider.gd).
			var beside: Vector3 = around.call(route, pos)
			if beside != Vector3.INF:
				target = beside
		# PT-93 (CI run 51818056833): a walker put me beside the route, and a trunk stood between me and the next point of it.
		# A person steps to the side, first to the left and then to the right.
		if stuck >= 2 and not may_stop:
			most_stuck = maxi(most_stuck, 7)
			var on := route_point(route, minf(here + 1.0, to))
			var way := Vector2(target.x - now.x, target.z - now.z).normalized() * (0.9 if stuck % 2 == 0 else -0.9)
			target = Vector3(on.x + way.y, on.y, on.z - way.x)
		target = _past_trunk(pos, target)
		await look_at_point(Vector3(target.x, pos.y + Player.EYE_HEIGHT, target.z), 4.0 if stuck == 0 else 2.0, 40.0)
		var length := Vector2(target.x - pos.x, target.z - pos.z).length()
		var hold := clampf(length / Player.WALK_SPEED - minf(frame_time, 2.0), 0.5, max_hold)
		# I let go of the stick when I press against a trunk: for two frames, and for 0.6 s of the game.
		var pressed := [0, 0.0]
		var at_a_trunk := func() -> bool:
			var presses := _at_a_trunk()
			pressed[0] = pressed[0] + 1 if presses else 0
			pressed[1] = pressed[1] + _tree.root.get_process_delta_time() if presses else 0.0
			return pressed[0] >= 2 and pressed[1] > 0.6
		await hold_stick(Vector2(0, -1), hold, at_a_trunk)
		var after: Vector3 = state().player
		var moved: float = Vector2(after.x - pos.x, after.z - pos.z).length()
		# A player that slides to and fro moves, but does not go on along the route.
		var progress := route_distance(route, after) - here
		stuck = stuck + 1 if moved < 0.5 or (need_progress and progress < 0.3) else 0
		if around.is_valid() and stuck > 0:
			step("small step %d: I go %.2f m to (%.1f, %.1f), at %.1f m of %.1f m, with the aim (%.1f, %.1f). Near me: %s; beside me: %s" % [stuck, moved, after.x,
					after.z, route_distance(route, after), to, target.x, target.z, _vehicles_near(after, 4.0), ", ".join(things_beside(main().player))])
		before_a_wall = before_a_wall + 1 if moved < 0.05 and not _a_vehicle_stops_me(after) else 0
		if around.is_valid() and stuck > 0 and stuck % 3 == 0:
			await wait_seconds(WAIT_S)
		if stuck >= most_stuck or (stuck >= most_at_a_wall and before_a_wall >= most_at_a_wall):
			if not may_stop:
				var at: Vector3 = state().player
				var player: Player = main().player
				fail("the player does not move on the route at %.0f m: it stops at (%.1f, %.1f, %.1f), on the floor %s, floor normal %s, wall %s, beside me: %s" % [
						here, at.x, at.y, at.z, player.is_on_floor(), player.get_floor_normal(), player.is_on_wall(), ", ".join(things_beside(player))])
				await screenshot("stops_on_route")
			break
	_tree.process_frame.disconnect(hook)
	return reached
