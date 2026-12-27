extends GutTest
## Tests for the people on the streets of the town (plan 0036, R12, TownPeople):
## their ways are beside the road, and go around the things there.

const PLACES := [Vector2(1520.0, -1560.0), Vector2(610.0, -960.0), Vector2(2539.0, -1647.0), Vector2(1383.0, -1656.0)]
const RADIUS := 160.0

var _data: GeoData
var _fronts: TownFronts
var _scooters: TownScooters
var _people: TownPeople
var _ways: Array = []
var _tried := 0
var _slowest := 0
var _time := 0


func before_all() -> void:
	_data = GeoData.open()
	var image := Image.new()
	image.load_png_from_buffer(FileAccess.get_file_as_bytes(_data.root.path_join(TownLook.LOTS)))
	_fronts = TownFronts.new()
	add_child(_fronts)
	_fronts.set_process(false)
	_fronts.setup(null, ImageTexture.create_from_image(image))
	for place: Vector2 in PLACES:
		var middle := _data.chunk_of(place.x, place.y)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var key := "%d_%d" % [middle.x + dx, middle.y + dz]
				var path := _data.root.path_join("town").path_join(key + ".json")
				if not _fronts.fronts_of(key).is_empty() or not GeoData.has_file(path):
					continue
				var walls := TownWalls.new(Vector3.ZERO)
				for b: Array in TownField.records_of(JSON.parse_string(GeoData.read_text(path)), true):
					var flat := PackedFloat32Array(b[6])
					var ring := PackedVector2Array()
					for i in flat.size() / 2:
						ring.append(Vector2(flat[i * 2], flat[i * 2 + 1]))
					walls.add(b, ring, ring[0])
				_fronts.add_chunk(key, walls.fronts, walls.cells)
	_scooters = TownScooters.new()
	add_child(_scooters)
	_scooters.set_process(false)
	_scooters.setup(null, _fronts)
	_scooters.data = _data
	_people = TownPeople.new()
	add_child(_people)
	_people.set_process(false)
	_people.setup(null, _fronts, _scooters)
	_people.data = _data
	_people.update_time(8 * 60)
	for place: Vector2 in PLACES:
		for i in 40:
			var shop := _people._shop(place)
			if shop.is_empty():
				continue
			_tried += 1
			var start := Time.get_ticks_usec()
			var way: Dictionary = await _people.make_way(shop, 1.2)
			_slowest = maxi(_slowest, Time.get_ticks_usec() - start)
			_time += Time.get_ticks_usec() - start
			if not way.is_empty():
				_ways.append(way)


func after_all() -> void:
	_people.free()
	_scooters.free()
	_fronts.free()


func test_most_of_the_shops_have_a_way() -> void:
	gut.p("%d ways of %d shops, the slowest %d us, the mean %d us" % [_ways.size(), _tried, _slowest, _time / maxi(_tried, 1)])
	assert_gt(_ways.size(), _tried / 4)


## A way is not on the asphalt of its road, and it goes over a small street only.
func test_the_ways_are_beside_the_road() -> void:
	var points := 0
	var on := 0
	var most := 0
	for way: Dictionary in _ways:
		var run := 0
		for p: Vector2 in way.line:
			points += 1
			var is_on := false
			for part: Array in _scooters._roads_near(p):
				if Geometry2D.get_closest_point_to_segment(p, part[0], part[1]).distance_to(p) < float(part[3]) - 0.05:
					is_on = true
			on += 1 if is_on else 0
			run = run + 1 if is_on else 0
			most = maxi(most, run)
	gut.p("%d of %d points on a road, the longest part %d m" % [on, points, most])
	assert_lt(on, points / 8)
	assert_lte(most, int(TownPeople.CROSS_M) + 3)


## A small street ends at the middle line of a wide one: a way along it must not go to there and turn back.
func test_no_way_ends_on_a_road() -> void:
	var on := []
	for way: Dictionary in _ways:
		for p: Vector2 in [way.line[0], way.line[-1]]:
			for part: Array in _scooters._roads_near(p):
				if Geometry2D.get_closest_point_to_segment(p, part[0], part[1]).distance_to(p) < float(part[3]) - 0.3:
					on.append(p)
					break
	assert_eq(on, [], "the ends of the ways that are on a road")


