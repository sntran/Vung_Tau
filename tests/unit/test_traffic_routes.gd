extends GutTest
## Tests for the routes of the traffic in the game (plan 0032, D6, R7):
## TrafficRoutes reads data/geo/build/routes.json (tools/geo/build.py,
## geodata/routes.py).


## A cross of two two-way roads (A along +x, B along +z) that meet at the
## origin, as routes.py makes it: each lane a quarter of the width to the
## right of the middle of its road.
func _cross() -> Dictionary:
	var nodes := [
		{"id": 0, "pos": [-50.0, 0.0], "exit": true, "junction": false},
		{"id": 1, "pos": [0.0, 0.0], "exit": false, "junction": true},
		{"id": 2, "pos": [50.0, 0.0], "exit": true, "junction": false},
		{"id": 3, "pos": [0.0, -50.0], "exit": true, "junction": false},
		{"id": 4, "pos": [0.0, 50.0], "exit": true, "junction": false},
	]
	var edges := []
	# A west half, A east half, B north half, B south half: two lanes each.
	var lines := [[[-50.0, 0.0], [0.0, 0.0]], [[0.0, 0.0], [50.0, 0.0]], [[0.0, -50.0], [0.0, 0.0]], [[0.0, 0.0], [0.0, 50.0]]]
	var ends := [[0, 1], [1, 2], [3, 1], [1, 4]]
	for k in lines.size():
		for forward in [true, false]:
			var line: Array = lines[k] if forward else [lines[k][1], lines[k][0]]
			var a := Vector2(line[0][0], line[0][1])
			var b := Vector2(line[1][0], line[1][1])
			var d := (b - a).normalized()
			var right := Vector2(-d.y, d.x) * 2.0
			edges.append({"id": edges.size(), "road": k, "name": "A" if k < 2 else "B", "type": "secondary" if k < 2 else "residential",
					"hem": false, "oneway": false, "width": 8.0, "half": 2.0,
					"from": ends[k][0] if forward else ends[k][1], "to": ends[k][1] if forward else ends[k][0],
					"length": 50.0, "points": [[a.x + right.x, 1.0, a.y + right.y], [b.x + right.x, 2.0, b.y + right.y]], "next": []})
	# The next lanes at the junction (node 1): straight on 0.6, each turn 0.2.
	edges[0].next = [[2, 0.6], [5, 0.2], [6, 0.2]]
	for e: Dictionary in edges:
		if e.next.is_empty() and not nodes[e.to].exit:
			var outs := []
			for o: Dictionary in edges:
				if o.from == e.to and o.road != e.road:
					outs.append(o.id)
			for o: Dictionary in edges:
				if o.from == e.to and o.road == e.road + (1 if e.road % 2 == 0 else -1):
					outs.append(o.id)
			var each := 1.0 / outs.size()
			for o: int in outs:
				e.next.append([o, each])
	return {"nodes": nodes, "edges": edges, "status": "Check"}


func test_a_lane_has_its_points_its_length_and_its_heights() -> void:
	var r := TrafficRoutes.from_record(_cross())
	assert_eq(r.edges.size(), 8)
	assert_almost_eq(r.length(0), 50.0, 0.001)
	# Lane 0 goes along +x, 2 m to its right (+z in the game).
	assert_almost_eq(r.point_at(0, 10.0).distance_to(Vector2(-40.0, 2.0)), 0.0, 0.001)
	assert_almost_eq(r.height_at(0, 25.0), 1.5, 0.001)
	assert_almost_eq(r.tangent_at(0, 10.0).distance_to(Vector2(1.0, 0.0)), 0.0, 0.001)
	# The point past the end is the end.
	assert_almost_eq(r.point_at(0, 80.0).distance_to(Vector2(0.0, 2.0)), 0.0, 0.001)


func test_along_gives_the_distance_of_the_nearest_point_of_the_lane() -> void:
	var r := TrafficRoutes.from_record(_cross())
	assert_almost_eq(r.along(0, Vector2(-30.0, 3.0)), 20.0, 0.001)
	assert_almost_eq(r.along(0, Vector2(-80.0, 3.0)), 0.0, 0.001)
	# The side of a point: right of the lane is more than 0.
	assert_almost_eq(r.side(0, Vector2(-30.0, 3.0)), 1.0, 0.001)
	assert_almost_eq(r.side(0, Vector2(-30.0, 0.5)), -1.5, 0.001)


func test_along_and_side_near_a_distance_give_the_results_of_the_whole_lane() -> void:
	# PT-94 (D11): a lane of Ba Cu has up to 44 points, and the traffic asks
	# for the distance along it of each vehicle in each step. along_near()
	# looks only at the segments within "reach" of a known distance, and gives
	# the same result as along() for a point there.
	var r := TrafficRoutes.load_file()
	var best := -1
	for e in r.edges.size():
		if r.name_of(e) == "Ba Cu" and (best < 0 or r.edges[e].points.size() > r.edges[best].points.size()):
			best = e
	assert_gt(r.edges[best].points.size(), 30, "a long lane of Ba Cu")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var wrong := []
	for i in 200:
		var s := rng.randf_range(0.0, r.length(best))
		var at := r.point_at(best, s) + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0))
		var hint := s + rng.randf_range(-5.0, 5.0)
		var whole := r.along(best, at)
		var near := r.along_near(best, at, hint, 10.0)
		if absf(whole - near) > 0.001 or absf(r.side(best, at) - r.side_near(best, at, hint, 10.0)) > 0.001:
			wrong.append("s %.1f: %.3f, %.3f" % [s, whole, near])
	assert_eq(wrong.size(), 0, "along_near() and side_near() give the results of along() and side(): %s" % [wrong.slice(0, 3)])


