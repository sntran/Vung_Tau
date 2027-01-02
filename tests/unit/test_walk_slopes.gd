extends GutTest
## Plan 0038, audit 1 (D-0038-04): no edge of a sidewalk in the town is more than 0.25 m (my step) over the ground beside it.
## The test measures the sidewalks that the game builds (RoadBuilder), with the strips of data/geo/build/walk_slopes.json.
## When it fails after a change of the roads or of the ground: run tools/geo/walk_slopes.gd again.

const WalkEdges := preload("res://tools/geo/walk_edges.gd")
## The places that I know (report 0037, "To correct later"): Nguyễn An Ninh, the corner of Nguyễn Bỉnh Khiêm and Hoàng Hoa
## Thám, and the mouth of a hẻm of Ba Cu.
const KNOWN: Array[Vector2] = [Vector2(1676.8, -2452.1), Vector2(807.7, 389.9), Vector2(147.0, -576.0)]
const NEAR_M := 16.0


func test_my_step_is_the_limit() -> void:
	assert_eq(WalkEdges.MOST_M, Player.STEP_HEIGHT, "the limit is my step")


func test_no_edge_of_a_sidewalk_is_too_high() -> void:
	var data := GeoData.open()
	var slopes := data.walk_slopes
	data.walk_slopes = {}
	var before := WalkEdges.new(data).high_edges()
	data.walk_slopes = slopes
	var after := WalkEdges.new(data).high_edges()
	gut.p("edges of more than %.2f m: %d places with no slope, %d with the slopes" % [WalkEdges.MOST_M, before.size(), after.size()])
	assert_gt(before.size(), 5000, "the test finds the high edges with no slope")
	for known in KNOWN:
		assert_true(before.any(func(one: Array) -> bool: return Vector2(one[0].x, one[0].z).distance_to(known) < NEAR_M),
				"a high edge near %s with no slope" % known)
	assert_eq(after.size(), 0, "the places that are too high: %s" % [after.slice(0, 10)])
