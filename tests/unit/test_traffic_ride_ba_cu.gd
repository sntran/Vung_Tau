extends GutTest
## PT-91 (plan 0032, R7, D9): the ride of PT-91 on Ba Cu at 17:00, through the
## junctions of Lê Văn Tám and Lý Thường Kiệt.

## The rides [frame, seed] of my probe (44 rides: seeds 1 to 22, the two
## frames) that had a touch before a change of the traffic: a vehicle that
## crossed Ba Cu (on Trần Hưng Đạo, on Lê Văn Tám) stopped with its box in my
## way (0.27 s: seeds 9, 15, 17; 0.175 s: seed 12); a vehicle turned into my
## lane in front of me while I was on the lane before the junction (0.175 s,
## seed 7); a vehicle that went around me came back into my line 3 m in front
## of me (0.27 s, seed 21); a vehicle in my line went slower for its turn in
## front of me (0.175 s, seed 13). A vehicle that turned in front of me went
## onto its next lane, 8 m before the start of that lane in the junction, and
## then went across my line (my probe of 80 rides, seeds 1 to 40: 0.175 s:
## seed 14; 0.27 s: seeds 18, 22, 27, and 36). A vehicle that turned from a
## side street into the lane of Ba Cu that I came to went into it just in
## front of me (0.27 s: seeds 32, 33, and 39; 0.175 s: seed 39).
## Report 0035, D-0035-01 (my probes of 1 500 rides, frames of 0.2 s to
## 0.346 s, seeds 1 to 300): a vehicle turned from Ba Cu into Trần Hưng Đạo
## on a line that went back across my way (0.26 s: seeds 163 and 257); a
## vehicle went straight on across Ba Cu on Trần Hưng Đạo, or on Lý Thường
## Kiệt, and did not give way to me (0.247 s: seed 51; 0.333 s: seed 42;
## 0.3 s: seed 22; 0.25 s: seed 78); a vehicle that turned into Lý Thường
## Kiệt stopped for me, and started again slowly in my way (0.333 s: seed
## 19); after Trần Hưng Đạo, a vehicle in my band in front of me went across
## my line (0.2 s: seed 84; 0.25 s: seed 85); after Lê Văn Tám, a vehicle that
## went around me came back into my line at the start of the next lane of Ba
## Cu (0.247 s: seed 91; 0.3 s: seed 72; 0.333 s: seed 81).
## Report 0035, D-0035-05 (the 12 m of Ba Cu: each half of the road is 6 m
## wide; my probes of 500 rides on the new width): a vehicle in my band
## turned to the left at the end of Ba Cu, across my line, and the rule of my
## band held it there (0.2 s: seed 8; 0.27 s: seed 16); a vehicle that had
## turned into Trần Hưng Đạo waited at the side of my way, and started again
## in front of me (0.2 s: seed 84); a vehicle against me in my lane stood on my
## line, because the rule of my band took its step to each side back (0.2 s:
## seed 53); a vehicle at the side of my way turned its box into my way (0.27 s:
## seeds 97 and 99).
const RIDES := [[0.27, 9], [0.27, 15], [0.27, 17], [0.175, 12], [0.175, 7], [0.27, 21], [0.175, 13],
		[0.175, 14], [0.27, 18], [0.27, 22], [0.27, 27], [0.27, 36],
		[0.27, 32], [0.27, 33], [0.27, 39], [0.175, 39],
		[0.26, 163], [0.26, 257], [0.247, 51], [0.333, 42], [0.333, 19], [0.3, 22], [0.25, 78],
		[0.2, 84], [0.25, 85], [0.247, 91], [0.3, 72], [0.333, 81],
		[0.2, 8], [0.27, 16], [0.2, 53], [0.27, 97], [0.27, 99]]

