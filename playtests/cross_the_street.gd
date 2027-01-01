extends RefCounted
# PT-109 cross_the_street. Plan 0038, R1 to R4: at 17:00 I cross a busy street on foot, with the joystick.
# Runs 1 to 3 (Ba Cu, Lê Hồng Phong, Thùy Vân): I stand at the curb. In run 1 I do not have the card, and a person
# near me crosses first. Then I cross at an even speed: nothing touches me, no horn sounds, the traffic goes on, and I get
# the card. Then I go back over the street with a stop in the middle and some steps back: nothing touches
# me, and a vehicle brakes. I do not get the card a second time.
# Runs 4 to 7 (Ba Cu, Lê Hồng Phong, and the two on another day): I look at the people who cross for 75 s each: together at
# least 10 cross (run 7 adds the counts), and nothing touches them. (Before, runs 4 and 5 looked for 150 s each: one run took
# more than 300 s in CI.)
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --street=ba_cu --fresh-save
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --street=le_hong_phong --fresh-save
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --street=thuy_van --fresh-save
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --street=ba_cu --look
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --street=le_hong_phong --look
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --street=ba_cu --look --day=2
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --shade=on --street=le_hong_phong --look --day=2

const Ride := preload("res://playtests/traffic_ride.gd")
const PLACES := {
	"ba_cu": ["Ba Cu", Vector2(60, -560)],
	"le_hong_phong": ["Lê Hồng Phong", Vector2(1480, -1030)],
	"thuy_van": ["Thùy Vân", Vector2(2380, -80)],
}
const LOOK_S := 75.0
const LOOK_RUNS := [4, 5, 6, 7]
const LEAST_CROSS := 10
const CARD := "crossing"
## A vehicle brakes for me: it loses more than this speed (m/s). I stand in the middle at most this long and wait for one (s).
const BRAKES := 1.5
const STAND_MOST_S := 15.0
## I walk around a vehicle that is slower than this (m/s), also around a xích lô that goes back.
const CREEPS := 1.5
## See _touch() (m).
const MY_STEP := 0.05

var _x := {}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	var place: Array = PLACES[GameState.arg_value("street")]
	w.town.prepare_at(Vector3(place[1].x, 0.0, place[1].y), TownField.range_end)
	_x = _place_at(w, place[1], place[0])
	if not d.expect(not _x.is_empty(), "a free way over %s" % place[0]):
		return
	var line: PackedVector2Array = _x.line
	await d.start_at(_ground(w, line[0]), rad_to_deg(atan2(-(line[-1] - line[0]).x, -(line[-1] - line[0]).y)))
	await d.wait_ground(120.0)
	await d.wait_seconds(8.0)
	if OS.get_cmdline_user_args().has("--look"):
		await _look_at_them(d, w)
	else:
		await _cross(d, w)


static func _ground(w: VungTau, p: Vector2) -> Vector3:
	return Vector3(p.x, w.ground_height(p.x, p.y), p.y)


## A place at the curb of a street where the way over it is free on the two sides: {"line", "roads"}.
static func _place_at(w: VungTau, at: Vector2, street: String) -> Dictionary:
	var routes: TrafficRoutes = w.traffic.routes
	var some: Array = []
	for sample: Array in routes.samples_in(at, 0.0, 120.0):
		if routes.name_of(sample[0]) == street:
			some.append([routes.point_at(sample[0], sample[1]), routes.tangent_at(sample[0], sample[1])])
	some.sort_custom(func(a: Array, b: Array) -> bool: return at.distance_squared_to(a[0]) < at.distance_squared_to(b[0]))
	var people: TownPeople = w.town.people
	for one: Array in some:
		var out := Vector2(-one[1].y, one[1].x)
		var p: Vector2 = one[0]
		while routes.on_road(p) and p.distance_to(one[0]) < 30.0:
			p += out * 0.25
		var over := people._over_from(p + out * 0.9, out)
		if not over.is_empty():
			return over
	return {}


