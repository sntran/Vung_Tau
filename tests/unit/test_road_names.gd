extends GutTest
## Plan 0018, D13: the name of a road shows when I come onto the road, one time.
## Plan 0032, Q14: Nguyễn Trãi has 10 m of asphalt from curb to curb and its
## sidewalks in addition, so its end goes to the middle of Quang Trung. On the
## turn the names went Quang Trung, Nguyễn Trãi, Quang Trung, Nguyễn Trãi.

const ROOT := "res://data/geo/build"
## The turn of PT-80 run 5 (game x, z): the south side of Quang Trung, then Nguyễn Trãi.
const TURN := [Vector2(100.7, 50.2), Vector2(103.4, 72.4), Vector2(103.5, 82.6), Vector2(109.8, 88.6),
		Vector2(117.8, 88.6), Vector2(150.0, 97.0)]
const STEP := 0.25


## The names on the way, each one when it changes.
static func names_on(data: GeoData, line: Array) -> Array[String]:
	var names: Array[String] = []
	var last := "-"
	for i in line.size() - 1:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var n := ceili(a.distance_to(b) / STEP)
		for k in n:
			var p := a.lerp(b, float(k) / n)
			if data.road_at(p.x, p.y).is_empty():
				continue
			var road_name := data.road_name_at(p.x, p.y, last)
			if road_name != last:
				last = road_name
				names.append(road_name)
	return names


func test_the_turn_into_nguyen_trai_shows_each_name_one_time() -> void:
	var data := GeoData.open(ROOT)
	assert_eq(names_on(data, TURN), ["Quang Trung", "Nguyễn Trãi"] as Array[String], "the names on the turn")


func test_the_name_of_the_next_road_shows_when_i_am_off_the_last_one() -> void:
	var data := GeoData.open(ROOT)
	var back := TURN.duplicate()
	back.reverse()
	assert_eq(names_on(data, back), ["Nguyễn Trãi", "Quang Trung"] as Array[String], "the names on the way back")
