extends RefCounted
# walk_feet. PT-96 (plan 0033, D2 and R2): the feet of a walker stay on the
# ground. Three walkers of the showcase, one in each run: a man, a woman of 62,
# and a child of 8 (the age of the order of the model). Each walks at three
# speeds of its boid: under the speed of its stroll, at the speed of its walk,
# and over it (from the speeds of the clips in ID.parts.json). In each step,
# the ball of a foot that is on the ground moves at most SLIDE_M along the
# ground. The ball is on the ground in the contact of the clip (`contacts`),
# when it is at most BALL_UP_M over its lowest height in the clip. In a
# contact the foot turns round its heel with the toes up, then it is flat,
# then it turns round its ball, then round the tip of its toes (World,
# World.People.Gait): in the first turn and in the last turn the ball is in
# the air. With the ball in the air also, a ball moved 3.3 cm to 3.7 cm in a
# step at the speed of the clip with no error of the game (a probe of the
# clips of walker_1, walker_4, and walker_5, World e22e001); on the ground it
# moved 1.3 cm to 1.8 cm. A step that has a change of the clip (a blend), or
# a turn of more than TURN_DEG, does not count; the run writes the count of
# these steps. I look from the side at 3 m, and when the ball of the left
# foot comes on the ground at the speed of the walk, the time stops for the
# screenshot.
# sizes: 1280x720
# phase: --world=vung_tau --start-time=12:00
# phase: --world=vung_tau --start-time=12:00
# phase: --world=vung_tau --start-time=12:00

## The walker of each run: its name, and the gender (1 a man, 0 a woman) and
## the ages of its order.
const WALKERS := [
	{"name": "a man", "gender": 1.0, "ages": [18.0, 59.0]},
	{"name": "a woman of 62", "gender": 0.0, "ages": [62.0, 62.0]},
	{"name": "a child of 8", "gender": -1.0, "ages": [8.0, 8.0]},
]
## D2: the most slide of a foot on the ground in a step (m).
const SLIDE_M := 0.03
## The ball of a foot is on the ground when it is at most this over its
## lowest height in the clip (m), in the axes of the model.
const BALL_UP_M := 0.01
## The time at each speed before the measure, and of the measure (s).
const SETTLE_S := 2.0
const MEASURE_S := 8.0
## A step in which the walker turns more than this (degrees) does not count.
const TURN_DEG := 15.0
## The view: from the side at SIDE_M, the eye at EYE_M over the ground, to a
## point LOOK_M over the feet.
const SIDE_M := 3.0
const EYE_M := 1.0
const LOOK_M := 0.8
## The steps that count at each speed: at least this many.
const LEAST_STEPS := 4


func run(d: PlaytestDriver) -> void:
	d.hold_clock()
	var w := d.world()
	if not d.expect(w != null and w.showcase != null, "the Vũng Tàu world has the showcase"):
		return
	if not await d.wait_showcase():
		return
	var people: ShowcasePeople = w.showcase.people
	var want: Dictionary = WALKERS[d.phase - 1]
	var entry := _find(people, want)
	if not d.expect(not entry.is_empty(), "the showcase has %s that walks" % want.name):
		return
	var model: WorldModel = entry.model
	var clips := model.clips()
	var speeds := WalkerGait.speeds_of(clips)
	var contacts := _contacts(clips)
	d.step("run %d: %s (%s, age %.0f); the clips %s; the contacts %s" % [
			d.phase, want.name, model.id, float(_options(model).get("age", -1.0)), speeds, contacts])
	if not d.expect(speeds.has(WalkerGait.WALK) and contacts.has(WalkerGait.WALK),
			"the clip walk of %s has its speed and its contacts" % model.id):
		return
	var skeleton := _in_mid(model, "Skeleton3D") as Skeleton3D
	var animation := _in_mid(model, "AnimationPlayer") as AnimationPlayer
	if not d.expect(animation != null, "%s has its animation player at the mid level" % model.id):
		return
	if not d.expect(skeleton != null and skeleton.find_bone("ball_l") >= 0 and skeleton.find_bone("ball_r") >= 0,
			"%s has a skeleton with the balls of the feet" % model.id):
		return
	var player: Player = d.main().player
	player.set_physics_process(false)
	var stats := {"entry": entry, "model": model, "skeleton": skeleton, "contacts": contacts, "speeds": speeds,
			"animation": animation,
			"feet": {}, "steps": [], "shot": "", "stopped": false, "time": 0.0, "clip": "", "changed_at": -INF,
			"floor": {}}
	var tree := d.main().get_tree()
	var check := func() -> void:
		_frame(w, player, stats)
	tree.process_frame.connect(check)
	var walk_speed := float(speeds[WalkerGait.WALK])
	var stroll_speed := float(speeds.get(WalkerGait.STROLL, 0.8 * walk_speed))
	var targets := [0.95 * stroll_speed, walk_speed, 1.2 * walk_speed]
	for k in targets.size():
		var v: float = targets[k]
		people.set_walk_speed(entry, v)
		await _wait_game(d, SETTLE_S, stats)
		stats.steps = []
		if k == 1:
			stats.shot = "walker_%d_%s" % [d.phase, model.id]
		var left := MEASURE_S
		while left > 0.0:
			left -= await _wait_game(d, left, stats)
			if stats.stopped:
				await d.screenshot(str(stats.shot))
				stats.shot = ""
				stats.stopped = false
				d.set_time_scale(1.0)
		_report(d, stats, v)
	tree.process_frame.disconnect(check)
	d.set_time_scale(1.0)
	d.fly_end()


