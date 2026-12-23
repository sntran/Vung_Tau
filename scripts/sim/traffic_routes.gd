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

## Each lane: "name", "type", "hem", "oneway", "half", "from", "to",
## "length", "points" (PackedVector2Array), "heights" (PackedFloat32Array),
## "dist" (the distance of each point from the start), "next"
## (PackedInt32Array) and "chances" (PackedFloat32Array, the sum of each
## chance up to this one).
var edges: Array[Dictionary] = []
## Each node: "pos" (Vector2), "exit", "junction".
var nodes: Array[Dictionary] = []
## D-0035-14 (D11): the same numbers of each lane as in "edges", for the step
## of each vehicle: with no Dictionary. _enters and _leaves: 1 when the lane
## starts or ends at a junction.
var _points: Array[PackedVector2Array] = []
var _dists: Array[PackedFloat32Array] = []
var _heights: Array[PackedFloat32Array] = []
var _halves := PackedFloat64Array()
var _lengths := PackedFloat64Array()
var _enters := PackedByteArray()
var _leaves := PackedByteArray()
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
## The lanes that go into each lane (before_of()).
var _before: Array[PackedVector2Array] = []


## The routes of the file, or null when the file is not there.
static func load_file(path := PATH) -> TrafficRoutes:
	if not GeoData.has_file(path):
		return null
	var record: Variant = JSON.parse_string(GeoData.read_text(path))
	if not record is Dictionary:
		push_error("TrafficRoutes: %s is not a JSON object" % path)
		return null
	return from_record(record)


static func from_record(record: Dictionary) -> TrafficRoutes:
	var r := TrafficRoutes.new()
	for n: Dictionary in record.get("nodes", []):
		r.nodes.append({"pos": Vector2(float(n.pos[0]), float(n.pos[1])), "exit": bool(n.get("exit", false)),
				"junction": bool(n.get("junction", false))})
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
		var next := PackedInt32Array()
		var chances := PackedFloat32Array()
		var sum := 0.0
		for pair: Array in e.get("next", []):
			next.append(int(pair[0]))
			sum += float(pair[1])
			chances.append(sum)
		r.edges.append({"name": str(e.get("name", "")), "type": str(e.get("type", "")), "hem": bool(e.get("hem", false)),
				"oneway": bool(e.get("oneway", false)), "half": float(e.get("half", 1.0)), "from": int(e.from), "to": int(e.to),
				"length": total, "points": points, "heights": heights, "dist": dist, "next": next, "chances": chances})
		r._points.append(points)
		r._dists.append(dist)
		r._heights.append(heights)
		r._halves.append(float(e.get("half", 1.0)))
		r._lengths.append(total)
		r._enters.append(1 if r.nodes[int(e.from)].junction else 0)
		r._leaves.append(1 if r.nodes[int(e.to)].junction else 0)
	r._make_samples()
	r._make_segment_cells()
	return r


func length(edge: int) -> float:
	return _lengths[edge]


func name_of(edge: int) -> String:
	return edges[edge].name


func half_of(edge: int) -> float:
	return _halves[edge]


## The chance of each next lane of a lane (in the order of next_of()).
func chances_of(edge: int) -> Array[float]:
	var out: Array[float] = []
	var before := 0.0
	for c: float in edges[edge].chances:
		out.append(c - before)
		before = c
	return out


func next_of(edge: int) -> PackedInt32Array:
	return edges[edge].next


## The next lane for a random number r from 0 to 1, or -1 at an exit.
func pick_next(edge: int, r: float) -> int:
	var next: PackedInt32Array = edges[edge].next
	var chances: PackedFloat32Array = edges[edge].chances
	if next.is_empty():
		return -1
	for k in next.size():
		if r < chances[k]:
			return next[k]
	return next[next.size() - 1]


