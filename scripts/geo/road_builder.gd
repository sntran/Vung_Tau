class_name RoadBuilder
extends RefCounted
## Makes the road meshes of one ground chunk (plan 0005, R11).
##
## Main roads are asphalt with lane lines. A hẻm is concrete. A road with the
## sidewalk flag has a gutter, a curb of 0.15 m, and a sidewalk at each side
## (plan 0037, R6 and R7: data/look/streets.json has the streets with brick and the
## ones with lines along their edges). The functions use no nodes, so a worker
## thread can run them, after VungTau called looks().

## The road surface is this much above the ground, so that it does not flicker.
const LIFT := 0.04
## The size of one copy of a texture of the road surfaces (m).
const TEXTURE_M := 4.0
const CURB := 0.15
const SIDEWALK_WIDTH := 2.0
## A piece of a sidewalk between two other roads that is shorter than this is no sidewalk (m).
const LEAST_WALK_M := 4.0
## _sidewalk_runs() looks for the roads near this many points of its line at one time.
const NEAR_POINTS := 16
## A road with a sidewalk must be at least this wide.
const MIN_SIDEWALK_ROAD := 7.0
const LINE_WIDTH := 0.12
const DASH := 3.0
## The slanted curb of pale concrete, from the asphalt up to the sidewalk (m), as in the photos of Ba Cu and Trương Công
## Định: a scooter goes up on it (plan 0038, R11).
const GUTTER := 0.4
const LOOKS := "res://data/look/streets.json"
## A road with one direction that is at least this wide has lines along its edges, and one
## that is at least LANES_HALF wide has a line between its lanes (m, half of the carriageway).
const EDGE_HALF := 5.0
const LANES_HALF := 3.4
## The paint of the lines (sRGB): yellow between two directions, white in the others.
const YELLOW := Color(0.76, 0.6, 0.22)
const WHITE := Color(0.84, 0.83, 0.79)
const ASPHALT_TYPES := ["motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential",
		"living_street", "service"]
const LINE_TYPES := ["motorway", "trunk", "primary", "secondary", "tertiary"]
const DIRT_TYPES := ["path", "track"]
## The size of a cell in the search for the asphalt near a hẻm (m).
const ASPHALT_CELL := 16.0
## A piece of a surface smaller than this (m²) goes out: a sliver at an edge of the asphalt.
const LEAST_PIECE := 0.01
## A way with "paved" (the footways and the pedestrian ways in a park,
## tools/geo/build.py) has tiles, not concrete (report 0026, D-0026-17: the paths
## of the park of Bãi Trước looked like gravel).


static var _looks := {}


## The streets of data/look/streets.json: {"brick": {name: true}, "tiles": ..., "edge_lines": ..., "lane_lines": ...}.
static func looks() -> Dictionary:
	if _looks.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOOKS))
		var made := {"brick": {}, "tiles": {}, "edge_lines": {}, "lane_lines": {}}
		if parsed is Dictionary:
			for key: String in made:
				for name: String in parsed.get(key, {}).get("streets", []):
					made[key][name] = true
		_looks = made
	return _looks