## Plan 0032, Q9 (the line of Ba Cu moved 3 m to the middle of its asphalt): the
## rides of my probe of 180 rides with a touch, with the line of sight as in the
## game. A vehicle in front of me, slower than the most of its lane, came into
## my band, and I rode into its back (0.18 s: seed 13). A vehicle that turned
## into Lý Thường Kiệt was on its next lane, but still at the side of my line,
## and other vehicles pushed it across my line (0.2 s: seed 8). Then the rides
## with a touch in my probe of 360 rides after the first change: two vehicles
## stopped side by side on my line in front of me (0.24 s: seed 26); a vehicle
## that waited at the side of my way came nearer with its box at an angle
## (0.24 s: seed 39).
const RIDES_SEEN := [[0.18, 13], [0.2, 8], [0.24, 26], [0.24, 39]]

## The rides [frame, seed] of my probes of 300 rides against the stream (seeds
## 1 to 100, frames of 0.25 s, 0.27 s, and 0.3 s) that had a touch: with the
## traffic of 298a56b4 (CI run 50698328995 had a touch of -0.57 m) and with
## the traffic of main before it (09a14d91). Then the rides with a touch in
## the probes of my changes before the last (plan 0032, section 9). The last
## four are from the 12 m of Ba Cu (D-0035-05): two vehicles side by side went
## to the same line at my side, and the first came there too late (seeds 17 and
## 36); a vehicle that stood 2 m in front of me turned across my way when it
## went to its side (seed 8); a vehicle in my band stayed there, because its
## step went across my line (0.3 s: seed 43).
const WRONG_RIDES := [[0.25, 4], [0.25, 54], [0.25, 57], [0.27, 42], [0.27, 87], [0.3, 9], [0.3, 40], [0.3, 59], [0.3, 96],
		[0.25, 42], [0.27, 32], [0.27, 49], [0.27, 84], [0.3, 42],
		[0.25, 44], [0.25, 90], [0.27, 34], [0.27, 40], [0.3, 13],
		[0.25, 17], [0.25, 36], [0.25, 8], [0.3, 43]]

## D-0035-07 (CI run 51103396381 had a touch of -0.05 m): the rides of my probe
## of 720 rides with a touch, with the line of sight as in the game: a vehicle
## that I see past the circle stays, and more vehicles come toward me side by
## side. The outer one of two gave the inner one no room.
const WRONG_RIDES_SEEN := [[0.28, 122], [0.28, 134]]

## Plan 0037, step 5: the rides of my probe of 240 rides against the stream over the junction of Trần Hưng Đạo (seeds 1 to 80, frames
## of 0.2 s, 0.25 s, and 0.3 s) that had a touch. A scooter that crossed Ba Cu was past the end of its first lane, on the second half
## of the road, and did not give way to me there (Traffic._gives_way_in(); PT-91 run 3, 2026-12-28).
const WRONG_RIDES_ACROSS := [[0.2, 13], [0.2, 28], [0.25, 7], [0.25, 8], [0.25, 9], [0.25, 10], [0.25, 56], [0.25, 71], [0.3, 3], [0.3, 12], [0.3, 56], [0.3, 66], [0.3, 77]]

var routes: TrafficRoutes
var _ba_cu_points := PackedVector2Array()


func before_all() -> void:
	routes = TrafficRoutes.load_file()


