class_name TaxiGroups
extends Node3D
## Plan 0038, step 3 (R8 to R10): the groups with their bags that wait for a taxi at the curb.
##
## A group stands at a place of data/geo/build/taxi_places.json, where I do not see it come. One of
## its people holds an arm out to the street. After a time the traffic sends a taxi (Traffic.call_taxi()):
## it goes to the curb and stands there, the people walk to its doors and go in, and it drives away. Some of
## the first taxis have guests and go past. Sometimes a second group walks to the same taxi: the first one gets it,
## and the other group goes back and waits. Behind the taxi, the traffic waits or goes around it, with its own rules.
##
## The family of six (R9) talks with the driver first ("taxi.talk.1" to "taxi.talk.6" of
## data/dialogue/hem.json), and the taxi drives away a little lower.
##
## The people are people of the town (TownPeople.guest()): they stop when I stand in their way.

## Somebody says a line at a place: the game shows it when I hear it (Main).
signal said(line_id: String, at: Vector3)

const FILE := "res://data/taxi_groups.json"
const PLACES := "res://data/geo/build/taxi_places.json"
const DAY := 1440.0
const LOOK_S := 2.0
## A group farther from me than this goes (m).
const GO_M := 135.0
## A group beside me does not come where I see it, or nearer than SEEN_M (m).
const SEEN_M := 62.0
const SIGHT_M := 45.0
## Two people of a group stand this far apart (m), and the second group stands this far from the first one.
const APART_M := 0.95
const SECOND_M := 5.0
## The time between two people who go to the taxi, at its door, and for the way in (s).
const NEXT_S := 1.1
const DOOR_S := 0.5
const IN_S := 0.7
## How far a person goes to the middle of the car on the way in, and down (m).
const IN_M := 0.55
const DOWN_M := 0.4
## A door is this far from the side of the car; the rear and the front door from its middle (m).
const DOOR_M := 0.34
const REAR_DOOR := -0.55
const FRONT_DOOR := 0.5
const AWAY_S := 1.4
## With no taxi in this time, the group calls again (s).
const LOST_S := 100.0
## The time between two lines of the talk (s).
const LINE_S := 0.7
const TALK := "taxi.talk.%d"
const LINES := 6
const DRIVER_LINES := [2, 4, 6]
const BAGS := ["res://assets/world/hanh_ly_vali.far.glb", "res://assets/world/hanh_ly_tui.far.glb"]
const BAG_COLORS := [Color("#34506e"), Color("#7c2f2b"), Color("#4b4f52"), Color("#3f5f4c"), Color("#8a6a3a")]
## A bag stands beside its person, on the side of the right hand (m).
const BAG_AT := Vector3(-0.42, 0.0, 0.02)

enum {WAIT, COMES, TALKS, WALK, AWAY}

var places: Array = []
## The groups near me. Each one: {"place", "state", "time", "taxi", "people", "first" (the people of the first group), "second",
## "family", "guests" (the next taxi has guests), "queue", "line"}.
var groups: Array[Dictionary] = []
## The groups that drove away since the start, and the lines of the talk that somebody said.
var driven := 0
var lines: Array[String] = []
var _config := {}
var _world: VungTau
var _people: TownPeople
var _rng := RandomNumberGenerator.new()
var _wait := LOOK_S
var _clock := 0.0
var _rest := {}  # the number of a place -> the time when it can have a group again
var _voice: AudioStreamPlayer3D
var _bags: Array[PackedScene] = []


func setup(world: VungTau, people: TownPeople) -> bool:
	_world = world
	_people = people
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var parsed: Variant = JSON.parse_string(GeoData.read_text(PLACES)) if GeoData.has_file(PLACES) else null
	if not config is Dictionary or not parsed is Dictionary:
		push_error("TaxiGroups: cannot read %s or %s." % [FILE, PLACES])
		return false
	_config = config
	places = parsed.places
	_rng.seed = 38
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 4.0
	_voice.max_distance = 30.0
	add_child(_voice)
	return true


## The part of the places of a kind that have a group at an hour.
func share(kind: String, minute: float) -> float:
	return ShowcasePeople._share((_config.hours as Dictionary).get(kind, []), int(minute))


func _process(delta: float) -> void:
	if _world == null or _world.starting or _world.traffic == null or WebPacks.waiting("people"):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_clock += delta
	for i in range(groups.size() - 1, -1, -1):
		if _step(groups[i], delta, camera):
			_end(groups[i])
			groups.remove_at(i)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_S
	if groups.size() < int((_config.most as Dictionary).get(TownPeople.preset, 1)) and Traffic.LEVELS.get(_world.traffic.level, 0.0) > 0.0:
		_come(camera)


