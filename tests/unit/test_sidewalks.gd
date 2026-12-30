extends GutTest
## Report 0035, D-0035-08: no sidewalk of the houses of the data (DataLots) is
## on the asphalt of another road, and each cut has a curb. The test reads the
## built data, and makes the asphalt of each road in another way than the game:
## a band along its middle line.

const ROOT := "res://data/geo/build"
## The strip goes at most this far on the asphalt (m): at a bend, the band of the
## test is a little wider than the road of the game.
const INTO_MOST_M := 0.15
## A smaller part of a strip does not count (m2).
const LEAST_AREA := 0.05

static var _data: GeoData
static var _streets: Array


func before_all() -> void:
	_data = GeoData.open(ROOT)
	_streets = JSON.parse_string(GeoData.read_text(ROOT.path_join(DataLots.FILE))).streets


static func _line_of(street: Dictionary) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p: Array in street.line:
		line.append(Vector2(p[0], p[1]))
	return line


## The places where a sidewalk is on another road: "street side road" -> m2.
func _places(cut: RoadCut) -> Dictionary:
	var bands := {}
	var places := {}
	for street: Dictionary in _streets:
		var own := DataLots.own_ways(street)
		var line := _line_of(street)
		for sidewalk: Dictionary in street.get("sidewalks", []):
			for step: Dictionary in DataLots.sidewalk_steps(line, sidewalk, cut, own):
				var at: PackedVector2Array = step.corners
				for road: Array in _roads_near(at[0], bands):
					if own.has(road[0]):
						continue
					for piece: PackedVector2Array in step.pieces:
						for band: PackedVector2Array in road[1]:
							for part in Geometry2D.intersect_polygons(piece, band):
								var name := "%s %s %d" % [street.id, sidewalk.side, road[0]]
								if absf(RoadCut.area(part)) >= LEAST_AREA:
									places[name] = places.get(name, 0.0) + absf(RoadCut.area(part))
	return places


## The roads with asphalt of the chunk of a point and the chunks round it: [id, bands].
func _roads_near(p: Vector2, bands: Dictionary) -> Array:
	var key := _data.chunk_of(p.x, p.y)
	if not bands.has(key):
		bands[key] = []
		var seen := {}
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for part: Array in _data.road_parts.get(key + Vector2i(dx, dz), []):
					var road: Dictionary = _data.roads[part[0]]
					if seen.has(part[0]) or road.type in RoadCut.FOOT_TYPES or road.get("tunnel", false):
						continue
					seen[part[0]] = true
					var line := RoadBuilder.carriageway_line(road)
					var box := Rect2(line[0], Vector2.ZERO)
					for q in line:
						box = box.expand(q)
					var half := RoadBuilder.carriageway_half(road)
					bands[key].append([int(road.id), Geometry2D.offset_polyline(line, half - INTO_MOST_M,
							Geometry2D.JOIN_MITER, Geometry2D.END_BUTT), box.grow(half + 12.0)])
	return bands[key].filter(func(road: Array) -> bool: return (road[2] as Rect2).has_point(p))


func test_no_sidewalk_is_on_the_asphalt_of_another_road() -> void:
	var cut := RoadCut.new()
	cut.add_chunks(_data, DataLots.chunks_of(_streets, _data))
	var before := _places(null)
	var after := _places(cut)
	gut.p("the places where a sidewalk is on another road: %d with no cut, %d with the cut" % [before.size(), after.size()])
	assert_gt(before.size(), 50, "the test finds the places of the strips with no cut")
	assert_eq(after.size(), 0, "the places where a sidewalk is on another road: %s" % [after])


