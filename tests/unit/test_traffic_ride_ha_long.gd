extends GutTest
## PT-98 (plan 0037, step 5): the ride from Quang Trung into Hạ Long, past the turn into Trương Công Định.

const Ride := preload("res://playtests/traffic_ride_bai_truoc.gd")
const Line := preload("res://playtests/traffic_ride.gd")
## The rides [frame, seed]: some of my probe of 480 rides (seeds 1 to 240).
const RIDES := [[0.27, 61], [0.27, 1], [0.27, 21], [0.27, 41], [0.27, 143], [0.2, 61], [0.2, 143], [0.2, 101]]
## The length of the ride (m), and its start before the corner.
const LENGTH_M := 130.0
const BEFORE_M := 70.0

var data: GeoData
var routes: TrafficRoutes


func before_all() -> void:
	data = GeoData.open()
	routes = TrafficRoutes.load_file()


func _points(id: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for road: Dictionary in data.roads:
		if int(road.id) == id:
			for p: Array in road.points:
				out.append(Vector3(p[0], 0.0, p[2]))
	return out


func _width(id: int) -> float:
	for road: Dictionary in data.roads:
		if int(road.id) == id:
			return GeoData.asphalt_of(road, 10.0)
	return 0.0


## The way of the ride: the right lane of Quang Trung, and then the right lane of Hạ Long, with no kink where they meet.
func _way() -> PackedVector3Array:
	var south := _points(Ride.QUANG_TRUNG_SOUTH)
	var length := PlaytestDriver.route_length(south)
	var right := Line._offset(south, _width(Ride.QUANG_TRUNG_SOUTH) / 4.0)
	var way := PackedVector3Array()
	for at in range(floori(length - BEFORE_M), floori(length), 4):
		way.append(PlaytestDriver.route_point(right, at))
	way.append_array(Line._offset(_points(Ride.HA_LONG), _width(Ride.HA_LONG) / 4.0))
	# Each point is the middle of 9 points, 1 m apart.
	var points := PackedVector3Array()
	for at in range(0, int(minf(PlaytestDriver.route_length(way), 160.0))):
		points.append(PlaytestDriver.route_point(way, at))
	var smooth := PackedVector3Array()
	for i in points.size():
		var sum := Vector3.ZERO
		var n := mini(4, mini(i, points.size() - 1 - i))
		for k in range(i - n, i + n + 1):
			sum += points[k]
		smooth.append(sum / (2 * n + 1))
	return smooth


## I ride with the stream through the junction. No body touches me, and no rider who missed its turn comes back against the stream. CI run
## 52272449977: a rider on the right side of Quang Trung turned to the left into Trương Công Định, came 5 m past that street, turned round on
## one place in the stream of Hạ Long, and I rode into it at 9.7 km/h. With those rules, 1 of my 240 rides had a touch.
func test_i_ride_into_ha_long_and_no_rider_comes_back_from_a_missed_turn() -> void:
	const H := 1.0 / 60.0
	var way := _way()
	var least := [INF, ""]
	var missed := {}
	for ride: Array in RIDES:
		var frame: float = ride[0]
		var t := Traffic.new()
		add_child_autofree(t)
		assert_true(t.setup(routes, Content.traffic, {"seed": ride[1], "view": false}))
		t.minute = 17.0 * 60.0 + 10.0
		t.level = "town"
		t.preset = "low"
		var s := 1.0
		var speed := 0.0
		var me := PlaytestDriver.route_point(way, s)
		var f := (PlaytestDriver.route_point(way, s + 1.0) - me).normalized()
		t.set_player(me, Vector3.ZERO, true, f)
		for k in 30:
			t.update(me + Vector3.UP * 1.6, f, frame)
		var want := 0.0
		var time := 0.0
		while s < LENGTH_M and time < 90.0:
			time += frame
			# My hand acts one frame after my eye, as in the play test.
			var now := want
			var bodies := t.vehicles()
			var next := _next_places(t)
			want = minf(Ride.RIDE_KMH / 3.6, _most_speed(way, s, me, f, speed, bodies))
			want = minf(want, sqrt(3.0 / maxf(PlaytestDriver._route_bend(way, s, s + 25.0), 0.001)))
			var steps := int(round(frame / H))
			for k in steps:
				if speed < now:
					speed = minf(speed + ScooterMotion.ACCELERATION * H, now)
				else:
					var slows: float = ScooterMotion.BRAKE if now < 0.1 or speed > now + 3.0 else 1.5
					speed = maxf(speed - slows * H, now)
				s += speed * H
				me = PlaytestDriver.route_point(way, s)
				f = (PlaytestDriver.route_point(way, s + 2.0) - PlaytestDriver.route_point(way, s - 1.0)).normalized()
				for v: Dictionary in bodies:
					if (v.pos as Vector3).distance_to(me) > 8.0:
						continue
					if next.has(v.id):
						_move_body(v, next[v.id], float(k + 1) / steps, Vector2(me.x, me.z), Vector2(f.x, f.z))
					var gap := _gap(me, f, v)
					if gap < float(least[0]):
						least = [gap, "vehicle %d at %s, me at %s, %.1f m/s, frame %.2f s, seed %d" % [v.id, v.pos, me, speed, frame, ride[1]]]
			t.set_player(me, f * speed, true, f)
			t.update(me + Vector3.UP * 1.6, f, frame)
			t.sim.finish()
			for v: Traffic._Vehicle in t._cars.values():
				if v.wide == null and v.at != Vector2.INF and v.turned and v.s <= 0.0 and v.prev >= 0 and _is_past(v):
					missed["%d of seed %d" % [v.id, ride[1]]] = v.at
		assert_lt(time, 90.0, "the ride comes to its end")
		t.close()
	gut.p("%d rides into Hạ Long: the least gap %.2f m (%s); riders past their turn: %s" % [RIDES.size(), least[0], least[1], missed])
	assert_gte(float(least[0]), 0.0, "no body touches my scooter: %.2f m, %s" % least)
	assert_eq(missed.size(), 0, "a rider who missed its turn goes on")


## True when the rider went over the line of its next lane before the start of that lane, more than 1.5 m, and is more than 3 m from it.
func _is_past(v: Traffic._Vehicle) -> bool:
	var to := routes.tangent_at(v.edge, 0.0)
	var from := routes.tangent_at(v.prev, routes.length(v.prev))
	var past := (v.at - routes.point_at(v.edge, 0.0)).dot(from - to * from.dot(to)) / maxf(absf(from.cross(to)), 0.1)
	var goes_on := false
	for lane: int in routes.next_of(v.prev):
		goes_on = goes_on or lane != v.edge and absf(from.angle_to(routes.tangent_at(lane, 0.0))) < deg_to_rad(Traffic.TURN_DEG)
	return goes_on and past > 1.5 and v.at.distance_to(routes.point_at(v.edge, 0.0)) > 3.0


func _next_places(t: Traffic) -> Dictionary:
	t.sim.finish()
	var out := {}
	for k in t._ids.size():
		var v: Traffic._Vehicle = t._cars.get(t._ids[k])
		if v != null and v.render != Vector3.INF:
			var i := k * TownSim.PACKED
			out[v.id] = [v.render, Vector3(t._values[i], v.render.y, t._values[i + 1]), v.h_show, v.h_now]
	for id: int in t._cars:
		if not out.has(id):
			var v: Traffic._Vehicle = t._cars[id]
			out[id] = [v.render, v.render, v.h_show, v.h_show]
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


## The rider of PT-98 (Ride._most_speed()): the most speed with which I stop before a vehicle that comes into my way.
func _most_speed(way: PackedVector3Array, here: float, me: Vector3, forward: Vector3, speed: float, vehicles: Array) -> float:
	var v := maxf(speed, 3.0)
	var most := INF
	for other: Dictionary in vehicles:
		var rel := Vector3(other.pos.x - me.x, 0.0, other.pos.z - me.z)
		if rel.length() > 40.0:
			continue
		var behind := rel.dot(forward) < Player.RIDE_LENGTH / 2.0
		if behind and absf(Vector2(rel.x, rel.z).cross((other.vel as Vector2).normalized())) < Ride.ASIDE:
			continue
		for k in roundi(Ride.LOOK_S / Ride.LOOK_STEP) + 1:
			var p := PlaytestDriver.route_point(way, here + v * k * Ride.LOOK_STEP)
			var at := Vector2(other.pos.x, other.pos.z) + (other.vel as Vector2) * k * Ride.LOOK_STEP
			if Vector2(p.x, p.z).distance_to(at) < (Ride.IN_WAY_BACK if behind else Ride.IN_WAY):
				most = minf(most, sqrt(2.0 * Ride.SLOW * maxf(v * k * Ride.LOOK_STEP - Ride.STOP_BEFORE, 0.0)))
				break
	return most


## The gap between my scooter and the box of a vehicle (m).
func _gap(me: Vector3, forward: Vector3, v: Dictionary) -> float:
	if Vector2(v.pos.x - me.x, v.pos.z - me.z).length() > 6.0:
		return INF
	return Traffic.gap_to_box(Vector2(v.pos.x, v.pos.z), v.heading, Vector2(me.x, me.z), Vector2(forward.x, forward.z),
			Player.RIDE_LENGTH / 2.0 - Player.RIDE_RADIUS, Player.RIDE_RADIUS)[0]