func test_the_ways_go_around_the_motorbikes() -> void:
	var near := 0
	var points := 0
	for way: Dictionary in _ways:
		for p: Vector2 in way.line:
			points += 1
			for thing: Array in _people._things(p, 2.0):
				if (thing[0] as Vector2).distance_to(p) < float(thing[1]) + 0.05:
					near += 1
					break
	gut.p("%d of %d points in a motorbike" % [near, points])
	assert_lte(near, points / 100)


## Two walkers that come toward each other do not stop, and pass side by side. A walker goes around me, and does not touch me.
func test_the_walkers_pass_each_other_and_go_around_me() -> void:
	var line := PackedVector2Array()
	var lifts := PackedFloat32Array()
	for i in 30:
		line.append(Vector2(i, 0.0))
		lifts.append(0.0)
	for k in 2:
		var p := _people._person()
		while p.is_empty():
			await wait_physics_frames(2)
			p = _people._person()
		p.merge({"line": line, "lifts": lifts, "at": 5.0 if k == 0 else 20.0, "sign": 1.0 if k == 0 else -1.0, "speed": 1.0,
				"now": 0.0, "aside": 0.0, "stand": false, "face": Vector2.ZERO, "y": 0.0}, true)
		_people.people.append(p)
		_people._place(p, 0.0)
	var least := INF
	for i in 120:
		_people.step(0.1, Vector3(0.0, 1.6, 50.0))
		least = minf(least, _people.people[0].model.position.distance_to(_people.people[1].model.position))
	assert_between(least, 0.5, 0.8, "the two pass side by side")
	assert_gt(float(_people.people[0].at), 15.0)
	var before := float(_people.people[0].at)
	var at: Vector3 = _people.people[0].model.position
	var me := at + Vector3(2.0, 1.6, 0.0)
	least = INF
	for i in 80:
		_people.step(0.1, me)
		var place: Vector3 = _people.people[0].model.position
		least = minf(least, Vector2(place.x - me.x, place.z - me.z).length())
	assert_gt(float(_people.people[0].at), before + 4.0, "it goes around me")
	assert_gt(least, 0.5, "it does not touch me")
	assert_almost_eq(float(_people.people[0].aside), 0.0, 0.05, "it goes back to its line")
	_people.people.clear()


## I stand on my scooter with its front at a wall. A walker who comes along the wall does not go through the front of the scooter.
func test_a_walker_does_not_push_my_scooter() -> void:
	var line := PackedVector2Array()
	var lifts := PackedFloat32Array()
	for i in 30:
		line.append(Vector2(i, 0.0))
		lifts.append(0.0)
	for case: Array in [[Vector2(12.0, -1.0), Vector2(0.0, 1.0)], [Vector2(12.0, 0.6), Vector2(0.0, -1.0)], [Vector2(12.0, 0.4), Vector2(1.0, 0.0)]]:
		for steps: float in [0.1, 0.4]:
			var p := _people._person()
			while p.is_empty():
				await wait_physics_frames(2)
				p = _people._person()
			p.merge({"line": line, "lifts": lifts, "at": 5.0, "sign": 1.0, "speed": 1.2, "now": 0.0, "aside": 0.0, "stand": false,
					"face": Vector2.ZERO, "y": 0.0}, true)
			_people.people.append(p)
			_people._place(p, 0.0)
			var mine := [case[0], Vector2.ZERO, case[1], Vector3(2.0 * Player.RIDE_RADIUS, 1.7, Player.RIDE_LENGTH)]
			_people.my_ride = func() -> Array: return mine
			var eye: Vector2 = case[0] - case[1] * Player.RIDE_EYE_BACK
			var least := INF
			for i in roundi(20.0 / steps):
				_people.step(steps, Vector3(eye.x, 1.2, eye.y))
				var place: Vector3 = p.model.position
				least = minf(least, WideVehicle.box_gap(case[0], case[1], Vector2(2.0 * Player.RIDE_RADIUS, Player.RIDE_LENGTH),
						Vector2(place.x, place.z), case[1], Vector2.ONE * 2.0 * ShowcasePeople.BODY_RADIUS))
			assert_gt(least, 0.0, "scooter at %s, steps of %.1f s: the walker does not come into my scooter: %.2f m" % [case[0], steps, least])
			_people.people.clear()
	_people.my_ride = Callable()


