class_name TownPeople
extends Node3D
## The people on the streets of the town (plan 0036, step 4, R12): data/town_people.json.
##
## Near the camera, on the streets with open shops, people walk between the shops
## and the road, and some stand in front of a shop. A walker has a way: a line
## beside the road that goes around the trees, the poles, the parked motorbikes, and
## the goods of the shops (make_way()). It comes where I do not see it, or far away,
## and it goes when it is far from me. At the end of its way it turns back. It goes around me
## when I stand in front of it, or stops when it has no room, and its body stops me. Before the mouth of a small street
## it waits until no vehicle comes. The simulation of the people of the showcase
## (ShowcasePeople) is not in use here: a line beside a road needs no more rules.
##
## Plan 0038, R1: some walkers cross the street: their way goes along one sidewalk, straight over the street
## (CrossingWay), and along the other sidewalk. They walk slowly at one speed, and they do not wait for an empty street.
## The traffic goes behind them (Traffic, people_on_road = on_road()).

const FILE := "res://data/town_people.json"
## A person comes at this distance from the camera (m), or nearer (COME_HIDDEN) where I
## do not see it. It goes at GO_M.
const COME := Vector2(26.0, 60.0)
const COME_HIDDEN := 14.0
const COME_SEEN := 48.0
const GO_M := 78.0
## A person at a road looks at the vehicles this far past GO_M (m).
const VEHICLES_M := 40.0
## The time between two new people (s).
const EVERY_S := 0.6
const FIRST_S := 0.15
## A way is at most this long to each side of the point where it starts (m), and at least LEAST_M.
const HALF_M := 40.0
const LEAST_M := 16.0
## The steps of a way along the road, and the columns beside it (m).
const STEP := 1.0
const COLUMN := 0.25
const FIRST := 0.45
const MOST := 3.6
## Half a person and some room (m).
const ROOM := 0.32
## With no lot at its side, the ground beside a road is open to here (m).
const OPEN_M := 1.0
## A way goes over the mouth of a hẻm or of a small street of at most this width (m).
const CROSS_M := 9.0
## A walker starts to go over a road when nobody comes nearer than LOOK_M to its way there
## (m) in the time that it needs and LOOK_S more. After WAIT_S it turns back.
const LOOK_M := 1.3
const LOOK_S := 1.0
const WAIT_S := 8.0
## Plan 0038, R1: a person waits at most this long at the curb of a busy street (s). The way of a person who crosses has
## at most ALONG steps on each sidewalk, and TRIES places to cross are looked at.
const CROSS_WAIT_S := 25.0
const ALONG := 16
const TRIES := 6
## The other sidewalk: a shop there is at most this far from the end of the crossing (m).
const OTHER_M := 14.0
const NO_ID := -10
## Plan 0038, R4: the person who crosses before me is at most LEAD_M away, its way goes LEAD_NEAR_M or nearer to me, and it steps
## on the street BESIDE_M from me.
const LEAD_M := 30.0
const LEAD_NEAR_M := 5.0
const BESIDE_M := 3
## A walker keeps this distance from the walker in front of it, and from me (m).
const BEHIND_M := 1.1
const MEET_M := 2.4
const ASIDE_M := 0.32
## Plan 0038, R11: a scooter needs a way of this width on the sidewalk (m), about RIDE_WISH from the curb, on a street with
## SHOPS_LEAST shops within SHOPS_M.
const RIDE_WIDE := 1.2
const RIDE_WISH := 0.9
const SHOPS_M := 25.0
const SHOPS_LEAST := 2
## A walker steps aside for a scooter that comes on the sidewalk: from this distance (m), to this distance from its line (m).
const LET_PAST_M := 7.0
const LET_PAST_SIDE := 0.95
## Nearer than this in front of the scooter, the walker goes only to the side (m).
const LET_STOP_M := 2.4
const LET_SLACK := 0.06
## The scooter is past when its middle is this far in front of the walker (m).
const LET_BESIDE_M := 1.3
## A walker that comes from behind goes past a scooter that stands, or stops behind it: from this distance (m).
const LET_BEHIND_M := 3.0
## With no free side, it turns back after this time (s), and it goes in front of the scooter with this part of its speed.
const LET_BACK_S := 2.0
## A person who turned back at the curb goes over the line of the scooter in this time (s).
const LET_LEAVES_S := 4.0
## It looks for a free place around it each LET_LOOK_S (s).
const LET_LOOK_S := 0.5
## In a corner, it leaves this gap to the scooter, which goes slowly past it then (m).
const CORNER_GAP := SidewalkRide.SQUEEZE_GAP + 0.02
const LET_AHEAD := 1.25
## A walker that meets me looks for free ground beside me from AROUND_FROM_M, and goes past me at AROUND_M from its middle to
## mine, at most AROUND_MOST from its own line (m). Nearer than AROUND_STOP_M it stops first and then steps aside.
const AROUND_FROM_M := 2.6
const AROUND_M := 0.74
const AROUND_MOST := 1.0
const AROUND_STOP_M := 0.85
## In the street, a person steps aside for me from this distance on (m).
const STREET_FROM_M := 5.0
## After this time in front of me it looks for free ground again (s).
const AROUND_S := 1.5
## It stands in front of me with no free side for this time, then it goes back (s). PT-105, 2027-01-01: a walker stood in front of me
## for more than 38 s, and a high curb was on my other side.
const FACES_S := 3.0
## Nobody walks into my scooter: a person stops this far from it (m), and turns back after RIDE_WAIT_S (s) (PT-100, 2026-12-27: I
## stood before a wall, and a person who walked along the wall pushed my scooter with them, 1.2 m in each second).
const RIDE_GAP := 0.1
const RIDE_WAIT_S := 3.0
## The time to make a way in a frame (µs): it is made in steps. In a long frame it is this part of the frame.
const BUDGET_US := Vector2i(1200, 8000)
const BUDGET_PART := 0.04
const RANGES := {"low": Vector3(5.0, 6.0, 150.0)}
## On Low, a new person comes only when the last frame had ROOM_LEAST triangles less than
## Traffic.LOW_TRIANGLES. With less than ROOM_KEPT left, the farthest person goes, where I
## do not see it or past COME_SEEN. A person far away is 1 500 triangles: the ride of PT-85
## near Bãi Trước had 286 807 with no people, and 304 018 with eleven. ROOM_LEAST is more
## than all the people of Low take, with one near me (26 000): the hẻm of PT-85 gets
## 20 000 more triangles in the first seconds after the start.
const ROOM_LEAST := 30000
const ROOM_KEPT := 8000

static var preset := "low"

## Each person: {"model", "line" (PackedVector2Array), "lifts", "roads" (1 at a point on a road),
## "at" (m), "sign", "speed", "gait", "aside", "y", "stand", "wait" (s, at a road)}.
var people: Array[Dictionary] = []
var data: GeoData
var fronts: TownFronts
var scooters: TownScooters
## The stand-ins of the known places (plan 0036, step 5), or null.
var places: StandIns
var last_us := 0
var slowest_us := 0
var ways_made := 0
## The triangles of the last frame (all the frame). A unit test gives its own.
var frame_triangles := func() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
## Gives the vehicles near a place, [the place, the velocity] each (Traffic.near()).
var vehicles := Callable()
## Gives me on my scooter as one more vehicle: [the place, the velocity, the heading, the size], or [] when I am on foot
## (Traffic.my_ride()).
var my_ride := Callable()
## Gives the scooters on the sidewalk, SidewalkRide.poses_ahead() of each (Traffic.sidewalk_riders()).
var riders := Callable()
var _rides: Array = []
## Gives the wide vehicles near a place, [the place, the velocity, the size] each (Traffic.wide_near()).
var wide := Callable()
## The people who came to the other side of a street since the start.
var crossed := 0
## Plan 0038, R4: true when a person near me started to cross a street because I stood at its curb (lead()).
var led := false

var _world: VungTau
var _config: Dictionary = {}
var _models: Array = []
var _hours: Array = []
var _share := 0.0
var _wait := 0.0
var _next := 0
var _rng := RandomNumberGenerator.new()
var _busy := false
var _slice := 0
var _budget := BUDGET_US.x
var _spare: Dictionary = {}  # model id -> WorldModels that nobody uses
var _number := NO_ID
var _eye := Vector3.INF
var _eye_vel := Vector2.ZERO


func setup(world: VungTau, town_fronts: TownFronts, town_scooters: TownScooters) -> bool:
	_world = world
	fronts = town_fronts
	scooters = town_scooters
	if world != null:
		data = world.data
		vehicles = func() -> Array: return world.traffic.vehicles() if world.traffic != null else []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if not parsed is Dictionary:
		push_error("TownPeople: cannot read %s." % FILE)
		return false
	_config = parsed
	_hours = _config.get("hours", [])
	_rng.seed = 36
	return true


