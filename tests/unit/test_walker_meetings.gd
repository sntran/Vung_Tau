extends GutTest
## Plan 0032, Q8 (my answer of 2026-12-12): a meeting of PT-93 passes when no
## walker of the two stood more than 3 s or turned back, and no body came into
## the other. WalkerMeetings counts the meetings of PT-93 and of the unit tests
## of the walkers. The walkers here go along given lines at a given speed, with
## no simulation.

const SPEED := 1.2


## The place and the front of a walker that goes "dist" m along "points".
static func _along(points: PackedVector2Array, dist: float) -> Array:
	var left := maxf(dist, 0.0)
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		if left <= length or i == points.size() - 2:
			return [a + (b - a).normalized() * minf(left, length), (b - a).normalized()]
		left -= length
	return [points[0], Vector2.RIGHT]


static func _walker(id: int, at_front: Array, holds := 0) -> Dictionary:
	return {"id": id, "at": at_front[0], "front": at_front[1], "ends": 0, "holds": holds}


## The walkers in frames of "frame" s for "seconds" s: where.call(t) gives the
## list of the walkers at the time t.
static func _count(frame: float, seconds: float, where: Callable) -> WalkerMeetings:
	var count := WalkerMeetings.new()
	var t := 0.0
	while t < seconds:
		t += frame
		count.observe(frame, where.call(t))
	return count


func test_two_walkers_at_a_corner_where_the_two_ways_go_apart_pass() -> void:
	# Plan 0032, Q8: walker A comes from the east to the corner (0.6, 0) and
	# turns to the north; walker B comes from the west to the corner (-0.6, 0)
	# and turns to the south. They meet face to face 1.2 m apart, and each
	# goes on away from the other with no stop and no turn back. They do not
	# change places along the front of A: the count before Q8 said "not
	# passed".
	var way_a := PackedVector2Array([Vector2(10, 0), Vector2(0.6, 0), Vector2(0.6, -10)])
	var way_b := PackedVector2Array([Vector2(-10, 0), Vector2(-0.6, 0), Vector2(-0.6, 10)])
	for frame: float in [1.0 / 30.0, 1.0 / 3.0]:
		var count := _count(frame, 16.0, func(t: float) -> Array:
			return [_walker(0, _along(way_a, SPEED * t)), _walker(1, _along(way_b, SPEED * t))])
		assert_eq(count.met, 1, "frames of %.2f s: the two walkers meet at the corner" % frame)
		assert_eq(count.passed, 1, "frames of %.2f s: the meeting passes" % frame)
		assert_eq(count.not_passed, [], "frames of %.2f s: no meeting fails" % frame)


func test_a_long_frame_is_not_a_long_stand() -> void:
	# PT-93, 2026-12-27: on a slow computer a frame was 3.8 s of the game. A walker stepped aside and came back in it: its two places
	# are near each other, and the count said that it stood for 3.8 s.
	for stood: float in [0.4, 3.5]:
		var count := WalkerMeetings.new()
		var places := [[Vector2(-4, 0), Vector2(4, 0.4)], [Vector2(-0.8, 0), Vector2(0.8, 0.4)], [Vector2(-0.6, 0.2), Vector2(4, 0.4)], [Vector2(3, 0), Vector2(8, 0.4)]]
		for at: Array in places:
			var a := _walker(0, [at[0], Vector2.RIGHT])
			var b := _walker(1, [at[1], Vector2.LEFT])
			a.still = stood
			b.still = 0.0
			count.observe(3.8, [a, b])
		assert_eq(count.met, 1)
		assert_eq(count.passed, 1 if stood < 3.0 else 0, "it stood %.1f s" % stood)


func test_two_walkers_that_change_places_on_one_line_pass() -> void:
	var way_a := PackedVector2Array([Vector2(10, 0.4), Vector2(-10, 0.4)])
	var way_b := PackedVector2Array([Vector2(-10, -0.4), Vector2(10, -0.4)])
	var count := _count(1.0 / 3.0, 16.0, func(t: float) -> Array:
		return [_walker(0, _along(way_a, SPEED * t)), _walker(1, _along(way_b, SPEED * t))])
	assert_eq([count.met, count.passed], [1, 1], "one meeting, and it passes")


