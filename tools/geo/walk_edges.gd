extends RefCounted
## Plan 0038, audit 1 (D-0038-04): the edges of the sidewalks of RoadBuilder that are too high over the ground beside them.
## A sidewalk is flat across and has the height of the line of its road, and the ground beside it can be lower: at a steep side
## street, and on the side of the houses. My step is 0.25 m, so such an edge stopped me.
## high_edges() measures each edge of the town. slopes() gives the strips that go from a high edge down to the ground.
## tools/geo/walk_slopes.gd writes them, RoadBuilder adds them to the sidewalks, and tests/unit/test_walk_slopes.gd counts the
## high edges that are left: none.

## An edge that is higher than this over the ground beside it is too high (m): Player.STEP.
const MOST_M := 0.25
## The ground is measured this far outside an edge (m), and at each part of this length along it.
const OUTSIDE_M := 0.15
## It is measured here too: on a steep hill, the ground can be low 0.15 m outside, and the edge itself is no wall.
const BESIDE_M := 0.03
const PART_M := 0.5
## The fall of a strip (m for each m: 27 degrees first), and the most width of a strip with it (m). On a steep hill the ground falls
## as fast as the strip, so the strip is steeper there.
const FALLS := [[0.5, 1.6], [0.7, 1.6], [1.0, 2.5], [1.5, 4.0], [3.0, 8.0]]
## A row of a strip that is this near to the line between its two neighbors goes out (m).
const STRAIGHT_M := 0.03
## The most parts of an edge between two strips that become one.
const JOIN := 8
## The foot of a strip goes this far into the ground (m): no gap on uneven ground.
const INTO_M := 0.03
const CELL := 4.0

var data: GeoData
## Each triangle of the floor of the sidewalks: [a, b, c, the chunk].
var triangles: Array = []
## Cell -> the numbers of its triangles.
var _cells: Dictionary = {}


## All the sidewalks of the town, also with the strips of data.walk_slopes. The chunks without heights are not in the game.
func _init(geo: GeoData) -> void:
	data = geo
	for key: Vector2i in data.road_parts:
		if data.has_chunk(key):
			var origin := origin_of(key)
			_add_floor(RoadBuilder.build(data, key, origin).collision, origin, key)


func _add_floor(faces: PackedVector3Array, origin: Vector3, key: Vector2i) -> void:
	for k in range(0, faces.size(), 3):
		_add(faces[k] + origin, faces[k + 1] + origin, faces[k + 2] + origin, key)


## Adds the strips of slopes(), as RoadBuilder does.
func add_slopes(slopes: Dictionary) -> void:
	for key: Vector2i in slopes:
		var strip := RoadBuilder._Strip.new()
		strip.slopes(slopes[key], origin_of(key))
		_add_floor(strip.vertices, origin_of(key), key)


func origin_of(key: Vector2i) -> Vector3:
	return Vector3(key.x * data.chunk_size, 0.0, key.y * data.chunk_size)


func _add(a: Vector3, b: Vector3, c: Vector3, key: Vector2i) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length() < 1e-5 or absf(normal.normalized().y) < 0.3:
		return
	var box := Rect2(a.x, a.z, 0.0, 0.0).expand(Vector2(b.x, b.z)).expand(Vector2(c.x, c.z))
	for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for z in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			_cells.get_or_add(Vector2i(x, z), []).append(triangles.size())
	triangles.append([a, b, c, key])


## The edges that no other triangle has: [from, to, the normal to the outside (x, z), the chunk].
func edges() -> Array:
	var found := {}
	for t: Array in triangles:
		for e: Array in [[0, 1, 2], [1, 2, 0], [2, 0, 1]]:
			var a: Vector3 = t[e[0]]
			var b: Vector3 = t[e[1]]
			var p := _name_of(a)
			var q := _name_of(b)
			if p == q:
				continue
			var name := [p, q] if p < q else [q, p]
			if found.has(name):
				found[name] = []
				continue
			var way := Vector2(b.x - a.x, b.z - a.z)
			var out := Vector2(-way.y, way.x).normalized()
			if out.dot(Vector2((t[e[2]] as Vector3).x - a.x, (t[e[2]] as Vector3).z - a.z)) > 0.0:
				out = -out
			found[name] = [a, b, out, t[3]]
	return found.values().filter(func(edge: Array) -> bool:
		return not edge.is_empty() and Vector2(edge[0].x - edge[1].x, edge[0].z - edge[1].z).length() > 0.02)


static func _name_of(p: Vector3) -> Vector3i:
	return Vector3i((p * 100.0).round())


## The height of the floor at a point (x, z): the ground, or a sidewalk that is higher.
func floor_at(p: Vector2) -> float:
	var best := ground_at(p)
	for k: int in _cells.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), []):
		var t: Array = triangles[k]
		var a: Vector3 = t[0]
		var one := Vector2(t[1].x - a.x, t[1].z - a.z)
		var two := Vector2(t[2].x - a.x, t[2].z - a.z)
		var to := p - Vector2(a.x, a.z)
		var whole := one.cross(two)
		if absf(whole) < 1e-7:
			continue
		var u := to.cross(two) / whole
		var v := one.cross(to) / whole
		if u > -0.001 and v > -0.001 and u + v < 1.001:
			best = maxf(best, a.y + u * (t[1].y - a.y) + v * (t[2].y - a.y))
	return best


