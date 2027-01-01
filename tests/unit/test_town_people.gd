extends GutTest
## Tests for the people on the streets of the town (plan 0036, R12, TownPeople):
## their ways are beside the road, and go around the things there.

const PLACES := [Vector2(1520.0, -1560.0), Vector2(610.0, -960.0), Vector2(2539.0, -1647.0), Vector2(1383.0, -1656.0)]
const RADIUS := 160.0

## PT-101 in CI, 2026-12-29: beside a house of Trương Công Định a way went 0.2 m through its corner. On Hoàng Hoa Thám (857, 387)
## the corner of a house is sharp and between two steps.
const CORNERS := [Vector2(1064.7, -998.0), Vector2(1100.0, -930.0), Vector2(857.0, 387.0), Vector2(838.0, -486.0), Vector2(60.0, -560.0), Vector2(1520.0, -1560.0),
		Vector2(610.0, -960.0)]


## People who know the outlines of the houses with no town.
class _WithHouses:
	extends TownPeople
	var rings: Array[PackedVector2Array] = []

	func _outlines(p: Vector2, radius: float) -> Array:
		return rings.filter(func(ring: PackedVector2Array) -> bool:
			return Array(ring).any(func(q: Vector2) -> bool: return q.distance_to(p) < radius + 6.0))


## People between things that stand on the sidewalk, with no town.
class _Between:
	extends TownPeople
	## [the middle, the radius] each.
	var stuff: Array = []

	func _things(p: Vector2, radius: float) -> Array:
		return stuff.filter(func(one: Array) -> bool: return (one[0] as Vector2).distance_to(p) < radius + float(one[1]))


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


## A way goes around the corner of a house, and does not cut it.
func test_no_way_goes_through_a_house() -> void:
	var people := _WithHouses.new()
	add_child_autofree(people)
	people.set_process(false)
	people.setup(null, _fronts, _scooters)
	people.data = _data
	people.update_time(8 * 60)
	var ways := 0
	var points := 0
	var inside := 0
	var deepest := 0.0
	var where := Vector2.ZERO
	for place: Vector2 in CORNERS:
		_load_town(place, people.rings)
		for i in 40:
			var shop := people._shop(place)
			var way: Dictionary = {} if shop.is_empty() else await people.make_way(shop, 0.8 + 0.2 * (i % 5))
			if way.is_empty():
				continue
			ways += 1
			var line: PackedVector2Array = way.line
			for k in range(0, (line.size() - 1) * 4):
				var p := line[k / 4].lerp(line[k / 4 + 1], (k % 4) / 4.0)
				points += 1
				for ring in people.rings:
					if p.distance_to(ring[0]) < 40.0 and Geometry2D.is_point_in_polygon(p, ring):
						inside += 1
						var deep := INF
						for j in ring.size():
							deep = minf(deep, Geometry2D.get_closest_point_to_segment(p, ring[j], ring[(j + 1) % ring.size()]).distance_to(p))
						if deep > deepest:
							deepest = deep
							where = p
	gut.p("%d ways, %d points: %d in a house, the deepest %.2f m at %s" % [ways, points, inside, deepest, where])
	assert_gt(ways, 40)
	assert_lte(deepest, 0.05, "at %s" % where)


## The houses of the 9 chunks around a place: their fronts (when they are not there), and the outlines.
func _load_town(place: Vector2, rings: Array[PackedVector2Array]) -> void:
	var middle := _data.chunk_of(place.x, place.y)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := "%d_%d" % [middle.x + dx, middle.y + dz]
			var path := _data.root.path_join("town").path_join(key + ".json")
			if not GeoData.has_file(path):
				continue
			var walls := TownWalls.new(Vector3.ZERO)
			for b: Array in TownField.records_of(JSON.parse_string(GeoData.read_text(path)), true):
				var flat := PackedFloat32Array(b[6])
				var ring := PackedVector2Array()
				for i in flat.size() / 2:
					ring.append(Vector2(flat[i * 2], flat[i * 2 + 1]))
				walls.add(b, ring, ring[0])
				rings.append(ring)
			if _fronts.fronts_of(key).is_empty():
				_fronts.add_chunk(key, walls.fronts, walls.cells)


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