## PT-91 (my runs of 2026-12-11 on 4eb497d8: 3 of 5 runs had a bump): the
## ride of PT-91. I stand on my scooter on the right lane of Ba Cu 10 m after
## Lê Lợi for 5 s, speed up to 25 km/h, and ride to 310 m, through the
## junctions of Lê Văn Tám and Lý Thường Kiệt. At the end I slow down as
## ride_along() does. The bumps were at the junctions: a vehicle that turned
## across my lane, or came into it from the side street. The frames are of
## 0.175 s (the median of PT-91 in my workspace) and of 0.27 s, with 6 seeds,
## and the rides of my probe of 44 rides that had a touch before a change of
## the traffic (RIDES). The physics steps move me in a frame, and each body
## to its place of the next frame, as in the game.
func test_i_ride_ba_cu_through_the_junctions_and_no_body_touches_my_scooter() -> void:
	var chain := _ba_cu_chain(330.0)
	assert_gt(chain.size(), 1, "the lanes of Ba Cu from Lê Lợi")
	var total := 0.0
	for e: int in chain:
		total += routes.length(e)
	assert_gte(total, 320.0, "Ba Cu is %.0f m long from Lê Lợi" % total)
	var top := 25.0 / 3.6
	var h := 1.0 / 60.0
	var least := [INF, ""]
	var touches := 0
	var rides_with_touch := 0
	var passed := {}
	var rides: Array = []
	for frame: float in [0.175, 0.27]:
		for seed_value in range(1, 7):
			rides.append([frame, seed_value])
	rides.append_array(RIDES)
	var first_seen := rides.size()
	rides.append_array(RIDES_SEEN)
	for n in rides.size():
		var ride: Array = rides[n]
		var frame: float = ride[0]
		for seed_value: int in [ride[1]]:
			var t := Traffic.new()
			add_child_autofree(t)
			assert_true(t.setup(routes, Content.traffic, {"seed": seed_value, "view": false}))
			if n >= first_seen:
				t.sees = _sees_ba_cu
			t.minute = 17.0 * 60.0
			t.level = "town"
			t.preset = "low"
			var s := 10.0
			var speed := 0.0
			var stand := 5.0
			var touched := false
			# The traffic of the hour around me before the ride (PT-91 waits
			# for the models and 5 s).
			var me0 := _chain_point(chain, s)
			var f0 := _chain_tangent(chain, s)
			t.set_player(Vector3(me0.x, 0.0, me0.y), Vector3.ZERO, true)
			for k in 20:
				t.update(Vector3(me0.x, 1.6, me0.y), Vector3(f0.x, 0.0, f0.y), frame)
			while s < 310.0 - 0.3 or speed > 0.0:
				var bodies := t.vehicles()
				var nexts := _next_places(t, frame)
				var steps := int(round(frame / h))
				var me := _chain_point(chain, s)
				var forward := _chain_tangent(chain, s)
				for k in steps:
					if stand > 0.0:
						stand -= h
					else:
						var want := minf(top, sqrt(2.0 * 3.0 * maxf(310.0 - s, 0.0)))
						if speed < want:
							speed = minf(speed + ScooterMotion.ACCELERATION * h, want)
						else:
							speed = maxf(speed - 3.0 * h, want)
					s += speed * h
					me = _chain_point(chain, s)
					forward = _chain_tangent(chain, s)
					if stand > 3.0:
						continue
					for v: Dictionary in bodies:
						_move_body(v, nexts[v.id], float(k + 1) / steps, me, forward)
						var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
						if at.distance_to(me) < 6.0:
							var one := [INF, ""]
							_least_scooter_gap(one, me, forward, v)
							if float(one[0]) < 0.0:
								touches += 1
								touched = true
							if float(one[0]) < float(least[0]):
								least = [one[0], "%s, my speed %.1f m/s, %.1f m along Ba Cu, frame %.3f s, seed %d" % [
										one[1], speed, s, frame, seed_value]]
				if stand <= 0.0 and speed <= 0.0:
					break
				t.set_player(Vector3(me.x, 0.0, me.y), Vector3(forward.x, 0.0, forward.y) * speed, true)
				t.update(Vector3(me.x, 1.6, me.y), Vector3(forward.x, 0.0, forward.y), frame)
				for v: Dictionary in t.vehicles():
					var rel := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z) - me
					if rel.dot(forward) > 3.0 and rel.length() < 8.0 and (v.vel as Vector2).dot(forward) > 0.0:
						passed["%d_%d_%s" % [seed_value, v.id, frame]] = true
			if touched:
				rides_with_touch += 1
			t.close()
	gut.p("the rides of PT-91 on Ba Cu: %d vehicles passed me, %d rides of %d with a touch, %d steps with a touch; the least gap %.2f m (%s)" % [
			passed.size(), rides_with_touch, rides.size(), touches, least[0], least[1]])
	assert_gt(passed.size(), 10, "the vehicles pass me")
	assert_gte(float(least[0]), 0.0, "no body touches my scooter: the least gap %.2f m (%s), %d rides with a touch" % [least[0], least[1], rides_with_touch])


