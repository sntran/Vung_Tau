class_name DataLots
extends Node3D
## The lots and the sidewalks of the streets of the old center from the data of 2019
## (data/geo/build/lots.json, tools/city/lots.py). They are the default look of
## the Vũng Tàu world (plan 0032, Q3). With the argument --look=old (on the web,
## the URL parameter look=old), the game shows the boxes of the town in their
## place, with no poles and no traffic.
##
## Plan 0036, step 2 (R7): this node builds no house. The house of each lot is a
## record of the town (tools/geo/geodata/town_lots.py): TownField shows its walls,
## and TownFronts its parts near me, as for each other house of the town. This node
## has the lots for the traffic and the street trees (outside_point(), on_line(),
## has_lot_at()), and it makes the sidewalks with their curbs, from the road to the
## front of the houses. They come after the first frame, the nearest first, in
## steps of at most STEP_MS in a frame. While the world builds its start, the steps
## take VungTau.lots_time_ms() of a frame (VungTau.builds_start()).

const FILE := "lots.json"
## outside_point(): the gap out of a lot (m), and the most lots to go out of.
const OUTSIDE_GAP := 0.05
const OUTSIDE_TRIES := 3
## on_line(): the distance between two looks (m).
const LINE_STEP := 2.0
## Report 0035, D-0035-13: the start waits for the sidewalks nearer than this (m).
const SEEN_RANGE := 60.0
## The time between two looks at the distances (s).
const CHECK_TIME := 0.25
## The time of the build of the sidewalks in a frame (ms): the game does the next
## step only before this time.
const STEP_MS := 4.0
## The part of a long frame that the build can take: a frame gets at most this
## much longer (_frame_ms()).
const STEP_SHARE := 0.05
## The size of a tile of the sidewalks (m).
const WALK_TILE := 256.0
## The sidewalks show to this distance of the middle of their tile (m).
const SIDEWALK_RANGE := 450.0
## The top of the sidewalk over the ground (m).
const SIDEWALK_HEIGHT := 0.16
## The foot of the slanted curb of a street whose road has no sidewalk of its own (RoadBuilder), over the ground (m).
const GUTTER_HEIGHT := 0.05
## The step along the street of the sidewalk (m).
const SIDEWALK_STEP := 2.0
## A sidewalk keeps its top this far over the ground (m), else it goes along the
## ground in bands this wide (m; sidewalk_tops()).
const WALK_CLEAR := 0.05
const WALK_BAND := 1.0
## The size of a cell of the lookup of the lots (m).
const LOOKUP_CELL := 20.0

## The pieces of the file: {id, name, line, ways: the ids of its ways, chunks: of the ground}.
var pieces: Array[Dictionary] = []
## All the lots of the file.
var lots: Array[Dictionary] = []
## The outline of each lot (game x, z).
var footprints: Array[PackedVector2Array] = []
## The asphalt of the roads near the sidewalks that are built.
var _roads := RoadCut.new()
var _lookup: Dictionary = {}
## The box of each footprint (PT-94: lot_at() tests the box first).
var _boxes: Array[Rect2] = []
var _world: VungTau
var _wait := 0.0
## False until the first frame is on the screen.
var _drawn := false
## The tiles of the sidewalks to build after the first frame: tile -> {entries:
## [[piece, sidewalk]], box: of their lines, tool: SurfaceTool or null, distance:
## from the last look}.
var _walk_tiles: Dictionary = {}
## The sidewalks for walk_top(): [the line, 1.0 on its left side or -1.0, the curb ([s, m], ...), the front (m), the box,
## the number of bands across, the lines across that walk_top() made: m along the street -> _line_at()].
var _walks: Array = []


## True when the world shows the houses of the data: always, but not with --look=old.
static func wanted() -> bool:
	return GameState.arg_value("look") != "old"


