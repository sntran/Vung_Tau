class_name WideWays
extends RefCounted
## The lanes and the turns of the wide vehicles (plan 0037, R15): the file
## data/geo/build/wide_turns.json of tools/city/wide_turns.py. For each class of vehicle
## ("car", "van", ...), the lanes that it can use with its offset to the right of the line
## of the lane, and for each lane the next lanes that it can turn into, with the turn. In
## each of them the box of the vehicle stays on the road.
##
## The columns of the file are sorted, so that a search finds a row: no table comes at the start.

const PATH := "res://data/geo/build/wide_turns.json"
const OFFSET_STEP := 0.05
const REACH_STEP := 0.5
## stop_before(): half of the width of a wide vehicle and the room beside it (m), the steps, and the most distance.
const STOP_WIDTH := 0.95
const STOP_ROOM := 0.35
const STOP_STEP := 0.5
const STOP_MOST := 11.0

## The offset of a lane goes to the offset of a turn on this way (m).
var blend := 8.0
var _classes := {}
## The lanes with a junction of wide vehicles at their end (meets()): lane -> true or false.
var _meets := {}
## How far before the end of a lane a wide vehicle stops for a junction (stop_before()): lane -> m.
var _stops := {}


class _Class:
	var lanes := PackedInt32Array()
	var offsets := PackedByteArray()
	var from := PackedInt32Array()
	var to := PackedInt32Array()
	var turns := PackedByteArray()


## The ways of the file, or null when the file is not there.
static func load_file(path := PATH) -> WideWays:
	if not GeoData.has_file(path):
		return null
	var data: Variant = JSON.parse_string(GeoData.read_text(path))
	return from_data(data) if data is Dictionary else null


static func from_data(data: Dictionary) -> WideWays:
	var w := WideWays.new()
	w.blend = float(data.get("blend_m", 8.0))
	for id: String in data.classes:
		var row: Dictionary = data.classes[id]
		var c := _Class.new()
		c.lanes = Marshalls.base64_to_raw(row.lanes).to_int32_array()
		c.offsets = Marshalls.base64_to_raw(row.offsets)
		c.from = Marshalls.base64_to_raw(row.from).to_int32_array()
		c.to = Marshalls.base64_to_raw(row.to).to_int32_array()
		c.turns = Marshalls.base64_to_raw(row.turns)
		w._classes[id] = c
	return w


func has_class(id: String) -> bool:
	return _classes.has(id)


## True when a vehicle of the class can use the lane.
func allows(id: String, lane: int) -> bool:
	var c: _Class = _classes.get(id)
	if c == null:
		return false
	var k := c.lanes.bsearch(lane)
	return k < c.lanes.size() and c.lanes[k] == lane


## The offset of the vehicle to the right of the line of the lane (m).
func offset(id: String, lane: int) -> float:
	var c: _Class = _classes.get(id)
	return c.offsets.decode_s8(c.lanes.bsearch(lane)) * OFFSET_STEP


## True when the ways of wide vehicles meet at the end of a lane: they come into that junction from three or
## more lanes, or from two and can turn there.
func meets(routes: TrafficRoutes, lane: int) -> bool:
	if _meets.has(lane):
		return _meets[lane]
	var into := 0
	var turns := 0
	if routes.ends_at_junction(lane):
		for other in routes.into_end_of(lane):
			var goes := {}
			for id: String in _classes:
				if allows(id, other):
					for to in next_of(id, other):
						goes[to] = true
			into += 1 if not goes.is_empty() else 0
			turns += maxi(goes.size() - 1, 0)
	_meets[lane] = into >= 3 or (into == 2 and turns > 0)
	return _meets[lane]


## The stop line of a lane for the wide vehicles (m before its end): a box that stands there is not in the way of a wide
## vehicle that goes through the junction from another lane. STOP_MOST when there is no such place (an alley).
func stop_before(routes: TrafficRoutes, lane: int) -> float:
	if _stops.has(lane):
		return _stops[lane]
	var others := PackedVector2Array()
	for other in routes.into_end_of(lane):
		if other == lane:
			continue
		for id: String in _classes:
			if allows(id, other):
				for to in next_of(id, other):
					others.append_array(_line_of(routes, id, other, to))
	var length := routes.length(lane)
	var out := 0.0
	var free := 0.0
	var room := STOP_WIDTH + STOP_ROOM
	while out < minf(STOP_MOST, length - 1.0):
		var here := routes.smooth_at(lane, length - out)
		var right := Vector2(-here[1].y, here[1].x) * STOP_WIDTH
		var clear := true
		for p in others:
			var to := p - here[0]
			if to.length_squared() < 16.0 and (to.length_squared() < room * room or (to - right).length_squared() < room * room \
					or (to + right).length_squared() < room * room):
				clear = false
				break
		free = free + STOP_STEP if clear else 0.0
		out += STOP_STEP
		if free > 2.0:
			break
	_stops[lane] = maxf(out - free, 0.0)
	return _stops[lane]


## The line of a class through the end of a lane into the next one, with a point each 0.7 m.
func _line_of(routes: TrafficRoutes, id: String, lane: int, to: int) -> PackedVector2Array:
	var its := turn(id, lane, to)
	var a := routes.smooth_at(lane, routes.length(lane) - its[0])
	var b := routes.smooth_at(to, its[1])
	var p0 := a[0] + Vector2(-a[1].y, a[1].x) * its[2]
	var p3 := b[0] + Vector2(-b[1].y, b[1].x) * its[3]
	var long := p0.distance_to(p3)
	var out := PackedVector2Array()
	for i in int(long / 0.7) + 2:
		out.append(p0.bezier_interpolate(p0 + a[1] * long * its[4], p3 - b[1] * long * its[4], p3, minf(i * 0.7 / maxf(long, 0.1), 1.0)))
	return out


## The next lanes that a vehicle of the class can turn into.
func next_of(id: String, lane: int) -> PackedInt32Array:
	var c: _Class = _classes.get(id)
	if c == null:
		return PackedInt32Array()
	return c.to.slice(c.from.bsearch(lane), c.from.bsearch(lane, false))


## The turn from a lane into a next lane: [the reach before the end of the lane, the reach after the start
## of the next lane, the offset at each of the two points, the length of the handles of the curve], or [].
func turn(id: String, lane: int, next: int) -> PackedFloat32Array:
	var c: _Class = _classes.get(id)
	for k in range(c.from.bsearch(lane), c.from.bsearch(lane, false)):
		if c.to[k] == next:
			var i := k * 5
			return PackedFloat32Array([c.turns.decode_s8(i) * REACH_STEP, c.turns.decode_s8(i + 1) * REACH_STEP,
					c.turns.decode_s8(i + 2) * OFFSET_STEP, c.turns.decode_s8(i + 3) * OFFSET_STEP, c.turns.decode_s8(i + 4) * 0.01])
	return PackedFloat32Array()
