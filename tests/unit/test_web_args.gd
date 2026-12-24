extends GutTest
## Plan 0009, R16, and plan 0032, R7: on the web the URL of the page gives the
## arguments of the game (GameState.args_of_query()).


func test_the_old_parameters_give_their_arguments() -> void:
	assert_eq(GameState.args_of_query(""), PackedStringArray(["--world=vung_tau"]))
	assert_eq(GameState.args_of_query("?start=bai_truoc&ride"),
			PackedStringArray(["--start=bai_truoc", "--ride", "--world=vung_tau"]))
	assert_eq(GameState.args_of_query("?world=hem&debug&packtest"),
			PackedStringArray(["--debug", "--packtest", "--world=hem"]))
	assert_eq(GameState.args_of_query("?world=other"), PackedStringArray(["--world=vung_tau"]),
			"a world that is not there gives the Vũng Tàu world")


func test_look_time_and_traffic_give_their_arguments() -> void:
	# Plan 0032, R7: PT-85 opens the page at 17:00, with the look from the
	# data, and with the traffic on a level (or off).
	assert_eq(GameState.args_of_query("?start=ba_cu&ride&look=data&time=17:00&traffic=off"),
			PackedStringArray(["--start=ba_cu", "--ride", "--look=data", "--start-time=17:00", "--traffic=off",
					"--world=vung_tau"]))
	assert_eq(GameState.args_of_query("?time=17%3A30"), PackedStringArray(["--start-time=17:30", "--world=vung_tau"]),
			"the value is decoded")
	assert_eq(GameState.args_of_query("?color=red&look&traffic="), PackedStringArray(["--world=vung_tau"]),
			"a key that the game does not know, or with no value, gives no argument")


func test_times_gives_its_argument() -> void:
	# Plan 0031, D11: the build of main shows the line of the times only with
	# ?times. The key gave no argument, so the build of main never showed the
	# line (report 0034, section 6.3; PT-85 adds "times" to each page).
	assert_eq(GameState.args_of_query("?start=bai_truoc&ride&times"),
			PackedStringArray(["--start=bai_truoc", "--ride", "--times", "--world=vung_tau"]))


func test_shade_gives_its_argument() -> void:
	# Plan 0037, R4: ?shade=off turns the shade of the sun off.
	assert_eq(GameState.args_of_query("?start=ba_cu&shade=off"),
			PackedStringArray(["--start=ba_cu", "--shade=off", "--world=vung_tau"]))


func test_the_start_time_sets_the_clock() -> void:
	# The web has no play test: the game takes the start time itself.
	assert_eq(GameState.start_minutes(PackedStringArray(["--start-time=17:00"])), 17 * 60)
	assert_eq(GameState.start_minutes(PackedStringArray(["--start-time=25:00"])), -1, "not a time")
	assert_eq(GameState.start_minutes(PackedStringArray([])), -1, "no start time")
