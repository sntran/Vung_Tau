class_name TrafficRoutes
extends RefCounted
## The routes of the traffic in the game (plan 0032, D6): the lanes and the
## nodes of data/geo/build/routes.json (tools/geo/build.py,
## geodata/routes.py). A lane is a line on the ground in the direction of its
## traffic, a quarter of the width of a two-way road to the right of its
## middle (the middle of a one-way road). "half" is the half width that the
## vehicles of a lane can use. At the end of a lane, a vehicle takes one of
## its next lanes by its chance; an exit has no next lane.
##
## The positions are on the ground: x and z of the game in a Vector2 (as
## TownSim). "s" is a distance along a lane from its start (m).
##
## Plan 0036, step 4 (R11): the graph has all the roads of the town, about
## 16 000 lanes. The file has its numbers in columns (from_columns()), and the
## cells of the search come for each tile of tile_m m when the traffic first
## looks there (_need()).

const PATH := "res://data/geo/build/routes.json"
## The distance between two samples of a lane (samples_in()), m.
const SAMPLE_M := 10.0
## The size of a cell of the search of the samples, m.
const CELL := 50.0
## join(): the corner of a turn is at most this far from the end of the lane
## and from the start of the next lane (m).
const CORNER_M := 12.0
## join(): the corner of a turn has at most this much more turn than the ends of
## the two lanes (30 degrees).
const TURN_MORE := PI / 6.0
## Two lanes with a smaller turn (radians) than this are almost in one line (join()).
const SIDE_TURN := 0.35

## The count of the lanes.
var count := 0
## The kinds and the names of the roads: _kinds and _names have the place of each lane in them.
var kinds: PackedStringArray = []
var names: PackedStringArray = []
## The records of the lanes and of the nodes, for the tests and the pictures of the
## graph: the game does not make them. Each lane: "name", "type", "hem", "oneway",
## "half", "from", "to", "length", "points" (PackedVector2Array), "heights"
## (PackedFloat32Array), "dist" (the distance of each point from the start),
## "next" (PackedInt32Array) and "chances" (PackedFloat32Array, the sum of
## each chance up to this one).
var edges: Array[Dictionary]:
	get:
		if _edges.size() != count:
			_make_edges()
		return _edges
## Each node: "pos" (Vector2), "exit", "junction".
var nodes: Array[Dictionary]:
	get:
		if _nodes.size() != _node_flags.size():
			_make_nodes()
		return _nodes
var _edges: Array[Dictionary] = []
var _nodes: Array[Dictionary] = []
const HEM := 1
const ONEWAY := 2
const EXIT := 1
const JUNCTION := 2
var _node_pos := PackedVector2Array()
var _node_flags := PackedByteArray()
var _from := PackedInt32Array()
var _to := PackedInt32Array()
var _kinds := PackedInt32Array()
var _names := PackedInt32Array()
var _flags := PackedByteArray()
## The next lanes of the lane e are _next[_next_first[e]] and up to _next_first[e + 1];
## the lanes that go into the node n are in _into in the same way.
var _next_first := PackedInt32Array()
var _next := PackedInt32Array()
var _chances := PackedFloat32Array()
var _into_first := PackedInt32Array()
var _into := PackedInt32Array()
## The tiles of the search: tile -> its lanes (PackedInt32Array, or the text of the
## file until _need() makes the tile). _made: the tiles with their cells.
var tile_m := 250.0
var _tiles := {}
var _made := {}
## tile -> the lanes that start there at an exit.
var _exits := {}
## 1 for each name of _names that is a street of the coast (mark_names()).
var _marked := PackedByteArray()
## D-0035-14 (D11): the numbers of each lane for the step of each vehicle, with
## no Dictionary.
var _points: Array[PackedVector2Array] = []
var _dists: Array[PackedFloat32Array] = []
var _heights: Array[PackedFloat32Array] = []
var _halves := PackedFloat32Array()
var _lengths := PackedFloat32Array()
var _samples := PackedFloat32Array()
var _cells := {}
## The segments of the lanes in each cell (within their half of the road):
## edge * SEGMENTS + k for the segment k of the lane "edge".
var _segment_cells := {}
const SEGMENTS := 4096
## D-0035-14: the segments of _segment_cells near each smaller cell (FINE m):
## those with their half of the road FINE_REACH m or less from it. A cell comes
## when road_point() first asks for it. The key: x and y in 20 bits each.
const FINE := 10.0
const FINE_REACH := 3.0
var _fine_cells := {}
## The points on the walls of the houses that stand at the edge of the asphalt near a
## junction, in each cell of CORNER_CELL that is at most CORNER_REACH from them
## (corners_near()). A tile brings its points from the text of the file.
const CORNER_CELL := 3.0
const CORNER_REACH := 1.2
var _corners := {}
var _corner_texts := {}


