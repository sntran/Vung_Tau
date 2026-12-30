class_name ShowcasePeople
extends Node3D
## The people of the showcase of Bãi Trước (plan 0026, R10, D8): people of
## World who walk along the paths of the park and the walk of the sea, and
## people who sit on the borders of the raised lawns. data/showcase/people.json
## gives their models, their places, and the part of them that is there at
## each hour (all of them at 17:00, fewer at noon).

const PATH := "res://data/showcase/people.json"
const BODY_RADIUS := 0.28
const BODY_HEIGHT := 1.7
## Plan 0032, D10 and R8: the walkers move by the rules of boids, in a
## simulation of their own (TownSim): "follow" (their lane: the line of their
## way, "side" m to the right of it in the direction of their walk),
## "cruise", "separation", "dodge" (the other walkers, me, and the things on
## their way), and "avoid" (me and the things on their way: the benches, the
## plants, and the lamps of the park, add_keep_out()). Each thing and my body
## are bodies in the simulation that a walker does not go into: a step slides
## along them. After each step a walker stays in the band of its way ("room"
## m to each side of its line, _after_step()). It turns back at the end of
## its way, and when it does not go PROGRESS_M along its way in HOLD_S s: it
## does not stand in a narrow place and wait (PT-77). A long frame of game
## time (PT-74 plays 6 times faster) makes steps of at most MAX_DT s (report
## 0031, D-0031-06: a walker came through my body in a long frame).
## A walker that has me in front of it, nearer than YIELD_M along its way,
## walks on the side of its way away from me (_after_step()): it passes me.
## When that side has no room for its body, it takes the other side.
## Without it, a walker stood in front of me in the narrow walk of the sea
## until it turned back, and PT-93 measured a hold of me of 3.9 s (the limit
## is 3 s).
## A thing on its way (a bench, a plant, a lamp: add_keep_out()) in its lane
## has the same rule (_obstacle()).
## When the side away from me is its left (the side of the walkers that come
## toward it), it waits behind me while a walker comes past me or at my side,
## within COMING_M past me (one that does not wait). In CI (PT-93, run 6) two
## walkers went to the one side of the way at a bench of the spot S2, met
## there, and both turned back; with frames of 1 s of game time, two walkers
## did the same at my side (a unit test). Its waits are at most WAIT_MAX_S in
## all while I am in front of it: with the stop, it stands less than HOLD_S
## (D10). With waits of 6 s, a walker stood for 4.2 s in PT-93 (run 2), and a
## walker could wait again at once after a wait.
const HOLD_S := 3.0
## At most this far from my body for my next step (m; _player_step): a jump of my body to another place is no step.
const STEP_MOST_M := 0.2
## A walker with this speed along its way, or across it to its lane, goes on (m/s, _goes_on()). PT-93 run 6 (2026-12-28): a walker went a
## little back, across its way, and past me. After HOLD_S it walked on at 0.8 m/s, 0.01 m before its next mark, and it turned back. Two more
## on 2026-12-30: one went on at 0.22 m/s past a walker that came, and one went to the other side of its way at 1 m/s to go around me. A
## walker that is slower than this stands, as PT-93 counts it.
const GOES_ON_SPEED := 0.15
const YIELD_M := 3.0
const COMING_M := 4.0
const WAIT_MAX_S := 2.5
const PROGRESS_M := 0.5
## A walker does not turn back while a walker nearer than this goes on (m,
## _near_mark()).
const NEAR_GO_M := 2.0
## The places of the last steps of a walker that it is shown on (_at_time()):
## one tick back needs three of them when two steps are in a tick.
const PATH_STEPS := 4
## Report 0033, D-0033-01: a shown walker turns round the ball of the foot that
## is on the ground (turn_round_feet()), and is then a few cm from its place
## on the line of its steps. It goes back to that place at this speed (m/s):
## the foot on the ground slides that much more.
const FOOT_SHIFT_BACK := 0.01
## The shift is at most this (m). A turn of more than PIVOT_MOST (rad) in one
## frame (a walker that turns back) is not round a foot: round a foot, a turn
## of 180° moved the walker 0.6 m.
const FOOT_SHIFT_MOST := 0.15
## Two walkers whose places in the simulation are nearer than this along x and along z can be shown in one place: the two bodies, the two
## shifts, and the way of a step of MAX_DT (_off_others()).
const BESIDE_M := 1.6
const NOBODY_BESIDE: Array = []
const PIVOT_MOST := PI / 6.0
## _front_step() is only for frames of at most this (s): in a longer frame no
## foot is on the ground for all of the frame (a contact of the clip walk
## lasts 0.48 s at 1.4 times its speed). In the unit tests of the meetings
## (frames of 1.12 s to 2 s of game time, as PT-93 in CI) the shift of a
## frame was more than FOOT_SHIFT_MOST, and two shown walkers came 0.45 m
## apart, nearer than their bodies.
const FRONT_STEP_MOST_S := 0.5
## The process_priority of _AfterClips: after the animation players (0).
const AFTER_CLIPS_PRIORITY := 100
## A walker that comes toward a walker nearer than MEET_LOOK_M (m) along its
## way, with the two bodies and MEET_GAP_M (m) to the side, or between the
## walker and its lane: the walker goes around it on the side where it already
## is (_obstacle()). In PT-93 (CI run 531, and a probe with frames of 1.12 s
## of game time) the rules of boids did not choose a side: a walker that went
## back to its lane after a bench went across the line of a walker that came,
## and two ways of the map 0.5 m apart made one line of the two lanes. The two
## stood, and one turned back (8 of 2 177 meetings in the probe).
const MEET_LOOK_M := 5.0
const MEET_GAP_M := 0.2
## A walker so near before a thing (m, from its body) goes around it on the nearer side, also when its lane goes past the thing on the
## other side. PT-93, 2026-12-28 (CI run 52217947638 of plan 0037): a walker that came pushed a walker out of its lane, to a place
## just before a trunk in the middle of the way. Its lane went past the trunk, so it did not see the trunk as a thing on its way. It
## went to its lane at 0.3 to 0.5 m/s, was there after more than HOLD_S, and turned back.
const BEFORE_THING_M := 0.6
const SIDE_STEP_SPEED := 0.6
## While a walker comes toward it (MEET_LOOK_M), a walker does not go past a
## walker of its direction in its band nearer than FOLLOW_M (m) in front of it:
## its most speed is FOLLOW_SPEED times the speed of that walker (_leader()).
## Report 0032, D-0032-03: on the way to the west of the spot S2 (a room of
## 0.7 m), a walker went past a slower walker on its right while a walker came.
## The two were side by side in the width of the way, the walker in front was
## in the middle of the way, and the walker that came had no room at the bench
## at its side: it stood and turned back.
const FOLLOW_M := 2.0
const FOLLOW_SPEED := 0.9
## A corner of a way turns more than CORNER_TURN (rad). A walker nearer than
## CORNER_LOOK_M (m) before a corner of its way waits while a walker nearer to
## the point of the corner than it, and nearer than CORNER_M (m), comes to the
## point (or is on it): a walker that does not wait, and not one of its way in
## its direction. It waits at most WAIT_MAX_S at a corner (_waits_at_corner()).
## It does not wait for a walker that goes away from the point: the two meet
## as on a straight way (in the probe of PT-93 a walker waited in the middle of
## its way for a walker that came round the corner toward it, the walker that
## came went into it, and it turned back). Report 0032, D-0032-03:
## two ways of the map meet at one point (85.8, 100.7), one from the north that
## turns back to the west-south-west, and one from the south that turns to the
## east. Each walker goes across the lane of the other at the corner. Two
## walkers came to the corner at one time: one pushed the other out of the
## corner, the other did not go on along its way for HOLD_S, and it turned
## back. Now the lines go straight through that point (_straight_through()),
## and a point where two ways go across each other is a corner of each
## (mark_crossings()).
const CORNER_TURN := PI / 4.0
const CORNER_LOOK_M := 2.0
const CORNER_M := 1.5
## A walker turns back this far before the end of its way (m).
const END_M := 1.0
## Nearer than END_NEAR_M (m) to the end of its way, a walker that does not go
## on for END_HOLD_S (s) turns there: that is the end of its way. Plan 0032,
## Q8: at the end of the way of S2 two walkers turned at the end, came back on
## the two sides of a walker 1.2 m before the end, and pushed it back; it
## stood, and after HOLD_S it turned back in the meeting.
const END_NEAR_M := 2.5
const END_HOLD_S := 1.0
## The front of a shown walker is at most this angle from the direction of its
## walk (rad; report 0032, D-0032-03: after a turn, a walker faced back, and
## two walkers side by side that pushed each other faced each other). It was
## 30° before: a walker that gave way to another one went up to 74° to the side
## of its way with its front at 30°, and its foot slid to the side (PT-96 in CI,
## 2026-12-25: 3.0 cm in CI and 4.7 cm in the workspace).
const FACE_TURN := PI / 3.0
## Report 0032, D-0032-03: a point of a footway of the map nearer than this to
## the line of a spot is not on a way of the walkers (_off_spots()).
const SPOT_NEAR_M := 1.5
## The rule follow looks this far ahead along the lane (m).
const AHEAD_M := 1.5
const MAX_DT := 0.4
## The radius of a lamp of the park for the walkers (m).
const LAMP_RADIUS := 0.2
## A thing on the ground counts for the walkers when it is this near to the
## band of a way (m).
const KEEP_NEAR := 1.0
## The id of my body in the simulation of the walkers.
const PLAYER_ID := &"player"

## Each walker: {"model", "body", "line" (PackedVector3Array), "length", "at" (m along the line),
## "speed", "sign", "side" (m to the right of the middle of the way), "now" (the side now),
## "room" (the most side on the way), "stopped", "shot", "held", "walk" (its way in
## the simulation), "id" (its boid), "in_sim"}. The body stops the player.
## The ranges of the levels of a person on Low: the mid level (6 500 to 9 600
## triangles) to 6 m, the far level (1 500) beyond. The people in the frames of
## the shots (report 0026, D-0026-07) made S5 330 000 triangles on Low, more
## than the limit of 300 000 (PT-73); with the mid level to 20 m and the hedges,
## the grove, and the poles of audit 2, S2 had 304 000 and S5 312 000. With the
## mid level to 12 m, one walker 7 m from the eye of S2 made 303 438 (the CI of
## 6cb8daa): S2 must have room for a person near the eye. The other presets
## keep WorldModel.RANGES.
const PEOPLE_RANGES := {"low": Vector3(5.0, 6.0, 150.0)}
## A swimmer goes out at most this many steps of 0.5 m from the water's edge.
const SWIM_STEPS := 160
## The tube of the swim ring phao_boi (m, its drawing), and the distance of the
## ring from the middle of an adult who holds it at its side (m).
const RING_TUBE := 0.2
const RING_SIDE := 0.55
## A swimmer is not nearer than this to the line of a boat on the sand (m).
const BOAT_GAP := 2.5
## A swimmer whose place is at a boat goes this far along the shore (m).
const SWIM_SHIFTS := [0.0, 3.0, -3.0, 6.0, -6.0]
## The ranges of the levels of the swimmers and their rings: the shot S1 (the
## photo of the beach) sees them from 55 m to 150 m, a little farther than the
## far end of the other people on Low. Fourteen far levels of 1 500 triangles.
const SWIM_RANGES := {
	"low": Vector3(15.0, 20.0, 170.0),
	"medium": Vector3(20.0, 55.0, 300.0),
	"high": Vector3(30.0, 80.0, 350.0),
	"ultra": Vector3(40.0, 110.0, 400.0),
}

