extends GutTest
## Report 0035, D-0035-05: no building of the town stands on the asphalt of the
## streets of the traffic. The test reads the built data: the boxes of
## data/geo/build/town/, the roads of roads.json that routes.json uses (each
## way to its ends), and the lots of lots.json and houses.json. A box that the
## game leaves out for a lot (TownField.is_left_out()) is not in the count.

const ROOT := "res://data/geo/build"
## A box goes at most this far into the surface of a road (m): the half of the
## width of the road on each side of its middle line, as for the lots
## (tools/city/tests/test_lots.py).
const INTO_MOST_M := 0.3
const CHUNK_M := 256.0


func _read(path: String) -> Dictionary:
	return JSON.parse_string(GeoData.read_text(ROOT.path_join(path)))


static func _ring_of(flat: Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in range(0, flat.size() - 1, 2):
		ring.append(Vector2(flat[i], flat[i + 1]))
	return ring


static func _outline_of(points: Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for p: Array in points:
		ring.append(Vector2(p[0], p[1]))
	return ring


static func _kept(ring: PackedVector2Array) -> Array:
	var box := Rect2(ring[0], Vector2.ZERO)
	var middle := Vector2.ZERO
	for p in ring:
		box = box.expand(p)
		middle += p / ring.size()
	return [ring, box, middle]


## The distance from the segment to the outline (0 when they meet).
static func _distance(a: Vector2, b: Vector2, ring: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(a, ring) or Geometry2D.is_point_in_polygon(b, ring):
		return 0.0
	var best := INF
	for i in ring.size():
		var c := Geometry2D.get_closest_points_between_segments(a, b, ring[i], ring[(i + 1) % ring.size()])
		best = minf(best, c[0].distance_to(c[1]))
	return best


## The boxes that go more than INTO_MOST_M into a road of routes.json, with the
## lots of the files "lots": {name of the street: {id of the box: m}}.
func _boxes_on_streets(lot_rings: Array) -> Dictionary:
	var kept: Array = lot_rings.map(func(ring: PackedVector2Array) -> Array: return _kept(ring))
	var grid := TownField.keep_out_grid(kept)
	var ways := {}
	for e: Dictionary in _read("routes.json").edges:
		ways[int(e.road)] = true
	var tall := {}
	for chunk: Array in _read("town/tall.json").chunks:
		tall[Vector2i(int(chunk[0]), int(chunk[1]))] = chunk[2]
	var chunks := {}
	var over := {}
	for road: Dictionary in _read("roads.json").roads:
		if not ways.has(int(road.id)):
			continue
		var name := str(road.name) if str(road.name) != "" else str(road.type)
		var half := float(road.width) / 2.0
		var points: Array = road.points
		for i in points.size() - 1:
			var a := Vector2(points[i][0], points[i][2])
			var b := Vector2(points[i + 1][0], points[i + 1][2])
			var reach := Rect2(a, Vector2.ZERO).expand(b).grow(half)
			# A box is in the chunk of its middle, and it can go over the edge of it.
			for cx in range(floori(reach.position.x / CHUNK_M) - 1, floori(reach.end.x / CHUNK_M) + 2):
				for cz in range(floori(reach.position.y / CHUNK_M) - 1, floori(reach.end.y / CHUNK_M) + 2):
					var key := Vector2i(cx, cz)
					if not chunks.has(key):
						chunks[key] = _chunk(key, tall.get(key, []))
					for box: Array in chunks[key]:
						if not (box[1] as Rect2).intersects(reach, true):
							continue
						var into := half - _distance(a, b, box[2])
						if into <= INTO_MOST_M:
							continue
						if TownField.is_left_out(box[2], box[3], TownField.keep_out_near(grid, box[1])):
							continue
						if not over.has(name):
							over[name] = {}
						over[name][box[0]] = maxf(into, float(over[name].get(box[0], 0.0)))
	return over


## The boxes of a chunk: [id, its box, its outline, its middle] each.
func _chunk(key: Vector2i, records: Array) -> Array:
	var file := "town/%d_%d.json" % [key.x, key.y]
	if GeoData.has_file(ROOT.path_join(file)):
		records = records + (_read(file).buildings as Array)
	var out: Array = []
	for r: Array in records:
		var kept := _kept(_ring_of(r[6]))
		out.append([str(r[0]), kept[1], kept[0], kept[2]])
	return out


static func _count(over: Dictionary) -> int:
	var ids := {}
	for name: String in over:
		ids.merge(over[name])
	return ids.size()


static func _text(over: Dictionary) -> String:
	var names := over.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return (over[a] as Dictionary).size() > (over[b] as Dictionary).size())
	return ", ".join(names.map(func(n: String) -> String: return "%s %d (the most %.1f m)" % [
			n, (over[n] as Dictionary).size(), (over[n] as Dictionary).values().max()]))


func _houses() -> Array:
	return (_read("houses.json").houses as Array).map(func(h: Dictionary) -> PackedVector2Array: return _outline_of(h.outline))


func test_no_box_of_the_town_stands_on_a_street_of_the_traffic() -> void:
	var rings := _houses()
	for street: Dictionary in _read("lots.json").streets:
		for lot: Dictionary in street.lots:
			rings.append(_outline_of(lot.outline))
	assert_gt(rings.size(), 1000, "the lots of the data and the houses of World")
	var over := _boxes_on_streets(rings)
	assert_eq(_count(over), 0, "with the houses of the data, boxes of the town more than %.1f m into the asphalt of a street of routes.json: %s" % [
			INTO_MOST_M, _text(over)])


func test_no_box_stands_on_a_street_with_the_houses_of_today() -> void:
	var over := _boxes_on_streets(_houses())
	assert_eq(_count(over), 0, "with the houses of today, boxes of the town more than %.1f m into the asphalt of a street of routes.json: %s" % [
			INTO_MOST_M, _text(over)])
