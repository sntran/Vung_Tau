class_name Traffic
extends Node3D
## The traffic of the first streets (plan 0032, D4, D5, D9, R7): the
## vehicles of data/traffic.json on the lanes of data/geo/build/routes.json,
## moved by the rules of boids (TownSim, the port of the library), and shown
## by TrafficView.
##
## D4: the simulation is near me only. The vehicles are within RADIUS of the
## eye, at most MOST of the preset. A new vehicle comes where I cannot see
## it: SPAWN_MIN and farther, or behind the eye and SPAWN_HIDDEN and farther.
## A vehicle goes past LEAVE, and at the end of a lane that is an exit. When
## the eye jumps (a start, a play test that flies), the lanes near the new
## place fill at once, with the vehicles of the hour.
##
## D5: each vehicle follows a line of its lane: its own part of the half of
## the road ("spread", the same on each lane), along its lane and the next
## one. It has its own speed in the range of data/traffic.json, and the
## rules follow, cruise, separation (not with the vehicles that come from
## the front), and dodge. Dodge brakes near a junction and near me, and does
## not brake on the road.
##
## D9: I am a boid too (set_player()), with a body that blocks: the vehicles
## go around me, and a vehicle that slows down behind me sounds its horn one
## time (honked). Each vehicle within BODY_RANGE has a solid body, so that my
## scooter bumps on it as on a wall.
##
## The game calls update() at each frame. On a computer the steps of the
## simulation are in its thread between two frames (TownSim.begin_advance()).

## A vehicle sounds its horn (D9).
signal honked(at: Vector3)

## D4: the vehicles are within this distance of the eye (m).
const RADIUS := 250.0
## A vehicle goes when it is farther than this (m).
const LEAVE := 265.0
## A new vehicle comes this far from the eye, or farther (m) ...
const SPAWN_MIN := 120.0
## ... or behind the eye and this far, or farther (m).
const SPAWN_HIDDEN := 45.0
## The eye looks this far to each side: a point out of this angle is behind it (degrees).
const VIEW_HALF_DEG := 75.0
## An eye that moves this far in one frame jumps: the lanes fill again (m).
const JUMP := 100.0
## D4: the most vehicles of each preset (and 60 on the web).
const MOST := {"low": 60, "medium": 80, "high": 100, "ultra": 100}
const WEB_MOST := 60
## R11: the traffic of each value of the switch, as a part of the traffic of the town.
const LEVELS := {"off": 0.0, "some": 0.5, "town": 1.0}
## Dodge brakes this near a junction (m).
const NEAR_JUNCTION := 15.0
## Dodge brakes this near me (m).
const NEAR_PLAYER := 20.0
## The part of the half of the road on each side of the lane where the line
## of a vehicle can be.
const SPREAD := 0.6
## The gaps of the rules (m), from the edge of a body: separation keeps a
## vehicle this far from the next one of its stream, and dodge from one that
## comes. The library gives dodge perception / 4 (3 m) when the rule has no
## radius: on a narrow street, that pushes the vehicles onto the sidewalk.
const SEPARATION_GAP := 0.4
const DODGE_GAP := 0.3
const DODGE_HORIZON := 1.5
## D5: a vehicle slows down to this speed for a turn of more than TURN_DEG
## (m/s), from NEAR_JUNCTION before the junction to NEAR_JUNCTION after it.
## With the force of a boid (max_force 6 m/s^2), the radius of the turn at
## this speed is 3.4 m.
const TURN_SPEED := 4.5
const TURN_DEG := 30.0
## A vehicle can go to its next lane this far before the end of its lane (m).
const CORNER := 15.0
## PT-90: 45 km/h is the highest speed.
const MAX_SPEED := 44.0 / 3.6
## The bodies of the boids (m).
const VEHICLE_RADIUS := 0.45
const PLAYER_RADIUS := 0.35
const RIDING_RADIUS := 0.6
## D9: the solid bodies (the nearest vehicles within BODY_RANGE m, BODIES at most).
const BODY_RANGE := 30.0
const BODIES := 16
const BODY_SIZE := Vector3(0.7, 1.3, 1.9)
## R6: the wheels of a vehicle nearer than this turn (m).
const WHEEL_RANGE := 15.0
## The most new vehicles in a frame (not in a fill).
const SPAWN_EACH_FRAME := 2
## D9: a vehicle that has me in its line (its line comes nearer to me than
## the two bodies and PASS_GAP) within HORN_RANGE m ahead for HORN_WAIT s
## sounds its horn one time.
const HORN_RANGE := 8.0
const HORN_WAIT := 0.6
## D9: a vehicle looks this far ahead along its lane for me, and for a vehicle
## that waits in its line (m).
const LOOK := 20.0
## D9: the room to pass at the side of a body is the width of a vehicle and
## this gap (m), in the half of the road of its lane (all the road when it is
## one-way). With less room, the vehicle stops STOP_GAP m behind the body.
const PASS_GAP := 0.3
const STOP_GAP := 0.8
## The braking of a vehicle that stops (m/s^2).
const BRAKING := 4.0
## The id of my boid.
const PLAYER_ID := -1
const TICK := TownSim.TICK_MS / 1000.0


