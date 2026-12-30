extends RefCounted
# traffic_flow. PT-90 (plan 0032, R7): I stand on the sidewalk of Ba Cu for
# WATCH_S seconds, at 17:00 (run 1) and at 03:00 (run 2), with the houses of
# the data (--look=data). The run counts over the time, each SAMPLE_S
# seconds: the vehicles that pass me, the positions on the right half of the
# road, the pairs of vehicles nearer than 0.5 m, the positions on a sidewalk
# (off each road), in a house (a lot of the data), or in a parked row, the
# riders of the vehicles in the view, and the speed of each vehicle when it
# passes me. Report 0035, D-0035-05: no vehicle and no rider is in a box of the
# town that shows (in_town_box()). Run 1: at least BUSY_LEAST vehicles pass; run 2: at most
# NIGHT_MOST. The screenshots: along the street, the junction of Lê Lợi and
# Ba Cu, and a vehicle at 5 m. While I count, I look along the street (the
# view "along"), and runs 1 and 2 count the vehicles in the view (report
# 0032, D-0032-04 and D-0032-09): no vehicle comes or goes where I can see
# it. At 17:00 the run writes the vehicles in the view on average against
# VIEW_LEAST, and does not fail on it: the vehicles of the hour are the
# numbers of Q1 of plan 0032, which wait for my answer. Run 3 (17:00): the
# junction and the switch of R11. They were in run 1, and in CI run 1 took about 290 s of the 300 s of a
# run (CI run 48931179806, attempt 2: more than 300 s).
# sizes: 1280x720
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=low --look=data
# phase: --world=vung_tau --start=le_loi --start-time=03:00 --quality=low --look=data
# phase: --world=vung_tau --start=le_loi --start-time=17:00 --quality=low --look=data

## A point near Ba Cu (as old_center_streets), and the distance from it along the street.
const SPOT := Vector2(280, -672)
const ALONG := 40.0
## The junction of Lê Lợi and Ba Cu: the start of Ba Cu from this point.
const JUNCTION := Vector2(23, -503)
## R11: the time after each tap of the switch (s).
const SWITCH_S := 5.0
const WATCH_S := 60.0
## A slow computer makes less than 1 s of the game in 1 s. The watch ends then after this time of the computer (s).
const WATCH_MOST_S := 90.0
const SAMPLE_S := 0.25
const BUSY_LEAST := 20
const NIGHT_MOST := 3
const RIGHT_PART := 0.9
const NEAR_M := 0.5
const NEAR_S := 1.0
const SPEED_KMH := Vector2(10.0, 45.0)
## Plan 0037, R12: a xích lô with goods goes 6 km/h, and at most this part of the scooters wait behind a slow vehicle when they
## go past me.
const SLOW_KMH := 6.0
const WAITS_PART := 0.2
## Plan 0038, R1 to R3: people cross the street, and the vehicles stop for them when they cannot go behind. One that goes past me
## slower than SLOW_KMH has a person on the road this near in front of it (m), or a vehicle that waits too.
const PERSON_AHEAD_M := 7.0
const WAITS_BEHIND_M := 5.0
## Such a vehicle gets its speed again in this time (s).
const GOES_AGAIN_S := 4.0
## In a group that waited, the last ones need more time, up to this (s): until one was faster than GROUP_KMH, it still counts as one that
## waited. CI run 52725299233 (2026-12-30): two scooters went past me at 5 and 9 km/h, and the person who had crossed was 8.7 m away.
const GROUP_GOES_S := 10.0
const GROUP_KMH := 15.0
## One that brakes for a moment is not slow: the way of a vehicle in the last seconds of the game counts too (s). 2026-12-30: in 8 of 210
## runs, one vehicle was slower than SLOW_KMH at my place. In the two that I have a trace of, a scooter swung to the curb behind a
## parked car while another one passed it, braked from 14 to 2 km/h before me for one second, and went on.
const SLOW_FOR_S := 4.0
## I stand on the sidewalk this far from the edge of the road (m).
const CURB_M := 0.8
## No trunk of a tree is nearer than this to my place (m).
const FREE_OF_TREES := 3.0
const AHEAD_LEAST := 3
## Report 0032, D-0032-04: at 17:00, at least this many vehicles are in the
## view "along" on average over WATCH_S, with the cap of the preset as it is.
## D-0032-09: the run writes this count and does not fail on it until I
## answer Q1 of plan 0032 (the vehicles of the hour).
const VIEW_LEAST := 8.0
## A lot of the data on the line from my eye to a vehicle hides it: the
## line is looked at each VIEW_STEP_M (a lot is at least 3.6 m wide).
const VIEW_STEP_M := 1.0
## The parts of a vehicle that the view looks at: the middle, and the front
## and the back (m from the middle, along its heading), at this height (m).
const VIEW_REACH_M := 0.9
const VIEW_HEIGHT_M := 0.9
## A trunk of a tree hides a part of a vehicle when the line from my eye to
## the part goes nearer than this to the middle of the trunk (m): the half of
## the width of a trunk of a tree of the street at the ground, 0.5 m in the
## picture "along", and a margin.
const VIEW_TRUNK_M := 0.3
## The angles around my eye for the trunks (D-0032-04): this many in a turn.
const VIEW_BINS := 3600
## A trunk nearer than this to the line from my eye to a vehicle hides it (m).
const TRUNK_M := 0.8
## A vehicle nearer than this to a parked scooter is in the row (m).
const PARKED_M := 0.7

## D-0035-05: the boxes of the town within this distance of me are in the test
## (m): the vehicles are within Traffic.LEAVE of my eye, and I ride up to 380 m.
const TOWN_RADIUS := 700.0
## The lines of sight of _watch() are slow: one look at all the vehicles in this
## time (ms of the clock).
const LOOK_MS := 1000
## The size of a cell of the lookup of the roads (m; _roads_near()).
const ROAD_CELL := 8.0
## The size of a cell of the lookup of those boxes (m).
const TOWN_CELL := 20.0
## A vehicle and its rider, from the ground to this height (m).
const RIDER_TOP := 1.7