## A walker does not step on a road in front of a vehicle or of me. It goes when the road is free.
func test_a_walker_looks_before_it_goes_over_a_road() -> void:
	var line := PackedVector2Array()
	var lifts := PackedFloat32Array()
	var roads := PackedByteArray()
	for i in 30:
		line.append(Vector2(i, 0.0))
		lifts.append(0.0)
		roads.append(1 if i >= 10 and i <= 15 else 0)
	var p := _people._person()
	while p.is_empty():
		await wait_physics_frames(2)
		p = _people._person()
	p.merge({"line": line, "lifts": lifts, "roads": roads, "at": 7.0, "sign": 1.0, "speed": 1.0, "now": 0.0, "aside": 0.0,
			"stand": false, "face": Vector2.ZERO, "y": 0.0}, true)
	_people.people.append(p)
	_people._place(p, 0.0)
	var far := Vector3(0.0, 1.6, 500.0)
	_people.vehicles = func(_at: Vector2, _radius: float) -> Array: return [[Vector2(12.0, 40.0), Vector2(0.0, -8.0)]]
	for i in 40:
		_people.step(0.1, far)
	assert_lt(float(p.at), 10.0, "it waits for the scooter")
	assert_eq(float(p.now), 0.0)
	# A vehicle on the street beside it goes past.
	_people.vehicles = func(_at: Vector2, _radius: float) -> Array: return [[Vector2(-20.0, 3.0), Vector2(8.0, 0.0)]]
	for i in 20:
		_people.step(0.1, far)
	assert_gt(float(p.at), 10.0, "it goes when the road is free")
	# I come on my scooter.
	_people.vehicles = func(_at: Vector2, _radius: float) -> Array: return []
	p.at = 7.0
	for i in 40:
		_people.step(0.1, Vector3(12.0, 1.6, 50.0 - i * 0.8))
	assert_lt(float(p.at), 10.0, "it waits for me")
	_people.people.clear()


## The walk of the people of a frame is short: I measure the best of 20 frames.
func test_the_time_of_a_frame() -> void:
	var way: Dictionary = _ways[0]
	for k in 8:
		var p := _people._person()
		while p.is_empty():
			await wait_physics_frames(2)
			p = _people._person()
		p.merge({"line": way.line, "lifts": way.lifts, "at": 1.0 + 1.5 * k, "sign": 1.0, "speed": 1.0, "now": 0.0, "aside": 0.0,
				"stand": false, "face": Vector2.ZERO, "y": 0.0}, true)
		_people.people.append(p)
		_people._place(p, 0.0)
	var best := 1 << 30
	for i in 20:
		var start := Time.get_ticks_usec()
		_people.step(0.016, Vector3(0.0, 1.6, 50.0))
		best = mini(best, Time.get_ticks_usec() - start)
	gut.p("8 people take %d us" % best)
	assert_lt(best, 1000)
	_people.people.clear()


## On Low the people take only what the frame leaves of the triangles.
func test_on_low_nobody_comes_in_a_frame_with_no_room() -> void:
	TownPeople.preset = "low"
	_people.update_time(8 * 60)
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.position = Vector3(PLACES[0].x, 1.6, PLACES[0].y)
	var now := [Traffic.LOW_TRIANGLES - TownPeople.ROOM_LEAST + 1]
	var before := _people.frame_triangles
	_people.frame_triangles = func() -> int: return now[0]
	for i in 20:
		await _people._come_and_go(camera)
	assert_eq(_people.people.size(), 0, "no room")
	now[0] = Traffic.LOW_TRIANGLES - TownPeople.ROOM_LEAST
	for i in 200:
		await _people._come_and_go(camera)
		if _people.people.size() >= 4:
			break
		await wait_physics_frames(1)
	assert_eq(_people.people.size(), 4, "room")
	var eye := Vector2(camera.position.x, camera.position.z)
	var far := func() -> Array:
		return _people.people.map(func(p: Dictionary) -> float: return eye.distance_to(Vector2(p.model.position.x, p.model.position.z)))
	var farthest: float = far.call().max()
	now[0] = Traffic.LOW_TRIANGLES - TownPeople.ROOM_KEPT + 1
	await _people._come_and_go(camera)
	assert_eq(_people.people.size(), 3, "one goes")
	assert_lt(float(far.call().max()), farthest, "the farthest")
	_people.frame_triangles = before
	while not _people.people.is_empty():
		_people._free_person(0)


func test_the_hours_of_the_people() -> void:
	TownPeople.preset = "low"
	_people.update_time(8 * 60)
	assert_eq(_people.most("walkers"), 8)
	_people.update_time(2 * 60)
	assert_lt(_people.most("walkers"), 2)