func test_a_line_of_a_lane_moves_to_the_right_by_its_offset() -> void:
	var r := TrafficRoutes.from_record(_cross())
	var line := r.line(0, 1.0)
	assert_eq(line.size(), 2)
	assert_almost_eq(line[0].distance_to(Vector2(-50.0, 3.0)), 0.0, 0.001)
	assert_almost_eq(line[1].distance_to(Vector2(0.0, 3.0)), 0.0, 0.001)
	var left := r.line(0, -1.0, 25.0)
	assert_almost_eq(left[0].distance_to(Vector2(-25.0, 1.0)), 0.0, 0.001, "the line from s = 25 m")


func test_a_line_turns_into_its_next_lane_at_the_corner_of_the_two() -> void:
	var r := TrafficRoutes.from_record(_cross())
	# Lane 0 goes along +x at z = 2. Lane 6 goes along +z at x = -2 (a right
	# turn), lane 5 along -z at x = 2 (a left turn), lane 2 along +x (straight on).
	var right: PackedVector2Array = r.join(r.line(0, 0.0), r.line(6, 0.0))
	assert_eq(right.size(), 3, "%s" % right)
	assert_almost_eq(right[1].distance_to(Vector2(-2.0, 2.0)), 0.0, 0.001, "the corner of a right turn")
	var left: PackedVector2Array = r.join(r.line(0, 0.0), r.line(5, 0.0))
	assert_almost_eq(left[1].distance_to(Vector2(2.0, 2.0)), 0.0, 0.001, "the corner of a left turn")
	var straight: PackedVector2Array = r.join(r.line(0, 0.0), r.line(2, 0.0))
	assert_eq(straight.size(), 3, "no point two times: %s" % straight)
	assert_almost_eq(straight[2].distance_to(Vector2(50.0, 2.0)), 0.0, 0.001)
	# With an offset: the lines 1 m to the right of each lane.
	var inner: PackedVector2Array = r.join(r.line(0, 1.0), r.line(6, 1.0))
	assert_almost_eq(inner[1].distance_to(Vector2(-3.0, 3.0)), 0.0, 0.001)


func test_a_point_off_the_road_goes_to_the_nearest_point_of_the_road() -> void:
	var r := TrafficRoutes.from_record(_cross())
	# The road A is 8 m wide (z from -4 to 4), the road B too (x from -4 to 4).
	assert_eq(r.road_point(Vector2(-30.0, 3.5)), Vector2(-30.0, 3.5), "on the road")
	assert_eq(r.road_point(Vector2(-30.0, -3.9)), Vector2(-30.0, -3.9), "on the left half")
	assert_eq(r.road_point(Vector2(1.0, 1.0)), Vector2(1.0, 1.0), "in the junction")
	var back: Vector2 = r.road_point(Vector2(-30.0, 5.0))
	assert_almost_eq(back.distance_to(Vector2(-30.0, 4.0)), 0.0, 0.001, "from the sidewalk to the edge: %s" % back)
	# The corner between A and B, off both roads: to the edge of the nearest.
	var corner: Vector2 = r.road_point(Vector2(-6.0, 5.0))
	assert_almost_eq(corner.distance_to(Vector2(-6.0, 4.0)), 0.0, 0.001, "%s" % corner)
	assert_true(r.on_road(Vector2(-30.0, 3.5)))
	assert_false(r.on_road(Vector2(-30.0, 5.0)))


func test_the_next_lane_comes_by_its_chance() -> void:
	var r := TrafficRoutes.from_record(_cross())
	var counts := {}
	for i in 1000:
		var n := r.pick_next(0, (i + 0.5) / 1000.0)
		counts[n] = int(counts.get(n, 0)) + 1
	assert_eq(counts.keys().size(), 3)
	assert_almost_eq(float(counts[2]), 600.0, 2.0)
	assert_almost_eq(float(counts[5]), 200.0, 2.0)
	# An exit has no next lane.
	assert_eq(r.pick_next(2, 0.5), -1)
	assert_true(r.ends_at_exit(2))
	assert_false(r.ends_at_exit(0))
	assert_true(r.ends_at_junction(0))


func test_the_samples_of_a_ring_are_on_the_lanes_in_the_ring() -> void:
	var r := TrafficRoutes.from_record(_cross())
	var found := r.samples_in(Vector2(-50.0, 0.0), 0.0, 20.0)
	assert_gt(found.size(), 0)
	for sample: Array in found:
		var at := r.point_at(int(sample[0]), float(sample[1]))
		assert_lte(at.distance_to(Vector2(-50.0, 0.0)), 20.0)
	var ring := r.samples_in(Vector2.ZERO, 30.0, 45.0)
	for sample: Array in ring:
		var d := r.point_at(int(sample[0]), float(sample[1])).length()
		assert_between(d, 30.0, 45.0)


func test_the_routes_of_the_game_are_there() -> void:
	var r := TrafficRoutes.load_file()
	assert_not_null(r, "data/geo/build/routes.json loads")
	if r == null:
		return
	assert_gt(r.edges.size(), 500)
	# Each lane of Ba Cu has its next lanes, and their chances make 1.
	var ba_cu := 0
	for e in r.edges.size():
		if r.name_of(e) != "Ba Cu":
			continue
		ba_cu += 1
		if r.ends_at_exit(e):
			continue
		var total := 0.0
		for c: float in r.chances_of(e):
			total += c
		assert_almost_eq(total, 1.0, 0.001, "lane %d" % e)
	assert_gt(ba_cu, 10)