func setup(w: VungTau) -> bool:
	_world = w
	var path := w.data.root.path_join(FILE)
	if not GeoData.has_file(path):
		push_warning("DataLots: %s is not there (tools/city/lots.py makes it)." % path)
		return false
	var parsed: Variant = JSON.parse_string(GeoData.read_text(path))
	if not parsed is Dictionary:
		push_error("DataLots: %s cannot be read." % path)
		return false
	for street: Dictionary in parsed.get("streets", []):
		var piece := _read_piece(street)
		if piece.is_empty():
			continue
		pieces.append(piece)
		var line: PackedVector2Array = piece.line
		for sidewalk: Dictionary in street.get("sidewalks", []):
			var key := _tile_of(line[line.size() / 2])
			if not _walk_tiles.has(key):
				_walk_tiles[key] = {"entries": [], "box": Rect2(line[0], Vector2.ZERO), "tool": null, "distance": INF}
			_walk_tiles[key].entries.append([piece, sidewalk])
			_walks.append(_walk_of(line, sidewalk))
			for p in line:
				_walk_tiles[key].box = (_walk_tiles[key].box as Rect2).expand(p)
	RenderingServer.frame_post_draw.connect(_after_first_draw, CONNECT_ONE_SHOT)
	return true


## The chunks of the ground with the lines of the streets.
static func chunks_of(streets: Array, data: GeoData) -> Array:
	var keys := {}
	for street: Dictionary in streets:
		for p: Array in street.get("line", []):
			keys[data.chunk_of(float(p[0]), float(p[1]))] = true
	return keys.keys()


## The ids of the ways of a street.
static func own_ways(street: Dictionary) -> Dictionary:
	var ways := {}
	for id: float in street.get("ways", []):
		ways[int(id)] = true
	return ways


## Report 0032, D-0032-02: the sidewalks show after the first frame.
func _after_first_draw() -> void:
	set_deferred("_drawn", true)


## Reads a piece: its line, its lots, and the chunks of the ground under it.
func _read_piece(street: Dictionary) -> Dictionary:
	var line := PackedVector2Array()
	for p: Array in street.get("line", []):
		line.append(Vector2(p[0], p[1]))
	if line.size() < 2:
		return {}
	for lot: Dictionary in street.lots:
		var ring := PackedVector2Array()
		for p: Array in lot.outline:
			ring.append(Vector2(p[0], p[1]))
		_add_lookup(lots.size(), ring)
		footprints.append(ring)
		lots.append(lot)
	var ways := own_ways(street)
	var walks := _world.data.roads.any(func(road: Dictionary) -> bool:
		return ways.has(int(road.id)) and str(road.get("sidewalk", "")) != "" and float(road.width) >= RoadBuilder.MIN_SIDEWALK_ROAD)
	return {"id": str(street.id), "name": str(street.get("name", "")), "line": line, "ways": ways, "walks": walks,
			"chunks": chunks_of([street], _world.data)}


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _walk_tiles.is_empty():
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = CHECK_TIME
		var eye := Vector2(camera.global_position.x, camera.global_position.z)
		for key: Vector2i in _walk_tiles:
			_walk_tiles[key].distance = _box_distance(_walk_tiles[key].box, eye)
	if not _drawn:
		return
	var end := Time.get_ticks_usec() + _frame_ms(delta) * 1000.0
	while not _walk_tiles.is_empty() and Time.get_ticks_usec() < end:
		_step_sidewalks(_nearest_walk())


## The tile of the sidewalks to build next: the one with a part, or the nearest one.
func _nearest_walk() -> Vector2i:
	var best: Vector2i = _walk_tiles.keys()[0]
	for key: Vector2i in _walk_tiles:
		var tile: Dictionary = _walk_tiles[key]
		if tile.tool != null:
			return key
		if tile.distance < _walk_tiles[best].distance:
			best = key
	return best


## The time of the build in a frame (ms): STEP_MS, or the time of the start that
## is left in the frame while the world builds its start (plan 0031, D12). On a
## slow computer a frame is long, and a rider goes far in it: there the build
## takes STEP_SHARE of the frame before.
func _frame_ms(frame_s: float) -> float:
	if _world != null and _world.builds_start():
		return _world.lots_time_ms()
	return maxf(STEP_MS, frame_s * 1000.0 * STEP_SHARE)


## The count of the tiles of the sidewalks that wait.
func pending() -> int:
	return _walk_tiles.size()


## The count of the tiles of the sidewalks that wait within the distance of a point.
func pending_near(point: Vector2, distance: float) -> int:
	var count := 0
	for key: Vector2i in _walk_tiles:
		count += 1 if _box_distance(_walk_tiles[key].box, point) < distance else 0
	return count