## Returns {"asphalt", "concrete", "dirt", "paving", "sidewalk", "lines"}: each one is
## mesh arrays or null. "collision" is a PackedVector3Array of triangles for
## the sidewalks and the curbs. The positions are from "origin".
static func build(data: GeoData, key: Vector2i, origin: Vector3) -> Dictionary:
	var parts := {"asphalt": _Strip.new(), "concrete": _Strip.new(), "dirt": _Strip.new(), "paving": _Strip.new(),
			"sidewalk": _Strip.new(), "lines": _Strip.new()}
	var collision := PackedVector3Array()
	var others: Array = []
	var asphalt := {}
	for part: Array in data.road_parts.get(key, []):
		var road: Dictionary = data.roads[part[0]]
		var points: Array = road.points
		var line := PackedVector3Array()
		for i in range(part[1], part[2] + 1):
			var p: Array = points[i]
			line.append(Vector3(p[0], p[1], p[2]) - origin)
		if line.size() < 2:
			continue
		var kind: String = road.type
		var width: float = road.width
		var surface := surface_of(road)
		var half := width / 2.0
		var sidewalk := str(road.get("sidewalk", ""))
		if sidewalk != "" and width >= MIN_SIDEWALK_ROAD:
			var sides: Array[float] = []
			if sidewalk in ["both", "left"]:
				sides.append(-1.0)
			if sidewalk in ["both", "right"]:
				sides.append(1.0)
			var left_edge := -curb(road, -1.0)
			var right_edge := curb(road, 1.0)
			parts[surface].ribbon(line, left_edge, right_edge, LIFT, LIFT)
			var street := str(road.get("name", ""))
			parts.sidewalk.color = Color(1.0 if looks().brick.has(street) else 0.0, 1.0 if looks().tiles.has(street) else 0.0, 0.0)
			if others.is_empty():
				others = _carriageways(data, key)
			var dense := _dense(line, 0.5)
			for side: float in sides:
				var a := curb(road, side) * side
				# Report 0026, D-0026-30 (audit 6): a sidewalk stops where it is
				# on the carriageway of another road (a junction); there the road
				# has its surface to its edge. A sidewalk that started at the node
				# of a junction went across the other roads.
				var widths := _walk_widths(road, side, part[1], line)
				var runs := _sidewalk_runs(dense, a, side, widths, origin, others, part[0])
				for r in runs.size():
					var run: Array = runs[r]
					var walk: float = run[0]
					var run_line: PackedVector3Array = run[1]
					var b := a + absf(walk) * side
					if walk > 0.0:
						# The slanted curb and the sidewalk top.
						var low := a - GUTTER * side
						var first := parts.sidewalk.vertices.size() as int
						if side > 0.0:
							parts.sidewalk.ribbon(run_line, low, a, LIFT, LIFT + CURB, 0.0, a, side)
						else:
							parts.sidewalk.ribbon(run_line, a, low, LIFT + CURB, LIFT, 0.0, a, side)
						parts.sidewalk.ribbon(run_line, minf(a, b), maxf(a, b), LIFT + CURB, LIFT + CURB, 0.0, a, side)
						collision.append_array(parts.sidewalk.vertices.slice(first))
						# Report 0009, D-0009-29: a curb at each end, not a gap over the ground.
						# A sidewalk that goes on in the next chunk has none there. Next to a
						# narrower sidewalk, only the part past it has a curb.
						if r > 0 or part[1] == 0:
							var from := a + clampf(float(runs[r - 1][0]) if r > 0 else 0.0, 0.0, walk) * side
							if from != b:
								parts.sidewalk.end_wall(run_line, minf(from, b), maxf(from, b), LIFT, LIFT + CURB, true)
								if from == a:
									parts.sidewalk.end_slope(run_line, low, a, LIFT, LIFT + CURB, true)
						if r < runs.size() - 1 or part[2] == points.size() - 1:
							var from := a + clampf(float(runs[r + 1][0]) if r < runs.size() - 1 else 0.0, 0.0, walk) * side
							if from != b:
								parts.sidewalk.end_wall(run_line, minf(from, b), maxf(from, b), LIFT, LIFT + CURB, false)
								if from == a:
									parts.sidewalk.end_slope(run_line, low, a, LIFT, LIFT + CURB, false)
					elif walk < 0.0:
						parts[surface].ribbon(run_line, minf(a, b), maxf(a, b), LIFT, LIFT)
			if kind in LINE_TYPES:
				_lines(parts.lines, line, minf(-left_edge, right_edge), road)
		elif surface == "asphalt":
			parts[surface].ribbon(line, -half, half, LIFT, LIFT)
			if kind in LINE_TYPES:
				_lines(parts.lines, line, half, road)
		else:
			# Report 0009, D-0009-29: the concrete of a hẻm, the earth of a path,
			# and the tiles of a park stop at the asphalt of another road. They
			# went to its middle line, and they looked like ground on the asphalt.
			if asphalt.is_empty():
				asphalt = _asphalt_cells(data, key, origin)
			parts[surface].ribbon_outside(line, -half, half, LIFT, asphalt)
			if kind in LINE_TYPES:
				_lines(parts.lines, line, half, road)
	# Plan 0038, audit 1 (D-0038-04): where the ground beside a sidewalk is too low, its edge goes down to it on a slope.
	parts.sidewalk.color = Color(0.0, 0.0, 0.0)
	var from_slopes := parts.sidewalk.vertices.size() as int
	parts.sidewalk.slopes(data.walk_slopes.get(key, []), origin)
	collision.append_array(parts.sidewalk.vertices.slice(from_slopes))
	var result := {"collision": collision}
	for name: String in parts:
		result[name] = parts[name].arrays()
	return result


## The surface of a road: "asphalt", "concrete", "dirt", or "paving".
static func surface_of(road: Dictionary) -> String:
	if road.get("paved", false):
		return "paving"
	if road.hem:
		return "concrete"
	var kind: String = road.type
	return "dirt" if kind in DIRT_TYPES else ("asphalt" if kind in ASPHALT_TYPES else "concrete")


