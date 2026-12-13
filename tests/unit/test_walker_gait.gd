extends GutTest
## Plan 0033, R2: the clip of a walker and its play speed for a boid at 0.5,
## 0.9, 1.2, and 1.6 m/s, and the band of the speed of the boid (D2).

## The speeds of the clips of a man of 34 and a child of 8 of World 0021
## (World.People.Gait: walk about 1.2 m/s and stroll about 0.8 m/s for a man;
## a child has shorter legs).
const MAN := {"walk": 1.2, "stroll": 0.8}
const CHILD := {"walk": 0.9, "stroll": 0.7}


func test_the_clip_and_its_play_speed_at_four_speeds_of_the_boid() -> void:
	var expected := [[0.5, "stroll", 0.5 / 0.8], [0.9, "walk", 0.9 / 1.2], [1.2, "walk", 1.0], [1.6, "walk", 1.6 / 1.2]]
	for row: Array in expected:
		var got := WalkerGait.choose(row[0], MAN)
		assert_eq(got.clip, row[1], "the clip at %.1f m/s" % row[0])
		assert_almost_eq(float(got.scale), float(row[2]), 0.001, "the play speed at %.1f m/s" % row[0])


func test_under_0_9_m_s_a_walker_strolls_and_from_it_walks() -> void:
	assert_eq(WalkerGait.choose(0.89, MAN).clip, "stroll")
	assert_eq(WalkerGait.choose(0.9, MAN).clip, "walk")


func test_no_clip_plays_out_of_0_6_to_1_4_of_its_speed() -> void:
	for speeds: Dictionary in [MAN, CHILD]:
		var b := WalkerGait.band(speeds)
		var v := b.x
		while v <= b.y:
			var got := WalkerGait.choose(v, speeds)
			assert_ne(got.clip, "idle", "%.2f m/s walks" % v)
			assert_between(float(got.scale), 0.6 - 1e-6, 1.4 + 1e-6, "%s at %.2f m/s: %s %.3f" % [speeds, v, got.clip, got.scale])
			# The play speed gives the speed of the boid: the feet do not slide.
			assert_almost_eq(float(got.scale) * float(speeds[got.clip]), v, 1e-6, "%s at %.2f m/s" % [speeds, v])
			v += 0.01


func test_the_band_of_the_speed_of_the_boid() -> void:
	assert_almost_eq(WalkerGait.band(MAN).x, 0.6 * 0.8, 1e-6)
	assert_almost_eq(WalkerGait.band(MAN).y, 1.4 * 1.2, 1e-6)
	# The boid at 0.5, 0.9, 1.2, and 1.6 m/s keeps its speed in the band.
	for v: float in [0.5, 0.9, 1.2, 1.6]:
		assert_almost_eq(WalkerGait.keep_in_band(Vector2(v, 0.0), MAN, false).length(), v, 1e-6, "a man at %.1f m/s" % v)
	# A child: its fastest walk is 1.26 m/s, and a boid at 1.6 m/s goes at 1.26.
	assert_almost_eq(WalkerGait.keep_in_band(Vector2(0.0, 1.6), CHILD, false), Vector2(0.0, 1.4 * 0.9), Vector2.ONE * 1e-6)
	assert_eq(WalkerGait.choose(1.6, CHILD).clip, "walk")
	assert_almost_eq(float(WalkerGait.choose(1.6, CHILD).scale), 1.4, 1e-6)
	# Under the band a walker stands (idle), and a boid that goes keeps the low end.
	assert_eq(WalkerGait.choose(0.3, MAN).clip, "idle")
	assert_almost_eq(WalkerGait.keep_in_band(Vector2(0.3, 0.0), MAN, false).length(), 0.48, 1e-6)
	assert_eq(WalkerGait.keep_in_band(Vector2(0.3, 0.0), MAN, true), Vector2.ZERO)


func test_the_speeds_of_the_clips_come_from_the_parts_list() -> void:
	var animations := [{"name": "walk", "speed": 1.21, "stride": 1.38, "cadence": 105.0},
			{"name": "stroll", "speed": 0.83}, {"name": "idle"}]
	assert_eq(WalkerGait.speeds_of(animations), {"walk": 1.21, "stroll": 0.83})