## I stand between a high curb and the things at the side of a narrow way, and a walker comes toward me. It has no room to go past
## me, so it turns round after some seconds. PT-105, 2027-01-01: a walker stood in front of me for more than 38 s, and I was not
## able to go away from a curb of 0.26 m.
func test_a_walker_with_no_room_goes_back() -> void:
	var people := _Between.new()
	add_child_autofree(people)
	people.set_process(false)
	people.setup(null, _fronts, _scooters)
	people.update_time(8 * 60)
	var line := PackedVector2Array()
	var lifts := PackedFloat32Array()
	for i in 30:
		line.append(Vector2(i, 0.0))
		lifts.append(0.0)
	for i in 30:
		people.stuff.append([Vector2(i, 0.9), 0.3])
		people.stuff.append([Vector2(i, -0.9), 0.3])
	for steps: float in [0.1, 0.5]:
		var p := people._person()
		while p.is_empty():
			await wait_physics_frames(2)
			p = people._person()
		p.merge({"line": line, "lifts": lifts, "at": 5.0, "sign": 1.0, "speed": 1.0, "now": 0.0, "aside": 0.0, "stand": false,
				"face": Vector2.ZERO, "y": 0.0}, true)
		people.people.append(p)
		people._place(p, 0.0)
		var me := Vector3(12.0, 1.6, 0.0)
		var stood := 0.0
		var least := INF
		for i in roundi(25.0 / steps):
			people.step(steps, me)
			var far := Vector2(p.model.position.x - me.x, p.model.position.z - me.z).length()
			least = minf(least, far)
			if far < 2.0:
				stood += steps
		gut.p("steps of %.1f s: the walker is at %.1f m, %.1f s near me, at least %.2f m from me" % [steps, float(p.at), stood, least])
		assert_lt(float(p.at), 8.0, "steps of %.1f s: it goes back" % steps)
		assert_lt(stood, 9.0, "steps of %.1f s: it does not stand in front of me for a long time" % steps)
		assert_gt(least, 0.5, "it does not touch me")
		people.people.clear()


## I stand at the corner of a side street, and a walker comes, from the street or from the sidewalk. It goes past me or goes back. It does
## not stand in front of me for ever.
func test_a_walker_at_a_corner_does_not_hold_me() -> void:
	var tries := 0
	var held := 0
	var longest := 0.0
	for way: Dictionary in _ways:
		var roads: PackedByteArray = way.roads
		var k := -1
		for i in range(3, roads.size() - 4):
			if roads[i - 1] == 1 and roads[i] == 0 and roads[i + 1] == 0:
				k = i
				break
		if k < 0 or tries >= 60:
			continue
		var line: PackedVector2Array = way.line
		for from_street: bool in [true, false]:
			var start := k - 1
			while from_street and start > 0 and roads[start] == 1:
				start -= 1
			var p: Dictionary = await _walker(way, float(start if from_street else k + 3))
			p.sign = 1.0 if from_street else -1.0
			_people._place(p, 0.0)
			var me: Vector2 = line[k] + (line[k] - line[k - 1]).orthogonal().normalized() * (tries % 3 - 1) * 0.3
			var eye := Vector3(me.x, _people._ground(me) + float(way.lifts[k]) + 1.6, me.y)
			var stood := 0.0
			var most := 0.0
			for i in 400:
				_people.step(0.1, eye)
				var near := Vector2(p.model.position.x, p.model.position.z).distance_to(me) < 1.8
				stood = stood + 0.1 if near and float(p.now) == 0.0 else 0.0
				most = maxf(most, stood)
			tries += 1
			held += 1 if most > 10.0 else 0
			longest = maxf(longest, most)
			if most > 10.0:
				gut.p("at %s, from the street %s: %.1f s" % [me, from_street, most])
			_people.people.clear()
	gut.p("%d walkers at a corner, %d hold me for more than 10 s, the longest %.1f s" % [tries, held, longest])
	assert_gt(tries, 20)
	assert_eq(held, 0, "a walker goes past me or goes back")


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


## A person of the test on a way.
func _walker(way: Dictionary, at := 0.0) -> Dictionary:
	var p := _people._person()
	while p.is_empty():
		await wait_physics_frames(2)
		p = _people._person()
	p.merge({"line": way.line, "lifts": way.lifts, "roads": way.roads, "at": at, "sign": 1.0, "speed": 1.0, "now": 0.0, "aside": 0.0,
			"stand": false, "face": Vector2.ZERO, "y": 0.0, "number": -50, "way": Vector2.ZERO, "on_road": false, "leads": false, "hand": true}, true)
	if way.has("outs"):
		p.outs = way.outs
	else:
		p.erase("outs")
	_people.people.append(p)
	_people._place(p, 0.0)
	return p


