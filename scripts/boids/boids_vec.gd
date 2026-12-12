class_name BoidsVec
extends RefCounted
## Plan 0032, D2 (way B): the functions of boids_vec of the library boids
## (https://github.com/sntran/boids, commit e0f78a6), for vectors of two
## numbers. The names and the results are those of the library; the unit
## test tests/unit/test_boids_vec.gd compares them with its numbers.
##
## A Vector2 has 32-bit floats, and the library has 64-bit floats. A length
## here has 64 bits: it comes from the two numbers, not from length().


static func zero() -> Vector2:
	return Vector2.ZERO


static func add(a: Vector2, b: Vector2) -> Vector2:
	return a + b


static func sub(a: Vector2, b: Vector2) -> Vector2:
	return a - b


static func scale(v: Vector2, k: float) -> Vector2:
	return v * k


static func neg(v: Vector2) -> Vector2:
	return -v


static func dot(a: Vector2, b: Vector2) -> float:
	return float(a.x) * b.x + float(a.y) * b.y


static func norm(v: Vector2) -> float:
	return sqrt(float(v.x) * v.x + float(v.y) * v.y)


static func norm2(v: Vector2) -> float:
	return float(v.x) * v.x + float(v.y) * v.y


static func dist(a: Vector2, b: Vector2) -> float:
	return norm(a - b)


static func dist2(a: Vector2, b: Vector2) -> float:
	return norm2(a - b)


static func normalize(v: Vector2) -> Vector2:
	return set_norm(v, 1.0)


## The vector with the direction of v and the length "length". A zero vector
## stays zero.
static func set_norm(v: Vector2, length: float) -> Vector2:
	var n := norm(v)
	if n == 0.0:
		return Vector2.ZERO
	return v * (length / n)


## v, or v with the length "max_length" when it is longer.
static func limit(v: Vector2, max_length: float) -> Vector2:
	if norm2(v) > max_length * max_length:
		return set_norm(v, max_length)
	return v


static func lerp(a: Vector2, b: Vector2, t: float) -> Vector2:
	return a + (b - a) * t


## A vector of length 1 at a right angle to v (to the left). Zero for zero.
static func orthogonal(v: Vector2) -> Vector2:
	return normalize(Vector2(-v.y, v.x))


## A random vector of length 1. The library uses the generator of the
## process; the port uses rng.
static func random_unit(rng: RandomNumberGenerator) -> Vector2:
	var a := rng.randf() * TAU
	return Vector2(cos(a), sin(a))


## The point p in the box from lo to hi, when each side of the box continues
## at the opposite side. Each number is in [lo, hi).
static func wrap(p: Vector2, lo: Vector2, hi: Vector2) -> Vector2:
	return Vector2(_wrap1(p.x, lo.x, hi.x), _wrap1(p.y, lo.y, hi.y))


static func _wrap1(x: float, lo: float, hi: float) -> float:
	if x >= lo and x < hi:
		return x
	var size := hi - lo
	var w := x - size * floorf((x - lo) / size)
	# The limit of the precision can give hi, or a number a little less than lo.
	if w >= hi or w < lo:
		return lo
	return w


## The shortest vector equal to the difference d in the box from lo to hi,
## when each side of the box continues at the opposite side.
static func shortest(d: Vector2, lo: Vector2, hi: Vector2) -> Vector2:
	return Vector2(_shortest1(d.x, hi.x - lo.x), _shortest1(d.y, hi.y - lo.y))


static func _shortest1(d: float, size: float) -> float:
	if 2.0 * d <= size and 2.0 * d >= -size:
		return d
	# Erlang round/1 rounds a half away from zero, as roundf().
	return d - size * roundf(d / size)