var walkers: Array[Dictionary] = []
## R8: the place of my body (Main sets it in each frame; Vector3.INF: the eye
## of the camera), and its radius (on foot or on the scooter).
var player_at := Vector3.INF
var player_radius := Player.RADIUS
## The places of the walkers of hold_spot_walkers() (PT-73), and how many of
## them have no point of their way nearer than HELD_FAR_M in the frame.
var held_points: Array[Vector3] = []
var held_far := 0
## Each sitter: {"model", "shape"}.
var sitters: Array[Dictionary] = []
## Each swimmer (report 0026, D-0026-20): {"model", "ring" (a swim ring or null),
## "side" (the place of the ring from the middle of the swimmer, in its frame),
## "base" (Vector2: its point on the line on the sand), "depth" (m of water at
## its feet), "turn" (degrees from the direction to the beach)}. The swimmers stand in the sea in their clothes (shorts
## and T-shirts, report 0026, Q20), some with a swim ring at the water line.
var swimmers: Array[Dictionary] = []
var _swim: Dictionary = {}
var _swim_sea := INF
var _swim_shown := -1.0
var _world: VungTau
var _showcase: Showcase
var _hours: Array = []
var _shown := -1.0
## D18: the time of a step of the setup (µs; -1: no steps), and its end.
var _step_us := -1
var _step_end := 0
## R8: the simulation of the walkers, the things on their ways, and the
## snapshot of each frame.
var _sim: TownSim
var _keep_count := 0
var _player_in := false
## My place on the ground for the steps of this frame (Vector2.INF: not there).
var _player_pos := Vector2.INF
var _player_last := Vector2.INF
## How far I can go in one step of the physics (m; _out_of_me()).
var _player_step := 0.0
## The walkers whose front turned in this frame: [walker, the basis before,
## its place on the line of its steps, its place in the simulation]
## (turn_round_feet()).
var _turned: Array = []
## Each walker with other walkers beside it: their ids (_find_beside()).
var _beside := {}
var _ids: Array = []
var _values := PackedFloat64Array()


## Report 0033, D-0033-01: a node that comes after the animation players of a
## frame (a later process_priority than all the nodes of the game, 0), and
## turns the walkers round their feet (turn_round_feet()).
class _AfterClips:
	extends Node
	var people: ShowcasePeople

	func _process(_delta: float) -> void:
		people.turn_round_feet()


## R8: the way of a walker in the simulation (the data of its boid).
class _Walk:
	## The points of the line of the way on the ground, and the distance along
	## the line at each point.
	var flat := PackedVector2Array()
	var dist := PackedFloat32Array()
	var length := 0.0
	var room := 0.7
	var side := 0.5
	## The side of its lane now: "side", or the side away from me (YIELD_M).
	var lane := 0.5
	var speed := 1.1
	var sign := 1.0
	## The place now: m along the line, and m to the right of it.
	var at := 0.0
	var now := 0.0
	## The most distance along the way in the direction of the walk, and its time.
	var mark := 0.0
	var mark_time := 0.0
	## The turns at the end of the way, and the turns when it did not go on
	## (PT-93 counts them).
	var ends := 0
	var holds := 0
	## It waits behind me for a walker that comes (YIELD_M), since this time.
	var waiting := false
	var wait_from := 0.0
	## The time of its waits that ended while I am in front of it (s).
	var waited := 0.0
	## Its most speed now (m/s): 0 while it waits, less than the speed of
	## the walker in front of it while it keeps behind it (FOLLOW_M).
	var max_speed := 0.0
	## The way (a hash of its line), and the points of its line where it turns
	## more than CORNER_TURN.
	var way := 0
	var corners := PackedInt32Array()
	## The corners that are crossings with another way (mark_crossings()).
	var crossings := PackedInt32Array()
	## The corner where it waits or waited (-1: none), its time of waits there
	## (s), if it waits there now, and the time of its last step.
	var corner := -1
	var corner_waited := 0.0
	var corner_wait := false
	var corner_mark := 0.0
	## Plan 0032, Q8: the time of its waits of each kind since it last went
	## PROGRESS_M along its way (s), and the time of its last step.
	var wait_row := 0.0
	var step_time := -1.0
	## Plan 0033, D2: the speeds of the walks of its model (m/s), by the name of
	## the clip (WalkerGait.speeds_of()); empty for a model with no speeds.
	var gait := {}


func setup(world: VungTau, showcase: Showcase, path := PATH, step_ms := -1.0) -> bool:
	_world = world
	_showcase = showcase
	# Plan 0031, D18: with step_ms, the setup makes the people in steps of that
	# time, one frame each (the web, when the pack of the people comes late);
	# with no step it makes them all at once (a coroutine that does not wait).
	_step_us = int(step_ms * 1000.0)
	_step_end = Time.get_ticks_usec() + _step_us
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("ShowcasePeople: cannot read %s." % path)
		return false
	_hours = parsed.get("hours", [])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(parsed.get("seed", 1))
	await _add_walkers(world, showcase, parsed.get("walkers", {}), rng)
	await _add_sitters(world, showcase, parsed.get("sitters", {}), rng)
	await _add_swimmers(parsed.get("swimmers", {}), rng)
	_step_us = -1
	return true


## D18: the end of a step of the setup: the next frame, when the step took its time.
func _pause() -> void:
	if _step_us <= 0 or Time.get_ticks_usec() < _step_end or not is_inside_tree():
		return
	await get_tree().process_frame
	_step_end = Time.get_ticks_usec() + _step_us


## Plan 0031, D18: the scenes of the people of the file, as [id, level]: each
## level with a file of each model of the walkers, the sitters, and the
## swimmers, and the swim ring.
static func scenes_of(path := PATH) -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Array = []
	if not parsed is Dictionary:
		return out
	var ids: Array[String] = []
	for group: String in ["walkers", "sitters", "swimmers"]:
		var cfg: Dictionary = parsed.get(group, {})
		for id: Variant in cfg.get("models", []):
			if not ids.has(str(id)):
				ids.append(str(id))
		if cfg.has("ring_model") and not ids.has(str(cfg.ring_model)):
			ids.append(str(cfg.ring_model))
	for id in ids:
		for level: String in WorldModel.levels_of(id):
			out.append([id, level])
	return out


## The part of the people that is there at the clock time (0 to 1).
func share_at(minutes: float) -> float:
	var hour := fposmod(minutes / 60.0, 24.0)
	for i in _hours.size() - 1:
		var a: Array = _hours[i]
		var b: Array = _hours[i + 1]
		if float(a[0]) <= hour and hour <= float(b[0]):
			var span := float(b[0]) - float(a[0])
			return lerpf(float(a[1]), float(b[1]), (hour - float(a[0])) / span if span > 0.0 else 0.0)
	return 0.0


## The number of people that are there now.
func shown_count() -> int:
	var n := 0
	for w: Dictionary in walkers:
		n += 1 if (w.model as Node3D).visible else 0
	for s: Dictionary in sitters:
		n += 1 if (s.model as Node3D).visible else 0
	return n


## D18: the people of the hour again after a setup in steps (an update during
## the steps showed only the people that were there then).
func redo_time(minutes: int) -> void:
	_shown = -1.0
	_swim_shown = -1.0
	update_time(minutes)


func update_time(minutes: int) -> void:
	_update_swimmers(minutes)
	var share := share_at(minutes)
	if is_equal_approx(share, _shown):
		return
	_shown = share
	_show(walkers, share)
	_show(sitters, share)


## The number of swimmers in the sea now.
func swimmers_shown() -> int:
	var n := 0
	for s: Dictionary in swimmers:
		n += 1 if (s.model as Node3D).visible else 0
	return n


