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
	_parked = ParkedRows.new()
	_parked.setup(_world)


func after_all() -> void:
	_parked.free()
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