## Runs 1 to 3.
func _cross(d: PlaytestDriver, w: VungTau) -> void:
	var line: PackedVector2Array = _x.line
	var there := _ground(w, line[-1])
	var player: Player = d.main().player
	var first: bool = d.state().cards.has(CARD)
	d.expect(not first, "I do not have the card")
	await d.look_at_point(there + Vector3.UP * 1.2)
	var busy := await d.wait_until_game(w.traffic.at_a_busy_curb, 40.0, "the street is busy")
	var led := busy and await d.wait_until_game(func() -> bool: return w.town.people.led, 70.0, "a person near me crosses first")
	d.expect(led, "a person near me crosses first")
	if not led:
		_people_near_me(d, w, player)
	await d.wait_seconds(2.0)
	for p in w.town.people.people:
		if p.get("leads", false):
			# At once: the person walks on while a drag turns the view (at 2 frames in a second, the drags took 60 s).
			d.turn_now((p.model as Node3D).global_position + Vector3.UP)
			break
	await d.screenshot("a_person_crosses_first")
	await d.wait_seconds(4.0)
	await d.screenshot("the_person_in_the_road")
	await d.look_at_point(there + Vector3.UP * 1.2)
	# I wait for a car or a truck, as the card says, and I go into a busy street, not into a gap (CI, 2026-12-29: on Thùy Vân no
	# vehicle came nearer than 27 m while I crossed, so there was nothing to look at).
	var roads: PackedByteArray = _x.roads
	var road := [line[roads.find(2)], line[roads.rfind(2)]]
	var steer := func() -> Vector2: return _steer(w, player, line[0], line[-1])
	await d.free_stick()
	await d.wait_until_game(func() -> bool:
			return w.traffic.at_a_busy_curb() and CrossingWay.may_start(road, Player.WALK_SPEED, w.traffic.wide_near(line[0], 60.0), w.traffic.near(line[0], 60.0)), 40.0,
			"the street is busy, and no truck comes")
	var ride: Object = Ride.new()
	var touch := {"least": INF, "where": [], "count": 0}
	var horns: Array[String] = []
	var speeds: Array[float] = []
	var passed := {}
	# Each vehicle near me: [its kind, the sum of its speeds, their count, its last place].
	var each := {}
	# The record of the frames before the first horn.
	var at_horn: Array[String] = []
	var trail: Array[String] = []
	# When a scooter that stands is in my way, I step to the side for a moment. That is not an even walk, and a horn is correct (R3).
	var not_even := [-INF]
	var on_horn := func(at: Vector3, who: String) -> void:
		if w.traffic.clock - float(not_even[0]) < Crossing.EVEN_S + 0.8:
			return
		if at_horn.is_empty():
			at_horn.assign(trail)
		horns.append("%s at (%.1f, %.1f), I am at (%.1f, %.1f) and go %.1f m/s, trusted %s" % [who, at.x, at.z, player.global_position.x,
				player.global_position.z, Vector2(player.velocity.x, player.velocity.z).length(), w.traffic.crosses_evenly()])
	var watch := func() -> void:
		var go := Vector2(player.velocity.x, player.velocity.z)
		if go.length() < 0.4 or go.normalized().dot((line[-1] - line[0]).normalized()) < 0.5:
			not_even[0] = w.traffic.clock
		_touch(ride, w, player, touch)
		_write_down(w, player, trail)
		var me := Vector2(player.global_position.x, player.global_position.z)
		for v: Dictionary in w.traffic.vehicles():
			var at := Vector2(v.pos.x, v.pos.z)
			if at.distance_squared_to(me) < 400.0:
				speeds.append((v.vel as Vector2).length())
				var of: Array = each.get_or_add(v.id, [TrafficView.VEHICLES[v.kind], 0.0, 0, Vector2.ZERO])
				of[1] += (v.vel as Vector2).length()
				of[2] += 1
				of[3] = at
				if at.distance_squared_to(me) < 64.0:
					passed[v.id] = true
	var tree := d.main().get_tree()
	w.traffic.honked.connect(on_horn.bind("a scooter"))
	w.traffic.car_honked.connect(on_horn.bind("a car"))
	tree.process_frame.connect(watch)
	var long := line[0].distance_to(line[-1])
	# One walk with no stop, until I am on the other sidewalk: the picture of the middle is from a game that stands still. With a
	# time only, I stood for a moment at the last meter of the road, and the card did not come (PT-109, 2026-12-26).
	var over := func() -> bool:
		var me := Vector2(player.global_position.x, player.global_position.z)
		return me.distance_to(line[0]) > long * 0.6 and w.traffic.routes.road_point(me).distance_to(me) > 0.3
	await d.hold_stick(Vector2(0, -1), long * 1.5 / Player.WALK_SPEED, over, "in_the_middle", long * 0.5 / Player.WALK_SPEED, steer)
	tree.process_frame.disconnect(watch)
	speeds.sort()
	var middle := speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
	d.step("I cross %.0f m: the least gap %.2f m, %d frames with a touch %s, %d horns, %d vehicles nearer than 8 m, the middle speed of the vehicles near me %.1f m/s" % [
			long, touch.least, touch.count, touch.where, horns.size(), passed.size(), middle])
	d.expect(touch.count == 0, "nothing touches me at an even speed")
	for text in at_horn if touch.count == 0 else trail:
		d.step(text)
	d.expect(horns.is_empty(), "no horn sounds for me: %s" % [horns])
	# By vehicle, not by picture: three scooters that crept behind a person were in each picture, and the six that went past at 3 to
	# 11 m/s were in few of them.
	var goes_on := each.values().filter(func(of: Array) -> bool: return of[1] / of[2] > CREEPS).size()
	if not d.expect(goes_on * 2 >= each.size() and goes_on > 0, "the traffic goes on: %d of the %d vehicles near me" % [goes_on, each.size()]):
		for id: int in each:
			var of: Array = each[id]
			d.step("%s %d: mean %.1f m/s in %d frames, last at (%.1f, %.1f)" % [of[0], id, of[1] / of[2], of[2], of[3].x, of[3].y])
	await d.stick_straight(there)
	await d.wait_seconds(1.0)
	if not d.expect(GameState.knows(CARD), "I get the card"):
		for text in trail:
			d.step(text)
	# With the phone down a card gives a sound and a red dot. So I open the Sổ tay, as a person does, and look at the card.
	await d.open_app("notebook")
	await d.show_in_phone("card." + CARD)
	await d.screenshot("the_card")
	await d.lower_phone()
	# Back over the street: I stop in the middle, and go some steps back.
	await d.wait_seconds(5.0)
	var gained := [0]
	var on_card := func(id: String) -> void: gained[0] += 1 if id == CARD else 0
	GameState.card_learned.connect(on_card)
	await d.look_at_point(_ground(w, line[0]) + Vector3.UP * 1.2)
	road = [road[1], road[0]]
	await d.free_stick()
	await d.wait_until_game(func() -> bool:
			return CrossingWay.may_start(road, Player.WALK_SPEED, w.traffic.wide_near(line[-1], 60.0), w.traffic.near(line[-1], 60.0)), 40.0,
			"no truck comes")
	touch = {"least": INF, "where": [], "count": 0}
	horns.clear()
	var slowest := [INF]
	var last := {}
	var hardest := [0.0]
	trail.clear()
	_was = Vector2.INF
	watch = func() -> void:
		_touch(ride, w, player, touch)
		_write_down(w, player, trail)
		var me := Vector2(player.global_position.x, player.global_position.z)
		for v: Dictionary in w.traffic.vehicles():
			var speed := (v.vel as Vector2).length()
			if Vector2(v.pos.x, v.pos.z).distance_squared_to(me) < 225.0 and last.has(v.id):
				hardest[0] = maxf(hardest[0], float(last[v.id]) - speed)
				slowest[0] = minf(slowest[0], speed)
			last[v.id] = maxf(speed, lerpf(float(last.get(v.id, speed)), speed, 0.05))
	tree.process_frame.connect(watch)
	await d.hold_stick(Vector2(0, -1), long * 0.4 / Player.WALK_SPEED)
	await d.wait_seconds(3.0)
	# I stand there until a vehicle has come. On Thùy Vân none came in 3 s in one run (PT-109, 2026-12-26).
	var from: float = w.traffic.clock
	while hardest[0] <= BRAKES and w.traffic.clock - from < STAND_MOST_S:
		await d.wait_frames(1)
	await d.screenshot("i_stop_in_the_middle")
	# I look before I go back: with a step back into the way of a scooter that was 1 m from me, it touched me (PT-109, 2026-12-26).
	await d.free_stick()
	await _look(d, w, player, line[-1])
	# I look to the other side, so my way back is behind me.
	await d.hold_stick(Vector2(0, 1), 1.0, Callable(), "", 0.0, func() -> Vector2: return -_steer(w, player, line[0], line[-1]))
	await d.wait_seconds(1.0)
	await d.free_stick()
	await _look(d, w, player, line[0])
	await d.hold_stick(Vector2(0, -1), long * 0.7 / Player.WALK_SPEED, Callable(), "", 0.0, func() -> Vector2: return _steer(w, player, line[-1], line[0]))
	tree.process_frame.disconnect(watch)
	d.step("I stop and go back in the middle: the least gap %.2f m, %d frames with a touch %s, %d horns, a vehicle brakes by %.1f m/s" % [
			touch.least, touch.count, touch.where, horns.size(), hardest[0]])
	d.expect(touch.count == 0, "nothing touches me when I stop")
	if touch.count > 0:
		for text in trail:
			d.step(text)
	d.expect(hardest[0] > BRAKES, "a vehicle brakes")
	await d.stick_straight(_ground(w, line[0]))
	d.expect(gained[0] == 0, "I do not get the card a second time")
	GameState.card_learned.disconnect(on_card)


