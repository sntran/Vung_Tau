extends GutTest
## Tests for the save format and save and load (R13).

const GameStateScript := preload("res://autoload/game_state.gd")
const PATH := "user://test/save_format.json"


func after_each() -> void:
	DirAccess.remove_absolute(PATH)


func _state() -> Dictionary:
	return {
		"day": 3, "minutes": 725, "seconds": 42.5, "cards": ["anSang", "coc"],
		"flags": {"intro_done": true}, "sound": false, "player": Vector3(13.25, 0, -0.6),
		"yaw": 35.5, "pitch": -12.0,
		"settings": {"look_sensitivity": 1.5, "invert_y": true, "gyro": false, "fov": 80.0, "tap_walk": false,
				"subtitles": "both", "subtitle_size": 1.25, "subtitle_box": 0.5,
				"quality": "high", "mouse_sensitivity": 1.5, "fullscreen": true, "traffic": "some", "sun_shade": "off"},
		"met": ["batu"], "phrases": [{"vi": "Dạ, chưa ạ.", "en": "Not yet."}],
		"messages": [{"id": "welcome", "text": "Chào con!", "day": 1, "minutes": 360}], "unread": 1,
	}


func test_round_trip() -> void:
	var data := SaveFormat.from_json(SaveFormat.to_json(_state()))
	assert_eq(data.day, 3)
	assert_eq(data.minutes, 725)
	assert_almost_eq(data.seconds, 42.5, 0.001, "the seconds of the clock are saved (plan 0018, R1)")
	assert_eq(data.cards, ["anSang", "coc"] as Array[String])
	assert_eq(data.flags, {"intro_done": true})
	assert_eq(data.sound, false)
	assert_almost_eq(data.player.x, 13.25, 0.001)
	assert_almost_eq(data.player.z, -0.6, 0.001)
	assert_almost_eq(data.yaw, 35.5, 0.001)
	assert_almost_eq(data.pitch, -12.0, 0.001)
	assert_eq(data.settings, _state().settings)
	assert_eq(data.met, ["batu"] as Array[String])
	assert_eq(data.phrases.size(), 1)
	assert_eq(data.phrases[0].vi, "Dạ, chưa ạ.")
	assert_eq(data.messages[0].id, "welcome")
	assert_eq(data.unread, 1)


func test_save_of_plan_0002_loads_with_the_new_defaults() -> void:
	var json: Dictionary = JSON.parse_string(SaveFormat.to_json(_state()))
	for key: String in ["met", "phrases", "messages", "unread"]:
		json.erase(key)
	for key: String in ["subtitles", "subtitle_size", "subtitle_box"]:
		json.settings.erase(key)
	var data := SaveFormat.from_json(JSON.stringify(json))
	assert_eq(data.settings.subtitles, "vi")
	assert_eq(data.met, [] as Array[String])
	assert_eq(data.unread, 0)
	json.settings.subtitles = "klingon"
	assert_eq(SaveFormat.from_json(JSON.stringify(json)).settings.subtitles, "vi", "a bad subtitle language takes the default")


func test_save_of_plan_0003_loads_with_the_defaults_of_plan_0004() -> void:
	var json: Dictionary = JSON.parse_string(SaveFormat.to_json(_state()))
	for key: String in ["quality", "mouse_sensitivity", "fullscreen", "sun_shade"]:
		json.settings.erase(key)
	var data := SaveFormat.from_json(JSON.stringify(json))
	assert_eq(data.settings.quality, "", "no preset: the first start selects one")
	assert_almost_eq(data.settings.mouse_sensitivity, 1.0, 0.001)
	assert_false(data.settings.fullscreen)
	json.settings.quality = "extreme"
	json.settings.mouse_sensitivity = 9.0
	data = SaveFormat.from_json(JSON.stringify(json))
	assert_eq(data.settings.quality, "", "an unknown preset takes the default")
	assert_almost_eq(data.settings.mouse_sensitivity, SaveFormat.MOUSE_SENSITIVITY_RANGE.y, 0.001)


## Plan 0032, R11: the switch of the traffic. An empty value is the first
## start: the game takes "some" on the web and "town" on a computer.
func test_the_switch_of_the_traffic_is_saved() -> void:
	var json: Dictionary = JSON.parse_string(SaveFormat.to_json(_state()))
	assert_eq(SaveFormat.from_json(JSON.stringify(json)).settings.traffic, "some")
	json.settings.erase("traffic")
	assert_eq(SaveFormat.from_json(JSON.stringify(json)).settings.traffic, "", "a save of before has no value")
	json.settings.traffic = "jam"
	assert_eq(SaveFormat.from_json(JSON.stringify(json)).settings.traffic, "", "a bad value takes the default")
	assert_eq(Traffic.level_for("", true), "some", "the web starts on some")
	assert_eq(Traffic.level_for("", false), "town")
	assert_eq(Traffic.level_for("off", true), "off")
	assert_eq(Traffic.level_for("jam", false), "town")


