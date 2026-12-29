class_name StreetSights
extends Node
## Plan 0038, step 5 (R12 and R13): the rare sights of data/street_sights.json.
##
## Each 3 to 5 minutes of the clock one of them comes near me: a vehicle of the traffic with a load or with persons that no
## other vehicle has, or the family that talks with the driver of a taxi (TaxiGroups). It starts where I do not see it, on a way
## that goes past me (Traffic.call_past()), and it is a vehicle of the traffic with all its rules. There is one at a time, and
## the same one does not come two times in 30 minutes.
##
## The Lens app shows the card of the sight that I look at, and of the last one for a short time after it went past.

const DAY := 1440.0
## The look for a way for a sight costs some time: once in LOOK_S (s), until it has one.
const LOOK_S := 1.5
## A sight is away when it is this far from me and AWAY_MORE_M farther than its nearest place (m), or after this time (s).
## It can start farther than AWAY_M from me.
const AWAY_M := 110.0
const AWAY_MORE_M := 30.0
const LONGEST_S := 150.0
## The Lens app: a sight at most this far (m), in the middle of the view (degrees), and its card stays so long (s).
const LENS_M := 45.0
const LENS_DEG := 28.0
const LENS_STAYS_S := 25.0

var sights: Array = []
## The sight that is near me now: {"id", "vehicle" (its number) or "group", "time", "nearest", "from" (its first place)}, or {}.
var now := {}
## The sights that came since the start: [the id, the minute of the clock, the street, the least distance to me] each.
var came: Array = []
var _config := {}
var _traffic: Traffic
var _groups: TaxiGroups
var _starting := Callable()
var _rng := RandomNumberGenerator.new()
var _next := INF
var _last := INF
var _look := 0.0
## The id of a sight -> the minutes (from the start) when it came.
var _when := {}
var _minutes := 0.0
var _seen := ""
var _seen_s := INF


## "groups": the groups that wait for a taxi, or null. "starting" tells if the world starts still (no sight comes then).
func setup(traffic: Traffic, groups: TaxiGroups, starting := Callable()) -> bool:
	_traffic = traffic
	_groups = groups
	_starting = starting
	_config = Content.sights
	if _config.is_empty():
		return false
	sights = _config.sights
	_rng.randomize()
	_next = _rng.randf_range(_config.every_min[0], _config.every_min[1])
	return true


func _process(delta: float) -> void:
	if _traffic == null or (_starting.is_valid() and _starting.call()) or (_traffic.view != null and not _traffic.view.built):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	# The minutes of the clock since the start. When I sleep or wait, the clock jumps: that time does not count.
	var minute := _traffic.minute
	var step := 0.0 if _last == INF else fposmod(minute - _last, DAY)
	_last = minute
	_minutes += step if step < 30.0 else 0.0
	_seen_s += delta
	if not now.is_empty():
		_watch(camera, delta)
		return
	if _minutes < _next or Traffic.LEVELS.get(_traffic.level, 0.0) <= 0.0:
		return
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_S
	var some := sights.filter(func(one: Dictionary) -> bool: return _minutes - float(_when.get(one.id, -INF)) >= float(_config.again_min))
	if some.is_empty():
		return
	var one: Dictionary = some[_rng.randi() % some.size()]
	if start(one.id):
		_next = _minutes + _rng.randf_range(_config.every_min[0], _config.every_min[1])


## Sends a sight past me now. False when it has no way to me at this moment.
func start(id: String) -> bool:
	var camera := get_viewport().get_camera_3d()
	var one := _of(id)
	if one.is_empty() or camera == null or not now.is_empty():
		return false
	var eye := camera.global_position
	var forward := -camera.global_basis.z
	if one.has("group"):
		if _groups == null or not _groups.come_near(one.group):
			return false
		now = {"id": id, "group": _groups.groups[-1], "time": 0.0, "nearest": INF}
	else:
		var goods := -1
		var with := -1
		if one.has("goods"):
			goods = _row(WideModel.goods_of(one.vehicle), one.goods)
		if one.has("with"):
			with = _row(WideModel.people_of(TrafficView.WITH), one.with)
		if goods < 0 and with < 0:
			return false
		var number := _traffic.call_past(one.vehicle, goods, with, Vector2(eye.x, eye.z), float(_config.near_m), forward)
		if number < 0:
			return false
		now = {"id": id, "vehicle": number, "time": 0.0, "nearest": INF, "from": _traffic.shown_at(number)}
	_when[id] = _minutes
	came.append([id, _traffic.minute, "", INF])
	return true


func _watch(camera: Camera3D, delta: float) -> void:
	now.time += delta
	var at := place()
	if at == Vector3.INF:
		now = {}
		return
	var far := at.distance_to(camera.global_position)
	if far < float(now.nearest):
		now.nearest = far
		came[-1][3] = far
		if now.has("vehicle"):
			came[-1][2] = _traffic.street_of(now.vehicle)
	if far < LENS_M and rad_to_deg((-camera.global_basis.z).angle_to(at + Vector3.UP - camera.global_position)) < LENS_DEG:
		_seen = now.id
		_seen_s = 0.0
	if (far > AWAY_M and far > float(now.nearest) + AWAY_MORE_M) or (float(now.time) > LONGEST_S and far > LENS_M):
		now = {}


## The place of the sight that is near me, or INF.
func place() -> Vector3:
	if now.has("vehicle"):
		var at := _traffic.shown_at(now.vehicle)
		return at.origin if at != Transform3D() else Vector3.INF
	if now.has("group"):
		return _groups.place_of(now.group)
	return Vector3.INF


## The card of the sight that I look at, or of the last one: as KnownPlaces.card(). {} when I saw none.
func lens_card() -> Dictionary:
	if _seen == "" or _seen_s > LENS_STAYS_S:
		return {}
	var lens: Dictionary = _of(_seen).get("lens", {})
	return {"kind": "spot", "id": "sight." + _seen, "line": "", "name": lens.name, "en": lens.name_en,
			"status": "%s: %s" % [lens.phrase_vi, lens.phrase_en], "text": lens.text}


func _of(id: String) -> Dictionary:
	for one: Dictionary in sights:
		if one.id == id:
			return one
	return {}


static func _row(rows: Array, id: String) -> int:
	for i in rows.size():
		if rows[i].name == id:
			return i
	return -1