## The strip has a curb along the road, at its two ends, and at each cut.
func test_each_cut_of_a_sidewalk_has_a_curb() -> void:
	var road := {"id": 7, "type": "residential", "width": 4.0, "points": [[20.0, 0.0, -20.0], [20.0, 0.0, 20.0]]}
	var data := GeoData.new()
	data.roads = [road]
	data.road_parts = {Vector2i(0, 0): [[0, 0, 1]]}
	var cut := RoadCut.new()
	cut.add_chunks(data, [Vector2i(0, 0)])
	var line := PackedVector2Array([Vector2(0, 0), Vector2(40, 0)])
	for side: String in ["left", "right"]:
		var steps := DataLots.sidewalk_steps(line, {"side": side, "curb": [[0.0, 3.0], [40.0, 3.0]], "front_m": 7.0}, cut, {})
		var area := 0.0
		var along := 0.0
		var across := 0.0
		for step: Dictionary in steps:
			for piece: PackedVector2Array in step.pieces:
				assert_gt(RoadCut.area(piece), 0.0)
				area += RoadCut.area(piece)
			for curb: Array in step.curbs:
				var d: Vector2 = curb[1] - curb[0]
				along += absf(d.x)
				across += absf(d.y)
				if absf(d.y) > 0.01:
					assert_true([0.0, 18.0, 22.0, 40.0].any(func(x: float) -> bool: return absf(curb[0].x - x) < 0.01), str(curb))
		assert_almost_eq(area, 36.0 * 4.0, 0.01, "%s: the strip from 3 m to 7 m, with no part on the road" % side)
		assert_almost_eq(along, 36.0, 0.01, "%s: the curb along the road" % side)
		assert_almost_eq(across, 16.0, 0.01, "%s: the curb at the two ends and at the two sides of the cut" % side)
	assert_eq(DataLots.sidewalk_steps(line, {"side": "left", "curb": [[0.0, 3.0], [40.0, 3.0]], "front_m": 7.0}, cut, {7: true})[10].pieces.size(), 1)


## Plan 0032, Q9 to Q13: the line of the lots stays when the street moves, and
## the strip goes from the new curb to the front of the houses.
## Report 0035, audit 5: the strip had the height of the ground only at the curb
## and at the front of the houses. On a wide sidewalk the ground between them was
## higher, and came through (Ba Cu at Trần Hưng Đạo): 136 of 5 496 steps.
func test_no_ground_comes_through_a_sidewalk() -> void:
	var height := func(x: float, z: float) -> float: return _data.height_at(x, z, true)
	var count := 0
	var through: Array = []
	var quads_made := 0
	for street: Dictionary in _streets:
		var cut := RoadCut.new()
		cut.add_chunks(_data, DataLots.chunks_of([street], _data))
		for sidewalk: Dictionary in street.get("sidewalks", []):
			var steps := DataLots.sidewalk_steps(_line_of(street), sidewalk, cut, DataLots.own_ways(street))
			var tops := DataLots.sidewalk_tops(steps, height)
			for i in steps.size():
				count += 1
				quads_made += tops[i].size()
				var most := -INF
				var at := Vector2.ZERO
				for piece: PackedVector2Array in steps[i].pieces:
					for p in _grid_in(piece, 0.5):
						var over: float = height.call(p.x, p.y) - DataLots._on_quads(p, tops[i]).y
						if over > most:
							most = over
							at = p
				if most > -0.01:
					through.append("%s %s %.2f m at %s" % [street.name, sidewalk.side, most, at])
	gut.p("%d steps in %d quads; with the ground nearer than 1 cm to the top: %d" % [count, quads_made, through.size()])
	assert_gt(count, 5000)
	assert_eq(through, [], "the ground is under each sidewalk")


## The points of a grid that are in a convex shape.
static func _grid_in(shape: PackedVector2Array, step: float) -> PackedVector2Array:
	var box := Rect2(shape[0], Vector2.ZERO)
	for p in shape:
		box = box.expand(p)
	var out := PackedVector2Array()
	var x := box.position.x + step / 4.0
	while x < box.end.x:
		var z := box.position.y + step / 4.0
		while z < box.end.y:
			if RoadCut.has_point(shape, Vector2(x, z)):
				out.append(Vector2(x, z))
			z += step
		x += step
	return out


func test_a_sidewalk_goes_from_the_curb_of_the_moved_street() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(60, 0)])
	var steps := DataLots.sidewalk_steps(line, {"side": "right", "front_m": 7.0,
			"curb": [[10.0, 3.0], [20.0, 3.0], [30.0, 5.0], [40.0, 6.8], [50.0, 6.8]]}, null, {})
	var area := 0.0
	for step: Dictionary in steps:
		for piece: PackedVector2Array in step.pieces:
			area += RoadCut.area(piece)
		for p: PackedVector2Array in [step.corners]:
			assert_between(p[0].x, 9.99, 50.01, "the strip starts and ends with the curb")
	# From 40 m on, the strip is only 0.2 m wide: none.
	assert_almost_eq(area, 4.0 * 10.0 + 3.0 * 10.0 + 1.1 * 10.0, 0.2, "the area of the strip")


