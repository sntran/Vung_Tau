class_name WalkerGait
extends RefCounted
## Plan 0033, D2 and R2: the clip of a walker and its play speed, from the
## speed of its boid. The clips of a person of World (World 0021): `walk`
## (about 1.2 m/s for a man) and `stroll` (about 0.8 m/s), each a loop of two
## steps in place, with the speed of the clip in its extras (`speed`, m/s;
## also in `animations` of ID.parts.json); and `idle`, a loop of 6 s to stand.
## The play speed of a clip is the speed of the boid divided by the speed of
## the clip: then a foot on the ground stays on the ground.
##
## Under STROLL_BELOW a walker plays `stroll`, from it `walk`. A clip never
## plays at less than BAND.x or more than BAND.y of its speed: when the clip
## of the rule cannot, the other clip plays; the boid keeps its speed in the
## band of its clips (band()). Under the band a walker stands: it plays
## `idle`. A change of the clip blends in BLEND_S.

const STROLL_BELOW := 0.9
const BAND := Vector2(0.6, 1.4)
const BLEND_S := 0.3
const WALK := "walk"
const STROLL := "stroll"
const IDLE := "idle"


## The speeds of the walks of a model (m/s), by the name of the clip, from
## the list of the animations of ID.parts.json ([{"name", "speed", ...}]).
static func speeds_of(animations: Array) -> Dictionary:
	var out := {}
	for a: Variant in animations:
		if a is Dictionary and (a as Dictionary).has("speed") and str(a.get("name", "")) in [WALK, STROLL]:
			out[str(a.name)] = float(a.speed)
	return out


## The speeds of a boid (m/s) at which a walker with these clips walks:
## from BAND.x of its slowest walk to BAND.y of its fastest. Under the band
## it stands. Vector2.ZERO when it has no walk with a speed.
static func band(speeds: Dictionary) -> Vector2:
	if speeds.is_empty():
		return Vector2.ZERO
	var lo := INF
	var hi := 0.0
	for s: float in speeds.values():
		lo = minf(lo, BAND.x * s)
		hi = maxf(hi, BAND.y * s)
	return Vector2(lo, hi)


## The clip and its play speed for a boid at "speed" (m/s): {"clip", "scale"}.
## Under the band: idle at 1. Over the band: the clip of the rule at BAND.y
## (the boid must not go so fast: keep_in_band()).
static func choose(speed: float, speeds: Dictionary) -> Dictionary:
	var b := band(speeds)
	if speeds.is_empty() or speed < b.x:
		return {"clip": IDLE, "scale": 1.0}
	var first := STROLL if speed < STROLL_BELOW else WALK
	var second := WALK if first == STROLL else STROLL
	var order: Array[String] = []
	for name in [first, second]:
		if speeds.has(name):
			order.append(name)
	for name in order:
		var scale := speed / float(speeds[name])
		if scale >= BAND.x and scale <= BAND.y:
			return {"clip": name, "scale": scale}
	# Out of the band of each clip: the clip that is nearest to its band.
	var best := order[0]
	var best_off := INF
	for name in order:
		var scale := speed / float(speeds[name])
		var off := maxf(BAND.x - scale, scale - BAND.y)
		if off < best_off:
			best_off = off
			best = name
	return {"clip": best, "scale": clampf(speed / float(speeds[best]), BAND.x, BAND.y)}


## The speed of a boid in the band of its clips: a boid that goes and is
## slower than the band goes at the low end of the band, or stands when it
## must stop ("stop": its most speed is under the band); a boid faster than
## the band goes at the high end.
static func keep_in_band(vel: Vector2, speeds: Dictionary, stop: bool) -> Vector2:
	var b := band(speeds)
	if b == Vector2.ZERO:
		return vel
	var speed := vel.length()
	if speed <= 0.0:
		return vel
	if speed < b.x:
		return Vector2.ZERO if stop else vel / speed * b.x
	if speed > b.y:
		return vel / speed * b.y
	return vel