## The time scale for the picture of a vehicle at 5 m, and the most that a
## vehicle near 5 m of my eye moves in a frame (m) (_vehicle_at_5_m()): the
## margin of the check (3.5 m to 6.5 m) around the band where the step finds
## the vehicle (4 m to 6 m).
const SLOW := 0.001
## The frames after the time holds before the step looks again for the
## vehicle at 5 m (_vehicle_at_5_m()): the step of the traffic in the thread
## lands in the next frame.
const HOLD_FRAMES := 2
const STEP_M := 0.5

static var _road_cells := {}


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	if not d.expect(w.traffic != null, "the world has the traffic (--look=data, data/geo/build/routes.json)"):
		return
	var night := GameState.minutes < 6 * 60
	var route := d.road_route("Ba Cu", Vector3(SPOT.x, 0.0, SPOT.y), 200.0)
	if not d.expect(PlaytestDriver._length(route) > ALONG + 20.0, "Ba Cu has a road near the spot"):
		return
	var from := PlaytestDriver.route_distance(route, Vector3(SPOT.x, 0.0, SPOT.y)) + ALONG
	var at := PlaytestDriver.route_point(route, from)
	var along := PlaytestDriver.route_point(route, from + 10.0) - at
	along.y = 0.0
	along = along.normalized()
	var right := Vector3(-along.z, 0.0, along.x)
	var width := GeoData.asphalt_of(w.road_at(at), 20.0)
	# D-0035-05: on the 12 m of Ba Cu, the street trees are in the line of my
	# place, 1.2 m from the curb. With a trunk 0.6 m from my eye, I saw no vehicle
	# at 5 m: my place is between two trees.
	var foot := at + right * (width / 2.0 + CURB_M)
	await d.start_at(foot, rad_to_deg(atan2(-along.x, -along.z)))
	while from < PlaytestDriver._length(route) - 20.0 and not w.trees.all_trees_near(foot, FREE_OF_TREES).is_empty():
		from += 1.0
		at = PlaytestDriver.route_point(route, from)
		foot = at + right * (width / 2.0 + CURB_M)
	await d.start_at(foot, rad_to_deg(atan2(-along.x, -along.z)))
	w.data_lots.build_all()
	if not await d.wait_until(func() -> bool: return w.traffic.view.built, 30.0, "the models of the traffic"):
		return
	await d.wait_seconds(3.0)
	d.step("the traffic at %s: %d vehicles (the target %.1f, the most %d); I count at (%.0f, %.0f), the road %.0f m wide" % [
			GameClock.format_time(GameState.minutes), w.traffic.vehicles().size(), w.traffic.target(foot), w.traffic.most(),
			at.x, at.z, width])
	if d.phase == 3:
		await _junction(d, w)
		await _switch(d, w)
		return
	await d.look_at_point(_along_point(at, along), 3.0, 20.0)
	var counts := await _watch(d, w, at, along, right, width)
	_check(d, counts, night)
	await _along(d, w, at, along, right, width, night)
	await _vehicle_at_5_m(d, w, night)
	if night:
		await _junction(d, w)


## The point at which I look in the view "along".
static func _along_point(at: Vector3, along: Vector3) -> Vector3:
	return at + along * 50.0 + Vector3(0, 1.0, 0)


