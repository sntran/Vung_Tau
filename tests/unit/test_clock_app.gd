extends GutTest
## Tests for the waits of the Clock app (plan 0003, R27) with the clock of
## plan 0018, R1, which moves by the seconds of the frames.

const SAVE_PATH := "user://test/clock_app_save.json"

var main: Node


func before_each() -> void:
	GameState.save_path = SAVE_PATH
	GameState.new_game()
	main = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	await wait_frames(3)
	# The frames of the test do not move the clock; the test moves it.
	GameState.clock_held = true


func after_each() -> void:
	GameState.clock_held = false
	main.stop_sounds()


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)
	GameState.save_path = GameState.DEFAULT_SAVE_PATH
	GameState.load_game()


## The choice of the Clock app with the id, as the data gives it.
func _choice(id: String) -> Dictionary:
	for choice: Dictionary in Content.ui.clock_choices:
		if choice.id == id:
			return choice
	return {}


## PT-04 run 2 (CI run 48892574171): I tapped "Wait until 20:30" at 18:30 and
## 59 s, and 1 s later the clock showed 20:31. A wait starts its last minute
## at 0 s.
func test_a_wait_until_a_time_starts_that_minute_at_0_s() -> void:
	GameState.set_minutes(1110)
	GameState.advance(59.5)
	assert_eq(GameState.minutes, 1110)
	main._on_phone_request("rest", {"choice": _choice("wait_2030")})
	assert_eq(GameState.minutes, 1230, "the wait moves the clock to 20:30")
	assert_eq(GameState.seconds, 0.0, "the wait starts 20:30 at 0 s")
	GameState.advance(1.0)
	assert_eq(GameState.minutes, 1230, "1 s after the wait the clock shows 20:30")


func test_a_wait_of_one_hour_starts_the_last_minute_at_0_s() -> void:
	GameState.set_minutes(420)
	GameState.advance(59.5)
	main._on_phone_request("rest", {"choice": _choice("wait_hour")})
	assert_eq(GameState.minutes, 480, "one hour after 07:00")
	assert_eq(GameState.seconds, 0.0, "the wait starts 08:00 at 0 s")
	GameState.advance(1.0)
	assert_eq(GameState.minutes, 480, "1 s after the wait the clock shows 08:00")
