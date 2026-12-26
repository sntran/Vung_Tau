extends GutTest
## PT-98 (plan 0032, report 0035; plan 0037, step 2): the turn of the ride near Bãi Trước, from Quang Trung to the left
## into Nguyễn Trãi, across the road of Quang Trung to the north.

const Ride := preload("res://playtests/traffic_ride_bai_truoc.gd")
const Line := preload("res://playtests/traffic_ride.gd")
## The rides [frame, seed]: some of my probe of 780 rides (seeds 1 to 260, frames of 0.2 s, 0.27 s, and 0.33 s). In 4 of the
## 780, I rode into a vehicle that stood on the wrong half of Nguyễn Trãi. In CI run 51906386784, PT-98 had the same bump at
## 3.7 km/h. The rider here is not the same in each step, so the test also looks at the place of each vehicle.
const RIDES := [[0.27, 40], [0.27, 78], [0.2, 159], [0.2, 217], [0.27, 1], [0.27, 2]]
## The start of the ride before the corner, and its end after the corner (m).
const BEFORE_M := 40.0
const AFTER_M := 45.0
const STEP := 1.0 / 60.0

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


## The way of PT-98: on the left side of Quang Trung, and then in the right lane of Nguyễn Trãi.
func _way() -> PackedVector3Array:
	var south := _points(Ride.QUANG_TRUNG_SOUTH)
	var into := _points(Ride.NGUYEN_TRAI)
	into.reverse()
	var corner := PlaytestDriver.route_distance(south, into[0])
	var left := Line._offset(south, Ride.LEFT_EDGE - _width(Ride.QUANG_TRUNG_SOUTH) / 2.0)
	var way: PackedVector3Array = Ride._side_to_side(south, left, left, corner - BEFORE_M, 1.0, corner)
	way.append_array(Line._offset(into, _width(Ride.NGUYEN_TRAI) / 4.0))
	return way


func test_i_turn_into_nguyen_trai_and_no_body_touches_my_scooter() -> void:
	var way := _way()
	var least := [INF, ""]
	var over := [INF, ""]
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
		for k in 20:
			t.update(me + Vector3.UP * 1.6, f, frame)
		var want := 0.0
		var time := 0.0
		while s < BEFORE_M + AFTER_M - 1.0 and time < 120.0:
			time += frame
			# My hand acts one frame after my eye, as in the play test.
			var now := want
			var bodies := t.vehicles()
			want = minf(Ride.RIDE_KMH / 3.6, _most_speed(way, s, me, f, speed, bodies))
			want = minf(want, sqrt(3.0 / maxf(PlaytestDriver._route_bend(way, s, s + 25.0), 0.001)))
			for k in int(round(frame / STEP)):
				if speed < now:
					speed = minf(speed + ScooterMotion.ACCELERATION * STEP, now)
				else:
					var slows: float = ScooterMotion.BRAKE if now < 0.1 or speed > now + 3.0 else 1.5
					speed = maxf(speed - slows * STEP, now)
				s += speed * STEP
				me = PlaytestDriver.route_point(way, s)
				f = (PlaytestDriver.route_point(way, s + 2.0) - PlaytestDriver.route_point(way, s - 1.0)).normalized()
				for v: Dictionary in bodies:
					var gap := _gap(me, f, v)
					if gap < float(least[0]):
						least = [gap, "vehicle %d at %s, me at %s, %.1f m/s, frame %.2f s, seed %d" % [v.id, v.pos, me, speed, frame, ride[1]]]
			t.set_player(me, f * speed, true, f)
			t.update(me + Vector3.UP * 1.6, f, frame)
			t.sim.finish()
			for v: Traffic._Vehicle in t._cars.values():
				if v.next >= 0 and routes.name_of(v.edge) == "Nguyễn Trãi" and routes.ends_at_junction(v.edge) \
						and v.s > routes.length(v.edge) - 6.0 and v.place != INF:
					var past := v.place + routes.half_of(v.edge)
					if past < float(over[0]):
						over = [past, "vehicle %d at %s, seed %d" % [v.id, v.at, ride[1]]]
		assert_lt(time, 120.0, "the ride comes to its end")
		t.close()
	gut.p("the turn into Nguyễn Trãi: the least gap %.2f m (%s); a vehicle at the junction %.2f m over the middle (%s)" % [
			least[0], least[1], -float(over[0]), over[1]])
	assert_gte(float(least[0]), 0.0, "no body touches my scooter: %.2f m, %s" % least)
	assert_gt(float(over[0]), -0.6, "a vehicle at the junction stays on its side of the road: %s" % over[1])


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
