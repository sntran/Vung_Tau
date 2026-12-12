extends GutTest
## Tests for the numbers of the traffic of data/traffic.json (plan 0032, D7, R5).


func _minute(hour: int, minute := 0) -> float:
	return hour * 60.0 + minute


func test_the_level_follows_the_hours_of_q1() -> void:
	var t: Dictionary = Content.traffic
	assert_eq(TrafficTable.level_at(t, "Ba Cu", _minute(17)), "busy")
	assert_eq(TrafficTable.level_at(t, "Ba Cu", _minute(6, 45)), "busy")
	assert_eq(TrafficTable.level_at(t, "Ba Cu", _minute(11, 15)), "busy")
	assert_eq(TrafficTable.level_at(t, "Ba Cu", _minute(3)), "empty")
	assert_eq(TrafficTable.level_at(t, "Ba Cu", _minute(23, 30)), "empty")
	assert_eq(TrafficTable.level_at(t, "Ba Cu", _minute(14)), "day")
	# The evening ride along the coast: busy on the coast road, not on Ba Cu.
	assert_eq(TrafficTable.level_at(t, "Hạ Long", _minute(19, 30)), "busy")
	assert_eq(TrafficTable.level_at(t, "Ba Cu", _minute(19, 30)), "day")
	# The end of the day is the start of the next one.
	assert_eq(TrafficTable.level_at(t, "Ba Cu", 1440.0), "empty")


func test_a_busy_hour_has_more_vehicles_and_a_hem_fewer() -> void:
	var t: Dictionary = Content.traffic
	var busy := TrafficTable.rate(t, "secondary", false, "Ba Cu", _minute(17))
	var day := TrafficTable.rate(t, "secondary", false, "Ba Cu", _minute(14))
	var night := TrafficTable.rate(t, "secondary", false, "Ba Cu", _minute(3))
	assert_gt(busy, day)
	assert_gt(day, night)
	assert_gt(night, 0.0)
	# A hẻm has the numbers of an alley, whatever its kind in OSM.
	assert_eq(TrafficTable.rate(t, "residential", true, "Hẻm 7", _minute(17)), TrafficTable.rate(t, "alley", false, "", _minute(17)))
	assert_lt(TrafficTable.rate(t, "residential", true, "Hẻm 7", _minute(17)), TrafficTable.rate(t, "residential", false, "", _minute(17)))
	# A road of a kind that the table does not have has no traffic.
	assert_eq(TrafficTable.rate(t, "footway", false, "", _minute(17)), 0.0)


func test_pt_90_counts_are_in_reach() -> void:
	# PT-90: at 17:00 at least 20 vehicles pass on Ba Cu in 60 s (both directions), at 03:00 at most 3.
	var t: Dictionary = Content.traffic
	assert_gte(2.0 * TrafficTable.rate(t, "secondary", false, "Ba Cu", _minute(17)), 20.0)
	assert_lte(2.0 * TrafficTable.rate(t, "secondary", false, "Ba Cu", _minute(3)), 3.0)


func test_the_speeds_of_a_street_and_a_hem() -> void:
	var t: Dictionary = Content.traffic
	var street := TrafficTable.speed_range(t, false)
	var hem := TrafficTable.speed_range(t, true)
	assert_almost_eq(street.x, 25.0 / 3.6, 0.001)
	assert_almost_eq(street.y, 40.0 / 3.6, 0.001)
	assert_almost_eq(hem.x, 10.0 / 3.6, 0.001)
	assert_almost_eq(hem.y, 15.0 / 3.6, 0.001)


func test_the_mix_gives_each_vehicle_its_share() -> void:
	var t: Dictionary = Content.traffic
	var counts := {}
	var n := 1000
	for i in n:
		var v := TrafficTable.pick_vehicle(t, (i + 0.5) / n)
		counts[v] = counts.get(v, 0) + 1
	for v: String in t.mix:
		assert_almost_eq(counts.get(v, 0) / float(n), float(t.mix[v]), 0.002, v)
