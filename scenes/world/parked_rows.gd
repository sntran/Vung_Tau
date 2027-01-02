class_name ParkedRows
extends Node3D
## The rows of parked scooters of the Vũng Tàu world (plan 0023, R9a, R8):
## data/world/parked_rows.json. Each row is a WorldRow: the near and the mid
## level of each model (Parked.MODELS), then its impostor, by the ranges of
## the quality preset.

const PATH := "res://data/world/parked_rows.json"
## The part of the street houses with motorbikes in front (add_houses()).
const HOUSE_SHARE := 0.6
## A parked scooter needs a sidewalk of this width (m): with less, it stands on the asphalt.
const LEAST_WALK := 1.5
## From the middle of a parked vehicle to each axle (m).
const AXLE := 0.6
## The step along a road in the search for a place with room (m).
const SEARCH_M := 0.5
## The other roads count this far from the middle of a row (m): a row has at most
## 20 scooters on a side, about 40 m, and it goes on past the places with no room.
const OTHERS_M := 150.0
## Report 0009, D-0009-30: the ranges of a row on Low (the end of the near, the
## mid, and the far level, m). The motorbikes of the streets of the old center
## made about 100 000 triangles of a frame of the ride on Ba Cu with the ranges
## of World (15, 40, 150): a motorbike has about 24 000 triangles at the near
## level and 7 500 at the mid level. Plan 0036: the mid level ends at 21 m, not
## 25 m: PT-99 had 302 238 triangles at Quang Trung with the rows and the traffic.
## Plan 0023, PT-57: at 20 m a parked scooter still shows its mid level.
const LOW_RANGES := Vector3(5.0, 21.0, 150.0)
## Report 0035, D-0035-05: with the 12 m of Ba Cu, the rows are 7.5 m from the
## middle of the street (17 m before), and their mid level made 105 000 of
## 348 000 triangles of a frame. On Low, the mid level has fewer triangles
## (WorldRow.simpler()), and nearer than LOW_RANGES.x the scooter has all of them.
## Plan 0037, R1 (PT-85, 2026-12-26): 1 900 to 3 700 for each scooter (a half before): from 6 m I see no difference. The near form ends at 5 m,
## not 6 m: I look at the things near the eye from 3 m to 5 m (D-0035-12).
const LOW_MID_SHARE := 0.22

## The rows by id: {"node": WorldRow, "from", "to", "points": the ground point of each scooter}.
var rows: Dictionary = {}


func setup(world: VungTau, path := PATH) -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("ParkedRows: cannot read %s." % path)
		return false
	for entry: Dictionary in parsed.get("rows", []):
		_add_row(world, entry)
	return true


## A row of parked motorbikes (not in a tree yet): the mid level of each
## model in a few surfaces (WorldRow.merge_mid), and on Low the ranges of
## LOW_RANGES (report 0009, D-0009-30) and a simpler mid level (LOW_MID_SHARE).
static func new_row(row_name: String) -> WorldRow:
	var row := WorldRow.new()
	row.name = row_name
	row.merge_mid = true
	row.custom_ranges = {"low": LOW_RANGES}
	row.low_mid_share = LOW_MID_SHARE
	# Plan 0037, R2: their shade comes from simple shapes (SunShade).
	row.shadow = false
	return row