func _add_swimmers(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	if cfg.is_empty():
		return
	_swim = cfg
	var line := PackedVector2Array()
	for q: Array in cfg.get("line", []):
		line.append(Vector2(float(q[0]), float(q[1])))
	var models := _with_files(cfg.get("models", []))
	if line.size() < 2 or models.is_empty():
		return
	var total := 0.0
	for i in line.size() - 1:
		total += line[i].distance_to(line[i + 1])
	var adult: Array = cfg.get("depth_m", [0.6, 1.0])
	var child: Array = cfg.get("child_depth_m", [0.4, 0.6])
	for i in int(cfg.get("count", 0)):
		var id := str(models[i % models.size()])
		var model := WorldModel.make(id)
		if model == null:
			continue
		add_child(model)
		model.custom_ranges = SWIM_RANGES
		model.apply_ranges()
		_no_shadow(model)
		var age := float(WorldModel.order(id).get("order", {}).get("options", {}).get("age", 30))
		var depth: Array = child if age < float(cfg.get("child_age", 14)) else adult
		var ring: WorldModel = null
		if rng.randf() < float(cfg.get("ring_part", 0.0)) and Showcase._has_model(str(cfg.get("ring_model", ""))):
			ring = WorldModel.make(str(cfg.ring_model))
			if ring:
				add_child(ring)
				ring.custom_ranges = SWIM_RANGES
				ring.apply_ranges()
				_no_shadow(ring)
		# A child stands in its ring; an adult holds the ring at its side.
		var side := Vector3.ZERO if depth == child else Vector3(RING_SIDE * (1.0 if rng.randf() < 0.5 else -1.0), 0.0, 0.0)
		swimmers.append({"model": model, "ring": ring, "side": side, "base": _along(line, total * (i + rng.randf()) / int(cfg.count)),
				"depth": rng.randf_range(float(depth[0]), float(depth[1])), "turn": rng.randf_range(-70.0, 70.0)})
		await _pause()
	# The first swimmers of the list are in the sea when only some are there: a
	# mixed order, so that they are not all at one end of the line.
	for i in range(swimmers.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var keep := swimmers[i]
		swimmers[i] = swimmers[j]
		swimmers[j] = keep


## The far level of a person casts no shadow: on Low it starts at 12 m, and the
## shadow pass doubled the triangles of the people of S2 (report 0026, PT-73).
static func _far_no_shadow(model: WorldModel) -> void:
	var far := model.level("far")
	if far != null:
		_no_shadow(far)


## A swimmer and its ring cast no shadow: the water does not show it, and the
## shadow pass doubled their triangles (report 0026, PT-73: S5).
static func _no_shadow(model: Node) -> void:
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The point at the distance s along a line.
static func _along(line: PackedVector2Array, s: float) -> Vector2:
	var left := s
	for i in line.size() - 1:
		var length := line[i].distance_to(line[i + 1])
		if left <= length:
			return line[i].lerp(line[i + 1], left / maxf(length, 0.001))
		left -= length
	return line[line.size() - 1]


## The swimmers of the hour, each where the water at its feet is its depth: from
## its point of the line of the water's edge, out to the sea. The tide moves them.
func _update_swimmers(minutes: int) -> void:
	if swimmers.is_empty():
		return
	var sea := _world.sea_level
	var share := _share(_swim.get("hours", []), minutes)
	if absf(sea - _swim_sea) < 0.05 and is_equal_approx(share, _swim_shown):
		return
	_swim_sea = sea
	_swim_shown = share
	var out_dir: Array = _swim.get("to_sea", [-1.0, 0.0])
	var out := Vector2(float(out_dir[0]), float(out_dir[1])).normalized()
	var count := roundi(swimmers.size() * share)
	var along := Vector2(-out.y, out.x)
	for i in swimmers.size():
		var s: Dictionary = swimmers[i]
		var model: WorldModel = s.model
		var q := Vector2.ZERO
		var found := false
		# From its point, or a little to a side of it when a boat is there.
		for shift: float in SWIM_SHIFTS:
			q = (s.base as Vector2) + along * shift
			var deep := false
			for k in SWIM_STEPS:
				if sea - _world.ground_height(q.x, q.y) >= float(s.depth):
					deep = true
					break
				q += out * 0.5
			if deep and not _near_boat(q):
				found = true
				break
		var on := i < count and found
		model.visible = on
		if s.ring:
			(s.ring as Node3D).visible = on
		if not on:
			continue
		var ground := _world.ground_height(q.x, q.y)
		var to_beach := Vector3(-out.x, 0.0, -out.y).rotated(Vector3.UP, deg_to_rad(float(s.turn)))
		var basis := Basis.looking_at(-to_beach, Vector3.UP)
		model.transform = Transform3D(basis, Vector3(q.x, ground, q.y))
		if s.ring:
			# The middle of the tube of the ring is at the water line.
			var at := Vector3(q.x, sea - RING_TUBE * 0.5, q.y) + basis * (s.side as Vector3)
			(s.ring as Node3D).transform = Transform3D(Basis.IDENTITY, at)


## True when the point is nearer than BOAT_GAP to a boat on the sand.
func _near_boat(q: Vector2) -> bool:
	if _showcase == null:
		return false
	for boat: Dictionary in _showcase.beached_boats:
		var at: Vector3 = boat.at
		var along: Vector3 = boat.along
		var half := float(boat.half)
		var a := Vector2(at.x, at.z) - Vector2(along.x, along.z) * half
		var b := Vector2(at.x, at.z) + Vector2(along.x, along.z) * half
		if Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) < BOAT_GAP:
			return true
	return false


static func _share(hours: Array, minutes: float) -> float:
	var hour := fposmod(minutes / 60.0, 24.0)
	for i in hours.size() - 1:
		var a: Array = hours[i]
		var b: Array = hours[i + 1]
		if float(a[0]) <= hour and hour <= float(b[0]):
			var span := float(b[0]) - float(a[0])
			return lerpf(float(a[1]), float(b[1]), (hour - float(a[0])) / span if span > 0.0 else 0.0)
	return 0.0


func _show(people: Array[Dictionary], share: float) -> void:
	var count := roundi(people.size() * share)
	for i in people.size():
		var on := i < count
		var model: WorldModel = people[i].model
		model.visible = on
		model.set_animation_active(on)
		if people[i].has("shape"):
			(people[i].shape as CollisionShape3D).disabled = not on
		if people[i].has("body"):
			(people[i].body as CollisionObject3D).collision_layer = Layers.MOVING if on else 0
		# R8: a walker that is not there is not in the simulation.
		if people[i].has("walk") and not bool(people[i].held):
			if on:
				_enter(people[i])
			else:
				_leave(people[i])


func _ready() -> void:
	var after := _AfterClips.new()
	after.name = "AfterClips"
	after.people = self
	after.process_priority = AFTER_CLIPS_PRIORITY
	add_child(after)


func _process(delta: float) -> void:
	var at := player_at
	if at == Vector3.INF:
		var camera := get_viewport().get_camera_3d()
		at = camera.global_position if camera else Vector3.INF
	step_walkers(at, delta)


func _exit_tree() -> void:
	close()


## R8: the simulation of the walkers lets its thread go (the node goes).
func close() -> void:
	if _sim != null:
		_sim.close()


## R8: a walker on "line" (its way: "room" m to each side of the line). It
## walks "side" m to the right of the line at "speed" m/s, to the end of the
## line (sign_value 1) or to its start (-1), from "at" m along the line.
func add_walker(model: WorldModel, line: PackedVector3Array, room: float, side: float, speed: float,
		sign_value: float, at: float, shot := "") -> Dictionary:
	if model.get_parent() == null:
		add_child(model)
	var walk := _Walk.new()
	var total := 0.0
	for i in line.size():
		if i > 0:
			total += Vector2(line[i].x - line[i - 1].x, line[i].z - line[i - 1].z).length()
		walk.flat.append(Vector2(line[i].x, line[i].z))
		walk.dist.append(total)
	walk.length = total
	walk.way = hash(line)
	for i in range(1, walk.flat.size() - 1):
		var d0 := walk.flat[i] - walk.flat[i - 1]
		var d1 := walk.flat[i + 1] - walk.flat[i]
		if d0.length_squared() > 0.0 and d1.length_squared() > 0.0 \
				and d0.normalized().dot(d1.normalized()) < cos(CORNER_TURN):
			walk.corners.append(i)
	walk.room = room
	walk.side = clampf(side, -room, room)
	walk.lane = walk.side
	walk.gait = WalkerGait.speeds_of(model.clips())
	if not walk.gait.is_empty():
		# Plan 0033, D2: it walks at a speed in the band of its clips, and its
		# most speed (1.4 times its speed) is in the band also. With the speed
		# of a walker up to the top of the band, its most speed was the top of
		# the band: it had less speed to the side to go to its lane in a
		# meeting, and walkers of the unit tests of meetings turned back.
		var band := WalkerGait.band(walk.gait)
		speed = clampf(speed, band.x, band.y / 1.4)
	walk.speed = speed
	walk.sign = 1.0 if sign_value >= 0.0 else -1.0
	walk.at = clampf(at, 0.0, total)
	walk.now = walk.side
	var w := {"model": model, "body": _walker_body(model), "line": line, "length": total, "at": walk.at,
			"speed": speed, "sign": walk.sign, "side": walk.side, "now": walk.side, "room": room,
			"stopped": false, "shot": shot, "held": false, "walk": walk, "id": walkers.size(), "in_sim": false}
	walkers.append(w)
	_place_walker(w)
	if model.visible:
		_enter(w)
	return w


## Report 0032, D-0032-03: a point in the middle of the way of a walker that
## is also on the way of another walker (a crossing of two ways) is a corner
## of its way for _waits_at_corner(): there a walker that comes waits while a
## walker of the other way is nearer to the point. In the probe of the
## crossing at (85.8, 100.7), with frames of 2 s of game time, a walker went
## across the other way between two walkers 1.5 m apart, the first pushed it
## back into the second, and the two turned back.
func mark_crossings() -> void:
	for w: Dictionary in walkers:
		var walk: _Walk = w.walk
		var marked := false
		for i in range(1, walk.flat.size() - 1):
			if walk.corners.has(i):
				continue
			for other: Dictionary in walkers:
				var o: _Walk = other.walk
				if o.way != walk.way and _has_point(o, walk.flat[i]):
					walk.corners.append(i)
					walk.crossings.append(i)
					marked = true
					break
		if marked:
			walk.corners.sort()


## True when the point is on the line of the walk, at one of its points.
static func _has_point(walk: _Walk, q: Vector2) -> bool:
	for p in walk.flat:
		if p.distance_to(q) <= 0.01:
			return true
	return false


## R8: a thing on the ground that the walkers go around (a circle on the
## ground: x and z).
func add_keep_out(center: Vector2, radius: float) -> void:
	var sim := _the_sim()
	_keep_count += 1
	var id := "thing_%d" % _keep_count
	sim.add({"id": id, "pos": center, "group": &"thing", "tick": &"manual",
			"body": {"radius": radius, "blocked": true}})
	sim.set_obstacle(id, center, radius)


## R8: the walkers make their steps for "delta" s of game time, with me at
## "player" (Vector3.INF: not there), and show at their places.
func step_walkers(player: Vector3, delta: float) -> void:
	if _sim == null or delta <= 0.0:
		return
	_set_player(player, delta)
	var n := maxi(1, ceili(delta / MAX_DT))
	for i in n:
		_sim.advance(delta / n)
	_show_walkers(delta)


func _the_sim() -> TownSim:
	if _sim == null:
		_sim = TownSim.with_boids(1)
		_sim.after_step = _after_step
	return _sim


func _set_player(player: Vector3, delta: float) -> void:
	_player_pos = Vector2(player.x, player.z) if player != Vector3.INF else Vector2.INF
	if player == Vector3.INF:
		if _player_in:
			_sim.remove(PLAYER_ID)
			_sim.remove_obstacle(PLAYER_ID)
			_player_in = false
		_player_last = Vector2.INF
		return
	var pos := Vector2(player.x, player.z)
	var vel := (pos - _player_last) / delta if _player_last != Vector2.INF else Vector2.ZERO
	_player_step = minf(maxf(vel.length(), Player.WALK_SPEED) * Engine.time_scale / Engine.physics_ticks_per_second, STEP_MOST_M)
	_player_last = pos
	var body := {"radius": player_radius, "blocked": true}
	if not _player_in:
		_sim.add({"id": PLAYER_ID, "pos": pos, "vel": vel, "group": &"player", "tick": &"manual", "body": body})
		_player_in = true
	else:
		_sim.update(PLAYER_ID, {"pos": pos, "vel": vel, "body": body})
	_sim.set_obstacle(PLAYER_ID, pos, player_radius)


## A setup step of a play test (PT-96): the walker "w" (an entry of
## walkers) goes at "speed" m/s from now: the speed of its walk and of its
## rule cruise.
func set_walk_speed(w: Dictionary, speed: float) -> void:
	var walk: _Walk = w.walk
	walk.speed = speed
	w.speed = speed
	if bool(w.in_sim) and _sim != null:
		walk.max_speed = _most_speed(walk, walk.speed * 1.4)
		_sim.update(int(w.id), {"rules": _rules(walk), "max_speed": walk.max_speed})


## A walker comes into the simulation at the place of its model.
func _enter(w: Dictionary) -> void:
	if bool(w.in_sim):
		return
	var sim := _the_sim()
	var walk: _Walk = w.walk
	var model: WorldModel = w.model
	var pos := Vector2(model.position.x, model.position.z)
	walk.sign = float(w.sign)
	walk.at = _walk_along(walk, pos, float(w.at))
	walk.mark = walk.at * walk.sign
	walk.mark_time = sim.time
	walk.max_speed = _most_speed(walk, walk.speed * 1.4)
	sim.add({"id": int(w.id), "pos": pos, "vel": _tangent(walk, walk.at) * walk.sign * walk.speed,
			"group": &"walker", "max_speed": walk.max_speed, "max_force": 4.0, "perception": 4.0,
			"body": {"radius": BODY_RADIUS, "blocked": true}, "data": walk, "rules": _rules(walk)})
	w.in_sim = true
	w.path = []
	w.erase("shown_at")


func _leave(w: Dictionary) -> void:
	if bool(w.in_sim):
		_sim.remove(int(w.id))
		w.in_sim = false


## Plan 0033, D2: the most speed of the boid of a walker (m/s) for a most
## speed "most". A walker with the speeds of its clips goes at a speed in
## their band (WalkerGait.band()): at most at the top of the band, and when
## "most" is under the band it stands (0). The boid has no least speed: with
## the low end of the band as the least speed of the boid, a walker that the
## other walker of a meeting pushed back went back at that speed, and turned
## back (a unit test of a corner, with the files of World e22e001). Under the
## band a walker plays idle (WalkerGait.choose()).
static func _most_speed(walk: _Walk, most: float) -> float:
	if walk.gait.is_empty():
		return most
	var band := WalkerGait.band(walk.gait)
	most = minf(most, band.y)
	return most if most >= band.x else 0.0


## The rules of a walker: its lane in the direction of its walk.
func _rules(walk: _Walk) -> Array:
	var path: Array = []
	var n := walk.flat.size()
	for k in n:
		var i := k if walk.sign > 0.0 else n - 1 - k
		var d := walk.flat[mini(i + 1, n - 1)] - walk.flat[maxi(i - 1, 0)]
		var t := d.normalized() * walk.sign if d.length_squared() > 0.0 else Vector2.RIGHT
		path.append(walk.flat[i] + Vector2(-t.y, t.x) * walk.lane)
	return [[&"follow", 1.0, {"path": path, "ahead": AHEAD_M}],
			[&"cruise", 0.5, {"speed": walk.speed}],
			[&"separation", 1.0, {"radius": 0.4}],
			[&"dodge", 2.0, {"radius": 0.2, "horizon": 2.0}],
			[&"avoid", 2.0, {"lookahead": 2.0, "clearance": BODY_RADIUS + 0.1}]]


## After each step of a walker (TownSim.after_step): the band of its way, and
## the turn at its end or when it does not go on.
func _after_step(_id: Variant, b: BoidsBoid) -> void:
	var walk := b.data as _Walk
	if walk == null:
		return
	var at := _walk_along(walk, b.pos, walk.at)
	var k := _segment(walk, at)
	var d := walk.flat[k + 1] - walk.flat[k]
	var t := d.normalized() if d.length_squared() > 0.0 else Vector2.RIGHT
	var normal := Vector2(-t.y, t.x)
	var off := (b.pos - walk.flat[k]).dot(normal)
	if absf(off) > walk.room:
		var out := normal * signf(off)
		b.pos -= out * (absf(off) - walk.room)
		b.vel -= out * maxf(0.0, b.vel.dot(out))
		off = clampf(off, -walk.room, walk.room)
	walk.at = at
	var before := walk.now
	walk.now = off * walk.sign
	# Plan 0032, Q8: all its waits in a row (behind me, behind a thing, at a
	# corner) are at most WAIT_MAX_S, with the next step. Before, each kind
	# of wait had its own limit, checked before the step: in frames of 1.6 s
	# (steps of 0.4 s) a walker waited 2.8 s at a corner and then 1.2 s
	# behind a lamp, and PT-93 counted a stand of more than 3 s in a meeting
	# (test_showcase_people.gd).
	var step := _sim.time - walk.step_time if walk.step_time >= 0.0 else 0.0
	walk.step_time = _sim.time
	if walk.waiting:
		walk.wait_row += step
	var may_wait := walk.wait_row + step <= WAIT_MAX_S
	# Me (or a thing on its way) in front of the walker: it walks on the side
	# of its way away from me.
	var lane := walk.side
	var wait := false
	var cross := false
	var side_speed := 0.3
	var me_ahead := 0.0
	var in_front := false
	var follow := INF
	var obstacle := _obstacle(b, walk, t * walk.sign, k, normal, off * walk.sign)
	if not obstacle.is_empty():
		var ahead_of: float = obstacle[2]
		var radius: float = obstacle[1]
		var kind: StringName = obstacle[3]
		var walker := kind == &"walker"
		me_ahead = ahead_of
		in_front = true
		# In the frame of its walk (more than 0: to its right). My place is to
		# the side of the line of the way at my place (_off_line()).
		var mine := ((obstacle[0] as Vector2) - walk.flat[k]).dot(normal) * walk.sign
		if kind == &"me":
			mine = _off_line(walk, obstacle[0], at + ahead_of * walk.sign) * walk.sign
		var now := off * walk.sign
		var away := signf(now - mine) if absf(now - mine) > 0.05 else 1.0
		# No room for its body on that side, and room on the other side. A
		# walker that comes also goes to its side: the two have the room.
		var clear := radius + BODY_RADIUS
		if not walker and walk.room - away * mine < clear and walk.room + away * mine >= clear:
			away = -away
		# Around me or a walker that comes: to the edge of its way. Around a
		# thing: only its body and MEET_GAP_M past the thing (PT-93: a walker
		# at the edge of the way of S2 at the bench was in the lane of the
		# walkers that came, and it waited, or the two stood).
		# A walker that comes in its band (the two bodies and MEET_GAP_M to
		# the side): each of the two goes to the right edge of its way (report
		# 0032, D-0032-03). The two are then at the two edges, and no walker
		# chooses a side again in the next step. Before, each chose the side
		# where it was in each step: in a crowd and in the long steps of the
		# slow frames, a walker went to the side of the walkers that came.
		# With room to the side, each keeps the side where it is.
		if walker and absf(now - mine) < radius + BODY_RADIUS + MEET_GAP_M:
			away = 1.0
		# Also around a thing (plan 0033, R2: at the bench of S2 a walker went
		# past a slower walker of its direction that went around the bench,
		# into the lane that walker needed, and that walker turned back).
		if walker or kind == &"thing":
			var lead := _leader(b, walk, t * walk.sign, k, normal, now)
			if lead != null:
				follow = (lead.data as _Walk).speed * FOLLOW_SPEED
		if kind == &"thing":
			lane = clampf(mine + away * (clear + MEET_GAP_M), -walk.room, walk.room)
			# It does not go past its lane on the side away from the thing: in
			# a step of 0.4 s (a slow frame) the rule avoid took a walker at the
			# bench of S2 1.3 m to the side, into the lane of the walker that
			# came, and the two turned back (report 0032, D-0032-03).
			var past := (now - lane) * away
			if past > 0.0:
				var out := normal * walk.sign * away
				b.pos -= out * past
				b.vel -= out * maxf(0.0, b.vel.dot(out))
				now = lane
				walk.now = now
		else:
			lane = _clear_of_things(b, walk, t * walk.sign, k, normal, away * walk.room)
			# Kept clear of a thing at that edge: it does not go past that lane
			# toward the middle of its way, or past the place where it was
			# before the step (report 0032, D-0032-03: in frames of 1.83 s the
			# rule avoid took a walker at the bench of S2 past its lane, into
			# the lane of the walker that came, and the two stood).
			if lane != away * walk.room:
				var least := minf(lane * away, before * away)
				var short := least - now * away
				if short > 0.0:
					var toward := normal * walk.sign * away
					b.pos += toward * short
					b.vel -= toward * minf(0.0, b.vel.dot(toward))
					now += away * short
					walk.now = now
		# The rule avoid turns it to the side of my middle where it is. On
		# the other side, its heading turns to the point of its lane at my
		# side first (boids has no side for avoid: the list for boids).
		cross = (now - mine) * away <= 0.05
		# Just before a thing it steps to the side of it, with no wait for the slow rules follow and avoid (BEFORE_THING_M).
		if kind == &"thing" and ahead_of < clear + BEFORE_THING_M and (lane - now) * away > 0.1:
			cross = true
			side_speed = SIDE_STEP_SPEED
		# On its left: it waits behind me for a walker that comes (not
		# when it is at my side already).
		var used := walk.waited + (_sim.time - walk.wait_from if walk.waiting else 0.0)
		if not walker and lane < 0.0 and ahead_of > clear and used < WAIT_MAX_S and may_wait \
				and _coming(b, t * walk.sign, ahead_of, radius):
			lane = walk.lane
			wait = true
	if not wait:
		wait = _waits_at_corner(b, walk, at, may_wait)
	if wait != walk.waiting:
		if walk.waiting:
			walk.waited += _sim.time - walk.wait_from
		walk.waiting = wait
		if wait:
			walk.wait_from = _sim.time
	var max_speed := _most_speed(walk, 0.0 if wait else minf(walk.speed * 1.4, follow))
	if max_speed != walk.max_speed:
		walk.max_speed = max_speed
		b.set_option("max_speed", max_speed)
	if wait:
		walk.mark_time = _sim.time
	if not in_front:
		walk.waited = 0.0
	if lane != walk.lane:
		walk.lane = lane
		b.set_option("rules", _rules(walk))
	if cross and not wait:
		# The point of its lane at my side: on the part of the line where I am.
		var mine_at := at + me_ahead * walk.sign
		var mk := _segment(walk, mine_at)
		var mt := _tangent(walk, mine_at)
		var beside := walk.flat[mk] + mt * (mine_at - walk.dist[mk]) + Vector2(-mt.y, mt.x) * (lane * walk.sign)
		var to := beside - b.pos
		if to.length_squared() > 0.0001:
			b.vel = to.normalized() * maxf(b.vel.length(), side_speed)
	var ahead := at * walk.sign
	if ahead > walk.mark + PROGRESS_M:
		walk.mark = ahead
		walk.mark_time = _sim.time
		walk.wait_row = 0.0
	var end := at >= walk.length - END_M if walk.sign > 0.0 else at <= END_M
	var left := walk.length - at if walk.sign > 0.0 else at
	if not end and left < END_NEAR_M and _sim.time - walk.mark_time > END_HOLD_S:
		end = true
	if not end and _sim.time - walk.mark_time > HOLD_S:
		walk.mark_time = maxf(walk.mark_time, _near_mark(b))
	# A walker that goes on again now does not turn back, for one more HOLD_S.
	var limit := HOLD_S * (2.0 if _goes_on(b.vel.dot(t) * walk.sign, b.vel.dot(Vector2(-t.y, t.x)) * walk.sign, walk.lane - walk.now) else 1.0)
	if end or _sim.time - walk.mark_time > limit:
		if end:
			walk.ends += 1
		else:
			walk.holds += 1
		walk.sign = -walk.sign
		walk.mark = at * walk.sign
		walk.mark_time = _sim.time
		walk.wait_row = 0.0
		b.vel = t * walk.sign * minf(b.vel.length(), 0.3)
		b.set_option("rules", _rules(walk))


## True for a walker that goes along its way, or to its lane ("to_lane" m to its right). The speeds are along its way and to its right (m/s).
static func _goes_on(along: float, right: float, to_lane: float) -> bool:
	return along > GOES_ON_SPEED or (absf(to_lane) > 0.1 and right * signf(to_lane) > GOES_ON_SPEED)


## What the walker b (in the direction "dir", on the segment k of its way,
## "now" m to the right of the line) goes around: me, when I am in front of
## it nearer than YIELD_M along its way and my body is in its way or at its
## edge (report 0032, D-0032-03: in PT-93 run 6 I walked 40 m to the side of
## a way, a walker went to the edge of the way away from me, and a walker that
## came kept right, to the same edge; the two stood), and no walker that comes
## is nearer than me (report 0032, D-0032-03: a walker turned at the end of
## its way, a walker of the way came 1 m behind it, and I went past the first
## along the line of the way; it went around me to the right edge of the
## walker that came, and the two stood); else the nearest of:
## - a thing (add_keep_out()) in front of it nearer than YIELD_M that its lane
##   goes into (PT-93: a bench at the side of the way of S2 made a narrow
##   place, and two walkers that met there turned back), before a walker;
## - a walker that comes toward it nearer than MEET_LOOK_M, with the two
##   bodies and MEET_GAP_M to the side of it, or between it and its lane.
## [the center, the radius, the distance in front of it along the way, the
## kind: &"me", &"thing", or &"walker"], or [] for nothing.
func _obstacle(b: BoidsBoid, walk: _Walk, dir: Vector2, k: int, normal: Vector2, now: float) -> Array:
	var me: Array = []
	if _player_pos != Vector2.INF:
		var ahead_of := (_player_pos - b.pos).dot(dir)
		if ahead_of > 0.0 and ahead_of < YIELD_M \
				and absf(_off_line(walk, _player_pos, walk.at + ahead_of * walk.sign)) < walk.room + player_radius + BODY_RADIUS:
			me = [_player_pos, player_radius, ahead_of, &"me"]
	var best: Array = []
	var thing: Array = []
	var look := maxf(YIELD_M, MEET_LOOK_M)
	for n: BoidsNeighbor in _sim.near(b.pos + dir * look / 2.0, look / 2.0 + walk.room + 1.0):
		if n.body == null or BoidsBoid.same_id(n.id, b.id):
			continue
		var ahead_of := (n.pos - b.pos).dot(dir)
		if ahead_of <= 0.0:
			continue
		if n.group != &"thing" and not best.is_empty() and ahead_of >= float(best[2]):
			continue
		# In the frame of its walk (more than 0: to its right).
		var mine := (n.pos - walk.flat[k]).dot(normal) * walk.sign
		if n.group == &"thing":
			# Its lane goes by the thing, and the thing is not just before it, between it and its lane: no change.
			var clear: float = n.body.radius + BODY_RADIUS
			var between := absf(now - mine) < clear or (mine - now) * (walk.side - mine) > 0.0
			if ahead_of >= YIELD_M or (absf(walk.side - mine) >= clear and (ahead_of >= clear + BEFORE_THING_M or not between)):
				continue
			if thing.is_empty() or ahead_of < float(thing[2]):
				thing = [n.pos, n.body.radius, ahead_of, &"thing"]
		elif n.group == &"walker":
			var other := n.data as _Walk
			if other == null or ahead_of >= MEET_LOOK_M or _tangent(other, other.at).dot(dir) * other.sign > -0.5:
				continue
			var band := n.body.radius + BODY_RADIUS + MEET_GAP_M
			if absf(now - mine) >= band and (mine - now) * (walk.side - mine) <= 0.0:
				continue
			best = [n.pos, n.body.radius, ahead_of, &"walker"]
	if not me.is_empty() and (best.is_empty() or float(best[2]) >= float(me[2])):
		return me
	# A thing in its lane comes before a walker (report 0032, D-0032-03: at the
	# bench of S2 a walker kept right for a walker that came, into the bench).
	return thing if not thing.is_empty() else best


## The last time at which a walker nearer than NEAR_GO_M to the walker b went
## on (its mark_time), or -INF. A walker turns back after HOLD_S only when no
## walker near it went on in that time: the walkers near it do not go on
## either (plan 0033, R2: at the bench of S2 a walker stood 3 s behind a
## slower walker of its direction while a walker came, and a walker stood 3 s
## at the bench while two walkers came through, one after the other; the two
## turned back in the meeting, and the walkers near them went on). When two
## walkers stand face to face, the first turns back, and the second then goes
## on.
func _near_mark(b: BoidsBoid) -> float:
	var last := -INF
	for n: BoidsNeighbor in _sim.near(b.pos, NEAR_GO_M):
		if n.group != &"walker" or BoidsBoid.same_id(n.id, b.id):
			continue
		var other := n.data as _Walk
		if other != null and n.pos.distance_squared_to(b.pos) < NEAR_GO_M * NEAR_GO_M:
			last = maxf(last, other.mark_time)
	return last


## The walker of the direction of the walker b (in the direction "dir", on the
## segment k of its way, "now" m to the right of the line) in front of it
## nearer than FOLLOW_M, in its band (the two bodies and MEET_GAP_M to the
## side), or null.
func _leader(b: BoidsBoid, walk: _Walk, dir: Vector2, k: int, normal: Vector2, now: float) -> BoidsNeighbor:
	var best: BoidsNeighbor = null
	var best_ahead := FOLLOW_M
	for n: BoidsNeighbor in _sim.near(b.pos + dir * FOLLOW_M / 2.0, FOLLOW_M / 2.0 + 1.0):
		if n.group != &"walker" or n.body == null or BoidsBoid.same_id(n.id, b.id):
			continue
		var other := n.data as _Walk
		if other == null or _tangent(other, other.at).dot(dir) * other.sign < 0.5:
			continue
		var ahead_of := (n.pos - b.pos).dot(dir)
		if ahead_of <= 0.0 or ahead_of >= best_ahead:
			continue
		var mine := (n.pos - walk.flat[k]).dot(normal) * walk.sign
		if absf(now - mine) >= n.body.radius + BODY_RADIUS + MEET_GAP_M:
			continue
		best = n
		best_ahead = ahead_of
	return best


## True when the walker b (at "at" m along its way) waits before a corner of
## its way (CORNER_TURN): a walker that comes to the point of the corner, or is
## on it, is nearer to the point than b, and nearer than CORNER_M. Not when
## "may_wait" is false (its waits in a row, Q8).
func _waits_at_corner(b: BoidsBoid, walk: _Walk, at: float, may_wait := true) -> bool:
	if walk.corner_wait:
		walk.corner_waited += _sim.time - walk.corner_mark
	walk.corner_mark = _sim.time
	walk.corner_wait = false
	var corner := -1
	for i in walk.corners:
		var ahead := (walk.dist[i] - at) * walk.sign
		if ahead > 0.0 and ahead < CORNER_LOOK_M:
			corner = i
			break
	if corner != walk.corner:
		walk.corner = corner
		walk.corner_waited = 0.0
	if corner < 0 or walk.corner_waited >= WAIT_MAX_S or not may_wait:
		return false
	var point := walk.flat[corner]
	var mine := b.pos.distance_to(point)
	# At a crossing its way goes straight through the point: a walker of its
	# way that comes in the other direction passes it in its own lane, as on a
	# straight way (plan 0032, Q8: at the crossing (85.8, 100.7) a walker
	# waited 2.4 s for a walker of its way, then the two and the walker behind
	# the other stood in the point, and PT-93 counted a stand of 3.2 s).
	var crossing := walk.crossings.has(corner)
	for n: BoidsNeighbor in _sim.near(point, CORNER_M):
		if n.group != &"walker" or BoidsBoid.same_id(n.id, b.id):
			continue
		var other := n.data as _Walk
		if other == null or other.waiting or (other.way == walk.way and (crossing or other.sign == walk.sign)):
			continue
		var theirs := n.pos.distance_to(point)
		if theirs >= CORNER_M or theirs >= mine:
			continue
		if theirs < BODY_RADIUS or (point - n.pos).dot(n.vel) > 0.0:
			walk.corner_wait = true
			return true
	return false


## The lane "lane" of the walker b at the edge of its way (in the frame of its
## walk: more than 0 is to its right), moved toward the line of its way until
## its body and MEET_GAP_M pass each thing at that edge, in front of it nearer
## than YIELD_M or at its side. Report 0032, D-0032-03: on the way to the west
## of the spot S2 a bench is 1.5 m to the side of the line, out of the lane of
## a walker but at the edge of the way. A walker that met a walker there went
## to the edge, into the bench; in a step of 0.4 s the rule avoid took it
## across the line, to the side of the walker that came, and the two turned
## back.
func _clear_of_things(b: BoidsBoid, walk: _Walk, dir: Vector2, k: int, normal: Vector2, lane: float) -> float:
	for n: BoidsNeighbor in _sim.near(b.pos + dir * YIELD_M / 2.0, YIELD_M / 2.0 + walk.room + 1.0):
		if n.group != &"thing" or n.body == null:
			continue
		var gap: float = n.body.radius + BODY_RADIUS + MEET_GAP_M
		var ahead_of := (n.pos - b.pos).dot(dir)
		if ahead_of >= YIELD_M or ahead_of <= -gap:
			continue
		var mine := (n.pos - walk.flat[k]).dot(normal) * walk.sign
		if signf(mine) == signf(lane) and absf(mine) > absf(lane) and absf(mine - lane) < gap:
			lane = mine - signf(mine) * gap
	return lane


## True when a walker that does not wait comes toward the walker b (in the
## direction "dir"), at my side or past me (I am "me_ahead" m in front of b,
## and "radius" is my radius), within COMING_M past me.
func _coming(b: BoidsBoid, dir: Vector2, me_ahead: float, radius: float) -> bool:
	var from := me_ahead - radius - 2.0 * BODY_RADIUS
	var to := me_ahead + COMING_M
	for n: BoidsNeighbor in _sim.near(b.pos + dir * (from + to) / 2.0, (to - from) / 2.0 + 1.0):
		if n.group != &"walker" or BoidsBoid.same_id(n.id, b.id):
			continue
		var along := (n.pos - b.pos).dot(dir)
		var other := n.data as _Walk
		if along > from and along < to and n.vel.dot(dir) < -0.2 and (other == null or not other.waiting):
			return true
	return false


## The distance along the line of its point nearest to pos, near "near" (m):
## on the parts of the line from 5 m before "near" to 5 m after it. A binary
## search finds the first of these parts: a line of a footway has many
## points, and each step of each walker calls this function (_after_step(),
## and _off_line() when I am in front of the walker).
static func _walk_along(walk: _Walk, pos: Vector2, near: float) -> float:
	var best := INF
	var best_at := 0.0
	for k in range(maxi(walk.dist.bsearch(near - 5.0, true) - 1, 0), walk.flat.size() - 1):
		if walk.dist[k] > near + 5.0:
			break
		var a := walk.flat[k]
		var ab := walk.flat[k + 1] - a
		var n := ab.length_squared()
		var t := clampf((pos - a).dot(ab) / n, 0.0, 1.0) if n > 0.0 else 0.0
		var dd := pos.distance_squared_to(a + ab * t)
		if dd < best:
			best = dd
			best_at = walk.dist[k] + t * sqrt(n)
	return best_at if best < INF else near


## The distance of the point "pos" to the right of the line of the way (in the
## direction of the line), on the part of the line nearest to it (it looks 5 m
## around "near" m along the way). Plan 0033 (PT-93 run 5 in CI): near a bend
## of the line of S5, a walker that came to me measured my place to the side
## of the line of its own part: at (-54.8, -258.5) I am 0.13 m from that
## line, and 1.0 m from the line at my place. Past the bend the walker chose
## the other side around me, then the first side again; it waited behind me
## for a walker that came, and turned back (test_showcase_people.gd).
static func _off_line(walk: _Walk, pos: Vector2, near: float) -> float:
	var at := _walk_along(walk, pos, near)
	var k := _segment(walk, at)
	var t := _tangent(walk, at)
	return (pos - walk.flat[k]).dot(Vector2(-t.y, t.x))


## The part of the line that has the distance "at".
static func _segment(walk: _Walk, at: float) -> int:
	return clampi(walk.dist.bsearch(at, true) - 1, 0, walk.flat.size() - 2)


static func _tangent(walk: _Walk, at: float) -> Vector2:
	var k := _segment(walk, at)
	var d := walk.flat[k + 1] - walk.flat[k]
	return d.normalized() if d.length_squared() > 0.0 else Vector2.RIGHT


## The walkers at their places on the ground, with their fronts in the
## direction of their walk. A walker is shown where it was one tick
## (TownSim.TICK_MS) back in time, on the line of its last steps (PATH_STEPS,
## _at_time()): thus it goes on the screen at its speed in each frame. Plan
## 0033, D2 (PT-96): a step is due each tick, at the first frame after that
## time, or it is all of a frame that is longer than a tick. Before, the
## walker was shown between its places before and after its last step: in a
## long frame at its place before its last step, after a long frame it moved
## the length of the long step (three times its speed in a frame of 0.12 s
## after one of 0.4 s), and in frames of 0.069 s (steps of 0.069 s and 0.138
## s) it went at 0.8 to 2.2 m/s. "delta": the time of the frame (s). A walker
## is never shown in my body (report 0032, D-0032-03): see _out_of_me().
func _show_walkers(delta: float) -> void:
	_turned.clear()
	keep_bodies()
	_sim.packed_snapshot(_ids, _values)
	_find_beside()
	var beside: Array = []
	var tick := TownSim.TICK_MS / 1000.0
	var touch := player_radius + BODY_RADIUS
	for k in _ids.size():
		var id: Variant = _ids[k]
		if not id is int:
			continue
		var w: Dictionary = walkers[id]
		var walk: _Walk = w.walk
		var i := k * TownSim.PACKED
		var pos := Vector2(_values[i], _values[i + 1])
		var vel := Vector2(_values[i + 2], _values[i + 3])
		var last := Vector2(_values[i + 4], _values[i + 5])
		var step_dt := maxf(_values[i + 7], 0.001)
		var path: Array = w.get("path", [])
		_add_step(path, _values[i + 6] - step_dt, last)
		_add_step(path, _values[i + 6], pos)
		w.path = path
		var p := _at_time(path, _sim.time - tick)
		var model: WorldModel = w.model
		# Report 0033, D-0033-01: its front is in the direction in which it
		# goes on the screen: the motion of its last step (the line of its
		# last steps is one tick back in time), not the velocity of its boid
		# after that step. In the step where it turns back, its boid turns at
		# once, but on the screen it goes forward for one more tick: with its
		# front to the back, the clip moved the foot on the ground forward
		# too, and the foot slid 10 cm to 23 cm.
		var moved := (pos - last) / step_dt
		if _values[i + 6] != float(w.get("step_at", -INF)):
			w.step_at = _values[i + 6]
			w.sign_before = float(w.get("sign_after", walk.sign))
			w.sign_after = walk.sign
		var tangent := _tangent(walk, walk.at)
		var face_sign := walk.sign
		if float(w.sign_before) != walk.sign and moved.dot(tangent * walk.sign) < 0.0:
			face_sign = float(w.sign_before)
		# Its front is at most FACE_TURN from the direction of its walk: a
		# walker that is pushed back or to the side, or steps to its lane,
		# does not turn around (report 0032, D-0032-03).
		var face := tangent * face_sign
		if moved.length() > 0.05:
			face = face.rotated(clampf(face.angle_to(moved), -FACE_TURN, FACE_TURN))
		var front := Vector3(face.x, 0.0, face.y)
		var before_basis := model.transform.basis
		var basis := before_basis
		if front.length() > 0.05:
			basis = Basis.looking_at(-front.normalized(), Vector3.UP)
		var before: Vector2 = w.get("shown_at", Vector2.INF)
		# Plan 0033, D2: the clip from the speed of its last step (over the
		# time of that step), and its play speed from the speed at which the
		# walker moved on the screen in this frame: its feet stay on the
		# ground. Under the band of its clips it stands (idle). (Over a tick,
		# a step of a long frame of PT-96 in CI was 2.5 times its speed: the
		# clip played at 1.4 times its speed, and the feet slid 0.27 m.)
		var gait := {}
		if not walk.gait.is_empty():
			gait = WalkerGait.choose(last.distance_to(pos) / step_dt, walk.gait)
			if delta > 0.0 and before != Vector2.INF and walk.gait.has(str(gait.clip)):
				gait.scale = clampf(p.distance_to(before) / delta / float(walk.gait[str(gait.clip)]),
						WalkerGait.BAND.x, WalkerGait.BAND.y)
		# The place on the line of the steps ("p") is where the clip moves
		# the walker. Its shift is the turns round the foot on the ground
		# (turn_round_feet(), after the clips of this frame), and the steps
		# along its front of the frame before (_front_step()).
		var shift: Vector2 = w.get("foot_shift", Vector2.ZERO)
		if before == Vector2.INF:
			shift = Vector2.ZERO
		shift = shift.move_toward(Vector2.ZERO, FOOT_SHIFT_BACK * delta)
		if before != Vector2.INF and delta <= FRONT_STEP_MOST_S and walk.gait.has(str(gait.get("clip", ""))) \
				and not _feet(w).is_empty():
			shift += _front_step(before_basis, basis, p - before)
		_show_at(w, basis, p, shift.limit_length(FOOT_SHIFT_MOST), pos, touch)
		if _beside.has(id):
			beside.append([w, basis, p, pos])
		if not before_basis.z.is_equal_approx(basis.z):
			# (The clip of this frame did not play yet: these are the heights of the feet before.)
			_turned.append([w, before_basis, p, pos, _ball_heights(_feet(w))])
		w.at = walk.at
		w.sign = walk.sign
		w.now = walk.now
		if not walk.gait.is_empty():
			w.shown_at = p
			# (A model with no clip idle stops its clip.)
			var still := str(gait.clip) == WalkerGait.IDLE and not model.has_clip(WalkerGait.IDLE)
			if still != bool(w.stopped):
				w.stopped = still
				model.set_animation_active(not still)
			if not still:
				model.play_clip(str(gait.clip), float(gait.scale), WalkerGait.BLEND_S)
			continue
		var stopped := vel.length() < 0.2
		if stopped != bool(w.stopped):
			w.stopped = stopped
			model.set_animation_active(not stopped)
	# The first of two walkers side by side was shown before the second one had its place of this frame.
	for b: Array in beside:
		_show_at(b[0], b[1], b[2], b[0].foot_shift, b[3], touch)


## The place that the physics has for the body of each walker in its next step: the place before this frame.
func keep_bodies() -> void:
	for w in walkers:
		var model: Node3D = w.model
		if is_instance_valid(model):
			w.body_at = Vector2(model.position.x, model.position.z)


## A walker at the place "p" on the line of its steps, with the shift "shift"
## (m, on the ground), and out of my body (_out_of_me(); "pos": its place in
## the simulation, "touch": the two radii).
func _show_at(w: Dictionary, basis: Basis, p: Vector2, shift: Vector2, pos: Vector2, touch: float) -> void:
	var at := p + shift
	if shift != Vector2.ZERO:
		at = _off_others(w, at, p)
	if _player_pos != Vector2.INF:
		# PT-74 run 2 (CI run 52703685478, 2026-12-30): the physics has the new place of a walker only after its next step. In that step I
		# went up to 5 cm into a walker that had just come to my body. So a walker that moves stays that far from me. A walker that
		# stands does not move, and I cannot push it along.
		var body_at: Vector2 = w.get("body_at", at)
		at = _out_of_me(at, pos, touch + minf(_player_step, at.distance_to(body_at)))
	w.foot_shift = at - p
	var y := (_world.ground_height(at.x, at.y) if _world != null else 0.0) + 0.03
	(w.model as Node3D).transform = Transform3D(basis, Vector3(at.x, y, at.y))


## The place "at" of a walker with its shift: the shift does not move its body into another walker. On their lines ("p") two walkers keep
## the two bodies apart. PT-93 (CI run 52488017480, 2026-12-29): two walkers side by side were shown 0.46 m apart, and 0.41 m in my
## probe, with a shift of 0.13 m and 0.10 m toward each other. The bodies touch at 0.56 m.
func _off_others(w: Dictionary, at: Vector2, p: Vector2) -> Vector2:
	const TOUCH := 2.0 * BODY_RADIUS
	for id: int in _beside.get(int(w.id), NOBODY_BESIDE):
		var there: Vector3 = (walkers[id].model as Node3D).position
		var other := Vector2(there.x, there.z)
		var gap := at.distance_to(other)
		if gap >= TOUCH or gap < 0.001:
			continue
		var least := minf(TOUCH, p.distance_to(other))
		if gap < least:
			at = other + (at - other) * (least / gap)
	return at


## The walkers that have another walker nearer than BESIDE_M, and those walkers (_beside), one time for each frame.
func _find_beside() -> void:
	_beside.clear()
	var n := _ids.size()
	for k in n:
		if not _ids[k] is int:
			continue
		var x := _values[k * TownSim.PACKED]
		var z := _values[k * TownSim.PACKED + 1]
		for j in range(k + 1, n):
			if absf(_values[j * TownSim.PACKED] - x) > BESIDE_M or absf(_values[j * TownSim.PACKED + 1] - z) > BESIDE_M or not _ids[j] is int:
				continue
			for pair: Array in [[int(_ids[k]), int(_ids[j])], [int(_ids[j]), int(_ids[k])]]:
				if not _beside.has(pair[0]):
					_beside[pair[0]] = []
				_beside[pair[0]].append(pair[1])


## Report 0033, D-0033-01 (PT-96): each walker whose front turned in this
## frame turns round the ball of the foot that is on the ground, as a person
## turns: its place shifts on the ground. The ball of the foot on the ground
## is the lower ball. This comes after the clips of the frame (_AfterClips):
## with the pose of the frame before, the pivot was 13 cm from the ball at 10
## frames each second, and a ball slid 5.2 cm in a turn (a unit test). Before,
## a walker turned round its middle: in a step with a turn of 9° to 14° (its
## boid went to the side of its way), the ball of the foot on the ground moved
## 1.8 cm to 2.6 cm more than the 1.3 cm of the clip, and PT-96 measured 2.8
## cm to 3.7 cm (the limit is 3 cm). A model with no balls of the feet does
## not shift.
func turn_round_feet() -> void:
	var touch := player_radius + BODY_RADIUS
	for turned: Array in _turned:
		var w: Dictionary = turned[0]
		var model: WorldModel = w.model
		if not is_instance_valid(model):
			continue
		var feet := _feet(w)
		if feet.is_empty():
			continue
		var skeleton := feet[0] as Skeleton3D
		var to_model: Transform3D = feet[1]
		var ball := to_model * skeleton.get_bone_global_pose(int(feet[2])).origin
		var other := to_model * skeleton.get_bone_global_pose(int(feet[3])).origin
		# The foot that is on the ground at the start and at the end of the frame. In a long frame, the foot that is
		# lower at its end can be the one that has just come down: round it, the other foot slid 3 cm to 6 cm.
		var was: Vector2 = turned[4]
		if maxf(other.y, was.y) < maxf(ball.y, was.x):
			ball = other
		var before: Basis = turned[1]
		var basis := model.transform.basis
		if before.z.angle_to(basis.z) > PIVOT_MOST:
			continue
		var moved := before * ball - basis * ball
		var shift := ((w.foot_shift as Vector2) + Vector2(moved.x, moved.z)).limit_length(FOOT_SHIFT_MOST)
		_show_at(w, basis, turned[2], shift, turned[3], touch)
	_turned.clear()


## Report 0033, D-0033-01 (PT-96 in CI, frames of 0.1 s to 0.4 s): the shift
## that keeps the foot on the ground in a frame in which the walker goes
## "moved" (m, on the ground) and its front at the start of the frame is that
## of "before". In the frame the clip moves the foot on the ground back along
## that front, as far as the walker goes on the screen; the walker then goes
## along that front, and turns round the foot after the clip
## (turn_round_feet()). In a frame longer than a tick of the simulation
## (TownSim.TICK_MS) the walker goes mostly along the front of this frame,
## not of the frame before: with no shift, the foot slid that far to the side
## (a turn of 13° in a step: 3.2 cm; a unit test with frames of 0.1 s and
## 0.4 s by turns: 5.2 cm). In frames of a tick or less, the walker goes along
## its front of the frame before, and the shift is 0. The direction of the
## motion counts only in the turn from the front before to the front after
## ("after"): a walker that goes to the side more than FACE_TURN from its way
## (it passes a walker) goes there with no shift, and its foot slides as
## before (with the shift, two shown walkers came 0.45 m apart, nearer than
## their bodies, in the unit tests of the meetings). No shift in a turn of
## more than PIVOT_MOST (a walker that turns back).
static func _front_step(before: Basis, after: Basis, moved: Vector2) -> Vector2:
	var from := Vector2(before.z.x, before.z.z)
	var to := Vector2(after.z.x, after.z.z)
	var length := moved.length()
	if length < 0.0001 or from.length() < 0.01 or to.length() < 0.01:
		return Vector2.ZERO
	from = from.normalized()
	var turn := from.angle_to(to)
	if absf(turn) > PIVOT_MOST:
		return Vector2.ZERO
	var along := clampf(from.angle_to(moved), minf(0.0, turn), maxf(0.0, turn))
	return (from - from.rotated(along)) * length


## The feet of a walker (_feet_of()), kept in the walker. For a model with no
## balls of the feet, I look again at most once each second (a level of the
## model can come later).
static func _feet(w: Dictionary) -> Array:
	var feet: Array = w.get("feet", [])
	if not feet.is_empty() and is_instance_valid(feet[0]):
		return feet
	var now := Time.get_ticks_msec()
	if feet.is_empty() and now < int(w.get("feet_look_ms", 0)):
		return []
	feet = _feet_of(w.model)
	w.feet = feet
	w.feet_look_ms = now + 1000
	return feet


## The heights of the two balls of the feet (_feet()) in the axes of the model now; ZERO with no feet.
static func _ball_heights(feet: Array) -> Vector2:
	if feet.is_empty():
		return Vector2.ZERO
	var skeleton := feet[0] as Skeleton3D
	var to_model: Transform3D = feet[1]
	return Vector2((to_model * skeleton.get_bone_global_pose(int(feet[2])).origin).y,
			(to_model * skeleton.get_bone_global_pose(int(feet[3])).origin).y)


## The skeleton of a model with the balls of the feet, its transform in the
## axes of the model, and the bones of the two balls: [skeleton, transform,
## ball_l, ball_r]; [] when the model has none.
static func _feet_of(model: WorldModel) -> Array:
	for node: Node in model.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		var left := skeleton.find_bone("ball_l")
		var right := skeleton.find_bone("ball_r")
		if left < 0 or right < 0:
			continue
		var to_model := skeleton.transform
		var parent := skeleton.get_parent()
		while parent != null and parent != model:
			if parent is Node3D:
				to_model = (parent as Node3D).transform * to_model
			parent = parent.get_parent()
		return [skeleton, to_model, left, right]
	return []


## Adds the place "at" of a walker at the time "time" to the line of its last
## steps ("path": [time, place] pairs, the oldest first). The sim has the last
## word on a place at a time that the line has: the place changes.
static func _add_step(path: Array, time: float, at: Vector2) -> void:
	if not path.is_empty():
		var newest: Array = path[path.size() - 1]
		if absf(float(newest[0]) - time) < 0.0001:
			newest[1] = at
			return
		if float(newest[0]) > time:
			return
	path.append([time, at])
	while path.size() > PATH_STEPS:
		path.pop_front()


## The place on the line of the last steps ("path", _add_step()) at the time
## "time": before the oldest place, the oldest; after the newest, the newest.
static func _at_time(path: Array, time: float) -> Vector2:
	if path.is_empty():
		return Vector2.ZERO
	if time <= float(path[0][0]):
		return path[0][1]
	for j in range(1, path.size()):
		var t1 := float(path[j][0])
		if time <= t1:
			var t0 := float(path[j - 1][0])
			var f := (time - t0) / (t1 - t0) if t1 > t0 else 1.0
			return (path[j - 1][1] as Vector2).lerp(path[j][1], f)
	return path[path.size() - 1][1]


## The place where a walker is shown ("shown", on the line of its last steps),
## out of my body ("touch": the two radii). In a frame longer than a step the
## walker is shown at its place before its last step: the simulation made
## that place against my place of the frame before, and I moved after that.
## My body then stopped at the walker where it was shown two steps before,
## and it was in my body (report 0032, D-0032-03: 0.48 m in CI run 533; the
## bodies touch at 0.53 m). Thus in my body the walker is shown at its place
## now ("pos"), which the simulation keeps out of my body; if that is in my
## body also (the band of its way), at the nearest place out of my body.
func _out_of_me(shown: Vector2, pos: Vector2, touch: float) -> Vector2:
	if shown.distance_squared_to(_player_pos) >= touch * touch:
		return shown
	if pos.distance_squared_to(_player_pos) >= touch * touch:
		return pos
	var away := pos - _player_pos
	if away.length_squared() < 0.0001:
		away = shown - _player_pos
	if away.length_squared() < 0.0001:
		away = Vector2.RIGHT
	return _player_pos + away.normalized() * touch


## Report 0026, D-0026-28 and D-0026-38 (PT-73): the worst case of the budget
## of a shot. Each walker of the spots of the shot stands still at the point of
## its way nearest to the eye that is HELD_NEAR_M to HELD_FAR_M in front of the
## eye and in the frame (the nearest point of a way could be under or behind
## the eye). A walker whose way has no such point walks on. Returns the count.
const HELD_NEAR_M := 3.0
const HELD_FAR_M := 10.0
const HELD_STEP_M := 0.5


func hold_spot_walkers(shot_id: String, camera: Camera3D) -> int:
	var eye := camera.global_position
	var forward := -camera.global_transform.basis.z
	held_points.clear()
	held_far = 0
	var count := 0
	for w: Dictionary in walkers:
		if str(w.get("shot", "")) != shot_id:
			continue
		var line: PackedVector3Array = w.line
		var total := 0.0
		for i in line.size() - 1:
			total += line[i].distance_to(line[i + 1])
		var best := -1.0
		var best_gap := INF
		# With no such point: the nearest point in the frame at least HELD_NEAR_M in front.
		var other := -1.0
		var other_gap := INF
		var keep: float = w.at
		var s := 0.0
		while s <= total:
			w.at = s
			var p := _walker_transform(w).origin
			var ahead := (p - eye).dot(forward)
			var gap := Vector2(p.x - eye.x, p.z - eye.z).length()
			if ahead >= HELD_NEAR_M and camera.is_position_in_frustum(p + Vector3(0, 0.9, 0)):
				if ahead <= HELD_FAR_M and gap < best_gap:
					best_gap = gap
					best = s
				if gap < other_gap:
					other_gap = gap
					other = s
			s += HELD_STEP_M
		if best < 0.0:
			best = other
			if best >= 0.0:
				held_far += 1
		if best < 0.0:
			w.at = keep
			continue
		w.at = best
		w.held = true
		_leave(w)
		_place_walker(w)
		# A walker that the part of the hour hides shows while it is held: the
		# worst case counts it (in audit 4 the counts of S5 did not change).
		w.was_visible = (w.model as WorldModel).visible
		(w.model as WorldModel).visible = true
		held_points.append((w.model as WorldModel).global_position)
		count += 1
	return count


## The walkers of hold_spot_walkers() walk again.
func release_walkers() -> void:
	for w: Dictionary in walkers:
		if bool(w.get("held", false)):
			(w.model as WorldModel).visible = bool(w.get("was_visible", true))
			w.held = false
			if (w.model as WorldModel).visible:
				_enter(w)
		w.held = false


func _place_walker(w: Dictionary) -> void:
	(w.model as WorldModel).transform = _walker_transform(w)


## The place of a walker: "at" m along its line, "now" m to the right of it, its
## front in the direction of its walk.
func _walker_transform(w: Dictionary) -> Transform3D:
	var line: PackedVector3Array = w.line
	var along := 0.0
	for i in line.size() - 1:
		var length := line[i].distance_to(line[i + 1])
		if along + length >= float(w.at) or i == line.size() - 2:
			var t := clampf((float(w.at) - along) / maxf(length, 0.001), 0.0, 1.0)
			var p := line[i].lerp(line[i + 1], t)
			var dir := (line[i + 1] - line[i]) * float(w.sign)
			dir.y = 0.0
			if dir.length() < 0.001:
				dir = Vector3.BACK
			# People keep to the right of the way.
			p += dir.normalized().cross(Vector3.UP) * float(w.get("now", 0.0))
			p.y = (_world.ground_height(p.x, p.z) if _world != null else 0.0) + 0.03
			return Transform3D(Basis.looking_at(-dir.normalized(), Vector3.UP), p)
		along += length
	return (w.model as WorldModel).transform


## The walkers: on the ways of the types of the config in the park, or on its ways.
func _add_walkers(world: VungTau, showcase: Showcase, cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var types: Array = cfg.get("types", ["footway", "pedestrian"])
	var ways: Array = cfg.get("ways", [])
	var min_length := float(cfg.get("min_length_m", 20.0))
	var lines: Array[PackedVector3Array] = []
	var widths: Array[float] = []
	var spot_flat: Array[PackedVector2Array] = []
	for spot: Dictionary in cfg.get("spots", []):
		var flat := PackedVector2Array()
		for p: Array in spot.line:
			flat.append(Vector2(float(p[0]), float(p[1])))
		spot_flat.append(flat)
	for road: Dictionary in world.data.roads:
		var named := ways.has(int(road.id))
		if not named and not str(road.type) in types:
			continue
		var line := PackedVector3Array()
		for p: Array in road.points:
			var point := Vector3(float(p[0]), float(p[1]), float(p[2]))
			var inside := showcase.contains(point.x, point.z) and (named or (showcase.park.size() >= 3 and
					Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), showcase.park)))
			if inside:
				line.append(point)
			elif line.size() >= 2:
				break
		for part in _off_spots(line, spot_flat):
			if part.size() >= 2 and Showcase._line_length(part) >= min_length:
				lines.append(part)
				widths.append(float(road.get("width", 2.0)))
	if lines.is_empty():
		return
	_straight_through(lines, widths)
	var models := _with_files(cfg.get("models", []))
	var speed: Array = cfg.get("speed_m_s", [0.9, 1.3])
	var keep_right: Array = cfg.get("keep_right_m", [0.0, 0.0])
	# The spots: walkers on a short way in the frame of a shot (report 0026,
	# D-0026-07), in the order of the walkers, so the first of the day are there.
	# Each entry: [the line, the place of the walker on it, the walkers on it].
	var spot_lines: Array = []
	for spot: Dictionary in cfg.get("spots", []):
		var spot_line := PackedVector3Array()
		for p: Array in spot.line:
			spot_line.append(Vector3(float(p[0]), world.ground_height(float(p[0]), float(p[1])), float(p[1])))
		var n := int(spot.get("count", 0))
		for k in n:
			spot_lines.append([spot_line, k, n, str(spot.get("shot", ""))])
	# Every other walker is on a spot, so the spots have people at each hour (the
	# order of the list is the order in which the people come: _show()).
	var count := int(cfg.get("count", 0))
	var plan: Array = []
	for i in count:
		var on_spot := not spot_lines.is_empty() and (i % 2 == 0 or count - i <= spot_lines.size())
		plan.append(spot_lines.pop_front() if on_spot else null)
	for i in count:
		var model := WorldModel.make(str(models[i % models.size()]))
		if model == null:
			continue
		var which := rng.randi() % lines.size()
		var line: PackedVector3Array = lines[which]
		# Not on the borders of the way: the half of the width less a body and a border.
		var room := maxf(widths[which] / 2.0 - 0.5, 0.0)
		var spot: Array = plan[i] if plan[i] != null else []
		if not spot.is_empty():
			line = spot[0]
			room = 1.0
		var length := Showcase._line_length(line)
		# The walkers of a spot start apart, one in each part of its line.
		var start := rng.randf() * length
		if not spot.is_empty():
			start = (float(spot[1]) + rng.randf_range(0.25, 0.75)) / float(spot[2]) * length
		var side := minf(rng.randf_range(float(keep_right[0]), float(keep_right[1])), room)
		add_child(model)
		model.custom_ranges = PEOPLE_RANGES
		model.apply_ranges()
		_far_no_shadow(model)
		if WalkerGait.speeds_of(model.clips()).is_empty():
			model.play("walk", rng.randf())
		else:
			model.play_clip(WalkerGait.WALK, 1.0, 0.0, rng.randf())
		var walk_speed := rng.randf_range(float(speed[0]), float(speed[1]))
		var walk_sign := 1.0 if rng.randf() < 0.5 else -1.0
		add_walker(model, line, maxf(room, 0.7), side, walk_speed, walk_sign, start,
				str(spot[3]) if not spot.is_empty() else "")
		await _pause()
	mark_crossings()
	_add_keep_outs(showcase, world.street_trees)