## Counts each SAMPLE_S seconds for WATCH_S seconds of the traffic. (A wait
## of SAMPLE_S ends at the frame after it: at 5 frames each second, 240
## waits of 0.25 s were 87 s.) At each frame, the run also looks at the
## vehicles that came and went since the frame before (D-0032-04): where I
## saw a vehicle last (its place in the frame that showed it), and where I
## see a new one first.
func _watch(d: PlaytestDriver, w: VungTau, at: Vector3, along: Vector3, right: Vector3, width: float) -> Dictionary:
	var parked := _parked_points(w, at, 400.0)
	var town := town_boxes(w, at)
	var c := {"positions": 0, "right": 0, "over": 0, "sidewalk": 0, "house": 0, "parked": 0, "longest_near": 0.0,
			"no_rider": 0, "samples": 0, "passed": {}, "most": 0, "where": [], "slow_where": [],
			"in_view": 0, "view_near": 0, "out_of_view": 0, "past_end": 0, "behind_house": 0, "behind_tree": 0,
			"came_in_view": 0, "went_in_view": 0, "view_where": [],
			"town_boxes": town.count, "in_box": 0, "box_ids": {}, "box_where": []}
	var sight := _sight(w)
	var camera: Camera3D = sight.camera
	c["hour_in_view"] = _hour_in_view(w, sight)
	var last := [null, w.traffic.clock]
	var track := func() -> void:
		var now := {}
		for v: Dictionary in w.traffic.vehicles():
			now[v.id] = v
		if last[0] != null:
			for id: int in now:
				if not (last[0] as Dictionary).has(id) and _view_of(w, sight, now[id]) == 0:
					c.came_in_view += 1
					_note_view(c, "came", now[id], camera)
			for id: int in last[0]:
				if now.has(id):
					continue
				# The place where it is now: with 4 frames in a second, it can go past the end of the cards in the frame in which it goes
				# (4 of 493 runs, 2026-12-30: "went, 250 m from my eye").
				var gone: Dictionary = (last[0][id] as Dictionary).duplicate()
				var step: Vector2 = gone.vel * maxf(w.traffic.clock - float(last[1]), 0.0)
				gone.pos += Vector3(step.x, 0.0, step.y)
				if _view_of(w, sight, gone) == 0:
					c.went_in_view += 1
					_note_view(c, "went", gone, camera)
		last[0] = now
		last[1] = w.traffic.clock
	w.get_tree().process_frame.connect(track)
	var last_along := {}
	var near_since := {}
	var waited := {}
	# The clock when a vehicle was faster than GROUP_KMH the last time.
	var went := {}
	# The clock and the place of each vehicle in the last SLOW_FOR_S seconds.
	var trail := {}
	c["frames_from"] = Engine.get_process_frames()
	c["ms_from"] = Time.get_ticks_msec()
	c["clock_from"] = w.traffic.clock
	c["id_from"] = w.traffic._next_id
	c["along"] = 0
	c["names"] = {}
	c["near60"] = 0
	var next_look := 0
	c["looks"] = 0
	# The time of a pair is the time of the traffic: on a slow computer the game goes slower than the real time (2026-12-26: a pair
	# in two pictures was 1.12 s of the real time and 0.5 s of the game).
	var last_clock: float = w.traffic.clock
	# 60 s of the traffic, not of the computer (CI, 2026-12-27: a slow computer made 34 s of the game in 60 s, and 19 vehicles passed me).
	while w.traffic.clock - float(c.clock_from) < WATCH_S and Time.get_ticks_msec() - int(c.ms_from) < int(WATCH_MOST_S * 1000.0 / Engine.time_scale):
		await d.wait_seconds(SAMPLE_S)
		var dt: float = w.traffic.clock - last_clock
		last_clock = w.traffic.clock
		var cars: Array = w.traffic.vehicles()
		c.samples += 1
		var look := Time.get_ticks_msec() >= next_look
		if look:
			next_look = Time.get_ticks_msec() + LOOK_MS
			c.looks += 1
		for v0: Dictionary in cars:
			if str(v0.name) == "Ba Cu" and ((v0.pos as Vector3) - at).length() < 60.0:
				c.near60 += 1
			if not look:
				continue
			match _view_of(w, sight, v0):
				0:
					c.in_view += 1
					c.view_near += 1 if camera.global_position.distance_to(v0.pos) < 100.0 else 0
				1:
					c.out_of_view += 1
				2:
					c.past_end += 1
				3:
					c.behind_house += 1
				4:
					c.behind_tree += 1
		c.most = maxi(c.most, cars.size())
		var view_counts: Dictionary = w.traffic.view.counts()
		if view_counts.rider_meshes != view_counts.meshes or view_counts.rider_cards != view_counts.cards:
			c.no_rider += 1
		var now_near := {}
		for i in cars.size():
			var v: Dictionary = cars[i]
			var pos: Vector3 = v.pos
			c.positions += 1
			if absf(float(v.side)) <= float(v.half):
				c.right += 1
			# A scooter that passes a taxi on the sidewalk is there for that (plan 0038, R11): PT-112 looks at it.
			var over: bool = v.get("sidewalk", false)
			c.over += 1 if over else 0
			var off_road := not over and not _on_road(w.data, pos.x, pos.z)
			var in_lot := w.data_lots.lot_at(pos.x, pos.z) >= 0
			var in_row := _near_any(parked, Vector2(pos.x, pos.z), PARKED_M)
			if off_road or in_lot or in_row:
				c.sidewalk += 1 if off_road else 0
				c.house += 1 if in_lot else 0
				c.parked += 1 if in_row else 0
				if c.where.size() < 8:
					var its: Traffic._Vehicle = w.traffic._cars[v.id]
					c.where.append("%s (%.1f, %.1f) on %s: %d %s, %.1f m/s, %.2f of %.2f m from the line, it stands %.1f s, to and fro %.1f s%s" % [
							"off the road" if off_road else ("in a lot" if in_lot else "in a parked row"),
							pos.x, pos.z, v.name, v.id, v.kind, (v.vel as Vector2).length(), v.side, v.half, its.blocked, its.fro, _beside(w, pos)])
			var box := in_town_box(town, pos, v.heading, v.size)
			if box != "":
				c.in_box += 1
				c.box_ids[v.id] = true
				if c.box_where.size() < 8:
					c.box_where.append("vehicle %d at (%.1f, %.1f) on %s in %s" % [v.id, pos.x, pos.z, v.name, box])
			for j in range(i + 1, cars.size()):
				var b: Vector3 = cars[j].pos
				if Vector2(pos.x, pos.z).distance_to(Vector2(b.x, b.z)) < NEAR_M:
					var key := "%d-%d" % [v.id, cars[j].id]
					now_near[key] = float(near_since.get(key, 0.0)) + dt
					if now_near[key] > c.longest_near:
						c.longest_near = now_near[key]
						c.pair = "%d (%s) at (%.1f, %.1f), %.1f m/s, and %d (%s) at (%.1f, %.1f), %.1f m/s" % [
								v.id, v.kind, pos.x, pos.z, (v.vel as Vector2).length(), cars[j].id, cars[j].kind, b.x, b.z, (cars[j].vel as Vector2).length()]
						c.pair += _beside(w, pos)
			# A vehicle passes me when it crosses the line across the street at my place.
			var rel := pos - at
			var a := rel.dot(along)
			if (v.vel as Vector2).length() * 3.6 > GROUP_KMH:
				went[v.id] = w.traffic.clock
			var its_way: Array = trail.get_or_add(v.id, [])
			its_way.append([w.traffic.clock, pos])
			while its_way.size() > 2 and w.traffic.clock - float(its_way[1][0]) >= SLOW_FOR_S:
				its_way.pop_front()
			if absf(rel.dot(right)) < width / 2.0 + 1.0 and absf(a) < 15.0:
				# A rider on the sidewalk goes past at a walking speed (plan 0038, R11).
				if over or (v.vel as Vector2).length() * 3.6 < SLOW_KMH and _waits(w, w.traffic._cars[v.id]):
					waited[v.id] = w.traffic.clock
				if last_along.has(v.id) and signf(last_along[v.id]) != signf(a) and not c.passed.has(v.id):
					var last_wait := float(waited.get(v.id, -INF))
					var in_group: bool = float(went.get(v.id, -INF)) < last_wait and w.traffic.clock - last_wait < GROUP_GOES_S
					c.passed[v.id] = [(v.vel as Vector2).length() * 3.6, v.wide, w.traffic.clock - last_wait < GOES_AGAIN_S or in_group, _mean_kmh(its_way)]
					if c.passed[v.id][0] < SPEED_KMH.x and c.slow_where.size() < 6:
						c.slow_where.append("%d (%s) %.0f km/h%s" % [v.id, v.kind, c.passed[v.id][0], _beside(w, pos)])
					c.along += 1 if a > 0.0 else 0
					c.names[str(v.name)] = int(c.names.get(str(v.name), 0)) + 1
				last_along[v.id] = a
		near_since = now_near
	w.get_tree().process_frame.disconnect(track)
	c["frames"] = Engine.get_process_frames() - int(c.frames_from)
	c["game_s"] = w.traffic.clock - float(c.clock_from)
	c["computer_s"] = (Time.get_ticks_msec() - int(c.ms_from)) / 1000.0
	c["came"] = w.traffic._next_id - int(c.id_from)
	c["reach"] = w.traffic.reach()
	return c