class _Vehicle:
	var id := 0
	var kind := 0
	var rider := 0
	var paint := Color.WHITE
	var edge := 0
	var next := -1
	var spread := 0.0
	var pace := 0.5
	var speed := 8.0
	var brake := false
	## Slower for a turn (D5): near the end of a lane that turns into its next
	## lane, and near the start of a lane after a turn.
	var slow := false
	var turned := false
	var s := 0.0
	var step_time := -INF
	var y_last := 0.0
	var y_now := 0.0
	var h_last := Vector2.RIGHT
	var h_now := Vector2.RIGHT
	var wheel := 0.0
	var render := Vector3.INF
	var vel := Vector2.ZERO
	var wait := 0.0
	var honked := false
	## D9: the highest speed to stop behind what it cannot pass (INF: none),
	## and the highest speed of its boid now.
	var stop_speed := INF
	var limit := INF


var routes: TrafficRoutes
var table: Dictionary
var sim: TownSim
var view: TrafficView
## The minute of the day (GameState).
var minute := 600.0
## R11: "off", "some", or "town".
var level := "town"
## The quality preset (low, medium, high, ultra).
var preset := "low"
var web := false
## The vehicles that went (at an exit or far from me).
var removed := 0
var rng := RandomNumberGenerator.new()

var _cars := {}
## _waiting_near() of this frame (empty before its first call).
var _waiting_list: Array = []
var _ids: Array = []
var _values := PackedFloat64Array()
var _next_id := 0
var _eye := Vector3.INF
var _density := PackedFloat32Array()
var _density_key := ""
var _ring: Array = []
var _ring_weights := PackedFloat32Array()
var _ring_center := Vector2.INF
var _ring_key := ""
var _target := 0.0
var _player := Vector3.INF
var _player_vel := Vector3.ZERO
var _riding := false
var _bodies: Array[AnimatableBody3D] = []
var _body_count := 0
var _list: Array = []


## The routes, the table of data/traffic.json, and the options: "seed",
## "view" (false: no TrafficView, for a unit test), and "web".
func setup(r: TrafficRoutes, numbers: Dictionary, options := {}) -> bool:
	if r == null or r.edges.is_empty():
		return false
	routes = r
	table = numbers
	rng.seed = int(options.get("seed", 0))
	web = bool(options.get("web", OS.has_feature("web")))
	sim = TownSim.with_boids(rng.randi())
	if bool(options.get("view", true)):
		view = TrafficView.new()
		view.name = "TrafficView"
		add_child(view)
		view.begin(TrafficView.VEHICLES, TrafficView.RIDERS, WEB_MOST if web else int(MOST.ultra))
	return true


## The most vehicles now.
func most() -> int:
	return WEB_MOST if web else int(MOST.get(preset, MOST.low))


## The vehicles of the hour within RADIUS of the eye (D7, with the switch).
func demand(eye: Vector3) -> float:
	_refresh_density()
	var total := 0.0
	for sample: Array in routes.samples_in(Vector2(eye.x, eye.z), 0.0, RADIUS):
		total += _density[int(sample[0])] * TrafficRoutes.SAMPLE_M
	return total


## demand(), at most most() (D4).
func target(eye: Vector3) -> float:
	return minf(demand(eye), float(most()))


## My place, my velocity, and if I ride (D9).
func set_player(pos: Vector3, vel: Vector3, riding: bool) -> void:
	_player = pos
	_player_vel = vel
	_riding = riding


