extends RefCounted
# PT-105 street_trees (plan 0037, step 3, R10): I walk 200 m on the sidewalk of six
# streets of the tree map, with the stick, on Low. The traffic is on.
# Checks: the trees of the data stand in the game; beside each trunk the sidewalk
# has room for a person; I walk the 200 m and touch no trunk.
# The numbers of R10 (the part of each street under the crowns) are in
# tools/city/tests/test_street_trees.py: they are for the whole of each street.
# The walk of each street has two runs of 100 m: 200 m takes too long on a slow computer.
# sizes: 1280x720
# parts: 2
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=truong_cong_dinh --walk=0
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=truong_cong_dinh --walk=1
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=le_hong_phong --walk=0
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=le_hong_phong --walk=1
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=ba_cu --walk=0
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=ba_cu --walk=1
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=nguyen_an_ninh --walk=0
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=nguyen_an_ninh --walk=1
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=hoang_hoa_tham --walk=0
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=hoang_hoa_tham --walk=2
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=thuy_van --walk=0
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=thuy_van --walk=1
# phase: --world=vung_tau --start=ba_cu --start-time=09:00 --quality=low --traffic=some --view=hoang_hoa_tham --walk=3

const Rider := preload("res://scripts/playtest_rider.gd")
const FILE := "res://data/geo/town_streets.json"
const BUILD := "res://data/geo/build/"
const WALK_M := 200.0
## Where the walk of a run starts (m), where it takes its pictures (m), and the number of the first picture. On Hoàng Hoa Thám the
## second 100 m are two runs: I walk around a high curb there, and one run took 170 s to 187 s of 180 s (CI run 52343040061).
const PARTS := [[0.0, [60.0, 100.0], 1], [100.0, [130.0, 200.0], 3], [100.0, [130.0, 155.0], 3], [150.0, [200.0], 5]]
const STEP_M := 2.0
## I walk this far from the curb (m), and beside a road with no sidewalk this far from the asphalt.
const FROM_CURB := 1.2
const FROM_ASPHALT := 0.9
## A trunk at my height, and a trunk in the way of a person: nearer than this to my line (m).
const TRUNK_M := 0.15
const TIMES := 4.0
## Where a house, a high curb, or a parked motorbike is in my way, I go around it as a person does: this far toward the
## road (m), for AROUND_M, and at most AROUND_MOST times. A trunk is never such a thing.
const ASIDE := [0.65, 1.8, -0.8]
const AROUND_M := 12.0
## I go past a trunk with this room from its middle (m). I look this far ahead on my way (m).
const FROM_TRUNK := 0.8
const AHEAD_M := 5.0
const AROUND_MOST := 3


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground()
	d.hold_clock()
	var id := GameState.arg_value("view")
	var views: Array = JSON.parse_string(FileAccess.get_file_as_string(FILE)).views
	views = views.filter(func(view: Dictionary) -> bool: return str(view.id) == id)
	if not d.expect(not views.is_empty(), "the street %s is in the list" % id):
		return
	var view: Dictionary = views[0]
	var start := Vector3(view.at[0], 0.0, view.at[1])
	var middle := d.road_route(str(view.road), start, WALK_M + 30.0)
	if not d.expect(PlaytestDriver.route_length(middle) >= WALK_M, "%s: the street is %.0f m long" % [id, PlaytestDriver.route_length(middle)]):
		return
	var sides := [_line(w, middle, 1.0), _line(w, middle, -1.0)]
	var way: Dictionary = sides[0] if sides[0].walks >= sides[1].walks else sides[1]
	var line: PackedVector3Array = way.line
	var trunks := _of_data(line)
	var part: Array = PARTS[int(GameState.arg_value("walk"))]
	var from := PlaytestDriver.route_point(line, float(part[0]))
	w.prepare_at(from, VungTau.ground_detail.mid)
	w.town.prepare_at(from, TownField.range_end)
	await d.start_at(from, 0.0)
	await d.wait_ground(120.0)
	d.expect(trunks.size() >= 2, "%s: %d trees stand beside the %.0f m of my way, %d of 100 steps are on a sidewalk" % [
			id, trunks.size(), WALK_M, roundi(100.0 * way.walks / line.size())])
	var narrow := INF
	var narrow_at := Vector2.ZERO
	for trunk in trunks:
		var room := _distance(line, trunk)
		if room < narrow:
			narrow = room
			narrow_at = trunk
	d.expect(narrow >= Player.RADIUS + TRUNK_M, "%s: each trunk leaves room for a person: the nearest one is %.2f m from my line, at (%.1f, %.1f)" % [
			id, narrow, narrow_at.x, narrow_at.y])
	# The same trees in the game.
	var missing := PackedVector2Array()
	for trunk in trunks:
		if w.trees.all_trees_near(Vector3(trunk.x, 0.0, trunk.y), 0.3).is_empty():
			missing.append(trunk)
	d.expect(missing.is_empty(), "%s: the game has the trees of the data: %d of %d are not there: %s" % [id, missing.size(), trunks.size(), missing])
	var nearest := [INF, Vector2.ZERO]
	var look := func() -> void:
		var at: Vector3 = d.main().player.global_position
		for trunk in trunks:
			var gap := trunk.distance_to(Vector2(at.x, at.z))
			if gap < float(nearest[0]):
				nearest[0] = gap
				nearest[1] = trunk
	line = _past_trunks(line, way.toward, trunks)
	d.set_time_scale(TIMES)
	var shots: Array = part[1]
	for i in shots.size():
		var there := await _walk(d, line, way.toward, float(shots[i]), look, trunks)
		if not d.expect(there, "%s: I walk %.0f m on the sidewalk" % [id, shots[i]]):
			d.set_time_scale(1.0)
			return
		await d.screenshot("%s_%d" % [id, int(part[2]) + i])
	d.set_time_scale(1.0)
	d.expect(float(nearest[0]) >= Player.RADIUS, "%s: I touch no trunk: the nearest one was %.2f m from me, at (%.1f, %.1f)" % [
			id, nearest[0], (nearest[1] as Vector2).x, (nearest[1] as Vector2).y])
	print("street_trees: %s trees %d, room at the nearest trunk %.2f m, the walk %.2f m" % [id, trunks.size(), narrow, nearest[0]])


