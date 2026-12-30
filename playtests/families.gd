extends RefCounted
# PT-110 families. Plan 0038, R5 to R7: how many people ride on one scooter.
# Runs 1 and 2: at 07:00 and at 17:00 I stand on four streets and count the people on each scooter that comes near me. The
# shares are those of data/traffic.json ("riders"), and at these hours the children go to school and come home.
# Run 3: a picture of each kind of family and of each load from near, from the back and from the front.
# (tools/world/tests/test_bodies.py measures that no body goes through another one.)
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=07:00 --quality=high --renderer=compatibility --traffic=town --shade=off --part=count
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=high --renderer=compatibility --traffic=town --shade=off --part=count
# phase: --world=vung_tau --start=le_loi --start-time=14:00 --quality=low --traffic=off --shade=on --part=show

const PLACES := [["Ba Cu", Vector2(60, -560)], ["Trương Công Định", Vector2(838, -486)], ["Lê Hồng Phong", Vector2(1467, -1021)],
		["Thùy Vân", Vector2(2300, 40)]]
## On each street I count for at most this long (s), or until I saw this many scooters nearer than NEAR_M.
const COUNT_S := 22.0
const ENOUGH := 50
const NEAR_M := 110.0
## The picture waits so long for a scooter with two or more people in front of me (s).
const PICTURE_S := 6.0
## The most triangles of a scooter with its people near me on Low (plan 0038, section 7), for 3, 4, and 6 people.
const MOST := {3: 3900, 4: 4800, 6: 6500}
## The rows of the pictures: two or three scooters in each.
const SHOWS := [["wife", "friend"], ["mother", "schoolgirl"], ["boy", "girl"], ["boy and wife", "two children"],
		["girl in front and mother", "family of four"], ["family of six", "dog"], ["foam boxes", "eggs"], ["baskets", "sacks"],
		["balloons", "glass"], ["refrigerator"]]
const PAINTS := ["#8e2f2b", "#2f3f5a", "#6f8fa0"]


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(150.0)
	d.hold_clock()
	if GameState.arg_value("part") == "show":
		await _show(d, w)
	else:
		await _count(d, w)


func _count(d: PlaytestDriver, w: VungTau) -> void:
	var rows := WideModel.people_of(TrafficView.WITH)
	var seen := {}
	for place: Array in PLACES:
		var at := _curb(w, place[0], place[1])
		if not d.expect(at[0] != Vector3.ZERO, "%s has a place at the curb" % place[0]):
			continue
		# I stand at the curb and look at the vehicles that come, a little to the side of the road.
		var to_road := Vector2(-at[1].y, at[1].x)
		var view: Vector2 = (at[1] + to_road * 0.35).normalized()
		await d.start_at(at[0], rad_to_deg(atan2(-view.x, -view.y)))
		var here := {}
		var end := w.traffic.clock + COUNT_S
		while w.traffic.clock < end and here.size() < ENOUGH:
			await d.wait_frames(3)
			for v: Dictionary in w.traffic.vehicles():
				if not v.wide and (v.pos as Vector3).distance_to(at[0]) < NEAR_M:
					here["%s %d" % [place[0], v.id]] = int(v.with)
		end = w.traffic.clock + PICTURE_S
		while w.traffic.clock < end and not _a_family_is_near(w, rows, at[0], view):
			await d.wait_frames(1)
		await d.screenshot("%s_%s" % [GameState.arg_value("start-time").replace(":", ""), str(place[0]).to_lower().replace(" ", "_")])
		d.step("%s: %d scooters" % [place[0], here.size()])
		seen.merge(here)
	var by_count := {1: 0, 2: 0, 3: 0, 4: 0}
	var loads := 0
	var school := 0
	var strange := 0
	for with: int in seen.values():
		var row: Dictionary = rows[with] if with >= 0 else {}
		var persons := 1 + int(row.get("count", 0))
		if persons > 4:
			strange += 1
			continue
		by_count[persons] += 1
		loads += 1 if row.get("load", false) else 0
		school += 1 if row.get("school", false) else 0
	var all := float(seen.size())
	var want := {1: 0.70, 2: 0.22, 3: 0.05, 4: 0.03}
	d.step("%.0f scooters with 1, 2, 3, and 4 people: %s; %d with a load, %d with a school child" % [all, by_count, loads, school])
	if not d.expect(all >= 80.0, "I count at least 80 scooters"):
		return
	for persons: int in want:
		var share: float = by_count[persons] / all
		# The share of a random count of this size: four times its standard deviation.
		var free := 4.0 * sqrt(float(want[persons]) * (1.0 - float(want[persons])) / all)
		d.expect(absf(share - float(want[persons])) <= free, "%d on a scooter: %.0f %% (%.0f %% wanted)" % [persons, share * 100.0, float(want[persons]) * 100.0])
	d.expect(int(by_count[3]) + int(by_count[4]) > 0, "some scooters carry a family")
	d.expect(strange <= 1, "five or six on one scooter is a rare sight: %d" % strange)
	d.expect(school > 0, "children go to school with a parent")
	d.expect(loads > 0, "some scooters carry a large load")