## Report 0032, D-0032-03: the parts of a line of the map that are farther
## than SPOT_NEAR_M from the line of each spot. The line of the spot S2 lies on
## a footway of the map: the four walkers of the spot and the walkers of the
## footway were in one band, and in a crowd a walker did not go on for HOLD_S
## and turned back in a meeting. There the walkers of the spot walk.
static func _off_spots(line: PackedVector3Array, spots: Array[PackedVector2Array]) -> Array[PackedVector3Array]:
	var parts: Array[PackedVector3Array] = []
	var part := PackedVector3Array()
	for point in line:
		if _near_spot(Vector2(point.x, point.z), spots):
			if not part.is_empty():
				parts.append(part)
				part = PackedVector3Array()
		else:
			part.append(point)
	if not part.is_empty():
		parts.append(part)
	return parts


## Report 0032, D-0032-03: two footways of the map meet at one point (85.8,
## 100.7) in their middles, and each turns there. One comes from the north and
## turns back to the west-south-west (120 degrees), and one comes from the east
## and turns to the south (90 degrees). The walkers of the two ways came face
## to face at the point, each went across the lane of the other, and then the
## two went away from each other: some stood and turned back, and the others
## did not pass as PT-93 counts a meeting (run 7 of the 20 runs of PT-93).
## Where two lines meet at a point in their middles and one of them turns more
## than CORNER_TURN there, the parts of the two lines at the point make new
## pairs if their largest turn is less: there each line goes straight through
## the point, and the walkers of the two lines go across each other. The two
## new lines have the smaller of the two widths.
static func _straight_through(lines: Array[PackedVector3Array], widths: Array[float]) -> void:
	for _round in 4:
		var changed := false
		for i in lines.size():
			for j in range(i + 1, lines.size()):
				var pair := _through(lines[i], lines[j])
				if pair.is_empty():
					continue
				lines[i] = pair[0]
				lines[j] = pair[1]
				var width := minf(widths[i], widths[j])
				widths[i] = width
				widths[j] = width
				changed = true
		if not changed:
			return


