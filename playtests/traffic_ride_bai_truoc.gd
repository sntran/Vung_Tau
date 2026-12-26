extends RefCounted
# PT-98 traffic_ride_bai_truoc (report 0035, audit 5): the ride near Bãi Trước
# with the traffic, as a careful person rides: at RIDE_KMH, on the right side of
# each road, with the brake. PT-80 rides there with no traffic and at the top
# speed; PT-91 rides on Ba Cu.
# Each of the five runs starts on the scooter of the start bai_truoc (--ride):
# 1. South on Quang Trung, in its right half and then on its left side, then the
#    left turn across the other road of Quang Trung into Nguyễn Trãi, and
#    INTO_NGUYEN_TRAI m on it.
# 2. A setup step puts the scooter back on Quang Trung, past the corner, at a
#    time when no vehicle is near that place. Then Quang Trung to its south end,
#    and Hạ Long to its junction at Cầu Đá, where the scooter stops.
# The rider looks at the vehicles ahead (_most_speed()): when one is in the way,
# or comes into it in the next LOOK_S s, the rider slows, with the brake when
# the engine does not slow the scooter enough, and stops before it. When the
# rider goes to the side, the rider also looks back, as a person does: with no
# look back, a vehicle that passed on the left was sometimes in the way.
# Checks: no bump, the scooter comes to the end of the two rides, and vehicles
# come near it. The least gap to a vehicle is in the record, with the frames
# before a gap of less than 0 (as in the ride of PT-91).
# sizes: 1280x720
# phase: --world=vung_tau --start=bai_truoc --start-time=17:00 --quality=low --ride
# phase: --world=vung_tau --start=bai_truoc --start-time=17:05 --quality=low --ride
# phase: --world=vung_tau --start=bai_truoc --start-time=17:10 --quality=low --ride
# phase: --world=vung_tau --start=bai_truoc --start-time=17:15 --quality=low --ride
# phase: --world=vung_tau --start=bai_truoc --start-time=17:20 --quality=low --ride

const TrafficRide := preload("res://playtests/traffic_ride.gd")

## OSM ways: the road of Quang Trung to the south, Nguyễn Trãi, the one-way road
## of Hạ Long to the west, and its last part, with two ways, to Cầu Đá.
const QUANG_TRUNG_SOUTH := 1558591261
const NGUYEN_TRAI := 35923646
const HA_LONG := 200554629
const HA_LONG_TWO_WAYS := 1423071603
const RIDE_KMH := 30.0
## Before the turn to the left the rider goes from the right half of Quang Trung
## (one way) to its left side, LEFT_EDGE m from its edge, in LEFT_IN m: when no
## vehicle is beside or behind on the left, at the latest LEFT_FROM m before the
## corner.
const LEFT_EDGE := 1.6
const LEFT_IN := 35.0
const LEFT_FROM := 50.0
## The turn into Nguyễn Trãi starts this far before its line (m).
const TURN_FROM := 8.0
const INTO_NGUYEN_TRAI := 60.0
## The second ride starts this far past the corner (m), or at most PLACES m after
## that: where no vehicle is nearer than FREE_BEHIND m behind, FREE_AHEAD m ahead,
## and FREE_BESIDE m to the sides.
const PAST_CORNER := 20.0
const PLACES := 80
const FREE_BEHIND := 20.0
const FREE_AHEAD := 12.0
const FREE_BESIDE := 4.0
## The rider looks this far ahead (s), in steps of LOOK_STEP s.
const LOOK_S := 3.0
const LOOK_STEP := 0.25
## A vehicle that comes nearer than this to the middle of my scooter is in the
## way (m), and I stop this far before that point (m).
const IN_WAY := 1.7
const STOP_BEFORE := 3.5
const ASIDE := 0.8
const IN_WAY_BACK := 1.3
## A rider who goes slower than STANDS m/s and is PAST_ONE m or more from my line is not in the way.
const STANDS := 0.3
const PAST_ONE := 1.15
## A vehicle with its rear at most this far before my front is just before me (m).
const CLOSE := 2.0
## The brake of a calm rider (m/s²).
const SLOW := 3.0
## A vehicle within this distance of me is near (m).
const NEAR_M := 15.0
## The frames in the record of a touch.
const ROWS := 12
## The free place on the left before I go there (m).
const LEFT_BEHIND := 18.0
const LEFT_AHEAD := 6.0