## The speed over the points [the clock, the place] of a vehicle (km/h).
static func _mean_kmh(its_way: Array) -> float:
	var length := 0.0
	for k in range(1, its_way.size()):
		length += (its_way[k][1] as Vector3).distance_to(its_way[k - 1][1])
	return length / maxf(float(its_way[-1][0]) - float(its_way[0][0]), 0.001) * 3.6


## True when a vehicle waits for a person on the road in front of it, or behind a vehicle that stands.
static func _waits(w: VungTau, v: Traffic._Vehicle) -> bool:
	for person: Array in w.traffic._step_people:
		var to: Vector2 = (person[0] as Vector2) - v.at
		if to.length() < PERSON_AHEAD_M + v.size.z / 2.0 and to.dot(v.h_now) > 0.0:
			return true
	for other: Traffic._Vehicle in w.traffic._cars.values():
		var to := other.at - v.at
		if other != v and other.at != Vector2.INF and other.vel.length() * 3.6 < SLOW_KMH and to.dot(v.h_now) > 0.0 \
				and to.length() - (other.size.z + v.size.z) / 2.0 < WAITS_BEHIND_M:
			return true
	return false


## The wide vehicles within 15 m and the people on the road within 10 m of a point: why a vehicle is slow there.
static func _beside(w: VungTau, pos: Vector3) -> String:
	var there: Array = []
	for v: Dictionary in w.traffic.vehicles():
		var far := pos.distance_to(v.pos)
		if v.wide and far < 15.0:
			there.append("%d (%s%s) at %.1f m, %.1f m/s" % [v.id, v.kind, ", it stands" if w.traffic._cars[v.id].wide.halted else "", far, (v.vel as Vector2).length()])
		elif not v.wide and far > 0.1 and far < 4.0:
			there.append("%d (a two-wheeler) at (%.1f, %.1f), %.1f m/s" % [v.id, v.pos.x, v.pos.z, (v.vel as Vector2).length()])
	for still: Traffic._Vehicle in w.traffic._still.values():
		if still.at.distance_to(Vector2(pos.x, pos.z)) < 6.0:
			there.append("a %s that stands at (%.1f, %.1f)" % [TrafficView.VEHICLES[still.kind], still.at.x, still.at.y])
	for person: Array in w.traffic._step_people:
		var far := Vector2(pos.x, pos.z).distance_to(person[0])
		if far < 10.0:
			there.append("a person at %.1f m, %.1f m/s" % [far, (person[1] as Vector2).length()])
	return " [near: %s]" % ("nothing" if there.is_empty() else "; ".join(there))