## A new group at one of the places near me, where I do not see it come.
func _come(camera: Camera3D) -> void:
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	var near: Array = _config.near_m
	var some: Array[int] = []
	for i in places.size():
		var at := Vector2(places[i].group[0], places[i].group[2])
		var far := at.distance_to(eye)
		if far < float(near[0]) or far > float(near[1]) or float(_rest.get(i, 0.0)) > _clock:
			continue
		# The same share of the places for the whole hour.
		var roll := float(hash("%d %d %d" % [i, GameState.day, int(_world.traffic.minute / 60.0)]) % 1000) / 1000.0
		if roll < share(places[i].kind, _world.traffic.minute) and not _taken(i):
			some.append(i)
	if some.is_empty():
		return
	var i: int = some[_rng.randi() % some.size()]
	var place: Array = places[i].group
	var at3 := Vector3(place[0], place[1], place[2])
	if at3.distance_to(camera.global_position) < SEEN_M and _people._is_seen(camera, at3):
		return
	start(i, "two" if _rng.randf() < float(_config.two) else "group", _rng.randf() < float(_config.guests))


## Plan 0038, R12: a group of this kind comes to the nearest place where I do not see it come. False when there is none within
## SIGHT_M (m) of me: a family that is farther away is not a sight for me (PT-113, 2026-12-26: it came 73 m from me on Ba Cu).
func come_near(kind: String) -> bool:
	var camera := get_viewport().get_camera_3d()
	var best := -1
	var least := INF
	for i in places.size():
		var at := Vector3(places[i].group[0], places[i].group[1], places[i].group[2])
		var far := at.distance_to(camera.global_position)
		if far >= float(_config.near_m[0]) and far < minf(least, SIGHT_M) and not _taken(i) \
				and not (far < SEEN_M and _people._is_seen(camera, at)):
			best = i
			least = far
	return best >= 0 and start(best, kind)


## The place of a group, and of its taxi when they are in it. INF: it is away.
func place_of(g: Dictionary) -> Vector3:
	var at := _world.traffic.shown_at(g.taxi) if int(g.taxi) >= 0 and int(g.state) == AWAY else Transform3D()
	if at != Transform3D():
		return at.origin
	if g not in groups:
		return Vector3.INF
	var place: Array = places[g.place].group
	return Vector3(place[0], place[1], place[2])


func _taken(place: int) -> bool:
	return groups.any(func(g: Dictionary) -> bool: return g.place == place)


## A group comes to a place: "group", "two" (two groups), or "family". "guests": the first taxi has guests and goes past.
func start(place: int, kind := "group", guests := false) -> bool:
	var room := _people.room_for_group()
	var most: Array = (_config.people as Dictionary).get(TownPeople.preset, [2, 3])
	var count := _rng.randi_range(int(most[0]), int(most[1]))
	var ids: Array = []
	if kind == "family":
		ids = _config.family_of_six
	else:
		var adults: Array = (_config.adults as Array).duplicate()
		for i in count:
			ids.append([_config.child, 1.0] if i == 2 else [adults.pop_at(_rng.randi() % adults.size()), 1.0])
	var seconds: Array = [] if kind != "two" else [[_config.adults[_rng.randi() % 5], 1.0], [_config.adults[_rng.randi() % 5], 1.0]]
	if ids.size() + seconds.size() > room:
		seconds = []
		if ids.size() > room:
			return false
	var g := {"place": place, "state": WAIT, "time": 0.0, "taxi": -1, "people": [], "first": [], "second": [], "family": kind == "family",
			"guests": guests and kind != "family", "queue": [], "line": 0, "call": _rng.randf_range(_config.call_s[0], _config.call_s[1])}
	var at: Array = places[place].group
	var road := Vector2(at[3], at[4])
	var along := Vector2(-road.y, road.x)
	# The heading of the car: the road is on its left.
	along = along if along.dot(Vector2(places[place].car[3], places[place].car[4])) > 0.0 else -along
	var middle := Vector2(at[0], at[2])
	for i in ids.size():
		var row := i / 3
		var in_row := mini(3, ids.size() - row * 3)
		var spot := middle + along * (i % 3 - (in_row - 1) / 2.0) * APART_M - road * row * 0.75
		_add(g, "first", spot, road, ids[i], i)
	for i in seconds.size():
		_add(g, "second", middle - along * (SECOND_M + (i - 0.5) * APART_M), road, seconds[i], i)
	if g.first.is_empty():
		_end(g)
		return false
	groups.append(g)
	return true


func _add(g: Dictionary, part: String, spot: Vector2, road: Vector2, id: Array, number: int) -> void:
	if _is_blocked(spot):
		return
	var p := _people.guest(spot, road.rotated(_rng.randf_range(-0.35, 0.35)), id[0], id[1])
	if p.is_empty():
		return
	g.people.append(p)
	g[part].append(p)
	p.home = spot
	p.road = road
	if number < 2 and float(id[1]) == 1.0:
		_give_bag(p)


