extends Node
## The state of the game: clock, day, notebook, flags, and the player position.
##
## The state is saved to user://save.json after each change. With the
## command line argument --save-path=PATH, the game uses PATH instead.

signal time_changed(minutes: int, day: int)
signal card_learned(card_id: String)
signal slept
signal sound_changed(on: bool)
## A new message from the host family (plan 0003, R24).
signal message_received(message: Dictionary)

const DEFAULT_SAVE_PATH := "user://save.json"
## The homestay door. The player stands here after "Sleep until morning".
const HOME_DOOR := Vector3(0.0, 0.0, -0.6)

var day := 1
var minutes := GameClock.START_MINUTES
var cards: Array[String] = []
var flags: Dictionary = {}
var sound := true
var player_pos := HOME_DOOR
## The view direction of the player in degrees. The yaw turns around the vertical axis.
var yaw := GameClock.HOME_YAW
var pitch := 0.0
var settings: Dictionary = SaveFormat.DEFAULT_SETTINGS.duplicate()
## The speakers that the player has met (talked with). The Listen app shows
## their names (plan 0003, R19).
var met: Array[String] = []
## The phrases that the player saved from the Listen app to the Sổ tay (R22).
var phrases: Array[Dictionary] = []
## The messages that came, in order: {id, text, day, minutes}.
var messages: Array[Dictionary] = []
## The number of messages that the player has not read.
var unread := 0
## The seconds of the clock in the current minute (plan 0018, R1: the clock
## moves by the time of the frames, D6).
var seconds := 0.0
## False until the world of the start is ready: the clock does not move while
## the game waits for a load at its start (plan 0018, R1). Main sets it.
var clock_running := false
## A play test can hold the clock at its time (PlaytestDriver.hold_clock()).
var clock_held := false
## All meters walked in this run of the game. Play tests read this value. The
## walk does not move the clock (plan 0018, D6).
var walked_total_m := 0.0
var save_path := DEFAULT_SAVE_PATH

var _save_queued := false


func _init() -> void:
	var path := arg_value("save-path")
	if path != "":
		save_path = path
	load_game()


func _ready() -> void:
	# The first start selects the quality preset (plan 0004, D3).
	if settings.quality == "":
		set_settings({"quality": Quality.default_preset()})


## Plan 0009, R16: on the web the URL of the page gives the arguments
## (args_of_query()).
static var _web_args := PackedStringArray()
static var _web_read := false


static func web_args() -> PackedStringArray:
	if _web_read:
		return _web_args
	_web_read = true
	if not OS.has_feature("web"):
		return _web_args
	_web_args = args_of_query(str(JavaScriptBridge.eval("window.location.search", true)))
	return _web_args


## The arguments of the query of a URL: world=hem (the test street; the Vũng
## Tàu world is the default there), start=ID (data/geo/starts.json), debug,
## ride (plan 0018, R8: the game starts on the scooter of the start), packtest
## (plan 0031, D5: the test of a second pack, scripts/web/pack_test.gd),
## look=data (the houses of the test streets from the data,
## scenes/world/data_lots.gd), and (plan 0032, R7) time=HH:MM (the clock at
## the start) and traffic=off|some|town (the level of the traffic), (plan 0037, R4)
## shade=auto|on|off (the shade of the sun), and times
## (plan 0031, D11: the build of main shows the line of the times only with it;
## report 0034, section 6.3). A key that the game does not know, or a key of a
## value with no value, gives no argument.
static func args_of_query(query: String) -> PackedStringArray:
	var result := PackedStringArray()
	var world := "vung_tau"
	for pair: String in query.trim_prefix("?").split("&", false):
		var parts := pair.split("=", true, 1)
		var key := parts[0].uri_decode()
		var value := parts[1].uri_decode() if parts.size() > 1 else ""
		match key:
			"world":
				world = "hem" if value == "hem" else "vung_tau"
			"start":
				result.append("--start=%s" % value)
			"debug", "ride", "packtest", "times":
				result.append("--%s" % key)
			"look", "traffic", "shade":
				if value != "":
					result.append("--%s=%s" % [key, value])
			"time":
				if value != "":
					result.append("--start-time=%s" % value)
	result.append("--world=%s" % world)
	return result