func _check(d: PlaytestDriver, c: Dictionary, night: bool) -> void:
	var speeds: Array = c.passed.values().map(func(one: Array) -> float: return one[0])
	speeds.sort()
	# D-0035-07: on a slow computer the game has less time than the clock of the
	# computer (a frame has at most 16 steps of 1/60 s).
	d.step("in %.0f s of the computer (%d frames, %.0f s of the game): %d vehicles passed me (%d along, %d back, the streets %s; speeds %s km/h), at most %d vehicles at one time, %d positions; %d vehicles came; on Ba Cu within 60 m %.1f vehicles on average; the reach %.0f m" % [
			c.computer_s, c.frames, c.game_s, c.passed.size(), c.along, c.passed.size() - int(c.along), c.names,
			", ".join(speeds.map(func(s: float) -> String: return "%.0f" % s)), c.most, c.positions, c.came,
			float(c.near60) / maxf(c.samples, 1), c.reach])
	if night:
		d.expect(c.passed.size() <= NIGHT_MOST, "at 03:00 at most %d vehicles pass me: %d" % [NIGHT_MOST, c.passed.size()])
	else:
		d.expect(c.passed.size() >= BUSY_LEAST, "at 17:00 at least %d vehicles pass me: %d" % [BUSY_LEAST, c.passed.size()])
	d.step("the right half %d of %d positions; the longest pair nearer than %.1f m %.2f s; off the road %d, in a lot %d, in a parked row %d; past a taxi on the sidewalk %d; samples with a vehicle with no rider %d of %d" % [
			c.right, c.positions, NEAR_M, c.longest_near, c.sidewalk, c.house, c.parked, c.over, c.no_rider, c.samples])
	if c.positions > 0:
		var part: float = float(c.right) / c.positions
		d.expect(part >= RIGHT_PART, "%.1f %% of the vehicle positions are on the right half of the road (at least %.0f %%)" % [
				part * 100.0, RIGHT_PART * 100.0])
	d.expect(c.longest_near <= NEAR_S, "no two vehicles are nearer than %.1f m for more than %.0f s: the longest %.2f s: %s" % [
			NEAR_M, NEAR_S, c.longest_near, c.get("pair", "")])
	d.expect(c.sidewalk + c.house + c.parked == 0, "no vehicle is on a sidewalk (%d), in a house (%d), or in a parked row (%d)%s" % [
			c.sidewalk, c.house, c.parked, (": " + "; ".join(c.where)) if not c.where.is_empty() else ""])
	d.expect(c.in_box == 0, "D-0035-05: no vehicle and no rider is in a box of the town (%d boxes show within %.0f m): %d positions of %d vehicles%s" % [
			c.town_boxes, TOWN_RADIUS, c.in_box, c.box_ids.size(), (": " + "; ".join(c.box_where)) if not c.box_where.is_empty() else ""])
	d.expect(c.no_rider == 0, "each vehicle in the view has a rider (%d of %d samples with one without)" % [c.no_rider, c.samples])
	var out: Array = c.passed.values().filter(func(one: Array) -> bool: return one[0] < SLOW_KMH and one[3] < SLOW_KMH and not one[2] or one[0] > SPEED_KMH.y)
	d.expect(out.is_empty(), "the speeds are %.0f to %.0f km/h: %d of %d out" % [SLOW_KMH, SPEED_KMH.y, out.size(), speeds.size()])
	var stop: Array = c.passed.values().filter(func(one: Array) -> bool: return one[0] < SLOW_KMH and one[2])
	d.expect(stop.size() <= maxi(2, floori(speeds.size() * WAITS_PART)), "most vehicles do not stop for the people who cross: %d of %d go slower than %.0f km/h for them" % [
			stop.size(), speeds.size(), SLOW_KMH])
	var two: Array = c.passed.values().filter(func(one: Array) -> bool: return not one[1])
	var slow := two.filter(func(one: Array) -> bool: return one[0] < SPEED_KMH.x)
	for one: String in c.slow_where:
		d.step("slow: " + one)
	d.expect(slow.size() <= maxi(1, floori(two.size() * WAITS_PART)), "the scooters go %.0f km/h or more: %d of %d are slower" % [
			SPEED_KMH.x, slow.size(), two.size()])
	var n := maxf(c.looks, 1)
	var in_view: float = c.in_view / n
	d.step("in the view along the street: %.1f vehicles on average (%.1f within 100 m of my eye); out of the view %.1f, past the end of the cards %.1f, behind a house %.1f, behind a tree %.1f; %d vehicles came in the view and %d went in the view; at the density of the hour, the lanes in the view hold %.1f vehicles" % [
			in_view, c.view_near / n, c.out_of_view / n, c.past_end / n, c.behind_house / n, c.behind_tree / n,
			c.came_in_view, c.went_in_view, c.hour_in_view])
	# D-0032-09: a count, and no failure, until I answer Q1 of plan 0032.
	if not night:
		d.step("at 17:00 %.1f vehicles are in the view along the street on average (the limit of D-0032-04 is %.0f: %s; it waits for my answer to Q1 of plan 0032)" % [
				in_view, VIEW_LEAST, "in reach" if in_view >= VIEW_LEAST else "out of reach"])
	d.expect(c.came_in_view + c.went_in_view == 0, "no vehicle comes (%d) or goes (%d) where I can see it%s" % [
			c.came_in_view, c.went_in_view, (": " + "; ".join(c.view_where)) if not c.view_where.is_empty() else ""])


## The camera, my eye, and the trunks of the trees around my eye: for each
## angle (VIEW_BINS in a turn), the distance to the nearest trunk that hides
## it (VIEW_TRUNK_M), or INF. My eye does not move while the run counts.
static func _sight(w: VungTau) -> Dictionary:
	var camera := w.get_viewport().get_camera_3d()
	var eye := camera.global_position
	var bins := PackedFloat32Array()
	bins.resize(VIEW_BINS)
	bins.fill(INF)
	for entry: Array in w.trees.all_trees_near(eye, TrafficView.CARD_END):
		var t: Vector3 = entry[0]
		var to := Vector2(t.x - eye.x, t.z - eye.z)
		var dist := to.length()
		if dist <= VIEW_TRUNK_M:
			continue
		var half := asin(VIEW_TRUNK_M / dist)
		var middle := to.angle()
		var from := floori((middle - half) / TAU * VIEW_BINS)
		var to_bin := floori((middle + half) / TAU * VIEW_BINS)
		for b in range(from, to_bin + 1):
			var k := posmod(b, VIEW_BINS)
			bins[k] = minf(bins[k], dist)
	return {"camera": camera, "eye": eye, "trunks": bins}


## The vehicles of the hour on the lanes in the view (D-0032-04): the sum of
## the density of the lane (with the switch) on each sample (TrafficRoutes.
## SAMPLE_M) of a lane that is in the view, as a vehicle on the line of its lane.
static func _hour_in_view(w: VungTau, sight: Dictionary) -> float:
	var eye: Vector3 = sight.eye
	var routes: TrafficRoutes = w.traffic.routes
	var total := 0.0
	for sample: Array in routes.samples_in(Vector2(eye.x, eye.z), 0.0, TrafficView.CARD_END):
		var e := int(sample[0])
		var s := float(sample[1])
		var at := routes.point_at(e, s)
		var v := {"pos": Vector3(at.x, routes.height_at(e, s), at.y), "vel": routes.tangent_at(e, s) * 9.0}
		if _view_of(w, sight, v) == 0:
			total += w.traffic.density_of(e) * TrafficRoutes.SAMPLE_M
	return total