## The new pair of the lines a and b at a point in the middles of the two (see
## _straight_through()), or [] when the pair does not change.
static func _through(a: PackedVector3Array, b: PackedVector3Array) -> Array:
	for i in range(1, a.size() - 1):
		var p := Vector2(a[i].x, a[i].z)
		for j in range(1, b.size() - 1):
			if p.distance_to(Vector2(b[j].x, b[j].z)) > 0.01:
				continue
			# The four parts at the point, as directions away from it.
			var a_in := _away(a, i, i - 1)
			var a_out := _away(a, i, i + 1)
			var b_in := _away(b, j, j - 1)
			var b_out := _away(b, j, j + 1)
			var now := maxf(_turn(a_in, a_out), _turn(b_in, b_out))
			if now <= CORNER_TURN:
				continue
			# a in, then b out; and b in, then a out.
			var cross := maxf(_turn(a_in, b_out), _turn(b_in, a_out))
			# a in, then b back to its start; and a back from its end, then b out.
			var back := maxf(_turn(a_in, b_in), _turn(a_out, b_out))
			if cross < now and cross <= back:
				var na := a.slice(0, i + 1)
				na.append_array(b.slice(j + 1))
				var nb := b.slice(0, j + 1)
				nb.append_array(a.slice(i + 1))
				return [na, nb]
			if back < now:
				var na := a.slice(0, i + 1)
				var nb := a.slice(i)
				nb.reverse()
				var b_start := b.slice(0, j)
				b_start.reverse()
				na.append_array(b_start)
				nb.append_array(b.slice(j + 1))
				return [na, nb]
	return []