var _ride := TrafficRide.new()


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	if not d.expect(w.traffic != null, "the world has the traffic"):
		return
	if not d.expect(d.state().riding, "the game starts on the scooter of the start (--ride)"):
		return
	if not await d.wait_until(func() -> bool: return w.traffic.view.built, 60.0, "the models of the traffic"):
		return
	var player: Player = d.main().player
	var south := _line(w, QUANG_TRUNG_SOUTH)
	var nguyen_trai := _line(w, NGUYEN_TRAI)
	nguyen_trai.reverse()
	var record := {"bumps": [], "near": {}, "braked": 0, "waits": 0, "top": 0.0, "touch": {"least": INF, "where": [], "count": 0},
			"rows": [], "touches": []}
	var on_bump := func() -> void:
		record.bumps.append(TrafficRide._nearest(w, player))
		d.step("the frames before a bump: " + " | ".join(PackedStringArray(record.rows)))
	player.bumped.connect(on_bump)

	# 1. Quang Trung and the turn into Nguyễn Trãi.
	var corner := PlaytestDriver.route_distance(south, nguyen_trai[0])
	var half := _width(w, QUANG_TRUNG_SOUTH) / 2.0
	var right := TrafficRide._offset(south, half / 2.0)
	var left := TrafficRide._offset(south, LEFT_EDGE - half)
	var start := PlaytestDriver.route_distance(south, player.ride_middle())
	d.step("the start is %.0f m before the corner of Nguyễn Trãi" % (corner - start))
	var route := _side_to_side(south, right, right, start + 8.0, 1.0, corner)
	route.insert(0, player.ride_middle())
	var free_on_left := func() -> bool:
		return PlaytestDriver.route_distance(south, player.ride_middle()) > start + 15.0 and _is_free_on_left(w, player, right, left)
	await _go(d, w, player, route, PlaytestDriver.route_length(route) - (LEFT_FROM - TURN_FROM), record, free_on_left)
	var from_s := PlaytestDriver.route_distance(south, player.ride_middle())
	d.step("I go to the left side %.0f m before the corner" % (corner - from_s))
	route = _side_to_side(south, right, left, from_s, LEFT_IN, corner)
	var lane := TrafficRide._offset(nguyen_trai, _width(w, NGUYEN_TRAI) / 4.0)
	route.append_array(lane)
	var end := PlaytestDriver.route_distance(route, PlaytestDriver.route_point(lane, INTO_NGUYEN_TRAI))
	var ok := await _go(d, w, player, route, end, record)
	d.expect(ok, "I ride on Quang Trung and turn into Nguyễn Trãi: %.0f m" % end)
	await d.screenshot("nguyen_trai")

	# 2. Quang Trung to the south, and Hạ Long.
	route = PackedVector3Array()
	for at in range(ceili(corner + PAST_CORNER), floori(PlaytestDriver.route_length(right)), 4):
		route.append(PlaytestDriver.route_point(right, at))
	route.append_array(TrafficRide._offset(_line(w, HA_LONG), _width(w, HA_LONG) / 4.0))
	route.append_array(TrafficRide._offset(_line(w, HA_LONG_TWO_WAYS), _width(w, HA_LONG_TWO_WAYS) / 4.0))
	var place := {"at": -1.0}
	var found := func() -> bool:
		place.at = _free_place(w, route)
		return float(place.at) >= 0.0
	if not await d.wait_until(found, 60.0, "a place with no vehicle on Quang Trung"):
		return
	var from := PlaytestDriver.route_point(route, place.at)
	var next := PlaytestDriver.route_point(route, float(place.at) + 5.0)
	await d.start_at(from, rad_to_deg(atan2(-(next - from).x, -(next - from).z)))
	d.step("back on Quang Trung, %.0f m past the corner" % (PAST_CORNER + float(place.at)))
	end = PlaytestDriver.route_length(route) - 6.0
	ok = await _go(d, w, player, route, end, record)
	d.expect(ok, "I ride on Quang Trung and Hạ Long to Cầu Đá: %.0f m" % end)
	await d.screenshot("ha_long")

	player.bumped.disconnect(on_bump)
	d.step("the ride: %d bumps %s; the top speed %.1f km/h; %d vehicles came within %.0f m; %d frames with the brake, %d frames of a wait; the least gap %.2f m, %d frames with a touch %s" % [
			record.bumps.size(), record.bumps, record.top, record.near.size(), NEAR_M, record.braked, record.waits,
			record.touch.least, record.touch.count, record.touch.where])
	for row: String in record.touches:
		d.step("the frames before a touch: " + row)
	d.expect(record.bumps.is_empty(), "no bump on the ride near Bãi Trước: %s" % [record.bumps])
	d.expect(record.near.size() >= 1, "I ride in the traffic: %d vehicles came within %.0f m of me" % [record.near.size(), NEAR_M])