## The routes of the file, or null when the file is not there.
static func load_file(path := PATH) -> TrafficRoutes:
	if not GeoData.has_file(path):
		return null
	var record: Variant = JSON.parse_string(GeoData.read_text(path))
	if not record is Dictionary:
		push_error("TrafficRoutes: %s is not a JSON object" % path)
		return null
	return from_columns(record) if record.get("edges") is Dictionary else from_record(record)


## The graph of the file: its numbers in columns (tools/geo/geodata/routes.py, packed()).
static func from_columns(data: Dictionary) -> TrafficRoutes:
	var r := TrafficRoutes.new()
	var n: Dictionary = data.nodes
	r._node_pos = _raw(n.pos).to_vector2_array()
	r._node_flags = _raw(n.flags)
	r._into_first = _raw(n.into_first).to_int32_array()
	r._into = _raw(n.into).to_int32_array()
	var e: Dictionary = data.edges
	r.count = int(e.count)
	r.kinds = PackedStringArray(data.kinds)
	r.names = PackedStringArray(data.names)
	r._from = _raw(e.from).to_int32_array()
	r._to = _raw(e.to).to_int32_array()
	r._kinds = _raw(e.kind).to_int32_array()
	r._names = _raw(e.name).to_int32_array()
	r._flags = _raw(e.flags)
	r._halves = _raw(e.half).to_float32_array()
	r._next_first = _raw(e.next_first).to_int32_array()
	r._next = _raw(e.next).to_int32_array()
	r._chances = _raw(e.chances).to_float32_array()
	var first := _raw(e.points_first).to_int32_array()
	var points := _raw(e.points).to_vector2_array()
	var dist := _raw(e.dist).to_float32_array()
	var heights := _raw(e.heights).to_float32_array()
	r._points.resize(r.count)
	r._dists.resize(r.count)
	r._heights.resize(r.count)
	r._lengths.resize(r.count)
	for i in r.count:
		var a := first[i]
		var b := first[i + 1]
		r._points[i] = points.slice(a, b)
		r._dists[i] = dist.slice(a, b)
		r._heights[i] = heights.slice(a, b)
		r._lengths[i] = dist[b - 1]
	r.tile_m = float(data.tile_m)
	for key: String in data.tiles:
		var parts := key.split("_")
		r._tiles[Vector2i(int(parts[0]), int(parts[1]))] = data.tiles[key]
	var corners: Dictionary = data.get("corners", {})
	for key: String in corners:
		var parts := key.split("_")
		r._corner_texts[Vector2i(int(parts[0]), int(parts[1]))] = corners[key]
	r._marked.resize(r.names.size())
	return r


static func _raw(text: String) -> PackedByteArray:
	return Marshalls.base64_to_raw(text)


## A small graph from its records (a test): "nodes" and "edges" as
## tools/geo/geodata/routes.py, make() gives them.
static func from_record(record: Dictionary) -> TrafficRoutes:
	var r := TrafficRoutes.new()
	for n: Dictionary in record.get("nodes", []):
		r._node_pos.append(Vector2(float(n.pos[0]), float(n.pos[1])))
		r._node_flags.append((EXIT if bool(n.get("exit", false)) else 0) + (JUNCTION if bool(n.get("junction", false)) else 0))
	var into: Array = []
	for n in r._node_flags.size():
		into.append([])
	r._next_first.append(0)
	for e: Dictionary in record.get("edges", []):
		var points := PackedVector2Array()
		var heights := PackedFloat32Array()
		var dist := PackedFloat32Array()
		var total := 0.0
		for p: Array in e.points:
			var at := Vector2(float(p[0]), float(p[2]))
			if not points.is_empty():
				total += points[points.size() - 1].distance_to(at)
			points.append(at)
			heights.append(float(p[1]))
			dist.append(total)
		for pair: Array in e.get("next", []):
			r._next.append(int(pair[0]))
			r._chances.append(float(pair[1]))
		r._next_first.append(r._next.size())
		var kind := str(e.get("type", ""))
		var road_name := str(e.get("name", ""))
		if not r.kinds.has(kind):
			r.kinds.append(kind)
		if not r.names.has(road_name):
			r.names.append(road_name)
		r._kinds.append(r.kinds.find(kind))
		r._names.append(r.names.find(road_name))
		r._flags.append((HEM if bool(e.get("hem", false)) else 0) + (ONEWAY if bool(e.get("oneway", false)) else 0))
		r._from.append(int(e.from))
		r._to.append(int(e.to))
		into[int(e.to)].append(r.count)
		r._points.append(points)
		r._dists.append(dist)
		r._heights.append(heights)
		r._halves.append(float(e.get("half", 1.0)))
		r._lengths.append(total)
		r.count += 1
	r._into_first.append(0)
	for lanes: Array in into:
		r._into.append_array(PackedInt32Array(lanes))
		r._into_first.append(r._into.size())
	r._marked.resize(r.names.size())
	r._make_tiles()
	return r