## Builds all the sidewalks now (a play test that goes to another place).
func build_all() -> void:
	while not _walk_tiles.is_empty():
		_step_sidewalks(_walk_tiles.keys()[0])


static func _tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / WALK_TILE), floori(p.y / WALK_TILE))


static func _tile_center(key: Vector2i) -> Vector3:
	return Vector3((key.x + 0.5) * WALK_TILE, 0.0, (key.y + 0.5) * WALK_TILE)


static func _box_distance(box: Rect2, point: Vector2) -> float:
	return point.distance_to(point.clamp(box.position, box.end))


## Adds the sidewalk of one side of a piece to its tile: a strip from the road
## to the front line of the houses, SIDEWALK_HEIGHT over the ground, with a curb
## face. The strip stops at the asphalt of the other roads, with a curb there
## too (report 0035, D-0035-08). Only a look: the player walks over it on the
## ground (the curb is low). With "gutter", the curb is slanted, as that of
## RoadBuilder: on a street whose road has no sidewalk of RoadBuilder.
func _add_sidewalk(tool: SurfaceTool, center: Vector3, sidewalk: Dictionary, line: PackedVector2Array, own: Dictionary,
		street: String, gutter: bool) -> void:
	var steps := sidewalk_steps(line, sidewalk, _roads, own)
	var tops := sidewalk_tops(steps, _world.ground_height)
	# The texture is in meters: x from the curb, y along the street (shaders/street.gdshader).
	var way := -1.0 if str(sidewalk.side) == "left" else 1.0
	var along := 0.0
	tool.set_color(Color(1.0 if RoadBuilder.looks().brick.has(street) else 0.0, 0.0, 0.0))
	for i in steps.size():
		var step: Dictionary = steps[i]
		var quads: Array = tops[i]
		var corners: PackedVector2Array = step.corners
		var length := corners[0].distance_to(corners[1])
		var forward := (corners[1] - corners[0]) / maxf(length, 0.001)
		var start := along if way > 0.0 else along + length
		along += length
		var place := func(p: Vector2) -> Vector2:
			return Vector2(absf((p - corners[0]).cross(forward)), start + way * (p - corners[0]).dot(forward))
		for piece: PackedVector2Array in step.pieces:
			for quad: Array[Vector3] in quads:
				var points: Array[Vector3] = []
				for p in _in_band(piece, quad) if quads.size() > 1 else piece:
					points.append(_on_quads(p, [quad]))
				for k in range(1, points.size() - 1):
					for p: Vector3 in [points[0], points[k], points[k + 1]]:
						tool.set_uv(place.call(Vector2(p.x, p.z)))
						tool.add_vertex(p - center)
		for curb: Array in step.curbs:
			var a := _on_quads(curb[0], quads)
			var b := _on_quads(curb[1], quads)
			var a_low := _on_ground(curb[0], -0.05)
			var b_low := _on_ground(curb[1], -0.05)
			for p: Vector3 in [a_low, b_low, b, a_low, b, a]:
				tool.set_uv(Vector2(0.0, (place.call(Vector2(p.x, p.z)) as Vector2).y))
				tool.add_vertex(p - center)
		if not gutter:
			continue
		var middle := (corners[0] + corners[1] + corners[2] + corners[3]) / 4.0
		for edge: Array in step.gutters:
			var a: Vector2 = edge[0]
			var b: Vector2 = edge[1]
			var out := (b - a).normalized().orthogonal() * RoadBuilder.GUTTER
			if out.dot(a - middle) < 0.0:
				out = -out
			var far := Vector2(-RoadBuilder.GUTTER, 0.0)
			var from := Vector2(0.0, (place.call(a) as Vector2).y)
			var to := Vector2(0.0, (place.call(b) as Vector2).y)
			for corner: Array in [[a, from], [a + out, from + far], [b + out, to + far], [a, from], [b + out, to + far], [b, to]]:
				tool.set_uv(corner[1])
				var foot: bool = (corner[1] as Vector2).x < 0.0
				tool.add_vertex((_on_ground(corner[0], GUTTER_HEIGHT) if foot else _on_quads(corner[0], quads)) - center)


