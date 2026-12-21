extends RefCounted
# PT-11 hem_walk, a second part of PT-11 fp_walk (report 0004, D-0004-01). At
# 06:00, 07:00, 12:00, 18:00, and 20:30: at each point along the hẻm, a free
# path of 0.9 m or more (the player capsule and a margin) goes across the
# carts, the stools, and the people. Then walk the full hẻm with the joystick
# only, from the homestay to the beach road, on this free path. The player
# does not stop on the way. Each part of the walk starts on the free path:
# when a part ends out of it (at a low frame rate, the stick walk goes some
# steps past the point), the player steps back onto the line of the walk first
# (report 0035, D-0035-03). When a part stops short, the run writes a record
# of the place. Each time has two runs: the walk to the middle of the hẻm, and
# the walk from there to the beach road (a run of the whole walk took 163 s of
# the limit of 180 s at 3 frames each second, and more on a slow CI computer).
# The second run puts the player where the first run stops.
# sizes: 1280x720 2400x1080
# phase: --start-time=06:00
# phase: --start-time=06:00 --fresh-save
# phase: --start-time=07:00 --fresh-save
# phase: --start-time=07:00 --fresh-save
# phase: --start-time=12:00 --fresh-save
# phase: --start-time=12:00 --fresh-save
# phase: --start-time=18:00 --fresh-save
# phase: --start-time=18:00 --fresh-save
# phase: --start-time=20:30 --fresh-save
# phase: --start-time=20:30 --fresh-save

## The free width that the player needs: the capsule and a margin.
const FREE_M := 0.9
## The distance between two points of the check along the hẻm.
const STEP_M := 0.25
## The walk starts to go to the side this distance before an obstacle.
const TURN_BEFORE_M := 1.0
## The size of a test cell across the hẻm.
const CELL_M := 0.05
## When a part of the walk stops short, the record gives each thing at this
## distance or less from the player (D-0035-03).
const RECORD_M := 2.0
## A player who steps back across the hẻm onto the line of the walk pushes the
## stick this far (0.28 m/s). At 3 frames each second, a frame is 8 steps of
## the physics (0.13 s), and the stick moves the player for 2 or 3 frames more
## than the time of the hold. At 0.4 (0.56 m/s), the step went 0.20 m past the
## line, near the cart. At 0.2, it goes approximately 0.1 m past the line.
const STEP_BACK_STICK := 0.2


