extends GutTest
## Plan 0009, R13, and report 0035, audit 4: the rows of parked motorbikes
## (data/world/parked_rows.json) follow the lines and the widths of the streets.
## Each row has its count, and no motorbike stands on a junction or on a hẻm:
## a row on Trần Hưng Đạo stood across Trương Công Định.

static var _world: VungTau
static var _parked: ParkedRows


func before_all() -> void:
	_world = VungTau.new()
	_world.data = GeoData.open()
	_world.data_lots = DataLots.new()
	_world.data_lots.setup(_world)
	_parked = ParkedRows.new()
	_parked.setup(_world)


func after_all() -> void:
	_parked.free()
	_world.data_lots.free()
	_world.free()


## The roads with the point on their carriageway: ["name (id)", ...].
static func _roads_at(p: Vector3) -> Array[String]:
	var q := Vector2(p.x, p.z)
	var found: Array[String] = []
	for road: Dictionary in _world.data.roads:
		var line := RoadBuilder.carriageway_line(road)
		var half := RoadBuilder.carriageway_half(road)
		for i in line.size() - 1:
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, line[i], line[i + 1])) < half:
				found.append("%s (%d)" % [road.name, road.id])
				break
	return found


func test_each_row_has_its_count_and_stays_off_the_roads() -> void:
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ParkedRows.PATH))
	for entry: Dictionary in parsed.rows:
		var points: Array = _parked.rows[entry.id].points
		assert_eq(points.size(), int(entry.count), "the row %s has its motorbikes" % entry.id)
		var on_road: Array[String] = []
		for p: Vector3 in points:
			var roads := _roads_at(p)
			if not roads.is_empty():
				on_road.append("%s on %s" % [Vector2(p.x, p.z).round(), ", ".join(roads)])
		assert_eq(on_road.size(), 0, "no motorbike of the row %s is on a road: %s" % [entry.id, "; ".join(on_road.slice(0, 4))])


## The top of the sidewalks that DataLots draws, as [[corner, corner, corner, corner] (Vector3), its box] in tiles of 32 m.
static func _drawn_walks() -> Dictionary:
	var out := {}
	var parsed: Dictionary = JSON.parse_string(GeoData.read_text(_world.data.root.path_join(DataLots.FILE)))
	for street: Dictionary in parsed.streets:
		var line := PackedVector2Array()
		for p: Array in street.get("line", []):
			line.append(Vector2(p[0], p[1]))
		for sidewalk: Dictionary in street.get("sidewalks", []):
			for quads: Array in DataLots.sidewalk_tops(DataLots.sidewalk_steps(line, sidewalk, null, {}), _world.ground_height):
				for quad: Array[Vector3] in quads:
					var key := Vector2i(floori(quad[0].x / 32.0), floori(quad[0].z / 32.0))
					(out.get_or_add(key, []) as Array).append(quad)
	return out


