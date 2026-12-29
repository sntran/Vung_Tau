extends RefCounted
# PT-107 parked_and_waiting (plan 0037, step 5, R17 to R19): the things that stand still at the curb.
# Run 1: I ride up Ba Cu past at least 20 parked vehicles, and past the row of xích lô at Bãi Sau.
# Run 2: I walk to a quán cóc on Ba Cu and to the xích lô of a corner. Nothing blocks me.
# Run 3: six places where xích lô wait, at 09:00 and at 15:00: they stand in the shade. The test takes the
# picture with the shade of the sun and without it, and looks at the ground beside each xích lô.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=09:30 --quality=low --traffic=some --shade=on --ride
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --shade=on
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --shade=on

const TownRide := preload("res://playtests/town_ride.gd")
const Rider := preload("res://scripts/playtest_rider.gd")
const RIDES := {
	"ba_cu": [["Ba Cu", 261, -662], ["Ba Cu", 1138, -1227]],
	"bai_sau": [["Thùy Vân", 1795, 905], ["Thùy Vân", 1935, 630]],
}
const KMH := 34.0
const PARKED := 20
## A vehicle is beside my way within this (m).
const BESIDE_M := 9.0
## The ground beside a xích lô is in the shade when it has at most this part of its light without the shade.
const SHADE_PART := 0.82
const PLACES := 6
## No vehicle drives nearer than this to the first xích lô (m) while I take the two pictures. I wait at most FREE_S for it (s).
const PAST_M := 9.0
const FREE_S := 20.0
## My way goes this far beside the middle of a trunk (m).
const BESIDE_TRUNK := 0.85
## I look this far ahead along that way (m): farther, I cut its corners and come to a trunk.
const AHEAD_M := 2.5
## The walker tries the lines at each LINE_M m, up to LINES of them on each side: the foot of an old rain tree is wide.
const LINE_M := 0.2
const LINES := 8
const STEP_M := 0.5


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null and w.standing != null and w.traffic != null, "the world has the things that stand still"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	match d.phase:
		1:
			var cars := await _ride(d, w, "ba_cu")
			d.expect(cars >= PARKED, "I ride past at least %d parked vehicles: %d" % [PARKED, cars])
			await _ride(d, w, "bai_sau")
		2:
			await _walk(d, w)
		3:
			await _shade(d, w)


## Rides a way to its end, and gives the number of parked vehicles beside it.
func _ride(d: PlaytestDriver, w: VungTau, id: String) -> int:
	var route := TownRide.route_of(w, RIDES[id], false)
	var end := PlaytestDriver.route_length(route) - 6.0
	w.town.prepare_at(route[0], TownField.range_end)
	var next := PlaytestDriver.route_point(route, 6.0)
	await d.start_at(route[0], rad_to_deg(atan2(-(next - route[0]).x, -(next - route[0]).z)))
	await d.wait_ground(120.0)
	await d.wait_seconds(1.0)
	var player: Player = d.main().player
	var bumps: Array[String] = []
	var passed := {}
	var most := [0]
	var rider: Object = Rider.new(w, player, route, KMH)
	var on_bump := func() -> void:
		bumps.append("(%.1f, %.1f): %s" % [player.ride_middle().x, player.ride_middle().z, player.hit_note])
		d.step("%s: what the rider did before: %s; near me: %s" % [id, " | ".join(rider.trace.slice(-8)), rider.near_me()])
	player.bumped.connect(on_bump)
	# Where the rider waits, and for how long (s of the game): [the place, the time, is it written].
	var waits: Array = [Vector3.INF, 0.0, false]
	var watch := func() -> void:
		var me := player.ride_middle()
		if me.distance_to(waits[0]) > 1.5:
			waits.assign([me, 0.0, false])
		waits[1] += w.get_process_delta_time()
		if waits[1] > 8.0 and not waits[2]:
			waits[2] = true
			print("parked_and_waiting: %s: the rider waits at (%.0f, %.0f), %.0f m of the way, %.1f m to the left; most %.1f m/s; %s; %s"
					% [id, me.x, me.z, PlaytestDriver.route_distance(route, me), rider.out, rider.speed(), rider.why, rider.near_me()])
		var still := w.traffic.still_vehicles()
		most[0] = maxi(most[0], still.size())
		for v: Dictionary in still:
			if Vector2(v.pos.x - me.x, v.pos.z - me.z).length() < BESIDE_M:
				passed[v.id] = TrafficView.VEHICLES[v.kind]
	d.set_time_scale(2.0)
	var middle := end * (0.35 if id == "ba_cu" else 0.5)
	var ok := await d.ride_along(route, middle, KMH, watch, false, 170.0, Callable(), "%s_parked" % id, false, rider.speed, rider.aside)
	ok = ok and await d.ride_along(route, end, KMH, watch, true, 170.0, Callable(), "", false, rider.speed, rider.aside)
	d.set_time_scale(1.0)
	player.bumped.disconnect(on_bump)
	d.expect(ok, "%s: I ride %.0f m, to the end" % [id, end])
	d.expect(bumps.is_empty(), "%s: nothing blocks me: %s" % [id, bumps])
	var waiting := passed.values().count("xich_lo")
	print("parked_and_waiting: %s: past %d parked vehicles and %d xích lô, at most %d near the eye" % [id, passed.size() - waiting, waiting, most[0]])
	if id == "bai_sau":
		d.expect(waiting >= 3, "I ride past the row of xích lô at Bãi Sau: %d" % waiting)
	return passed.size() - waiting


