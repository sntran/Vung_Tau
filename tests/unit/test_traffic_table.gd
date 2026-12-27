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
		var v := TrafficTable.pick_vehicle(t, (i + 0.5) / n, "main", 600.0)
		counts[v] = counts.get(v, 0) + 1
	# Plan 0037, R14: a two-wheeler with an engine has its share of the rest.
	var rest := 1.0
	for v: String in t.mix.main:
		var share := float(t.mix.main[v]) if v != "xe_lam" else 0.0
		assert_almost_eq(counts.get(v, 0) / float(n), share, 0.0021, v)
		rest -= share
	assert_almost_eq(rest, 0.82, 0.005, "the two-wheelers on a main street")
	for v: String in t.mix.two_wheelers:
		assert_almost_eq(counts.get(v, 0) / float(n), rest * float(t.mix.two_wheelers[v]), 0.0021, v)


func _share(place: String, vehicle: String, minute: float, market := false, table: Dictionary = Content.traffic) -> float:
	var count := 0
	for i in 2000:
		count += 1 if TrafficTable.pick_vehicle(table, (i + 0.5) / 2000.0, place, minute, market) == vehicle else 0
	return count / 2000.0


## Plan 0037, R12, R14.
func test_the_hours_the_markets_and_the_old_town_change_the_shares() -> void:
	assert_almost_eq(_share("coast", "xich_lo", 600.0), 0.03, 0.001)
	assert_almost_eq(_share("coast", "xe_dien_du_lich", 600.0), 0.01, 0.001)
	assert_eq(_share("main", "xe_lam", 600.0), 0.0, "no xe lam after 08:00")
	assert_almost_eq(_share("main", "xe_lam", 330.0), 0.005, 0.001, "a xe lam at 05:30")
	assert_almost_eq(_share("main", "xe_ba_gac", 900.0, true), 0.02, 0.001, "near a market")
	assert_almost_eq(_share("main", "xe_ba_gac", 360.0, true), 0.04, 0.001, "more in the morning")
	assert_gt(_share("main", "xe_dap", 360.0), 2.0 * _share("main", "xe_dap", 900.0), "more bicycles in the morning")
	var old: Dictionary = Content.traffic.duplicate(true)
	old.old_town = 5.0
	assert_almost_eq(_share("main", "xe_lam", 330.0, false, old), 0.025, 0.001, "the older town")
	assert_eq(TrafficTable.most_of(Content.traffic, "xe_lam"), 2)
	assert_eq(TrafficTable.most_of(old, "xe_lam"), 10)
	assert_eq(TrafficTable.most_of(old, "xe_con_sedan"), -1)


func test_the_place_of_a_road() -> void:
	var t: Dictionary = Content.traffic
	assert_eq(TrafficTable.place_of(t, "alley", true, "Ba Cu"), "hem")
	assert_eq(TrafficTable.place_of(t, "primary", false, "Hạ Long"), "coast")
	assert_eq(TrafficTable.place_of(t, "secondary", false, "Ba Cu"), "main")
	assert_eq(TrafficTable.place_of(t, "residential", false, "Bacu"), "street")


func test_each_kind_has_its_own_speed() -> void:
	var t: Dictionary = Content.traffic
	assert_almost_eq(TrafficTable.speed_range(t, false, "xich_lo").y, 12.0 / 3.6, 0.001)
	assert_almost_eq(TrafficTable.speed_range(t, true, "xe_ba_gac").y, 15.0 / 3.6, 0.001, "in a hẻm, at most the speed of a hẻm")
	assert_almost_eq(TrafficTable.speed_range(t, false, "cub_50").y, 40.0 / 3.6, 0.001)
