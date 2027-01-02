extends SceneTree
## Plan 0038, audit 1 (D-0038-04): writes the strips from the high edges of the sidewalks to the ground
## (data/geo/build/walk_slopes.json). Run it after a change of the roads or of the ground:
##   .tools/godot/godot --headless --path . --script tools/geo/walk_slopes.gd

const WalkEdges := preload("res://tools/geo/walk_edges.gd")
const PASSES := 3
const FILE := "res://data/geo/build/walk_slopes.json"


func _init() -> void:
	var start := Time.get_ticks_msec()
	var data := GeoData.open()
	data.walk_slopes = {}
	var walks := WalkEdges.new(data)
	var high := walks.high_edges()
	# On a steep hill, the side of a strip is a high edge too: it gets its strip in the next pass.
	var slopes := {}
	for i in PASSES:
		var more := walks.slopes()
		walks.add_slopes(more)
		for key: Vector2i in more:
			slopes.get_or_add(key, []).append_array(more[key])
	var rows := PackedStringArray()
	var keys := slopes.keys()
	keys.sort()
	var count := 0
	for key: Vector2i in keys:
		rows.append("\"%d_%d\":%s" % [key.x, key.y, JSON.stringify(slopes[key]).replace(".0,", ",").replace(".0]", "]")])
		count += slopes[key].size()
	FileAccess.open(FILE, FileAccess.WRITE).store_string(
			"{\"note\":\"Made by tools/geo/walk_slopes.gd (plan 0038, audit 1, D-0038-04). Do not change by hand. Chunk: the rows of the strips from a high edge of a sidewalk to the ground: x, y, z of the top, and x, y, z of the foot. An empty row ends a strip.\",\n\"chunks\":{\n%s\n}}\n" % ",\n".join(rows))
	# The count with the file, as the game draws it.
	data.walk_slopes = GeoData.read_walk_slopes("res://data/geo/build")
	var after := WalkEdges.new(data).high_edges()
	print("walk_slopes: %d high places on %.0f m before, %d rows in %d chunks, %d high places after, %d s" % [high.size(),
			high.reduce(func(sum: float, one: Array) -> float: return sum + one[2], 0.0), count, keys.size(), after.size(),
			(Time.get_ticks_msec() - start) / 1000])
	print("  by chunk: %s" % [after.reduce(func(sum: Dictionary, one: Array) -> Dictionary:
		var key := data.chunk_of(one[0].x, one[0].z)
		sum[key] = sum.get(key, 0) + 1
		return sum, {})])
	after.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	for one: Array in after.slice(0, 20):
		print("  %s %.2f m" % [one[0], one[1]])
	quit(1 if not after.is_empty() else 0)