func update_time(minutes: int) -> void:
	_share = ShowcasePeople._share(_hours, minutes)


## The most walkers, or people who stand, now.
func most(kind: String) -> int:
	return roundi(float(_config.get(kind, {}).get(preset, 0)) * _share)


func _process(delta: float) -> void:
	if _world == null or _world.starting or WebPacks.waiting("people"):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var start := Time.get_ticks_usec()
	_budget = clampi(int(delta * 1e6 * BUDGET_PART), BUDGET_US.x, BUDGET_US.y)
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY_S if people.size() * 2 > most("walkers") else FIRST_S
		_come_and_go(camera)
	step(delta, camera.global_position)
	last_us = Time.get_ticks_usec() - start
	slowest_us = maxi(slowest_us, last_us)


## One person far from the camera goes, or a new one comes.
func _come_and_go(camera: Camera3D) -> void:
	var eye := camera.global_position
	var at := Vector2(eye.x, eye.z)
	var walkers := 0
	var standers := 0
	# Plan 0038, R8: the people of a group belong to it (TaxiGroups), and they count.
	var kept := kept_people()
	for i in range(people.size() - 1, -1, -1):
		var p := people[i]
		if p.get("kept", false):
			continue
		var place: Vector3 = (p.model as Node3D).position
		var far := at.distance_to(Vector2(place.x, place.z))
		var count := standers if bool(p.stand) else walkers
		var too_many := count >= (_standers_most(kept) if bool(p.stand) else most("walkers")) and not _is_seen(camera, place)
		if far > GO_M or too_many:
			_free_person(i)
			continue
		if bool(p.stand):
			standers += 1
		else:
			walkers += 1
	var room := _room()
	if room < ROOM_KEPT:
		_free_farthest(camera)
	if room < ROOM_LEAST:
		return
	if walkers < most("walkers"):
		if not _busy:
			_busy = true
			await _add_walker(camera)
			_busy = false
	elif standers < _standers_most(kept):
		_add_stander(camera)


## The number of people who belong to a group.
func kept_people() -> int:
	return people.reduce(func(sum: int, p: Dictionary) -> int: return sum + int(p.get("kept", false)), 0)


## The most people who stand in front of the shops while "kept" people of the groups are there: all of them together are at most
## "stand_most" (plan 0038, section 7).
func _standers_most(kept: int) -> int:
	return clampi(int(_config.get("stand_most", {}).get(preset, 6)) - kept, 0, most("standers"))


## How many people a group can have now.
func room_for_group() -> int:
	return int(_config.get("stand_most", {}).get(preset, 6)) - kept_people() if _room() >= ROOM_LEAST else 0


## A person of a group, who stands at a place and looks to "face", or {}. It stays until leave().
func guest(place: Vector2, face: Vector2, id := "", height := 1.0) -> Dictionary:
	var p := _person(id)
	if p.is_empty():
		return {}
	p.merge({"line": PackedVector2Array([place]), "lifts": PackedFloat32Array([_lift(place)]), "at": 0.0, "sign": 1.0, "speed": 0.0,
			"roads": PackedByteArray(), "hand": false, "on_road": false, "leads": false, "now": 0.0, "aside": 0.0, "stand": true,
			"face": face, "kept": true, "size": height, "wait": 0.0}, true)
	p.erase("outs")
	p.y = _ground(place) + float(p.lifts[0])
	people.append(p)
	_place(p, 0.0)
	(p.model as WorldModel).set_animation_active(true)
	return p


## A person of a group walks to a place, and then stands there and looks to "face".
func send(p: Dictionary, to: Vector2, face: Vector2, speed := 1.1) -> void:
	var from := _place_of(p)
	var long := from.distance_to(to)
	var count := maxi(1, roundi(long / STEP))
	var line := PackedVector2Array()
	var lifts := PackedFloat32Array()
	for i in count + 1:
		line.append(from.lerp(to, float(i) / count))
		lifts.append(_lift(line[-1]))
	var band := WalkerGait.band(p.gait)
	p.merge({"line": line, "lifts": lifts, "roads": PackedByteArray(), "at": 0.0, "sign": 1.0, "speed": clampf(speed, band.x, band.y),
			"step": maxf(long / count, 0.05), "stand": false, "end_face": face}, true)


## A person of a group goes out of the game.
func leave(p: Dictionary) -> void:
	var i := people.find(p)
	if i >= 0:
		_free_person(i)


## The triangles that the last frame left of the budget of Low; on the other presets there is room.
func _room() -> int:
	return Traffic.LOW_TRIANGLES - int(frame_triangles.call()) if preset == "low" else ROOM_LEAST


## The farthest person goes, when I do not see it, or when it is past COME_SEEN.
func _free_farthest(camera: Camera3D) -> void:
	var eye := camera.global_position
	var farthest := -1
	var most_far := 0.0
	for i in people.size():
		if people[i].get("kept", false):
			continue
		var place: Vector3 = (people[i].model as Node3D).position
		var far := Vector2(eye.x, eye.z).distance_to(Vector2(place.x, place.z))
		if far > most_far and (far > COME_SEEN or not _is_seen(camera, place)):
			farthest = i
			most_far = far
	if farthest >= 0:
		_free_person(farthest)


func _free_person(i: int) -> void:
	var p := people[i]
	people.remove_at(i)
	var model: WorldModel = p.model
	model.visible = false
	model.set_animation_active(false)
	HandLow.hold(model, 0)
	model.scale = Vector3.ONE
	for key: String in ["kept", "size", "step", "end_face"]:
		p.erase(key)
	p.hand_now = 0
	p.leads = false
	(p.body as AnimatableBody3D).collision_layer = 0
	# The physics gets a new place one step after the layer. A person who comes again must not have a body at the old place, where I can
	# be now (as Traffic.BODY_PARK).
	model.global_position = Traffic.BODY_PARK
	if not _spare.has(p.id):
		_spare[p.id] = []
	(_spare[p.id] as Array).append(p)


## A person of the next model of the list, or {} when no model has its files.
func _person(id := "", adult := false) -> Dictionary:
	if _models.is_empty():
		_models = ShowcasePeople._with_files(_config.get("models", []))
		if _models.is_empty():
			return {}
	if id == "" or id not in _models:
		id = str(_models[_next % _models.size()])
		_next += 1
		if adult and _is_child(id):
			id = str(_models[_next % _models.size()])
	var list: Array = _spare.get(id, [])
	if not list.is_empty():
		var again: Dictionary = list.pop_back()
		(again.model as Node3D).visible = true
		(again.body as AnimatableBody3D).collision_layer = Layers.MOVING
		return again
	if WorldModel.request(id) > 0 or not WorldModel.is_loaded(id):
		return {}
	var model := WorldModel.make(id)
	if model == null:
		return {}
	add_child(model)
	model.custom_ranges = RANGES
	model.apply_ranges()
	ShowcasePeople._far_no_shadow(model)
	return {"id": id, "model": model, "body": _body(model), "gait": WalkerGait.speeds_of(model.clips())}


## A child of the walkers does not cross a street alone.
func _is_child(id: String) -> bool:
	return id in _config.get("children", [])


static func _body(model: WorldModel) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "Body"
	body.sync_to_physics = false
	body.collision_layer = Layers.MOVING
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = ShowcasePeople.BODY_RADIUS
	capsule.height = ShowcasePeople.BODY_HEIGHT
	shape.shape = capsule
	shape.position = Vector3(0, ShowcasePeople.BODY_HEIGHT / 2.0, 0)
	body.add_child(shape)
	model.add_child(body)
	return body


## True when the camera sees a person at this point.
func _is_seen(camera: Camera3D, place: Vector3) -> bool:
	var head := place + Vector3.UP * 1.5
	if not (camera.is_position_in_frustum(head) or camera.is_position_in_frustum(place)):
		return false
	return _world == null or _world._line_is_open(camera.global_position, head)


## True when a person can come to this point now.
func _can_come(camera: Camera3D, p: Vector2) -> bool:
	var eye := camera.global_position
	var far := p.distance_to(Vector2(eye.x, eye.z))
	if far > COME.y or far < COME_HIDDEN:
		return false
	return far > COME_SEEN or not _is_seen(camera, Vector3(p.x, _ground(p), p.y))


func _ground(p: Vector2) -> float:
	return _world.ground_height(p.x, p.y) if _world != null else 0.0