## The lanes that go into a lane, each with the part of its vehicles that takes
## this lane: Vector2(lane, part).
func before_of(edge: int) -> PackedVector2Array:
	if _before.is_empty():
		_before.resize(edges.size())
		for e in edges.size():
			_before[e] = PackedVector2Array()
		for e in edges.size():
			var last := 0.0
			for k in (edges[e].next as PackedInt32Array).size():
				var chance: float = edges[e].chances[k]
				_before[edges[e].next[k]].append(Vector2(e, chance - last))
				last = chance
	return _before[edge]


func ends_at_exit(edge: int) -> bool:
	return nodes[edges[edge].to].exit


func ends_at_junction(edge: int) -> bool:
	return _leaves[edge] == 1


func starts_at_junction(edge: int) -> bool:
	return _enters[edge] == 1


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


## The distance along the lane of its point nearest to pos.
func along(edge: int, pos: Vector2) -> float:
	var e := edges[edge]
	var points: PackedVector2Array = e.points
	var dist: PackedFloat32Array = e.dist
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
	var e := edges[edge]
	var points: PackedVector2Array = e.points
	var dist: PackedFloat32Array = e.dist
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
		out.append_array(b.slice(start))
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
	out.append_array(b.slice(ahead_of))
	return out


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
	var points: PackedVector2Array = edges[edge].points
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
				var at := Vector2(_samples[i * 4], _samples[i * 4 + 1])
				var d := at.distance_squared_to(center)
				if d >= min_sq and d <= max_sq:
					out.append([int(_samples[i * 4 + 2]), _samples[i * 4 + 3]])
	return out


## The sum of per_lane[lane] * SAMPLE_M over the samples in each ring of
## "step" m around center, to r_max: ring k is from k * step to (k + 1) *
## step (plan 0032, D4: Traffic.reach()). One pass over the samples, with no
## sort.
func sums_by_ring(center: Vector2, r_max: float, step: float, per_lane: PackedFloat32Array) -> PackedFloat32Array:
	var rings := PackedFloat32Array()
	rings.resize(ceili(r_max / step))
	var lo := Vector2i(floori((center.x - r_max) / CELL), floori((center.y - r_max) / CELL))
	var hi := Vector2i(floori((center.x + r_max) / CELL), floori((center.y + r_max) / CELL))
	var max_sq := r_max * r_max
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cell: Variant = _cells.get(Vector2i(cx, cz))
			if cell == null:
				continue
			for i: int in cell:
				var d := Vector2(_samples[i * 4], _samples[i * 4 + 1]).distance_squared_to(center)
				if d <= max_sq:
					var k := mini(int(sqrt(d) / step), rings.size() - 1)
					rings[k] += per_lane[int(_samples[i * 4 + 2])] * SAMPLE_M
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


## Each segment of each lane in each cell that its half of the road and
## CELL / 2 m around it touch (road_point() looks in one cell).
func _make_segment_cells() -> void:
	_segment_cells.clear()
	for e in edges.size():
		var points: PackedVector2Array = edges[e].points
		var reach: float = edges[e].half + CELL / 2.0
		for k in points.size() - 1:
			var lo := Vector2(minf(points[k].x, points[k + 1].x), minf(points[k].y, points[k + 1].y)) - Vector2(reach, reach)
			var hi := Vector2(maxf(points[k].x, points[k + 1].x), maxf(points[k].y, points[k + 1].y)) + Vector2(reach, reach)
			for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
				for cz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
					var key := Vector2i(cx, cz)
					if not _segment_cells.has(key):
						_segment_cells[key] = PackedInt32Array()
					var cell: PackedInt32Array = _segment_cells[key]
					cell.append(e * SEGMENTS + k)
					_segment_cells[key] = cell


func _make_samples() -> void:
	_samples.clear()
	_cells.clear()
	for e in edges.size():
		var total: float = edges[e].length
		var s := SAMPLE_M / 2.0
		while s < total:
			var at := point_at(e, s)
			var i := _samples.size() / 4
			_samples.append_array(PackedFloat32Array([at.x, at.y, float(e), s]))
			var key := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
			if not _cells.has(key):
				_cells[key] = PackedInt32Array()
			var cell: PackedInt32Array = _cells[key]
			cell.append(i)
			_cells[key] = cell
			s += SAMPLE_M
