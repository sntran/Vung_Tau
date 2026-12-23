class_name BoidsPath
extends RefCounted
## Plan 0032, D-0035-14 (D11): the parts of the path of the rule follow, in
## packed arrays. A boid makes them one time for its rule. The results are
## those of the library (BoidsSteer.follow()): nearest() looks at the part of
## its last search first, and leaves out the parts that cannot be nearer.

## The float error of a distance in nearest(), m.
const SLACK := 0.01

## The start of each part, the vector to its end, its length, and the length
## of the path before it.
var starts := PackedVector2Array()
var spans := PackedVector2Array()
var lengths := PackedFloat64Array()
var before := PackedFloat64Array()
var total := 0.0
## The last point of the path.
var last := Vector2.ZERO
var _near := 0


## "points": an Array of Vector2 or a PackedVector2Array with one point or more.
static func make(points: Variant, loop: bool) -> BoidsPath:
	var p := PackedVector2Array(points)
	var out := BoidsPath.new()
	out.last = p[p.size() - 1]
	var count := p.size() if loop else p.size() - 1
	out.starts.resize(count)
	out.spans.resize(count)
	out.lengths.resize(count)
	out.before.resize(count)
	var sum := 0.0
	for i in count:
		var a := p[i]
		var span := p[(i + 1) % p.size()] - a
		var length := sqrt(float(span.x) * span.x + float(span.y) * span.y)
		out.starts[i] = a
		out.spans[i] = span
		out.lengths[i] = length
		out.before[i] = sum
		sum += length
	out.total = sum
	return out


## The distance along the path of its point nearest to "point" (the first one
## of two at the same distance).
func nearest(point: Vector2) -> float:
	var count := lengths.size()
	if count == 0:
		return 0.0
	var first := _near
	var best := INF
	var best_along := 0.0
	var reach := INF
	var at := count
	for turn in count + 1:
		var i := first if turn == 0 else turn - 1
		var a := starts[i]
		var length := lengths[i]
		if turn > 0 and (i == first or point.distance_to(a) > length + reach):
			continue
		var span := spans[i]
		var t := 0.0
		if length != 0.0:
			var ap := point - a
			t = maxf(0.0, minf(1.0, (float(ap.x) * span.x + float(ap.y) * span.y) / (length * length)))
		var v := point - (a + span * t)
		var d2 := float(v.x) * v.x + float(v.y) * v.y
		if d2 < best or (d2 == best and i < at):
			best = d2
			best_along = before[i] + t * length
			reach = sqrt(d2) + SLACK
			at = i
	_near = at
	return best_along


## The point of the path at the distance "along" from its start.
func point_at(along: float) -> Vector2:
	var end := lengths.size() - 1
	for i in end + 1:
		var length := lengths[i]
		if along <= length or i == end:
			return starts[i] + spans[i] * minf(along / length, 1.0) if length > 0.0 else starts[i]
		along -= length
	return Vector2.ZERO