## The stick on my way from one point to the other, with the view along it: a person goes around a vehicle or another person who stands
## in the way, and waits before it when there is no room (the rule of the people of the town).
func _steer(w: VungTau, player: Player, from: Vector2, to: Vector2) -> Vector2:
	var me := Vector2(player.global_position.x, player.global_position.z)
	var way := (to - from).normalized()
	var aside := (me - from).dot(Vector2(-way.y, way.x))
	var movers: Array = w.traffic.near(me, 12.0)
	for p in w.town.people.people:
		var at := Vector2((p.model as Node3D).global_position.x, (p.model as Node3D).global_position.z)
		if at.distance_squared_to(me) < 16.0:
			movers.append([at, Vector2.ZERO if p.stand or float(p.wait) > 0.0 else way, way, Vector3(0.5, 1.7, 0.5)])
	var goes := CrossingWay.around(me, way, aside, movers)
	if goes[1] or CrossingWay.steps_into(me, way, Player.WALK_SPEED * 0.3, movers.filter(func(v: Array) -> bool: return (v[1] as Vector2).length() < CREEPS)):
		return Vector2(signf(float(goes[0]) - aside), 0.0) if absf(float(goes[0]) - aside) > 0.1 else Vector2.ZERO
	return Vector2(clampf(float(goes[0]) - aside, -0.6, 0.6), -1.0).normalized()