## The direction from the point i of the line to its point k, on the ground.
static func _away(line: PackedVector3Array, i: int, k: int) -> Vector2:
	var d := Vector2(line[k].x - line[i].x, line[k].z - line[i].z)
	return d.normalized() if d.length_squared() > 0.0 else Vector2.ZERO


## The turn of a walker that comes to a point along the part "from" and goes
## away along the part "to" (directions away from the point; rad).
static func _turn(from: Vector2, to: Vector2) -> float:
	return acos(clampf(-from.dot(to), -1.0, 1.0))


static func _near_spot(q: Vector2, spots: Array[PackedVector2Array]) -> bool:
	for flat in spots:
		for k in flat.size() - 1:
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, flat[k], flat[k + 1])) < SPOT_NEAR_M:
				return true
	return false


## R8: the things of the showcase on the ways of the walkers: the benches, the
## plants and the flower beds of the park, and the lamps. The trunks of the street
## trees also (plan 0037, step 3): they are solid for me, and a walker went through one.
func _add_keep_outs(showcase: Showcase, trees: StreetTrees = null) -> void:
	if showcase == null:
		return
	var things: Array = []
	for plant: Dictionary in showcase.park_plants:
		things.append([_flat(plant.at), float(plant.radius)])
	for lamp: Dictionary in showcase.lamps:
		things.append([_flat(lamp.at), LAMP_RADIUS])
	for at: Vector3 in showcase.path_lamp_points:
		things.append([_flat(at), LAMP_RADIUS])
	for thing: Array in things:
		if _near_a_way(thing[0], float(thing[1])):
			add_keep_out(thing[0], thing[1])
	if trees != null:
		for trunk in trunks_on_ways(trees):
			add_keep_out(Vector2(trunk.x, trunk.z), trunk.w)