## PT-91, run 1 (CI run 50698328995 on 298a56b4: a box touched my scooter,
## -0.57 m): after the stop of 20 s in my lane at 310 m along Ba Cu, I go to
## the line of the lane of the other way 15 m on, stand 3 s, and wait for a
## vehicle of the other way 25 m to 60 m ahead. Then I ride 50 m against the
## stream at up to 25 km/h, and slow down at the end as ride_along() does.
## The vehicles go around me, and no box touches my scooter. The physics
## steps move me in a frame against the bodies of the last update().
func test_i_ride_against_the_stream_on_ba_cu_and_no_body_touches_my_scooter() -> void:
	_ride_against(WRONG_RIDES + WRONG_RIDES_SEEN, WRONG_RIDES_SEEN, 325.0)


func test_i_ride_against_the_stream_over_a_junction_and_no_body_touches_my_scooter() -> void:
	_ride_against(WRONG_RIDES_ACROSS, WRONG_RIDES_ACROSS, 108.0)


## I ride 50 m against the stream from "from" m, in frames and with the seeds of "some". "seen": the rides with my line of sight.
func _ride_against(some: Array, seen: Array, from: float) -> void:
	var chain := _ba_cu_chain(420.0)
	var h := 1.0 / 60.0
	var top := 25.0 / 3.6
	var least := [INF, ""]
	var rides := 0
	var rides_with_touch := 0
	var met := {}
	for ride: Array in some:
		var frame: float = ride[0]
		var seed_value: int = ride[1]
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, Content.traffic, {"seed": seed_value, "view": false}))
		if ride in seen:
			t.sees = _sees_ba_cu
		t.minute = 17.0 * 60.0
		t.level = "town"
		t.preset = "low"
		var stop := _chain_point(chain, 310.0)
		var stop_f := _chain_tangent(chain, 310.0)
		# On my scooter at rest, the game gives the forward of the scooter
		# (main.gd).
		t.set_player(Vector3(stop.x, 0.0, stop.y), Vector3.ZERO, true, Vector3(stop_f.x, 0.0, stop_f.y))
		for k in int(20.0 / frame):
			t.update(Vector3(stop.x, 1.6, stop.y), Vector3(stop_f.x, 0.0, stop_f.y), frame)
		var s := from
		var f := _chain_tangent(chain, s)
		var me := _other(_chain_point(chain, s), f)
		t.set_player(Vector3(me.x, 0.0, me.y), Vector3.ZERO, true, Vector3(f.x, 0.0, f.y))
		var waited := 0.0
		var coming := false
		while waited < 63.0 and not coming:
			t.update(Vector3(me.x, 1.6, me.y), Vector3(f.x, 0.0, f.y), frame)
			waited += frame
			if waited < 3.0:
				continue
			for v: Dictionary in t.vehicles():
				var rel := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z) - me
				var a := rel.dot(f)
				if a > 25.0 and a < 60.0 and absf(rel.dot(Vector2(-f.y, f.x))) < 5.5 and (v.vel as Vector2).dot(f) < -1.0:
					coming = true
		if not coming:
			t.close()
			continue
		rides += 1
		var speed := 0.0
		var start := s
		var touched := false
		var ahead := {}
		while s < start + 50.0 - 0.3 or speed > 0.0:
			# Between two frames, each body goes to its place of the next frame, as in the game (Traffic._physics_process()). With the
			# bodies at rest in a frame of 0.27 s, I rode 0.03 m into a scooter that was on its way out of my line (seed 87).
			var bodies := t.vehicles()
			var nexts := _next_places(t, frame)
			var steps := int(round(frame / h))
			for k in steps:
				var want := minf(top, sqrt(2.0 * 3.0 * maxf(start + 50.0 - s, 0.0)))
				if speed < want:
					speed = minf(speed + ScooterMotion.ACCELERATION * h, want)
				else:
					speed = maxf(speed - 3.0 * h, want)
				s += speed * h
				f = _chain_tangent(chain, s)
				me = _other(_chain_point(chain, s), f)
				for v: Dictionary in bodies:
					_move_body(v, nexts[v.id], float(k + 1) / steps, me, f)
					var at := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
					if at.distance_to(me) < 6.0:
						var one := [INF, ""]
						_least_scooter_gap(one, me, f, v)
						if float(one[0]) < 0.0:
							touched = true
						if float(one[0]) < float(least[0]):
							least = [one[0], "%s, my speed %.1f m/s, %.1f m along my ride, frame %.2f s, seed %d" % [
									one[1], speed, s - start, frame, seed_value]]
			if speed <= 0.0:
				break
			t.set_player(Vector3(me.x, 0.0, me.y), Vector3(f.x, 0.0, f.y) * speed, true, Vector3(f.x, 0.0, f.y))
			t.update(Vector3(me.x, 1.6, me.y), Vector3(f.x, 0.0, f.y), frame)
			for v: Dictionary in t.vehicles():
				var rel := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z) - me
				if absf(rel.dot(Vector2(-f.y, f.x))) > 8.0 or absf(rel.dot(f)) > 25.0:
					continue
				if rel.dot(f) > 1.0:
					ahead[v.id] = true
				elif rel.dot(f) < -1.0 and ahead.has(v.id):
					met["%d_%d_%s" % [seed_value, v.id, frame]] = true
		if touched:
			rides_with_touch += 1
		t.close()
	gut.p("against the stream on Ba Cu: %d rides, %d vehicles went around me, %d rides with a touch; the least gap %.2f m (%s)" % [
			rides, met.size(), rides_with_touch, least[0], least[1]])
	assert_gt(rides, some.size() / 2, "a vehicle of the other way comes in most rides")
	assert_gt(met.size(), rides, "the vehicles go around me")
	assert_gte(float(least[0]), 0.0, "no body touches my scooter: the least gap %.2f m (%s), %d rides with a touch" % [least[0], least[1], rides_with_touch])