## Report 0035, audit 5: a footway of the map that crosses a street (Lê Lợi) made
## a gap in its sidewalks. A side road makes one, and a way for people does not.
func test_a_way_for_people_does_not_stop_the_sidewalk_of_a_street() -> void:
	var street := {"id": 1, "type": "tertiary", "width": 14.0, "sidewalk": "both", "points": [[-30.0, 0.0, 0.0], [30.0, 0.0, 0.0]]}
	var line := RoadBuilder._dense(PackedVector3Array([Vector3(-30, 0, 0), Vector3(30, 0, 0)]), 0.5)
	var gaps := {}
	for type: String in ["footway", "path", "steps", "residential"]:
		var data := GeoData.new()
		data.roads = [street, {"id": 2, "type": type, "width": 3.0, "points": [[0.0, 0.0, -20.0], [0.0, 0.0, 20.0]]}]
		data.road_parts = {Vector2i(0, 0): [[0, 0, 1], [1, 0, 1]]}
		gaps[type] = RoadBuilder._sidewalk_runs(line, 5.0, 1.0, PackedFloat32Array(), Vector3.ZERO,
				RoadBuilder._carriageways(data, Vector2i(0, 0)), 0).size() - 1
	assert_eq(gaps, {"footway": 0, "path": 0, "steps": 0, "residential": 2}, "the changes along the sidewalk")


## Two roads end in a street side by side. Between them, a short piece of its sidewalk stood alone on the asphalt, up to 0.4 m high, and
## I rode over it (PT-99, the roundabout Paradise). A long piece is a real sidewalk.
func test_no_short_piece_of_a_sidewalk_stands_alone_in_a_junction() -> void:
	var line := RoadBuilder._dense(PackedVector3Array([Vector3(-30, 0, 0), Vector3(30, 0, 0)]), 0.5)
	var pieces := {}
	for free: float in [2.0, 3.5, 6.0]:
		var x := 2.0 + free / 2.0
		var data := GeoData.new()
		data.roads = [{"id": 1, "type": "tertiary", "width": 14.0, "sidewalk": "both", "points": [[-30.0, 0.0, 0.0], [30.0, 0.0, 0.0]]},
				{"id": 2, "type": "residential", "width": 4.0, "points": [[-x, 0.0, 0.0], [-x, 0.0, 20.0]]},
				{"id": 3, "type": "residential", "width": 4.0, "points": [[x, 0.0, 0.0], [x, 0.0, 20.0]]}]
		data.road_parts = {Vector2i(0, 0): [[0, 0, 1], [1, 0, 1], [2, 0, 1]]}
		var runs := RoadBuilder._sidewalk_runs(line, 5.0, 1.0, PackedFloat32Array(), Vector3.ZERO, RoadBuilder._carriageways(data, Vector2i(0, 0)), 0)
		pieces[free] = runs.filter(func(run: Array) -> bool: return float(run[0]) > 0.0).size()
	assert_eq(pieces, {2.0: 2, 3.5: 2, 6.0: 3}, "the pieces of the sidewalk")


## PT-99, CI run 52725307818 (2026-12-30): the width of Thùy Vân was 12 m for the rider of the play tests, with 8 m between the curbs,
## and it rode along the far curb, into the trunk of a tree.
func test_the_width_of_the_asphalt_goes_from_curb_to_curb() -> void:
	var known := 0
	for road: Dictionary in _data.roads:
		# The tool of the roads writes the width of some streets.
		if road.has("asphalt"):
			known += 1
			assert_almost_eq(GeoData.asphalt_of(road), float(road.asphalt), 0.01, "the asphalt of %s" % road.name)
	assert_gt(known, 30, "roads with a known width of the asphalt")
	var road := _data.road_at(2252.8, 102.9)
	assert_eq(str(road.get("name", "")), "Thùy Vân")
	assert_almost_eq(GeoData.asphalt_of(road), 8.0, 0.01, "the asphalt of Thùy Vân at the place of the touch")
	assert_eq(GeoData.asphalt_of({}, 3.0), 3.0, "no road")
