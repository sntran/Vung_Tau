extends GutTest
## A knot of riders opens (Test 52887134770, PT-108 run 4, 2026-12-31: I stood for more than 100 s on Thùy Vân). A parked van takes a
## part of the road, and two groups of riders stand face to face from curb to curb. The riders at the back turn round
## (Traffic._leaves_a_knot()).

const FILE := "res://tests/data/traffic/knot_thuy_van.json"
const DT := 0.25
const SIZE := Vector2(0.7, 1.9)
## I stand in the knot for this time, and it grows (s). Then I want to go WAY_M farther (m).
const STAND_S := 30.0
const WAY_M := 14.0
const MOST_S := 90.0

var way: Array[Vector2] = []
## How far each rider who turns round has turned (rad), its last heading, and the most of all.
var turned := {}
var heading_of := {}
var most_turn := 0.0


func test_a_knot_of_riders_opens() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var routes := TrafficRoutes.load_file()
	var ways := WideWays.load_file()
	var standing := Standing.load_file()
	for p: Array in data.way:
		way.append(Vector2(p[0], p[1]))
	while routes.warm(Vector2(data.me[0], data.me[1]), 70.0):
		pass
	var times: Array = []
	var sum := 0.0
	for seed_now in [1, 2, 3, 4, 5, 6]:
		var t := Traffic.new()
		add_child_autofree(t)
		t.setup(routes, Content.traffic, {"seed": seed_now, "view": false, "ways": ways, "standing": standing})
		t.minute = 1020.0
		t.level = "town"
		t.preset = "high"
		_fill(t, data.cars)
		var found := _ride(t, Vector2(data.me[0], data.me[1]), Vector2(data.me[2], data.me[3]))
		times.append(found)
		sum += found
		t.free()
		turned.clear()
		heading_of.clear()
	gut.p("KNOT %s s, the sum %.1f s" % [times, sum])
	gut.p("the longest turn: %.0f degrees" % rad_to_deg(most_turn))
	assert_lt(sum, 100.0, "I come out of the knot (before: 414 s)")
	assert_between(rad_to_deg(most_turn), 90.0, 250.0, "a rider turns round, and does not go in a circle")


## How long I need for my way, after I stood in the knot (s).
func _ride(t: Traffic, me: Vector2, heading: Vector2) -> float:
	t.update(Vector3(me.x, 3.0, me.y), Vector3(heading.x, 0.0, heading.y), 0.0)
	var start := _along(me)
	for i in int((STAND_S + MOST_S) / DT):
		var before := me
		if i * DT >= STAND_S:
			var next := _my_step(t, me, heading)
			me = next[0]
			heading = next[1]
		var vel := (me - before) / DT
		var at := Vector3(me.x, 3.0, me.y)
		t.set_player(at, Vector3(vel.x, 0.0, vel.y), true, Vector3(heading.x, 0.0, heading.y))
		t.update(at, Vector3(heading.x, 0.0, heading.y), DT)
		t.sim.finish()
		_look_at_turns(t)
		if _along(me) - start > WAY_M:
			return i * DT - STAND_S
	return MOST_S


## My picture of the knot, 2026-12-31: a rider who already faced the other direction turned a full circle.
func _look_at_turns(t: Traffic) -> void:
	for v: Traffic._Vehicle in t._cars.values():
		if v.round_s <= 0.0:
			turned.erase(v.id)
		else:
			turned[v.id] = float(turned.get(v.id, 0.0)) + absf(v.h_now.angle_to(heading_of.get(v.id, v.h_now)))
			most_turn = maxf(most_turn, turned[v.id])
		heading_of[v.id] = v.h_now


## How far a place is along my way (m).
func _along(p: Vector2) -> float:
	var best := INF
	var at := 0.0
	var gone := 0.0
	for i in way.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, way[i], way[i + 1])
		if q.distance_squared_to(p) < best:
			best = q.distance_squared_to(p)
			at = gone + way[i].distance_to(q)
		gone += way[i].distance_to(way[i + 1])
	return at


func _point(far: float) -> Vector2:
	for i in way.size() - 1:
		var long := way[i].distance_to(way[i + 1])
		if far <= long:
			return way[i].lerp(way[i + 1], far / long)
		far -= long
	return way[-1]


## I go to a point 3 m farther on my way. When a vehicle is there, I look up to 60 degrees to the sides, as a person does.
func _my_step(t: Traffic, me: Vector2, heading: Vector2) -> Array:
	var to := me.direction_to(_point(_along(me) + 3.0))
	for aside: float in [0.0, 0.25, -0.25, 0.5, -0.5, 0.8, -0.8, 1.05, -1.05]:
		var look := to.rotated(aside)
		if absf(heading.angle_to(look)) > 0.8:
			continue
		for speed: float in [3.0, 1.0]:
			if _is_free(t, me, me + look * (speed * DT + 0.25), look):
				return [me + look * speed * DT, look]
	return [me, heading]


func _is_free(t: Traffic, me: Vector2, there: Vector2, look: Vector2) -> bool:
	for list: Dictionary in [t._cars, t._still]:
		for v: Traffic._Vehicle in list.values():
			if v.at != Vector2.INF and v.at.distance_squared_to(me) < 49.0 \
					and WideVehicle.box_gap(there, look, SIZE, v.at + v.vel * DT, v.h_now, Vector2(v.size.x, v.size.z)) < 0.12:
				return false
	return true


## Each vehicle of the record comes to its lane, and then to its place.
func _fill(t: Traffic, cars: Array) -> void:
	for c: Array in cars:
		if c[9] == 1.0:
			t._forced = int(c[0])
			t._forced_goods = -1
			t._add(int(c[5]), c[6], false, -1, 0.0)
	var far := 0.0
	for c: Array in cars:
		if c[9] == 1.0:
			continue
		t._forced = int(c[0])
		t._forced_with = -1
		var before := t._next_id
		t._add(int(c[5]), c[6], false, int(c[7]), c[8])
		while t._next_id == before and far < 600.0:
			far += 3.0
			t._add(int(c[7]), fmod(far, 90.0), false, -1, 0.0)
		if t._next_id == before:
			continue
		var v: Traffic._Vehicle = t._cars[t._next_id - 1]
		v.edge = int(c[5])
		v.s = c[6]
		v.next = int(c[7])
		v.turns_next = v.next >= 0 and t._turns(v.edge, v.next)
		v.spread = c[8]
		v.at = Vector2(c[1], c[2])
		v.h_now = Vector2(c[3], c[4]).normalized()
		v.h_last = v.h_now
		v.h_show = v.h_now
		v.vel = Vector2.ZERO
		v.render = Vector3(v.at.x, 3.0, v.at.y)
		var boid: BoidsBoid = t._new_ones[-1][1]
		boid.pos = v.at
		boid.vel = v.h_now * 0.05
	t._forced = -1
	t._forced_with = -2
	t._forced_goods = -2
