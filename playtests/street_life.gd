extends RefCounted
# PT-101 street_life (plan 0036, step 4, R11 to R13): the life of the streets of
# the town at 17:00 on Low, with the traffic. At places of data/geo/town_streets.json,
# from the eyes of a person at the side of the road: vehicles pass, people walk between
# the shops and the road, motorbikes stand at the shops, and the street has its
# poles and its lamps. No person is in a building, no person walks on the road (a person
# who crosses the street, plan 0038, R1, is a count of its own), and
# no vehicle touches a person (at most 1 in 100 looks).
# The draw calls and the triangles stay in the budget of Low, and the people and
# the motorbikes take less than 1 ms of a frame (the median).
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --view=truong_cong_dinh,nam_ky_khoi_nghia
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --view=le_hong_phong,binh_gia
# phase: --world=vung_tau --start=ba_cu --start-time=17:00 --quality=low --traffic=some --view=nguyen_an_ninh,hoang_hoa_tham

const TownPictures := preload("res://playtests/town_pictures.gd")
const LIMITS := {"draw_calls": 600, "triangles": 300000}
const WAIT_S := 25.0
const LIMIT_MS := 1.0
## A vehicle this near to a person touches the person (m, from middle to middle).
const TOUCH_M := 0.7


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	var views: Array = JSON.parse_string(FileAccess.get_file_as_string(TownPictures.FILE)).views
	var only := GameState.arg_value("view").split(",")
	for view: Dictionary in views:
		if not only.has(str(view.id)):
			continue
		var place := TownPictures.view_of(w, view)
		if not d.expect(not place.is_empty(), "%s: the road %s is there" % [view.id, view.road]):
			continue
		w.prepare_at(place[0], VungTau.ground_detail.mid)
		w.town.prepare_at(place[0], TownField.range_end)
		await d.fly_to(place[0], place[1])
		await d.wait_ground(120.0)
		await _look(d, w, str(view.id), place)
	d.fly_end()


func _look(d: PlaytestDriver, w: VungTau, id: String, place: Array) -> void:
	var people := w.town.people
	var from := Time.get_ticks_msec()
	var took: Array[int] = []
	var most := {"draw_calls": 0, "triangles": 0, "walkers": 0, "vehicles": 0}
	var before := {}
	var walked := 0.0
	var in_box := 0
	var on_road := 0
	var crosses := 0
	var touched := 0
	d.expect(people.vehicles.is_valid(), "%s: the people see the traffic" % id)
	var seen := 0
	while Time.get_ticks_msec() - from < WAIT_S * 1000.0:
		await d.wait_frames(1)
		took.append(people.last_us + w.town.scooters.last_us)
		var draw_calls := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		most.draw_calls = maxi(most.draw_calls, draw_calls)
		most.triangles = maxi(most.triangles, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		var walkers := 0
		for p in people.people:
			var at: Vector3 = (p.model as Node3D).position
			var key := (p.model as Node).get_instance_id()
			seen += 1
			for box: Array in w.town.boxes_near(Vector2(at.x, at.z), 0.5):
				if Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), box[0]):
					in_box += 1
					break
			if bool(p.stand):
				continue
			walkers += 1
			if before.has(key) and (before[key] as Vector3).distance_to(at) < 3.0:
				walked += (before[key] as Vector3).distance_to(at)
			before[key] = at
			if _crosses(p):
				crosses += 1
			elif _on_road(w, at):
				on_road += 1
			if w.traffic != null and not w.traffic.near(Vector2(at.x, at.z), TOUCH_M).is_empty():
				touched += 1
		most.walkers = maxi(most.walkers, walkers)
		most.vehicles = maxi(most.vehicles, w.traffic.count() if w.traffic != null and w.traffic.has_method("count") else 0)
	took.sort()
	var ms := took[took.size() / 2] / 1000.0
	print("street_life: %s walkers %d, walked %.0f m, looks %d: on a road %d, over a street %d, a vehicle at a person %d; %.2f ms of a frame (the median), at most %.2f; draw calls %d, triangles %d" % [
			id, most.walkers, walked, seen, on_road, crosses, touched, ms, took[-1] / 1000.0, most.draw_calls, most.triangles])
	d.expect(most.walkers >= 3, "%s: people walk there: %d at most, %.0f m in all, and %d stand; %d motorbikes at the shops" % [
			id, most.walkers, walked, people.people.filter(func(p: Dictionary) -> bool: return bool(p.stand)).size(),
			w.town.scooters.cards + w.town.scooters.meshes])
	d.expect(in_box * 100 <= seen, "%s: at most 1 in 100 looks finds a person in a building: %d of %d" % [id, in_box, seen])
	d.expect(on_road * 6 <= seen, "%s: the people walk beside the road (over the mouth of a hẻm on it): %d of %d" % [id, on_road, seen])
	d.expect(touched * 100 <= seen, "%s: at most 1 in 100 looks finds a vehicle at a person: %d of %d" % [id, touched, seen])
	d.expect(walked > 5.0, "%s: the people walk: %.0f m" % [id, walked])
	d.expect(ms <= LIMIT_MS, "%s: the people and the motorbikes take %.2f ms of a frame (the median), at most %.2f ms" % [id, ms, took[-1] / 1000.0])
	d.expect(most.draw_calls <= LIMITS.draw_calls, "%s: at most %d draw calls: %d" % [id, LIMITS.draw_calls, most.draw_calls])
	d.expect(most.triangles <= LIMITS.triangles, "%s: at most %d triangles: %d" % [id, LIMITS.triangles, most.triangles])
	await d.screenshot(id)
	# The nearest person who walks, from 5 m.
	var eye: Vector3 = place[0]
	var best: Dictionary = {}
	for p in people.people:
		if best.is_empty() or (p.model as Node3D).position.distance_to(eye) < (best.model as Node3D).position.distance_to(eye):
			best = p
	if best.is_empty():
		return
	var at: Vector3 = (best.model as Node3D).position
	var side := Vector3(best.face.x, 0.0, best.face.y)
	await d.fly_to(at + side * 4.0 + side.cross(Vector3.UP) * -2.5 + Vector3.UP * 1.6, at + Vector3.UP * 0.9)
	await d.wait_frames(4)
	await d.screenshot(id + "_person")


## True when the person is on the part of its way that goes over a street (2 in "roads" of TownPeople).
static func _crosses(p: Dictionary) -> bool:
	var roads: PackedByteArray = p.get("roads", PackedByteArray())
	var i := int(p.get("at", 0.0))
	return i >= 0 and i + 1 < roads.size() and (roads[i] == 2 or roads[i + 1] == 2)


static func _on_road(w: VungTau, at: Vector3) -> bool:
	var p := Vector2(at.x, at.z)
	for part: Array in w.town.scooters._roads_near(p):
		if Geometry2D.get_closest_point_to_segment(p, part[0], part[1]).distance_to(p) < float(part[3]) - 0.05:
			return true
	return false