## Plan 0032, R7: the minutes of "--start-time=HH:MM" in the arguments, or -1
## (no start time, or not a time). A play test takes it in Playtest; the web
## takes it in Main.
static func start_minutes(args: PackedStringArray) -> int:
	for arg in args:
		if arg.begins_with("--start-time="):
			return GameClock.parse_time(arg.trim_prefix("--start-time="))
	return -1


## All the arguments: the command line, and on the web the URL of the page.
static func all_args() -> PackedStringArray:
	return OS.get_cmdline_user_args() + OS.get_cmdline_args() + web_args()


## Plan 0031, R20: the start of the web build (D17: no test street, and only
## the town near the start before the first frame). A play test on a computer
## takes it with --web-start (PT-37 run 5).
static func web_start() -> bool:
	return OS.has_feature("web") or has_arg("web-start")


## True when the arguments have "--name" (or "--name=value").
static func has_arg(arg_name: String) -> bool:
	for arg in all_args():
		if arg == "--" + arg_name or arg.begins_with("--%s=" % arg_name):
			return true
	return false


## Returns the value of a command line argument "--name=value", or "" when it is not there.
static func arg_value(arg_name: String) -> String:
	var prefix := "--%s=" % arg_name
	for arg in all_args():
		if arg.begins_with(prefix):
			return arg.substr(prefix.length())
	return ""


func new_game() -> void:
	day = 1
	minutes = GameClock.START_MINUTES
	cards = []
	flags = {}
	sound = true
	player_pos = HOME_DOOR
	yaw = GameClock.HOME_YAW
	pitch = 0.0
	settings = SaveFormat.DEFAULT_SETTINGS.duplicate()
	seconds = 0.0
	# Cô Nga introduces herself in her first message, so the player knows her from the start.
	met = ["nga"]
	phrases = []
	messages = []
	unread = 0


## Loads the save file. When there is no correct save, starts a new game.
## Returns true when a save was loaded.
func load_game() -> bool:
	new_game()
	if not FileAccess.file_exists(save_path):
		return false
	var data := SaveFormat.from_json(FileAccess.get_file_as_string(save_path))
	if data.is_empty():
		print("The save file %s has a different version or is not correct. A new game starts." % save_path)
		return false
	day = data.day
	minutes = data.minutes
	seconds = data.seconds
	flags = data.flags
	sound = data.sound
	player_pos = data.player
	yaw = data.yaw
	pitch = data.pitch
	settings = data.settings
	met = data.met
	phrases = data.phrases
	messages = data.messages
	unread = data.unread
	cards = []
	for card_id: String in data.cards:
		if Content.has_card(card_id):
			cards.append(card_id)
	return true


func to_dict() -> Dictionary:
	return {
		"day": day, "minutes": minutes, "seconds": seconds, "cards": cards,
		"flags": flags, "sound": sound, "player": player_pos, "yaw": yaw, "pitch": pitch,
		"settings": settings, "met": met, "phrases": phrases, "messages": messages, "unread": unread,
	}


## Writes the save file now.
func save_game() -> void:
	_save_queued = false
	var dir := save_path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("Cannot write the save file %s (error %d)." % [save_path, FileAccess.get_open_error()])
		return
	file.store_string(SaveFormat.to_json(to_dict()))
	file.close()


## Saves at the end of the frame. Many changes in one frame make one save.
func queue_save() -> void:
	if _save_queued:
		return
	_save_queued = true
	save_game.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()


func set_minutes(value: int) -> void:
	value = clampi(value, 0, GameClock.LAST_MINUTE)
	if value == minutes:
		return
	minutes = value
	time_changed.emit(minutes, day)
	queue_save()


## Moves the clock forward. The clock stops at 23:59.
func add_minutes(amount: int) -> void:
	if amount > 0:
		set_minutes(minutes + amount)


