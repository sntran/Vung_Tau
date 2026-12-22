extends GutTest
## Report 0009, D-0009-29, and report 0035, D-0035-08: the concrete of a hẻm, the
## earth of a path, and the tiles of a park stop at the asphalt of another road.
## They went to its middle line, and they looked like bands of ground on it. The
## test makes the meshes of the roads as the game does, and it measures the area
## of these surfaces that is over the asphalt.

const ROOT := "res://data/geo/build"
## Places (game x, z): Lê Lợi at Trưng Nhị and at the hẻm next to it (the
## junction with Ba Cu), Ba Cu at Lê Lai, Trương Công Định at Quang Trung, and
## Hoàng Hoa Thám.
const PLACES := [Vector2(23, -470), Vector2(18, -553), Vector2(353, -714), Vector2(97, 211), Vector2(600, 90)]
const CELL := 8.0
## The largest area of a surface over the asphalt at a place (m²): the slivers
## at the turns of an edge.
const MOST_AREA := 0.2

static var _data: GeoData


func before_all() -> void:
	_data = GeoData.open(ROOT)


## The triangles of the surfaces of a chunk (x, z of the game) of at least 1 cm².
static func _triangles(meshes: Dictionary, names: Array, origin: Vector3) -> Array:
	var result: Array = []
	for surface: String in names:
		if meshes[surface] == null:
			continue
		var vertices: PackedVector3Array = meshes[surface][Mesh.ARRAY_VERTEX]
		for i in range(0, vertices.size(), 3):
			var triangle := PackedVector2Array()
			for k in 3:
				triangle.append(Vector2(vertices[i + k].x + origin.x, vertices[i + k].z + origin.z))
			if absf((triangle[1] - triangle[0]).cross(triangle[2] - triangle[0])) > 0.0002:
				result.append(triangle)
	return result


static func _box(polygon: PackedVector2Array) -> Rect2:
	return Rect2(polygon[0], Vector2.ZERO).expand(polygon[1]).expand(polygon[2])


## {"area", "worst"}: the area (m²) of the surfaces that are over the asphalt in
## the chunks, and the largest place.
static func over_the_asphalt(data: GeoData, keys: Array) -> Dictionary:
	var cells := {}
	var others: Array = []
	for key: Vector2i in keys:
		var meshes := RoadBuilder.build(data, key, Vector3.ZERO)
		others.append_array(_triangles(meshes, ["concrete", "dirt", "paving"], Vector3.ZERO))
		for triangle: PackedVector2Array in _triangles(meshes, ["asphalt"], Vector3.ZERO):
			var box := _box(triangle)
			for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
				for cz in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
					cells.get_or_add(Vector2i(cx, cz), []).append(triangle)
	var result := {"area": 0.0, "places": 0, "worst": 0.0, "at": Vector2.INF}
	for triangle: PackedVector2Array in others:
		var box := _box(triangle)
		var seen := {}
		var area := 0.0
		for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for cz in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				for other: PackedVector2Array in cells.get(Vector2i(cx, cz), []):
					if seen.has(other) or not _box(other).intersects(box):
						continue
					seen[other] = true
					for piece: PackedVector2Array in Geometry2D.intersect_polygons(triangle, other):
						area += RoadBuilder._Strip.area(piece)
		result.area += area
		if area > MOST_AREA:
			result.places += 1
		if area > result.worst:
			result.worst = area
			result.at = box.get_center()
	return result


func test_a_lane_stops_at_the_asphalt_of_a_road() -> void:
	for place: Vector2 in PLACES:
		var keys: Array = []
		var middle := _data.chunk_of(place.x, place.y)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				keys.append(middle + Vector2i(dx, dz))
		var found := over_the_asphalt(_data, keys)
		gut.p("%s: %.1f m² of concrete, earth, or tiles over the asphalt, %d triangles with more than %.2f m², the largest %.2f m² at %s" % [
				place, found.area, found.places, MOST_AREA, found.worst, found.at])
		assert_eq(found.places, 0, "no concrete, no earth, and no tiles are over the asphalt near %s" % place)