## Where a vehicle is for my eye (D-0032-04): 0 in the view, 1 out of the
## view of the camera (behind me or to a side), 2 past the end of the cards
## of the traffic (TrafficView.CARD_END), 3 behind a house (on the line from
## my eye to each part of it that is in the view: a lot of the data, or a
## box of the town or the ground higher than the line), 4 behind a tree (a
## trunk on the line to each part that no house hides).
static func _view_of(w: VungTau, sight: Dictionary, v: Dictionary) -> int:
	var camera: Camera3D = sight.camera
	var eye: Vector3 = sight.eye
	var pos: Vector3 = v.pos
	var heading: Vector2 = v.vel
	heading = heading.normalized() if heading.length_squared() > 0.25 else Vector2.ZERO
	var parts: Array[Vector3] = [pos + Vector3(0, VIEW_HEIGHT_M, 0)]
	if heading != Vector2.ZERO:
		var reach := Vector3(heading.x, 0.0, heading.y) * VIEW_REACH_M
		parts.append(parts[0] + reach)
		parts.append(parts[0] - reach)
	var in_frustum: Array[Vector3] = []
	for p in parts:
		if camera.is_position_in_frustum(p):
			in_frustum.append(p)
	if in_frustum.is_empty():
		return 1
	if Vector2(eye.x, eye.z).distance_to(Vector2(pos.x, pos.z)) > TrafficView.CARD_END:
		return 2
	var open: Array[Vector3] = []
	for p in in_frustum:
		if (w.data_lots == null or not _lot_between(w.data_lots, Vector2(eye.x, eye.z), Vector2(p.x, p.z))) \
				and (w.town == null or w.town.clear_line(eye, p)):
			open.append(p)
	if open.is_empty():
		return 3
	var trunks: PackedFloat32Array = sight.trunks
	for p in open:
		var to := Vector2(p.x - eye.x, p.z - eye.z)
		if trunks[posmod(floori(to.angle() / TAU * VIEW_BINS), VIEW_BINS)] >= to.length():
			return 0
	return 4


## True when a lot of the data is on the line from a to b.
static func _lot_between(lots: DataLots, a: Vector2, b: Vector2) -> bool:
	var length := a.distance_to(b)
	var steps := ceili(length / VIEW_STEP_M)
	for k in range(1, steps):
		var p := a.lerp(b, float(k) / steps)
		if lots.lot_at(p.x, p.y) >= 0:
			return true
	return false


static func _note_view(c: Dictionary, what: String, v: Dictionary, camera: Camera3D) -> void:
	if c.view_where.size() < 8:
		var pos: Vector3 = v.pos
		c.view_where.append("%s %d at (%.0f, %.0f) on %s, %.0f m from my eye" % [what, v.id, pos.x, pos.z, v.name,
				camera.global_position.distance_to(pos)])




## The screenshot along the street, when at least AHEAD_LEAST vehicles are
## on Ba Cu within 60 m ahead of me (at 17:00; at 03:00 at once).
func _along(d: PlaytestDriver, w: VungTau, at: Vector3, along: Vector3, right: Vector3, width: float, night: bool) -> void:
	await d.look_at_point(_along_point(at, along), 3.0, 20.0)
	if not night:
		await d.wait_until(func() -> bool:
			var ahead := 0
			for v: Dictionary in w.traffic.vehicles():
				var rel := (v.pos as Vector3) - at
				var a := rel.dot(along)
				ahead += 1 if a > 5.0 and a < 60.0 and absf(rel.dot(right)) < width / 2.0 else 0
			return ahead >= AHEAD_LEAST, 60.0, "%d vehicles ahead on Ba Cu" % AHEAD_LEAST)
	var sight := _sight(w)
	var camera: Camera3D = sight.camera
	var seen: Array[String] = []
	for v: Dictionary in w.traffic.vehicles():
		if _view_of(w, sight, v) == 0:
			var px := camera.unproject_position((v.pos as Vector3) + Vector3(0, VIEW_HEIGHT_M, 0))
			seen.append("%d at %.0f m (%.0f, %.0f px)" % [v.id, camera.global_position.distance_to(v.pos), px.x, px.y])
	await d.screenshot("along")
	d.step("in the picture along the street, %d vehicles in the view: %s" % [seen.size(), ", ".join(seen)])
	d.expect_not_flat("along the street")