## The record when nobody crosses before me.
func _people_near_me(d: PlaytestDriver, w: VungTau, player: Player) -> void:
	var me := Vector2(player.global_position.x, player.global_position.z)
	d.step("I at (%.1f, %.1f), at a busy curb %s, %d vehicles nearer than 35 m" % [me.x, me.y, w.traffic.at_a_busy_curb(), w.traffic.near(me, 35.0).size()])
	for p in w.town.people.people:
		var at := Vector2((p.model as Node3D).global_position.x, (p.model as Node3D).global_position.z)
		if at.distance_to(me) < 30.0:
			d.step("%s at (%.1f, %.1f), %.1f m from me: leads %s, on the road %s, stands %s, waits %.1f s, way to the other side %s" % [p.id, at.x, at.y,
					at.distance_to(me), p.get("leads", false), p.get("on_road", false), p.stand, float(p.get("wait", 0.0)), p.has("outs")])


## My place in the last picture.
var _was := Vector2.INF


## The record of a touch: my place and the vehicles nearer than 3 m, for each frame, until 3 frames after the first touch.
func _write_down(w: VungTau, player: Player, trail: Array[String]) -> void:
	var first := trail.find_custom(func(text: String) -> bool: return text.contains("gap -"))
	if first >= 0 and trail.size() - first > 3:
		return
	# The vehicles are at their places of the last picture (traffic_ride.gd, _least_gap()).
	var me := _was
	_was = Vector2(player.global_position.x, player.global_position.z)
	if me == Vector2.INF:
		return
	var near := PackedStringArray()
	for v: Dictionary in w.traffic.vehicles():
		var at := Vector2(v.pos.x, v.pos.z)
		if at.distance_squared_to(me) < 9.0:
			near.append("%s %d gap %.2f at (%.2f, %.2f) heading (%.2f, %.2f) %.1f m/s" % [TrafficView.VEHICLES[v.kind], v.id,
					WideVehicle.box_gap(at, v.heading, Vector2(v.size.x, v.size.z), me, v.heading, Vector2.ONE * Player.RADIUS * 2.0), at.x, at.y,
					v.heading.x, v.heading.y, (v.vel as Vector2).length()] + _why(w, v.id))
	for p in w.town.people.people:
		var at := Vector2((p.model as Node3D).global_position.x, (p.model as Node3D).global_position.z)
		if at.distance_squared_to(me) < 2.0:
			near.append("a person at (%.2f, %.2f)" % [at.x, at.y])
	trail.append("clock %.2f: I at (%.2f, %.2f) go (%.1f, %.1f) m/s, %s; %s" % [w.traffic.clock, me.x, me.y, player.velocity.x, player.velocity.z,
			w.traffic.my_crossing(), "; ".join(near)])
	if trail.size() > 16:
		trail.pop_front()


