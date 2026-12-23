extends GutTest
## Tests for the captions of the traffic (plan 0032, R9). PT-91 run 2 in CI
## run 51218754127: the horn took the place of the caption of the engines in
## the same frame, and that caption did not show for the 8 s after it.

const SAVE_PATH := "user://test/traffic_captions_save.json"
## A frame of CI (s).
const FRAME_S := 0.15

var main: Node
var engines: String
var horn: String


func before_each() -> void:
	GameState.save_path = SAVE_PATH
	GameState.new_game()
	main = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	await wait_frames(3)
	# The test makes the time of the captions.
	main.set_process(false)
	main.subtitles.set_process(false)
	main.subtitles.clear()
	main._traffic_caption_left = 0.0
	engines = Content.sound("traffic").caption
	horn = Content.sound("horn").caption


func after_each() -> void:
	main.stop_sounds()


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)
	GameState.save_path = GameState.DEFAULT_SAVE_PATH


## The caption at the end of each frame of "seconds", with the engines near me
## and a horn at the times "horns" (s). As in the game, the horn comes after
## the engines in a frame.
func _captions(seconds: float, horns: Array) -> PackedStringArray:
	var shown := PackedStringArray()
	var left := horns.duplicate()
	for i in int(seconds / FRAME_S):
		main._traffic_caption_left -= FRAME_S
		main._show_engines_caption()
		if not left.is_empty() and i * FRAME_S >= float(left[0]):
			main._show_horn_caption()
			left.pop_front()
		var current: Dictionary = main.subtitles.current
		shown.append(" ".join(current.lines) if not current.is_empty() else "")
		main.subtitles._process(FRAME_S)
	return shown


func test_the_caption_of_the_engines_shows_after_a_horn_in_the_same_frame() -> void:
	var shown := _captions(4.0, [0.0])
	assert_eq(shown[0], horn, "the horn is first")
	assert_true(engines in shown, "the caption of the engines shows after the horn: %s" % shown)


func test_the_caption_of_the_horn_stays_for_its_time() -> void:
	main._show_horn_caption()
	var shown := _captions(1.5, [])
	assert_eq(shown.count(horn), shown.size(), "the engines do not take the place of the horn: %s" % shown)


func test_the_captions_of_the_engines_do_not_come_after_each_horn() -> void:
	# At most one horn in 3 s sounds near me (Traffic.HORN_GAP).
	var shown := _captions(9.0, [0.0, 3.0, 6.0])
	var starts := 0
	for i in range(1, shown.size()):
		starts += 1 if shown[i] == engines and shown[i - 1] != engines else 0
	assert_lte(starts, 2, "the caption of the engines comes at most two times in 9 s: %s" % shown)