## I walk on the line to this distance. "toward" has the direction to the road at each point of the line.
var _arounds := 0


func _walk(d: PlaytestDriver, line: PackedVector3Array, toward: PackedVector2Array, to: float, look: Callable, trunks: PackedVector2Array) -> bool:
	# A car can stand at the edge of a road with no sidewalk: a person goes around it (plan 0037, R17).
	var around_parked := func(way: PackedVector3Array, at: Vector3) -> Vector3: return Rider.walk_target(d.world(), way, at)
	while true:
		if await d.stick_along(line, to, look, AHEAD_M, true, 8.0, false, around_parked):
			return true
		var player: Player = d.main().player
		var at := Vector2(player.global_position.x, player.global_position.z)
		var here := PlaytestDriver.route_distance(line, player.global_position)
		_arounds += 1
		var beside := ", ".join(d.things_beside(player))
		for trunk in trunks:
			if trunk.distance_to(at) < 0.8:
				d.fail("a trunk at (%.1f, %.1f) stops me at %.0f m" % [trunk.x, trunk.y, here])
				return false
		if _arounds > AROUND_MOST:
			d.fail("I do not go on at %.0f m, at (%.1f, %.1f): %s" % [here, at.x, at.y, beside])
			return false
		var past := false
		for aside: float in ASIDE:
			d.step("at %.0f m something is in my way (%s): I go around it, %.1f m nearer to the road" % [here, beside, aside])
			var around := PackedVector3Array([player.global_position])
			var gone := 0.0
			for i in line.size():
				gone += line[i].distance_to(line[i - 1]) if i > 0 else 0.0
				if gone > here - 1.5 and gone < here + AROUND_M:
					around.append(line[i] + Vector3(toward[i].x, 0.0, toward[i].y) * aside)
			past = await d.stick_along(around, PlaytestDriver.route_length(around), look, 5.0, true, 8.0, false, around_parked)
			if past:
				break
		if not past:
			d.fail("I do not go around the thing at %.0f m, at (%.1f, %.1f): %s" % [here, at.x, at.y, beside])
			return false
	return false


