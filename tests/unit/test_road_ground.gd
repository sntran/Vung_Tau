extends GutTest
## Report 0009, D-0009-29, and report 0035, D-0035-08: no ground shows on the
## asphalt of a street or of a junction. The test makes the meshes of the ground
## and of the roads as the game does (each grid of the ground: 2 m, 4 m, and
## 8 m), and compares them at the junctions with the worst places. The check of
## all the streets is in tools/geo/tests/test_road_ground.py.

const ROOT := "res://data/geo/build"
## Junctions (game x, z): Trương Công Định at Quang Trung, at Thống Nhất, and at
## Ba Cu, Nguyễn Du, and the roundabout Lam Sơn.
const PLACES := [Vector2(97, 211), Vector2(785, -432), Vector2(1160, -1237), Vector2(165, -34), Vector2(21, -874)]
const RADIUS := 24.0
const STEP := 0.5
const PATCH_CELLS := 32
## The other roads count this far from the edge of a street of routes.json
## (JUNCTION_M in tools/geo/geodata/road_ground.py, with a margin).
const JUNCTION := 13.0

static var _data: GeoData


func before_all() -> void:
	_data = GeoData.open(ROOT)


## The highest asphalt at the points round a place: point -> height.
static func _asphalt(place: Vector2, vertices: PackedVector3Array, origin: Vector3, tops: Dictionary) -> void:
	for i in range(0, vertices.size(), 3):
		var a := vertices[i] + origin
		var b := vertices[i + 1] + origin
		var c := vertices[i + 2] + origin
		var box := Rect2(a.x, a.z, 0, 0).expand(Vector2(b.x, b.z)).expand(Vector2(c.x, c.z))
		if not box.grow(RADIUS).has_point(place):
			continue
		var whole := Vector2(b.x - a.x, b.z - a.z).cross(Vector2(c.x - a.x, c.z - a.z))
		if absf(whole) < 1e-5:
			continue
		for px in range(ceili(box.position.x / STEP), floori(box.end.x / STEP) + 1):
			for pz in range(ceili(box.position.y / STEP), floori(box.end.y / STEP) + 1):
				var p := Vector2(px, pz) * STEP
				var u := (p - Vector2(a.x, a.z)).cross(Vector2(c.x - a.x, c.z - a.z)) / whole
				var v := Vector2(b.x - a.x, b.z - a.z).cross(p - Vector2(a.x, a.z)) / whole
				if minf(minf(u, v), 1.0 - u - v) >= 0.0 and p.distance_to(place) < RADIUS:
					var key := Vector2i(px, pz)
					tops[key] = maxf(tops.get(key, -INF), a.y + u * (b.y - a.y) + v * (c.y - a.y))


## The height of the mesh of the ground at a point, for a patch of the chunk.
static func _ground(mesh: Array, count: int, step: float, p: Vector2) -> float:
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var c := clampi(floori(p.x / step), 0, count - 2)
	var r := clampi(floori(p.y / step), 0, count - 2)
	var fc := p.x / step - c
	var fr := p.y / step - r
	var a := vertices[r * count + c].y
	var b := vertices[r * count + c + 1].y
	var d := vertices[(r + 1) * count + c].y
	var e := vertices[(r + 1) * count + c + 1].y
	return a + fc * (b - a) + fr * (d - a) if fc + fr <= 1.0 else e + (1.0 - fc) * (d - e) + (1.0 - fr) * (b - e)


## The segments of the streets of the traffic near a place: [from, to, half].
func _streets_near(place: Vector2) -> Array:
	var ways := {}
	for e: Dictionary in JSON.parse_string(GeoData.read_text(ROOT.path_join("routes.json"))).edges:
		ways[int(e.road)] = true
	var result: Array = []
	for road: Dictionary in _data.roads:
		if not ways.has(int(road.id)):
			continue
		for i in range(1, road.points.size()):
			var a := Vector2(road.points[i - 1][0], road.points[i - 1][2])
			var b := Vector2(road.points[i][0], road.points[i][2])
			if place.distance_to(Geometry2D.get_closest_point_to_segment(place, a, b)) < RADIUS * 2.0:
				result.append([a, b, RoadBuilder.carriageway_half(road)])
	return result


func test_no_ground_is_over_the_asphalt_at_the_junctions() -> void:
	for place: Vector2 in PLACES:
		var tops := {}
		var chunk := _data.chunk_of(place.x, place.y)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var key := chunk + Vector2i(dx, dz)
				var box := Rect2(Vector2(key) * _data.chunk_size, Vector2.ONE * _data.chunk_size)
				if box.grow(RADIUS + 20.0).has_point(place):
					var origin := Vector3(key.x * _data.chunk_size, 0.0, key.y * _data.chunk_size)
					var roads := RoadBuilder.build(_data, key, origin)
					for kind: String in ["asphalt", "concrete"]:
						if roads[kind] != null:
							_asphalt(place, roads[kind][Mesh.ARRAY_VERTEX], origin, tops)
		var streets := _streets_near(place)
		for at: Vector2i in tops.keys():
			var p := Vector2(at) * STEP
			if not streets.any(func(e: Array) -> bool:
					return p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < e[2] + JUNCTION):
				tops.erase(at)
		assert_gt(tops.size(), 500, "the asphalt round %s" % place)
		for stride: int in [1, 2, 4]:
			var meshes := {}
			var over := 0
			var most := 0.0
			for at: Vector2i in tops:
				var p := Vector2(at) * STEP
				var key := _data.chunk_of(p.x, p.y)
				var local := p - Vector2(key) * _data.chunk_size
				var patch := Vector2i((local / (PATCH_CELLS * _data.grid)).floor())
				var name := [key, patch]
				if not meshes.has(name):
					meshes[name] = TerrainBuilder.arrays(_data.heights_for(key, stride, _data.chunk_heights(key)), _data.samples,
							_data.samples, patch.x * PATCH_CELLS, patch.y * PATCH_CELLS, PATCH_CELLS / stride + 1, stride, _data.grid)
				var ground := _ground(meshes[name], PATCH_CELLS / stride + 1, _data.grid * stride,
						local - Vector2(patch) * PATCH_CELLS * _data.grid)
				if ground > tops[at]:
					over += 1
					most = maxf(most, ground - tops[at])
			assert_eq(over, 0, "%s, the grid of %.0f m: the ground is over the asphalt at %d of %d points, at most %.2f m" % [
					place, _data.grid * stride, over, tops.size(), most])