## The trunks near the bands of the ways of the walkers: (x, y, z, radius).
func trunks_on_ways(trees: StreetTrees) -> PackedVector4Array:
	var seen := {}
	for w: Dictionary in walkers:
		var walk: _Walk = w.walk
		for k in walk.flat.size() - 1:
			var half: float = walk.flat[k].distance_to(walk.flat[k + 1]) / 2.0
			for trunk in trees.trunks_near((walk.flat[k] + walk.flat[k + 1]) / 2.0, half + walk.room + BODY_RADIUS + 1.0 + KEEP_NEAR):
				seen[trunk] = true
	var out := PackedVector4Array()
	for trunk: Vector4 in seen:
		if _near_a_way(Vector2(trunk.x, trunk.z), trunk.w):
			out.append(trunk)
	return out


static func _flat(v: Variant) -> Vector2:
	if v is Vector3:
		return Vector2((v as Vector3).x, (v as Vector3).z)
	return v as Vector2


## True when the circle is near the band of the way of a walker.
func _near_a_way(center: Vector2, radius: float) -> bool:
	for w: Dictionary in walkers:
		var walk: _Walk = w.walk
		for k in walk.flat.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(center, walk.flat[k], walk.flat[k + 1])
			if q.distance_to(center) < walk.room + BODY_RADIUS + radius + KEEP_NEAR:
				return true
	return false


