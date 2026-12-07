extends GutTest
## Report 0009, D-0009-30: the houses of the data (look=data) keep the budget
## of Low (PT-69: 600 draw calls and 300 000 triangles in a frame). On Low the
## merged houses show to a shorter distance, the boxes of the far town come
## nearer, and the small parts (the signs, the shutters) show only near. In a
## frame of the ride on Ba Cu the houses drew up to 116 000 triangles with the
## ranges of the other presets.


func test_low_has_shorter_ranges_for_the_houses_of_the_data() -> void:
	var low := DataLots.ranges_for("low")
	var high := DataLots.ranges_for("high")
	assert_eq(high, Vector3(DataLots.NEAR_RANGE, DataLots.MERGED_RANGE, DataLots.SMALL_RANGE), "the other presets keep the ranges")
	assert_lt(low.x, high.x, "on Low the boxes come nearer")
	assert_lt(low.y, high.y, "on Low the merged houses end nearer")
	assert_lt(low.z, high.z, "on Low the small parts end nearer")
	assert_gt(low.y, low.x, "the merged houses show past the start of the boxes")
	assert_eq(low.y - low.x, DataLots.MERGED_RANGE - DataLots.NEAR_RANGE, "the same overlap of the houses and the boxes")
