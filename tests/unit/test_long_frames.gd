extends GutTest
## Tests for the record of the long frames of a play test (plan 0037, step 3).


func test_a_long_frame_gives_one_line() -> void:
	var record := LongFrames.new()
	assert_eq(record.frame(), "", "the first frame has no time")
	assert_eq(record.frame(), "", "a short frame")
	var node := Node.new()
	add_child_autofree(node)
	OS.delay_msec(int(LongFrames.LONG_MS) + 50)
	var line := record.frame(func() -> String: return " at (1, 2)")
	assert_string_contains(line, "of the run at (1, 2)")
	assert_string_contains(line, "+1 nodes")
	assert_eq(record.lines.size(), 1)
	assert_eq(record.frame(), "", "the next frame is short")


func test_the_record_has_a_most_count_of_lines() -> void:
	var record := LongFrames.new()
	record.frame()
	for i in LongFrames.MOST_LINES + 3:
		# The frame began at the start of the engine, more than LONG_MS before this test.
		record.set("_start", 1)
		record.frame()
	assert_eq(record.lines.size(), LongFrames.MOST_LINES)