func _add_row(world: VungTau, entry: Dictionary) -> void:
	var road := {}
	if entry.has("at"):
		road = _road_near(world, str(entry.road), Vector2(float(entry.at[0]), float(entry.at[1])))
	else:
		road = _road(world, str(entry.road), str(entry.near))
	if road.is_empty():
		push_error("ParkedRows: the row \"%s\" has no road \"%s\" near \"%s\"." % [entry.id, entry.road, entry.get("near", entry.get("at"))])
		return
	var line: Array[Vector3] = road.line
	var row := new_row("Parked_" + str(entry.id))
	add_child(row)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(entry.get("seed", 1))
	var middle: Vector3 = _frame(line, float(road.at)).point
	var parts := RoadBuilder.carriageway_parts(world.data, world.data.chunk_of(middle.x, middle.z))
	var others := RoadBuilder.carriageways_near(world.data, Vector2(middle.x, middle.z), OTHERS_M, road.road)
	var sides: Array = entry.get("sides", [1])
	var per_side := ceili(float(entry.count) / sides.size())
	var points: Array[Vector3] = []
	var places: Array[Transform3D] = []
	var placed := 0
	for side_value: Variant in sides:
		var side := float(side_value)
		# From the nearest point of the road: half of the row to each way.
		var angles: Array[float] = []
		var length := 0.0
		for i in mini(per_side, int(entry.count) - placed):
			var angle := Parked.pick_angle(rng)
			angles.append(angle)
			length += _along(angle) + float(entry.get("gap", 0.3))
		var start := maxf(float(road.at) - length / 2.0, 0.0)
		var at := start
		var way := 1.0
		for angle: float in angles:
			var step := _along(angle) + float(entry.get("gap", 0.3))
			# Report 0035, audit 4: a row goes on past a place with no room (a junction,
			# a hẻm, a narrow sidewalk), and at the end of the road it goes on at its start.
			while not _has_room(road, others, side, at + way * step / 2.0, step / 2.0):
				at += way * SEARCH_M
				if at >= float(road.length):
					at = start
					way = -1.0
				elif at < 0.0:
					break
			if at < 0.0:
				push_error("ParkedRows: the row \"%s\" has no room for %d scooters." % [entry.id, int(entry.count)])
				break
			var s := at + way * step / 2.0
			at += way * step
			var frame := _frame(line, s)
			var center: Vector3 = frame.point
			var along: Vector3 = frame.along
			var right := along.cross(Vector3.UP).normalized() * side
			# The line of the shop fronts, and the direction to the road.
			var wall := center + right * _wall_out(road.road, side, s, float(entry.get("sidewalk", 3.0)))
			wall.y = world.ground_height(wall.x, wall.z)
			var forward := along if side > 0.0 else -along
			var xform := Parked.transform(wall, forward, -right, angle)
			xform = on_the_floor(world, xform, parts)
			var model_id := Parked.pick_model(rng)
			row.add(model_id, xform, Parked.pick_color(rng, model_id), Parked.pose(rng, model_id))
			points.append(xform.origin)
			places.append(xform)
			placed += 1
	row.build()
	rows[entry.id] = {"node": row, "from": float(entry.get("from", 0)), "to": float(entry.get("to", 24)), "points": points, "places": places}


## The height of the sidewalk that the game draws over the ground at a point: 0 where no sidewalk is. "parts": the roads near the
## point (RoadBuilder.carriageway_parts()). The parked vehicles and the persons of the town stand on it.
static func lift_at(world: VungTau, p: Vector2, parts: Array) -> float:
	var lift := world.data_lots.walk_lift(p) if world != null and world.data_lots != null else -INF
	return lift if lift > -INF else RoadBuilder.walk_lift(p, parts)


## The height of the floor at a point: the ground, or the sidewalk on it.
static func floor_at(world: VungTau, p: Vector3, parts: Array) -> float:
	return (world.ground_height(p.x, p.z) if world != null else 0.0) + lift_at(world, Vector2(p.x, p.z), parts)


## Plan 0040: a vehicle with its two wheels on the floor. With one wheel on the curb, it leans back or forward.
static func on_the_floor(world: VungTau, at: Transform3D, parts: Array) -> Transform3D:
	var front := at * Vector3(0.0, 0.0, AXLE)
	var back := at * Vector3(0.0, 0.0, -AXLE)
	front.y = floor_at(world, front, parts)
	back.y = floor_at(world, back, parts)
	return Transform3D(Basis.looking_at(back - front, Vector3.UP), (front + back) / 2.0)


## The distance of the shop fronts from the line of a road at "s" meters (m).
## Plan 0032, Q14: where the fronts of 2019 leave less than 2 m, the fronts are at
## the narrower sidewalk.
static func _wall_out(road: Dictionary, side: float, s: float, sidewalk: float) -> float:
	var walk := RoadBuilder.walk_width(road, side, s)
	return RoadBuilder.curb(road, side) + walk if walk < RoadBuilder.SIDEWALK_WIDTH else float(road.width) / 2.0 + sidewalk