## One frame: the eye (the camera), the direction in which it looks, and the
## time of the frame (s).
func update(eye: Vector3, forward: Vector3, delta: float) -> void:
	sim.finish()
	if float(LEVELS.get(level, 1.0)) <= 0.0 or (view != null and not _view_ready()):
		_clear()
		_eye = eye
		_show(eye)
		return
	var center := Vector2(eye.x, eye.z)
	_update_player_boid()
	sim.packed_snapshot(_ids, _values)
	var jumped := _eye == Vector3.INF or Vector2(_eye.x, _eye.z).distance_to(center) > JUMP
	_upkeep(center, delta)
	_refresh_ring(center)
	if jumped:
		_fill(center)
	else:
		var look := Vector2(forward.x, forward.z).normalized()
		for i in SPAWN_EACH_FRAME:
			if float(_cars.size()) + 0.5 > _target:
				break
			_spawn(center, look)
	_eye = eye
	sim.packed_snapshot(_ids, _values)
	_show(eye)
	sim.begin_advance(delta)


## The vehicles now: id, pos (Vector3, as shown), vel (Vector2), edge, name,
## side (the distance to the right of the line of its lane), half, kind,
## rider, and speed (the speed it wants, m/s).
func vehicles() -> Array:
	var out: Array = []
	for id: int in _cars:
		var v: _Vehicle = _cars[id]
		if v.render == Vector3.INF:
			continue
		var at := Vector2(v.render.x, v.render.z)
		out.append({"id": id, "pos": v.render, "vel": v.vel, "edge": v.edge, "name": routes.name_of(v.edge),
				"side": routes.side(v.edge, at), "half": routes.half_of(v.edge), "kind": v.kind, "rider": v.rider,
				"speed": v.speed})
	return out


## The solid bodies now (D9).
func bodies() -> int:
	return _body_count


## Ends the thread of the simulation (before the node goes).
func close() -> void:
	if sim != null:
		sim.close()


func _exit_tree() -> void:
	close()


func _view_ready() -> bool:
	if view.built:
		return true
	view.build_step()
	return view.built


# --- The vehicles ----------------------------------------------------------

func _upkeep(center: Vector2, delta: float) -> void:
	var player := Vector2(_player.x, _player.z)
	var has_player := _player != Vector3.INF
	var leave_sq := LEAVE * LEAVE
	_waiting_list.clear()
	for k in _ids.size():
		var id: int = _ids[k]
		if id == PLAYER_ID:
			continue
		var v: _Vehicle = _cars.get(id)
		if v == null:
			continue
		var i := k * TownSim.PACKED
		var pos := Vector2(_values[i], _values[i + 1])
		v.vel = Vector2(_values[i + 2], _values[i + 3])
		if pos.distance_squared_to(center) > leave_sq:
			_remove(v)
			continue
		var step_time := _values[i + 6]
		if step_time != v.step_time:
			v.step_time = step_time
			if not _stepped(v, pos, has_player and pos.distance_to(player) < NEAR_PLAYER):
				continue
		if has_player and pos.distance_squared_to(player) < LOOK * LOOK:
			_react(v, pos, player, delta)
		elif v.stop_speed != INF or v.wait > 0.0:
			v.wait = 0.0
			v.stop_speed = INF
			_set_limit(v)


## After a step of a vehicle: its lane, its height, its heading, and its
## brake. False when it went (at an exit).
func _stepped(v: _Vehicle, pos: Vector2, near_player: bool) -> bool:
	v.y_last = v.y_now
	v.h_last = v.h_now
	var s := routes.along(v.edge, pos)
	if s >= routes.length(v.edge) - 1.0 or _on_next(v, pos, s):
		if v.next < 0:
			_remove(v)
			return false
		_enter(v, v.next, pos, near_player)
	else:
		v.s = s
		var end := s > routes.length(v.edge) - NEAR_JUNCTION
		var brake := near_player or (routes.ends_at_junction(v.edge) and end) \
				or (routes.starts_at_junction(v.edge) and s < NEAR_JUNCTION)
		var slow := (end and v.next >= 0 and _turns(v.edge, v.next)) or (v.turned and s < NEAR_JUNCTION)
		if brake != v.brake or slow != v.slow:
			v.brake = brake
			v.slow = slow
			v.limit = _max_speed(v)
			sim.update(v.id, {"rules": _rules(v), "max_speed": v.limit})
	v.y_now = routes.height_at(v.edge, v.s)
	if v.vel.length_squared() > 0.09:
		v.h_now = v.vel.normalized()
	return true