## The asphalt of the chunk and of the chunks round it, as the game draws it:
## a quad (x, z from "origin") for each segment of a road, in each cell of
## ASPHALT_CELL m that its box touches. The asphalt goes to the outer edge of
## the sidewalks: build() stops a sidewalk at a hẻm, and the asphalt goes on there.
static func _asphalt_cells(data: GeoData, key: Vector2i, origin: Vector3) -> Dictionary:
	var cells := {}
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for part: Array in data.road_parts.get(key + Vector2i(dx, dz), []):
				var road: Dictionary = data.roads[part[0]]
				if surface_of(road) != "asphalt":
					continue
				var line := PackedVector3Array()
				for i in range(part[1], part[2] + 1):
					var p: Array = road.points[i]
					line.append(Vector3(p[0], p[1], p[2]) - origin)
				if line.size() < 2:
					continue
				var half := float(road.width) / 2.0
				var sides := _Strip._sides(line)
				for i in line.size() - 1:
					var quad := PackedVector2Array()
					for corner: Vector3 in [line[i] - sides[i] * half, line[i] + sides[i] * half,
							line[i + 1] + sides[i + 1] * half, line[i + 1] - sides[i + 1] * half]:
						quad.append(Vector2(corner.x, corner.z))
					var box := Rect2(quad[0], Vector2.ZERO).expand(quad[1]).expand(quad[2]).expand(quad[3])
					for cell: Vector2i in _cells_of(box):
						cells.get_or_add(cell, []).append(quad)
	# Never empty: build() makes the cells one time for a chunk.
	cells["made"] = true
	return cells


static func _cells_of(box: Rect2) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cx in range(floori(box.position.x / ASPHALT_CELL), floori(box.end.x / ASPHALT_CELL) + 1):
		for cz in range(floori(box.position.y / ASPHALT_CELL), floori(box.end.y / ASPHALT_CELL) + 1):
			result.append(Vector2i(cx, cz))
	return result


## The distance from the line of a road to its curb on a side (-1 left, 1 right),
## or to the edge of the road on a side with no sidewalk (m).
static func curb(road: Dictionary, side: float) -> float:
	var half := float(road.width) / 2.0
	if float(road.width) >= MIN_SIDEWALK_ROAD and str(road.get("sidewalk", "")) in ["both", "left" if side < 0.0 else "right"]:
		return half - SIDEWALK_WIDTH
	return half


## The width of the sidewalk of a side at "s" meters along a road (m): plan
## 0032, Q14: where the fronts of 2019 leave less than SIDEWALK_WIDTH, the
## sidewalk is narrower ("narrow_walks" of the road, tools/geo/geodata/narrow_walks.py).
static func walk_width(road: Dictionary, side: float, s: float) -> float:
	for place: Array in road.get("narrow_walks", []):
		if str(place[0]) == ("left" if side < 0.0 else "right") and s >= float(place[1]) and s <= float(place[2]):
			return float(place[3])
	return SIDEWALK_WIDTH


## The width of the sidewalk at each point of _dense(line, 0.5). "line" starts
## at the point "first" of the road. Empty: SIDEWALK_WIDTH everywhere.
static func _walk_widths(road: Dictionary, side: float, first: int, line: PackedVector3Array) -> PackedFloat32Array:
	var widths := PackedFloat32Array()
	if road.get("narrow_walks", []).is_empty():
		return widths
	var s := 0.0
	for i in range(1, first + 1):
		s += Vector2(road.points[i][0] - road.points[i - 1][0], road.points[i][2] - road.points[i - 1][2]).length()
	var dense := _dense(line, 0.5)
	for i in dense.size():
		if i > 0:
			s += Vector2(dense[i].x - dense[i - 1].x, dense[i].z - dense[i - 1].z).length()
		widths.append(walk_width(road, side, s))
	return widths


## The middle line of the carriageway of a road (the road without its
## sidewalks), game x, z. A road with one sidewalk has its carriageway on the
## other side of its line.
static func carriageway_line(road: Dictionary) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p: Array in road.points:
		line.append(Vector2(float(p[0]), float(p[2])))
	var side := (curb(road, 1.0) - curb(road, -1.0)) / 2.0
	if side == 0.0:
		return line
	var moved := PackedVector2Array()
	for i in line.size():
		var d := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		moved.append(line[i] + Vector2(-d.y, d.x) * side)
	return moved


## Half the width of the carriageway of a road, from its middle line (m).
static func carriageway_half(road: Dictionary) -> float:
	return (curb(road, 1.0) + curb(road, -1.0)) / 2.0