func _is_blocked(spot: Vector2) -> bool:
	for outline: PackedVector2Array in _people._outlines(spot, 0.4):
		if Geometry2D.is_point_in_polygon(spot, outline):
			return true
	return _people._things(spot, 2.0).any(func(circle: Array) -> bool:
		return (circle[0] as Vector2).distance_to(spot) < float(circle[1]) + 0.22)


## A bag goes with its person: it stands beside them, and rolls along when they walk.
func _give_bag(p: Dictionary) -> void:
	if _bags.is_empty():
		for path: String in BAGS:
			if ResourceLoader.exists(path):
				_bags.append(load(path))
	if _bags.is_empty():
		return
	var bag: Node3D = _bags[_rng.randi() % _bags.size()].instantiate()
	bag.name = "Bag"
	bag.position = BAG_AT
	bag.rotation.y = _rng.randf_range(-0.3, 0.3)
	var color: Color = BAG_COLORS[_rng.randi() % BAG_COLORS.size()]
	for mesh: MeshInstance3D in bag.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 60.0
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if material != null and material.resource_name == "paint":
				var own := material.duplicate() as BaseMaterial3D
				own.albedo_color = color
				mesh.set_surface_override_material(i, own)
	(p.model as Node3D).add_child(bag)
	p.bag = bag


## One step of a group. True when it goes.
func _step(g: Dictionary, delta: float, camera: Camera3D) -> bool:
	var at: Array = places[g.place].group
	var far := Vector2(at[0], at[2]).distance_to(Vector2(camera.global_position.x, camera.global_position.z))
	if far > GO_M:
		return true
	g.time += delta
	var taxi: WideVehicle = _world.traffic.wide_of(g.taxi) if g.taxi >= 0 else null
	match g.state:
		WAIT:
			_hail(g, _car_comes(at))
			if g.time > float(g.call):
				var car: Array = places[g.place].car
				g.taxi = _world.traffic.call_taxi(int(car[5]), float(car[6]), not g.guests, -camera.global_basis.z,
						"xe_con_nho" if g.family else Traffic.TAXI_KIND)
				g.time = 0.0 if g.taxi >= 0 else float(g.call) - 1.0
				if g.taxi >= 0:
					g.state = COMES
		COMES:
			if taxi == null or g.time > LOST_S:
				_again(g)
				return false
			var car: Array = places[g.place].car
			var gap := taxi.pos.distance_to(Vector2(car[0], car[2]))
			_hail(g, gap < 55.0 and not taxi.halted)
			if g.guests:
				# It has guests: it goes past.
				g.near = minf(float(g.get("near", INF)), gap)
				if gap > float(g.near) + 12.0 and float(g.near) < 20.0:
					g.guests = false
					_again(g)
			elif taxi.halted:
				_hail(g, false)
				_to_the_taxi(g, taxi)
		TALKS:
			if taxi == null:
				_again(g)
				return false
			_talk(g, taxi)
		WALK:
			if taxi == null:
				_again(g)
				return false
			return _go_in(g, taxi, delta)
		AWAY:
			if g.time > AWAY_S and taxi != null and taxi.halted:
				taxi.go_on()
				driven += 1
			# The second group waits for the next taxi.
			if g.time > AWAY_S + 3.0:
				_rest[g.place] = _clock + float(_config.rest_s)
				if g.second.is_empty():
					return true
				g.first = g.second
				g.second = []
				_again(g)
	return false


func _again(g: Dictionary) -> void:
	let_go(_world.traffic, g.taxi)
	g.state = WAIT
	g.time = 0.0
	g.taxi = -1
	g.near = INF
	g.call = _rng.randf_range(_config.call_s[0], _config.call_s[1])
	g.queue = []
	g.line = 0
	for p: Dictionary in g.people:
		if p.has("home") and _people._place_of(p).distance_to(p.home) > 0.4:
			_people.send(p, p.home, p.road)


## True when a car is near on the lane of the place: somebody holds an arm out.
func _car_comes(at: Array) -> bool:
	return _world.traffic.wide_near(Vector2(at[0], at[2]), 45.0).size() > 0


## The first adult of each group calls with one arm: the arm on the side of the traffic, which is the left one.
func _hail(g: Dictionary, on: bool) -> void:
	for part: String in ["first", "second"]:
		if g[part].is_empty():
			continue
		var p: Dictionary = g[part][0]
		var to := 1 if on and bool(p.stand) else 0
		if int(p.get("hand_now", 0)) != to:
			p.hand_now = to
			HandLow.hold(p.model, to, true)


## The place of a door on the side of the curb, and the direction to the car.
func _door(taxi: WideVehicle, along: float) -> Vector2:
	var side := Vector2(-taxi.heading.y, taxi.heading.x)
	return taxi.pos + side * (taxi.size.x / 2.0 + DOOR_M) + taxi.heading * along