func _walk(d: PlaytestDriver, w: VungTau) -> void:
	# The quán cóc of Ba Cu that is the nearest to the start.
	var best := -1
	var me: Vector3 = d.state().player
	for i in w.standing.stalls.size():
		if w.standing.stalls[i][2] == "Ba Cu" and (best < 0 or me.distance_to(w.standing.stalls[i][0]) < me.distance_to(w.standing.stalls[best][0])):
			best = i
	if not d.expect(best >= 0, "a quán cóc is on Ba Cu"):
		return
	var place := w.quan_coc.place_of(best)
	var along := place.basis.x
	# I come along the sidewalk, on the way between the stall and the curb, and go past it.
	var from := place * Vector3(-16.0, 0.0, 2.45)
	var to := place * Vector3(9.0, 0.0, 2.45)
	w.town.prepare_at(from, TownField.range_end)
	await d.start_at(from, rad_to_deg(atan2(-along.x, -along.z)))
	await d.wait_ground(120.0)
	await d.wait_seconds(1.5)
	await d.screenshot("quan_coc_far")
	var way := _around(w, PackedVector3Array([d.state().player, place * Vector3(-3.0, 0.0, 2.45), to]))
	var ok := await d.stick_along(way, PlaytestDriver.route_length(way) - 12.0, Callable(), AHEAD_M)
	await d.look_at_point(place * Vector3(0.0, 0.8, 0.0), 3.0)
	await d.screenshot("quan_coc_near")
	ok = ok and await d.stick_along(way, PlaytestDriver.route_length(way), Callable(), AHEAD_M)
	d.expect(ok, "I walk past the quán cóc on the sidewalk: %s" % d.state().player)
	d.expect(d.player_overlaps().is_empty(), "I am in no thing: %s" % [d.player_overlaps()])
	# The xích lô of a corner: I walk around the first one.
	var row := -1
	for i in w.standing.rows.size():
		var r := w.standing.rows[i]
		if r.group >= 0 and r.part == "morning" and (row < 0 or r.at.distance_to(place.origin) < w.standing.rows[row].at.distance_to(place.origin)):
			row = i
	var one := w.standing.rows[row]
	var heading := Vector3(one.heading.x, 0.0, one.heading.y)
	var out := heading.cross(Vector3.UP)
	var stand := one.at + out * 2.4 - heading * 4.5
	w.town.prepare_at(stand, TownField.range_end)
	await d.start_at(stand, rad_to_deg(atan2(-heading.x, -heading.z)))
	await d.wait_ground(120.0)
	await d.wait_seconds(1.5)
	await d.look_at_point(one.at + Vector3.UP * 0.9, 3.0)
	await d.screenshot("xich_lo_waits")
	var there := w.traffic.still_vehicles().any(func(v: Dictionary) -> bool: return v.group == one.group and v.part == "morning")
	d.expect(there, "the xích lô wait at their corner at 09:00")
	var past := _around(w, PackedVector3Array([d.state().player, one.at + out * 2.4 + heading * 5.0]))
	d.expect(await d.stick_along(past, PlaytestDriver.route_length(past), Callable(), AHEAD_M), "I walk past the xích lô: %s" % d.state().player)
	await d.look_at_point(one.at + Vector3.UP * 0.9, 3.0)
	await d.screenshot("xich_lo_front")