## Plan 0038, R1: a way over a street, from one sidewalk to the other. The person holds a hand low in the street.
func test_a_person_crosses_the_street() -> void:
	var made := 0
	var over := {}
	for way: Dictionary in _ways.slice(0, 40):
		var one: Dictionary = await _people.make_crossing(way)
		if one.is_empty():
			continue
		made += 1
		over = one
		var parts := _people._roads_along(one.line)
		for i in (one.line as PackedVector2Array).size():
			if one.roads[i] == 0 and 2 in (one.roads as PackedByteArray).slice(maxi(i - 1, 0), i + 2):
				assert_false(CrossingWay.on_asphalt(parts, one.line[i]), "point %d of %d is not on the asphalt: %s, the marks %s" % [i, one.line.size(), one.line[i], one.roads])
	gut.p("%d of %d ways go over the street" % [made, mini(_ways.size(), 40)])
	assert_gt(made, 15)
	var p: Dictionary = await _walker(over)
	var far := Vector3(over.line[0].x, 1.6, over.line[0].y + 500.0)
	var before := _people.crossed
	var seen := 0
	var hands := {}
	_people.vehicles = func(_at: Vector2, _radius: float) -> Array: return []
	_people.wide = func(_at: Vector2, _radius: float) -> Array: return []
	for i in 600:
		_people.step(0.1, far)
		var on := _people.on_road(over.line[0], 200.0)
		if not on.is_empty():
			seen += 1
			hands[int(p.get("hand_now", 0))] = true
			assert_almost_eq((on[0][1] as Vector2).length(), 1.0, 0.01, "at one speed")
		if _people.crossed > before:
			break
	assert_eq(_people.crossed, before + 1, "it comes to the other side")
	assert_gt(seen, 30, "the traffic sees it in the street")
	assert_true(hands.has(1) and hands.has(-1), "the hand is on the side of the traffic: %s" % hands)
	# My scooter stands across its way: the person does not walk into it (PT-99, 2026-12-27).
	var road_at := (over.roads as PackedByteArray).find(2)
	var mid: Vector2 = over.line[road_at + 1]
	var over_way: Vector2 = (over.line[road_at + 1] - over.line[road_at]).normalized()
	var box := Vector3(0.66, 1.7, 1.9)
	for speed: float in [0.0, 2.0]:
		p.merge({"at": float(road_at), "sign": 1.0, "on_road": true, "aside": 0.0}, true)
		var mine := [mid + over_way * 1.2 - over_way.orthogonal() * speed * 1.0, over_way.orthogonal() * speed, over_way.orthogonal(), box]
		_people.my_ride = func() -> Array: return mine
		var least := INF
		for i in 60:
			_people.step(0.05, far)
			mine[0] += (mine[1] as Vector2) * 0.05
			var it: Vector3 = (p.model as Node3D).position
			least = minf(least, WideVehicle.box_gap(mine[0], mine[2], Vector2(box.x, box.z), Vector2(it.x, it.z), mine[2],
					Vector2.ONE * Crossing.HALF * 2.0))
		gut.p("my scooter at %.0f m/s: the least gap %.2f m" % [speed, least])
		assert_gt(least, 0.0, "the person walks into my scooter")
	_people.my_ride = Callable()
	# A truck that comes: the person waits at the curb.
	var first := (over.roads as PackedByteArray).find(2)
	p.at = float(first) - 1.5
	p.sign = 1.0
	p.on_road = false
	var middle: Vector2 = over.line[first + 1]
	var along: Vector2 = (over.line[first + 1] - over.line[first]).orthogonal().normalized()
	_people.wide = func(_at: Vector2, _radius: float) -> Array: return [[middle - along * 20.0, along * 8.0, Vector3(1.8, 2.0, 5.0)]]
	for i in 40:
		_people.step(0.1, far)
	assert_lt(float(p.at), float(first), "it waits for the truck")
	assert_true(_people.on_road(over.line[0], 200.0).is_empty())
	_people.vehicles = Callable()
	_people.wide = Callable()
	_people.people.clear()


## A person comes over the street toward me, and I walk straight on, or I stand in its way. It steps aside: I do not stop in the
## middle of the traffic, and it does not wait for me. PT-109, 2026-12-26: a man stood in front of me on Thùy Vân until the horns.
func test_a_person_in_the_street_steps_aside_for_me() -> void:
	var over := {}
	for way: Dictionary in _ways.slice(0, 40):
		over = await _people.make_crossing(way)
		if not over.is_empty():
			break
	assert_false(over.is_empty())
	_people.vehicles = func(_at: Vector2, _radius: float) -> Array: return []
	_people.wide = func(_at: Vector2, _radius: float) -> Array: return []
	var first := (over.roads as PackedByteArray).find(2)
	var last := (over.roads as PackedByteArray).rfind(2)
	var from: Vector2 = over.line[last]
	var to: Vector2 = over.line[first]
	for walks: float in [Player.WALK_SPEED, 0.0]:
		for off: float in [0.0, 0.3, -0.3]:
			var p: Dictionary = await _walker(over, first - 0.5)
			var way := from.direction_to(to)
			var me := (from if walks > 0.0 else from.lerp(to, 0.4)) + way.orthogonal() * off
			var least := INF
			var stood := 0.0
			var past := false
			for i in 400:
				var here := Vector2((p.model as Node3D).position.x, (p.model as Node3D).position.z)
				var next := me + way * walks * 0.1
				if next.distance_to(here) < 0.55 and next.distance_to(here) < me.distance_to(here):
					stood += 0.1
				else:
					me = next
				_people.step(0.1, Vector3(me.x, 1.6, me.y))
				here = Vector2((p.model as Node3D).position.x, (p.model as Node3D).position.z)
				least = minf(least, me.distance_to(here))
				if float(p.at) > last:
					past = true
					break
			assert_true(past, "it comes to the other side: I walk at %.1f m/s, %.1f m beside its line" % [walks, off])
			assert_almost_eq(stood, 0.0, 0.05, "I do not stop for it: I walk at %.1f m/s, %.1f m beside its line" % [walks, off])
			assert_gt(least, 0.5, "it does not walk into me")
			_people.people.clear()
	_people.vehicles = Callable()
	_people.wide = Callable()