## The place and the heading that the game shows now and at the next frame, for the vehicles of vehicles(), as Traffic._aim_bodies().
func _next_places(t: Traffic, frame: float) -> Dictionary:
	t.sim.finish()
	var now := t.sim.settled_time() + frame
	var out := {}
	for id: int in t._cars:
		var v: Traffic._Vehicle = t._cars[id]
		out[id] = [v.render, v.render, v.h_show, v.h_show]
		var r := t.sim.settled_record(id)
		if v.render != Vector3.INF and r != null:
			var alpha := clampf((now - r.step_time) / Traffic.TICK, 0.0, 1.0)
			var next := r.last_pos.lerp(r.boid.pos, alpha)
			out[id][1] = Vector3(next.x, v.render.y, next.y)
			out[id][3] = v.h_last.slerp(v.h_now, alpha) if v.h_last.dot(v.h_now) > -0.99 else v.h_now
	return out


## A body in the part "part" of the frame. As in the game, it does not come nearer to me than Traffic.BODY_HOLD.
func _move_body(v: Dictionary, next: Array, part: float, me: Vector2, forward: Vector2) -> void:
	var to := (next[0] as Vector3).lerp(next[1], part)
	var heading := (next[2] as Vector2).slerp(next[3], part)
	var reach := Player.RIDE_LENGTH / 2.0 - Player.RIDE_RADIUS
	var gap := float(Traffic.gap_to_box(Vector2(to.x, to.z), heading, me, forward, reach, Player.RIDE_RADIUS, v.size)[0])
	var base := Vector2(next[0].x, next[0].z)
	if gap < Traffic.BODY_HOLD and gap < float(Traffic.gap_to_box(base, next[2], me, forward, reach, Player.RIDE_RADIUS, v.size)[0]):
		to = next[0]
		heading = next[2]
	v.pos = to
	v.heading = heading


## The line of sight of the test: I see all of Ba Cu, 10 m to each side of its lanes.
func _sees_ba_cu(_from: Vector3, p: Vector3) -> bool:
	if _ba_cu_points.is_empty():
		for e in routes.edges.size():
			if routes.name_of(e) == "Ba Cu":
				for n in int(routes.length(e) / 5.0) + 1:
					_ba_cu_points.append(routes.point_at(e, n * 5.0))
	for q in _ba_cu_points:
		if q.distance_squared_to(Vector2(p.x, p.z)) < 100.0:
			return true
	return false