func add_corners(points: PackedVector2Array) -> void:
	var reach := Vector2(CORNER_REACH, CORNER_REACH)
	for p in points:
		var lo := ((p - reach) / CORNER_CELL).floor()
		var hi := ((p + reach) / CORNER_CELL).floor()
		for x in range(int(lo.x), int(hi.x) + 1):
			for z in range(int(lo.y), int(hi.y) + 1):
				var key := Vector2i(x, z)
				var some: PackedVector2Array = _corners.get(key, PackedVector2Array())
				some.append(p)
				_corners[key] = some


## All the points on the walls of the houses at most CORNER_REACH from the point, and some that are farther.
func corners_near(p: Vector2) -> PackedVector2Array:
	return _corners.get(Vector2i(floori(p.x / CORNER_CELL), floori(p.y / CORNER_CELL)), PackedVector2Array())


## The lanes of each tile: those with their half of the road and CELL / 2 m round it in the tile.
func _make_tiles() -> void:
	for e in count:
		var reach := _halves[e] + CELL / 2.0 + 1.0
		var points := _points[e]
		for k in points.size() - 1:
			var lo := _tile_of(points[k].min(points[k + 1]) - Vector2(reach, reach))
			var hi := _tile_of(points[k].max(points[k + 1]) + Vector2(reach, reach))
			for tx in range(lo.x, hi.x + 1):
				for tz in range(lo.y, hi.y + 1):
					var key := Vector2i(tx, tz)
					var lanes: PackedInt32Array = _tiles.get(key, PackedInt32Array())
					if lanes.is_empty() or lanes[lanes.size() - 1] != e:
						lanes.append(e)
						_tiles[key] = lanes


func _tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / tile_m), floori(p.y / tile_m))


## The cells of the search for all the tiles in a box (_samples, _cells, _segment_cells, _exits).
func _need(lo: Vector2, hi: Vector2) -> void:
	var from := _tile_of(lo)
	var to := _tile_of(hi)
	for tx in range(from.x, to.x + 1):
		for tz in range(from.y, to.y + 1):
			var key := Vector2i(tx, tz)
			if not _made.has(key):
				_made[key] = true
				if _tiles.has(key):
					_make_tile(key)


## Makes the cells of at most one tile in a box round a point, the nearest one, so
## that _need() has nothing to do when I come there. False: all the tiles have them.
func warm(center: Vector2, reach: float) -> bool:
	var from := _tile_of(center - Vector2(reach, reach))
	var to := _tile_of(center + Vector2(reach, reach))
	var best := Vector2i.ZERO
	var best_d := INF
	for tx in range(from.x, to.x + 1):
		for tz in range(from.y, to.y + 1):
			var key := Vector2i(tx, tz)
			if not _made.has(key):
				var d := ((Vector2(key) + Vector2(0.5, 0.5)) * tile_m).distance_squared_to(center)
				if d < best_d:
					best_d = d
					best = key
	if best_d == INF:
		return false
	_made[best] = true
	if _tiles.has(best):
		_make_tile(best)
	return true


func _make_tile(tile: Vector2i) -> void:
	var lanes := lanes_of_tile(tile)
	var area := Rect2(Vector2(tile) * tile_m, Vector2(tile_m, tile_m))
	var first_cell := Vector2i(floori(area.position.x / CELL), floori(area.position.y / CELL))
	var last_cell := first_cell + Vector2i.ONE * (roundi(tile_m / CELL) - 1)
	var exits := PackedInt32Array()
	for e in lanes:
		if _node_flags[_from[e]] & EXIT and _tile_of(_points[e][0]) == tile:
			exits.append(e)
		_add_samples(e, tile)
		_add_segments(e, first_cell, last_cell)
	_exits[tile] = exits
	if _corner_texts.has(tile):
		add_corners(_raw(_corner_texts[tile]).to_vector2_array())
		_corner_texts.erase(tile)


## The lanes in a tile and near it.
func lanes_of_tile(tile: Vector2i) -> PackedInt32Array:
	var lanes: Variant = _tiles.get(tile)
	if lanes is String:
		lanes = _raw(lanes).to_int32_array()
		_tiles[tile] = lanes
	return lanes if lanes != null else PackedInt32Array()


## The lanes of the tile of a place.
func lanes_near(p: Vector2) -> PackedInt32Array:
	return lanes_of_tile(_tile_of(p))


## The lane at a place whose direction is nearest to "way", or -1 when no lane there goes less than 60 degrees from it.
func lane_at(p: Vector2, way: Vector2) -> int:
	var best := -1
	var most := 0.5
	for e in lanes_of_tile(_tile_of(p)):
		var s := along(e, p)
		var toward := tangent_at(e, s).dot(way)
		if toward > most and point_at(e, s).distance_to(p) < _halves[e]:
			most = toward
			best = e
	return best