static func _walk_of(line: PackedVector2Array, sidewalk: Dictionary) -> Array:
	var curb := PackedVector2Array()
	for p: Array in sidewalk.curb:
		curb.append(Vector2(p[0], p[1]))
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	var front := float(sidewalk.front_m)
	var widest := 0.0
	for p in curb:
		widest = maxf(widest, front - p.y)
	return [line, 1.0 if str(sidewalk.side) == "left" else -1.0, curb, front, box.grow(front), maxi(ceili(widest / WALK_BAND), 1), {}]


## Plan 0040: the height of the top of a sidewalk at a point (x, z of the game), as sidewalk_tops() draws it, or -INF where
## no sidewalk of these streets is. A thing that stands on the sidewalk uses this height.
func walk_top(p: Vector2) -> float:
	var best := -INF
	for walk: Array in _walks:
		if not (walk[4] as Rect2).has_point(p):
			continue
		var line: PackedVector2Array = walk[0]
		var curb: PackedVector2Array = walk[2]
		var near := INF
		var out := 0.0
		var at := 0.0
		var s := 0.0
		for i in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			if q.distance_to(p) < near:
				var d := (line[i + 1] - line[i]).normalized()
				near = q.distance_to(p)
				out = (p - q).dot(Vector2(d.y, -d.x)) * float(walk[1])
				at = s + line[i].distance_to(q)
			s += line[i].distance_to(line[i + 1])
		if at < curb[0].x or at > curb[-1].x or out < _edge_at(curb, at) or out > float(walk[3]):
			continue
		# The two lines across of the step with the point (sidewalk_steps()).
		var from := curb[0].x + floorf((at - curb[0].x) / SIDEWALK_STEP) * SIDEWALK_STEP
		var to := minf(from + SIDEWALK_STEP, curb[-1].x)
		var lines: Array = []
		for s_m: float in [from, to]:
			if not (walk[6] as Dictionary).has(s_m):
				walk[6][s_m] = _line_at(walk, s_m)
			lines.append(walk[6][s_m])
		if float(walk[1]) > 0.0:
			lines.reverse()
		var a: Array = lines[0][0]
		var b: Array = lines[1][0]
		var n := mini(a.size(), b.size()) - 1
		if lines[0][1] or lines[1][1]:
			for k in n:
				best = maxf(best, height_on([a[k], b[k], b[k + 1], a[k + 1]], p))
		else:
			best = maxf(best, height_on([a[0], b[0], b[-1], a[-1]], p))
	return best