## An open shop near the camera, or {}.
func _shop(eye: Vector2) -> Dictionary:
	var cells := fronts.cells_near(eye, COME.y)
	for i in mini(8, cells.size()):
		var cell := cells[_rng.randi() % cells.size()]
		if ((Vector2(cell) + Vector2(0.5, 0.5)) * TownWalls.CELL).distance_to(eye) < COME_HIDDEN:
			continue
		if _world != null and _world.showcase != null \
				and _world.showcase.contains((cell.x + 0.5) * TownWalls.CELL, (cell.y + 0.5) * TownWalls.CELL):
			continue
		var some := fronts.lots_of(cell).filter(func(lot: Dictionary) -> bool:
			var rule: Array = TownScooters.AT.get(TownParts.GROUNDS[lot.ground], [])
			return not rule.is_empty() and float(rule[2]) >= 0.5 and float(lot.free) >= 1.0)
		if not some.is_empty():
			return some[_rng.randi() % some.size()]
	return {}


## Plan 0038, R4: I stand at a busy street and do not know how to cross it: a walker near me goes over it first. True when one
## is on its way. When nobody is near, a new walker comes along my sidewalk, from where I do not see it.
func lead(me: Vector2) -> bool:
	for p in people:
		if p.get("leads", false):
			led = led or bool(p.on_road)
			return true
	if _busy:
		return false
	var some := people.filter(func(p: Dictionary) -> bool:
		return not p.stand and not p.on_road and p.has("outs") and not _is_child(p.id) and _place_of(p).distance_to(me) < LEAD_M)
	some.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _place_of(a).distance_squared_to(me) < _place_of(b).distance_squared_to(me))
	for p: Dictionary in some:
		if _go_over(p, me):
			p.leads = true
			return true
	var camera := get_viewport().get_camera_3d()
	var shop := _shop_near(me)
	if camera != null and not shop.is_empty():
		_busy = true
		await _add_walker(camera, shop)
		_busy = false
	return false


## This walker turns over the street BESIDE_M before the point of its way that is the nearest to me. False when it cannot.
func _go_over(p: Dictionary, me: Vector2) -> bool:
	var line: PackedVector2Array = p.line
	var near := 0
	for i in line.size():
		if line[i].distance_squared_to(me) < line[near].distance_squared_to(me):
			near = i
	var here := clampi(roundi(float(p.at)), 0, line.size() - 1)
	if line[near].distance_to(me) > LEAD_NEAR_M:
		return false
	var before := signi(here - near) if here != near else 1
	for off: int in [BESIDE_M, BESIDE_M + 1, BESIDE_M + 2, BESIDE_M - 1]:
		var k := near + before * off
		if k < 1 or k > line.size() - 2 or 1 in (p.roads as PackedByteArray).slice(maxi(k - 1, 0), k + 2):
			continue
		var over := _over_from(line[k], p.outs[k])
		if over.is_empty():
			continue
		var new_line := PackedVector2Array([_place_of(p)])
		var new_roads := PackedByteArray([0])
		var on := signi(k - here)
		for i in range(here + on, k, on) if on != 0 else []:
			new_line.append(line[i])
			new_roads.append(p.roads[i])
		new_line.append_array(over.line)
		new_roads.append_array(over.roads)
		var lifts := PackedFloat32Array()
		for i in new_line.size():
			lifts.append(0.0 if new_roads[i] == 2 else _lift(new_line[i]))
		p.merge({"line": new_line, "roads": new_roads, "lifts": lifts, "at": 0.0, "sign": 1.0, "aside": 0.0, "wait": 0.0, "hand": true}, true)
		p.speed = clampf(float(p.speed), 0.8, 1.1)
		p.erase("outs")
		return true
	return false


func _place_of(p: Dictionary) -> Vector2:
	var place: Vector3 = (p.model as Node3D).position
	return Vector2(place.x, place.z)


## The nearest lot with a front at the street of a place, or {}.
func _shop_near(at: Vector2) -> Dictionary:
	var best := {}
	var far := OTHER_M
	for cell in fronts.cells_near(at, OTHER_M + TownWalls.CELL):
		for lot in fronts.lots_of(cell):
			var d := (lot.middle as Vector2).distance_to(at)
			if d < far and float(lot.free) >= 1.0:
				far = d
				best = lot
	return best


## A new walker, on the way beside the road in front of a lot ("shop": this one).
func _add_walker(camera: Camera3D, shop := {}) -> void:
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	var mine := not shop.is_empty()
	if not mine:
		shop = _shop(eye)
	if shop.is_empty():
		return
	_slice = Time.get_ticks_usec()
	var way: Dictionary = await make_way(shop, _rng.randf_range(0.8, 1.7), true)
	ways_made += 1
	if way.is_empty() or not is_instance_valid(camera) or not is_inside_tree():
		return
	var cross: Dictionary = _config.get("cross", {})
	if not mine and _rng.randf() < float(cross.get("share", 0.0)):
		var over: Dictionary = await make_crossing(way, true)
		if not is_instance_valid(camera) or not is_inside_tree():
			return
		way = over if not over.is_empty() else way
	var crosses: bool = way.get("crosses", false)
	var line: PackedVector2Array = way.line
	# It starts at the first point of its way where it can come.
	var first := _rng.randi() % line.size()
	for k in range(0, line.size(), 4):
		var i := (first + k) % line.size()
		if way.roads[i] != 0 or not _can_come(camera, line[i]) or _near_a_person(line[i], 1.6):
			continue
		var p := _person("", crosses)
		if p.is_empty():
			return
		var speeds: Array = cross.get("speed_m_s", [0.8, 1.1]) if crosses else _config.get("speed_m_s", [0.8, 1.2])
		var band := WalkerGait.band(p.gait)
		p.merge({"line": line, "lifts": way.lifts, "roads": way.roads, "wait": 0.0, "at": float(i), "sign": 1.0 if _rng.randf() < 0.5 else -1.0,
				"speed": clampf(_rng.randf_range(float(speeds[0]), float(speeds[1])), band.x, band.y), "now": 0.0, "aside": 0.0,
				"stand": false, "face": Vector2.ZERO, "hand": crosses and _rng.randf() < float(cross.get("hand", 0.0))}, true)
		p.y = _ground(line[i]) + float(way.lifts[i])
		_number -= 1
		p.merge({"number": _number, "way": Vector2.ZERO, "on_road": false, "leads": false}, true)
		if way.has("outs"):
			p.outs = way.outs
		else:
			p.erase("outs")
		people.append(p)
		_place(p, 0.0)
		(p.model as WorldModel).set_animation_active(true)
		return


func _add_stander(camera: Camera3D) -> void:
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	var shop := _shop(eye)
	if shop.is_empty():
		return
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var out := 1.75 if int(shop.flags) & TownScooters.FLAG_GOODS else 0.7
	if float(shop.free) < out + 0.4:
		return
	var p := (shop.middle as Vector2) + (shop.normal as Vector2) * out + (shop.along as Vector2) * side * _rng.randf_range(0.2, 0.6)
	if not _can_come(camera, p) or _near_a_person(p, 1.2):
		return
	for outline: PackedVector2Array in _outlines(p, 0.5):
		if Geometry2D.is_point_in_polygon(p, outline):
			return
	for circle: Array in _things(p, 3.0):
		if (circle[0] as Vector2).distance_to(p) < float(circle[1]) + ROOM:
			return
	var person := _person()
	if person.is_empty():
		return
	person.merge({"line": PackedVector2Array([p]), "lifts": PackedFloat32Array([_lift(p)]), "at": 0.0, "sign": 1.0, "speed": 0.0,
			"roads": PackedByteArray(), "hand": false, "on_road": false, "leads": false, "now": 0.0, "aside": 0.0, "stand": true, "face": (shop.normal as Vector2).rotated(_rng.randf_range(-0.7, 0.7))}, true)
	person.y = _ground(p) + float(person.lifts[0])
	people.append(person)
	_place(person, 0.0)


func _near_a_person(p: Vector2, radius: float) -> bool:
	for other in people:
		var place: Vector3 = (other.model as Node3D).position
		if Vector2(place.x, place.z).distance_to(p) < radius:
			return true
	return false


# --- The ways ----------------------------------------------------------------

func _lift(p: Vector2) -> float:
	return ParkedRows.lift_at(_world, p, scooters._roads_near(p)) if data != null else 0.0


## The level of a point: the street, or the sidewalk over it, as if each street was flat.
func _level(p: Vector2) -> float:
	return RoadBuilder.walk_lift(p, scooters._roads_near(p))


## The outlines of the buildings near a point: another building can stand in front of a shop.
func _outlines(p: Vector2, radius: float) -> Array:
	if _world == null or _world.town == null:
		return []
	return _world.town.boxes_near(p, radius).map(func(box: Array) -> PackedVector2Array: return box[0])