func run(d: PlaytestDriver) -> void:
	await d.skip_intro()
	await d.wait_frames(4)
	var hem: Hem = d.main().hem
	var half: float = hem.hem_width / 2.0
	# The widest free part at each point along the hẻm: [from z, to z].
	var lane := {}
	var narrowest := INF
	var narrowest_x := 0.0
	var x := hem.start_x + 1.0
	while x < hem.end_x - 0.5:
		var free := _widest_free(d, x, half)
		if free.y - free.x < narrowest:
			narrowest = free.y - free.x
			narrowest_x = x
		lane[x] = free
		x += STEP_M
	d.expect(narrowest >= FREE_M, "%s: the free path is %.2f m at x %.1f, it must be %.1f m or more" % [
			d.state().time_text, narrowest, narrowest_x, FREE_M])
	d.step("%s: the narrowest free path is %.2f m at x %.1f" % [d.state().time_text, narrowest, narrowest_x])
	var narrow: Vector2 = lane[narrowest_x]
	d.step("at x %.1f the free path goes from z %.2f to z %.2f; at its edges: %s" % [narrowest_x, narrow.x,
			narrow.y, "; ".join(_edges(d, narrowest_x, narrow, half))])
	# Walk the full hẻm on the free path with the joystick, as a player does:
	# straight on, and to the side only as far as a cart or a person makes it
	# necessary, some steps before it.
	var points: Array = lane.keys()
	var first: Vector2 = lane[points[0]]
	var walk_z := (first.x + first.y) / 2.0
	var turns: Array[Vector3] = []
	var last_x := float(points[0])
	for point_x: float in points:
		var free: Vector2 = lane[point_x]
		var need := clampf(walk_z, free.x + FREE_M / 2.0, free.y - FREE_M / 2.0)
		if absf(need - walk_z) < 0.05:
			continue
		var before := point_x - TURN_BEFORE_M
		if before > last_x:
			turns.append(Vector3(before, 0, walk_z))
		turns.append(Vector3(point_x - STEP_M, 0, need))
		walk_z = need
		last_x = point_x
	turns.append(Vector3(points[points.size() - 1], 0, walk_z))
	d.step("the walk turns at %s" % [turns.map(func(t: Vector3) -> String: return "(%.2f, %.2f)" % [t.x, t.z])])
	# The odd runs walk to the middle of the hẻm, the even runs from there to
	# the beach road. The middle is a point on the straight walk to the first
	# turn past it.
	var middle := (hem.start_x + hem.end_x) / 2.0
	var last_turn := Vector3(float(points[0]), 0, (first.x + first.y) / 2.0)
	var split := 0
	while split < turns.size() - 1 and turns[split].x < middle:
		last_turn = turns[split]
		split += 1
	var after: Vector3 = turns[split]
	if after.x > middle and last_turn.x < middle:
		var z := lerpf(last_turn.z, after.z, (middle - last_turn.x) / (after.x - last_turn.x))
		turns.insert(split, Vector3(middle, 0, z))
	split += 1
	# The line of the walk, from the start to the beach road.
	var line: Array[Vector3] = [Vector3(float(points[0]), 0, (first.x + first.y) / 2.0)]
	line.append_array(turns)
	var second_half := d.phase % 2 == 0
	var from: Vector3
	if second_half:
		# Setup: the player stands where the first run of this time stops.
		var start: Vector3 = turns[split - 1]
		d.main().player.place(Vector3(start.x, 0.01, start.z), d.main().player.yaw)
		await d.wait_frames(5)
		d.step("the second half of the walk starts at (%.2f, %.2f)" % [start.x, start.z])
		from = start
	else:
		await d.stick_straight(Vector3(float(points[0]), 0, (first.x + first.y) / 2.0))
		from = d.state().player
	var part := turns.slice(split) if second_half else turns.slice(0, split)
	# The point where each part of the walk ends, for the record: [the point
	# of the free path, the player].
	var ends: Array = [[from, d.state().player]]
	for target: Vector3 in part:
		# Each part starts on the free path: on its straight walk to the point,
		# the capsule stays in the free path.
		var start: Vector3 = d.state().player
		var out := _out_of_path(lane, start, target)
		if out[0] > 0.0:
			# D-0035-03: at a low frame rate, a part can end some steps past its
			# point and out of the free path (at 3 frames each second, the part
			# to (21.00, 0.15) at 18:00 ended at (21.42, 0.67), in front of the
			# plant pot at x 21.75). As a player does, the player steps back
			# onto the line of the walk before the next part.
			await _step_back(d, line)
			start = d.state().player
			out = _out_of_path(lane, start, target)
		if not d.expect(out[0] <= 0.0, "%s: the part to (%.2f, %.2f) starts at (%.2f, %.2f), and its walk goes %.2f m out of the free path at x %.2f (z %.2f to %.2f)" % [
				d.state().time_text, target.x, target.z, start.x, start.z, out[0], out[1], lane[out[1]].x, lane[out[1]].y]):
			_record(d, ends)
			await d.screenshot("blocked")
			return
		await d.stick_straight(target)
		var at: Vector3 = d.state().player
		ends.append([target, at])
		# A stop before the point is a blocked path. A walk a little past the
		# point is not.
		var way := Vector2(target.x - from.x, target.z - from.z)
		var left := Vector2(target.x - at.x, target.z - at.z)
		var short := left.dot(way.normalized()) if way.length() > 0.01 else 0.0
		var side := absf(left.cross(way.normalized())) if way.length() > 0.01 else left.length()
		if not d.expect(short < 0.6 and side < 0.6, "%s: the player stops at (%.2f, %.2f), %.2f m before the point (%.2f, %.2f) of the free path" % [
				d.state().time_text, at.x, at.z, short, target.x, target.z]):
			_record(d, ends)
			await d.screenshot("blocked")
			return
		from = target
	if not second_half:
		d.step("the first half of the walk ends at %s" % d.state().player)
		await d.screenshot("hem_middle")
		return
	await d.stick_to(Vector3(hem.end_x + 1.5, 0, 0))
	d.expect(d.state().player.x > hem.end_x, "the player walks out of the hẻm to the beach road")
	await d.screenshot("hem_end")


