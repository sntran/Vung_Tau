extends GutTest
## Plan 0032, R3: BoidsVec gives the results of boids_vec of the library
## (tests/data/boids/numbers.json).

const Case := preload("res://tests/unit/boids_case.gd")


func _result(fn: String, args: Array) -> Variant:
	match fn:
		"normalize":
			return BoidsVec.normalize(Case.vec(args[0]))
		"set_norm":
			return BoidsVec.set_norm(Case.vec(args[0]), args[1])
		"limit":
			return BoidsVec.limit(Case.vec(args[0]), args[1])
		"lerp":
			return BoidsVec.lerp(Case.vec(args[0]), Case.vec(args[1]), args[2])
		"orthogonal":
			return BoidsVec.orthogonal(Case.vec(args[0]))
		"dist":
			return BoidsVec.dist(Case.vec(args[0]), Case.vec(args[1]))
		"dist2":
			return BoidsVec.dist2(Case.vec(args[0]), Case.vec(args[1]))
		"dot":
			return BoidsVec.dot(Case.vec(args[0]), Case.vec(args[1]))
		"wrap":
			return BoidsVec.wrap(Case.vec(args[0]), Case.vec(args[1]), Case.vec(args[2]))
		"shortest":
			return BoidsVec.shortest(Case.vec(args[0]), Case.vec(args[1]), Case.vec(args[2]))
	return null


func test_each_function_gives_the_numbers_of_the_library() -> void:
	var cases: Array = Case.numbers().vec
	assert_gt(cases.size(), 20, "the file has the cases of boids_vec")
	var worst := 0.0
	for c: Dictionary in cases:
		var got: Variant = _result(c.fn, c.args)
		if got == null:
			fail_test("the port has no function %s" % c.fn)
		elif got is Vector2:
			var d := Case.diff(got, Case.vec(c.out))
			worst = maxf(worst, d)
			assert_lte(d, Case.TOLERANCE, "%s%s: %s, the library %s" % [c.fn, c.args, got, c.out])
		else:
			worst = maxf(worst, absf(float(got) - float(c.out)))
			assert_almost_eq(float(got), float(c.out), Case.TOLERANCE, "%s%s" % [c.fn, c.args])
	gut.p("boids_vec: the largest difference is %.8f" % worst)


func test_a_random_unit_vector_has_the_length_1() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 20:
		assert_almost_eq(BoidsVec.random_unit(rng).length(), 1.0, 0.0001)