static func _why(w: VungTau, id: int) -> String:
	var wide := w.traffic.wide_of(id)
	return ", stands %.1f s, waits for %d: %s | %s" % [wide.stands, wide.blocker, wide.last_why, wide.pass_why] if wide != null else ""


## The boxes of the vehicles near me in the last frame: [the place, the heading].
var _boxes := {}

## The touch of a frame. A frame at 3 pictures in a second is a step of 0.47 m. When I walk, and at my new place I would be in the
## place where the vehicle was in the last frame, I walked into it, and it did not come to me. Then less than MY_STEP is no touch.
func _touch(ride: Object, w: VungTau, player: Player, touch: Dictionary) -> void:
	var gap: Dictionary = ride._least_gap(w, player)
	var place: Vector3 = gap.get("me", player.global_position)
	var me := Vector2(place.x, place.z)
	var mine := false
	if not gap.is_empty() and float(gap.gap) < 0.0 and float(gap.gap) > -MY_STEP and player.velocity.length() > 0.1 and _boxes.has(gap.id):
		var was: Array = _boxes[gap.id]
		mine = WideVehicle.box_gap(was[0], was[1], was[2], me, was[1], Vector2.ONE * Player.RADIUS * 2.0) < 0.0
	if not mine:
		ride._touch(w, player, touch)
	_boxes.clear()
	for v: Dictionary in w.traffic.vehicles():
		if Vector2(v.pos.x, v.pos.z).distance_squared_to(me) < 64.0:
			_boxes[v.id] = [Vector2(v.pos.x, v.pos.z), v.heading, Vector2(v.size.x, v.size.z)]