func _make_edges() -> void:
	_edges.clear()
	for e in count:
		var next := next_of(e)
		var chances := PackedFloat32Array()
		var sum := 0.0
		for k in range(_next_first[e], _next_first[e + 1]):
			sum += _chances[k]
			chances.append(sum)
		_edges.append({"name": name_of(e), "type": kinds[_kinds[e]], "hem": is_hem(e), "oneway": is_oneway(e),
				"half": half_of(e), "from": _from[e], "to": _to[e], "length": length(e), "points": _points[e],
				"heights": _heights[e], "dist": _dists[e], "next": next, "chances": chances})


func _make_nodes() -> void:
	_nodes.clear()
	for n in _node_flags.size():
		_nodes.append({"pos": _node_pos[n], "exit": _node_flags[n] & EXIT != 0, "junction": _node_flags[n] & JUNCTION != 0})


func length(edge: int) -> float:
	return _lengths[edge]


func name_of(edge: int) -> String:
	return names[_names[edge]]


func type_of(edge: int) -> String:
	return kinds[_kinds[edge]]


func is_hem(edge: int) -> bool:
	return _flags[edge] & HEM != 0


func is_oneway(edge: int) -> bool:
	return _flags[edge] & ONEWAY != 0


## The names of the streets of the coast: their lanes have classes of their own.
func mark_names(some: Array) -> void:
	for i in names.size():
		_marked[i] = 1 if names[i] in some else 0


## The class of a lane: the lanes of one class have the same traffic (the kind of
## the road, a hẻm or not, and a street of the coast or not).
func class_of(edge: int) -> int:
	return _kinds[edge] * 4 + (_flags[edge] & HEM) * 2 + _marked[_names[edge]]


## The class -> [the kind of the road, a hẻm, a street of the coast], for all the classes.
func classes() -> Array:
	var out: Array = []
	for i in kinds.size() * 4:
		out.append([kinds[i / 4], i % 4 >= 2, i % 2 == 1])
	return out


## The lane of the same road in the other direction, or -1 (a one-way road).
func back_of(edge: int) -> int:
	var middle := point_at(edge, length(edge) / 2.0)
	var best := -1
	var near := 4.0 * half_of(edge)
	for k in range(_into_first[_from[edge]], _into_first[_from[edge] + 1]):
		var other := _into[k]
		if other == edge or _from[other] != _to[edge] or _names[other] != _names[edge]:
			continue
		var gap := point_at(other, length(other) / 2.0).distance_to(middle)
		if gap < near:
			near = gap
			best = other
	return best


func half_of(edge: int) -> float:
	return _halves[edge]


## The chance of each next lane of a lane (in the order of next_of()).
func chances_of(edge: int) -> Array[float]:
	var out: Array[float] = []
	for k in range(_next_first[edge], _next_first[edge + 1]):
		out.append(_chances[k])
	return out


func next_of(edge: int) -> PackedInt32Array:
	return _next.slice(_next_first[edge], _next_first[edge + 1])


## The next lane for a random number r from 0 to 1, or -1 at an exit.
func pick_next(edge: int, r: float) -> int:
	var from := _next_first[edge]
	var to := _next_first[edge + 1]
	if from == to:
		return -1
	var sum := 0.0
	for k in range(from, to):
		sum += _chances[k]
		if r < sum:
			return _next[k]
	return _next[to - 1]