func test_version_1_save_is_not_loaded() -> void:
	# Plan 0002 changed the save to version 2. A save of version 1 starts a new game.
	var json: Dictionary = JSON.parse_string(SaveFormat.to_json(_state()))
	json.version = 1
	assert_eq(SaveFormat.from_json(JSON.stringify(json)), {})


func test_bad_settings_take_the_defaults() -> void:
	var json: Dictionary = JSON.parse_string(SaveFormat.to_json(_state()))
	json.settings = {"look_sensitivity": "fast", "gyro": 1, "fov": 70}
	var data := SaveFormat.from_json(JSON.stringify(json))
	assert_eq(data.settings.look_sensitivity, SaveFormat.DEFAULT_SETTINGS.look_sensitivity)
	assert_eq(data.settings.gyro, SaveFormat.DEFAULT_SETTINGS.gyro)
	assert_almost_eq(data.settings.fov, 70.0, 0.001)
	json.erase("settings")
	assert_eq(SaveFormat.from_json(JSON.stringify(json)).settings, SaveFormat.DEFAULT_SETTINGS)


func test_pitch_is_limited() -> void:
	var state := _state()
	state.pitch = 120.0
	assert_almost_eq(SaveFormat.from_json(SaveFormat.to_json(state)).pitch, 80.0, 0.001)


func test_save_has_version() -> void:
	var json: Dictionary = JSON.parse_string(SaveFormat.to_json(_state()))
	assert_eq(int(json.version), SaveFormat.VERSION)


func test_other_version_is_not_loaded() -> void:
	var json: Dictionary = JSON.parse_string(SaveFormat.to_json(_state()))
	json.version = SaveFormat.VERSION + 1
	assert_eq(SaveFormat.from_json(JSON.stringify(json)), {})
	json.erase("version")
	assert_eq(SaveFormat.from_json(JSON.stringify(json)), {})


func test_bad_text_is_not_loaded() -> void:
	assert_eq(SaveFormat.from_json(""), {})
	assert_eq(SaveFormat.from_json("not json"), {})
	assert_eq(SaveFormat.from_json("[1, 2]"), {})
	assert_eq(SaveFormat.from_json("{\"version\": 1}"), {})
	assert_eq(SaveFormat.from_json("{\"version\": 1, \"day\": 1, \"minutes\": 5000, \"cards\": [], \"player\": {\"x\": 0, \"z\": 0}}"), {})


func test_duplicate_cards_are_removed() -> void:
	var state := _state()
	state.cards = ["coc", "coc", "anSang"]
	assert_eq(SaveFormat.from_json(SaveFormat.to_json(state)).cards, ["coc", "anSang"] as Array[String])


func test_game_state_save_and_load() -> void:
	var a: Node = autofree(GameStateScript.new())
	a.save_path = PATH
	a.new_game()
	a.learn("anSang")
	a.add_minutes(30)
	a.player_pos = Vector3(9, 0, 0)
	a.save_game()
	var b: Node = autofree(GameStateScript.new())
	b.save_path = PATH
	assert_true(b.load_game())
	assert_eq(b.minutes, 390)
	assert_eq(b.cards, ["anSang"] as Array[String])
	assert_almost_eq(b.player_pos.x, 9.0, 0.001)


func test_game_state_other_version_starts_new_game() -> void:
	DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("{\"version\": 999, \"day\": 7}")
	file.close()
	var state: Node = autofree(GameStateScript.new())
	state.save_path = PATH
	assert_false(state.load_game())
	assert_eq(state.day, 1)
	assert_eq(state.minutes, 360)


func test_game_state_broken_file_starts_new_game() -> void:
	DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("{ broken")
	file.close()
	var state: Node = autofree(GameStateScript.new())
	state.save_path = PATH
	assert_false(state.load_game())
	assert_eq(state.day, 1)


## Plan 0037, R4: the shade of the sun is automatic, on, or off.
func test_the_shade_of_the_sun_is_saved() -> void:
	var json: Dictionary = JSON.parse_string(SaveFormat.to_json(_state()))
	json.settings.sun_shade = "off"
	assert_eq(SaveFormat.from_json(JSON.stringify(json)).settings.sun_shade, "off")
	json.settings.erase("sun_shade")
	assert_eq(SaveFormat.from_json(JSON.stringify(json)).settings.sun_shade, "auto", "a save of before has no value")
	json.settings.sun_shade = "maybe"
	assert_eq(SaveFormat.from_json(JSON.stringify(json)).settings.sun_shade, "auto", "a bad value takes the default")
