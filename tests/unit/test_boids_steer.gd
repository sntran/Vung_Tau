extends GutTest
## Plan 0032, R3: each rule of BoidsSteer gives the force of boids_steer of
## the library for the same boid and the same inputs
## (tests/data/boids/numbers.json).

const Case := preload("res://tests/unit/boids_case.gd")


func _force(fn: String, b: BoidsBoid, a: Array) -> Variant:
	match fn:
		"heading":
			return BoidsSteer.heading(b)
		"seek":
			return BoidsSteer.seek(b, Case.vec(a[0]))
		"flee":
			return BoidsSteer.flee(b, Case.vec(a[0]))
		"arrive":
			return BoidsSteer.arrive(b, Case.vec(a[0]), a[1])
		"pursue":
			return BoidsSteer.pursue(b, Case.vec(a[0]), Case.vec(a[1]), Case.number(a[2]))
		"evade":
			return BoidsSteer.evade(b, Case.vec(a[0]), Case.vec(a[1]), Case.number(a[2]))
		"wander":
			return BoidsSteer.wander(b, Case.vec(a[0]), a[1], a[2])
		"separation":
			if a.size() == 1:
				return BoidsSteer.separation(b, Case.neighbors(a[0]))
			return BoidsSteer.separation(b, Case.neighbors(a[0]), a[1], Case.number(a[2]))
		"alignment":
			return BoidsSteer.alignment(b, Case.neighbors(a[0]))
		"cohesion":
			return BoidsSteer.cohesion(b, Case.neighbors(a[0]))
		"avoid":
			return BoidsSteer.avoid(b, Case.seen({"obstacles": a[0]}).obstacles, a[1], a[2])
		"contain":
			return BoidsSteer.contain(b, [Case.vec(a[0][0]), Case.vec(a[0][1])], a[1])
		"follow":
			return BoidsSteer.follow(b, Case.vectors(a[0]), a[1], a[2], a[3])
		"cruise":
			return BoidsSteer.cruise(b, a[0])
		"leader":
			return BoidsSteer.leader(b, Case.vec(a[0]), Case.vec(a[1]), a[2], a[3])
		"dodge":
			if a.size() == 4:
				return BoidsSteer.dodge(b, Case.neighbors(a[0]), a[1], a[2], a[3])
			return BoidsSteer.dodge(b, Case.neighbors(a[0]), a[1], a[2], a[3], a[4])
		"flow":
			return BoidsSteer.flow(b, Case.vec(a[0]))
		"walls":
			return BoidsSteer.walls(b, Case.vectors(a[0]), a[1])
	return null


func test_each_rule_gives_the_force_of_the_library() -> void:
	var cases: Array = Case.numbers().steer
	assert_gt(cases.size(), 500, "the file has the cases of boids_steer")
	var by_rule := {}
	var worst := {}
	for c: Dictionary in cases:
		var got: Variant = _force(c.fn, Case.steer_boid(c.boid), c.args)
		if got == null:
			fail_test("the port has no rule %s" % c.fn)
			continue
		var d := Case.diff(got, Case.vec(c.out))
		by_rule[c.fn] = by_rule.get(c.fn, 0) + 1
		worst[c.fn] = maxf(worst.get(c.fn, 0.0), d)
		if d > Case.TOLERANCE:
			fail_test("%s: the port gives %s, the library %s (%s)" % [c.fn, got, c.out, JSON.stringify(c)])
	gut.p("cases by rule: %s" % by_rule)
	gut.p("largest difference by rule: %s" % worst)
	assert_eq(by_rule.size(), 18, "each rule has cases: %s" % [by_rule.keys()])


## A neighbor at the position of the boid gives a force in a random
## direction, as in the library (its generator is not the same).
func test_a_neighbor_at_the_position_gives_a_random_force() -> void:
	var b := BoidsBoid.make({"pos": Vector2(1, 2), "vel": Vector2(1, 0), "max_speed": 5.0})
	var n := BoidsNeighbor.new()
	n.pos = b.pos
	n.dist = 0.0
	var force := BoidsSteer.separation(b, [n])
	assert_almost_eq((force + b.vel).length(), 5.0, 0.001, "the force has the length of the maximum speed")