## The carriageways of the roads of the chunk and of the chunks round it:
## [road index, middle line (x, z), half width, box]. With "foot" also the ways for
## people: they do not stop the sidewalk of a street, but no motorbike parks on them.
static func _carriageways(data: GeoData, key: Vector2i, foot := false) -> Array:
	var result: Array = []
	var seen := {}
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for part: Array in data.road_parts.get(key + Vector2i(dx, dz), []):
				if seen.has(part[0]):
					continue
				seen[part[0]] = true
				var road: Dictionary = data.roads[part[0]]
				if not foot and road.type in RoadCut.FOOT_TYPES:
					continue
				var half := carriageway_half(road)
				var points := carriageway_line(road)
				var box := Rect2(points[0], Vector2.ZERO)
				for q in points:
					box = box.expand(q)
				result.append([part[0], points, half, box.grow(half)])
	return result


## The runs of a line with one width of the sidewalk: [[width, line], ...]. The
## width is 0 where there is no room for a sidewalk, and it is less than 0 where
## the sidewalk is on the carriageway of another road: there the road has its
## surface. "curb_at" is the offset of the curb from the line, on the side "side",
## and "widths" is from _walk_widths(). A segment has the less of the widths at
## its two ends. Two runs that meet share their point.
static func _sidewalk_runs(line: PackedVector3Array, curb_at: float, side: float, widths: PackedFloat32Array,
		origin: Vector3, others: Array, road: int) -> Array:
	var sides := _Strip._sides(line)
	var runs: Array = []
	var before := 0.0
	# The straight parts of the other roads: [one end, the other end, half the width, box]. Each NEAR_POINTS points of the line
	# look only at the parts that are near them: with all the parts, a chunk took up to 380 ms.
	var reach := absf(curb_at) + SIDEWALK_WIDTH
	var whole := _box_of(line, 0, line.size(), origin).grow(reach)
	var parts: Array = []
	for other: Array in others:
		if other[0] == road or not whole.intersects(other[3]):
			continue
		var points: PackedVector2Array = other[1]
		for j in points.size() - 1:
			var box := Rect2(points[j], Vector2.ZERO).expand(points[j + 1]).grow(float(other[2]))
			if whole.intersects(box):
				parts.append([points[j], points[j + 1], float(other[2]), box])
	var near: Array = []
	for i in line.size():
		if i % NEAR_POINTS == 0:
			var box := _box_of(line, i, mini(i + NEAR_POINTS, line.size()), origin).grow(reach)
			near = parts.filter(func(part: Array) -> bool: return box.intersects(part[3]))
		var width := widths[i] if not widths.is_empty() else SIDEWALK_WIDTH
		# The surface of the road goes to its full width at a junction.
		if not near.is_empty():
			for offset: float in [0.1, SIDEWALK_WIDTH / 2.0, SIDEWALK_WIDTH - 0.1]:
				var p := line[i] + sides[i] * (curb_at + offset * side) + origin
				if _on_a_part(Vector2(p.x, p.z), near):
					width = -SIDEWALK_WIDTH
					break
		if i > 0:
			var segment := minf(before, width)
			if runs.is_empty() or float(runs[runs.size() - 1][0]) != segment:
				runs.append([segment, PackedVector3Array([line[i - 1]])])
			var last: PackedVector3Array = runs[runs.size() - 1][1]
			last.append(line[i])
			runs[runs.size() - 1][1] = last
		before = width
	# A small island in the asphalt of a junction goes out: the town had 43 of them. At the roundabout Paradise, one was 0.4 m above the
	# asphalt beside it, and I rode over it (PT-99, 2026-12-28).
	for r in range(1, runs.size() - 1):
		if float(runs[r][0]) > 0.0 and float(runs[r - 1][0]) < 0.0 and float(runs[r + 1][0]) < 0.0 and _length(runs[r][1]) < LEAST_WALK_M:
			runs[r][0] = -SIDEWALK_WIDTH
	# The points of the dense line on a straight part go: each run keeps its
	# ends and its turns (more points made S5 27 000 triangles more, PT-73).
	for run: Array in runs:
		run[1] = _corners(run[1])
	return runs


## The box of some points of a line (game x, z).
static func _box_of(line: PackedVector3Array, from: int, to: int, origin: Vector3) -> Rect2:
	var box := Rect2(line[from].x + origin.x, line[from].z + origin.z, 0.0, 0.0)
	for i in range(from + 1, to):
		box = box.expand(Vector2(line[i].x + origin.x, line[i].z + origin.z))
	return box