## Plan 0037, R17: the ride of PT-91 with the vehicles that stand at the curbs of Ba Cu, at 17:00 and at 08:00. I ride at 25 km/h
## and brake for a vehicle in front of me, as a person does. The scooters go around the parked vehicles with no box that touches me.
## Before (my probes of 60 to 200 rides, 2026-12-27): with no moving car near, they rode through the parked ones. Then they braked to
## 0.9 m/s behind each one, came into my way, and stood there, because they feared me from behind (14 of 120 rides).
func test_i_ride_past_the_parked_vehicles_of_ba_cu() -> void:
	const H := 1.0 / 60.0
	const TOP := 25.0 / 3.6
	var chain := _ba_cu_chain(330.0)
	var standing := Standing.load_file()
	var body := Vector2(Player.RIDE_RADIUS * 2.0, Player.RIDE_LENGTH)
	var least := [INF, ""]
	var touches := 0
	var rides := 0
	var passed := {}
	var beside := {}
	for frame: float in [0.1, 0.25]:
		for seed_value: int in [1, 17, 21, 30, 34, 45, 57, 59]:
			rides += 1
			var t := Traffic.new()
			add_child_autofree(t)
			assert_true(t.setup(routes, Content.traffic, {"seed": seed_value, "view": false, "standing": standing}))
			t.minute = (17.0 if seed_value % 2 == 0 else 8.0) * 60.0
			t.level = "town"
			t.preset = "low"
			var s := 10.0
			var speed := 0.0
			var time := 0.0
			var me := _chain_point(chain, s)
			var f := _chain_tangent(chain, s)
			var bodies: Array = []
			var nexts := {}
			var steps := int(round(frame / H))
			while s < 309.0 and time < 120.0:
				for k in steps:
					time += H
					var want := TOP if time > 5.0 else 0.0
					for v: Dictionary in bodies:
						_move_body(v, nexts[v.id], float(k + 1) / steps, me, f)
						var to := Vector2(v.pos.x, v.pos.z) - me
						var before: float = to.dot(f) - (v.size.z + Player.RIDE_LENGTH) / 2.0
						if before > -0.5 and before < 12.0 and absf(to.dot(Vector2(-f.y, f.x))) < (v.size.x + body.x) / 2.0 + 0.15:
							var its := maxf((v.vel as Vector2).dot(f), 0.0) * clampf(before / 1.5, 0.0, 1.0)
							want = minf(want, its + sqrt(2.0 * 3.0 * maxf(before - 1.5, 0.0)))
					speed = minf(speed + ScooterMotion.ACCELERATION * H, want) if speed < want else maxf(speed - ScooterMotion.BRAKE * H, want)
					s += speed * H
					me = _chain_point(chain, s)
					f = _chain_tangent(chain, s)
					if time < 2.0:
						continue
					for v: Dictionary in bodies:
						if Vector2(v.pos.x, v.pos.z).distance_to(me) > 6.0:
							continue
						var gap := WideVehicle.box_gap(me, f, body, Vector2(v.pos.x, v.pos.z), v.heading, Vector2(v.size.x, v.size.z))
						touches += 1 if gap < 0.0 else 0
						if gap < float(least[0]):
							least = [gap, "vehicle %d at (%.1f, %.1f), my speed %.1f m/s, %.0f m along Ba Cu, frame %.2f s, seed %d" % [
									v.id, v.pos.x, v.pos.z, speed, s, frame, seed_value]]
				t.set_player(Vector3(me.x, 0.0, me.y), Vector3(f.x, 0.0, f.y) * speed, true)
				t.update(Vector3(me.x, 1.6, me.y), Vector3(f.x, 0.0, f.y), frame)
				t.sim.finish()
				bodies = t.vehicles()
				nexts = _next_places(t, frame)
				for v: Dictionary in bodies:
					if (Vector2(v.pos.x, v.pos.z) - me).dot(f) > 3.0 and Vector2(v.pos.x, v.pos.z).distance_to(me) < 8.0 and (v.vel as Vector2).dot(f) > 0.0:
						passed["%s_%d_%d" % [frame, seed_value, v.id]] = true
				for i: int in t._still:
					if (t._still[i] as Traffic._Vehicle).at.distance_to(me) < 5.0:
						beside[i] = true
			assert_gt(s, 300.0, "I come to the end (seed %d, frame %.2f s): %.0f m" % [seed_value, frame, s])
			t.close()
	gut.p("%d rides, %d parked vehicles beside my way, %d vehicles passed me, %d steps with a touch, the least gap %.2f m (%s)" % [
			rides, beside.size(), passed.size(), touches, least[0], least[1]])
	assert_gt(beside.size(), 3)
	assert_gt(passed.size(), 20)
	assert_gte(float(least[0]), 0.0, "no box touches me: %s" % least[1])