## The lanes that go into a lane, each with the part of its vehicles that takes
## this lane: Vector2(lane, part).
func before_of(edge: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var node := _from[edge]
	for i in range(_into_first[node], _into_first[node + 1]):
		var e := _into[i]
		for k in range(_next_first[e], _next_first[e + 1]):
			if _next[k] == edge:
				out.append(Vector2(e, _chances[k]))
	return out


func ends_at_exit(edge: int) -> bool:
	return _node_flags[_to[edge]] & EXIT != 0


## The lanes that go into the node at the end of a lane.
func into_end_of(edge: int) -> PackedInt32Array:
	var node := _to[edge]
	return _into.slice(_into_first[node], _into_first[node + 1])


func ends_at_junction(edge: int) -> bool:
	return _node_flags[_to[edge]] & JUNCTION != 0


func starts_at_junction(edge: int) -> bool:
	return _node_flags[_from[edge]] & JUNCTION != 0


## The point of the lane at the distance s from its start (its ends past them).
func point_at(edge: int, s: float) -> Vector2:
	var k := _segment(edge, s)
	var points := _points[edge]
	if points.size() < 2:
		return points[0]
	var dist := _dists[edge]
	var span := dist[k + 1] - dist[k]
	var t := clampf((s - dist[k]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	return points[k].lerp(points[k + 1], t)


## The height of the road at the distance s along the lane.
func height_at(edge: int, s: float) -> float:
	var k := _segment(edge, s)
	var heights := _heights[edge]
	if heights.size() < 2:
		return heights[0]
	var dist := _dists[edge]
	var span := dist[k + 1] - dist[k]
	var t := clampf((s - dist[k]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	return lerpf(heights[k], heights[k + 1], t)


## The direction of the lane at the distance s (a vector of length 1).
func tangent_at(edge: int, s: float) -> Vector2:
	var k := _segment(edge, s)
	var points := _points[edge]
	if points.size() < 2:
		return Vector2.RIGHT
	var d := points[k + 1] - points[k]
	return d.normalized() if d.length_squared() > 0.0 else Vector2.RIGHT


## The point of the lane at the distance s, and its direction there: [point, direction]. The direction goes
## smoothly from the direction at a point of the lane to the one at the next point, as in tools/city/wide_turns.py.
func smooth_at(edge: int, s: float) -> PackedVector2Array:
	var k := _segment(edge, s)
	var points := _points[edge]
	if points.size() < 2:
		return PackedVector2Array([points[0], Vector2.RIGHT])
	var dist := _dists[edge]
	var span := dist[k + 1] - dist[k]
	var t := clampf((s - dist[k]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var way := _way_at_point(points, k).lerp(_way_at_point(points, k + 1), t)
	return PackedVector2Array([points[k].lerp(points[k + 1], t), way.normalized() if way.length_squared() > 0.000001 else tangent_at(edge, s)])


static func _way_at_point(points: PackedVector2Array, k: int) -> Vector2:
	var before := (points[k] - points[k - 1]).normalized() if k > 0 else Vector2.ZERO
	var after := (points[k + 1] - points[k]).normalized() if k < points.size() - 1 else Vector2.ZERO
	var way := before + after
	return way.normalized() if way.length_squared() > 0.000001 else after


## The distance along the lane of its point nearest to pos.
func along(edge: int, pos: Vector2) -> float:
	var points := _points[edge]
	var dist := _dists[edge]
	var best := INF
	var best_s := 0.0
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		var ab := b - a
		var n := ab.length_squared()
		var t := clampf((pos - a).dot(ab) / n, 0.0, 1.0) if n > 0.0 else 0.0
		var d := pos.distance_squared_to(a + ab * t)
		if d < best:
			best = d
			best_s = dist[k] + t * sqrt(n)
	return best_s


## along() for a point near the distance "s" of the lane: it looks only at
## the segments from s - reach to s + reach (PT-94: a lane of Ba Cu has up to
## 44 points, and the traffic asks in each step of each vehicle).
func along_near(edge: int, pos: Vector2, s: float, reach: float) -> float:
	var points := _points[edge]
	var dist := _dists[edge]
	var most := points.size() - 2
	if most < 0:
		return 0.0
	var best := INF
	var best_s := 0.0
	# _segment() of the two ends, with no calls.
	for k in range(clampi(dist.bsearch(s - reach, true) - 1, 0, most), clampi(dist.bsearch(s + reach, true) - 1, 0, most) + 1):
		var a := points[k]
		var ab := points[k + 1] - a
		var n := ab.length_squared()
		var t := clampf((pos - a).dot(ab) / n, 0.0, 1.0) if n > 0.0 else 0.0
		var d := pos.distance_squared_to(a + ab * t)
		if d < best:
			best = d
			best_s = dist[k] + t * sqrt(n)
	return best_s


## The distance of pos to the right of the lane at its nearest point (less
## than 0 on the left).
func side(edge: int, pos: Vector2) -> float:
	return side_at(edge, pos, along(edge, pos))


## side() for a point near the distance "s" of the lane (along_near()).
func side_near(edge: int, pos: Vector2, s: float, reach: float) -> float:
	return side_at(edge, pos, along_near(edge, pos, s, reach))


## The distance of pos to the right of the lane at the distance s.
func side_at(edge: int, pos: Vector2, s: float) -> float:
	var at := point_at(edge, s)
	var d := tangent_at(edge, s)
	return (pos - at).dot(Vector2(-d.y, d.x))


## The frame of the lane at the distance s for the point pos, one time for the
## step of a vehicle: [the point of the lane (point_at()), its direction
## (tangent_at()), side_at(), height_at()].
func frame_at(edge: int, pos: Vector2, s: float) -> Array:
	var points := _points[edge]
	var heights := _heights[edge]
	if points.size() < 2:
		return [points[0], Vector2.RIGHT, (pos - points[0]).y, heights[0]]
	var dist := _dists[edge]
	var k := clampi(dist.bsearch(s, true) - 1, 0, points.size() - 2)
	var span := dist[k + 1] - dist[k]
	var t := clampf((s - dist[k]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var a := points[k]
	var b := points[k + 1]
	var at := a.lerp(b, t)
	var d := b - a
	d = d.normalized() if d.length_squared() > 0.0 else Vector2.RIGHT
	return [at, d, (pos - at).dot(Vector2(-d.y, d.x)), lerpf(heights[k], heights[k + 1], t)]


## The points of the lane from the distance "from" to the distance "to" (its
## end by default), moved to the right by "offset" (m; to the left when less than 0).
func line(edge: int, offset: float, from := 0.0, to := INF) -> PackedVector2Array:
	var points := _points[edge]
	var dist := _dists[edge]
	var out := PackedVector2Array()
	if from > 0.0:
		out.append(_moved(edge, point_at(edge, from), _segment(edge, from), offset))
	for k in points.size():
		if dist[k] <= from and from > 0.0:
			continue
		if dist[k] >= to:
			break
		out.append(_moved(edge, points[k], mini(k, points.size() - 2), offset, k))
	if to < length(edge) and to > from:
		out.append(_moved(edge, point_at(edge, to), _segment(edge, to), offset))
	if out.size() == 1:
		out.append(out[0] + tangent_at(edge, from) * 0.1)
	return out


## The line "a" and then the line "b" (a lane and its next lane). When the
## two turn, they meet at the point where their lines cross (the corner of the
## turn), and not at the end of "a" and the start of "b": from the end of a
## lane to the start of the next lane, a vehicle went past the corner and back.
## D-0035-01 (report 0035, PT-91): the lines can cross in a segment of "a"
## before its last segment and in a segment of "b" after its first segment (a
## right turn from Ba Cu into Trần Hưng Đạo, where the next lane starts across
## Ba Cu). Thus join() looks at each segment of "a" within CORNER_M of its end
## and at each segment of "b" within CORNER_M of its start, from the end of
## "a" back. The last segment of "a" goes on past its end, the first segment
## of "b" starts before its start, and the last segment of a short "b" (a lane
## in a junction) goes on past its end. When the corner is behind the first
## point of "a" (the vehicle is past the corner), the line goes from that
## point into "b", as far past the corner as the vehicle is. With no corner,
## the line does not go back to the points of "b" behind the end of "a".
## Plan 0032, Q14: the two carriageways of Hạ Long meet at a point, and their
## left lines cross 7 m before it at a small angle. That is not the corner of
## the turn: there the line went back. A corner turns at most TURN_MORE more than
## the lanes at their ends.
## Plan 0036 (R11): two lanes that are almost in one line, with a step to the side
## between them, can have their corner past the end of a short "b": the line then
## went back to that end. The line then ends at that corner (SIDE_TURN).
## And after a step to the side, the line does not go back along "b" (_past_step()).
func join(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	var out := a.duplicate()
	if a.size() < 2 or b.size() < 2:
		out.append_array(b)
		return out
	var a1 := a[a.size() - 1]
	var b0 := b[0]
	var start := 1 if a1.distance_squared_to(b0) < 0.0001 else 0
	var da_last := a1 - a[a.size() - 2]
	var db_first := b[1] - b0
	if absf(da_last.cross(db_first)) < 0.05 * da_last.length() * db_first.length():
		# Straight on.
		out.append_array(_past_step(a1, b.slice(start)) if da_last.dot(db_first) > 0.0 else b.slice(start))
		return out
	var most_turn := absf(da_last.angle_to(db_first)) + TURN_MORE
	var last := a.size() - 2
	var back := 0.0
	for i in range(last, -1, -1):
		var a0 := a[i]
		var da := a[i + 1] - a0
		var ahead := 0.0
		for j in b.size() - 1:
			var db := b[j + 1] - b[j]
			var cross := da.cross(db)
			ahead += db.length()
			if absf(cross) < 0.05 * da.length() * db.length():
				continue
			# The corner: a0 + da * t = b[j] + db * u.
			var t := (b[j] - a0).cross(db) / cross
			var u := (b[j] - a0).cross(da) / cross
			var corner := a0 + da * t
			if (t >= 0.0 or i == 0) and (t <= 1.0 or i == last) and (u >= 0.0 or j == 0) and (u <= 1.0 or j == b.size() - 2) \
					and corner.distance_to(a1) <= CORNER_M and corner.distance_to(b0) <= CORNER_M \
					and absf(da.angle_to(db)) <= most_turn:
				if u > 1.0 and t >= 0.0 and absf(da.angle_to(db)) < SIDE_TURN:
					out = a.slice(0, i + 1)
					out.append(corner)
					return out
				return _turned(a, i, t, corner, b, j)
			if ahead > CORNER_M:
				break
		back += da.length()
		if back > CORNER_M:
			break
	# No corner (two lanes side by side, as at a fork): not to the points of
	# "b" behind the end of "a", if a point of "b" is ahead of it.
	var ahead_of := start
	while ahead_of < b.size() - 1 and (b[ahead_of] - a1).dot(da_last) < 0.0:
		ahead_of += 1
	if (b[ahead_of] - a1).dot(da_last) < 0.0:
		ahead_of = start
	out.append_array(_past_step(a1, b.slice(ahead_of)) if da_last.dot(db_first) > 0.0 else b.slice(ahead_of))
	return out


## The line "b" from the point that a vehicle at "at" gets to with no move back:
## when its first point is so far to the side that the line goes back from there,
## "b" starts as far along as that step to the side is long.
func _past_step(at: Vector2, b: PackedVector2Array) -> PackedVector2Array:
	if b.size() < 2 or at.distance_to(b[0]) < 0.01 or (b[0] - at).dot(b[1] - b[0]) >= 0.0:
		return b
	var rest := at.distance_to(b[0])
	for k in b.size() - 1:
		var long := b[k].distance_to(b[k + 1])
		if long > rest:
			var out := PackedVector2Array([b[k].lerp(b[k + 1], rest / long)])
			out.append_array(b.slice(k + 1))
			return out
		rest -= long
	return b.slice(b.size() - 1)


## The line "a" to its segment i, the corner (at t on that segment), and the
## line "b" after its segment j (join()).
func _turned(a: PackedVector2Array, i: int, t: float, corner: Vector2, b: PackedVector2Array, j: int) -> PackedVector2Array:
	var out := a.slice(0, i + 1)
	if t >= 0.0:
		if corner.distance_squared_to(out[out.size() - 1]) > 0.000001:
			out.append(corner)
		out.append_array(b.slice(j + 1))
		return out
	# Past the corner: into "b" as far past the corner as the first point of "a".
	var rest := a[0].distance_to(corner)
	var at := corner
	var k := j
	while k < b.size() - 1:
		var step := at.distance_to(b[k + 1])
		if step >= rest:
			if step > 0.0:
				at += (b[k + 1] - at) * (rest / step)
			break
		rest -= step
		at = b[k + 1]
		k += 1
	out.append(at)
	out.append_array(b.slice(k + 1))
	return out


## A point moved to the right of the lane at segment k by offset; at a point
## between two segments (k > 0 and the point is the point k), the mean of the
## directions of the two.
func _moved(edge: int, at: Vector2, k: int, offset: float, point := -1) -> Vector2:
	if offset == 0.0:
		return at
	var points := _points[edge]
	if points.size() < 2:
		return at
	var d := (points[k + 1] - points[k]).normalized()
	if point > 0 and point < points.size() - 1:
		var before := (points[point] - points[point - 1]).normalized()
		var after := (points[point + 1] - points[point]).normalized()
		if (before + after).length_squared() > 0.0001:
			d = (before + after).normalized()
	return at + Vector2(-d.y, d.x) * offset


## The samples of the lanes (each SAMPLE_M) with a distance from center from
## r_min to r_max: [lane, s] each.
func samples_in(center: Vector2, r_min: float, r_max: float) -> Array:
	var out: Array = []
	_need(center - Vector2(r_max, r_max), center + Vector2(r_max, r_max))
	var lo := Vector2i(floori((center.x - r_max) / CELL), floori((center.y - r_max) / CELL))
	var hi := Vector2i(floori((center.x + r_max) / CELL), floori((center.y + r_max) / CELL))
	var min_sq := r_min * r_min
	var max_sq := r_max * r_max
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cell: Variant = _cells.get(Vector2i(cx, cz))
			if cell == null:
				continue
			for i: int in cell:
				var at := Vector2(_samples[i * 5], _samples[i * 5 + 1])
				var d := at.distance_squared_to(center)
				if d >= min_sq and d <= max_sq:
					out.append([int(_samples[i * 5 + 2]), _samples[i * 5 + 3]])
	return out


## The lanes that start at an exit with a distance from center from r_min to r_max.
func exits_in(center: Vector2, r_min: float, r_max: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	_need(center - Vector2(r_max, r_max), center + Vector2(r_max, r_max))
	var lo := _tile_of(center - Vector2(r_max, r_max))
	var hi := _tile_of(center + Vector2(r_max, r_max))
	for tx in range(lo.x, hi.x + 1):
		for tz in range(lo.y, hi.y + 1):
			for e: int in _exits.get(Vector2i(tx, tz), PackedInt32Array()):
				var d := _points[e][0].distance_to(center)
				if d >= r_min and d <= r_max:
					out.append(e)
	return out


## The sum of per_class[class of the lane] * SAMPLE_M over the samples in each ring of
## "step" m around center, to r_max: ring k is from k * step to (k + 1) *
## step (plan 0032, D4: Traffic.reach()). One pass over the samples, with no
## sort.
func sums_by_ring(center: Vector2, r_max: float, step: float, per_class: PackedFloat32Array) -> PackedFloat32Array:
	var rings := PackedFloat32Array()
	rings.resize(ceili(r_max / step))
	_need(center - Vector2(r_max, r_max), center + Vector2(r_max, r_max))
	var lo := Vector2i(floori((center.x - r_max) / CELL), floori((center.y - r_max) / CELL))
	var hi := Vector2i(floori((center.x + r_max) / CELL), floori((center.y + r_max) / CELL))
	var max_sq := r_max * r_max
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cell: Variant = _cells.get(Vector2i(cx, cz))
			if cell == null:
				continue
			for i: int in cell:
				var d := Vector2(_samples[i * 5], _samples[i * 5 + 1]).distance_squared_to(center)
				if d <= max_sq:
					var k := mini(int(sqrt(d) / step), rings.size() - 1)
					rings[k] += per_class[int(_samples[i * 5 + 4])] * SAMPLE_M
	return rings


## True when the point is on a road: within the half of the road of a lane
## (the right half of a two-way road, all of a one-way road).
func on_road(p: Vector2) -> bool:
	return road_point(p) == p


## The point itself on a road, else the nearest point of the edge of a road
## (the curb), within CELL / 2 m. The traffic keeps its vehicles on the roads
## with it (plan 0032, D5: the port of boids has no walls).
func road_point(p: Vector2) -> Vector2:
	var key := (floori(p.x / FINE) << 20) | (floori(p.y / FINE) & 0xFFFFF)
	var fine: Variant = _fine_cells.get(key)
	if fine == null:
		fine = _make_fine_cell(p)
		_fine_cells[key] = fine
	var found := _road_point_of(p, fine)
	if found.distance_to(p) < FINE_REACH and not (fine as PackedInt32Array).is_empty():
		return found
	return _road_point_of(p, _segment_cells.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), PackedInt32Array()))


## The segments of the cell of p in _segment_cells that are near its cell in
## _fine_cells, in the same order.
func _make_fine_cell(p: Vector2) -> PackedInt32Array:
	var out := PackedInt32Array()
	_need(p, p)
	var middle := (Vector2(floorf(p.x / FINE), floorf(p.y / FINE)) + Vector2(0.5, 0.5)) * FINE
	var reach := FINE * sqrt(0.5) + FINE_REACH + 0.1
	# A cell of FINE m is in one cell of CELL m.
	for code: int in _segment_cells.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), PackedInt32Array()):
		var points := _points[code / SEGMENTS]
		var k := code % SEGMENTS
		if middle.distance_to(Geometry2D.get_closest_point_to_segment(middle, points[k], points[k + 1])) <= _halves[code / SEGMENTS] + reach:
			out.append(code)
	return out


## road_point() for the segments of a cell.
func _road_point_of(p: Vector2, codes: PackedInt32Array) -> Vector2:
	var best := p
	var best_d := INF
	for code: int in codes:
		var e := code / SEGMENTS
		var k := code % SEGMENTS
		var points := _points[e]
		var half := _halves[e]
		var closest := Geometry2D.get_closest_point_to_segment(p, points[k], points[k + 1])
		var d := p.distance_to(closest) - half
		if d <= 0.0:
			return p
		if d < best_d:
			best_d = d
			best = closest + (p - closest) * (half / (d + half))
	return best


## True when a point is in the half of the road of a lane at one of its
## segments near the distance s: then road_point() gives the point itself.
func in_band(edge: int, p: Vector2, s: float) -> bool:
	var points := _points[edge]
	var half := _halves[edge]
	var k := _segment(edge, s)
	for i in range(maxi(k - 1, 0), mini(k + 2, points.size() - 1)):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, points[i], points[i + 1])) - half <= 0.0:
			return true
	return false


## The index of the segment of the lane that has the distance s.
func _segment(edge: int, s: float) -> int:
	var dist := _dists[edge]
	var n := dist.size()
	if n < 2:
		return 0
	var k := dist.bsearch(s, true) - 1
	return clampi(k, 0, n - 2)


## Each segment of a lane in each cell of a tile that its half of the road and
## CELL / 2 m around it touch (road_point() looks in one cell).
func _add_segments(e: int, first: Vector2i, last: Vector2i) -> void:
	var points := _points[e]
	var reach := _halves[e] + CELL / 2.0
	for k in points.size() - 1:
		var lo := points[k].min(points[k + 1]) - Vector2(reach, reach)
		var hi := points[k].max(points[k + 1]) + Vector2(reach, reach)
		for cx in range(maxi(floori(lo.x / CELL), first.x), mini(floori(hi.x / CELL), last.x) + 1):
			for cz in range(maxi(floori(lo.y / CELL), first.y), mini(floori(hi.y / CELL), last.y) + 1):
				var key := Vector2i(cx, cz)
				var cell: PackedInt32Array = _segment_cells.get(key, PackedInt32Array())
				cell.append(e * SEGMENTS + k)
				_segment_cells[key] = cell


## The samples of a lane in a tile: x, z, the lane, the distance along it, and its class.
func _add_samples(e: int, tile: Vector2i) -> void:
	var total := _lengths[e]
	var of_class := float(class_of(e))
	var s := SAMPLE_M / 2.0
	while s < total:
		var at := point_at(e, s)
		if _tile_of(at) == tile:
			var i := _samples.size() / 5
			_samples.append_array(PackedFloat32Array([at.x, at.y, float(e), s, of_class]))
			var key := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
			var cell: PackedInt32Array = _cells.get(key, PackedInt32Array())
			cell.append(i)
			_cells[key] = cell
		s += SAMPLE_M
