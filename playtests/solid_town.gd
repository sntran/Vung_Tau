extends RefCounted
# PT-100 solid_town (plan 0036, R6): I go into the fronts of 20 buildings of the
# town in different places (data/geo/town_streets.json), ten on foot (phases 1
# and 2) and ten on the scooter (phases 3 and 4). At each one I start FROM_M m in front of the
# wall that faces the street, in a place where nothing is between, and go
# straight into it.
# Checks: I come to the front, I stop there, and I do not go through it.
# sizes: 1280x720
# phase: --world=vung_tau --start=ba_cu --start-time=09:30 --quality=low --traffic=off --places=0-4
# phase: --world=vung_tau --start=ba_cu --start-time=09:30 --quality=low --traffic=off --places=5-9
# phase: --world=vung_tau --start=bai_truoc --start-time=09:30 --quality=low --traffic=off --ride --places=0-4
# phase: --world=vung_tau --start=bai_truoc --start-time=09:30 --quality=low --traffic=off --ride --places=5-9

const FILE := "res://data/geo/town_streets.json"
const FROM_M := 5.0
## The two streets with the houses of lots.json are not in this test: it looks at the town.
const NOT := ["ba_cu", "le_loi"]
const COUNT := 5
## My middle stops at least this far in front of the wall of the box (m): the body
## of a person has a radius of 0.3 m, the wheel of the scooter is 0.9 m ahead.
const STOP_WALK := 0.3
const STOP_RIDE := 0.8
## I come at least this near to the wall (m).
const REACH := 2.2
const SEARCH_M := 70.0


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null, "the Vũng Tàu world starts"):
		return
	await d.wait_ground(120.0)
	await d.wait_showcase()
	d.hold_clock()
	d.clear_walkers()
	var riding: bool = d.state().riding
	var done := 0
	var views: Array = JSON.parse_string(FileAccess.get_file_as_string(FILE)).views
	views = views.filter(func(view: Dictionary) -> bool: return not NOT.has(view.id))
	var from := int(GameState.arg_value("places").get_slice("-", 0))
	for view: Dictionary in views.slice(from, from + COUNT):
		var at := Vector2(view.at[0], view.at[1])
		w.town.prepare_at(Vector3(at.x, 0.0, at.y), SEARCH_M + 10.0)
		await d.start_at(Vector3(at.x, 0.0, at.y), 0.0)
		await d.wait_seconds(0.5)
		var front := {}
		# One wall at each place, another one on the scooter.
		var skip := 1 if riding else 0
		for one: Dictionary in _fronts(w, at):
			# The walls near me are solid only: I go there first.
			await d.start_at(one.from, one.yaw)
			await d.wait_frames(6)
			if not _is_free(d, one):
				continue
			if skip > 0:
				skip -= 1
				continue
			front = one
			break
		if not d.expect(not front.is_empty(), "%s: a front with nothing before it" % view.id):
			continue
		done += 1
		await _go_into(d, front, riding, str(view.id))
	d.expect(done >= COUNT, "%d fronts: %d" % [COUNT, done])


## The fronts near the point, the nearest first: the start in the street, the yaw, the middle, and the normal.
static func _fronts(w: VungTau, at: Vector2) -> Array:
	var out: Array = []
	var size := w.data.chunk_size
	for z in range(floori((at.y - SEARCH_M) / size), floori((at.y + SEARCH_M) / size) + 1):
		for x in range(floori((at.x - SEARCH_M) / size), floori((at.x + SEARCH_M) / size) + 1):
			var some: PackedFloat32Array = w.town.fronts.fronts_of("%d_%d" % [x, z])
			for i in range(0, some.size(), TownWalls.FRONT_STRIDE):
				var a := Vector2(some[i], some[i + 1])
				var b := Vector2(some[i + 2], some[i + 3])
				var middle := (a + b) * 0.5
				if a.distance_to(b) < 3.0 or middle.distance_to(at) > SEARCH_M:
					continue
				var normal := Vector2(a.y - b.y, b.x - a.x).normalized()
				var from := middle + normal * FROM_M
				out.append({"middle": middle, "normal": normal, "from": Vector3(from.x, 0.0, from.y),
						"yaw": rad_to_deg(atan2(normal.x, normal.y)), "far": middle.distance_to(at)})
	out.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.far < q.far)
	return out


## True when the first thing on three lines from me to the front is the town.
static func _is_free(d: PlaytestDriver, front: Dictionary) -> bool:
	var player: Player = d.main().player
	var space := player.get_world_3d().direct_space_state
	var side: Vector2 = (front.normal as Vector2).orthogonal()
	var me := player.global_position
	if Vector2(me.x, me.z).distance_to(Vector2(front.from.x, front.from.z)) > 0.5:
		return false
	for y: float in [0.35, 1.0]:
		for s: float in [-0.45, 0.0, 0.45]:
			var from := Vector3(front.from.x + side.x * s, me.y + y, front.from.z + side.y * s)
			var n: Vector2 = front.normal
			var query := PhysicsRayQueryParameters3D.create(from, from - Vector3(n.x, 0.0, n.y) * (FROM_M + 1.0))
			query.exclude = [player.get_rid()]
			var hit := space.intersect_ray(query)
			if hit.is_empty() or str((hit.collider as Node).name) != "TownSolid":
				return false
	# A step of the ground higher than a curb stops the scooter before the wall.
	var last := INF
	for i in roundi((FROM_M - 1.0) / 0.25):
		var at: Vector2 = front.middle + (front.normal as Vector2) * (FROM_M - i * 0.25)
		var down := PhysicsRayQueryParameters3D.create(Vector3(at.x, me.y + 1.5, at.y), Vector3(at.x, me.y - 1.5, at.y))
		down.exclude = [player.get_rid()]
		var floor_hit := space.intersect_ray(down)
		if floor_hit.is_empty() or absf(floor_hit.position.y - last) > 0.12 and last != INF:
			return false
		last = floor_hit.position.y
	return true


func _go_into(d: PlaytestDriver, front: Dictionary, riding: bool, id: String) -> void:
	var player: Player = d.main().player
	var n: Vector2 = front.normal
	var least := [INF]
	var watch := func() -> void:
		var me := player.ride_middle() if riding else player.global_position
		least[0] = minf(least[0], (Vector2(me.x, me.z) - (front.middle as Vector2)).dot(n))
	d.main().get_tree().process_frame.connect(watch)
	if not riding:
		await d.look_at_point(Vector3(front.middle.x, player.global_position.y + Player.EYE_HEIGHT, front.middle.y), 3.0, 40.0)
	await d.hold_stick(Vector2(0, -1), 5.0 if riding else (FROM_M + 2.0) / Player.WALK_SPEED)
	d.main().get_tree().process_frame.disconnect(watch)
	var stop := STOP_RIDE if riding else STOP_WALK
	print("solid_town: %s %s at (%.1f, %.1f): I stop %.2f m before the wall" % [id, "ride" if riding else "walk", front.middle.x, front.middle.y, least[0]])
	d.expect(least[0] >= stop, "%s: I do not go through the front at (%.1f, %.1f): %.2f m before the wall (at least %.1f)" % [
			id, front.middle.x, front.middle.y, least[0], stop])
	d.expect(least[0] <= REACH, "%s: I come to the front at (%.1f, %.1f): %.2f m" % [id, front.middle.x, front.middle.y, least[0]])
	await d.screenshot("%s_%s" % ["ride" if riding else "walk", id])