## My way on a side of the street: {"line": its points, "toward": the direction to the road at each point, "walks": the
## number on a sidewalk}.
static func _line(w: VungTau, middle: PackedVector3Array, side: float) -> Dictionary:
	var line := PackedVector3Array()
	var toward := PackedVector2Array()
	var walks := 0
	# The route goes on to the end of the street.
	var length := minf(PlaytestDriver.route_length(middle), WALK_M + 20.0)
	var s := 0.0
	while s < length - 1.0:
		var here := PlaytestDriver.route_point(middle, s)
		var next := PlaytestDriver.route_point(middle, s + 1.0)
		var along := Vector2(next.x - here.x, next.z - here.z).normalized()
		var road := w.data.road_at(here.x, here.z)
		s += STEP_M
		if road.is_empty() or along == Vector2.ZERO:
			continue
		# The sides of a road go with the direction of its own points.
		var own := side * _direction(road, Vector2(here.x, here.z), along)
		var curb := RoadBuilder.curb(road, own)
		var has := curb < float(road.width) / 2.0
		walks += int(has)
		var p := Vector2(here.x, here.z) + Vector2(-along.y, along.x) * side * (curb + (FROM_CURB if has else FROM_ASPHALT))
		line.append(Vector3(p.x, here.y, p.y))
		toward.append(-Vector2(-along.y, along.x) * side)
	return {"line": line, "toward": toward, "walks": walks}


## The same line, but beside a trunk it leaves FROM_TRUNK m, as a person does.
static func _past_trunks(line: PackedVector3Array, toward: PackedVector2Array, trunks: PackedVector2Array) -> PackedVector3Array:
	var out := line.duplicate()
	for i in line.size():
		for trunk in trunks:
			var to := Vector2(line[i].x, line[i].z) - trunk
			var off := to.dot(toward[i])
			if to.length() < STEP_M + 0.5 and absf(off) < FROM_TRUNK:
				var more := (FROM_TRUNK if off >= 0.0 else -FROM_TRUNK) - off
				out[i] = line[i] + Vector3(toward[i].x, 0.0, toward[i].y) * more
	return out


static func _direction(road: Dictionary, p: Vector2, along: Vector2) -> float:
	var best := INF
	var sign := 1.0
	var points: Array = road.points
	for i in points.size() - 1:
		var a := Vector2(points[i][0], points[i][2])
		var b := Vector2(points[i + 1][0], points[i + 1][2])
		var gap := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
		if gap < best:
			best = gap
			sign = 1.0 if (b - a).dot(along) >= 0.0 else -1.0
	return sign


static func _distance(line: PackedVector3Array, p: Vector2) -> float:
	var best := INF
	for i in line.size() - 1:
		var a := Vector2(line[i].x, line[i].z)
		var b := Vector2(line[i + 1].x, line[i + 1].z)
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p))
	return best


## The trunks of the data within 4 m of my way.
static func _of_data(line: PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var near := Rect2(line[0].x, line[0].z, 0.0, 0.0)
	for p in line:
		near = near.expand(Vector2(p.x, p.z))
	near = near.grow(4.0)
	for file: String in ["trees.json", StreetTrees.OF_MAP]:
		var types: Dictionary = JSON.parse_string(GeoData.read_text(BUILD + file)).types
		for type: String in types:
			for p: Array in types[type]:
				var at := Vector2(p[0], p[2])
				if near.has_point(at) and _distance(line, at) < 4.0:
					out.append(at)
	return out