## True when the vehicle is on its next lane before the end of its lane: it
## cut the corner (follow looks ahead), or it turns back at a dead end. It is
## on the next lane when it is nearer to that lane than to its lane.
func _on_next(v: _Vehicle, pos: Vector2, s: float) -> bool:
	if v.next < 0 or s < routes.length(v.edge) - CORNER:
		return false
	var s_next := routes.along(v.next, pos)
	if s_next <= 0.0:
		return false
	return pos.distance_squared_to(routes.point_at(v.next, s_next)) < pos.distance_squared_to(routes.point_at(v.edge, s))


## A vehicle comes to the lane "edge": its next lane, its speed, its line.
func _enter(v: _Vehicle, edge: int, pos: Vector2, near_player: bool) -> void:
	v.turned = _turns(v.edge, edge)
	v.edge = edge
	v.next = routes.pick_next(edge, rng.randf())
	v.s = routes.along(edge, pos)
	v.speed = _speed_of(v)
	v.brake = near_player or routes.starts_at_junction(edge)
	v.slow = v.turned and v.s < NEAR_JUNCTION
	v.limit = _max_speed(v)
	sim.update(v.id, {"rules": _rules(v), "max_speed": v.limit})


## True when the lane "to" turns from the lane "from" by more than TURN_DEG.
func _turns(from: int, to: int) -> bool:
	var a := routes.tangent_at(from, routes.length(from))
	var b := routes.tangent_at(to, 0.0)
	return absf(rad_to_deg(a.angle_to(b))) > TURN_DEG


func _cruise_speed(v: _Vehicle) -> float:
	return minf(v.speed, TURN_SPEED) if v.slow else v.speed


func _max_speed(v: _Vehicle) -> float:
	return minf(minf(_cruise_speed(v) * 1.15, MAX_SPEED), v.stop_speed)


func _speed_of(v: _Vehicle) -> float:
	var hem: bool = routes.edges[v.edge].hem
	var range_ms := TrafficTable.speed_range(table, hem)
	return lerpf(range_ms.x, range_ms.y, v.pace)


## The rules of D5, with the line of the vehicle from its place on its lane
## to the end of its next lane.
func _rules(v: _Vehicle) -> Array:
	var line := routes.line(v.edge, v.spread * routes.half_of(v.edge), v.s)
	if v.next >= 0:
		line.append_array(routes.line(v.next, v.spread * routes.half_of(v.next)))
	# The library takes a path as an Array of Vector2 only.
	return [[&"follow", 1.0, {"path": Array(line), "ahead": 6.0}],
			[&"cruise", 0.5, {"speed": _cruise_speed(v)}],
			[&"separation", 1.5, {"radius": 2.0 * VEHICLE_RADIUS + SEPARATION_GAP, "oncoming": false}],
			[&"dodge", 3.0, {"radius": DODGE_GAP, "horizon": DODGE_HORIZON, "brake": v.brake}]]


## D9: a vehicle near me that has me, or a vehicle that waits, in its line.
## With room at the side in its half of the road, it goes around (dodge);
## with no room, it stops behind. It sounds its horn one time when it has me
## in its line.
func _react(v: _Vehicle, pos: Vector2, player: Vector2, delta: float) -> void:
	var half := routes.half_of(v.edge)
	var line := v.spread * half
	var s := routes.along(v.edge, pos)
	var stop := INF
	var me_ahead := INF
	var my_radius := RIDING_RADIUS if _riding else PLAYER_RADIUS
	for other: Array in _waiting_near(player, my_radius):
		var at: Vector2 = other[0]
		var radius: float = other[1]
		if at.distance_squared_to(pos) > LOOK * LOOK or other[2] == v.id:
			continue
		var ahead := routes.along(v.edge, at) - s
		if ahead <= 0.0:
			continue
		var side := routes.side(v.edge, at)
		if absf(side - line) > VEHICLE_RADIUS + radius + PASS_GAP:
			continue
		if other[2] == PLAYER_ID:
			me_ahead = ahead
		var room := maxf(side - radius + half, half - side - radius)
		if room < 2.0 * VEHICLE_RADIUS + PASS_GAP:
			stop = minf(stop, ahead - radius - VEHICLE_RADIUS - STOP_GAP)
	v.stop_speed = sqrt(2.0 * BRAKING * maxf(stop, 0.0)) if stop != INF else INF
	_set_limit(v)
	if me_ahead < HORN_RANGE:
		v.wait += delta
		if v.wait >= HORN_WAIT and not v.honked:
			v.honked = true
			honked.emit(Vector3(pos.x, v.y_now, pos.y))
	else:
		v.wait = 0.0