## The trees and the poles near a point: [the middle, the radius].
func _posts(p: Vector2, radius: float) -> Array:
	var out: Array = []
	if _world != null:
		for entry: Array in _world.trees.all_trees_near(Vector3(p.x, 0.0, p.y), radius):
			out.append([Vector2(entry[0].x, entry[0].z), 0.3])
		if _world.street_poles != null:
			for pole in _world.street_poles.poles_near(p, radius):
				out.append([pole, 0.2])
	return out


## The trees, the poles, and the parked motorbikes near a point: [the middle, the radius].
func _things(p: Vector2, radius: float) -> Array:
	var out := _posts(p, radius)
	for cell in fronts.cells_near(p, radius + TownWalls.CELL):
		out.append_array(scooters.circles_of(cell))
	if places:
		out.append_array(places.things_near(p, radius))
	return out


## A way beside the road in front of a lot, about "wish" m from the asphalt:
## {"line": its points (each about STEP m), "lifts": the height of the sidewalk at each one,
## "roads": 1 at each point on another road}, or {}.
## With "steps", it waits for the next frame each BUDGET_US. "room" is the least distance to a wall and to a thing, and
## "more" has more things in the way: [the middle, the radius] each.
func make_way(shop: Dictionary, wish: float, steps := false, least := ROOM, more: Array = []) -> Dictionary:
	var normal: Vector2 = shop.normal
	var gate := (shop.middle as Vector2) + normal * (float(shop.free) + 0.8)
	var road := data.road_at(gate.x, gate.y)
	if road.is_empty() or str(road.type) in RoadCut.FOOT_TYPES:
		return {}
	var middle := RoadBuilder.carriageway_line(road)
	var half := RoadBuilder.carriageway_half(road)
	# The place of the shop on the line of the road, and its side.
	var dist := PackedFloat32Array([0.0])
	var best := INF
	var from := 0.0
	var side := 1.0
	for i in middle.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(gate, middle[i], middle[i + 1])
		var way := middle[i + 1] - middle[i]
		if q.distance_to(gate) < best:
			best = q.distance_to(gate)
			from = dist[i] + middle[i].distance_to(q)
			side = 1.0 if ((shop.middle as Vector2) - q).dot(Vector2(-way.y, way.x)) > 0.0 else -1.0
		dist.append(dist[i] + way.length())
	var first := maxf(from - HALF_M, 0.5)
	var last := minf(from + HALF_M, dist[-1] - 0.5)
	var count := int((last - first) / STEP) + 1
	if count < int(LEAST_M / STEP):
		return {}
	# For each step: the curb, the direction out of the road, and the room to the wall.
	var curbs := PackedVector2Array()
	var outs := PackedVector2Array()
	var rooms := PackedFloat32Array()
	var part := 0
	for k in count:
		var s := first + k * STEP
		while part < middle.size() - 2 and dist[part + 1] < s:
			part += 1
		var way := (middle[part + 1] - middle[part]).normalized()
		var out := Vector2(-way.y, way.x) * side
		curbs.append(middle[part] + way * (s - dist[part]) + out * half)
		outs.append(out)
		rooms.append(-1.0)
	var walk := RoadBuilder.SIDEWALK_WIDTH if RoadBuilder.curb(road, side) < float(road.width) / 2.0 else OPEN_M
	var center := curbs[clampi(int((from - first) / STEP), 0, count - 1)]
	for cell in fronts.cells_near(center, HALF_M + TownWalls.CELL):
		await _pause(steps)
		for lot in fronts.lots_of(cell):
			if (lot.normal as Vector2).dot(normal) < 0.7:
				continue
			var goods := TownScooters.GOODS_M if int(lot.flags) & TownScooters.FLAG_GOODS else 0.0
			var reach := float(lot.width) / 2.0 + 0.3
			var foot: Vector2 = (lot.middle as Vector2) + (lot.normal as Vector2) * float(lot.free)
			for k in range(maxi(_index(curbs, foot, reach), 0), count):
				var to := foot - curbs[k]
				var ahead := absf(to.dot(outs[k].orthogonal()))
				if ahead > reach:
					break
				if absf(to.dot(outs[k])) < 2.5:
					var room := float(lot.free) + to.dot(outs[k]) - goods - least
					rooms[k] = room if rooms[k] < 0.0 else minf(rooms[k], room)
	# The columns that are free, and the line with the fewest turns through them.
	var columns := int((MOST - FIRST) / COLUMN) + 1
	await _pause(steps)
	var things := _posts(center, HALF_M + 4.0)
	for cell in fronts.cells_near(center, HALF_M + 4.0 + TownWalls.CELL):
		await _pause(steps)
		things.append_array(scooters.circles_of(cell))
	things.append_array(more)
	await _pause(steps)
	var others := _roads_along(curbs)
	await _pause(steps)
	var cost := PackedFloat32Array()
	cost.resize(count * columns)
	for k in count:
		var room := clampf(rooms[k] if rooms[k] >= 0.0 else walk - least, FIRST, MOST)
		for c in columns:
			var off := FIRST + c * COLUMN
			cost[k * columns + c] = absf(off - wish) * 0.5 + (0.0 if off <= room + 0.01 else 40.0)
	for outline: PackedVector2Array in _outlines(center, HALF_M + MOST):
		await _pause(steps)
		var box := Rect2(outline[0], Vector2.ZERO)
		for q in outline:
			box = box.expand(q)
		for k in count:
			if not box.grow(MOST).has_point(curbs[k]):
				continue
			# Also half a step before and after it, and beside each corner: a corner of a house can be between two steps.
			var along := outs[k].orthogonal()
			var looks := PackedFloat32Array([0.0, -STEP / 2.0, STEP / 2.0])
			for corner in outline:
				var ahead := (corner - curbs[k]).dot(along)
				if absf(ahead) < STEP * 0.6:
					looks.append(ahead)
			for c in columns:
				var q := curbs[k] + outs[k] * (FIRST + c * COLUMN)
				for ahead in looks:
					if box.has_point(q + along * ahead) and Geometry2D.is_point_in_polygon(q + along * ahead, outline):
						cost[k * columns + c] += 40.0
						break
	for thing: Array in things:
		await _pause(steps)
		var radius := float(thing[1]) + least
		for k in range(maxi(_index(curbs, thing[0], radius + 0.5), 0), count):
			var to: Vector2 = (thing[0] as Vector2) - curbs[k]
			var ahead := absf(to.dot(outs[k].orthogonal()))
			if ahead > radius + 0.5:
				break
			var off := to.dot(outs[k])
			var reach := sqrt(maxf(radius * radius - maxf(ahead - 0.5, 0.0) ** 2, 0.0))
			for c in columns:
				if absf(FIRST + c * COLUMN - off) < reach:
					cost[k * columns + c] += 40.0
	var crossing := PackedByteArray()
	crossing.resize(count)
	for k in count:
		await _pause(steps)
		var p := curbs[k] + outs[k] * 1.0
		for other: Array in others:
			if Geometry2D.get_closest_point_to_segment(p, other[0], other[1]).distance_to(p) < float(other[3]):
				crossing[k] = 1
				for c in columns:
					cost[k * columns + c] = absf(FIRST + c * COLUMN - wish) * 0.5
				break
	return await _line_of(cost, columns, curbs, outs, crossing, clampi(int((from - first) / STEP), 0, count - 1), steps)


## Plan 0038, R11: the free way of RIDE_WIDE for a scooter on the sidewalk beside a place at the curb. "out" is the direction
## from the road to the houses. The result: a way of make_way() with "things", the things near it: [the middle, the radius]
## each. {} when there is no such way, or when the street has no shops there.
func ride_way(curb: Vector2, out: Vector2) -> Dictionary:
	if fronts == null or data == null:
		return {}
	var shops := 0
	for cell in fronts.cells_near(curb, SHOPS_M):
		for lot in fronts.lots_of(cell):
			var rule: Array = TownScooters.AT.get(TownParts.GROUNDS[lot.ground], [])
			shops += 1 if not rule.is_empty() and float(rule[2]) >= 0.5 and (lot.middle as Vector2).distance_to(curb) < SHOPS_M else 0
	if shops < SHOPS_LEAST:
		return {}
	while _busy:
		await get_tree().process_frame
	_busy = true
	_slice = Time.get_ticks_usec()
	var still: Array = []
	for p in people:
		if bool(p.stand):
			still.append([_place_of(p), 0.3])
	var way: Dictionary = await make_way({"middle": curb + out * 1.6, "normal": -out, "free": 0.0}, RIDE_WISH, true, RIDE_WIDE / 2.0, still)
	_busy = false
	if not way.is_empty():
		still.append_array(_things(curb, HALF_M))
		way["things"] = still
	return way