## The height of the ground at a point, on the two triangles of a cell that the game draws (TerrainBuilder.arrays()).
func ground_at(p: Vector2) -> float:
	var key := data.chunk_of(p.x, p.y)
	var heights := data.chunk_heights(key)
	if heights.is_empty():
		return -INF
	var n := data.samples
	var col := (p.x - key.x * data.chunk_size) / data.grid
	var row := (p.y - key.y * data.chunk_size) / data.grid
	var c := clampi(floori(col), 0, n - 2)
	var r := clampi(floori(row), 0, n - 2)
	col -= c
	row -= r
	var right := heights[r * n + c + 1]
	var down := heights[(r + 1) * n + c]
	if col + row <= 1.0:
		var first := heights[r * n + c]
		return first + col * (right - first) + row * (down - first)
	var last := heights[(r + 1) * n + c + 1]
	return last + (1.0 - col) * (down - last) + (1.0 - row) * (right - last)


## How far a point of an edge is over the floor beside it (m). Past the last chunk there is no ground: 0.
func drop_at(p: Vector3, out: Vector2) -> float:
	var at := Vector2(p.x, p.z)
	var beside := floor_at(at + out * OUTSIDE_M)
	if p.y - beside > MOST_M:
		beside = maxf(beside, floor_at(at + out * BESIDE_M))
	return p.y - beside if beside > -INF else 0.0


## The places where an edge is too high: [the point, how high (m), the length (m)].
func high_edges() -> Array:
	var out: Array = []
	for edge: Array in edges():
		var a: Vector3 = edge[0]
		var b: Vector3 = edge[1]
		var n := maxi(1, ceili(a.distance_to(b) / PART_M))
		for k in n:
			var p := a.lerp(b, (k + 0.5) / n)
			var drop := drop_at(p, edge[2])
			if drop > MOST_M:
				out.append([p, drop, a.distance_to(b) / n])
	return out


## The strips from the high edges to the ground: chunk -> [[x, y, z of the top, x, y, z of the foot], ...], with an empty
## row between two strips. At a corner, the two edges have one foot, so the strips have no gap there.
func slopes() -> Dictionary:
	var all := edges()
	# The corner of two edges -> the sum of their directions.
	var corners := {}
	for edge: Array in all:
		for end: Vector3 in [edge[0], edge[1]]:
			var name := _name_of(end)
			corners[name] = corners.get(name, Vector2.ZERO) + edge[2]
	var out := {}
	for edge: Array in all:
		var a: Vector3 = edge[0]
		var b: Vector3 = edge[1]
		var n := maxi(1, ceili(a.distance_to(b) / PART_M))
		var strip: Array = []
		var parts: Array = range(n).map(func(k: int) -> bool: return _is_high(a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), edge[2]))
		# Two strips that are near to each other become one: short ones look like splinters on a hill.
		var last := -1
		for k in n:
			if parts[k]:
				if last >= 0 and k - last <= JOIN:
					for i in range(last + 1, k):
						parts[i] = true
				last = k
		for k in n + 1:
			var high: bool = k < n and parts[k]
			if high or not strip.is_empty():
				var p := a.lerp(b, float(k) / n)
				var way: Vector2 = edge[2]
				if k == 0 or k == n:
					var sum: Vector2 = corners[_name_of(p)]
					# Not where two edges look away from each other.
					way = sum.normalized() if sum.length() > 0.8 else way
				strip.append(_row(p, way))
			if not high and not strip.is_empty():
				# The strip ends in a point where the edge is low: on a steep hill, its side was a high edge too.
				if strip.size() > 2:
					for i: int in [0, strip.size() - 1]:
						var top := Vector3(strip[i][0], strip[i][1], strip[i][2])
						var way := (Vector2(strip[i][3], strip[i][5]) - Vector2(top.x, top.z)).normalized()
						if drop_at(top, way) < MOST_M:
							strip[i] = [top.x, top.y, top.z, top.x, top.y - INTO_M, top.z]
				out.get_or_add(edge[3], []).append_array(_simple(strip) + [[]])
				strip = []
	return out


## True when a part of an edge is too high at one of its ends or in its middle.
func _is_high(a: Vector3, b: Vector3, out: Vector2) -> bool:
	return [a, a.lerp(b, 0.5), b].any(func(p: Vector3) -> bool: return drop_at(p, out) > MOST_M - 0.01)


func _row(top: Vector3, way: Vector2) -> Array:
	var at := Vector2(top.x, top.z)
	var fall := 0.0
	var wide := 0.0
	# A strip is not much wider than on flat ground: where the ground falls too, its side is high.
	var most := drop_at(top, way) * 2.2 + 0.05
	for form: Array in FALLS:
		fall = form[0]
		var limit: float = form[1] if form == FALLS[-1] else minf(form[1], most)
		wide = 0.05
		while wide < limit and top.y - wide * fall > floor_at(at + way * wide) - INTO_M:
			wide += 0.05
		if wide < limit:
			break
	var foot := at + way * wide
	var row := [top.x, top.y, top.z, foot.x, top.y - wide * fall, foot.y]
	return row.map(func(v: float) -> float: return snappedf(v, 0.01))


## A strip without the rows that are on the line between the rows beside them.
static func _simple(strip: Array) -> Array:
	var out: Array = [strip[0]]
	var from := 0
	for to in range(2, strip.size()):
		for k in range(from + 1, to):
			var part := float(k - from) / (to - from)
			var off := false
			for i in 6:
				off = off or absf(lerpf(strip[from][i], strip[to][i], part) - strip[k][i]) > STRAIGHT_M
			if off:
				from = to - 1
				out.append(strip[from])
				break
	return out + ([strip[-1]] if strip.size() > 1 else [])