## The height of the drawn sidewalk at a point, or -INF.
static func _drawn_at(walks: Dictionary, p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	var here := Vector2i(floori(p.x / 32.0), floori(p.z / 32.0))
	var best := -INF
	for i in range(-1, 2):
		for k in range(-1, 2):
			for quad: Array[Vector3] in walks.get(here + Vector2i(i, k), []):
				for three: Array in [[0, 1, 2], [0, 2, 3]]:
					var a := quad[three[0]]
					var b := quad[three[1]]
					var c := quad[three[2]]
					if Geometry2D.point_is_inside_triangle(q, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
						var plane := Plane(a, b, c)
						best = maxf(best, (plane.d - plane.normal.x * p.x - plane.normal.z * p.z) / plane.normal.y)
	return best


## Report 0040: the wheels of the parked motorbikes stood 16 cm in the brick of the sidewalk.
func test_the_wheels_stand_on_the_sidewalk() -> void:
	var walks := _drawn_walks()
	var count := 0
	var wrong: Array[String] = []
	for id: String in _parked.rows:
		for at: Transform3D in _parked.rows[id].places:
			for z: float in [-ParkedRows.AXLE, ParkedRows.AXLE]:
				var wheel := at * Vector3(0.0, 0.0, z)
				var top := _drawn_at(walks, wheel)
				if top == -INF:
					continue
				count += 1
				if absf(wheel.y - top) > 0.03:
					wrong.append("%s at %s: %.2f m" % [id, Vector2(wheel.x, wheel.z).round(), wheel.y - top])
	var start := Time.get_ticks_usec()
	for at: Transform3D in _parked.rows["ba_cu_le_lai"].places:
		_world.data_lots.walk_top(Vector2(at.origin.x, at.origin.z))
	gut.p("walk_top(): %.0f microseconds" % (float(Time.get_ticks_usec() - start) / _parked.rows["ba_cu_le_lai"].places.size()))
	assert_gt(count, 100, "the test looks at wheels on the drawn sidewalks")
	assert_eq(wrong.size(), 0, "%d of %d wheels are not on the sidewalk: %s" % [wrong.size(), count, "; ".join(wrong.slice(0, 5))])


## A vehicle with one wheel on the curb leans, but it does not look as if it falls.
func test_a_parked_motorbike_does_not_lean_much() -> void:
	var steep := 0
	for id: String in _parked.rows:
		for at: Transform3D in _parked.rows[id].places:
			var lean := absf(rad_to_deg(asin(at.basis.z.y)))
			assert_lt(lean, 15.0, "%s at %s" % [id, at.origin.round()])
			steep += 1 if lean > 5.0 else 0
	gut.p("%d motorbikes lean more than 5 degrees" % steep)
	assert_almost_eq((_parked.rows["ba_cu_le_lai"].places[0] as Transform3D).basis.determinant(), 1.0, 0.001)


## The stools of a quán cóc stood 16 cm in the brick too.
func test_the_stalls_stand_on_the_sidewalk() -> void:
	var walks := _drawn_walks()
	var standing := Standing.load_file()
	var count := 0
	var worst := 0.0
	for stall: Array in standing.stalls:
		var at: Vector3 = stall[0]
		var top := _drawn_at(walks, at)
		if top == -INF:
			continue
		count += 1
		var parts := RoadBuilder.carriageway_parts(_world.data, _world.data.chunk_of(at.x, at.z))
		worst = maxf(worst, absf(ParkedRows.floor_at(_world, at, parts) - top))
	assert_gt(count, 5, "some stalls are on the drawn sidewalks")
	assert_lt(worst, 0.03, "each of the %d stalls stands on the sidewalk" % count)


## A person steps aside only on the same sidewalk. The height that the game draws changes along a sidewalk: it must not
## make one sidewalk two (PT-109 in CI, 2027-01-02: 4 people crossed in 225 s, and 19 before).
func test_a_sidewalk_is_one_sidewalk_for_a_person() -> void:
	var people := TownPeople.new()
	autofree(people)
	people.scooters = autofree(TownScooters.new())
	people.scooters.data = _world.data
	people.data = _world.data
	people._world = _world
	var asked := 0
	var wrong := 0
	for walk: Array in _world.data_lots._walks:
		var line: PackedVector2Array = walk[0]
		var curb: PackedVector2Array = walk[2]
		var d := (line[1] - line[0]).normalized()
		var out := Vector2(d.y, -d.x) * float(walk[1])
		for s: float in range(ceili(curb[0].x) + 1, floori(minf(curb[-1].x, line[0].distance_to(line[1]))) - 1, 5):
			var edge := DataLots._edge_at(curb, s)
			for part: float in [0.15, 0.5, 0.8]:
				var at := line[0] + d * s + out * lerpf(edge, float(walk[3]), part)
				var beside := at + d * 0.5 + out * 0.3
				var roads: Array = people.scooters._roads_near(at)
				if RoadBuilder.walk_lift(at, roads) != RoadBuilder.walk_lift(beside, roads):
					continue
				asked += 1
				var person := {"line": PackedVector2Array([at, at + d]), "lifts": PackedFloat32Array([people._lift(at), people._lift(at + d)]), "at": 0.0}
				if not people._is_free_ground(beside, person):
					wrong += 1
	gut.p("%d of %d places beside a person are not free" % [wrong, asked])
	assert_gt(asked, 50)
	assert_eq(wrong, 0)