## Returns how far the capsule goes out of the free path on the straight walk
## from the point "from" to the point "to" ([0]), and the point of the check
## along the hẻm where it goes out the most ([1], a key of the lane). When the
## capsule stays in the free path, [0] is 0 or less.
func _out_of_path(lane: Dictionary, from: Vector3, to: Vector3) -> Array:
	var reach := Player.RADIUS + STEP_M / 2.0
	var most := [-INF, lane.keys()[0]]
	for point_x: float in lane:
		if point_x < minf(from.x, to.x) - reach or point_x > maxf(from.x, to.x) + reach:
			continue
		var along := clampf((point_x - from.x) / (to.x - from.x), 0.0, 1.0) if absf(to.x - from.x) > 0.001 else 1.0
		var z := lerpf(from.z, to.z, along)
		var free: Vector2 = lane[point_x]
		var out := maxf(free.x - (z - Player.RADIUS), z + Player.RADIUS - free.y)
		if out > most[0]:
			most = [out, point_x]
	return most


## Steps across the hẻm to the line of the walk with the stick, as a player
## does: the view does not turn.
func _step_back(d: PlaytestDriver, line: Array[Vector3]) -> void:
	var at: Vector3 = d.state().player
	var line_z := _line_z(line, at.x)
	var stick := d.stick_for(Vector3(0, 0, signf(line_z - at.z))) * STEP_BACK_STICK
	await d.hold_stick(stick, absf(line_z - at.z) / (Player.WALK_SPEED * STEP_BACK_STICK))
	await d.wait_idle()
	var back: Vector3 = d.state().player
	d.step("the player steps back onto the free path, from (%.2f, %.2f) to (%.2f, %.2f)" % [at.x, at.z,
			back.x, back.z])


## Returns the z of the line of the walk at the position x.
func _line_z(line: Array[Vector3], x: float) -> float:
	if x <= line[0].x:
		return line[0].z
	for i in range(1, line.size()):
		if x <= line[i].x:
			return lerpf(line[i - 1].z, line[i].z, (x - line[i - 1].x) / maxf(line[i].x - line[i - 1].x, 0.001))
	return line[line.size() - 1].z


## Returns the start (x) and the end (y) of the widest free part across
## the hẻm at the position x. A cell is free when a box from 0.2 m to 1.7 m
## above the floor hits no wall, cart, stool, or person. The floor and the
## 8 cm steps are lower than the box.
func _widest_free(d: PlaytestDriver, x: float, half: float) -> Vector2:
	var player: Player = d.main().player
	var query := _cell_query(player)
	var space := player.get_world_3d().direct_space_state
	var best := Vector2(0, 0)
	var run_start := -half
	var z := -half + CELL_M / 2.0
	while z < half:
		query.transform = Transform3D(Basis(), Vector3(x, 0.95, z))
		if not space.intersect_shape(query, 1).is_empty():
			var width := z - CELL_M / 2.0 - run_start
			if width > best.y - best.x:
				best = Vector2(run_start, run_start + width)
			run_start = z + CELL_M / 2.0
		z += CELL_M
	if half - run_start > best.y - best.x:
		best = Vector2(run_start, half)
	return best


## The query of one cell of the check across the hẻm.
func _cell_query(player: Player) -> PhysicsShapeQueryParameters3D:
	var box := BoxShape3D.new()
	box.size = Vector3(STEP_M, 1.5, CELL_M)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = Layers.SOLID | Layers.MOVING
	query.exclude = [player.get_rid()]
	return query


## Returns the things in the first cell out of the free part at each side,
## or the side of the hẻm when the free part goes to it.
func _edges(d: PlaytestDriver, x: float, free: Vector2, half: float) -> PackedStringArray:
	var player: Player = d.main().player
	var query := _cell_query(player)
	var space := player.get_world_3d().direct_space_state
	var result := PackedStringArray()
	for z: float in [free.x - CELL_M / 2.0, free.y + CELL_M / 2.0]:
		if absf(z) > half:
			result.append("the side of the hẻm at z %.2f" % z)
			continue
		query.transform = Transform3D(Basis(), Vector3(x, 0.95, z))
		for hit: Dictionary in space.intersect_shape(query, 4):
			result.append(_thing(hit))
	return result