## True when a parked scooter has room on the sidewalk of a side of a road, from
## "half" m before "s" to "half" m after it: a sidewalk of LEAST_WALK or more,
## that is not on the carriageway of another road.
static func _has_room(road: Dictionary, others: Array, side: float, s: float, half: float) -> bool:
	if s - half < 0.0 or s + half > float(road.length):
		return false
	for at: float in [s - half, s, s + half]:
		if RoadBuilder.walk_width(road.road, side, at) < LEAST_WALK:
			return false
		var frame := _frame(road.line, at)
		var right := (frame.along as Vector3).cross(Vector3.UP).normalized() * side
		var p := (frame.point as Vector3) + right * (RoadBuilder.curb(road.road, side) + RoadBuilder.SIDEWALK_WIDTH / 2.0)
		if RoadBuilder.on_another_road(Vector2(p.x, p.z), others):
			return false
	return true


## Plan 0009, R13: the motorbikes in front of the street houses (StreetHouses):
## HOUSE_SHARE of the houses has one or two, by the id of the lot, at the front
## of the house, on the side of the street.
func add_houses(world: VungTau, street_houses: StreetHouses) -> void:
	var row := new_row("Parked_houses")
	add_child(row)
	var points: Array[Vector3] = []
	var places: Array[Transform3D] = []
	for house: Dictionary in street_houses.houses:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(str(house.id) + "motorbikes")
		if rng.randf() >= HOUSE_SHARE:
			continue
		var front := Vector3(float(house.front[0]), 0.0, float(house.front[1]))
		var out := (front - Vector3(float(house.x), 0.0, float(house.z))).normalized()
		var along := out.cross(Vector3.UP).normalized()
		var count := 2 if rng.randf() < 0.4 and float(house.width) >= 3.6 else 1
		for i in count:
			var offset := 0.0 if count == 1 else (i - 0.5) * 1.1
			var wall := front + along * (offset - 0.35)
			wall.y = world.ground_height(wall.x, wall.z)
			var xform := Parked.transform(wall, along, out, Parked.pick_angle(rng))
			xform = on_the_floor(world, xform, RoadBuilder.carriageway_parts(world.data, world.data.chunk_of(front.x, front.z)))
			var model_id := Parked.pick_model(rng)
			row.add(model_id, xform, Parked.pick_color(rng, model_id), Parked.pose(rng, model_id))
			points.append(xform.origin)
			places.append(xform)
	row.build()
	rows["houses"] = {"node": row, "from": 0.0, "to": 24.0, "points": points, "places": places}


## The length of a parked scooter along the curb, for an angle.
static func _along(angle_deg: float) -> float:
	var a := deg_to_rad(angle_deg)
	return 1.86 * cos(a) + 0.68 * sin(a)


## The road with this name nearest to a landmark: its points, its length, the
## distance along it of the nearest point, and its record.
static func _road(world: VungTau, road_name: String, landmark: String) -> Dictionary:
	var mark := world.data.landmark(landmark)
	if mark.is_empty():
		return {}
	return _road_near(world, road_name, Vector2(mark.position[0], mark.position[1]))


## The road with this name nearest to a point (x, z of the game), as _road().
static func _road_near(world: VungTau, road_name: String, target: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	for road: Dictionary in world.data.roads:
		if road.name != road_name:
			continue
		var line: Array[Vector3] = []
		for p: Array in road.points:
			line.append(Vector3(p[0], p[1], p[2]))
		var s := 0.0
		var nearest := false
		for i in line.size() - 1:
			var a := Vector2(line[i].x, line[i].z)
			var b := Vector2(line[i + 1].x, line[i + 1].z)
			var q := Geometry2D.get_closest_point_to_segment(target, a, b)
			var d := q.distance_to(target)
			if d < best_d:
				best_d = d
				best = {"line": line, "at": s + a.distance_to(q), "road": road}
				nearest = true
			s += a.distance_to(b)
		if nearest:
			best.length = s
	return best


## The point and the direction at a distance along a line (clamped to the ends).
static func _frame(line: Array[Vector3], s: float) -> Dictionary:
	var at := maxf(s, 0.0)
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var seg := Vector2(b.x - a.x, b.z - a.z).length()
		if at <= seg or i == line.size() - 2:
			var t := clampf(at / maxf(seg, 0.001), 0.0, 1.0)
			var along := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
			return {"point": a.lerp(b, t), "along": along}
		at -= seg
	return {"point": line[0], "along": Vector3.RIGHT}


func update_time(minutes: int) -> void:
	var hour := minutes / 60.0
	for row_id: String in rows:
		var entry: Dictionary = rows[row_id]
		(entry.node as Node3D).visible = hour >= float(entry.from) and hour < float(entry.to)