## The height of a quad of a sidewalk at a point, with the two triangles of its mesh, or -INF outside it.
static func height_on(quad: Array, p: Vector2) -> float:
	for three: Array in [[0, 1, 2], [0, 2, 3]]:
		var a: Vector3 = quad[three[0]]
		var b: Vector3 = quad[three[1]]
		var c: Vector3 = quad[three[2]]
		if Geometry2D.point_is_inside_triangle(p, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
			var plane := Plane(a, b, c)
			return (plane.d - plane.normal.x * p.x - plane.normal.z * p.y) / plane.normal.y
	return -INF


static func _edge_at(curb: PackedVector2Array, at: float) -> float:
	var entry := 0
	while entry < curb.size() - 2 and curb[entry + 1].x < at:
		entry += 1
	return remap(clampf(at, curb[entry].x, curb[entry + 1].x), curb[entry].x, curb[entry + 1].x, curb[entry].y, curb[entry + 1].y)


## The line across a sidewalk at "at" m along the street, as sidewalk_tops() has it (_line_across()).
func _line_at(walk: Array, at: float) -> Array:
	var line: PackedVector2Array = walk[0]
	var i := 0
	var s := at
	while i < line.size() - 2 and s > line[i].distance_to(line[i + 1]):
		s -= line[i].distance_to(line[i + 1])
		i += 1
	var d := (line[i + 1] - line[i]).normalized()
	var foot := line[i] + d * s
	var normal := Vector2(d.y, -d.x) * float(walk[1])
	var edge := _edge_at(walk[2], at)
	var front := maxf(float(walk[3]), edge)
	return _line_across(foot + normal * edge, foot + normal * front, int(walk[5]), _world.ground_height, {})


## The height of the sidewalk over the ground at a point, or -INF where no sidewalk of these streets is.
func walk_lift(p: Vector2) -> float:
	var top := walk_top(p)
	return top - _world.ground_height(p.x, p.y) if top > -INF else top


func _on_ground(p: Vector2, over: float) -> Vector3:
	return Vector3(p.x, _world.ground_height(p.x, p.y) + over, p.y)


## The tops of the steps of a sidewalk (sidewalk_steps()): for each step, its
## quads [edge, edge, front, front] as points (Vector3). "height" gives the
## ground at x, z.
##
## Report 0035, audit 5: a step is one quad when the ground under it is flat. At
## a line across where the ground comes nearer than WALK_CLEAR to the top, the top
## goes along the ground in bands of WALK_BAND, and the two steps at that line get
## the bands. Two steps have the same heights at their common line.
static func sidewalk_tops(steps: Array, height: Callable) -> Array:
	var widest := 0.0
	for step: Dictionary in steps:
		var c: PackedVector2Array = step.corners
		widest = maxf(widest, maxf(c[0].distance_to(c[3]), c[1].distance_to(c[2])))
	var bands := maxi(ceili(widest / WALK_BAND), 1)
	var lines := {}
	var result: Array = []
	for step: Dictionary in steps:
		var c: PackedVector2Array = step.corners
		var from: Array = _line_across(c[0], c[3], bands, height, lines)
		var to: Array = _line_across(c[1], c[2], bands, height, lines)
		var quads: Array = []
		if from[1] or to[1]:
			for k in bands:
				quads.append([from[0][k], to[0][k], to[0][k + 1], from[0][k + 1]] as Array[Vector3])
		else:
			quads.append([from[0][0], to[0][0], to[0][bands], from[0][bands]] as Array[Vector3])
		result.append(quads)
	return result


## The top of a sidewalk along a line across it, from the edge at the road to the
## front: [bands + 1 points, true when they are not on one line]. "lines" keeps them.
static func _line_across(edge: Vector2, front: Vector2, bands: int, height: Callable, lines: Dictionary) -> Array:
	if lines.has(edge):
		return lines[edge]
	var first := float(height.call(edge.x, edge.y)) + SIDEWALK_HEIGHT
	var last := maxf(float(height.call(front.x, front.y)) + SIDEWALK_HEIGHT, first - 0.3)
	var points: Array[Vector3] = []
	var bent := false
	var on_ground: Array[Vector3] = []
	var along := (front - edge).orthogonal().normalized() * SIDEWALK_STEP / 2.0
	for k in bands + 1:
		var t := float(k) / bands
		var p := edge.lerp(front, t)
		var y := lerpf(first, last, t)
		points.append(Vector3(p.x, y, p.y))
		var top := y
		if k > 0:
			# The ground can be higher between this line and the next one.
			var ground := float(height.call(p.x, p.y))
			var beside := maxf(float(height.call(p.x + along.x, p.y + along.y)), float(height.call(p.x - along.x, p.y - along.y)))
			bent = bent or y - maxf(ground, beside) < WALK_CLEAR
			top = maxf(y, maxf(ground + SIDEWALK_HEIGHT, beside + WALK_CLEAR))
		on_ground.append(Vector3(p.x, top, p.y))
	lines[edge] = [on_ground if bent else points, bent]
	return lines[edge]


## The part of a convex piece of a step in one of its quads (with a positive area).
static func _in_band(piece: PackedVector2Array, quad: Array[Vector3]) -> PackedVector2Array:
	var part := piece
	for k: int in [0, 2]:
		if part.size() >= 3:
			part = RoadCut.half_of(part, Vector2(quad[k].x, quad[k].z), Vector2(quad[k + 1].x, quad[k + 1].z))
	return part


## A point of a step on its top. A quad is the two triangles of its corners 0,
## 1, 2 and 0, 2, 3: the point is on the triangle that has it, or on the nearest one.
static func _on_quads(p: Vector2, quads: Array) -> Vector3:
	var best := 0.0
	var least := -INF
	for tops: Array[Vector3] in quads:
		var a := Vector2(tops[0].x, tops[0].z)
		for k in [1, 2]:
			var b := Vector2(tops[k].x, tops[k].z) - a
			var c := Vector2(tops[k + 1].x, tops[k + 1].z) - a
			var whole := b.cross(c)
			if absf(whole) < 1e-6:
				continue
			var u := (p - a).cross(c) / whole
			var v := b.cross(p - a) / whole
			var inside := minf(minf(u, v), 1.0 - u - v)
			if inside > least:
				least = inside
				best = tops[0].y + u * (tops[k].y - tops[0].y) + v * (tops[k + 1].y - tops[0].y)
	return Vector3(p.x, best, p.y)


## The sidewalk of one side of a piece in steps of SIDEWALK_STEP: [{corners:
## the two points at the road and the two at the front, pieces: the convex parts
## out of the asphalt of the roads, curbs: [[from, to], ...], gutters: the curbs
## that are at asphalt}]. All in game x, z,
## with a positive area. "roads" is null for the strip with no cut, and "own" has
## the ids of the ways of the street. The curb of the sidewalk is [[s, m], ...]:
## the distance from the line at s (m along the line), straight between two
## entries (plan 0032, Q9 to Q13: the line of the lots stays when the street moves).
static func sidewalk_steps(line: PackedVector2Array, sidewalk: Dictionary, roads: RoadCut, own: Dictionary) -> Array:
	var result: Array = []
	var sign := 1.0 if str(sidewalk.side) == "left" else -1.0
	var curb := PackedVector2Array()
	for p: Array in sidewalk.curb:
		curb.append(Vector2(p[0], p[1]))
	var front := float(sidewalk.front_m)
	var points := _resample(_part_of(line, curb[0].x, curb[curb.size() - 1].x), SIDEWALK_STEP)
	var rows: Array = []
	var at := curb[0].x
	var entry := 0
	for i in points.size():
		var a := points[maxi(i - 1, 0)]
		var b := points[mini(i + 1, points.size() - 1)]
		var d := (b - a).normalized()
		# The normal to the left of the way (as in tools/city/lots.py).
		var n := Vector2(d.y, -d.x) * sign
		at += points[i].distance_to(a)
		while entry < curb.size() - 2 and curb[entry + 1].x < at:
			entry += 1
		var edge := remap(clampf(at, curb[entry].x, curb[entry + 1].x), curb[entry].x, curb[entry + 1].x,
				curb[entry].y, curb[entry + 1].y)
		rows.append([points[i] + n * edge, points[i] + n * maxf(front, edge)])
	for i in rows.size() - 1:
		if maxf((rows[i][0] as Vector2).distance_to(rows[i][1]), (rows[i + 1][0] as Vector2).distance_to(rows[i + 1][1])) < 0.5:
			continue
		# On the left side, the strip goes back along the line: the area stays positive.
		var from: Array = rows[i] if sign < 0.0 else rows[i + 1]
		var to: Array = rows[i + 1] if sign < 0.0 else rows[i]
		var corners := PackedVector2Array([from[0], to[0], to[1], from[1]])
		var others: Array[PackedVector2Array] = []
		if roads != null:
			others = roads.near(corners, own)
		var pieces := RoadCut.cut(corners, others)
		# The curb is at the road, at the two ends of the strip, and at each cut.
		var lines: Array = [[from[0], to[0]]]
		if i == 0:
			lines.append(rows[0])
		if i == rows.size() - 2:
			lines.append(rows[i + 1])
		var curbs: Array = []
		var gutters: Array = []
		for piece in pieces:
			gutters.append_array(RoadCut.shared_edges(piece, others))
			gutters.append_array(RoadCut.edges_on(piece, lines[0][0], lines[0][1]))
			for each: Array in lines.slice(1):
				curbs.append_array(RoadCut.edges_on(piece, each[0], each[1]))
		result.append({"corners": corners, "pieces": pieces, "curbs": gutters + curbs, "gutters": gutters})
	return result


## One step of the build of a tile of the sidewalks: the sidewalk of one side of a
## piece, then the mesh.
func _step_sidewalks(key: Vector2i) -> void:
	var tile: Dictionary = _walk_tiles[key]
	if tile.tool == null:
		tile.tool = SurfaceTool.new()
		(tile.tool as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	if not tile.entries.is_empty():
		var entry: Array = tile.entries.pop_back()
		var piece: Dictionary = entry[0]
		_roads.add_chunks(_world.data, piece.chunks)
		_add_sidewalk(tile.tool, _tile_center(key), entry[1], piece.line, piece.ways, piece.name, not piece.walks)
		return
	(tile.tool as SurfaceTool).generate_normals()
	var node := MeshInstance3D.new()
	node.name = "Sidewalks_%d_%d" % [key.x, key.y]
	node.mesh = (tile.tool as SurfaceTool).commit()
	node.material_override = _world._road_materials.sidewalk
	node.position = _tile_center(key)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = SIDEWALK_RANGE
	add_child(node)
	_walk_tiles.erase(key)
	if _walk_tiles.is_empty():
		_roads = null


## The part of a line from s0 to s1 (m along the line).
static func _part_of(line: PackedVector2Array, s0: float, s1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var s := 0.0
	for i in line.size() - 1:
		var length := line[i].distance_to(line[i + 1])
		if s + length > s0 and s < s1:
			if out.is_empty():
				out.append(line[i].lerp(line[i + 1], clampf((s0 - s) / length, 0.0, 1.0)))
			out.append(line[i].lerp(line[i + 1], clampf((s1 - s) / length, 0.0, 1.0)))
		s += length
	return out


## The points of the line every step (m).
static func _resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	var left := step
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var length := a.distance_to(b)
		var t := left
		while t <= length:
			out.append(a.lerp(b, t / length))
			t += step
		left = t - length
	if out[out.size() - 1].distance_to(line[line.size() - 1]) > 0.1:
		out.append(line[line.size() - 1])
	return out


func _add_lookup(index: int, ring: PackedVector2Array) -> void:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	if _boxes.size() <= index:
		_boxes.resize(index + 1)
	_boxes[index] = box.grow(0.001)
	for cx in range(floori(box.position.x / LOOKUP_CELL), floori(box.end.x / LOOKUP_CELL) + 1):
		for cz in range(floori(box.position.y / LOOKUP_CELL), floori(box.end.y / LOOKUP_CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _lookup.has(key):
				_lookup[key] = []
			_lookup[key].append(index)


## The index of the lot that has the point (game x, z), or -1.
func lot_at(x: float, z: float) -> int:
	var p := Vector2(x, z)
	for index: int in _lookup.get(Vector2i(floori(x / LOOKUP_CELL), floori(z / LOOKUP_CELL)), []):
		if _boxes[index].has_point(p) and Geometry2D.is_point_in_polygon(p, footprints[index]):
			return index
	return -1


## Plan 0032, R7: the point itself when no lot has it, else the nearest point
## of the outline of its lot, OUTSIDE_GAP m out of it (a house is solid for
## the traffic: a vehicle slides on its edge). A lot in a row has lots at its
## sides: the point goes out of the next lot too, a few times at most.
func outside_point(p: Vector2) -> Vector2:
	for i in OUTSIDE_TRIES:
		var index := lot_at(p.x, p.y)
		if index < 0:
			return p
		var ring: PackedVector2Array = footprints[index]
		var best := p
		var best_d := INF
		for k in ring.size():
			var c := Geometry2D.get_closest_point_to_segment(p, ring[k], ring[(k + 1) % ring.size()])
			var d := c.distance_to(p)
			if d < best_d:
				best_d = d
				best = c + (c - p).normalized() * OUTSIDE_GAP if d > 0.0 else c
		p = best
	return p


## True when a lot is on the line from a to b (a look each "step" m).
func on_line(a: Vector2, b: Vector2, step := LINE_STEP) -> bool:
	var steps := ceili(a.distance_to(b) / step)
	for k in range(1, steps):
		var p := a.lerp(b, float(k) / steps)
		# PT-94: most of the cells have no lot.
		if _lookup.has(Vector2i(floori(p.x / LOOKUP_CELL), floori(p.y / LOOKUP_CELL))) and lot_at(p.x, p.y) >= 0:
			return true
	return false


## True when a lot has the point (game x, z): the street trees leave it out.
func has_lot_at(x: float, z: float) -> bool:
	return lot_at(x, z) >= 0