## The nearest point to "p" on a lane of Ba Cu of the other way ("f" is my
## direction), within 15 m.
func _other(p: Vector2, f: Vector2) -> Vector2:
	var best := p
	var best_d := INF
	for e in routes.edges.size():
		if routes.name_of(e) != "Ba Cu" or routes.length(e) <= 0.0:
			continue
		var s := routes.along_near(e, p, routes.length(e) / 2.0, routes.length(e))
		if routes.tangent_at(e, s).dot(f) > -0.7:
			continue
		var d := routes.point_at(e, s).distance_to(p)
		if d < best_d and d < 15.0:
			best_d = d
			best = routes.point_at(e, s)
	return best


## The lanes of Ba Cu from Lê Lợi on the right side, the straightest next
## lane of Ba Cu at each junction, to "length" m.
func _ba_cu_chain(length: float) -> Array[int]:
	var chain: Array[int] = []
	var first := -1
	for e in routes.edges.size():
		if routes.name_of(e) != "Ba Cu" or not routes.starts_at_junction(e):
			continue
		for o in routes.edges.size():
			if routes.name_of(o) == "Lê Lợi" and routes.point_at(o, routes.length(o)).distance_to(routes.point_at(e, 0.0)) < 25.0:
				if first < 0 or routes.length(e) > routes.length(first):
					first = e
	if first < 0:
		return chain
	chain.append(first)
	var total := routes.length(first)
	while total < length:
		var last: int = chain[chain.size() - 1]
		var best := -1
		var best_dot := 0.7
		for n: int in routes.next_of(last):
			if routes.name_of(n) != "Ba Cu":
				continue
			var dot := routes.tangent_at(last, routes.length(last)).dot(routes.tangent_at(n, 0.0))
			if dot > best_dot:
				best_dot = dot
				best = n
		if best < 0:
			break
		chain.append(best)
		total += routes.length(best)
	return chain


func _chain_at(chain: Array[int], s: float) -> Array:
	var left := s
	for i in chain.size():
		var e: int = chain[i]
		if left <= routes.length(e) or i == chain.size() - 1:
			return [e, left]
		left -= routes.length(e)
	return [chain[0], s]


func _chain_point(chain: Array[int], s: float) -> Vector2:
	var at := _chain_at(chain, s)
	return routes.point_at(at[0], at[1])


func _chain_tangent(chain: Array[int], s: float) -> Vector2:
	var at := _chain_at(chain, s)
	return routes.tangent_at(at[0], at[1])


## The gap between the capsule of my scooter and the box of a vehicle, as in
## test_traffic.gd. The box is along the heading of the vehicle, as the game
## shows it, also at rest and slower than 0.3 m/s. D-0035-01: with the box of
## a vehicle at rest along +Z, my probe of 500 rides found touches with
## vehicles at rest that were 0.40 m and 0.55 m from my scooter.
func _least_scooter_gap(least: Array, me: Vector2, forward: Vector2, v: Dictionary) -> void:
	var reach := Player.RIDE_LENGTH / 2.0 - Player.RIDE_RADIUS
	var vel: Vector2 = v.vel
	var h: Vector2 = v.get("heading", vel.normalized() if vel.length() > 0.05 else Vector2(0.0, 1.0))
	var c := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
	for k: float in [0.0, -1.0, -0.5, 0.5, 1.0]:
		var rel := me + forward * reach * k - c
		var q := Vector2(absf(rel.dot(Vector2(-h.y, h.x))) - v.size.x / 2.0, absf(rel.dot(h)) - v.size.z / 2.0)
		var g := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - Player.RIDE_RADIUS
		if g < float(least[0]):
			least[0] = g
			least[1] = "vehicle %d at %s, velocity %s, me at %s" % [v.id, c, vel, me]