## The walker of the run: the first walker of the showcase in the simulation
## whose order has the gender and the age (gender -1: any).
func _find(people: ShowcasePeople, want: Dictionary) -> Dictionary:
	var best := {}
	for entry: Dictionary in people.walkers:
		var model: WorldModel = entry.model
		var o := _options(model)
		if o.is_empty():
			continue
		var age := float(o.get("age", -1.0))
		var gender := float(o.get("gender", -1.0))
		if age < float(want.ages[0]) or age > float(want.ages[1]):
			continue
		if float(want.gender) >= 0.0 and absf(gender - float(want.gender)) > 0.01:
			continue
		if bool(entry.in_sim):
			return entry
		if best.is_empty():
			best = entry
	return best


func _options(model: WorldModel) -> Dictionary:
	var order: Variant = model.receipt().get("order", {})
	return order.get("options", {}) if order is Dictionary else {}


## The contacts of the clips that walk: {clip: {"l": [heel, toe_off], "r": [...]}} (s).
static func _contacts(clips: Array) -> Dictionary:
	var out := {}
	for c: Variant in clips:
		if not c is Dictionary or not (c as Dictionary).has("contacts"):
			continue
		var feet := {}
		for side: String in ["l", "r"]:
			var f: Variant = c.contacts.get(side)
			if f is Dictionary:
				feet[side] = [float(f.heel), float(f.toe_off)]
		out[str(c.name)] = feet
	return out


## The first node of a class at the mid level of the model (I look from 3 m).
static func _in_mid(model: WorldModel, class_name_of: String) -> Node:
	var node := model.level("mid")
	if node == null:
		return null
	var found := node.find_children("*", class_name_of, true, false)
	return null if found.is_empty() else found[0]


## Waits for "seconds" of game time (the time of the frames), or until the
## time stops for a screenshot. Gives the game time of the wait.
func _wait_game(d: PlaytestDriver, seconds: float, stats: Dictionary) -> float:
	var game := 0.0
	var end := Time.get_ticks_msec() + 60000
	while game < seconds and Time.get_ticks_msec() < end and not stats.stopped:
		await d.wait_frames(1)
		game += d.main().get_process_delta_time()
	return game