## The people near a place, for a scooter on the sidewalk: [the place, the velocity] each.
func near(at: Vector2, radius: float) -> Array:
	var out: Array = []
	for p in people:
		var here := _place_of(p)
		if here.distance_squared_to(at) < radius * radius:
			out.append([here, (p.face as Vector2) * float(p.now) if not bool(p.stand) else Vector2.ZERO])
	return out


## The end of a step of make_way(): the next frame, when the step took its time.
func _pause(steps: bool) -> void:
	if not steps or Time.get_ticks_usec() - _slice < _budget or not is_inside_tree():
		return
	await get_tree().process_frame
	_slice = Time.get_ticks_usec()


## The first step of a line of points that is nearer than "reach" m (and one step) to the foot of a point.
static func _index(curbs: PackedVector2Array, p: Vector2, reach: float) -> int:
	var way := (curbs[-1] - curbs[0]).normalized()
	var k := int(((p - curbs[0]).dot(way) - reach) / STEP) - 2
	return k


## The parts of the roads near the steps of a way, but not the road of the way.
func _roads_along(curbs: PackedVector2Array) -> Array:
	var out: Array = []
	var seen := {}
	var box := Rect2(curbs[0], Vector2.ZERO).expand(curbs[-1]).grow(12.0)
	for k in range(0, curbs.size(), 20):
		var chunk := data.chunk_of(curbs[k].x, curbs[k].y)
		if seen.has(chunk):
			continue
		seen[chunk] = true
		for part: Array in RoadBuilder.carriageway_parts(data, chunk):
			if box.intersects(Rect2(part[0], Vector2.ZERO).expand(part[1]).grow(float(part[3]))):
				out.append(part)
	return out


## The line with the least cost through the columns, from the step "start" to each side,
## until a place with no room or a wide road.
func _line_of(cost: PackedFloat32Array, columns: int, curbs: PackedVector2Array, outs: PackedVector2Array,
		crossing: PackedByteArray, start: int, steps: bool) -> Dictionary:
	var count := curbs.size()
	var sums := cost.duplicate()
	var came := PackedInt32Array()
	came.resize(cost.size())
	for k in range(1, count):
		await _pause(steps)
		for c in columns:
			var best := INF
			for from in range(maxi(c - 2, 0), mini(c + 3, columns)):
				var value := sums[(k - 1) * columns + from] + absf(from - c) * 0.6
				if value < best:
					best = value
					came[k * columns + c] = from
			sums[k * columns + c] += best
	var at := 0
	for c in columns:
		if sums[(count - 1) * columns + c] < sums[(count - 1) * columns + at]:
			at = c
	var offs := PackedInt32Array()
	offs.resize(count)
	for k in range(count - 1, -1, -1):
		offs[k] = at
		at = came[k * columns + at]
	var bad := func(k: int) -> bool:
		if cost[k * columns + offs[k]] >= 40.0:
			return true
		if crossing[k] == 0:
			return false
		var wide := 1
		while k + wide < count and crossing[k + wide] == 1:
			wide += 1
		var back := 1
		while k - back >= 0 and crossing[k - back] == 1:
			back += 1
		# With no other side in the way, this is the middle of a street.
		return k + wide >= count or k - back < 0 or (wide + back - 1) * STEP > CROSS_M
	if bad.call(start):
		return {}
	var low := start
	while low > 0 and not bad.call(low - 1):
		low -= 1
	var high := start
	while high < count - 1 and not bad.call(high + 1):
		high += 1
	# The other side of a road can have no room: the way ends before the road then.
	while low < start and crossing[low] == 1:
		low += 1
	while high > start and crossing[high] == 1:
		high -= 1
	if (high - low) * STEP < LEAST_M or crossing[start] == 1:
		return {}
	var line := PackedVector2Array()
	var lifts := PackedFloat32Array()
	for k in range(low, high + 1):
		await _pause(steps)
		var off := 0.0
		var n := 0.0
		for near in range(maxi(k - 1, low), mini(k + 1, high) + 1):
			off += FIRST + offs[near] * COLUMN
			n += 1.0
		# The middle of three steps can be in the corner that the steps go around (PT-101, 2026-12-29: 0.2 m in a house).
		var column := (off / n - FIRST) / COLUMN
		if cost[k * columns + floori(column)] >= 40.0 or cost[k * columns + ceili(column)] >= 40.0:
			off = FIRST + offs[k] * COLUMN
			n = 1.0
		line.append(curbs[k] + outs[k] * (off / n))
		lifts.append(_lift(line[-1]))
	return {"line": line, "lifts": lifts, "roads": crossing.slice(low, high + 1), "outs": outs.slice(low, high + 1)}


## Plan 0038, R1: the way of a person who crosses the street of a way (make_way()): along its sidewalk, over the street
## at one of its places ("at": this place, when it is not less than 0), and along the other sidewalk when shops are there. {} when
## there is no place to cross.
func make_crossing(way: Dictionary, steps := false, at := -1) -> Dictionary:
	var line: PackedVector2Array = way.line
	var roads: PackedByteArray = way.roads
	var outs: PackedVector2Array = way.outs
	for n in TRIES:
		var k: int = at + int([0, 1, -1, 2, -2, 3][n]) if at >= 0 else _rng.randi_range(3, line.size() - 4)
		if k < 1 or k > line.size() - 2 or 1 in roads.slice(maxi(k - 4, 0), k + 5):
			continue
		await _pause(steps)
		var over := _over_from(line[k], outs[k])
		if over.is_empty():
			continue
		await _pause(steps)
		var back := _rng.randf() < 0.5
		var first := line.slice(maxi(k - ALONG, 0), k) if not back else line.slice(k + 1, mini(k + 1 + ALONG, line.size()))
		if back:
			first.reverse()
		var all_line := first.duplicate()
		var all_roads := PackedByteArray()
		all_roads.resize(first.size())
		all_line.append_array(over.line)
		all_roads.append_array(over.roads)
		var end: Vector2 = over.line[-1]
		var shop := _shop_at(end, -outs[k])
		var other: Dictionary = await make_way(shop, 1.2, steps) if not shop.is_empty() else {}
		if not other.is_empty():
			var side := _side_of(other, end)
			all_line.append_array(side)
			all_roads.resize(all_line.size())
		var lifts := PackedFloat32Array()
		for i in all_line.size():
			await _pause(steps)
			lifts.append(0.0 if all_roads[i] == 2 else _lift(all_line[i]))
		return {"line": all_line, "roads": all_roads, "lifts": lifts, "crosses": true}
	return {}


## The way over the street from a point of a sidewalk ("out": away from the street), or {}.
func _over_from(at: Vector2, out: Vector2) -> Dictionary:
	var over := CrossingWay.over(_roads_along(PackedVector2Array([at, at - out * CrossingWay.MOST_M])), at, -out)
	return over if not over.is_empty() and _is_open(over.line) else {}