## D-0035-03: writes the record of a part of the walk that stops short: where
## each part of the walk ended, the contacts of the player, and each person,
## cart, and stool at RECORD_M or less, with its place and its size.
func _record(d: PlaytestDriver, ends: Array) -> void:
	var player: Player = d.main().player
	var hem: Hem = d.main().hem
	var parts := PackedStringArray()
	for end: Array in ends:
		var target: Vector3 = end[0]
		var at: Vector3 = end[1]
		parts.append("(%.2f, %.2f) for the point (%.2f, %.2f)" % [at.x, at.z, target.x, target.z])
	d.step("record: %.1f frames each second; the parts of the walk end at %s" % [
			Engine.get_frames_per_second(), ", ".join(parts)])
	var contacts := PackedStringArray()
	for i in player.get_slide_collision_count():
		var hit := player.get_slide_collision(i)
		for c in hit.get_collision_count():
			if hit.get_normal(c).y > 0.7:
				continue
			var at := hit.get_position(c)
			var normal := hit.get_normal(c)
			contacts.append("%s at (%.2f, %.2f, %.2f), normal (%.2f, %.2f, %.2f)" % [
					_name(hit.get_collider(c) as Node, hit.get_collider_shape_index(c)), at.x, at.y, at.z,
					normal.x, normal.y, normal.z])
	# The things that touch the capsule (with a margin of 3 cm).
	var capsule := CapsuleShape3D.new()
	capsule.radius = Player.RADIUS + 0.03
	capsule.height = Player.HEIGHT
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis(), player.global_position + Vector3(0, Player.HEIGHT / 2.0, 0))
	query.collision_mask = Layers.SOLID | Layers.MOVING
	query.exclude = [player.get_rid()]
	var space := player.get_world_3d().direct_space_state
	var touches := PackedStringArray()
	for hit: Dictionary in space.intersect_shape(query, 8):
		touches.append(_thing(hit))
	d.step("record: the player is at (%.2f, %.2f, %.2f); the last contacts of the slide: %s; the things at 3 cm or less: %s" % [
			player.global_position.x, player.global_position.y, player.global_position.z,
			"; ".join(contacts) if contacts else "none", "; ".join(touches) if touches else "none"])
	var sphere := SphereShape3D.new()
	sphere.radius = RECORD_M
	query.shape = sphere
	query.transform = Transform3D(Basis(), player.global_position + Vector3(0, 0.9, 0))
	var near := PackedStringArray()
	for hit: Dictionary in space.intersect_shape(query, 64):
		if (hit.collider as Node).name != "Floor":
			near.append(_thing(hit))
	d.step("record: the things at %.0f m or less: %s; the helper of the cart is %s at (%.2f, %.2f)" % [
			RECORD_M, "; ".join(near) if near else "none", "there" if hem.helper.visible else "not there",
			hem.helper.global_position.x, hem.helper.global_position.z])


## Returns the name of a collision shape, its place, and its size.
func _thing(hit: Dictionary) -> String:
	var body := hit.collider as CollisionObject3D
	var index: int = hit.shape
	var shape_node := body.shape_owner_get_owner(body.shape_find_owner(index)) as CollisionShape3D
	var text := _name(body, index)
	if shape_node == null:
		return text
	var place := shape_node.global_position
	var box := AABB()
	if shape_node.shape is BoxShape3D:
		var size: Vector3 = (shape_node.shape as BoxShape3D).size
		box = AABB(-size / 2.0, size)
	elif shape_node.shape is CapsuleShape3D:
		var capsule := shape_node.shape as CapsuleShape3D
		box = AABB(Vector3(-capsule.radius, -capsule.height / 2.0, -capsule.radius),
				Vector3(2.0 * capsule.radius, capsule.height, 2.0 * capsule.radius))
	else:
		return "%s (%s) at (%.2f, %.2f, %.2f)" % [text, shape_node.shape.get_class(), place.x, place.y, place.z]
	box = shape_node.global_transform * box
	return "%s at (%.2f, %.2f, %.2f), size %.2f × %.2f × %.2f, x %.2f to %.2f, z %.2f to %.2f" % [text,
			place.x, place.y, place.z, box.size.x, box.size.y, box.size.z, box.position.x, box.end.x,
			box.position.z, box.end.z]


## Returns the name of a collision object of the hẻm: a person, a cart and its
## seller, a stool, a stack of stools, or else the name of the node.
func _name(node: Node, shape_index: int) -> String:
	if node == null:
		return "nothing"
	var parent := node.get_parent()
	if parent is Npc:
		return "the person %s" % parent.name
	match String(node.name):
		"CartSolid":
			return "%s of %s" % ["the cart" if shape_index == 0 else "the seller", parent.name]
		"StallSolid":
			return "the stool %d of %s" % [shape_index + 1, parent.name]
		"StackSolid":
			return "the stack of stools of %s" % parent.name
	return "%s/%s" % [parent.name if parent else "", node.name]