## Plan 0038, R11: a scooter on the sidewalk stands between a person and the street. The person waits, and crosses after it. PT-112,
## 2026-12-29 (day 66): a person stepped aside for the scooter, and then went to the street through it.
func test_a_person_does_not_go_to_the_street_through_a_scooter() -> void:
	var looked := 0
	for way: Dictionary in _ways:
		var over: Dictionary = await _people.make_crossing(way)
		if over.is_empty() or looked >= 6:
			continue
		var first := (over.roads as PackedByteArray).find(2)
		if first < 5:
			continue
		looked += 1
		var line: PackedVector2Array = over.line
		var out := (line[first] - line[first + 1]).normalized()
		var p: Dictionary = await _walker(over)
		p.merge({"at": first - 2.0, "sign": 1.0}, true)
		p.off = out * 0.9
		_people._place(p, 0.0)
		_people.vehicles = func(_at: Vector2, _radius: float) -> Array: return []
		_people.wide = func(_at: Vector2, _radius: float) -> Array: return []
		var pose := [line[first - 1] + out * 0.1, out.orthogonal()]
		_people.riders = func() -> Array: return [[pose]]
		var far := Vector3(line[0].x, 1.6, line[0].y + 500.0)
		var least := INF
		for i in 40:
			_people.step(0.25, far)
			least = minf(least, SidewalkRide.circle_gap(pose[0], pose[1], _people._place_of(p), 0.2))
		_people.riders = Callable()
		# Beside the way of the scooter, at the side of the street, and 2 m from its line: it goes at once (day 82).
		_people._place(p, 0.0)
		p.merge({"at": first - 1.0, "sign": 1.0, "aside": 2.0, "wait": 0.0, "on_road": false}, true)
		p.erase("off")
		_people._place(p, 0.0)
		var beside := [_people._place_of(p) + out * 0.7 - out.orthogonal() * 2.0, out.orthogonal()]
		var way_of_it := range(9).map(func(k: int) -> Array: return [(beside[0] as Vector2) + out.orthogonal() * k * 0.5, beside[1]])
		_people.riders = func() -> Array: return [way_of_it]
		for i in 8:
			_people.step(0.25, far)
		assert_true(p.on_road, "it does not wait for a scooter that is not in its way")
		_people.riders = Callable()
		var before := _people.crossed
		for i in 200:
			_people.step(0.25, far)
		gut.p("the least gap to the scooter %.2f m, then it crosses: %s" % [least, _people.crossed > before])
		assert_gt(least, 0.0, "it does not go through the scooter")
		assert_gt(_people.crossed, before, "it crosses when the scooter is away")
		_people.vehicles = Callable()
		_people.wide = Callable()
		_people.people.clear()
	assert_gt(looked, 3)


## Plan 0038, R4: a walker near me turns, and goes over the street before me.
func test_a_walker_goes_before_me() -> void:
	var led := 0
	for way: Dictionary in _ways.slice(0, 20):
		var line: PackedVector2Array = way.line
		var k := line.size() / 2
		var p: Dictionary = await _walker(way, 2.0)
		var me: Vector2 = line[k] - (way.outs[k] as Vector2) * 0.8
		if _people._go_over(p, me):
			led += 1
			assert_true(2 in (p.roads as PackedByteArray))
			var first := (p.roads as PackedByteArray).find(2)
			assert_between((p.line[first] as Vector2).distance_to(me), 0.9, 8.0, "it steps on the street near me")
			assert_almost_eq((p.line[0] as Vector2).distance_to(line[2]), 0.0, 0.7, "it starts where it is")
		_people.people.clear()
	gut.p("%d of 20 walkers go before me" % led)
	assert_gt(led, 3, "the other streets are hẻm, or a tree stands in the way")


## Plan 0038, R11: a scooter comes on the sidewalk, and a walker is in its way. The two do not wait for each other for ever: the
## walker steps aside, or it goes away from the scooter when both sides are closed. PT-112, 2026-12-26: a scooter waited 69 s.
func test_a_scooter_on_the_sidewalk_gets_past_a_walker() -> void:
	for free: bool in [true, false]:
		for sign: float in [-1.0, 1.0]:
			var line := PackedVector2Array()
			var lifts := PackedFloat32Array()
			for i in 60:
				line.append(Vector2(i, 0.0))
				# With another height the ground beside the line is no sidewalk.
				lifts.append(0.0 if free else 0.5)
			var p := _people._person()
			while p.is_empty():
				await wait_physics_frames(2)
				p = _people._person()
			p.merge({"line": line, "lifts": lifts, "at": 16.0 if sign < 0.0 else 8.0, "sign": sign, "speed": 1.0,
					"now": 0.0, "aside": 0.0, "stand": false, "face": Vector2(sign, 0.0), "y": 0.0}, true)
			_people.people.append(p)
			_people._place(p, 0.0)
			var ride := SidewalkRide.new()
			for i in int(20.0 / SidewalkRide.STEP) + 1:
				ride._p.append(Vector2(i * SidewalkRide.STEP, 0.0))
				ride._y.append(0.0)
			ride.down = ride.length()
			_people.riders = func() -> Array: return [] if ride.is_done() else [ride.poses_ahead()]
			var least := INF
			var most_wait := 0.0
			var time := 0.0
			while not ride.is_done() and time < 60.0:
				time += 0.1
				_people.step(0.1, Vector3(0.0, 1.6, 50.0))
				var others := _people.near(ride.pose(ride.at)[0], 8.0).map(func(one: Array) -> Array:
					return SidewalkRide.person(one[0], one[1]))
				var pose := ride.step(0.1, others)
				most_wait = maxf(most_wait, ride.waits)
				for one: Array in others:
					least = minf(least, SidewalkRide.circle_gap(pose[0], pose[1], one[0], SidewalkRide.PERSON_RADIUS))
			gut.p("free ground %s, the walker %s: %.1f s for 20 m, the longest wait %.1f s, the least gap %.2f m" % [
					free, "comes" if sign < 0.0 else "goes ahead", time, most_wait, least])
			assert_true(ride.is_done(), "the scooter gets past")
			assert_lt(most_wait, 8.0, "it does not wait for a long time")
			assert_gt(least, 0.1, "it does not touch the walker")
			_people.riders = Callable()
			_people.people.clear()


