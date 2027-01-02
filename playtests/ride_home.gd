extends RefCounted
# PT-108 ride_home (plan 0037 and plan 0038, "How to check"): the way that I ride after each
# step, at 07:00, 14:00, 17:00, and 20:00: Lê Lợi, Ba Cu, Trương Công Định, Quang Trung, Hạ Long,
# Cầu Đá, Thùy Vân, and a hẻm. In each street I ride, and take a picture from the scooter.
# In the last street of a phase I stop, get off, walk to the curb, look along the street,
# and cross it on foot. The pictures go beside the real photos (tools/look/street_look.py).
# Checks: each ride comes to its end, no bump into a building, and I come to the other side.
# CI runs it at 17:00. For another hour: PLAYTEST_ARGS="--start-time=07:00" tools/playtest.sh ride_home
# sizes: 1280x720
# phase: --world=vung_tau --start=bai_truoc --start-time=17:00 --quality=low --shade=on --ride --streets=le_loi,quang_trung
# phase: --world=vung_tau --start=bai_truoc --start-time=17:00 --quality=low --shade=on --ride --streets=hem,ba_cu
# phase: --world=vung_tau --start=bai_truoc --start-time=17:00 --quality=low --shade=on --ride --streets=ha_long,cau_da
# phase: --world=vung_tau --start=bai_truoc --start-time=17:00 --quality=low --shade=on --ride --streets=thuy_van
# phase: --world=vung_tau --start=bai_truoc --start-time=17:00 --quality=low --shade=on --ride --streets=truong_cong_dinh

const TownRide := preload("res://playtests/town_ride.gd")
const TrafficRide := preload("res://playtests/traffic_ride.gd")
const Rider := preload("res://scripts/playtest_rider.gd")
## id -> the points of the way (as in data/geo/town_ride.json), and "hem".
const STREETS := {
	"le_loi": [["Lê Lợi", 33, -960], ["Lê Lợi", 90, -1500]],
	"quang_trung": [["Quang Trung", 88, 120], ["Quang Trung", -35, -272]],
	"ba_cu": [["Ba Cu", 205, -620], ["Ba Cu", 426, -761]],
	"truong_cong_dinh": [["Trương Công Định", 1205, -1290], ["Trương Công Định", 1449, -1814]],
	"ha_long": [["Hạ Long", 300, 1000], ["Hạ Long", 700, 1300]],
	"cau_da": [["Hạ Long", 60, 220], ["Hạ Long", -190, 420]],
	"thuy_van": [["Thùy Vân", 2500, -250], ["Thùy Vân", 2260, 87]],
	"hem": [["Hẻm 30 Nguyễn Kim", 877, -1246], ["Hẻm 167 Ba Cu", 637, -1044]],
}
const RIDE_M := 75.0
const PICTURE_M := 45.0
const KMH := 26.0
const HEM_KMH := 15.0
## A ride takes at most this time (s).
const RIDE_S := 60.0
## On Thùy Vân at 17:00 I can wait longer where Lê Hồng Phong meets it (CI run 52343040061, 2026-12-28).
const THUY_VAN_RIDE_S := 100.0


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	var streets: PackedStringArray = GameState.arg_value("streets").split(",", false)
	for i in streets.size():
		var id := streets[i]
		var hem := id == "hem"
		var route := TownRide.route_of(w, STREETS[id], hem)
		var end := minf(PlaytestDriver.route_length(route) - 4.0, RIDE_M)
		if not d.expect(end > PICTURE_M, "%s: a way of more than %.0f m: %.0f m" % [id, PICTURE_M, end]):
			continue
		w.town.prepare_at(route[0], TownField.range_end)
		var next := PlaytestDriver.route_point(route, 6.0)
		await d.start_at(route[0], rad_to_deg(atan2(-(next - route[0]).x, -(next - route[0]).z)))
		await d.wait_ground(120.0)
		await d.wait_seconds(1.0)
		var player: Player = d.main().player
		var bumps: Array[String] = []
		var body := RegEx.create_from_string(TownRide.VEHICLE_BODY)
		var on_bump := func() -> void:
			if body.search(player.hit_note) == null:
				bumps.append("(%.1f, %.1f): %s" % [player.ride_middle().x, player.ride_middle().z, player.hit_note])
		player.bumped.connect(on_bump)
		var kmh := HEM_KMH if hem else KMH
		var most_s := THUY_VAN_RIDE_S if id == "thuy_van" else RIDE_S
		var rider: Object = Rider.new(w, player, route, kmh)
		var ok := await d.ride_along(route, PICTURE_M, kmh, Callable(), false, most_s, Callable(), "%s_ride" % id, false, rider.speed, rider.aside)
		d.expect_not_flat("%s_ride" % id)
		ok = ok and await d.ride_along(route, end, kmh, Callable(), true, most_s, Callable(), "", false, rider.speed, rider.aside)
		player.bumped.disconnect(on_bump)
		if not d.expect(ok, "%s: I ride %.0f m" % [id, end]):
			var people: Array = w.traffic._step_people.filter(func(one: Array) -> bool:
				return (one[0] as Vector2).distance_to(Vector2(player.global_position.x, player.global_position.z)) < 20.0)
			d.step("near me at (%.1f, %.1f): %s; %s; people on the road: %s" % [player.ride_middle().x, player.ride_middle().z, rider.near_me(), rider.why, people])
			for line in rider.trace:
				d.step("  " + line)
		d.expect(bumps.is_empty(), "%s: no bump into a building or another thing: %s" % [id, bumps])
		# Not on Thùy Vân: the queue before the junction starts and stops beside me, and the crossing took up to 220 s (2026-12-28).
		if ok and i == streets.size() - 1 and id != "thuy_van":
			await _on_foot(d, id)