## I stand until a person could start to go to this end of the street, at most STAND_MOST_S.
func _look(d: PlaytestDriver, w: VungTau, player: Player, to: Vector2) -> void:
	var from: float = w.traffic.clock
	while w.traffic.clock - from < STAND_MOST_S:
		var me := Vector2(player.global_position.x, player.global_position.z)
		if CrossingWay.may_start([me, me.move_toward(to, 2.0)], Player.WALK_SPEED, w.traffic.wide_near(me, 60.0), w.traffic.near(me, 60.0)):
			return
		await d.wait_frames(1)


## Runs 4 to 7.
func _look_at_them(d: PlaytestDriver, w: VungTau) -> void:
	var line: PackedVector2Array = _x.line
	var way := (line[-1] - line[0]).normalized()
	var people: TownPeople = w.town.people
	await d.look_at_point(_ground(w, line[0] + way * 14.0 + way.orthogonal() * 22.0) + Vector3.UP * 1.0)
	var least := {"gap": INF, "where": ""}
	var touches := [0]
	var hands := {}
	var watch := func() -> void:
		for p in people.people:
			if not bool(p.get("on_road", false)):
				continue
			var place: Vector3 = (p.model as Node3D).position
			if int(p.get("hand_now", 0)) != 0:
				hands[p.number] = true
			for v: Dictionary in w.traffic.vehicles():
				if (v.pos as Vector3).distance_squared_to(place) > 49.0:
					continue
				var gap := WideVehicle.box_gap(Vector2(v.pos.x, v.pos.z), v.heading, Vector2(v.size.x, v.size.z), Vector2(place.x, place.z), v.heading,
						Vector2.ONE * 0.44)
				if gap < float(least.gap):
					least.gap = gap
					least.where = "vehicle %d (%s) at %s, person %d at %s" % [v.id, TrafficView.VEHICLES[v.kind], v.pos, p.number, place]
				touches[0] += 1 if gap < 0.0 else 0
	var tree := d.main().get_tree()
	tree.process_frame.connect(watch)
	var from := people.crossed
	# The time of the game: the pictures and the turns of my view are a part of it.
	var begin := w.traffic.clock
	var next_shot := 0.0
	var shots := 0
	while w.traffic.clock - begin < LOOK_S:
		await d.wait_seconds(1.0)
		if shots >= 4 or w.traffic.clock - begin < next_shot:
			continue
		var me := Vector2(d.state().player.x, d.state().player.z)
		for one: Array in people.on_road(me, 30.0):
			if me.distance_to(one[0]) < 5.0:
				continue
			d.turn_now(_ground(w, one[0]) + Vector3.UP * 0.9)
			shots += 1
			await d.screenshot("people_cross_%d" % shots)
			next_shot = w.traffic.clock - begin + 10.0
			break
	tree.process_frame.disconnect(watch)
	var count := people.crossed - from
	d.step("%d people crossed in %.0f s, %d of them held a hand low; the least gap to a vehicle %.2f m (%s), %d frames with a touch" % [
			count, LOOK_S, hands.size(), least.gap, least.where, touches[0]])
	d.expect(count >= 1, "people cross")
	_add_up(d, count)
	d.expect(touches[0] == 0, "nothing touches them")


## The four looks together are 5 minutes, as in the plan. Each run writes its count, and the last one adds them up.
func _add_up(d: PlaytestDriver, count: int) -> void:
	var file := FileAccess.open(d.out_dir.path_join("crossed_%d.json" % d.phase), FileAccess.WRITE)
	file.store_string(JSON.stringify(count))
	file.close()
	if d.phase != LOOK_RUNS[-1]:
		return
	var all := 0
	for run_no: int in LOOK_RUNS:
		var path := d.out_dir.path_join("crossed_%d.json" % run_no)
		if not FileAccess.file_exists(path):
			d.step("run %d did not write its count: only one run was started" % run_no)
			return
		all += int(FileAccess.get_file_as_string(path))
	d.expect(all >= LEAST_CROSS, "%d people cross in 5 minutes, at least %d" % [all, LEAST_CROSS])