## Plan 0038, R11: a person waits at the curb for a gap in the traffic, and a scooter comes on the sidewalk on the line of its feet. The
## street stays full. PT-112, 2026-12-31 (2 frames per second, days 1934 and 1946): the two waited for each other for 23 s.
func test_a_person_who_waits_at_the_curb_lets_a_scooter_past() -> void:
	for side: float in [-0.35, 0.0, 0.3]:
		var line := PackedVector2Array()
		var lifts := PackedFloat32Array()
		var roads := PackedByteArray()
		for i in 40:
			line.append(Vector2(10.0, 15.0 - i))
			# With another height the ground beside the line is no sidewalk.
			lifts.append(0.5)
			roads.append(2 if i > 15 and i < 30 else 0)
		var p := _people._person()
		while p.is_empty():
			await wait_physics_frames(2)
			p = _people._person()
		p.merge({"line": line, "lifts": lifts, "roads": roads, "at": 15.0, "sign": 1.0, "speed": 1.0, "now": 0.0, "aside": 0.0, "stand": false,
				"face": Vector2.UP, "y": 0.0, "step": 1.0}, true)
		_people.people.append(p)
		_people._place(p, 0.0)
		# A truck stands in its way over the street all the time.
		_people.vehicles = func(_at: Vector2, _radius: float) -> Array: return [[Vector2(10.0, -2.5), Vector2.ZERO, Vector2.RIGHT, Vector3(2.0, 2.5, 6.0)]]
		_people.wide = func(_at: Vector2, _radius: float) -> Array: return []
		_people.step(0.25, Vector3(0.0, 1.6, 50.0))
		assert_false(bool(p.get("on_road", false)), "it waits at the curb")
		var ride := SidewalkRide.new()
		for i in int(20.0 / SidewalkRide.STEP) + 1:
			ride._p.append(Vector2(i * SidewalkRide.STEP, _people._place_of(p).y + side))
			ride._y.append(0.0)
		ride.down = ride.length()
		_people.riders = func() -> Array: return [] if ride.is_done() else [ride.poses_ahead()]
		var least := INF
		var most_wait := 0.0
		var time := 0.0
		while not ride.is_done() and time < 60.0:
			time += 0.25
			_people.step(0.25, Vector3(0.0, 1.6, 50.0))
			var here: Array = ride.pose(ride.at)
			var others := _people.near(here[0], 8.0).map(func(one: Array) -> Array:
				return SidewalkRide.person(one[0], one[1]))
			var pose := ride.step(0.25, others)
			most_wait = maxf(most_wait, ride.waits)
			for one: Array in others:
				least = minf(least, SidewalkRide.circle_gap(pose[0], pose[1], one[0], 0.2))
		gut.p("the line %.2f m beside its feet: %.1f s for 20 m, the longest wait %.1f s, the least gap %.2f m" % [side, time, most_wait, least])
		assert_true(ride.is_done(), "the scooter gets past")
		assert_lt(most_wait, 8.0, "it does not wait for a long time")
		assert_gt(least, 0.05, "it does not touch the person")
		_people.riders = Callable()
		_people.vehicles = Callable()
		_people.wide = Callable()
		_people.people.clear()


## A person who waits at the curb on the far side of its way over the street finds the free sidewalk beside. PT-112, 2026-12-31 (day 2114):
## the last point of the street counted for the height of its place, and the sidewalk is higher. Such a person found no free place, and
## stood in the way of a scooter for 76 s.
func test_a_person_at_the_far_curb_finds_the_sidewalk() -> void:
	var looked := 0
	var free := 0
	for way: Dictionary in _ways:
		var over: Dictionary = await _people.make_crossing(way)
		if over.is_empty():
			continue
		var line: PackedVector2Array = over.line
		var last := (over.roads as PackedByteArray).rfind(2)
		if last < 0 or last + 3 >= line.size() or _people._lift(line[last + 2]) < RoadBuilder.CURB:
			continue
		looked += 1
		var p: Dictionary = await _walker(over)
		p.merge({"at": last + 0.2, "sign": -1.0}, true)
		_people._place(p, 0.0)
		if _people._is_free_ground(line[last + 2], p):
			free += 1
		_people.people.clear()
	gut.p("%d of %d people at the far curb find the sidewalk behind them" % [free, looked])
	assert_gt(looked, 2)
	assert_eq(free, looked, "the sidewalk of its own way is free ground")