## Moves the clock forward to the time, when the time is later than now.
func wait_until(target: int) -> void:
	if target > minutes:
		seconds = 0.0
		set_minutes(target)


## Counts walked meters for the play tests. A walk does not move the clock
## (plan 0018, D6: the clock runs at the speed of real time).
func add_walk(meters: float) -> void:
	if meters > 0.0:
		walked_total_m += meters


## Plan 0018, R1 (D6): one second of the frames is one second of the clock. The
## time of the frames is the game time: it stops when the game does not run (a
## hidden browser tab, an app in the background), and Engine.time_scale speeds
## it up (PlaytestDriver.set_time_scale()). The clock stops at 23:59.
func _process(delta: float) -> void:
	if clock_running and not clock_held:
		advance(delta)


## Moves the clock by the seconds.
func advance(delta: float) -> void:
	if delta <= 0.0 or minutes >= GameClock.LAST_MINUTE:
		return
	seconds += delta
	# A sum of frame times stops a little under a whole minute (59.99999 s).
	if seconds >= 60.0 - 0.0001:
		var whole := int(floor((seconds + 0.0001) / 60.0))
		seconds = maxf(seconds - whole * 60.0, 0.0)
		add_minutes(whole)


## The next day starts at 05:45. The player stands at the homestay door.
func sleep_until_morning() -> void:
	day += 1
	minutes = GameClock.WAKE_MINUTES
	seconds = 0.0
	player_pos = HOME_DOOR
	yaw = GameClock.HOME_YAW
	pitch = 0.0
	time_changed.emit(minutes, day)
	slept.emit()
	queue_save()


func is_late() -> bool:
	return minutes >= GameClock.LATE_MINUTES


## Adds the card to the notebook. Returns true when the card is new.
func learn(card_id: String) -> bool:
	if cards.has(card_id) or not Content.has_card(card_id):
		return false
	cards.append(card_id)
	card_learned.emit(card_id)
	queue_save()
	return true


func knows(card_id: String) -> bool:
	return cards.has(card_id)


func set_flag(flag: String, value: Variant = true) -> void:
	if flags.get(flag) == value:
		return
	flags[flag] = value
	queue_save()


func flag(flag_name: String) -> Variant:
	return flags.get(flag_name, false)


func set_sound(on: bool) -> void:
	sound = on
	sound_changed.emit(on)
	queue_save()


## Records the player position and the view. The world calls this when the player stops.
func set_player_pos(pos: Vector3, view_yaw: float, view_pitch: float) -> void:
	player_pos = pos
	yaw = view_yaw
	pitch = view_pitch
	queue_save()


## Changes the settings and saves them.
func set_settings(value: Dictionary) -> void:
	for key: String in value:
		if settings.has(key):
			settings[key] = value[key]
	queue_save()


## Records that the player met the speaker. Returns true when it is new.
func meet(speaker_id: String) -> bool:
	if met.has(speaker_id):
		return false
	met.append(speaker_id)
	queue_save()
	return true


func has_met(speaker_id: String) -> bool:
	return met.has(speaker_id)


## Saves a phrase to the Sổ tay. Returns false when it is there already.
func save_phrase(vi: String, en: String) -> bool:
	for phrase in phrases:
		if phrase.vi == vi:
			return false
	phrases.append({"vi": vi, "en": en})
	queue_save()
	return true


## Returns true when the message came today (or on any day, for a message that does not repeat).
func has_message(message_id: String, repeat := false) -> bool:
	for message in messages:
		if message.id == message_id and (not repeat or message.day == day):
			return true
	return false


## Adds a message. The Messages app shows it.
func add_message(message_id: String, text: String) -> void:
	var message := {"id": message_id, "text": text, "day": day, "minutes": minutes}
	messages.append(message)
	unread += 1
	message_received.emit(message)
	queue_save()


func read_messages() -> void:
	if unread != 0:
		unread = 0
		queue_save()