## True when the point (x, z) is on one of these parts of the carriageways.
static func _on_a_part(q: Vector2, parts: Array) -> bool:
	for part: Array in parts:
		if (part[3] as Rect2).has_point(q) and q.distance_to(Geometry2D.get_closest_point_to_segment(q, part[0], part[1])) < float(part[2]):
			return true
	return false


## True when the point (x, z) is on the carriageway of a road that is not "road".
static func _on_another(q: Vector2, others: Array, road: int) -> bool:
	for other: Array in others:
		if other[0] == road or not (other[3] as Rect2).has_point(q):
			continue
		var points: PackedVector2Array = other[1]
		for j in points.size() - 1:
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, points[j], points[j + 1])) < float(other[2]):
				return true
	return false


## The carriageways within "reach" m of a place (x, z of the game) of the roads
## that are not "road": for on_another_road().
static func carriageways_near(data: GeoData, place: Vector2, reach: float, road: Dictionary) -> Array:
	var area := Rect2(place, Vector2.ZERO).grow(reach)
	var own := data.roads.find(road)
	return _carriageways(data, data.chunk_of(place.x, place.y), true).filter(func(other: Array) -> bool:
		return other[0] != own and area.intersects(other[3]))


## True when the point (x, z of the game) is on one of the carriageways of carriageways_near().
static func on_another_road(q: Vector2, others: Array) -> bool:
	return _on_another(q, others, -1)


## The straight parts of the roads for vehicles in a chunk: [one end, the other end (game
## x, z, the middle of the carriageway), half the carriageway and "more" m, half the
## carriageway, true with a sidewalk on its left, on its right].
static func carriageway_parts(data: GeoData, key: Vector2i, more := 0.0) -> Array:
	var out: Array = []
	for part: Array in data.road_parts.get(key, []):
		var road: Dictionary = data.roads[part[0]]
		if str(road.type) in RoadCut.FOOT_TYPES:
			continue
		var line := carriageway_line(road)
		var half := carriageway_half(road)
		var full := float(road.width) / 2.0
		for i in range(part[1], part[2]):
			out.append([line[i], line[i + 1], half + more, half, curb(road, -1.0) < full, curb(road, 1.0) < full])
	return out


## The height of the sidewalk over the ground at a point (game x, z): 0 where these
## roads (carriageway_parts()) have no sidewalk (m).
static func walk_lift(p: Vector2, parts: Array) -> float:
	var out := 0.0
	for part: Array in parts:
		var q := Geometry2D.get_closest_point_to_segment(p, part[0], part[1])
		var far := q.distance_to(p)
		if far < float(part[3]):
			return LIFT
		if far <= float(part[3]) + SIDEWALK_WIDTH:
			var way: Vector2 = part[1] - part[0]
			if bool(part[5] if (p - q).dot(Vector2(-way.y, way.x)) > 0.0 else part[4]):
				out = LIFT + CURB
	return out


static func _length(line: PackedVector3Array) -> float:
	var out := 0.0
	for i in line.size() - 1:
		out += line[i].distance_to(line[i + 1])
	return out


static func _corners(line: PackedVector3Array) -> PackedVector3Array:
	if line.size() <= 2:
		return line
	var out := PackedVector3Array([line[0]])
	for i in range(1, line.size() - 1):
		var a := (line[i] - out[out.size() - 1]).normalized()
		var b := (line[i + 1] - line[i]).normalized()
		if a.dot(b) < 0.99999:
			out.append(line[i])
	out.append(line[line.size() - 1])
	return out