func test_a_meeting_in_which_a_walker_stands_more_than_3_s_does_not_pass() -> void:
	# The two walkers stop face to face 1.8 m apart (at 7.7 s), stand, and
	# then change places.
	var way_a := PackedVector2Array([Vector2(10, 0.4), Vector2(-10, 0.4)])
	var way_b := PackedVector2Array([Vector2(-10, -0.4), Vector2(10, -0.4)])
	for stand: float in [2.5, 4.0]:
		var walked := func(t: float) -> float:
			return SPEED * (t if t < 7.7 else (7.7 if t < 7.7 + stand else t - stand))
		var count := _count(1.0 / 3.0, 22.0, func(t: float) -> Array:
			return [_walker(0, _along(way_a, walked.call(t))), _walker(1, _along(way_b, walked.call(t)))])
		assert_eq(count.met, 1, "the two stand %.1f s: they meet" % stand)
		if stand > 3.0:
			assert_eq(count.passed, 0, "the two stand %.1f s, more than 3 s: the meeting does not pass" % stand)
			assert_eq(count.not_passed.size(), 1, "the two stand %.1f s: %s" % [stand, count.not_passed])
		else:
			assert_eq(count.passed, 1, "the two stand %.1f s, not more than 3 s: the meeting passes (%s)" % [
					stand, count.not_passed])


## Walker B goes 9.6 m along its way (0.4 m before the middle, 8 s), then
## turns and goes back at two times the speed. "ends": the turn is at the end
## of its way; else it is a turn back.
static func _b_turns(t: float, way_b: PackedVector2Array, ends: int) -> Dictionary:
	if t < 8.0:
		return _walker(1, _along(way_b, SPEED * t))
	var b := _walker(1, [_along(way_b, 9.6 - 2.0 * SPEED * (t - 8.0))[0], Vector2.LEFT], 1 - ends)
	b.ends = ends
	return b


func test_a_meeting_in_which_a_walker_turns_back_does_not_pass() -> void:
	var way_a := PackedVector2Array([Vector2(10, 0.4), Vector2(-10, 0.4)])
	var way_b := PackedVector2Array([Vector2(-10, -0.4), Vector2(10, -0.4)])
	var count := _count(1.0 / 3.0, 16.0, func(t: float) -> Array:
		return [_walker(0, _along(way_a, SPEED * t)), _b_turns(t, way_b, 0)])
	assert_eq(count.met, 1, "the two meet")
	assert_eq(count.passed, 0, "B turned back: the meeting does not pass")


func test_a_meeting_in_which_a_body_comes_into_the_other_does_not_pass() -> void:
	# The two lines 0.4 m apart: the two bodies (0.28 m each) go into each
	# other. 0.6 m apart: they do not.
	for apart: float in [0.4, 0.6]:
		var way_a := PackedVector2Array([Vector2(10, apart / 2.0), Vector2(-10, apart / 2.0)])
		var way_b := PackedVector2Array([Vector2(-10, -apart / 2.0), Vector2(10, -apart / 2.0)])
		var count := _count(1.0 / 30.0, 16.0, func(t: float) -> Array:
			return [_walker(0, _along(way_a, SPEED * t)), _walker(1, _along(way_b, SPEED * t))])
		assert_eq(count.met, 1, "the lines %.1f m apart: the two meet" % apart)
		assert_eq(count.passed, 1 if apart > 2.0 * ShowcasePeople.BODY_RADIUS else 0,
				"the lines %.1f m apart: %s" % [apart, count.not_passed])


func test_a_turn_at_the_end_of_a_way_in_a_meeting_does_not_count() -> void:
	var way_a := PackedVector2Array([Vector2(10, 0.4), Vector2(-10, 0.4)])
	var way_b := PackedVector2Array([Vector2(-10, -0.4), Vector2(10, -0.4)])
	var count := _count(1.0 / 3.0, 16.0, func(t: float) -> Array:
		return [_walker(0, _along(way_a, SPEED * t)), _b_turns(t, way_b, 1)])
	assert_eq(count.met, 0, "no meeting counts")