## True when a scooter with two or more people is in front of me.
static func _a_family_is_near(w: VungTau, rows: Array, me: Vector3, view: Vector2) -> bool:
	for v: Dictionary in w.traffic.vehicles():
		var to := Vector2(v.pos.x - me.x, v.pos.z - me.z)
		if not v.wide and int(v.with) >= 0 and int(rows[int(v.with)].get("count", 0)) > 0 and to.length() > 5.0 and to.length() < 13.0 and \
				to.normalized().dot(view) > 0.88:
			return true
	return false


func _show(d: PlaytestDriver, w: VungTau) -> void:
	var rows := WideModel.people_of(TrafficView.WITH)
	var at := _curb(w, "Lê Lợi", Vector2(d.main().player.global_position.x, d.main().player.global_position.z))
	var f := Vector3(at[1].x, 0.0, at[1].y)
	var right := Vector3(-f.z, 0.0, f.x)
	# I stand in the road, and look along it.
	var a: Vector3 = at[0] + (right if w.road_at(at[0] + right * 3.0).get("name", "") == "Lê Lợi" else -right) * 3.0
	await d.start_at(a - f * 1.2, rad_to_deg(atan2(-f.x, -f.z)))
	await d.wait_seconds(3.0)
	var view := TrafficView.new()
	w.add_child(view)
	view.setup()
	var shown := {}
	for i in SHOWS.size():
		for turned in 2:
			var list: Array = []
			for k in SHOWS[i].size():
				var name: String = SHOWS[i][k]
				var with := -1
				for r in rows.size():
					if rows[r].name == name:
						with = r
				if not d.expect(with >= 0, "the scooters have \"%s\"" % name):
					continue
				shown[name] = true
				var p: Vector3 = a + f * (2.6 + 0.8 * k) + right * (-0.8 + 1.7 * k)
				p.y = w.ground_height(p.x, p.z)
				var h := (f + right * 0.45).normalized() if turned == 0 else (-f + right * 0.5).normalized()
				list.append({"kind": TrafficView.VEHICLES.find("dream_100"), "rider": 2 * k + (1 if name in ["mother", "girl in front and mother"] else 0),
						"paint": Color(PAINTS[k]), "goods": -1, "with": with, "at": Transform3D(Basis(Vector3.UP.cross(h), Vector3.UP, h), p), "wheel": 100.0 * k})
			for one: Dictionary in list:
				var row: Dictionary = rows[one.with]
				var persons := 1 + int(row.get("count", 0))
				if turned == 0 and MOST.has(persons) and not row.get("load", false):
					var triangles := view.triangles_of("low", one)
					d.expect(triangles <= MOST[persons], "%s: %d triangles near me on Low (at most %d)" % [row.name, triangles, MOST[persons]])
			for frame in 4:
				view.show_vehicles(list, d.viewport().get_camera_3d().global_position, "low", -1, 5)
				await d.wait_frames(1)
			var title := "%s_%s" % [str(SHOWS[i][0]).replace(" ", "_"), "back" if turned == 0 else "front"]
			await d.screenshot(title)
			d.expect_not_flat(title)
	for row: Dictionary in rows:
		d.expect(shown.has(row.name), "a picture shows \"%s\"" % row.name)
	view.queue_free()


## A place on the sidewalk of the street near a point, and the direction of the street.
func _curb(w: VungTau, street: String, near: Vector2) -> Array:
	var routes := w.traffic.routes
	var best := [INF, Vector3.ZERO, Vector2.ZERO]
	for sample: Array in routes.samples_in(near, 0.0, 250.0):
		var edge := int(sample[0])
		var s := float(sample[1])
		if routes.name_of(edge) != street or s < 15.0 or s > routes.length(edge) - 15.0:
			continue
		var p := routes.point_at(edge, s)
		if p.distance_to(near) < float(best[0]):
			var along := routes.tangent_at(edge, s)
			var me := p + Vector2(-along.y, along.x) * (routes.half_of(edge) + 0.7)
			best = [p.distance_to(near), Vector3(me.x, w.ground_height(me.x, me.y), me.y), -along]
	return [best[1], best[2]]