## I stop, get off, walk to the curb, look along the street, and cross it.
func _on_foot(d: PlaytestDriver, id: String) -> void:
	await d.wait_until_game(func() -> bool: return d.state().speed_kmh < 0.5, 6.0, "the scooter stands")
	var tapped := await d.tap_id("action")
	await d.wait_seconds(1.2)
	if not d.expect(tapped and not d.state().riding, "%s: I get off the scooter" % id):
		return
	var w := d.world()
	# My scooter stands beside me, in my way to the curb and across the street: I walk past its front first. CI run 52112166395,
	# 2026-12-27: it stood in the middle of Ba Cu, and I walked against its side.
	var me: Vector3 = d.state().player
	var front := Basis(Vector3.UP, deg_to_rad(d.state().yaw)) * Vector3(0.0, 0.0, -1.0)
	await d.stick_along(PackedVector3Array([me, me + front * 3.2]), 3.2, Callable(), 12.0, true)
	me = d.state().player
	# The nearest point of the middle of the street, and the direction across it.
	var best := INF
	var road := {}
	var middle := Vector3.ZERO
	var along := Vector3.ZERO
	for one: Dictionary in w.data.roads:
		if one.name != STREETS[id][0][0]:
			continue
		for k in one.points.size() - 1:
			var a := Vector3(one.points[k][0], 0.0, one.points[k][2])
			var b := Vector3(one.points[k + 1][0], 0.0, one.points[k + 1][2])
			var p := Geometry3D.get_closest_point_to_segment(Vector3(me.x, 0.0, me.z), a, b)
			var far := p.distance_to(Vector3(me.x, 0.0, me.z))
			if far < best:
				best = far
				middle = p
				road = one
				along = (b - a).normalized()
	var out := (Vector3(me.x, 0.0, me.z) - middle)
	out = (along.cross(Vector3.UP) * signf(out.dot(along.cross(Vector3.UP)))).normalized()
	var half := float(road.width) / 2.0
	var near := middle + out * (half - 0.8)
	var far_side := middle - out * (half - 0.8)
	await d.stick_along(PackedVector3Array([Vector3(me.x, me.y, me.z), Vector3(near.x, me.y, near.z)]), Vector2(near.x - me.x, near.z - me.z).length(),
			Callable(), 12.0, true)
	for side: float in [1.0, -1.0]:
		await d.look_at_point(Vector3(near.x, me.y + 1.6, near.z) + along * side * 20.0 - out * 5.0, 4.0, 60.0)
		await d.screenshot("%s_curb_%d" % [id, 1 if side > 0.0 else 2])
	var width := near.distance_to(far_side)
	var start: Vector3 = d.state().player
	# A car stops in front of me: I walk around it.
	var around := func(way: PackedVector3Array, at: Vector3) -> Vector3: return Rider.walk_target(w, way, at)
	var crossed := await d.stick_along(PackedVector3Array([start, Vector3(far_side.x, me.y, far_side.z)]), Vector2(start.x - far_side.x, start.z - far_side.z).length(),
			Callable(), 12.0, true, 3.0, false, around)
	d.expect(crossed, "%s: I cross the street of %.1f m on foot: I am at %s" % [id, width, d.state().player])
	await d.look_at_point(Vector3(near.x, me.y + 1.6, near.z) + along * 14.0, 4.0, 60.0)
	await d.screenshot("%s_other_side" % id)