## Me and the vehicles near me that wait: [pos, radius, id] each.
func _waiting_near(player: Vector2, my_radius: float) -> Array:
	if _waiting_list.is_empty():
		_waiting_list = [[player, my_radius, PLAYER_ID]]
		for k in _ids.size():
			var v: _Vehicle = _cars.get(_ids[k])
			if v != null and v.stop_speed != INF:
				var i := k * TownSim.PACKED
				_waiting_list.append([Vector2(_values[i], _values[i + 1]), VEHICLE_RADIUS, v.id])
	return _waiting_list


## Gives the boid of the vehicle its highest speed when it changes.
func _set_limit(v: _Vehicle) -> void:
	var limit := _max_speed(v)
	if absf(limit - v.limit) > 0.2 or (limit == 0.0) != (v.limit == 0.0):
		v.limit = limit
		sim.update(v.id, {"max_speed": limit})


## A new vehicle at the distance s of a lane. False when another vehicle or
## I am near that point.
func _add(edge: int, s: float, check_near := true) -> bool:
	var spread := rng.randf_range(-SPREAD, SPREAD)
	var d := routes.tangent_at(edge, s)
	var at := routes.point_at(edge, s) + Vector2(-d.y, d.x) * spread * routes.half_of(edge)
	if check_near and not sim.near(at, 4.0).is_empty():
		return false
	if _player != Vector3.INF and at.distance_to(Vector2(_player.x, _player.z)) < 15.0:
		return false
	var v := _Vehicle.new()
	v.id = _next_id
	_next_id += 1
	v.kind = maxi(0, TrafficView.VEHICLES.find(TrafficTable.pick_vehicle(table, rng.randf())))
	v.rider = rng.randi() % TrafficView.RIDERS.size()
	v.paint = Parked.pick_color(rng, TrafficView.VEHICLES[v.kind])
	v.spread = spread
	v.pace = rng.randf()
	v.edge = edge
	v.next = routes.pick_next(edge, rng.randf())
	v.s = s
	v.speed = _speed_of(v)
	v.brake = (routes.ends_at_junction(edge) and s > routes.length(edge) - NEAR_JUNCTION) \
			or (routes.starts_at_junction(edge) and s < NEAR_JUNCTION)
	v.y_now = routes.height_at(edge, s)
	v.y_last = v.y_now
	v.limit = _max_speed(v)
	v.h_now = d
	v.h_last = d
	var added: Variant = sim.add({"id": v.id, "pos": at, "vel": d * v.speed, "group": &"vehicle",
			"max_speed": v.limit, "max_force": 6.0, "perception": 12.0,
			"body": {"radius": VEHICLE_RADIUS}, "rules": _rules(v)})
	if added == null:
		return false
	_cars[v.id] = v
	return true


func _remove(v: _Vehicle) -> void:
	sim.remove(v.id)
	_cars.erase(v.id)
	removed += 1


func _clear() -> void:
	for id: int in _cars.keys():
		_remove(_cars[id])


## The lanes near the eye fill with the vehicles of the hour: each sample of
## a lane has a vehicle with the chance of its density. Past most(), the
## farthest go.
func _fill(center: Vector2) -> void:
	for id: int in _cars.keys():
		var v: _Vehicle = _cars[id]
		if v.render != Vector3.INF and Vector2(v.render.x, v.render.z).distance_to(center) > RADIUS:
			_remove(v)
	var room := most() - _cars.size()
	var chosen: Array = []
	for sample: Array in routes.samples_in(center, 0.0, RADIUS):
		var e := int(sample[0])
		if rng.randf() < _density[e] * TrafficRoutes.SAMPLE_M:
			chosen.append([routes.point_at(e, float(sample[1])).distance_squared_to(center), e, float(sample[1])])
	chosen.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for c: Array in chosen:
		if room <= 0:
			break
		if _add(int(c[1]), float(c[2])):
			room -= 1


## One new vehicle out of my sight (D4).
func _spawn(center: Vector2, look: Vector2) -> void:
	if _ring.is_empty():
		return
	var total := _ring_weights[_ring_weights.size() - 1]
	if total <= 0.0:
		return
	var cos_half := cos(deg_to_rad(VIEW_HALF_DEG))
	for attempt in 6:
		var k := _ring_weights.bsearch(rng.randf() * total, false)
		k = clampi(k, 0, _ring.size() - 1)
		var e := int(_ring[k][0])
		var s := float(_ring[k][1])
		var to := routes.point_at(e, s) - center
		var d := to.length()
		var hidden := d >= SPAWN_MIN or (look != Vector2.ZERO and to.dot(look) < cos_half * d)
		if hidden and _add(e, s):
			return