## The screenshot of a vehicle at 5 m: the first vehicle that comes to 5 m
## of my eye (it can take some seconds). The camera turns in two frames and
## the screenshot takes two more, and in CI a frame is about 1 s: a vehicle
## goes about 10 m in a frame. Thus the step looks for the vehicle after the
## traffic moved in a frame and before the frame is drawn (frame_pre_draw),
## and then the time goes SLOW times as fast (it holds). While a vehicle is
## near 5 m of my eye (it comes toward me or goes away), the time goes slower,
## so that the vehicle moves at most STEP_M in a frame and does not jump over
## the band of 4 m to 6 m. The step of the traffic that started before the
## time holds (in the thread of the simulation) moves the vehicle one more
## time: at most STEP_M, the margin of the check (2026-12-10: a vehicle that
## went away from me was found under 6 m and was at 6.7 m in the picture; the
## time went slower only for a vehicle that came toward me). The
## time scale changes only at frame_pre_draw, after the _process() of the
## frame: the delta of a frame has the scale of the start of the frame, and
## the limit of the time of the scenario divides the delta by the scale of
## now. A scale of 0 gives a delta of 0, and some nodes divide by it.
func _vehicle_at_5_m(d: PlaytestDriver, w: VungTau, night: bool) -> void:
	var found := [{}]
	var eye: Vector3 = d.main().player.eye_position()
	var trunks := PackedVector2Array()
	for entry: Array in w.trees.all_trees_near(eye, 8.0):
		trunks.append(Vector2((entry[0] as Vector3).x, (entry[0] as Vector3).z))
	var near := func() -> bool:
		for v: Dictionary in w.traffic.vehicles():
			var pos: Vector3 = v.pos
			var gap := Vector2(pos.x, pos.z).distance_to(Vector2(eye.x, eye.z))
			if gap > 4.0 and gap < 6.0 and _seen(w, eye, pos + Vector3(0, 0.9, 0), trunks):
				found[0] = v
				return true
		return false
	# The time scale for the next frame (real_s: the real time of a frame).
	var slower := func(real_s: float) -> float:
		var scale := 1.0
		for v: Dictionary in w.traffic.vehicles():
			var rel := Vector2((v.pos as Vector3).x - eye.x, (v.pos as Vector3).z - eye.z)
			var vel: Vector2 = v.vel
			var speed := vel.length()
			if speed < 0.5 or rel.length() > 6.0 + 1.5 * speed * real_s + STEP_M:
				continue
			var dir := vel / speed
			if absf(rel.cross(dir)) < 6.0:
				scale = minf(scale, STEP_M / (speed * real_s))
		return clampf(scale, 0.02, 1.0)
	# At 03:00 a vehicle at 5 m is not sure: no failure.
	var wait_s := 5.0 if night else 60.0
	var end := Time.get_ticks_msec() + int(wait_s * 1000.0)
	var held := false
	while Time.get_ticks_msec() < end:
		await RenderingServer.frame_pre_draw
		if near.call():
			d.set_time_scale(SLOW)
			# The step of the traffic that started before the time holds (in
			# the thread of the simulation) moves the vehicles one more time,
			# with the scale of the frame before the hold. When that frame
			# took longer than the frame before it, a vehicle moves more than
			# STEP_M (CI run 48724424873, attempt 2: vehicle 118 was under 6 m
			# when the step found it, and at 7.0 m in the picture). Thus the
			# step looks again when that step has landed and the time holds.
			for k in HOLD_FRAMES:
				await RenderingServer.frame_pre_draw
			if near.call():
				held = true
				break
		var real_s := maxf(d.main().get_process_delta_time() / maxf(Engine.time_scale, SLOW), 0.01)
		d.set_time_scale(slower.call(real_s))
	if not held:
		await RenderingServer.frame_pre_draw
		d.set_time_scale(1.0)
		if night:
			d.step("at 03:00 no vehicle came to 5 m of me in %.0f s" % wait_s)
		else:
			d.expect(false, "a vehicle comes to 5 m of me in %.0f s" % wait_s)
		return
	var pos: Vector3 = found[0].pos
	var id: int = found[0].id
	await d.fly_to(eye, pos + Vector3(0, 0.9, 0))
	await d.screenshot("vehicle_5m")
	var gap := INF
	for v: Dictionary in w.traffic.vehicles():
		if v.id == id:
			gap = Vector2((v.pos as Vector3).x, (v.pos as Vector3).z).distance_to(Vector2(eye.x, eye.z))
	await RenderingServer.frame_pre_draw
	d.set_time_scale(1.0)
	d.step("the picture of vehicle %d at %.1f m from my eye" % [id, gap])
	d.expect(gap > 3.5 and gap < 6.5, "the picture shows vehicle %d at %.1f m from my eye (4 to 6 m when I found it)" % [id, gap])
	d.fly_end()


## True when nothing is between the eye and the point: no trunk of a tree
## (trunks: their ground points) within TRUNK_M of the line, and the first
## solid body on the way (a pole, a wall) is a vehicle (its body within 30
## m), or none.
static func _seen(w: VungTau, eye: Vector3, point: Vector3, trunks: PackedVector2Array) -> bool:
	var a := Vector2(eye.x, eye.z)
	var b := Vector2(point.x, point.z)
	for t in trunks:
		if t.distance_to(Geometry2D.get_closest_point_to_segment(t, a, b)) < TRUNK_M:
			return false
	var query := PhysicsRayQueryParameters3D.create(eye, point, Layers.SOLID | Layers.MOVING)
	var hit := w.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var body := hit.collider as CollisionObject3D
	return body != null and body.collision_layer & Layers.MOVING != 0


## The screenshot of the junction of Lê Lợi and Ba Cu, from the sidewalk of Ba Cu.
func _junction(d: PlaytestDriver, w: VungTau) -> void:
	var route := d.road_route("Ba Cu", Vector3(JUNCTION.x, 0.0, JUNCTION.y), 60.0)
	if not d.expect(route.size() >= 2, "Ba Cu starts at Lê Lợi"):
		return
	var middle := PlaytestDriver.route_point(route, 0.0)
	var along := PlaytestDriver.route_point(route, 10.0) - middle
	along.y = 0.0
	along = along.normalized()
	var right := Vector3(-along.z, 0.0, along.x)
	var width := GeoData.asphalt_of(w.road_at(PlaytestDriver.route_point(route, 20.0)), 20.0)
	var foot := middle + along * 14.0 + right * (width / 2.0 + 1.5)
	await d.start_at(foot, rad_to_deg(atan2(along.x, along.z)))
	w.data_lots.build_all()
	await d.wait_seconds(4.0)
	await d.look_at_point(middle + Vector3(0, 1.0, 0), 3.0, 20.0)
	await d.screenshot("junction")
	d.expect_not_flat("the junction")


