extends GutTest
## Plan 0032, R3: BoidsBoid gives the results of boids_boid of the library:
## reach/1, perceive/3, force/3 and step/4, for boids with the rules of the
## traffic and the walkers (tests/data/boids/numbers.json).

const Case := preload("res://tests/unit/boids_case.gd")


func _boid(opts: Dictionary) -> BoidsBoid:
	return BoidsBoid.make(Case.boid_opts(opts))


func test_the_reach_is_that_of_the_library() -> void:
	for c: Dictionary in Case.numbers().reach:
		assert_almost_eq(_boid(c.boid).reach(), float(c.out), Case.TOLERANCE, JSON.stringify(c.boid))


func test_a_boid_perceives_the_neighbors_of_the_library() -> void:
	for c: Dictionary in Case.numbers().perceive:
		var b := _boid(c.boid)
		var ids: Array = []
		for n: BoidsNeighbor in b.perceive(Case.neighbors(c.near)):
			ids.append(n.id)
		assert_eq(ids, c.out, "fov %.2f, max_neighbors %s" % [b.fov, b.max_neighbors])


func test_the_force_of_the_rules_is_that_of_the_library() -> void:
	var worst := 0.0
	for c: Dictionary in Case.numbers().force:
		var b := _boid(c.boid)
		var got := b.force(Case.neighbors(c.neighbors), Case.seen(c.seen))
		var d := Case.diff(got, Case.vec(c.out))
		worst = maxf(worst, d)
		if d > Case.TOLERANCE:
			fail_test("force: the port gives %s, the library %s (%s)" % [got, c.out, JSON.stringify(c)])
	gut.p("force: the largest difference is %.6f" % worst)
	assert_lte(worst, Case.TOLERANCE)


func test_a_step_moves_the_boid_as_the_library() -> void:
	var worst := 0.0
	for c: Dictionary in Case.numbers().step:
		var b := _boid(c.boid)
		b.step(Case.neighbors(c.neighbors), Case.seen(c.seen), c.dt)
		var d := maxf(Case.diff(b.pos, Case.vec(c.out.pos)), Case.diff(b.vel, Case.vec(c.out.vel)))
		worst = maxf(worst, d)
		if d > Case.TOLERANCE:
			fail_test("step: the port gives %s %s, the library %s (%s)" % [b.pos, b.vel, c.out, JSON.stringify(c)])
	gut.p("step: the largest difference is %.6f" % worst)
	assert_lte(worst, Case.TOLERANCE)


func test_a_bad_rule_is_an_error() -> void:
	assert_false(BoidsBoid.check_rule([&"arrive", 1.0, {}]), "arrive needs a target")
	assert_false(BoidsBoid.check_rule([&"cruise", 1.0, {"speed": 2.0, "colour": 1}]), "an option that the rule does not have")
	assert_false(BoidsBoid.check_rule([&"jump", 1.0, {}]), "a rule that the library does not have")
	assert_true(BoidsBoid.check_rule([&"separation", 1.5, {"radius": 2.0, "oncoming": false}]))
	assert_true(BoidsBoid.check_rule([[&"follow", 3], 1.0, {"path": [Vector2.ZERO, Vector2(10, 0)]}]))


## Plan 0032, R8 (PT-93): a Vector2 has numbers of 32 bits. Far from the
## origin of the world (200 m: a step of the number is about 1.5e-5 m), the
## point of a contact a distance of GAP (a part of the radius, 1e-6) out of a
## body came back into the body, and the next contact found the boid in it.
## So the slide used all its contacts and the boid did not move: in PT-93
## pairs of walkers in contact stood for more than 100 s. A boid that touches
## a body and moves along its edge moves, at each place of the town.
func test_a_boid_that_touches_a_body_slides_along_it_far_from_the_origin() -> void:
	var stuck := PackedStringArray()
	for center: Vector2 in [Vector2(-1.7075, -183.0474), Vector2(44.11, 34.27), Vector2(-1200.3, 800.7), Vector2(2900.1, -2500.9)]:
		for k in 16:
			var normal := Vector2.from_angle(k * TAU / 16.0)
			var from := center + normal * 0.56
			# Along the edge, and a little into the body.
			var move := normal.orthogonal() * 0.2 - normal * 0.05
			var moved: Array = BoidsBoid._slide([[center, 0.56]], from, move, move / 0.35, BoidsBoid.CONTACTS)
			var went := (moved[0] as Vector2).distance_to(from)
			if went < 0.15:
				stuck.append("at (%.1f, %.1f), angle %d: %.4f m" % [center.x, center.y, k, went])
			if (moved[0] as Vector2).distance_to(center) < 0.56 - 0.001:
				stuck.append("in the body at (%.1f, %.1f), angle %d" % [center.x, center.y, k])
	assert_eq(stuck.size(), 0, "the boid slides 0.2 m along the edge: %s" % [stuck.slice(0, 6)])