func _to_the_taxi(g: Dictionary, taxi: WideVehicle) -> void:
	g.time = 0.0
	var side := Vector2(-taxi.heading.y, taxi.heading.x)
	if g.family and int(g.line) == 0:
		g.state = TALKS
		# The father talks at the window of the front door, and the mother stands beside him.
		_people.send(g.first[0], _door(taxi, FRONT_DOOR) + side * 0.12, -side)
		if g.first.size() > 1:
			_people.send(g.first[1], _door(taxi, FRONT_DOOR - 0.75) + side * 0.25, -side)
		return
	g.state = WALK
	g.queue = g.first.duplicate()
	g.next = 0.0
	# The other group walks to the same taxi too, and comes too late.
	if not g.second.is_empty():
		_people.send(g.second[0], _door(taxi, -taxi.size.z / 2.0 - 0.7) + side * 0.5, taxi.heading, 1.25)
		g.late = 3.5


## The talk of the family with the driver (section 6 of plan 0038).
func _talk(g: Dictionary, taxi: WideVehicle) -> void:
	if not bool(g.first[0].stand) or float(g.time) < float(g.get("next_line", 0.0)):
		if not bool(g.first[0].stand):
			g.next_line = float(g.time) + 0.5
		return
	if int(g.line) >= LINES:
		_to_the_taxi(g, taxi)
		return
	g.line = int(g.line) + 1
	var id := TALK % int(g.line)
	var who: String = Content.line(id).get("speaker", "")
	var at: Vector3 = Vector3(taxi.pos.x, places[g.place].car[1] + 1.1, taxi.pos.y)
	if int(g.line) not in DRIVER_LINES:
		var p: Dictionary = g.first[1 if who == "taxi_mother" and g.first.size() > 1 else 0]
		at = (p.model as Node3D).position + Vector3.UP * 1.5
	_voice.position = at
	_voice.stream = Content.clip_stream(id)
	if _voice.stream != null:
		_voice.play()
	lines.append(id)
	said.emit(id, at)
	g.next_line = float(g.time) + Content.clip_duration(id) + LINE_S


## The people go to the doors, one after the other, and into the car. True never: the state AWAY ends the group.
func _go_in(g: Dictionary, taxi: WideVehicle, delta: float) -> bool:
	var side := Vector2(-taxi.heading.y, taxi.heading.x)
	g.next = float(g.next) - delta
	if float(g.next) <= 0.0 and not g.queue.is_empty():
		var p: Dictionary = g.queue.pop_front()
		var front: bool = p == g.first[0]
		_people.send(p, _door(taxi, FRONT_DOOR if front else REAR_DOOR), -side)
		p.goes = 0.0
		g.next = NEXT_S
	if g.has("late"):
		g.late = float(g.late) - delta
		if float(g.late) < 0.0:
			g.erase("late")
			_people.send(g.second[0], g.second[0].home, g.second[0].road)
	for p: Dictionary in g.first.duplicate():
		if not p.has("goes") or not bool(p.stand):
			continue
		p.goes = float(p.goes) + delta
		var t := (float(p.goes) - DOOR_S) / IN_S
		if t <= 0.0:
			continue
		var model: WorldModel = p.model
		(p.body as AnimatableBody3D).collision_layer = 0
		var door := _people._place_of(p) if not p.has("door") else p.door as Vector2
		p.door = door
		var in_at := door - side * IN_M * smoothstep(0.0, 1.0, minf(t, 1.0))
		model.position = Vector3(in_at.x, float(p.y) - DOWN_M * smoothstep(0.0, 1.0, minf(t, 1.0)), in_at.y)
		if t >= 1.0:
			g.first.erase(p)
			g.people.erase(p)
			_free(p)
	if g.first.is_empty():
		taxi.low = float(_config.family_low_m) if g.family else 0.02
		g.state = AWAY
		g.time = 0.0
	return false


func _free(p: Dictionary) -> void:
	if p.has("bag"):
		(p.bag as Node3D).queue_free()
	for key: String in ["bag", "home", "road", "goes", "door"]:
		p.erase(key)
	_people.leave(p)


func _end(g: Dictionary) -> void:
	for p: Dictionary in g.people:
		_free(p)
	g.people = []
	let_go(_world.traffic if _world != null else null, g.taxi)


## The taxi that a group called does not stop for it any more, or drives away. A taxi that came after its time stood at the curb
## without an end, and the next one could not come to the place (PT-112, 2026-12-29).
static func let_go(traffic: Traffic, id: int) -> void:
	var taxi := traffic.wide_of(id) if traffic != null and id >= 0 else null
	if taxi != null and not taxi.halt.is_empty():
		taxi.go_on()