## Each frame: the view from the side of the walker, and the place of the ball
## of each foot in a contact.
func _frame(w: VungTau, player: Player, stats: Dictionary) -> void:
	if stats.stopped:
		return
	var model: WorldModel = stats.model
	var skeleton: Skeleton3D = stats.skeleton
	var feet_at := model.global_position
	var front := -model.global_transform.basis.z
	front.y = 0.0
	front = front.normalized() if front.length() > 0.01 else Vector3.FORWARD
	var side := front.cross(Vector3.UP).normalized()
	var eye := feet_at + side * SIDE_M
	eye.y = w.ground_height(eye.x, eye.z) + EYE_M
	var look := feet_at + Vector3(0, LOOK_M, 0)
	var to := look - eye
	player.place(eye - Vector3(0, Player.EYE_HEIGHT, 0), rad_to_deg(atan2(-to.x, -to.z)),
			rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())))
	var player_node: AnimationPlayer = stats.animation
	if not player_node.active or not player_node.is_playing():
		stats.feet = {}
		return
	var dt := w.get_process_delta_time()
	stats.time += dt
	var clip := player_node.current_animation
	if clip != str(stats.clip):
		stats.clip = clip
		stats.changed_at = float(stats.time)
	var time := player_node.current_animation_position
	# A step that starts within a blend of a change of the clip.
	var blending := float(stats.time) - float(stats.changed_at) < WalkerGait.BLEND_S + 0.05
	var yaw := atan2(front.x, front.z)
	var feet: Dictionary = stats.feet
	var contacts: Dictionary = stats.contacts
	var floors: Dictionary = stats.floor
	for side_name: String in ["l", "r"]:
		var on := false
		var ball := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("ball_" + side_name)).origin
		# The height of the ball in the axes of the model, and its lowest height in the clip.
		var height := (model.global_transform.affine_inverse() * ball).y
		if not blending:
			floors[clip] = minf(float(floors.get(clip, INF)), height)
		if contacts.has(clip):
			var c: Array = contacts[clip][side_name]
			on = _in_contact(time, float(c[0]), float(c[1]), player_node.current_animation_length) \
					and height <= float(floors.get(clip, INF)) + BALL_UP_M
		var flat := Vector2(ball.x, ball.z)
		var foot: Variant = feet.get(side_name)
		if on and foot == null:
			feet[side_name] = {"from": flat, "most": 0.0, "clip": clip, "blend": blending, "yaw": yaw, "turn": 0.0,
					"speed_sum": 0.0, "frames": 0, "pos": Vector2(feet_at.x, feet_at.z), "log": [], "time": time}
			if side_name == "l" and str(stats.shot) != "":
				stats.stopped = true
				# The time stops at the end of this frame, after all the
				# _process() of the frame. The time limit of a play test
				# counts the time of a frame divided by Engine.time_scale; with
				# the scale 0 in process_frame, it divided the frame of the
				# scale 1 by 0.001: one frame of 0.1 s counted 100 s, and runs
				# went over 180 s of game time in CI.
				RenderingServer.frame_pre_draw.connect(_stop_time, CONNECT_ONE_SHOT)
		elif on:
			var f: Dictionary = foot
			f.most = maxf(float(f.most), flat.distance_to(f.from))
			f.blend = bool(f.blend) or blending or clip != str(f.clip)
			f.turn = maxf(float(f.turn), absf(rad_to_deg(angle_difference(float(f.yaw), yaw))))
			if dt > 0.0:
				f.speed_sum += Vector2(feet_at.x, feet_at.z).distance_to(f.pos) / dt
				f.frames += 1
			# For the record of the worst step: the time of the frame (ms), how far the walker went and how far its clip took it
			# (cm), and how far the ball is from its place (cm).
			f.log.append([roundi(dt * 1000.0), snappedf(Vector2(feet_at.x, feet_at.z).distance_to(f.pos) * 100.0, 0.1),
					snappedf(fposmod(time - float(f.time), player_node.current_animation_length) * float(stats.speeds.get(clip, 0.0)) * 100.0, 0.1),
					snappedf(flat.distance_to(f.from) * 100.0, 0.1)])
			f.time = time
			f.pos = Vector2(feet_at.x, feet_at.z)
		elif foot != null:
			var f: Dictionary = foot
			(stats.steps as Array).append({"side": side_name, "clip": f.clip, "slide": f.most, "log": f.log, "blend": f.blend,
					"turn": f.turn, "speed": float(f.speed_sum) / maxf(float(f.frames), 1.0)})
			feet.erase(side_name)


## Stops the time (connected to RenderingServer.frame_pre_draw: the end of a
## frame).
static func _stop_time() -> void:
	Engine.time_scale = 0.0


## The time is in the contact from "heel" to "toe_off" (the contact can go
## over the end of the loop).
static func _in_contact(time: float, heel: float, toe_off: float, length: float) -> bool:
	if length <= 0.0:
		return false
	var t := fposmod(time, length)
	if heel <= toe_off:
		return t >= heel and t <= toe_off
	return t >= heel or t <= toe_off


func _report(d: PlaytestDriver, stats: Dictionary, target: float) -> void:
	var counted := 0
	var skipped := 0
	var most := 0.0
	var worst := {}
	var speed_sum := 0.0
	var clips := {}
	for s: Dictionary in stats.steps:
		if bool(s.blend) or float(s.turn) > TURN_DEG:
			skipped += 1
			continue
		counted += 1
		speed_sum += float(s.speed)
		clips[s.clip] = int(clips.get(s.clip, 0)) + 1
		if float(s.slide) > most:
			most = float(s.slide)
			worst = s
	d.step("at %.2f m/s: %d steps count (%d with a blend or a turn do not), clips %s, mean speed %.2f m/s, most slide %.3f m %s" % [
			target, counted, skipped, clips, speed_sum / maxf(counted, 1.0), most, worst])
	d.expect(counted >= LEAST_STEPS, "at %.2f m/s at least %d steps count: %d" % [target, LEAST_STEPS, counted])
	d.expect(most <= SLIDE_M, "at %.2f m/s a foot on the ground moves at most %.2f m in a step: %.3f m" % [target, SLIDE_M, most])