## The samples where a vehicle can come, with the density of their lanes.
func _refresh_ring(center: Vector2) -> void:
	_refresh_density()
	if _ring_center != Vector2.INF and _ring_center.distance_to(center) < 20.0 and _ring_key == _density_key:
		return
	_ring_center = center
	_ring_key = _density_key
	_ring = routes.samples_in(center, SPAWN_HIDDEN, RADIUS)
	_ring_weights.resize(_ring.size())
	var sum := 0.0
	for k in _ring.size():
		sum += _density[int(_ring[k][0])]
		_ring_weights[k] = sum
	_target = target(Vector3(center.x, 0.0, center.y))


## The vehicles on each meter of each lane at this minute, with the switch.
func _refresh_density() -> void:
	var key := "%d/%s/%s" % [int(minute), level, preset]
	if key == _density_key:
		return
	_density_key = key
	var scale: float = LEVELS.get(level, 1.0)
	_density.resize(routes.edges.size())
	for e in routes.edges.size():
		var edge: Dictionary = routes.edges[e]
		var per_minute := TrafficTable.rate(table, edge.type, edge.hem, edge.name, minute)
		var speeds := TrafficTable.speed_range(table, edge.hem)
		var mean := (speeds.x + speeds.y) / 2.0
		_density[e] = per_minute / 60.0 / mean * scale if mean > 0.0 else 0.0


func _update_player_boid() -> void:
	if _player == Vector3.INF:
		return
	var pos := Vector2(_player.x, _player.z)
	var vel := Vector2(_player_vel.x, _player_vel.z)
	var radius := RIDING_RADIUS if _riding else PLAYER_RADIUS
	if sim.lookup(PLAYER_ID) == null:
		sim.add({"id": PLAYER_ID, "pos": pos, "vel": vel, "group": &"player", "tick": &"manual",
				"body": {"radius": radius, "blocked": true}})
	else:
		sim.update(PLAYER_ID, {"pos": pos, "vel": vel, "body": {"radius": radius, "blocked": true}})


# --- The view and the bodies -------------------------------------------------

func _show(eye: Vector3) -> void:
	_list.clear()
	var near: Array = []
	var now := sim.time
	for k in _ids.size():
		var id: int = _ids[k]
		var v: _Vehicle = _cars.get(id)
		if v == null:
			continue
		var i := k * TownSim.PACKED
		var alpha := clampf((now - _values[i + 6]) / TICK, 0.0, 1.0)
		var p := Vector2(_values[i + 4], _values[i + 5]).lerp(Vector2(_values[i], _values[i + 1]), alpha)
		var y := lerpf(v.y_last, v.y_now, alpha)
		var h := v.h_last.slerp(v.h_now, alpha) if v.h_last.dot(v.h_now) > -0.99 else v.h_now
		var at := Transform3D(Basis.looking_at(-Vector3(h.x, 0.0, h.y), Vector3.UP), Vector3(p.x, y, p.y))
		var d := eye.distance_to(at.origin)
		if d < WHEEL_RANGE and v.render != Vector3.INF and view != null and view.built:
			v.wheel = fmod(v.wheel + rad_to_deg(v.render.distance_to(at.origin) / view.wheel_radius(v.kind)), 360.0)
		v.render = at.origin
		_list.append({"kind": v.kind, "rider": v.rider, "paint": v.paint, "at": at, "wheel": v.wheel})
		if d < BODY_RANGE:
			near.append([d, at])
	if view != null and view.built:
		view.show_vehicles(_list, eye, preset)
	_set_bodies(near)


func _set_bodies(near: Array) -> void:
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_body_count = mini(near.size(), BODIES)
	while _bodies.size() < _body_count:
		var body := AnimatableBody3D.new()
		body.name = "Body%d" % _bodies.size()
		body.sync_to_physics = false
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = BODY_SIZE
		shape.shape = box
		shape.position = Vector3(0.0, BODY_SIZE.y / 2.0, 0.0)
		body.add_child(shape)
		add_child(body)
		_bodies.append(body)
	for k in _bodies.size():
		var body := _bodies[k]
		if k < _body_count:
			body.collision_layer = Layers.MOVING
			body.global_transform = near[k][1]
		else:
			body.collision_layer = 0