## The other sidewalk of a crossing: up to ALONG steps of its way, from the point that is the nearest to the end of the crossing.
func _side_of(other: Dictionary, end: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var line: PackedVector2Array = other.line
	var near := 0
	for i in line.size():
		if line[i].distance_squared_to(end) < line[near].distance_squared_to(end):
			near = i
	if line[near].distance_to(end) > 3.0:
		return out
	var up := near + 1 < line.size() - near if _rng.randf() < 0.8 else near + 1 >= line.size() - near
	var some := line.slice(near, mini(near + ALONG, line.size())) if up else line.slice(maxi(near - ALONG, 0), near + 1)
	if not up:
		some.reverse()
	for i in some.size():
		var k := near + i if up else near - i
		if other.roads[k] != 0:
			break
		if i > 0 or some[0].distance_to(end) >= 0.5:
			out.append(some[i])
	return out


## True when no tree, no pole, no parked motorbike, and no house is on a line over a street.
func _is_open(line: PackedVector2Array) -> bool:
	for outline: PackedVector2Array in _outlines(line[-1], 1.0):
		if Geometry2D.is_point_in_polygon(line[-1], outline):
			return false
	var middle := (line[0] + line[-1]) / 2.0
	for thing: Array in _things(middle, line[0].distance_to(line[-1]) / 2.0 + 1.0):
		if Geometry2D.get_closest_point_to_segment(thing[0], line[0], line[-1]).distance_to(thing[0]) < float(thing[1]) + ROOM:
			return false
	return true


## The shop at the end of a crossing: its front looks back over the street. {} when there is none (the beach).
func _shop_at(end: Vector2, to: Vector2) -> Dictionary:
	var best := {}
	var far := OTHER_M
	for cell in fronts.cells_near(end, OTHER_M + TownWalls.CELL):
		for lot in fronts.lots_of(cell):
			if (lot.normal as Vector2).dot(to) > -0.7:
				continue
			var d := (lot.middle as Vector2).distance_to(end)
			if d < far:
				far = d
				best = lot
	return best


## Plan 0038, R2: the people who are on a street now, or step on it now: [the place, the velocity, a number] each.
func on_road(at: Vector2, radius: float) -> Array:
	var out: Array = []
	for p in people:
		if not bool(p.get("on_road", false)):
			continue
		var place: Vector3 = (p.model as Node3D).position
		var here := Vector2(place.x, place.z)
		if here.distance_squared_to(at) < radius * radius:
			out.append([here, (p.way as Vector2) * float(p.now), p.number])
	return out


# --- The walk ----------------------------------------------------------------

## The people walk for "delta" s. "eye" is my place.
func step(delta: float, eye: Vector3) -> void:
	# A camera that jumps to another place is not a scooter.
	var moved := Vector2(eye.x - _eye.x, eye.z - _eye.z) if _eye != Vector3.INF else Vector2.ZERO
	_eye_vel = moved / delta if delta > 0.0 and moved.length() < 25.0 * maxf(delta, 0.1) else Vector2.ZERO
	_eye = eye
	delta = minf(delta, 0.5)
	var movers := []
	_rides = riders.call() if riders.is_valid() else []
	var mine: Array = my_ride.call() if my_ride.is_valid() else []
	for p in people:
		if bool(p.stand):
			continue
		var line: PackedVector2Array = p.line
		var was := [p.at, p.aside, p.get("off", Vector2.ZERO)]
		var place: Vector3 = (p.model as Node3D).position
		var here := Vector2(place.x, place.z)
		var ahead: Vector2 = p.face
		var speed: float = p.speed
		var aside := 0.0
		var me := Vector2(eye.x, eye.z) - here
		for other in people:
			if other == p:
				continue
			var there: Vector3 = (other.model as Node3D).position
			var to := Vector2(there.x, there.z) - here
			var far := to.length()
			if far > MEET_M or to.dot(ahead) <= 0.0 or absf(to.dot(ahead.orthogonal())) > 0.9:
				continue
			if bool(other.stand) or (other.face as Vector2).dot(ahead) < 0.0:
				aside = ASIDE_M
			elif far < BEHIND_M:
				speed = minf(speed, float(other.now) * 0.9)
		if 2 in (p.get("roads", PackedByteArray()) as PackedByteArray):
			speed = _cross(p, here, speed, delta)
		var road := _road_ahead(p)
		if not road.is_empty() and road.size() == 2:
			if movers.is_empty():
				movers = _movers()
			if _is_free(road, movers, (road[0] as Vector2).distance_to(road[1]) / maxf(float(p.speed), 0.3) + LOOK_S):
				p.wait = 0.0
			else:
				speed = 0.0
				p.wait = float(p.get("wait", 0.0)) + delta
				if float(p.wait) > WAIT_S:
					p.wait = 0.0
					_turn_round(p)
		var on_road := bool(p.get("on_road", false))
		if on_road:
			p.erase("pass")
			# In the street it stops only when I am just in front of it.
			if absf(eye.y - place.y) < 3.0 and me.length() < AROUND_STOP_M and me.dot(ahead) > 0.5 * me.length():
				speed = 0.0
		else:
			var around := _around_me(p, here, me, eye.y - place.y, delta)
			speed *= around.y
			p.faces = float(p.get("faces", 0.0)) + delta if around.y == 0.0 else 0.0
			if float(p.faces) > FACES_S:
				p.faces = 0.0
				p.erase("pass")
				_turn_round(p)
			if p.has("pass"):
				aside = around.x
			elif not _rides.is_empty():
				var past := _let_past(p, here, _rides, speed, delta)
				speed *= past
				aside = float(p.aside) if past != 1.0 else aside
			elif p.has("off"):
				p.off = (p.off as Vector2).move_toward(Vector2.ZERO, 0.5 * delta)
				if p.off == Vector2.ZERO:
					p.erase("off")
		if on_road:
			p.aside = CrossingWay.step_aside(here, p.way, float(p.aside), _aside_in_street(p, me, eye.y - place.y), CrossingWay.ASIDE_SPEED * delta,
					_vehicles_near(here, CrossingWay.COMES_M))
		else:
			var goes := move_toward(float(p.aside), aside, 0.5 * delta)
			if not _walks_into(mine, here, ahead.orthogonal() * (float(p.aside) - goes)):
				p.aside = goes
			if _walks_into(mine, here, ahead * speed * delta):
				speed = 0.0
				p.stops = float(p.get("stops", 0.0)) + delta
				if float(p.stops) > RIDE_WAIT_S:
					p.stops = 0.0
					_turn_round(p)
			else:
				p.stops = 0.0
		p.now = speed
		var at := float(p.at) + float(p.sign) * speed * delta / float(p.get("step", STEP))
		if at <= 0.0 or at >= line.size() - 1:
			at = clampf(at, 0.0, line.size() - 1)
			if p.get("kept", false):
				p.merge({"line": PackedVector2Array([line[-1]]), "lifts": PackedFloat32Array([p.lifts[-1]]), "at": 0.0, "now": 0.0,
						"stand": true, "aside": 0.0, "face": p.end_face}, true)
				_place(p, 0.0)
				continue
			# A person who stands at the end of its way and looks back already does not turn round again in each frame (PT-112, 2026-12-29:
			# it did so for 35 s while a scooter waited for it).
			if at <= 0.0 and float(p.sign) < 0.0 or at > 0.0 and float(p.sign) > 0.0:
				_turn_round(p)
		p.at = at
		_place(p, delta)
		if _rides.any(func(ride: Array) -> bool: return _goes_into(ride[0], here, _place_of(p))):
			p.at = was[0]
			p.aside = was[1]
			p.off = was[2]
			p.now = 0.0
			_place(p, 0.0001)


## True when a scooter on the sidewalk comes between a person and the street ("to": the end of its way on the sidewalk). PT-112,
## 2026-12-29 (day 66): a person had stepped aside for a scooter, and then went to the street through it. One who is beside the way of the
## scooter, and goes away from it, does not wait for it (day 82: the two waited for each other).
func _is_ridden(here: Vector2, to: Vector2) -> bool:
	return _rides.any(func(ride: Array) -> bool:
		var now := minf(_gap_beside(ride, here), SidewalkRide.PERSON_GAP)
		for k in range(1, 6):
			if _gap_beside(ride, here.lerp(to, k / 5.0)) < now - 0.05:
				return true
		return false)


## True when a step takes a person into a scooter on the sidewalk, or too near to it. "pose" is the scooter now: [its place, its heading].
static func _goes_into(pose: Array, from: Vector2, to: Vector2) -> bool:
	if (pose[0] as Vector2).distance_squared_to(to) > 4.0:
		return false
	var gap := SidewalkRide.circle_gap(pose[0], pose[1], to, SidewalkRide.PERSON_RADIUS)
	return gap < 0.0 and gap < SidewalkRide.circle_gap(pose[0], pose[1], from, SidewalkRide.PERSON_RADIUS) - 0.001


## Plan 0038, R1: the speed of a person whose way goes over a street: at the curb it waits only for a wide vehicle that comes, or
## for the scooter just in front of it. In the street it keeps its speed, and stops only for a wide vehicle that cannot stop.
func _cross(p: Dictionary, here: Vector2, speed: float, delta: float) -> float:
	var on := float(p.sign)
	var line: PackedVector2Array = p.line
	var roads: PackedByteArray = p.roads
	var i := clampi(int(p.at), 0, line.size() - 2)
	p.way = (line[i + 1] - line[i]).normalized() * on
	var in_road := roads[i] == 2 and roads[i + 1] == 2
	if bool(p.get("hand", false)):
		_hold_hand(p, in_road, roads, i, on)
	if in_road:
		var was_on := bool(p.get("on_road", false))
		p.on_road = true
		p.wait = 0.0
		# The street is no place to stop for another walker.
		speed = float(p.speed)
		if wide.is_valid() and CrossingWay.must_stop(here, p.way, wide.call(here, VEHICLES_M)):
			speed = 0.0
		var near_it := _vehicles_near(here, CrossingWay.AROUND_M + 3.0)
		var around := CrossingWay.around(here, p.way, float(p.aside), near_it)
		p.around = around[0]
		if around[1] or CrossingWay.steps_into(here, p.way, speed * delta, near_it):
			speed = 0.0
		elif speed > 0.0 and was_on and float(p.now) == 0.0 and float(p.get("goes_on", 0.0)) < CrossingWay.GO_ON_MOST_S \
				and (CrossingWay.comes_before_me(here, p.way, speed, _my_ride()) or not CrossingWay.may_go_on(here, p.way, speed, _vehicles_near(here, CrossingWay.COMES_M))):
			p.goes_on = float(p.get("goes_on", 0.0)) + delta
			return 0.0
		p.goes_on = 0.0
		return speed
	var was: bool = p.get("on_road", false)
	var road := _road_ahead(p)
	if road.size() != 3:
		if was:
			p.around = 0.0
			p.on_road = false
			crossed += 1
		return speed
	var movers := _vehicles_near(here, VEHICLES_M)
	var some: Array = wide.call(here, VEHICLES_M) if wide.is_valid() else []
	if was or CrossingWay.may_start(road, float(p.speed), some, movers) and not CrossingWay.comes_before_me(road[0], p.way, float(p.speed), _my_ride()) \
			and not _is_ridden(here, here + (p.way as Vector2) * maxf(((road[0] as Vector2) - here).dot(p.way), 0.0)):
		p.on_road = true
		# At once: lead() looks only while the street is busy (PT-109, 2026-12-27: in 3 of 50 runs a person crossed before me, and the
		# game went on to wait for one).
		led = led or bool(p.get("leads", false))
		p.wait = 0.0
		return float(p.speed)
	p.wait = float(p.get("wait", 0.0)) + delta
	if float(p.wait) > CROSS_WAIT_S:
		p.wait = 0.0
		_turn_round(p)
		# It goes away: another one can cross before me.
		p.leads = false
	return 0.0


func _my_ride() -> Array:
	return my_ride.call() if my_ride.is_valid() else []


## The vehicles near a place, and me on my scooter (PT-99, 2026-12-27: a person who crossed Ba Cu walked into the side of my
## scooter, because it looked at the traffic only).
func _vehicles_near(here: Vector2, radius: float) -> Array:
	var out: Array = vehicles.call(here, radius) if vehicles.is_valid() else []
	var mine := _my_ride()
	if not mine.is_empty() and (mine[0] as Vector2).distance_to(here) < radius:
		out.append(mine)
	return out


## The vehicles of the near half of a street come from the left, and those of the other half from the right.
func _hold_hand(p: Dictionary, in_road: bool, roads: PackedByteArray, i: int, on: float) -> void:
	var to := 0
	if in_road:
		var first := roads.find(2)
		var last := roads.rfind(2)
		var part := (float(p.at) - first) / maxf(last - first, 1.0)
		to = 1 if (part if on > 0.0 else 1.0 - part) < 0.5 else -1
	if to != int(p.get("hand_now", 0)):
		p.hand_now = to
		HandLow.hold(p.model, to)


## How far to the side of its line a person in the street goes (m): around the vehicles that stand there, and around me when I
## come toward it or stand in its way. "me" is my place from its place.
func _aside_in_street(p: Dictionary, me: Vector2, high: float) -> float:
	var goes := float(p.get("around", 0.0))
	var way: Vector2 = p.way
	if absf(high) >= 3.0 or me.length() > STREET_FROM_M or me.dot(way) < -0.3:
		p.erase("street_side")
		return goes
	var side := me.dot(Vector2(-way.y, way.x)) + float(p.aside)
	if not p.has("street_side"):
		if absf(side - goes) >= AROUND_M:
			return goes
		p.street_side = -1.0 if side - goes > 0.1 else 1.0
	return side + float(p.street_side) * (AROUND_M + 0.06)


## True when a step takes a person into my scooter ("mine", see my_ride), or nearer than RIDE_GAP to it.
static func _walks_into(mine: Array, here: Vector2, step_m: Vector2) -> bool:
	if mine.is_empty() or (mine[0] as Vector2).distance_to(here) > 3.0:
		return false
	var size := Vector2((mine[3] as Vector3).x, (mine[3] as Vector3).z)
	var body := Vector2.ONE * 2.0 * ShowcasePeople.BODY_RADIUS
	var then := WideVehicle.box_gap(mine[0], mine[2], size, here + step_m, mine[2], body)
	return then < RIDE_GAP and then < WideVehicle.box_gap(mine[0], mine[2], size, here, mine[2], body)


## A walker does not stand face to face with me: it steps to a side where the ground is free, the right side first, and
## goes past me. With no free side it stops in front of me. "me" is my place from its place.
## Returns x: its distance from its line, y: the part of its speed.
func _around_me(p: Dictionary, here: Vector2, me: Vector2, high: float, delta: float) -> Vector2:
	var ahead: Vector2 = p.face
	var right := Vector2(-ahead.y, ahead.x)
	var side := me.dot(right)
	var front := me.dot(ahead)
	if absf(high) >= 3.0 or me.length() > AROUND_FROM_M or front < -0.4 or ahead == Vector2.ZERO:
		p.erase("pass")
		return Vector2(0.0, 1.0)
	if not p.has("pass"):
		if absf(side) >= AROUND_M - 0.1:
			return Vector2(0.0, 1.0)
		var line_side := side + float(p.aside)
		var ways := [line_side + AROUND_M, line_side - AROUND_M]
		if absf(ways[1]) < absf(ways[0]) - 0.3:
			ways.reverse()
		for way: float in ways:
			if absf(way) <= AROUND_MOST and _is_free_ground(here + right * (way - float(p.aside)) + ahead * maxf(front, 0.0), p):
				p.pass = way
				p.pass_s = 0.0
				break
		if not p.has("pass"):
			return Vector2(0.0, 0.0 if front > 0.3 and me.length() < BEHIND_M + 0.6 else 1.0)
	if absf(side) >= AROUND_M - 0.12 or front <= 0.0:
		return Vector2(p.pass, 1.0)
	p.pass_s = float(p.pass_s) + delta
	if float(p.pass_s) > AROUND_S:
		p.erase("pass")
		return Vector2(p.aside, 0.0)
	return Vector2(p.pass, 0.0 if me.length() < AROUND_STOP_M else 0.4)


## Plan 0038, R11: a walker lets a scooter on the sidewalk go past. It steps away from the line of the scooter ("off", a move on
## the ground, because its way can also go across this line), to the side that is free. Near the scooter it does not go into its
## line. With no free side, it goes away on its own way, or turns back first. The result: the part of its speed (1: no scooter).
## "speed" is its speed with no scooter: 0 at the curb while the street is full. There it does not go away on its own way. PT-112, 2026-12-31:
## such a person and a scooter waited for each other for 23 s. Now it goes back over the sidewalk, in front of the scooter.
func _let_past(p: Dictionary, here: Vector2, rides: Array, speed: float, delta: float) -> float:
	var step := 0.5 * delta
	p.leaves = maxf(float(p.get("leaves", 0.0)) - delta, 0.0)
	for ride: Array in rides:
		# Its pose beside the walker, and the least gap on its way: it has curves, up to the sidewalk and down.
		var near := 0
		var far := INF
		var least := INF
		for k in ride.size():
			var d := (ride[k][0] as Vector2).distance_squared_to(here)
			if d < far:
				far = d
				near = k
			if d < 9.0:
				least = minf(least, SidewalkRide.circle_gap(ride[k][0], ride[k][1], here, SidewalkRide.PERSON_RADIUS))
		var heading: Vector2 = ride[near][1]
		var right := Vector2(-heading.y, heading.x)
		var to := here - (ride[near][0] as Vector2)
		var ahead := to.dot(heading) + near * SidewalkRide.AHEAD_STEP
		var side := to.dot(right)
		var way := (p.face as Vector2)
		var behind := ahead < -LET_BESIDE_M
		if ahead > LET_PAST_M or absf(side) > LET_PAST_SIDE + 0.5 or behind and (ahead < -LET_BEHIND_M or way.dot(heading) < 0.3):
			continue
		# The scooter goes on when no person is nearer than PERSON_GAP to its way.
		var need := maxf(LET_PAST_SIDE - absf(side), SidewalkRide.PERSON_GAP + LET_SLACK - least)
		if need <= 0.0:
			p.no_side = 0.0
			return 0.0 if not behind and way.dot(right) * side < -0.1 * absf(side) else 0.6
		var mine := 1.0 if side >= 0.0 else -1.0
		var off: Vector2 = p.get("off", Vector2.ZERO)
		if not behind:
			# It keeps the place that it goes to: in a turn of the scooter, the side changed from step to step, and the person stood.
			var goal: Array = p.get("goal", [])
			if goal.is_empty() or _gap_beside(ride, goal[0]) < float(goal[1]) - 0.01 or not _is_free_ground(goal[0], p, goal[2]):
				goal = _goal_beside(p, here, ride, [right * mine * need, -right * mine * (absf(side) + LET_PAST_SIDE)], delta)
			if not goal.is_empty():
				p.goal = goal
				p.off = off + ((goal[0] as Vector2) - here).limit_length(step)
				return 0.15 if ahead > LET_STOP_M else 0.0
			p.erase("goal")
			if speed > 0.0 and (way.dot(heading) > 0.3 and ahead > 0.0 or way.dot(right) * side > 0.3 * absf(side) or float(p.leaves) > 0.0):
				p.no_side = 0.0
				return LET_AHEAD
			p.no_side = float(p.get("no_side", 0.0)) + delta
			if float(p.no_side) > LET_BACK_S:
				p.no_side = 0.0
				_turn_round(p)
				if speed == 0.0:
					p.leaves = LET_LEAVES_S
					p.wait = 0.0
					p.leads = false
			return 0.0
		for move: float in [mine * need, -mine * (absf(side) + LET_PAST_SIDE)]:
			if (off + right * move).length() <= AROUND_MOST + 0.3 and _is_free_ground(here + right * move, p):
				p.off = off + right * clampf(move, -step, step)
				return 1.0 if ahead < -LET_BESIDE_M - 0.6 else 0.0
		return 0.0 if ahead > -LET_BESIDE_M - 0.6 else 1.0
	p.erase("goal")
	p.no_side = 0.0
	p.off = (p.get("off", Vector2.ZERO) as Vector2).move_toward(Vector2.ZERO, step)
	return 1.0


## True when a straight step to a place goes through the scooter as it is now (and not only over its way).
static func _goes_through(pose: Array, here: Vector2, to: Vector2) -> bool:
	for k in range(1, 6):
		if SidewalkRide.circle_gap(pose[0], pose[1], here.lerp(to, k / 5.0), SidewalkRide.PERSON_RADIUS) < 0.0:
			return true
	return false


## The least gap of a person at a place to the way of a scooter: its poses (SidewalkRide.poses_ahead()), INF when it is far.
static func _gap_beside(ride: Array, at: Vector2) -> float:
	var least := INF
	for pose: Array in ride:
		if (pose[0] as Vector2).distance_squared_to(at) < 9.0:
			least = minf(least, SidewalkRide.circle_gap(pose[0], pose[1], at, SidewalkRide.PERSON_RADIUS))
	return least


## The place where a person lets a scooter past: [the place, its gap to the way of the scooter, the least distance to a thing], or [].
## First at one of its sides ("moves"), then any place near it. A person who found none for LET_BACK_S, between two walls or at the end
## of its way, takes a place close to a thing, and the scooter goes slowly past it (SidewalkRide.SQUEEZE_AFTER_S).
func _goal_beside(p: Dictionary, here: Vector2, ride: Array, moves: Array, delta: float) -> Array:
	var full := SidewalkRide.PERSON_GAP + LET_SLACK
	var off: Vector2 = p.get("off", Vector2.ZERO)
	for move: Vector2 in moves:
		if (off + move).length() <= AROUND_MOST + 0.3 and _gap_beside(ride, here + move) >= full - 0.01 and _is_free_ground(here + move, p) \
				and not _goes_through(ride[0], here, here + move):
			return [here + move, full, 0.2]
	p.looks = float(p.get("looks", 0.0)) - delta
	if float(p.looks) > 0.0:
		return []
	p.looks = LET_LOOK_S
	var some := [[full, 0.2]]
	if float(p.get("no_side", 0.0)) > LET_BACK_S - LET_LOOK_S:
		some.append([CORNER_GAP, 0.0])
	for rule: Array in some:
		for far in range(1, 10):
			for turn in 16:
				var move := Vector2.from_angle(turn * TAU / 16.0) * far * 0.15
				if (off + move).length() <= AROUND_MOST + 0.3 and _gap_beside(ride, here + move) >= float(rule[0]) \
						and _is_free_ground(here + move, p, rule[1]) and not _goes_through(ride[0], here, here + move):
					return [here + move, rule[0], rule[1]]
	return []


## The point of its way that gives the sidewalk on which a person walks. A person at the far curb is between the last point in the street and the
## first one on the sidewalk: the sidewalk counts.
static func _walks_at(p: Dictionary) -> Vector2:
	var i := clampi(int(p.at), 0, p.line.size() - 1)
	var roads: PackedByteArray = p.get("roads", PackedByteArray())
	return p.line[i + 1 if i + 1 < roads.size() and roads[i] == 2 and roads[i + 1] != 2 else i]


## True when a person can stand at a point: on the same sidewalk, with no house, tree, pole, motorbike, or other person. "room" is the
## least distance to a thing (m).
func _is_free_ground(at: Vector2, p: Dictionary, room := 0.2) -> bool:
	# Not the height that the game draws (_lift()): it changes along a sidewalk, and it takes 50 microseconds (PT-109 in CI, 2027-01-02).
	if data != null and absf(_level(at) - _level(_walks_at(p))) > 0.03:
		return false
	for outline: PackedVector2Array in _outlines(at, 0.4):
		if Geometry2D.is_point_in_polygon(at, outline):
			return false
	if fronts != null:
		for circle: Array in _things(at, 1.5):
			if (circle[0] as Vector2).distance_to(at) < float(circle[1]) + room:
				return false
	for other in people:
		var place: Vector3 = (other.model as Node3D).position
		if other != p and Vector2(place.x, place.z).distance_to(at) < 0.45:
			return false
	return true


## The road that a walker is at now: [its first point, its last point] on the way, or [].
## On the road, it goes on. For a street that it crosses (R1), the list has a third entry.
static func _road_ahead(p: Dictionary) -> Array:
	var roads: PackedByteArray = p.get("roads", PackedByteArray())
	var line: PackedVector2Array = p.line
	var on := 1 if float(p.sign) > 0.0 else -1
	var here := int(p.at) if on > 0 else ceili(float(p.at))
	var next := here + on
	if roads.is_empty() or next < 0 or next >= roads.size() or roads[here] != 0 or roads[next] == 0:
		return []
	var last := next
	while last + on >= 0 and last + on < roads.size() and roads[last + on] == roads[next]:
		last += on
	return [line[next], line[last]] if roads[next] == 1 else [line[next], line[last], true]


## Me and the vehicles: [the place, the velocity].
func _movers() -> Array:
	var out := [[Vector2(_eye.x, _eye.z), _eye_vel]]
	if vehicles.is_valid():
		out.append_array(vehicles.call(Vector2(_eye.x, _eye.z), GO_M + VEHICLES_M))
	return out


## True when nobody comes to a road (_road_ahead()) in this time (s).
static func _is_free(road: Array, movers: Array, time: float) -> bool:
	for m: Array in movers:
		var from: Vector2 = m[0]
		var near := Geometry2D.get_closest_points_between_segments(from, from + (m[1] as Vector2) * time, road[0], road[1])
		if near[0].distance_to(near[1]) < LOOK_M:
			return false
	return true


## It turns round where it stands: its line is then on its other side.
static func _turn_round(p: Dictionary) -> void:
	p.sign = -float(p.sign)
	p.aside = -float(p.aside)


## Puts the model of a person at its place, with its clip.
func _place(p: Dictionary, delta: float) -> void:
	var line: PackedVector2Array = p.line
	var model: WorldModel = p.model
	var i := mini(int(p.at), maxi(line.size() - 2, 0))
	var at := line[i]
	var lift: float = p.lifts[i]
	if line.size() > 1:
		var t := float(p.at) - i
		at = line[i].lerp(line[i + 1], t)
		lift = lerpf(lift, p.lifts[i + 1], t)
		var way := (line[i + 1] - line[i]).normalized() * float(p.sign)
		var face: Vector2 = p.face
		p.face = way if face == Vector2.ZERO or delta == 0.0 \
				else face.rotated(clampf(face.angle_to(way), -4.0 * delta, 4.0 * delta))
		at += Vector2(-way.y, way.x) * float(p.aside) + (p.get("off", Vector2.ZERO) as Vector2)
	var goal := _ground(at) + lift + 0.02
	p.y = goal if delta == 0.0 else move_toward(float(p.y), goal, delta * 1.2)
	var front := Vector3(p.face.x, 0.0, p.face.y)
	model.transform = Transform3D(Basis.looking_at(-front, Vector3.UP) * Basis.from_scale(Vector3.ONE * float(p.get("size", 1.0))),
			Vector3(at.x, p.y, at.y))
	var gait: Dictionary = p.gait
	if gait.is_empty():
		return
	var choice := WalkerGait.choose(float(p.now), gait) if not bool(p.stand) and (float(p.now) > 0.05 or delta == 0.0) \
			else {"clip": WalkerGait.IDLE, "scale": 1.0}
	if delta == 0.0 and not bool(p.stand):
		choice = WalkerGait.choose(float(p.speed), gait)
	var still := str(choice.clip) == WalkerGait.IDLE and not model.has_clip(WalkerGait.IDLE)
	if bool(p.get("still", false)) != still:
		p.still = still
		model.set_animation_active(not still)
	if not still:
		model.play_clip(str(choice.clip), float(choice.scale), WalkerGait.BLEND_S, _rng.randf())