## The way along Quang Trung to the turn, from "from" m along its middle line: from
## the line "one" to the line "two" in the first "over" m.
static func _side_to_side(south: PackedVector3Array, one: PackedVector3Array, two: PackedVector3Array,
		from: float, over: float, corner: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for at in range(ceili(from), floori(corner - TURN_FROM), 4):
		var p := PlaytestDriver.route_point(south, at)
		var a := PlaytestDriver.route_point(one, PlaytestDriver.route_distance(one, p))
		var b := PlaytestDriver.route_point(two, PlaytestDriver.route_distance(two, p))
		out.append(a.lerp(b, smoothstep(from, from + over, at)))
	return out


## True when no vehicle is on the left of me: from LEFT_BEHIND m behind to
## LEFT_AHEAD m ahead, between the line of my lane and the left edge.
static func _is_free_on_left(w: VungTau, player: Player, right: PackedVector3Array, left: PackedVector3Array) -> bool:
	var me := player.ride_middle()
	var here := PlaytestDriver.route_distance(right, me)
	for v: Dictionary in w.traffic.vehicles():
		var at := PlaytestDriver.route_distance(right, v.pos)
		if at < here - LEFT_BEHIND or at > here + LEFT_AHEAD:
			continue
		var on_right := PlaytestDriver.route_point(right, at)
		var on_left := PlaytestDriver.route_point(left, PlaytestDriver.route_distance(left, v.pos))
		var across := Vector3(on_left.x - on_right.x, 0.0, on_left.z - on_right.z).normalized()
		var side := Vector3(v.pos.x - on_right.x, 0.0, v.pos.z - on_right.z).dot(across)
		if side > 0.8 and side < 9.0:
			return false
	return true


## Rides along the route to the distance "to", and stops there; or until "until".
func _go(d: PlaytestDriver, w: VungTau, player: Player, route: PackedVector3Array, to: float, record: Dictionary,
		until := Callable()) -> bool:
	var watch := func() -> void:
		var touches: int = record.touch.count
		_ride._touch(w, player, record.touch)
		_record(w, player, record, int(record.touch.count) > touches)
		record.top = maxf(float(record.top), d.state().speed_kmh)
		if player.move_input.y < -0.05:
			record.braked += 1
		var me := player.ride_middle()
		for v: Dictionary in w.traffic.vehicles():
			if Vector2(v.pos.x - me.x, v.pos.z - me.z).length() < NEAR_M:
				record.near[v.id] = true
	var most := func() -> float:
		var speed := minf(_most_speed(w, player, route), _speed_behind(w, player))
		if speed < 0.5:
			record.waits += 1
		return speed
	return await d.ride_along(route, to, RIDE_KMH, watch, not until.is_valid(), 90.0, until, "", false, most)


## Keeps the last ROWS frames: my scooter, and the vehicles within 6 m of it. At
## the first frame of a touch, they go to the record of the test.
func _record(w: VungTau, player: Player, record: Dictionary, touches: bool) -> void:
	var me := player.ride_middle()
	var f := player.ride.forward()
	var row := "%.2f s me (%.2f, %.2f) to (%.2f, %.2f) %.1f m/s" % [Playtest.frame_s, me.x, me.z, f.x, f.z,
			Vector2(player.velocity.x, player.velocity.z).length()]
	for v: Dictionary in w.traffic.vehicles():
		if Vector2(v.pos.x - me.x, v.pos.z - me.z).length() < 6.0:
			row += "; %d on %s %d (%.2f, %.2f) to (%.2f, %.2f) v (%.1f, %.1f)" % [
					v.id, v.name, v.edge, v.pos.x, v.pos.z, v.heading.x, v.heading.y, v.vel.x, v.vel.y]
	var rows: Array = record.rows
	rows.append(row)
	if rows.size() > ROWS:
		rows.pop_front()
	if touches and record.touches.size() < 3:
		record.touches.append(" | ".join(PackedStringArray(rows)))
		rows.clear()


## The most speed (m/s) with which I stop STOP_BEFORE m before the first point of
## my way where a vehicle ahead of me is in the way in the next LOOK_S s. I also
## look back when I go to the side: a vehicle that comes past me, with its line
## more than ASIDE m beside me now, and nearer than IN_WAY_BACK to me later.
static func _most_speed(w: VungTau, player: Player, route: PackedVector3Array, out := 0.0, passes := -1) -> float:
	var me := player.ride_middle()
	var forward: Vector3 = player.ride.forward()
	var here := PlaytestDriver.route_distance(route, me)
	var v := maxf(Vector2(player.velocity.x, player.velocity.z).length(), 3.0)
	var steps := roundi(LOOK_S / LOOK_STEP)
	var way := PackedVector2Array()
	for k in steps + 1:
		var p := PlaytestDriver.route_point(route, here + v * k * LOOK_STEP)
		if out > 0.0:
			# The rider goes past a vehicle, "out" m to the left of the route.
			var next := PlaytestDriver.route_point(route, here + v * k * LOOK_STEP + 1.0)
			p += Vector3(next.x - p.x, 0.0, next.z - p.z).normalized().cross(Vector3.DOWN) * out
		way.append(Vector2(p.x, p.z))
	var most := INF
	for other: Dictionary in w.traffic.vehicles():
		var rel: Vector3 = other.pos - me
		if rel.length() > 40.0 or int(other.id) == passes:
			continue
		var behind := rel.dot(forward) < Player.RIDE_LENGTH / 2.0
		if behind and absf(Vector2(rel.x, rel.z).cross((other.vel as Vector2).normalized())) < ASIDE:
			continue
		var at := Vector2(other.pos.x, other.pos.z)
		if not behind and (other.vel as Vector2).length() < STANDS and not other.get("wide", false):
			# A rider who stands beside my line, behind a parked car: I go on.
			var beside := INF
			for k in steps:
				beside = minf(beside, at.distance_to(Geometry2D.get_closest_point_to_segment(at, way[k], way[k + 1])))
			if beside > PAST_ONE:
				continue
		for k in steps + 1:
			if way[k].distance_to(at + (other.vel as Vector2) * k * LOOK_STEP) < (IN_WAY_BACK if behind else IN_WAY):
				most = minf(most, sqrt(2.0 * SLOW * maxf(v * k * LOOK_STEP - STOP_BEFORE, 0.0)))
				break
	return most


## Just behind a vehicle that goes on (CLOSE m), I go no faster than it. CI run 51992174877: one turned to the right in front of me
## at 3 m/s, I went on at 4.8 m/s because our ways did not cross yet, and I rode into its rear.
static func _speed_behind(w: VungTau, player: Player) -> float:
	var me := player.ride_middle()
	var forward := Vector2(player.ride.forward().x, player.ride.forward().z).normalized()
	var most := INF
	for other: Dictionary in w.traffic.vehicles():
		var rel := Vector2(other.pos.x - me.x, other.pos.z - me.z)
		var gap: float = rel.dot(forward) - (other.size.z + Player.RIDE_LENGTH) / 2.0
		var its := (other.vel as Vector2).dot(forward)
		if gap > -0.5 and gap < CLOSE and absf(rel.cross(forward)) < (other.size.x + Player.RIDE_RADIUS * 2.0) / 2.0 + 0.4 and its > STANDS:
			most = minf(most, maxf(its + minf(gap - 1.0, 0.0), 0.0))
	return most


## The first place of the route, up to PLACES m, where no vehicle is near (m along
## the route); -1 when there is none now.
static func _free_place(w: VungTau, route: PackedVector3Array) -> float:
	for at in range(0, PLACES, 5):
		var here := PlaytestDriver.route_point(route, at)
		var next := PlaytestDriver.route_point(route, at + 5.0)
		var along := Vector3(next.x - here.x, 0.0, next.z - here.z).normalized()
		var free := true
		for v: Dictionary in w.traffic.vehicles():
			var rel := (v.pos as Vector3) - here
			var a := rel.dot(along)
			if a > -FREE_BEHIND and a < FREE_AHEAD and absf(rel.dot(Vector3(-along.z, 0.0, along.x))) < FREE_BESIDE:
				free = false
				break
		if free:
			return at
	return -1.0


static func _line(w: VungTau, id: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for road: Dictionary in w.data.roads:
		if int(road.id) == id:
			for p: Array in road.points:
				out.append(Vector3(p[0], p[1], p[2]))
	return out


static func _width(w: VungTau, id: int) -> float:
	for road: Dictionary in w.data.roads:
		if int(road.id) == id:
			return GeoData.asphalt_of(road, 10.0)
	return 0.0