static func _dense(line: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in line.size() - 1:
		var n := maxi(1, ceili(line[i].distance_to(line[i + 1]) / step))
		for k in n:
			out.append(line[i].lerp(line[i + 1], float(k) / n))
	out.append(line[line.size() - 1])
	return out


## The lines of a road ("half": half of its carriageway): along its edges on a large
## road only, a dashed yellow line between two directions, and a dashed white one
## between the lanes of a wide road with one direction.
static func _lines(strip: _Strip, line: PackedVector3Array, half: float, road: Dictionary) -> void:
	var oneway: bool = road.get("oneway", false)
	if looks().edge_lines.has(str(road.get("name", ""))) or (oneway and half >= EDGE_HALF):
		strip.color = WHITE
		var edge := half - GUTTER - 0.2
		strip.ribbon(line, -edge - LINE_WIDTH / 2.0, -edge + LINE_WIDTH / 2.0, LIFT + 0.006, LIFT + 0.006)
		strip.ribbon(line, edge - LINE_WIDTH / 2.0, edge + LINE_WIDTH / 2.0, LIFT + 0.006, LIFT + 0.006)
	var lanes := int(road.get("lanes", 0))
	if not oneway and lanes >= 4 and looks().lane_lines.has(str(road.get("name", ""))):
		# Two full lines in the middle, and white dashes between the lanes of each direction.
		strip.color = YELLOW
		for side: float in [-1.0, 1.0]:
			strip.ribbon(line, side * LINE_WIDTH - LINE_WIDTH / 2.0, side * LINE_WIDTH + LINE_WIDTH / 2.0, LIFT + 0.006, LIFT + 0.006)
		strip.color = WHITE
		for side: float in [-1.0, 1.0]:
			for k in range(1, lanes / 2):
				var at := side * k * 2.0 * half / lanes
				strip.ribbon(line, at - LINE_WIDTH / 2.0, at + LINE_WIDTH / 2.0, LIFT + 0.006, LIFT + 0.006, DASH)
	elif not oneway or half >= LANES_HALF:
		strip.color = WHITE if oneway else YELLOW
		strip.ribbon(line, -LINE_WIDTH / 2.0, LINE_WIDTH / 2.0, LIFT + 0.006, LIFT + 0.006, DASH)


## A set of triangles for one material.
class _Strip:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	## With a color, each new vertex gets it.
	var color: Variant = null
	var colors := PackedColorArray()

	## A flat strip along the line from the offset "left" to "right" (meters to
	## the right side of the line). With "dash", only every other part of
	## "dash" meters has the strip. With "side" (-1 or 1), the texture is in meters:
	## x from the curb at the offset "curb_at" to this side, y along the line.
	func ribbon(line: PackedVector3Array, left: float, right: float, lift_left: float, lift_right: float,
			dash := 0.0, curb_at := 0.0, side := 0.0) -> void:
		var sides := _sides(line)
		var distance := 0.0
		for i in line.size() - 1:
			var length := line[i].distance_to(line[i + 1])
			if dash > 0.0 and int(floor((distance + length / 2.0) / dash)) % 2 == 1:
				distance += length
				continue
			var a0 := line[i] + sides[i] * left + Vector3(0, lift_left, 0)
			var a1 := line[i] + sides[i] * right + Vector3(0, lift_right, 0)
			var b0 := line[i + 1] + sides[i + 1] * left + Vector3(0, lift_left, 0)
			var b1 := line[i + 1] + sides[i + 1] * right + Vector3(0, lift_right, 0)
			# The texture in meters, both ways (report 0026, D-0026-18: from 0 to 1
			# across the whole road, the grain of the asphalt was ten times too
			# large, and the roads looked like gravel).
			var v0 := distance / TEXTURE_M
			var v1 := (distance + length) / TEXTURE_M
			var u0 := left / TEXTURE_M
			var u1 := right / TEXTURE_M
			if side != 0.0:
				u0 = (left - curb_at) * side
				u1 = (right - curb_at) * side
				v0 = distance
				v1 = distance + length
			_quad(a0, a1, b0, b1, Vector2(u0, v0), Vector2(u1, v0), Vector2(u0, v1), Vector2(u1, v1))
			distance += length

	## A flat strip as ribbon(), without its parts that are on the asphalt of
	## another road ("asphalt": RoadBuilder._asphalt_cells()).
	func ribbon_outside(line: PackedVector3Array, left: float, right: float, lift: float, asphalt: Dictionary) -> void:
		var sides := _sides(line)
		var up := Vector3(0, lift, 0)
		var distance := 0.0
		for i in line.size() - 1:
			var length := line[i].distance_to(line[i + 1])
			var a0 := line[i] + sides[i] * left + up
			var a1 := line[i] + sides[i] * right + up
			var b0 := line[i + 1] + sides[i + 1] * left + up
			var b1 := line[i + 1] + sides[i + 1] * right + up
			var from := Vector2(left, distance) / TEXTURE_M
			var to := Vector2(right, distance + length) / TEXTURE_M
			distance += length
			var whole := PackedVector2Array([Vector2(a0.x, a0.z), Vector2(a1.x, a1.z), Vector2(b1.x, b1.z), Vector2(b0.x, b0.z)])
			var box := Rect2(whole[0], Vector2.ZERO).expand(whole[1]).expand(whole[2]).expand(whole[3])
			var pieces: Array[PackedVector2Array] = [whole]
			var cut := {}
			for cell: Vector2i in RoadBuilder._cells_of(box):
				for quad: PackedVector2Array in asphalt.get(cell, []):
					if cut.has(quad) or Geometry2D.intersect_polygons(whole, quad).is_empty():
						continue
					cut[quad] = true
					var rest: Array[PackedVector2Array] = []
					for piece in pieces:
						for part: PackedVector2Array in Geometry2D.clip_polygons(piece, quad):
							if not Geometry2D.is_polygon_clockwise(part) and area(part) >= LEAST_PIECE:
								rest.append(part)
					pieces = rest
			if cut.is_empty():
				_quad(a0, a1, b0, b1, from, Vector2(to.x, from.y), Vector2(from.x, to.y), to)
				continue
			for piece in pieces:
				_piece(piece, [a0, a1, b0, b1], from, to)

	## A piece of the quad of _quad(): its height and its texture are the ones
	## of the two triangles of the quad.
	func _piece(piece: PackedVector2Array, corners: Array[Vector3], from: Vector2, to: Vector2) -> void:
		piece = _clean(piece)
		var triangles := Geometry2D.triangulate_polygon(piece)
		var normal := (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
		if normal.y < 0.0:
			normal = -normal
		for t in range(0, triangles.size(), 3):
			var points := [piece[triangles[t]], piece[triangles[t + 1]], piece[triangles[t + 2]]]
			# Clockwise when seen from above, as in _quad().
			if (points[1] - points[0]).cross(points[2] - points[0]) < 0.0:
				points.reverse()
			for p: Vector2 in points:
				var at := _in_quad(p, corners)
				var low := corners[0].lerp(corners[1], at.x)
				var high := corners[2].lerp(corners[3], at.x)
				vertices.append(Vector3(p.x, lerpf(low.y, high.y, at.y), p.y))
				uvs.append(Vector2(lerpf(from.x, to.x, at.x), lerpf(from.y, to.y, at.y)))
				normals.append(normal)
				if color != null:
					colors.append(color)

	## A polygon without its points that change its form by less than 5 mm:
	## Geometry2D.triangulate_polygon() gives nothing for a polygon with a spike.
	static func _clean(polygon: PackedVector2Array) -> PackedVector2Array:
		var points := polygon.duplicate()
		var i := 0
		while i < points.size() and points.size() > 3:
			var before := points[(i + points.size() - 1) % points.size()]
			var after := points[(i + 1) % points.size()]
			if points[i].distance_to(Geometry2D.get_closest_point_to_segment(points[i], before, after)) < 0.005 \
					or before.distance_to(after) < 0.005:
				points.remove_at(i)
				i = maxi(i - 1, 0)
			else:
				i += 1
		return points

	## Where a point is in the quad: x from the left (0) to the right (1), and y
	## from the start (0) to the end (1).
	static func _in_quad(p: Vector2, corners: Array[Vector3]) -> Vector2:
		var a0 := Vector2(corners[0].x, corners[0].z)
		var across := Vector2(corners[1].x, corners[1].z) - a0
		var along := Vector2(corners[2].x, corners[2].z) - a0
		if absf(across.cross(along)) < 1e-6:
			return Vector2(0.5, 0.0)
		var u := (p - a0).cross(along) / across.cross(along)
		var v := across.cross(p - a0) / across.cross(along)
		if u + v > 1.0:
			# The second triangle of _quad(): a1, b0, b1.
			var b1 := Vector2(corners[3].x, corners[3].z)
			var back := Vector2(corners[2].x, corners[2].z) - b1
			var down := Vector2(corners[1].x, corners[1].z) - b1
			if absf(back.cross(down)) >= 1e-6:
				u = 1.0 - (p - b1).cross(down) / back.cross(down)
				v = 1.0 - back.cross(p - b1) / back.cross(down)
		return Vector2(clampf(u, 0.0, 1.0), clampf(v, 0.0, 1.0))

	## The area of a polygon (m²), from its first corner: far from the origin,
	## the products of the positions have no digits left for a small piece.
	static func area(polygon: PackedVector2Array) -> float:
		var sum := 0.0
		for i in range(2, polygon.size()):
			sum += (polygon[i - 1] - polygon[0]).cross(polygon[i] - polygon[0])
		return absf(sum) / 2.0

	## A vertical face across the line at its first or its last point, from the
	## offset "left" to "right". The face looks away from the line.
	func end_wall(line: PackedVector3Array, left: float, right: float, low: float, high: float, first: bool) -> void:
		var sides := _sides(line)
		var i := 0 if first else line.size() - 1
		var a := line[i] + sides[i] * left
		var b := line[i] + sides[i] * right
		var up := Vector3(0, high, 0)
		var down := Vector3(0, low, 0)
		var normal := Vector3(-sides[i].z, 0.0, sides[i].x) if first else Vector3(sides[i].z, 0.0, -sides[i].x)
		if first:
			_quad(a + down, b + down, a + up, b + up, Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), normal)
		else:
			_quad(a + up, b + up, a + down, b + down, Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 0), normal)

	## The side of a slanted curb at the first or the last point of the line: from the offset "foot" (low) to "top" (high).
	func end_slope(line: PackedVector3Array, foot: float, top: float, low: float, high: float, first: bool) -> void:
		var sides := _sides(line)
		var i := 0 if first else line.size() - 1
		var a := line[i] + sides[i] * foot + Vector3(0, low, 0)
		var b := line[i] + sides[i] * top + Vector3(0, low, 0)
		var normal := Vector3(-sides[i].z, 0.0, sides[i].x) if first else Vector3(sides[i].z, 0.0, -sides[i].x)
		var c := b + Vector3(0, high - low, 0)
		for p: Vector3 in ([a, b, c] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b]):
			vertices.append(p)
			uvs.append(Vector2.ZERO)
			normals.append(normal)
			if color != null:
				colors.append(color)

	## The strips of GeoData.walk_slopes ("rows"), with the look of the slanted curb. The blue of the vertex is 1 for a
	## high one: old concrete with earth on it.
	func slopes(rows: Array, origin: Vector3) -> void:
		var along := 0.0
		for k in range(1, rows.size()):
			var a: Array = rows[k - 1]
			var b: Array = rows[k]
			if a.is_empty() or b.is_empty():
				along = 0.0
				continue
			var a0 := Vector3(a[0], a[1], a[2]) - origin
			var a1 := Vector3(a[3], a[4], a[5]) - origin
			var b0 := Vector3(b[0], b[1], b[2]) - origin
			var b1 := Vector3(b[3], b[4], b[5]) - origin
			var next := along + a0.distance_to(b0)
			var wide_a := -Vector2(a1.x - a0.x, a1.z - a0.z).length()
			var wide_b := -Vector2(b1.x - b0.x, b1.z - b0.z).length()
			# _quad() is clockwise from above when its second point is to the right of the way.
			var right := Vector2(b0.x - a0.x, b0.z - a0.z).cross(Vector2(a1.x - a0.x, a1.z - a0.z)) > 0.0
			if right:
				_quad(a0, a1, b0, b1, Vector2(0.0, along), Vector2(wide_a, along), Vector2(0.0, next), Vector2(wide_b, next))
			else:
				_quad(b0, b1, a0, a1, Vector2(0.0, next), Vector2(wide_b, next), Vector2(0.0, along), Vector2(wide_a, along))
			if color != null:
				for i in 6:
					# The order of _quad(): first, second, first, first, second, second.
					var high: float = (a0.y - a1.y) if (i in [0, 2, 3]) == right else (b0.y - b1.y)
					colors[i - 6].b = smoothstep(0.35, 0.8, high)
			along = next

	func _quad(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, ua0: Vector2, ua1: Vector2, ub0: Vector2,
			ub1: Vector2, given_normal := Vector3.ZERO) -> void:
		# Two triangles, clockwise when seen from above (the front faces in Godot).
		var normal := given_normal
		if normal == Vector3.ZERO:
			normal = (b0 - a0).cross(a1 - a0).normalized()
			if normal.y < 0.0:
				normal = -normal
		for v in [[a0, ua0], [b0, ub0], [a1, ua1], [a1, ua1], [b0, ub0], [b1, ub1]]:
			vertices.append(v[0])
			uvs.append(v[1])
			normals.append(normal)
			if color != null:
				colors.append(color)

	func arrays() -> Variant:
		if vertices.is_empty():
			return null
		var result := []
		result.resize(Mesh.ARRAY_MAX)
		result[Mesh.ARRAY_VERTEX] = vertices
		result[Mesh.ARRAY_NORMAL] = normals
		result[Mesh.ARRAY_TEX_UV] = uvs
		if color != null:
			result[Mesh.ARRAY_COLOR] = colors
		return result

	## The unit vector to the right side of the line at each point (a miter).
	static func _sides(line: PackedVector3Array) -> PackedVector3Array:
		var result := PackedVector3Array()
		result.resize(line.size())
		for i in line.size():
			var before := line[maxi(i - 1, 0)]
			var after := line[mini(i + 1, line.size() - 1)]
			var forward := Vector3(after.x - before.x, 0, after.z - before.z).normalized()
			result[i] = Vector3(-forward.z, 0, forward.x)
		return result