## The body of a walker: it moves with the model, and it stops the player.
func _walker_body(model: WorldModel) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "Body"
	body.sync_to_physics = false
	body.collision_layer = Layers.MOVING
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = BODY_HEIGHT
	shape.shape = capsule
	shape.position = Vector3(0, BODY_HEIGHT / 2.0, 0)
	body.add_child(shape)
	model.add_child(body)
	return body


## Report 0026, D-0026-37: two sitters nearer than this (m) are not the same person.
const SAME_NEAR_M := 4.0


## The sitters: on the borders of the raised lawns, with their backs to the lawn.
func _add_sitters(world: VungTau, showcase: Showcase, cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var seats: Array[Transform3D] = []
	var every := float(cfg.get("every_m", 1.8))
	var out_m := float(cfg.get("out_m", 0.3))
	for ring: PackedVector2Array in showcase.planter_rings:
		var clockwise := Showcase._area(ring) < 0.0
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var edge := (b - a)
			if edge.length() < every:
				continue
			var normal := Vector2(edge.y, -edge.x).normalized() if not clockwise else Vector2(-edge.y, edge.x).normalized()
			var n := int(edge.length() / every)
			for k in n:
				var p := a.lerp(b, (k + 0.5) / n) + normal * out_m
				var front := Vector3(normal.x, 0.0, normal.y)
				var at := Vector3(p.x, world.ground_height(p.x, p.y), p.y)
				seats.append(Transform3D(Basis.looking_at(-front, Vector3.UP), at))
	if seats.is_empty():
		return
	# The order of the seats is random, so the first people of the day are not all in one place.
	for i in range(seats.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t := seats[i]
		seats[i] = seats[j]
		seats[j] = t
	var body := StaticBody3D.new()
	body.name = "Sitters"
	body.collision_layer = Layers.SOLID
	body.collision_mask = 0
	add_child(body)
	var models := _with_files(cfg.get("models", []))
	if models.is_empty():
		return
	# Report 0026, D-0026-37: a sitter is not the same person as a sitter within
	# SAME_NEAR_M (two sat side by side with the same face and clothes). A seat
	# with no such person stays empty, and the next seat takes the sitter.
	var placed: Array[Array] = []  # [position, model id]
	var count := int(cfg.get("count", 0))
	for i in seats.size():
		if placed.size() >= count:
			break
		var near_ids := {}
		for other: Array in placed:
			var q: Vector3 = other[0]
			if Vector2(q.x - seats[i].origin.x, q.z - seats[i].origin.z).length() < SAME_NEAR_M:
				near_ids[other[1]] = true
		var model_id := ""
		for k in models.size():
			var candidate := str(models[(placed.size() + k) % models.size()])
			if not near_ids.has(candidate):
				model_id = candidate
				break
		if model_id == "":
			continue
		var model := WorldModel.make(model_id)
		if model == null:
			continue
		placed.append([seats[i].origin, model_id])
		model.transform = seats[i]
		add_child(model)
		model.custom_ranges = PEOPLE_RANGES
		model.apply_ranges()
		_far_no_shadow(model)
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = BODY_RADIUS
		capsule.height = BODY_HEIGHT * 0.75
		shape.shape = capsule
		shape.position = seats[i].origin + Vector3(0, BODY_HEIGHT * 0.375, 0)
		body.add_child(shape)
		sitters.append({"model": model, "shape": shape})
		await _pause()


## The models of the list whose files are in assets/world (a model whose order
## waits for the job "Models of World" is left out until then).
static func _with_files(models: Array) -> Array:
	return models.filter(func(id: Variant) -> bool: return Showcase._has_model(str(id)))
