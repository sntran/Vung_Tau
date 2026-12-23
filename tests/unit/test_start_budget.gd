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