## Plan 0038, R11: a walker stepped aside for a scooter, and then the scooter turns to the street. The walker makes room again, and
## does not walk into its side. PT-112, 2026-12-27: in 3 of 14 runs, a walker went slowly through a scooter that waited for it.
func test_a_walker_makes_room_again_when_the_scooter_turns() -> void:
	for turn: float in [-0.5, 0.5]:
		var line := PackedVector2Array()
		var lifts := PackedFloat32Array()
		for i in 60:
			line.append(Vector2(i, 0.0))
			lifts.append(0.0)
		for start: float in [11.0, 12.5, 14.0, 16.0]:
			var p := _people._person()
			while p.is_empty():
				await wait_physics_frames(2)
				p = _people._person()
			p.merge({"line": line, "lifts": lifts, "at": start, "sign": -1.0, "speed": 1.0, "now": 0.0, "aside": 0.0, "stand": false,
					"face": Vector2.LEFT, "y": 0.0}, true)
			_people.people.append(p)
			_people._place(p, 0.0)
			var ride := SidewalkRide.new()
			var at := Vector2.ZERO
			for i in int(16.0 / SidewalkRide.STEP) + 1:
				ride._p.append(at)
				ride._y.append(0.0)
				at += Vector2.RIGHT.rotated(turn if i * SidewalkRide.STEP > 7.0 else 0.0) * SidewalkRide.STEP
			ride.down = ride.length()
			_people.riders = func() -> Array: return [] if ride.is_done() else [ride.poses_ahead()]
			var least := INF
			var most_wait := 0.0
			var time := 0.0
			while not ride.is_done() and time < 60.0:
				time += 0.25
				_people.step(0.25, Vector3(0.0, 1.6, 50.0))
				var here: Array = ride.pose(ride.at)
				var others := _people.near(here[0], 8.0).map(func(one: Array) -> Array:
					return SidewalkRide.person(one[0], one[1]))
				var pose := ride.step(0.25, others)
				most_wait = maxf(most_wait, ride.waits)
				for one: Array in others:
					least = minf(least, SidewalkRide.circle_gap(pose[0], pose[1], one[0], 0.2))
			gut.p("a turn of %.1f, from %.1f m: %.1f s for 16 m, the longest wait %.1f s, the least gap %.2f m" % [turn, start, time, most_wait, least])
			assert_true(ride.is_done(), "the scooter gets past")
			assert_lt(most_wait, 8.0, "it does not wait for a long time")
			assert_gt(least, 0.05, "it does not touch the walker")
			_people.riders = Callable()
			_people.people.clear()