## The ground points of the parked scooters within "radius" of "at".
func _parked_points(w: VungTau, at: Vector3, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if w.parked == null:
		return out
	for row: Dictionary in w.parked.rows.values():
		for p: Vector3 in row.points:
			if Vector2(p.x, p.z).distance_to(Vector2(at.x, at.z)) < radius:
				out.append(Vector2(p.x, p.z))
	return out


## Report 0035, D-0035-05: the boxes of the town that show within TOWN_RADIUS
## of the point, by cell of TOWN_CELL: {"cells": {cell: [[outline, base, top]]},
## "count"}. The town must be ready (PlaytestDriver.wait_ground()).
static func town_boxes(w: VungTau, at: Vector3) -> Dictionary:
	var cells := {}
	var boxes: Array = w.town.boxes_near(Vector2(at.x, at.z), TOWN_RADIUS) if w.town != null else []
	for box: Array in boxes:
		var ring: PackedVector2Array = box[0]
		var area := Rect2(ring[0], Vector2.ZERO)
		for p in ring:
			area = area.expand(p)
		for cz in range(floori(area.position.y / TOWN_CELL), floori(area.end.y / TOWN_CELL) + 1):
			for cx in range(floori(area.position.x / TOWN_CELL), floori(area.end.x / TOWN_CELL) + 1):
				var cell := Vector2i(cx, cz)
				if not cells.has(cell):
					cells[cell] = []
				cells[cell].append(box)
	return {"cells": cells, "count": boxes.size()}


## The box of the town in which a vehicle and its rider are (the box of the
## vehicle along its heading, with its "size", from the ground "at" to
## RIDER_TOP), as a text, or "" when they are in none.
static func in_town_box(town: Dictionary, at: Vector3, heading: Vector2, size := Traffic.BODY_SIZE) -> String:
	var forward := heading.normalized() * size.z / 2.0
	var side := Vector2(-heading.y, heading.x).normalized() * size.x / 2.0
	var p := Vector2(at.x, at.z)
	var body := PackedVector2Array([p + forward + side, p + forward - side, p - forward - side, p - forward + side])
	var cells := {}
	for corner in body:
		cells[Vector2i(floori(corner.x / TOWN_CELL), floori(corner.y / TOWN_CELL))] = true
	for cell: Vector2i in cells:
		for box: Array in town.cells.get(cell, []):
			if at.y > float(box[2]) or at.y + RIDER_TOP < float(box[1]):
				continue
			if not Geometry2D.intersect_polygons(body, box[0]).is_empty():
				var middle := Vector2.ZERO
				for q: Vector2 in box[0]:
					middle += q / (box[0] as PackedVector2Array).size()
				return "the box with its middle at (%.1f, %.1f)" % [middle.x, middle.y]
	return ""


static func _near_any(points: PackedVector2Array, at: Vector2, radius: float) -> bool:
	for p in points:
		if p.distance_to(at) < radius:
			return true
	return false


## On a road: road_at(), and else the parts of the roads in the chunks around
## the point. (road_at() looks only at the parts of the roads in the chunk of
## the point: near the edge of a chunk, the middle line of a wide road can be
## in the next chunk.) On a road with a known asphalt (plan 0032, Q5: Ba Cu),
## the sidewalk is not the road.
static func _on_road(data: GeoData, x: float, z: float) -> bool:
	var here := data.road_at(x, z)
	if not here.is_empty() and not here.has("asphalt"):
		return true
	var p := Vector2(x, z)
	for e: Array in _roads_near(data, p):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) <= e[2]:
			return true
	return false


## The segments of the roads that a point of the cell of "p" can be on:
## [[from, to, the largest distance], ...]. D-0035-07: _on_road() looked at each
## road of 9 chunks for each vehicle on Ba Cu, 46 ms a frame of the 60 s of
## _watch(), so that the game had fewer frames and fewer vehicles passed me.
static func _roads_near(data: GeoData, p: Vector2) -> Array:
	var cell := Vector2i((p / ROAD_CELL).floor())
	if _road_cells.has(cell):
		return _road_cells[cell]
	var result: Array = []
	var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * ROAD_CELL
	var key := data.chunk_of(p.x, p.y)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for part: Array in data.road_parts.get(key + Vector2i(dx, dz), []):
				var road: Dictionary = data.roads[part[0]]
				var points: Array = road.points
				var far := GeoData.asphalt_of(road) / 2.0 + 0.5
				for i in range(maxi(int(part[1]) - 1, 0), int(part[2])):
					var a := Vector2(points[i][0], points[i][2])
					var b := Vector2(points[i + 1][0], points[i + 1][2])
					if middle.distance_to(Geometry2D.get_closest_point_to_segment(middle, a, b)) <= far + ROAD_CELL:
						result.append([a, b, far])
	_road_cells[cell] = result
	return result


## R11: the switch "Traffic" of the Settings app: off (no vehicle), some (half
## of the vehicles of the hour: Traffic.LEVELS), and as the town. For each
## value: the vehicles after SWITCH_S s, and the vehicles of the hour within
## Traffic.RADIUS of me (Traffic.demand(), with the switch).
func _switch(d: PlaytestDriver, w: VungTau) -> void:
	var before := w.traffic.vehicles().size()
	var eye: Vector3 = d.main().player.eye_position()
	var counts := {}
	var hour := {}
	await d.open_app("settings")
	for level: String in ["off", "some", "town"]:
		await d.tap_phone_id("settings.traffic")
		await d.wait_frames(3)
		d.expect(GameState.settings.traffic == level and w.traffic.level == level,
				"the switch is %s: the setting %s, the traffic %s" % [level, GameState.settings.traffic, w.traffic.level])
		await d.wait_seconds(SWITCH_S)
		counts[level] = w.traffic.vehicles().size()
		hour[level] = w.traffic.demand(eye)
	await d.tap_phone_id("phone.home")
	d.step("the switch: %d vehicles before; off %d (the vehicles of the hour %.1f), some %d (%.1f), town %d (%.1f); the most %d" % [
			before, counts.off, hour.off, counts.some, hour.some, counts.town, hour.town, w.traffic.most()])
	d.expect(int(counts.off) == 0 and float(hour.off) == 0.0, "with the switch off, no vehicle: %d" % counts.off)
	d.expect(int(counts.some) > 0 and absf(float(hour.some) - float(hour.town) / 2.0) < 0.01 * float(hour.town),
			"some has vehicles (%d), and half of the vehicles of the hour of the town: %.1f of %.1f" % [counts.some, hour.some, hour.town])
	d.expect(int(counts.town) > 0, "as the town has vehicles: %d" % counts.town)