## The way of a person around the trunks, the poles, and the vehicles that stand on it: at each STEP_M m the nearest place to
## the line where a person has room.
static func _around(w: VungTau, way: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array([way[0]])
	for i in range(1, way.size()):
		var a := way[i - 1]
		var line := Vector2(way[i].x - a.x, way[i].z - a.z)
		var along := line.normalized()
		var side := Vector2(-along.y, along.x)
		var trunks := PackedVector2Array()
		for tree: Array in w.trees.all_trees_near((a + way[i]) / 2.0, line.length() / 2.0 + 3.0):
			trunks.append(Vector2(tree[0].x, tree[0].z))
		# The shortest way: at each step, the least cost to be at each distance beside the line, and where it came from.
		var steps := int(line.length() / STEP_M)
		var cost := {0: 0.0}
		var from: Array[Dictionary] = []
		for k in range(1, steps):
			var next := {}
			var came := {}
			for beside in range(-LINES, LINES + 1):
				var q := Vector2(a.x, a.z) + along * (k * STEP_M) + side * (beside * LINE_M)
				# A place with no room costs much: it takes one only when there is no other way.
				var here := absf(beside) * 0.1 + (0.0 if _fits(w, Vector3(q.x, 0.0, q.y), trunks) else 1000.0)
				for turn: int in [0, -1, 1, -2, 2]:
					if cost.has(beside + turn) and cost[beside + turn] + here + absf(turn) < next.get(beside, INF):
						next[beside] = cost[beside + turn] + here + absf(turn)
						came[beside] = beside + turn
			cost = next
			from.append(came)
		var at := 0
		for beside: int in cost:
			if cost[beside] < cost.get(at, INF):
				at = beside
		var points := PackedVector3Array()
		for k in range(from.size(), 0, -1):
			var p := along * (k * STEP_M) + side * (at * LINE_M)
			points.append(a + Vector3(p.x, 0.0, p.y))
			at = from[k - 1][at]
		points.reverse()
		out.append_array(points)
		out.append(way[i])
	return out


## True when a person has room at a place: no house, no pole, no trunk, and no vehicle.
static func _fits(w: VungTau, at: Vector3, trunks: PackedVector2Array) -> bool:
	for trunk in trunks:
		if trunk.distance_to(Vector2(at.x, at.z)) < BESIDE_TRUNK:
			return false
	var body := CylinderShape3D.new()
	body.radius = Player.RADIUS + 0.05
	body.height = 1.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = Layers.SOLID | Layers.MOVING
	query.transform.origin = Vector3(at.x, w.ground_height(at.x, at.z) + 1.0, at.z)
	return w.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _shade(d: PlaytestDriver, w: VungTau) -> void:
	# Six groups, on different streets as far as possible.
	var groups := {}
	for i in w.standing.rows.size():
		var r := w.standing.rows[i]
		if r.group >= 0 and r.part != "day":
			if not groups.has(r.group):
				groups[r.group] = {}
			(groups[r.group].get_or_add(r.part, []) as Array).append(i)
	# (A group with no shade in a part of the day does not wait there then.)
	var ids := groups.keys().filter(func(g: int) -> bool: return groups[g].has("morning") and groups[g].has("afternoon"))
	for hour: int in [540, 900]:
		w.update_time(hour, GameState.day)
		var part := "morning" if hour < 600 else "afternoon"
		for k in PLACES:
			var some: Array = groups[ids[k * ids.size() / PLACES]][part]
			var one := w.standing.rows[some[0]]
			var heading := Vector3(one.heading.x, 0.0, one.heading.y)
			var side := -heading.cross(Vector3.UP)
			var eye := one.at + side * 5.0 - heading * 5.5 + Vector3.UP * 3.2
			w.prepare_at(eye, VungTau.ground_detail.mid)
			w.town.prepare_at(eye, TownField.range_end)
			await d.fly_to(eye, one.at + Vector3.UP * 0.5)
			await d.wait_ground(120.0)
			w.sun_shade.prepare_at(eye)
			await d.wait_seconds(1.2)
			# The traffic starts some frames after the place: the picture needs the xích lô.
			var there := func() -> bool:
				var count := 0
				for v: Dictionary in w.traffic.still_vehicles():
					count += int(v.group == ids[k * ids.size() / PLACES] and v.part == part)
				return count == some.size()
			await d.wait_until(there, 60.0, "the %d xích lô of place %d stand there at %d:00" % [some.size(), ids[k * ids.size() / PLACES], hour / 60])
			SunShade.mode = "on"
			await d.wait_frames(6)
			# Both pictures show the same moment, and no vehicle goes past: a scooter with two persons was in front of the ground in
			# one of the two pictures (2026-12-29).
			var free := func() -> bool:
				return not w.traffic.vehicles().any(func(v: Dictionary) -> bool:
					return (v.vel as Vector2).length() > 0.1 and Vector2(v.pos.x - one.at.x, v.pos.z - one.at.z).length() < PAST_M)
			var latest := Time.get_ticks_msec() + int(FREE_S * 1000.0)
			while not free.call() and Time.get_ticks_msec() < latest:
				await d.wait_frames(1)
			w.sun_shade.process_mode = Node.PROCESS_MODE_ALWAYS
			w.get_tree().paused = true
			await d.wait_frames(3)
			var name := "shade_%d_%02d00" % [k + 1, hour / 60]
			await d.screenshot(name)
			var with := d.viewport().get_texture().get_image()
			SunShade.mode = "off"
			await d.wait_frames(4)
			var without := d.viewport().get_texture().get_image()
			SunShade.mode = "on"
			w.get_tree().paused = false
			w.sun_shade.process_mode = Node.PROCESS_MODE_INHERIT
			var camera := d.viewport().get_camera_3d()
			var dark := 0
			var points := 0
			for i: int in some:
				var at := w.standing.rows[i].at
				for along: float in [-1.1, -0.4, 0.4, 1.1]:
					var p := at + side * 0.95 + heading * along
					p.y = w.ground_height(p.x, p.z) + 0.03
					var screen := camera.unproject_position(p) * Vector2(with.get_size()) / Vector2(d.viewport().get_visible_rect().size)
					if camera.is_position_behind(p) or not Rect2(Vector2.ZERO, with.get_size()).grow(-4.0).has_point(screen):
						continue
					points += 1
					dark += int(_light(with, screen) < SHADE_PART * _light(without, screen))
			print("parked_and_waiting: %s on place %d: %d of %d points beside the xích lô are in the shade" % [name, ids[k * ids.size() / PLACES], dark, points])
			d.expect(points >= 3 and dark * 2 >= points, "%s: the xích lô stand in the shade: %d of %d points" % [name, dark, points])
	d.fly_end()


static func _light(image: Image, at: Vector2) -> float:
	var sum := 0.0
	for x in range(-2, 3):
		for y in range(-2, 3):
			sum += image.get_pixel(int(at.x) + x, int(at.y) + y).get_luminance()
	return sum / 25.0