## Plan 0038, R11: the scooter goes up over the curb with a turn, and a walker is near this turn. PT-112, 2026-12-28: the scooter and
## the walker measured the gap between them along two different headings. The scooter had no room, the walker did not make more, and
## the two waited for each other for 44 s.
func test_a_walker_and_a_scooter_at_the_turn_of_the_curb_do_not_wait_for_each_other() -> void:
	var line := PackedVector2Array()
	var lifts := PackedFloat32Array()
	for i in 60:
		line.append(Vector2(i - 20.0, 0.0))
		lifts.append(0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var waited: PackedStringArray = []
	var longest := 0.0
	var least := INF
	for case in 160:
		var p := _people._person()
		while p.is_empty():
			await wait_physics_frames(2)
			p = _people._person()
		var sign := -1.0 if case % 2 == 0 else 1.0
		var start := rng.randf_range(18.0, 27.0)
		p.merge({"line": line, "lifts": lifts, "at": start, "sign": sign, "speed": 1.0, "now": 0.0, "aside": 0.0, "stand": false,
				"face": Vector2(sign, 0.0), "y": 0.0}, true)
		p.erase("off")
		p.erase("pass")
		_people.people.append(p)
		_people._place(p, 0.0)
		# From 2.2 m beside the line of the walker, up to a line near it, and along it.
		var beside := rng.randf_range(-0.5, 0.7)
		var up := rng.randf_range(2.6, 4.4)
		var ride := SidewalkRide.new()
		for i in int(16.0 / SidewalkRide.STEP) + 1:
			var x := i * SidewalkRide.STEP
			ride._p.append(Vector2(x, lerpf(-2.2, beside, smoothstep(0.0, up, x))))
			ride._y.append(0.0)
		ride.down = ride.length()
		_people.riders = func() -> Array: return [] if ride.is_done() else [ride.poses_ahead()]
		var most_wait := 0.0
		var time := 0.0
		while not ride.is_done() and time < 40.0:
			time += 0.25
			_people.step(0.25, Vector3(0.0, 1.6, 50.0))
			var here: Array = ride.pose(ride.at)
			var others := _people.near(here[0], 7.0).map(func(one: Array) -> Array: return SidewalkRide.person(one[0], one[1]))
			var pose := ride.step(0.25, others)
			most_wait = maxf(most_wait, ride.waits)
			for one: Array in others:
				least = minf(least, SidewalkRide.circle_gap(pose[0], pose[1], one[0], 0.2))
		longest = maxf(longest, most_wait)
		if most_wait > 8.0 or not ride.is_done():
			waited.append("case %d: %.1f s (the walker from %.1f m, sign %.0f, the way %.2f m beside it, up in %.1f m)" % [case, most_wait, start - 20.0, sign, beside, up])
		_people.riders = Callable()
		_people.people.clear()
	gut.p("160 walkers at the turn: %d waits of more than 8 s, the longest %.1f s; the least gap %.2f m" % [waited.size(), longest, least])
	assert_eq(waited, PackedStringArray(), "the two do not wait for each other")
	assert_gt(least, 0.05, "no walker goes into the scooter")



## Plan 0038, R11: two or three people are near the way of the scooter, on ways with a turn and with an end. PT-112, 2026-12-29 (day 66 of the
## traffic): a person at the end of its way turned round in each frame while the scooter was near, and the two waited for each other for 35 s.
func test_some_people_and_a_scooter_do_not_wait_for_each_other() -> void:
	var people := _Between.new()
	add_child_autofree(people)
	people.set_process(false)
	people.setup(null, _fronts, _scooters)
	people.data = _data
	people.update_time(8 * 60)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var waited: PackedStringArray = []
	var longest := 0.0
	var least := INF
	var worst := ""
	for case in 150:
		var turn := rng.randf_range(-0.6, 0.6)
		var bend := rng.randf_range(-3.0, 7.0)
		var some: Array = []
		# In each second case the way of the people ends near the scooter. In each third case parked motorbikes and trees stand at both sides
		# of the way of the scooter, as near as TownPeople.ride_way() allows.
		var points := 60 if case % 4 < 2 else rng.randi_range(24, 32)
		for k in 2 + case % 2:
			var line := PackedVector2Array()
			var lifts := PackedFloat32Array()
			for i in points:
				var x := i - 20.0
				line.append(Vector2(x, 0.0) if x < bend else Vector2(bend, 0.0) + Vector2.RIGHT.rotated(turn) * (x - bend))
				lifts.append(0.0)
			var p := people._person()
			while p.is_empty():
				await wait_physics_frames(2)
				p = people._person()
			var sign := -1.0 if rng.randf() < 0.5 else 1.0
			var start := rng.randf_range(17.0, minf(31.0, points - 1.1))
			for other: Dictionary in some:
				while absf(float(other.at) - start) < 1.0:
					start = rng.randf_range(17.0, minf(31.0, points - 1.1))
			if k == 0 and points < 60:
				start = points - 1.0
				sign = 1.0
			p.merge({"line": line, "lifts": lifts, "at": start, "sign": sign, "speed": rng.randf_range(0.7, 1.2), "now": 0.0,
					"aside": 0.0, "stand": false, "face": Vector2(sign, 0.0), "y": 0.0}, true)
			for key: String in ["off", "pass", "goal"]:
				p.erase(key)
			people.people.append(p)
			people._place(p, 0.0)
			some.append(p)
		# From 2.2 m beside the line of the people, up to a line near it, and along it, also in its turn.
		var beside := rng.randf_range(-0.5, 0.7)
		var up := rng.randf_range(2.6, 4.4)
		var way := PackedVector2Array()
		for i in int(18.0 / SidewalkRide.STEP) + 1:
			var x := i * SidewalkRide.STEP
			var on := Vector2(x, 0.0) if x < bend else Vector2(bend, 0.0) + Vector2.RIGHT.rotated(turn) * (x - bend)
			way.append(on + Vector2(0.0, lerpf(-2.2, beside, smoothstep(0.0, up, x))))
		people.stuff.clear()
		if case % 3 == 0:
			for i in range(int((up + 0.5) / SidewalkRide.STEP), way.size() - 1, 3):
				var out := (way[i + 1] - way[i - 1]).normalized().orthogonal()
				for side: float in [-1.0, 1.0]:
					people.stuff.append([way[i] + out * side * (TownPeople.RIDE_WIDE / 2.0 + 0.3), 0.3])
		var ride := SidewalkRide.new()
		ride._join(way, PackedVector2Array(), PackedVector2Array())
		for i in ride._p.size():
			ride._y.append(0.0)
		ride.down = ride.length()
		people.riders = func() -> Array: return [] if ride.is_done() else [ride.poses_ahead()]
		var most_wait := 0.0
		var time := 0.0
		while not ride.is_done() and time < 40.0:
			time += 0.25
			people.step(0.25, Vector3(0.0, 1.6, 50.0))
			var here: Array = ride.pose(ride.at)
			var others := people.near(here[0], 7.0).map(func(one: Array) -> Array: return SidewalkRide.person(one[0], one[1]))
			for one: Array in others:
				var gap := SidewalkRide.circle_gap(here[0], here[1], one[0], 0.2)
				if gap < least and time > 1.0:
					least = gap
					worst = "case %d at %.1f s" % [case, time]
			ride.step(0.25, others)
			most_wait = maxf(most_wait, ride.waits)
		longest = maxf(longest, most_wait)
		if most_wait > 8.0 or not ride.is_done():
			waited.append("case %d: %.1f s" % [case, most_wait])
		people.riders = Callable()
		people.people.clear()
	gut.p("150 rides past some people: %d waits of more than 8 s, the longest %.1f s; the least gap %.2f m (%s)" % [waited.size(), longest, least, worst])
	assert_eq(waited, PackedStringArray(), "nobody waits for the other for a long time")
	assert_gt(least, 0.05, "no person goes into the scooter")


## A person who turns round, at the end of its way or on it, stays at its place: "aside" is measured to its left or its right.
func test_a_person_who_turns_round_does_not_jump() -> void:
	var line := PackedVector2Array()
	var lifts := PackedFloat32Array()
	for i in 20:
		line.append(Vector2(i, 0.0))
		lifts.append(0.0)
	var p := _people._person()
	while p.is_empty():
		await wait_physics_frames(2)
		p = _people._person()
	p.merge({"line": line, "lifts": lifts, "at": 17.0, "sign": 1.0, "speed": 1.0, "now": 0.0, "aside": 1.6, "stand": false,
			"face": Vector2.RIGHT, "y": 0.0}, true)
	_people.people.append(p)
	_people._place(p, 0.0)
	var most := 0.0
	for k in 24:
		var before := _people._place_of(p)
		_people.step(0.1, Vector3(0.0, 1.6, 50.0))
		most = maxf(most, _people._place_of(p).distance_to(before))
	gut.p("the most in one step of 0.1 s: %.2f m" % most)
	assert_eq(float(p.sign), -1.0, "it turned round")
	assert_lt(most, 0.2, "it does not jump")
	_people.people.clear()


## Plan 0038, R11: a person who waits at the curb, with its way across the way of the scooter, steps away from it. One who comes
## from behind goes past a scooter that stands. PT-112, 2026-12-27: in 7 of 24 runs, a person stood in the scooter, or the two
## waited for each other.
func test_a_person_at_the_curb_or_from_behind_does_not_go_into_the_scooter() -> void:
	for case: String in ["at the curb", "from behind"]:
		for side: float in [-0.13, 0.4]:
			var line := PackedVector2Array()
			var lifts := PackedFloat32Array()
			for i in 60:
				line.append(Vector2(10.0, i - 30.0 + side) if case == "at the curb" else Vector2(i, side))
				lifts.append(0.0)
			var p := _people._person()
			while p.is_empty():
				await wait_physics_frames(2)
				p = _people._person()
			p.merge({"line": line, "lifts": lifts, "at": 30.0 if case == "at the curb" else 2.0, "sign": 1.0, "speed": 0.0 if case == "at the curb" else 1.0,
					"now": 0.0, "aside": 0.0, "stand": false, "face": Vector2.DOWN if case == "at the curb" else Vector2.RIGHT, "y": 0.0}, true)
			_people.people.append(p)
			_people._place(p, 0.0)
			var ride := SidewalkRide.new()
			for i in int(20.0 / SidewalkRide.STEP) + 1:
				ride._p.append(Vector2(i * SidewalkRide.STEP, 0.0))
				ride._y.append(0.0)
			ride.down = ride.length()
			ride.at = 5.0 if case == "from behind" else 0.0
			_people.riders = func() -> Array: return [] if ride.is_done() else [ride.poses_ahead()]
			var least := INF
			var most_wait := 0.0
			var time := 0.0
			while not ride.is_done() and time < 60.0:
				time += 0.25
				_people.step(0.25, Vector3(0.0, 1.6, 50.0))
				var here: Array = ride.pose(ride.at)
				# A person of the play test stands in the way of the scooter for 15 s.
				var others := [SidewalkRide.person(Vector2(8.0, 0.0), Vector2.ZERO)] if case == "from behind" and time < 15.0 else []
				for one: Array in _people.near(here[0], 8.0):
					others.append(SidewalkRide.person(one[0], one[1]))
				var pose := ride.step(0.25, others)
				if time > 15.0 or case == "at the curb":
					most_wait = maxf(most_wait, ride.waits if time > 24.0 or case == "at the curb" else 0.0)
				for one: Array in _people.near(pose[0], 8.0):
					least = minf(least, SidewalkRide.circle_gap(pose[0], pose[1], one[0], 0.2))
			gut.p("a person %s, %.2f m to the side: %.1f s, the longest wait %.1f s, the least gap %.2f m" % [case, side, time, most_wait, least])
			assert_true(ride.is_done(), "the scooter gets past")
			assert_lt(most_wait, 8.0, "it does not wait for a long time")
			assert_gt(least, 0.05, "it does not touch the person")
			_people.riders = Callable()
			_people.people.clear()
