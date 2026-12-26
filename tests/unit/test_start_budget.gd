extends GutTest
## Plan 0031, D12 and D19: the time of the work of the start in each frame:
## at least START_FRAME_MS, the time of the last frame (the start builds with
## all the time of each frame), at most START_FRAME_MAX_MS; with a limit of
## the frame rate, 80 % of the time of a frame at least. Only the start of the
## web build (GameState.web_start()) takes the time of the last frame; a
## computer keeps START_FRAME_MS (report 0031, round 4: in CI the first frames
## of a run with no shader cache took 28 s to 37 s more with the time of the
## last frame).


func test_a_fast_frame_gives_the_least_time() -> void:
	assert_almost_eq(VungTau.start_budget_ms(30.0, 0), VungTau.START_FRAME_MS, 0.001)


func test_a_slow_frame_gives_its_own_time() -> void:
	assert_almost_eq(VungTau.start_budget_ms(640.0, 0), 640.0, 0.001)


func test_the_time_has_a_limit() -> void:
	assert_almost_eq(VungTau.start_budget_ms(5000.0, 0), VungTau.START_FRAME_MAX_MS, 0.001)


## Plan 0037, step 3: with the shade and the trees, a draw of the web build takes longer. Before "can move" the
## work takes more time than the draw, so fewer draws come before it.
func test_the_start_of_the_web_works_longer_than_it_draws() -> void:
	assert_almost_eq(VungTau.start_budget_ms(400.0, 0, true, VungTau.START_DRAW_TIMES), 400.0 * VungTau.START_DRAW_TIMES, 0.001)
	assert_almost_eq(VungTau.start_budget_ms(5000.0, 0, true, VungTau.START_DRAW_TIMES), VungTau.START_FRAME_MAX_MS * VungTau.START_DRAW_TIMES, 0.001)
	assert_almost_eq(VungTau.start_budget_ms(20.0, 0, true, VungTau.START_DRAW_TIMES), VungTau.START_FRAME_MS, 0.001, "a fast phone: as before")
	assert_almost_eq(VungTau.start_budget_ms(640.0, 0, false, VungTau.START_DRAW_TIMES), VungTau.START_FRAME_MS, 0.001, "a computer: as before")


func test_a_limit_of_the_frame_rate_gives_most_of_a_frame() -> void:
	assert_almost_eq(VungTau.start_budget_ms(30.0, 3), 0.8 * 1000.0 / 3.0, 0.01)
	assert_almost_eq(VungTau.start_budget_ms(900.0, 3), 900.0, 0.01)


func test_a_computer_keeps_the_time_of_before() -> void:
	assert_almost_eq(VungTau.start_budget_ms(640.0, 0, false), VungTau.START_FRAME_MS, 0.001)
	assert_almost_eq(VungTau.start_budget_ms(5000.0, 0, false), VungTau.START_FRAME_MS, 0.001)
	assert_almost_eq(VungTau.start_budget_ms(900.0, 3, false), 0.8 * 1000.0 / 3.0, 0.01)


## Report 0035, audit 4: with look=data as the default, the start of the web
## build on Ba Cu waited for the houses of the data, which had 100 ms of each
## frame of 600 ms. They take the time of the start that the passes leave.
func test_the_houses_of_the_data_take_the_time_that_the_passes_leave() -> void:
	assert_almost_eq(VungTau.lots_budget_ms(520.0, true), 520.0, 0.001)
	assert_almost_eq(VungTau.lots_budget_ms(-3.0, true), VungTau.START_FRAME_MS, 0.001)
	assert_almost_eq(VungTau.lots_budget_ms(520.0, false), VungTau.START_FRAME_MS, 0.001)


## Plan 0031, D19: only the web build makes the far stairs in steps after "can
## move". A computer makes a whole stairs in a frame, as before (in CI the
## steps of 8 ms held is_settled() for hundreds of slow frames of lavapipe).
func test_the_far_stairs_build_in_steps_only_on_the_web() -> void:
	assert_almost_eq(VungTau.stairs_budget_ms(true), VungTau.STAIRS_FRAME_MS, 0.001)
	assert_eq(VungTau.stairs_budget_ms(false), INF)


## Plan 0031, D19 (report 0031, round 4, CI run 493): after "can move" a
## computer builds the rest of the world (the far tiles, the town, the far
## stairs) with the passes of the start until the world is settled, as before
## D19 (with one pass in each frame, 28 far tiles held PT-38 for 60 s in CI).
## The start of the web build makes them with a small part of each frame.
func test_a_computer_builds_the_rest_with_the_passes_of_the_start() -> void:
	assert_true(VungTau.rest_in_start_passes(false, false))
	assert_false(VungTau.rest_in_start_passes(false, true))
	assert_false(VungTau.rest_in_start_passes(true, false))


func test_the_rest_after_can_move_takes_the_time_of_the_draw_on_a_slow_computer() -> void:
	# Report 0036: PT-33 in CI. With 100 ms of work in each frame of 700 ms, the rest
	# of the start took 32 s after the first frame.
	assert_false(VungTau.takes_draw_time(false, true), "a computer before \"can move\": 100 ms, as before")
	assert_true(VungTau.takes_draw_time(false, false), "a computer after \"can move\"")
	assert_true(VungTau.takes_draw_time(true, true), "the web, as before")
	assert_almost_eq(VungTau.start_budget_ms(640.0, 0, VungTau.takes_draw_time(false, false)), 640.0, 0.001)
	assert_almost_eq(VungTau.start_budget_ms(16.0, 0, VungTau.takes_draw_time(false, false)), VungTau.START_FRAME_MS, 0.001,
			"with a fast draw nothing changes")


func test_the_showcase_waits_for_the_ground_after_can_move() -> void:
	# Report 0036: PT-33 in CI. A step of the showcase of Bãi Trước held a frame for
	# 3 s to 9 s while the ground was not ready, and then 11 more chunks of the town came.
	assert_true(VungTau.showcase_may_build(true, false), "before \"can move\", the showcase near the start is a part of it")
	assert_false(VungTau.showcase_may_build(false, false), "after it, the ground comes first")
	assert_true(VungTau.showcase_may_build(false, true), "and then the showcase")


func test_the_showcase_leaves_time_for_more_passes_in_a_frame() -> void:
	# Report 0036: the showcase took all the time that was left, so the ground got one far tile in a frame.
	assert_almost_eq(VungTau.showcase_pass_ms(95.0, false), VungTau.SHOWCASE_FRAME_MS, 0.001, "a computer")
	assert_almost_eq(VungTau.showcase_pass_ms(3.0, false), 3.0, 0.001, "a computer at the end of the frame")
	assert_almost_eq(VungTau.showcase_pass_ms(95.0, true), 95.0, 0.001, "the web, as before")
