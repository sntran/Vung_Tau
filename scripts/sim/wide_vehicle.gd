class_name WideVehicle
extends RefCounted
## One wide vehicle of the traffic (plan 0037, R15): a car, a truck, a van, or a three-wheeler. It does
## not use the rules of boids. It goes along its way as on a rail: the lanes and the turns of WideWays,
## where its box stays on the road.
##
## The two axles go along the line of the way, and the box is around the line between them, as in
## tools/city/wide_turns.py. drive() is one step: the vehicle looks at the bodies near it (the other
## vehicles and me), and it
## - slows down for a turn, and behind a slower body, and stops before a body that is in its way;
## - goes around a slower body at its left when its half of the road, or the other half, is free;
## - does not go on when its box would touch a body.
##
## Junctions: where the ways of wide vehicles meet, its way through the junction is a zone. It goes into a
## zone only when it has it: when no other wide vehicle has a zone that its way comes near, and when there
## is room for it behind the zone. So no wide vehicle stands in a junction, and two of them do not wait for
## each other. The others stop before a zone that another one has.
## A body is [its place, its heading, its size (Vector2: width and length), its velocity, its id].

## The way is ready this far ahead of the rear axle, and stays this far behind it (m).
const AHEAD_M := 50.0
const BEHIND_M := 12.0
const STEP_M := 1.0
const TURN_M := 13.0
const PAST_CHANCE := 0.2
const START_M := 6.0
## It looks this far along its way for a body (m), and along the other half of the road.
const LOOK_M := 24.0
const LOOK_PAST_M := 70.0
## The acceleration to the side in a turn, the speed up, the usual slowing, and the brake (m/s²).
const SIDE_ACCEL := 1.8
const SPEED_UP := 2.0
const SLOW_DOWN := 2.5
const BRAKE := 6.5
const TURN_LEAST := 1.8
## The free room at each side of its box (m), and before it when it stops: before a vehicle, and before me.
const ROOM := 0.2
const ROOM_ME := 0.4
const STOP_GAP := 1.0
const STOP_ME := 2.0
## Behind a parked vehicle that it cannot go around now it stops this far before it: nearer, it has no room to turn out (m).
const STOP_PARKED := 6.0
## It goes to the side at most this fast (m/s), and at most this part of its speed.
const SHIFT_SPEED := 1.0
const SHIFT_PART := 0.22
## It passes a body that has at most this part of its speed, after it followed it this long (s), with this gap (m).
const PASS_PART := 0.7
const PASS_WAIT_S := 1.0
## Behind a parked vehicle it waits so long for the two-wheelers that go its way (s).
const PUSH_OUT_S := 2.0
## Behind a parked one for this time (s), it also goes out slowly before the two-wheelers that come, when they are farther
## than PUSH_COME_M from its front (m): they go around it, as on a street of the town.
const PUSH_COME_S := 3.0
const PUSH_COME_M := 5.0
## It goes around a parked vehicle that is at most this far before its front (m). A vehicle with this speed goes on (m/s).
const PARKED_M := 14.0
const GOES_ON := 1.0
## Its speed in its junction when a body crosses just before it (m/s), and the times at which it looks (s).
const ROLL_ON_MS := 2.5
const ROLL_ON_S := [0.35, 0.7]
const PASS_GAP := 0.6
const PASS_ME_GAP := 0.9
const PASS_MOST_M := 65.0
## After it passed me, it comes back to its line when it is so far ahead of me (s of my way). It knows my place in the frame
## before: with three frames in a second, a car came back 2.3 m too early and touched me (PT-91).
const CLEAR_ME_S := 0.4
## Around a parked vehicle it also goes in a bend that it takes with this speed (m/s).
const BEND_SPEED := 5.0
## Before a turn sharper than that it comes back to its line, because the line of a turn just fits on the road (test_wide_traffic,
## 2026-12-26: a truck passed a car, turned beside it, and its wheel went 9 cm on the sidewalk). While a body is there, it waits
## before the turn, at most HOLD_MOST_S s. A shift of TURN_SHIFT m is small enough.
const HOLD_MOST_S := 5.0
## After this wait it goes through the turn beside its line, for this time (s). Before 2026-12-27 it waited again after each 0.5 m:
## a van stood 85 s beside a xích lô, which waited for the van (test_wide_traffic).
const HOLD_NOT_S := 12.0
const TURN_SHIFT := 0.1
## It keeps this gap to the box of a body (m).
const LEAST_GAP := 0.08
## Two vehicles side by side come this much nearer in a step with no stop (m), while they keep half of LEAST_GAP.
const ALONG_GAP := 0.001
## The one that is not on its line goes this far to the side then (m), and the other one waits this long (s).
const ASIDE_M := 0.4
const ASIDE_S := 1.5
## It stands until it is this far from the place where it stopped (m).
const CREEP_M := 0.5
## It comes on when it is this much farther on its way than before (m).
const WENT_M := 1.0
## After this time at rest (s) it goes on between bodies that are beside its way.
const PUSH_S := 1.5
## After it could not go back, the other one goes back for this time (s).
const NO_BACK_S := 8.0
## The times at which it looks for a body that comes into its way from the side, and for a person who walks (s).
const LOOKS: Array[float] = [0.7, 1.4]
const WALK_LOOKS: Array[float] = [0.7, 1.4, 2.1, 2.8]
const ME := -1
## After this time behind a two-wheeler that does not go (s) it goes back this far (m), at this speed (m/s).
const BACK_AFTER_S := 4.0
## It stops for me when I stand on foot in front of it, and it waits this long before it goes around me (s; PT-106).
const WAITS_FOR_ME_S := 15.0
const BACK_M := 1.3
const BACK_SPEED := 0.8
## It does not go back while a person is nearer than PERSON_BEHIND_M behind it, or comes there in PERSON_BEHIND_S: its driver looks back (PT-109,
## 2026-12-28).
const PERSON_BEHIND_M := 1.3
const PERSON_BEHIND_S := 1.5
const PERSON_BEHIND_SIDE_M := 0.35
## It does not go back while a vehicle comes from behind that is there in COMES_BEHIND_S (s) at its speed, or is nearer than COMES_BEHIND_M:
## a small truck went back at 0.8 m/s into me while I came up behind it (PT-106, CI run 52476922298, 2026-12-29).
const COMES_BEHIND_S := 2.0
const COMES_BEHIND_M := 1.0
const COMES_BEHIND_MS := 0.5
## It goes back this far out of the way of a vehicle that has the junction (m).
const OUT_OF_WAY_M := 2.0
## The part of the way back that takes it to its line (a car turns so with its wheel).
const BACK_TURN := 0.35
## After it went back for a two-wheeler, it stands GIVE_S (s), so that the rider can go past its front. The next time at the
## same place (nearer than SAME_M) it goes back BACK_M more, BACKS_MOST times at most.
const GIVE_S := 2.0
## When there is no room for two, it stands this long after it went back, so that the other one goes first (s).
const PAST_S := 8.0
## The most vehicles in a ring that it looks for (_opens_the_ring()).
const RING_MOST := 6
## It is on its own half of the road when it is at most this far beside its line (m).
const HOME_M := 0.3
const SAME_M := 4.0
const BACKS_MOST := 3
## It waits this long (s) after a vehicle that came toward it went back for it.
const FRONT_S := 6.0
## It lets a vehicle that stands beside the line this long (s) come into the line before it, and waits at most this long for it.
const LET_IN_S := 3.0
const LET_IN_MOST_S := 20.0
## It lets me past before it turns to my side: when I go faster than MIRROR_SPEED (m/s) along its way, at most MIRROR_M m
## beside it, and come beside it in MIRROR_S s (it goes at most MIRROR_SLOW m/s in the turn) or am at most MIRROR_BACK_M m behind it, and its way turns by MIRROR_TURN
## (rad) to my side in the next MIRROR_AHEAD_M m.
const MIRROR_SPEED := 1.5
const MIRROR_M := 4.5
const MIRROR_S := 1.5
const MIRROR_SLOW := 3.0
const MIRROR_BACK_M := 1.0
const MIRROR_AHEAD_M := 7.0
const MIRROR_TURN := 0.3
## The time that it needs to go out to its left (s; _free()).
const OUT_S := 2.0
## When it goes back beside a body, it goes to the other side at most this fast (m/s), and at most this far from its line (m).
const BACK_ASIDE := 0.4
const BACK_ASIDE_M := 0.35
## Two ways come near each other when the bodies on them have less than this room (m).
const ZONE_ROOM := 0.35
const ZONE_STEP := 1.0
## It asks for a zone this far before it (m), and a vehicle that asks for this time (s) comes before the others.
const ASK_M := 14.0
## A slow one asks later: where it can still stop, and this long (s) and this far (m) before. A xích lô had the junction of Lê Lợi and
## Ba Cu from 14 m before it, for 13 s, and a car that was there first waited (PT-92, my probe of 2026-12-26).
const ASK_AHEAD_S := 1.0
const ASK_NEAR_M := 1.5
## Before a junction that is not free it rolls: its speed is the way to the stop in ROLL_S s, and at the end ROLL_SPEED (m/s). So
## it comes when the junction is free, and does not stand for a long time (PT-92).
const ROLL_S := 3.0
const ROLL_SPEED := 0.3
const ASK_S := 3.0
const ASK_LONG_S := 6.0
## One that stands for this time (s) with nothing in its way asks for the junction too, also when it is farther from its line: it
## stopped before the way of another one (PT-92, 2026-12-27: a xích lô never asked, all the others went first, and it stood 14 s).
const ASK_STANDS_S := 1.0
## It starts when it comes to the way of a vehicle in the junction this long (s) after that one left it. The other one goes faster
## than AFTER_LEAST_MS (m/s).
const AFTER_S := 0.5
const AFTER_LEAST_MS := 1.0
## Two vehicles of the same edge that are nearer than this along it (m) are side by side at the line of a junction.
const BESIDE_M := 1.0
const REST_M := 40.0
## Plan 0038, R8: a taxi goes to the curb on the last HALT_M before its stop place, slows gently (m/s²), and stands
## CURB_GAP from the curb.
const HALT_M := 26.0
const HALT_SLOW := 1.6
const HALT_NEAR_M := 0.6
const CURB_GAP := 0.3
## The number of a vehicle that stands still at the curb (Traffic.STILL_ID) is this one or more.
const STILL_ID := 1000000

var kind_class := ""
## The id of its vehicle in the traffic.
var id := -3
## Its width, its height, and its length (m), and the distance of its axles.
var size := Vector3(1.8, 1.5, 4.4)
var base := 2.6
var routes: TrafficRoutes
var ways: WideWays
## The speed that it wants (m/s), and in a hẻm.
var cruise := 8.0
var cruise_hem := 4.0
## Its middle, its heading, and its speed after the last step.
var pos := Vector2.ZERO
var heading := Vector2.RIGHT
var speed := 0.0
## Its speed along its heading in the last step, less than 0 when it goes back: the riders near it look at this one.
var moves := 0.0
## Its lane, its place there (m), and its next lane.
var edge := -1
var s := 0.0
var next := -1
## Its distance to the right of the line of its way, and the one that it wants (m).
var shift := 0.0
var shift_to := 0.0
## How long it stands (s). True while I am in its way.
var stands := 0.0
var no_way := 0.0
var _went := 0.0
var _went_most := 0.0
var waits_for_me := false
## Plan 0038, R8: the place at the curb where it stops for a group: [the lane, the distance along it (m)], or []. And
## true while it stands there.
var halt := []
var halted := false
## The next lanes of its way, when somebody gave them (Traffic.call_taxi()).
var plan := PackedInt32Array()
## How much lower than empty its body stands on the wheels (m): with many people in it (plan 0038, R9).
var low := 0.0
## Why it goes slowly now, for a play test: the id of the body in its way, and what it does.
var last_why := ""
## Why it does not go around that body (for the tests).
var pass_why := ""
## Why it does not go into the zone that it asks for (for the tests).
var zone_why := ""
## The id of the body in its way (-3: none).
var blocker := -3
## A number from 0 to 1 for the choice of a lane.
var chance := func() -> float: return randf()

## The place of the rear axle along the way (m).
var _u := 0.0
## The way: the points, the directions, the distances, the lanes, the places on them, the offsets from
## their lines, and the most speed at each point.
var _p := PackedVector2Array()
var _t := PackedVector2Array()
var _d := PackedFloat32Array()
var _e := PackedInt32Array()
var _s := PackedFloat32Array()
var _o := PackedFloat32Array()
var _v := PackedFloat32Array()
## The zones of the way: [start, end, the lane before, the lane after, its number].
var _zones: Array[Array] = []
## The zone that it has, as the others see it: {"id", "places", "ways", "from", "to", ...}
## (_zone_of()), or {}. And the zone that it asks for,
## with the time.
var _has := {}
var _asks := {}
var _asks_s := 0.0
## The wide vehicles of the traffic, with this one.
var others: Array[WideVehicle] = []
## The place on its way where the zone of another vehicle comes near: the number of the zone -> the distance (INF: nowhere).
var _near_zone := {}
var _touching := {}
static var _zone_count := 0
## The last lane of the way: the way has no points on it yet. From where, and with which offset.
var _lane := -1
var _lane_from := 0.0
var _lane_side := 0.0
var _behind := 0.0
var _passes := -2
## True while a wide vehicle is beside it: it comes back to its line when that one is before it or behind it.
var _beside := false
## The time that it still waits for a vehicle beside it (s), and the place where it began to stand.
var _holds := 0.0
var _gave_at := Vector2.INF
var _gives := 0
var _stood := Vector2.ZERO
## How far it still goes back (m).
var _backs := 0.0
## More than 0 after it could not go back, because something is behind it (s). Then the other one goes back (_yields()).
var _no_back := 0.0
var _back_at := -3
## True when it goes back to its own half of the road.
var _comes_home := false
## True when it goes back for a ring of vehicles (_opens_the_ring()).
var _in_ring := false
## More than 0 while it goes through a turn beside its line (s) (_speed_before_turn()).
var _no_hold := 0.0
## The body that its box touched in the last step, or -3.
var _touched := -3


## Puts the vehicle on a lane with its middle at the distance "at". False when it has no way there.
func start(r: TrafficRoutes, w: WideWays, lane: int, at: float) -> bool:
	routes = r
	ways = w
	# The first turn starts at most TURN_M before the end of its lane.
	if not ways.allows(kind_class, lane) or at + base / 2.0 + TURN_M > routes.length(lane):
		return false
	# Not in a junction.
	if routes.starts_at_junction(lane) and at - size.z / 2.0 < START_M:
		return false
	_lane = lane
	_lane_side = ways.offset(kind_class, lane)
	_lane_from = maxf(at - base / 2.0 - 1.0, 0.0)
	_u = clampf(at - base / 2.0 - _lane_from, 0.0, 1.0)
	_extend()
	if _d.size() < 3:
		return false
	_place()
	return true


## True at the end of its way (a lane with no next lane).
func ends() -> bool:
	return _lane < 0 and next < 0 and _u + base + 0.5 >= _d[-1]


## The corners of its box.
func corners() -> PackedVector2Array:
	return Traffic.body_corners(pos, heading, Vector2(size.x, size.z))


## One step of dt s with the bodies near it.
func drive(dt: float, bodies: Array) -> void:
	_extend()
	_no_back -= dt
	_no_hold -= dt
	var want := cruise_hem if routes.is_hem(edge) else cruise
	var most := want
	# Slower for a turn, and before it.
	var i := _index(_u)
	var rear := _u
	while i < _d.size() and _d[i] < rear + base + 22.0:
		var far := maxf(_d[i] - rear - base, 0.0)
		most = minf(most, sqrt(_v[i] * _v[i] + 2.0 * SLOW_DOWN * far))
		i += 1
	most = minf(most, _speed_for_zones(dt))
	most = minf(most, _speed_before_turn(bodies))
	var to_halt := _to_halt()
	if to_halt < HALT_M:
		most = minf(most, sqrt(2.0 * HALT_SLOW * maxf(to_halt - 0.2, 0.0)))
	# In a junction that is its own it goes on: the two-wheelers go around it (PT-92: it stood there for each of them).
	var pushes := stands > PUSH_S or not _has.is_empty()
	var before := []
	var nearest := INF
	# The nearest parked vehicle in its way.
	var parked := []
	var parked_gap := PARKED_M
	waits_for_me = false
	for body: Array in bodies:
		# Plan 0038, R2: it stops for a person who crosses as it stops for me, and it sees the way of the person sooner.
		var walks: bool = body.size() > 7
		var mine: bool = walks or body[4] == ME
		var gap := gap_to(body[0], body[1], body[2], body[3], ROOM_ME if mine else (0.0 if pushes else ROOM))
		var keep := STOP_ME if mine else (STOP_PARKED if int(body[4]) >= STILL_ID and _passes != int(body[4]) and to_halt >= HALT_M else STOP_GAP)
		var its := maxf(gap.y, 0.0)
		if its > 0.0 and body.size() > 6:
			# It made its step already, and I did not: its place at the start of my step. With its new place, a truck was 0.2 m behind a
			# scooter in steps of 0.1 s, and in steps of 0.25 s it "touched" the scooter and stopped from 31 km/h at once (PT-106,
			# 2026-12-27: I rode into its back).
			gap.x -= its * (dt - float(body[6]))
		if gap.x == INF and not body[5] and (mine or not pushes):
			# A body that comes into its way from the side. For me it also stops when it is slow and can stop just before my way
			# (2026-12-25: a car at 1 m/s went on into me).
			var can_stop := speed * speed / (2.0 * BRAKE) + 0.15 if mine else 1.0
			for time: float in (WALK_LOOKS if walks else LOOKS):
				var then := gap_to((body[0] as Vector2) + (body[3] as Vector2) * time, body[1], body[2], body[3], 0.0)
				if then.x != INF and then.x > minf(can_stop, 1.0) and absf(then.y) < 0.8 * (body[3] as Vector2).length():
					gap = then
					its = 0.0
					break
		if gap.x == INF and not body[5] and pushes and speed > ROLL_ON_MS:
			# In its junction, a body will cross just before it: it rolls slower, and does not stop. Before, it saw the body only in its
			# way, and it stood at once.
			for time: float in ROLL_ON_S:
				var then := gap_to((body[0] as Vector2) + (body[3] as Vector2) * time, body[1], body[2], body[3], 0.0)
				if then.x != INF:
					most = minf(most, sqrt(ROLL_ON_MS * ROLL_ON_MS + 2.0 * SLOW_DOWN * maxf(then.x - keep, 0.0)))
					break
		if gap.x == INF:
			continue
		var may := its if gap.x > keep * 0.5 else minf(its, 0.0)
		most = minf(most, sqrt(may * may + 2.0 * SLOW_DOWN * maxf(gap.x - keep, 0.0)))
		if gap.x < nearest:
			nearest = gap.x
			before = [body, gap.x, its]
		if int(body[4]) >= STILL_ID and gap.x < parked_gap:
			parked_gap = gap.x
			parked = [body, gap.x, 0.0]
	# A body beside it can hold it too: its corner touched that one in the last step (PT-92: 36 s in a turn).
	blocker = before[0][4] if not before.is_empty() else _touched
	waits_for_me = blocker == ME
	last_why = "" if before.is_empty() else "%d in %.1f m at %.1f m/s" % [blocker, before[1], before[2]]
	if to_halt < HALT_M:
		shift_to = _halt_side(bodies, to_halt) - _o[_index(_u + base / 2.0)]
		_passes = -2
	else:
		# A two-wheeler that goes past between it and a parked vehicle does not start its wait again.
		_go_around(dt, bodies, parked if not parked.is_empty() and not before[0][5] else before, want)
	halted = to_halt < HALT_NEAR_M and speed < 0.3
	if halted:
		speed = 0.0
		moves = 0.0
		stands = 0.0
		_leave_zone()
		return
	# It goes back for a two-wheeler that stands too, and not for one that goes past. Also for me on my scooter (PT-91, 2026-12-26: a
	# truck and I stood nose to nose for 60 s, and nobody had room to turn out), and for me on foot only after WAITS_FOR_ME_S.
	if _backs <= 0.0 and stands > BACK_AFTER_S and (_in_the_way() or _holds_it_from_behind()):
		_backs = OUT_OF_WAY_M
		_gives = 0
		_near_zone.clear()
	if (_backs > 0.0 or (stands > BACK_AFTER_S and blocker != -3 and (blocker != ME or _i_ride(bodies) or stands > WAITS_FOR_ME_S) and _rests(bodies, blocker) and (not _is_wide(bodies, blocker) or blocker >= STILL_ID or _yields()))) and not _is_one_behind(bodies):
		if _go_back(dt, bodies):
			moves = -BACK_SPEED
			_count_way(dt)
			return
	if _is_given_way():
		_holds = maxf(_holds, FRONT_S)
	elif _lets_in() or _lets_me_past(bodies):
		_holds = maxf(_holds, 0.5)
	if _holds > 0.0:
		_holds -= dt
		most = 0.0
	speed = minf(speed + SPEED_UP * dt, most) if most > speed else maxf(most, speed - BRAKE * dt)
	if speed < 0.05 and most < 0.05:
		speed = 0.0
	_leave_zone()
	_move(dt, bodies)
	# After the step: a body beside it can stop it there. In a step of 0.25 s it got 0.3 m/s first, so its time began again in each
	# step, and a cyclo and I stood nose to nose in a junction for 60 s (PT-98, 2026-12-27).
	if speed < 0.2 or (stands > 0.0 and pos.distance_squared_to(_stood) < CREEP_M * CREEP_M):
		if stands <= 0.0:
			_stood = pos
		stands += dt
	else:
		stands = 0.0
	moves = speed
	_count_way(dt)


## How long it did not come farther on its way than before (s). When it goes back and comes again, the clock goes on: with "stands",
## a truck that went to and fro never went away (test_wide_traffic in CI, 2026-12-27: 172 s).
func _count_way(dt: float) -> void:
	_went += moves * dt
	if _went > _went_most + WENT_M:
		_went_most = _went
		no_way = 0.0
	else:
		no_way += dt


## The most speed beside its line before a sharp turn (see HOLD_MOST_S). It comes back to its line when that is free.
func _speed_before_turn(bodies: Array) -> float:
	if absf(shift) < TURN_SHIFT and absf(shift_to) < TURN_SHIFT:
		return INF
	var front := _u + base
	# It needs this way to come back.
	var needs := absf(shift) / SHIFT_PART + 1.0
	var far := INF
	for i in range(_index(front), _d.size()):
		if _d[i] > front + needs + 12.0:
			break
		if _v[i] < BEND_SPEED:
			far = maxf(_d[i] - front, 0.0)
			break
	if far > needs + 4.0:
		return sqrt(2.0 * SLOW_DOWN * (far - needs)) if far != INF else INF
	if _free(bodies, 0.0, 3.0, 0.0):
		_passes = -2
		_beside = false
		shift_to = 0.0
		return INF
	if stands >= HOLD_MOST_S:
		_no_hold = HOLD_NOT_S
	return sqrt(2.0 * SLOW_DOWN * maxf(far - needs, 0.0)) if _no_hold <= 0.0 else INF


## The side of its lane where it goes to its stop place: at the curb, or beside the vehicles that stand at the curb there.
func _halt_side(bodies: Array, to_halt: float) -> float:
	var side := routes.half_of(edge) - size.x / 2.0 - CURB_GAP
	for body: Array in bodies:
		if int(body[4]) < STILL_ID:
			continue
		var its: Vector2 = body[2]
		var ahead := ((body[0] as Vector2) - pos).dot(heading)
		var both := (size.z + its.y) / 2.0
		if ahead < -both - 0.3 or ahead > to_halt + both + 1.0:
			continue
		var at := routes.side_near(edge, body[0], s, 40.0)
		if at > 0.0:
			side = minf(side, at - (its.x + size.x) / 2.0 - CURB_GAP)
	return side


## How far its stop place is (m), or INF when it has none on its way.
func _to_halt() -> float:
	if halt.is_empty():
		return INF
	var middle := _u + base / 2.0
	for i in range(_index(_u), _d.size()):
		if _e[i] == int(halt[0]) and _s[i] >= float(halt[1]):
			return _d[i] - (_s[i] - float(halt[1])) - middle
	return INF


## The distance on its way to a place on a lane (m), or INF when its way does not go there (yet).
func way_to(lane: int, at: float) -> float:
	var keep := halt
	halt = [lane, at]
	var far := _to_halt()
	halt = keep
	return far


## It goes on from the curb.
func go_on() -> void:
	halt = []
	halted = false
	shift_to = 0.0


static func _is_wide(bodies: Array, id: int) -> bool:
	for body: Array in bodies:
		if body[4] == id:
			return body[5]
	return false


## True when this body stands, or goes very slowly.
static func _rests(bodies: Array, id: int) -> bool:
	for body: Array in bodies:
		if body[4] == id:
			return (body[3] as Vector2).length() < GOES_ON
	return false


static func _i_ride(bodies: Array) -> bool:
	for body: Array in bodies:
		if body[4] == ME:
			return (body[2] as Vector2).y > Player.RADIUS * 4.0
	return false


## Two wide vehicles side by side can stop each other. True for the one that goes back: the one farther from its line, or the
## one that has the junction when the other one waits for it (PT-92: a xích lô stood 203 s with its corner at a van).
func _yields() -> bool:
	for other in others:
		if other.id != blocker or other.stands <= PUSH_S or other._backs > 0.0:
			continue
		if _touched == other.id and not _has.is_empty() and _u + (base + size.z) / 2.0 < float(_has.first) \
				and not other._asks.is_empty() and _zones_touch(other._asks, _has):
			_has = {}
			return true
		# The side of the other one can hold it when a scooter is in front of the other one too (PT-92, 2026-12-27).
		if other.blocker == id or other._touched == id:
			return _is_outer(other) if (_no_back > 0.0) == (other._no_back > 0.0) else other._no_back > 0.0
	return _opens_the_ring()


## True when three or more vehicles in a junction each wait for the next one, and the last one waits for the first one, and this one
## goes back for all: the one that came into the junction last (test_wide_traffic, 2026-12-27: two trucks, a van, and a car stood
## 366 s so at Lê Lợi and Ba Cu).
func _opens_the_ring() -> bool:
	if _no_back > 0.0:
		return false
	var at := self
	for i in RING_MOST:
		var after: WideVehicle = null
		for other in others:
			if other.id == at.blocker:
				after = other
				break
		if after == self:
			_in_ring = true
			return true
		if after == null or after.stands <= PUSH_S or after._backs > 0.0 \
				or (after._no_back <= 0.0 and (after._way_in() < _way_in() or (after._way_in() == _way_in() and after.id > id))):
			return false
		at = after
	return false


## How far its front is in the junction that it has (m).
func _way_in() -> float:
	return -INF if _has.is_empty() else _u + (base + size.z) / 2.0 - float(_has.first)


## True when it waits before a junction with its front in the way of a vehicle that has the junction and stands because of it.
func _in_the_way() -> bool:
	if not _has.is_empty():
		return false
	for other in others:
		if other.blocker == id and other.stands > PUSH_S and not other._has.is_empty() and other._backs <= 0.0:
			return true
	return false


## True when the wide vehicle in front of it must go back, and cannot, because this one stands behind it: it goes back first, as when
## the driver in front calls (test_wide_traffic, 2026-12-27: on a street of 5 m, two cars and five scooters stood 513 s).
func _holds_it_from_behind() -> bool:
	for other in others:
		if other.id == blocker and other._no_back > 0.0 and other._back_at == id:
			return true
	return false


## True when a person is behind it, or walks there, or when a vehicle comes from behind.
func _is_one_behind(bodies: Array) -> bool:
	var right := Vector2(-heading.y, heading.x)
	for body: Array in bodies:
		var to: Vector2 = (body[0] as Vector2) - pos
		var gap := -to.dot(heading) - size.z / 2.0 - (body[2] as Vector2).y / 2.0
		var side := to.dot(right)
		# Only the people who cross have this last value (Traffic).
		if body.size() < 8 or not body[7]:
			var comes := (body[3] as Vector2).dot(heading)
			if comes > COMES_BEHIND_MS and gap > -COMES_BEHIND_M and gap < comes * COMES_BEHIND_S + COMES_BEHIND_M \
					and absf(side) < (size.x + (body[2] as Vector2).x) / 2.0 + LEAST_GAP:
				return true
			continue
		if gap < -PERSON_BEHIND_M or gap > PERSON_BEHIND_M:
			continue
		var then := side + (body[3] as Vector2).dot(right) * PERSON_BEHIND_S
		var reach := (size.x + (body[2] as Vector2).x) / 2.0 + PERSON_BEHIND_SIDE_M
		if absf(side) < reach or absf(then) < reach or side * then < 0.0:
			return true
	return false


## A two-wheeler blocks it for a time: it goes back a little on its way, and then it goes on in its lane. A wide vehicle
## (_yields()): it goes back by its own length. False when it cannot go back.
func _go_back(dt: float, bodies: Array) -> bool:
	if _backs <= 0.0:
		if _is_wide(bodies, blocker):
			_backs = size.z + STOP_GAP
			_gives = 0
			_comes_home = absf(shift) > HOME_M
		else:
			_gives = mini(_gives + 1, BACKS_MOST) if pos.distance_squared_to(_gave_at) < SAME_M * SAME_M else 1
			_gave_at = pos
			_backs = BACK_M * _gives
		if _passes < STILL_ID or _passes != blocker:
			_passes = -2
			shift_to = 0.0
	var keep := [_u, pos, heading, edge, s, shift]
	_u = maxf(_u - BACK_SPEED * dt, 0.0)
	_backs -= BACK_SPEED * dt
	if _passes >= STILL_ID:
		# From a thing that stands, it goes back to the side on which it wants to pass. Before, it went back to the middle of its lane,
		# came again, and stood behind my scooter for more than 200 s (test_wide_traffic, 2026-12-29).
		shift = move_toward(shift, shift_to, BACK_SPEED * BACK_TURN * dt)
	elif _gives == 0:
		# For a wide vehicle that comes, it goes back to its own half of the road (test_wide_traffic, 2026-12-25: after it passed
		# another one, a car went back in a straight line in front of a truck for 58 s).
		shift = move_toward(shift, 0.0, BACK_SPEED * BACK_TURN * dt)
	_place()
	speed = 0.0
	var touched := _touches(bodies, keep[1], keep[2])
	if touched != -3:
		# A body beside it: in a turn, its corner comes nearer to it. It goes a little to the other side.
		shift = clampf(shift - _side_of(bodies, touched) * BACK_ASIDE * dt, minf(shift, -BACK_ASIDE_M), maxf(shift, BACK_ASIDE_M))
		_place()
		touched = _touches(bodies, keep[1], keep[2])
	if _u <= 0.0 or touched != -3:
		_no_back = NO_BACK_S
		_back_at = touched
		_u = keep[0]
		pos = keep[1]
		heading = keep[2]
		edge = keep[3]
		s = keep[4]
		shift = keep[5]
		_backs = 0.0
		stands = 0.0
		_holds = _hold_after_back()
		return false
	if _backs <= 0.0:
		stands = 0.0
		_holds = _hold_after_back()
	return true


## How long it stands after it went back (s). One that was on the other half of the road comes past in its own half now. When both
## were on their own half, there is no room for the two: this one lets the other one go first (test_wide_traffic, 2026-12-27: a truck
## went back and came again for 270 s, and a car waited before it).
func _hold_after_back() -> float:
	if _in_ring:
		_in_ring = false
		return PAST_S
	if not _has.is_empty():
		return 0.0
	if _gives > 0 or _holds_it_from_behind():
		return GIVE_S
	return 0.0 if _comes_home or not _is_opposite(blocker) else PAST_S


func _is_opposite(id_of: int) -> bool:
	for other in others:
		if other.id == id_of:
			return other.heading.dot(heading) < -0.3
	return false


## True when a wide vehicle in front of it, that comes toward it, goes back for it (_yields()). It waits then, so that the other
## one has the room to come back to its own half of the road.
## In a junction that is its own (_has) it goes on: the other one went back for it (PT-92: a truck stood 14 s so).
func _is_given_way() -> bool:
	if not _has.is_empty():
		return false
	for other in others:
		if other._backs > 0.0 and other.blocker == id and other.heading.dot(heading) < -0.5 and other._comes_home:
			return true
	return false


## True when a wide vehicle stands beside its front, on the other half of the road, and wants to come back into the line
## (test_wide_traffic, 2026-12-25: a truck stood 55 s beside a line of cars). It lets that one go first.
func _lets_in() -> bool:
	for other in others:
		if other.stands < LET_IN_S or absf(other.shift - other.shift_to) < 0.8 or other.heading.dot(heading) < 0.7:
			continue
		var to := other.pos - pos
		var along := to.dot(heading)
		if along > 0.5 and along < (size.z + other.size.z) / 2.0 + 2.0 and to.length_squared() < 100.0 \
				and absf(to.cross(heading)) < 5.0 and absf(shift - shift_to) < 0.3 and stands < LET_IN_MOST_S:
			return true
	return false


## True when I ride past it on the side to which its way turns: the driver looks into the mirror before the turn (PT-106,
## 2026-12-25: a mini truck turned left while I passed it, and touched me).
func _lets_me_past(bodies: Array) -> bool:
	for body: Array in bodies:
		if body[4] != ME:
			continue
		var vel: Vector2 = body[3]
		var along := vel.dot(heading)
		if along < maxf(MIRROR_SPEED, 0.7 * vel.length()):
			return false
		var to := (body[0] as Vector2) - pos
		var right := Vector2(-heading.y, heading.x)
		var side := to.dot(right)
		var its: Vector2 = body[2]
		var reach := (size.z + its.y) / 2.0
		var ahead := to.dot(heading)
		if absf(side) < size.x / 2.0 or absf(side) > MIRROR_M or ahead > reach + 0.5 \
				or -ahead > reach + maxf(along - minf(speed, MIRROR_SLOW), 0.0) * MIRROR_S + MIRROR_BACK_M:
			return false
		# Where its body goes to my side in the next meters.
		var u := _u + base
		while u < _u + base + MIRROR_AHEAD_M:
			if signf(side) * heading.angle_to(_t[_index(u)]) > MIRROR_TURN:
				return true
			u += 1.0
	return false


## 1 when a body is at its right, -1 at its left.
func _side_of(bodies: Array, id: int) -> float:
	for body: Array in bodies:
		if body[4] == id:
			return 1.0 if ((body[0] as Vector2) - pos).dot(Vector2(-heading.y, heading.x)) > 0.0 else -1.0
	return 0.0


## The most speed for the zones: it stops before a zone that it does not have, and before its way comes near the
## zone of another vehicle.
func _speed_for_zones(dt: float) -> float:
	var front := _u + (base + size.z) / 2.0
	var stop := INF
	var most := INF
	for other in others:
		if other == self or other._has.is_empty() or _holds_up(other):
			continue
		# One that comes behind it into its lane follows it (PT-92, 2026-12-30: a car after the junction waited for the truck behind it,
		# the truck let the car in, and the two stood for 87 s).
		if other._has.to == edge and (other.pos - pos).dot(heading) < 0.0:
			continue
		var u := _near(other._has)
		if u != INF and front < u + 0.5 and _has.is_empty() and not _comes_after(other):
			stop = minf(stop, u - front - 0.3)
	for zone: Array in _zones:
		if zone[1] < _u or (not _has.is_empty() and _has.id == zone[4]):
			continue
		if not _has.is_empty() and zone[0] - front > 1.0:
			# It asks for this junction when it is out of the one that it has. Until then it goes only so fast that it can stop before
			# it (PT-92, 2026-12-27: a car came at 39 km/h, stood 4 m after the line, and held the others for 100 s).
			most = sqrt(2.0 * SLOW_DOWN * (zone[0] - front - 0.3))
			break
		if zone[0] - front > minf(ASK_M, speed * speed / (2.0 * SLOW_DOWN) + speed * ASK_AHEAD_S + ASK_NEAR_M) \
				and (blocker != -3 or stands < ASK_STANDS_S or zone[0] - front > ASK_M):
			break
		if front > zone[0] + 1.0 and _has.is_empty() and _asks.get("id", -1) != zone[4]:
			# It started in the zone.
			_take(zone)
			break
		_asks_s = _asks_s + dt if _asks.get("id", -1) == zone[4] else 0.0
		if _asks.get("id", -1) != zone[4]:
			_asks = _zone_of(zone)
		# The zone of another vehicle after the end of this one is not in the way.
		if front + stop > zone[1] + (base + size.z) / 2.0 + STOP_GAP + 0.6 and _may_take(zone):
			_take(zone)
		else:
			stop = minf(stop, zone[0] - front - 0.3)
		break
	if stop == INF:
		return most
	return minf(most, minf(sqrt(2.0 * SLOW_DOWN * maxf(stop, 0.0)), maxf(stop, 0.0) / ROLL_S + (ROLL_SPEED if stop > 0.1 else 0.0)))


## True while it goes through a junction that it has.
func has_junction() -> bool:
	return not _has.is_empty()


func _take(zone: Array) -> void:
	_touching.clear()
	_has = _asks if _asks.get("id", -1) == zone[4] else _zone_of(zone)
	_asks = {}
	_holds = 0.0


## The boxes of the vehicle on its way through a zone: from its front at the start to its back at the end.
func _zone_of(zone: Array) -> Dictionary:
	var places := PackedVector2Array()
	var ways_there := PackedVector2Array()
	var middle := Vector2.ZERO
	var u: float = zone[0] - (base + size.z) / 2.0
	var end: float = zone[1] + (size.z - base) / 2.0 + STOP_GAP + 0.6
	while true:
		var box := _box_at(minf(u, end), _side_at(minf(u, end)))
		places.append(box[0])
		ways_there.append(box[1])
		middle += box[0]
		if u >= end:
			break
		u += ZONE_STEP
	# The most speed at each place: slow in the turn, and slower before it.
	var speeds := PackedFloat32Array()
	speeds.resize(places.size())
	for k in range(places.size() - 1, -1, -1):
		var most := cruise
		var rear: float = zone[0] - (base + size.z) / 2.0 + k * ZONE_STEP
		var i := _index(maxf(rear, 0.0))
		while i < _d.size() and _d[i] < rear + base:
			most = minf(most, _v[i])
			i += 1
		if k + 1 < places.size():
			most = minf(most, sqrt(speeds[k + 1] * speeds[k + 1] + 2.0 * SLOW_DOWN * ZONE_STEP))
		speeds[k] = maxf(most, AFTER_LEAST_MS)
	middle /= places.size()
	var reach := 0.0
	for p in places:
		reach = maxf(reach, p.distance_to(middle))
	# "passed": the places that it left. They are free for the others.
	return {"id": zone[4], "places": places, "ways": ways_there, "from": zone[2], "to": zone[3], "size": Vector2(size.x, size.z),
			"first": zone[0], "start": zone[0] - (base + size.z) / 2.0, "passed": 0, "speeds": speeds,
			"middle": middle, "reach": reach + size.z / 2.0}


## Where it is beside its line when its rear axle is at the distance u of its way (PT-92, 2026-12-29: a car came back from the other
## half of the road in a junction. The others saw it on its line, and it stood nose to nose with one of them for 180 s).
func _side_at(u: float) -> float:
	return move_toward(shift, shift_to, maxf(u - _u, 0.0) * SHIFT_PART)


## The place and the heading of its box with the rear axle at the distance u of its way.
func _box_at(u: float, side: float) -> PackedVector2Array:
	var keep := shift
	shift = side
	var rear := _at(u)
	var front := _at(u + base)
	shift = keep
	return PackedVector2Array([(rear + front) / 2.0, (front - rear).normalized()])


## True when a box comes nearer than "room" to a box of the zone.
static func _in_zone(zone: Dictionary, at: Vector2, its: Vector2, its_size: Vector2, room: float) -> bool:
	var far: float = zone.reach + its_size.y / 2.0 + room
	if at.distance_squared_to(zone.middle) > far * far:
		return false
	var near := (its_size.length() + (zone.size as Vector2).length()) / 2.0 + room
	for i in range(int(zone.passed), (zone.places as PackedVector2Array).size()):
		if at.distance_squared_to(zone.places[i]) < near * near and box_gap(at, its, its_size, zone.places[i], zone.ways[i], zone.size) < room:
			return true
	return false


func _leave_zone() -> void:
	if _has.is_empty():
		return
	for zone: Array in _zones:
		if zone[4] == _has.id:
			if _u - (size.z - base) / 2.0 > zone[1]:
				_has = {}
			else:
				_pass(_has)
			return
	_has = {}


## It gives back the places of a zone that it left.
func _pass(zone: Dictionary) -> void:
	zone.passed = clampi(floori((_u - float(zone.start) - 0.3) / ZONE_STEP), zone.passed, (zone.places as PackedVector2Array).size() - 1)


## True when it can go into the zone that it asks for: no zone of another vehicle is near it; no other vehicle is there, or stops
## there (at the next zone that it does not have); and no vehicle that asks for a longer time wants a way that comes near it.
func _may_take(zone: Array) -> bool:
	zone_why = ""
	for other in others:
		if other == self or other.pos.distance_squared_to(_asks.middle) > 3600.0:
			continue
		if _holds_up(other):
			continue
		if not other._has.is_empty() and _zones_touch(_asks, other._has) and not _comes_after(other):
			zone_why = "%d goes through" % other.id
			return false
		if other.edge == edge and not _is_before(other):
			continue
		if other.edge == edge and other.edge == zone[2] and other._has.is_empty():
			zone_why = "%d is before it" % other.id
			return false
		var its := Vector2(other.size.x, other.size.z)
		if _goes_first(other):
			continue
		if other._has.is_empty() and _in_zone(_asks, other.pos, other.heading, its, ZONE_ROOM):
			zone_why = "%d is there" % other.id
			return false
		if _asks_s > ASK_LONG_S and (_asks_s >= other._asks_s or _asks_s > 2.0 * ASK_LONG_S):
			# Each one waits for another one: the one that waits the longest goes. But not before one that comes and cannot stop
			# before that way (PT-92: a truck went into the junction in front of a van, and the two stood there for 219 s).
			if other._has.is_empty() and other.speed > 0.1 and _in_zone(_asks, other.pos + other.heading * (other.speed * other.speed
					/ (2.0 * SLOW_DOWN) + 0.5), other.heading, its, ZONE_ROOM):
				zone_why = "%d comes there" % other.id
				return false
			continue
		var rest := other._rest()
		if not rest.is_empty() and _in_zone(_asks, rest[0], rest[1], its, ZONE_ROOM):
			zone_why = "%d stops there" % other.id
			return false
		if other._asks_s > maxf(ASK_S, _asks_s) and not other._asks.is_empty() and _zones_touch(_asks, other._asks) \
				and not _in_zone(other._asks, pos, heading, Vector2(size.x, size.z), ZONE_ROOM) and not other._is_second():
			zone_why = "%d waits longer" % other.id
			return false
	return true


## True when another vehicle on its edge goes into the junction before it. It cannot use the junction yet, so nobody waits for it
## (PT-92, 2026-12-29: a van waited for a car, the car for the truck beside it, and the truck for the van).
func _is_second() -> bool:
	for other in others:
		if other != self and other.edge == edge and edge == _asks.get("from", -1) and other._has.is_empty() and _is_before(other):
			return true
	return false


## True when another vehicle on the same edge goes before it. Of two side by side, the one in its own line goes first
## (test_wide_traffic, 2026-12-25: a car and a truck stood side by side at the line for 170 s, and each one waited for the
## other one).
func _is_before(other: WideVehicle) -> bool:
	if absf(other.s - s) < BESIDE_M and absf(absf(other.shift) - absf(shift)) > 0.3:
		return absf(other.shift) < absf(shift)
	return other.id < id if other.s == s else other.s > s


## The place and the heading where it stops next: before the next zone that it does not have, or [].
func _rest() -> PackedVector2Array:
	for zone: Array in _zones:
		if zone[1] < _u or (not _has.is_empty() and _has.id == zone[4]):
			continue
		if zone[0] - _u > REST_M:
			break
		var u := maxf(zone[0] - 0.3 - (base + size.z) / 2.0, _u)
		return _box_at(u, _side_at(u))
	return PackedVector2Array()


## True when two vehicles cannot be in their zones at the same time. Two vehicles with the same way through
## a junction follow each other.
func _zones_touch(a: Dictionary, b: Dictionary) -> bool:
	if a.from == b.from and a.to == b.to:
		return false
	var key := Vector2i(a.id, b.id)
	# The last place of b that is near a place of a (-1: none). When b left it, the way of a is free.
	if not _touching.has(key):
		var out := -1
		if (a.middle as Vector2).distance_to(b.middle) < a.reach + b.reach + ZONE_ROOM:
			for i in range((b.places as PackedVector2Array).size() - 1, -1, -1):
				if _in_zone(a, b.places[i], b.ways[i], b.size, ZONE_ROOM):
					out = i
					break
		_touching[key] = out
	return int(_touching[key]) >= int(b.passed)


## True when the two stand before the junction, each one in the way of the other one, and this one waits longer: it goes, and the
## other one goes back (_in_the_way()). PT-92, 2026-12-27: a truck and a xích lô each said "you are there" for 19 s.
func _goes_first(other: WideVehicle) -> bool:
	return other._has.is_empty() and other.speed < 0.1 and not other._asks.is_empty() and _asks_s > ASK_S \
			and (_asks_s > other._asks_s or _asks_s == other._asks_s and id < other.id) \
			and _in_zone(other._asks, pos, heading, Vector2(size.x, size.z), ZONE_ROOM)


## True when another vehicle stands behind it and waits for it. That one cannot use its junction before this one goes on. Two
## junctions can be near each other (test_wide_traffic, 2026-12-27: a car waited for the junction of the car behind it, and the two
## stood for 330 s).
func _holds_up(other: WideVehicle) -> bool:
	return other.blocker == id and other.stands > PUSH_S and other.heading.dot(heading) > 0.5 and (pos - other.pos).dot(heading) > 0.0


## True when it comes to the way of a vehicle in the junction only after that one left it: it starts then, as a driver does who sees
## the slow xích lô go away (PT-92).
func _comes_after(other: WideVehicle) -> bool:
	if _asks.is_empty() or other.speed < AFTER_LEAST_MS or not _zones_touch(_asks, other._has):
		return false
	var out := int(_touching[Vector2i(_asks.id, other._has.id)])
	# How long the other one needs, with the speed of its turn (test_wide_traffic, 2026-12-27: with its speed before the turn, a car
	# started too early, and the two stood in the junction with their corners together for 530 s).
	var clear := AFTER_S
	var its := other.speed
	for k in range(int(other._has.passed), out + 1):
		its = minf(sqrt(its * its + 2.0 * SPEED_UP * ZONE_STEP), other._has.speeds[k])
		clear += ZONE_STEP / its
	for i in (_asks.places as PackedVector2Array).size():
		if _in_zone(other._has, _asks.places[i], _asks.ways[i], _asks.size, ZONE_ROOM):
			var far := float(_asks.start) + i * ZONE_STEP - _u
			return far > 0.0 and (sqrt(speed * speed + 2.0 * SPEED_UP * far) - speed) / SPEED_UP > clear
	return true


## Where its box comes into the zone of another vehicle: the distance of its front along its way, or INF (nowhere, or
## it is there now).
func _near(zone: Dictionary) -> float:
	# The zone becomes smaller while the other one goes through it.
	var known: Array = _near_zone.get(zone.id, [])
	if not known.is_empty() and known[0] == zone.passed:
		return known[1]
	var out := INF
	var its := Vector2(size.x, size.z)
	var far: float = zone.reach + LOOK_M + size.z
	if pos.distance_squared_to(zone.middle) > (far + 30.0) * (far + 30.0):
		return INF
	if not (edge == zone.from and next == zone.to) and not _in_zone(zone, pos, heading, its, ZONE_ROOM):
		var u := _u + ZONE_STEP
		while u + base < _d[-1]:
			var box := _box_at(u, 0.0)
			if _in_zone(zone, box[0], box[1], its, ZONE_ROOM):
				out = u - ZONE_STEP + (base + size.z) / 2.0
				break
			u += ZONE_STEP
	_near_zone[zone.id] = [zone.passed, out]
	return out


## The way to a body that is in front of the vehicle, in its way: x is the free way before its front (m, INF
## when the body is not in its way), and y the speed of the body along the way.
func gap_to(at: Vector2, its_heading: Vector2, its_size: Vector2, vel: Vector2, room: float) -> Vector2:
	var none := Vector2(INF, 0.0)
	var to := at - pos
	var far := LOOK_M + size.z / 2.0 + its_size.y / 2.0
	if to.length_squared() > far * far or to.dot(heading) < -its_size.y / 2.0:
		return none
	var front := _u + (base + size.z) / 2.0
	var near := _nearest(at)
	var way := _t[near]
	var rel := at - _p[near]
	var along := _d[near] + rel.dot(way)
	var side := rel.dot(Vector2(-way.y, way.x))
	var cos_a := absf(its_heading.dot(way))
	var sin_a := absf(its_heading.cross(way))
	var across := its_size.x / 2.0 * cos_a + its_size.y / 2.0 * sin_a
	var reach := its_size.x / 2.0 * sin_a + its_size.y / 2.0 * cos_a
	var half := size.x / 2.0 + across + room
	# When it is slow, it is a part of the way to its new line before it comes to the body (test_wide_traffic, 2026-12-27: a car on
	# the other half of Lý Tự Trọng wanted to come home, and stood 199 s before a scooter at its left).
	var then := shift if speed > 1.0 else move_toward(shift, shift_to, maxf(along - reach - front, 0.0) * SHIFT_PART)
	if side < minf(then, shift_to) - half or side > maxf(then, shift_to) + half:
		return none
	# A body beside it: _move() keeps the gap.
	if along < front:
		return none
	return Vector2(along - reach - front, vel.dot(way))


## The direction of its way near a place.
func way_at(at: Vector2) -> Vector2:
	return _t[_nearest(at)]


## It passes a slower body (or me) at its left, and comes back to its line after it.
## A vehicle that is parked at the curb never goes on: the others go around it at once, also before a junction, and around the
## next one of a row.
func _go_around(dt: float, bodies: Array, before: Array, want: float) -> void:
	var parked := not before.is_empty() and int(before[0][4]) >= STILL_ID
	# -2: it passes nobody. A person who crosses has a number less than -10 (PT-92, 2026-12-29: a car went around a person, and with
	# "_passes >= ME" here it stayed 7 m beside its line, on the other half of the road, and locked the junction for 100 s and more).
	var next_one := parked and not _beside and _passes != -2 and int(before[0][4]) != _passes
	if (_passes != -2 or _beside) and not next_one:
		for body: Array in bodies:
			if body[4] != _passes:
				continue
			var clear := 1.5 + (maxf((body[3] as Vector2).dot(heading), 0.0) * CLEAR_ME_S if _passes == ME else 0.0)
			var behind := ((body[0] as Vector2) - pos).dot(heading) < -(size.z + (body[2] as Vector2).y) / 2.0 - clear
			# I come, and it is still behind the slow one: it stays there.
			var before_it := ((body[0] as Vector2) - pos).dot(heading) - (size.z + (body[2] as Vector2).y) / 2.0
			if _passes >= 0 and _passes < STILL_ID and before_it > 0.0 and shift_to < -size.x / 2.0 and _i_come(bodies, shift_to,
					_pass_time(before_it + size.z + (body[2] as Vector2).y, (body[3] as Vector2).dot(heading), want) - shift_to / SHIFT_SPEED):
				_passes = -2
				_beside = false
				shift_to = 0.0
				_behind = 0.0
				return
			if not behind and pos.distance_to(body[0]) < LOOK_M + 10.0:
				return
		if not _free(bodies, 0.0, 3.0, 0.0):
			return
		_passes = -2
		_beside = false
		shift_to = 0.0
		_behind = 0.0
		return
	if before.is_empty() or float(before[2]) > want * PASS_PART or float(before[1]) > 14.0:
		_behind = 0.0
		return
	_behind += dt
	if _behind < PASS_WAIT_S and not parked:
		return
	var body: Array = before[0]
	# A wide vehicle that stands before a junction waits there: the others stay behind it.
	if body[5] and float(before[2]) < 0.5 and not parked:
		for zone: Array in _zones:
			if zone[1] > _u and zone[0] < _u + REST_M:
				pass_why = "a zone"
				return
	# A person who crosses goes on in a moment.
	if body.size() > 7 and body[4] != ME and stands < WAITS_FOR_ME_S:
		pass_why = "a person"
		return
	var k := _nearest(body[0])
	var way := _t[k]
	var side := ((body[0] as Vector2) - _p[k]).dot(Vector2(-way.y, way.x))
	if body[4] == ME and float(before[2]) < GOES_ON and stands < WAITS_FOR_ME_S and absf(side - _o[k] - shift) < size.x / 2.0 and not _i_ride(bodies):
		pass_why = "a person"
		return
	var across := (body[2] as Vector2).x / 2.0 * absf((body[1] as Vector2).dot(way)) + (body[2] as Vector2).y / 2.0 * absf((body[1] as Vector2).cross(way))
	var to := side - across - size.x / 2.0 - (PASS_ME_GAP if body[4] == ME else PASS_GAP)
	if next_one:
		to = minf(to, shift_to)
	var half := routes.half_of(edge)
	# The far curb.
	var last := -(1.0 if routes.is_oneway(edge) else 3.0) * half + size.x / 2.0 + 0.3
	if to >= 0.0 or _o[k] + to < last:
		pass_why = "no room %.2f %.2f %.2f" % [to, _o[k], last]
		return
	var its := float(before[2])
	var needs := (float(before[1]) + size.z + (body[2] as Vector2).y + 5.0) * want / maxf(want - its, 0.5)
	if needs > PASS_MOST_M or not _straight(_u + (base if parked else 0.0), _u + base + needs, parked):
		pass_why = "a turn"
		return
	# It needs a gap in front of that body to come back: it does not pass a line of vehicles that wait.
	var past := _d[k] + ((body[0] as Vector2) - _p[k]).dot(way) + (body[2] as Vector2).y / 2.0
	if not _gap_after(bodies, past, body[4], parked, _behind):
		pass_why = "a line"
		return
	var other_half := _o[k] + to - size.x / 2.0 < -half
	if not _free(bodies, to, needs, needs / maxf(want, 1.0) if other_half else 0.0, body[4], _behind if parked else 0.0, parked):
		pass_why = "not free"
		return
	if other_half and not parked and _i_come(bodies, to, _pass_time(float(before[1]) + size.z + (body[2] as Vector2).y, its, want) + absf(to) / SHIFT_SPEED):
		pass_why = "I come"
		return
	shift_to = to
	_passes = body[4]


## The time (s) in which it comes "far" m farther than a body with the speed "its", when it speeds up from its speed now to "want".
func _pass_time(far: float, its: float, want: float) -> float:
	var faster := maxf(want - its, 0.5)
	var slower := clampf(speed - its, 0.0, faster)
	var speeds_up := (faster - slower) / SPEED_UP
	var gains := (slower + faster) / 2.0 * speeds_up
	if gains >= far:
		return (sqrt(slower * slower + 2.0 * SPEED_UP * far) - slower) / SPEED_UP
	return speeds_up + (far - gains) / faster


## True when I come toward it on the half of the road with the offset "to", and I am here in "time" s. CI run 52283617217
## (2026-12-28): a car passed a slow vehicle on a street 5 m wide, and stood nose to nose with me. It counted with its full speed from the start.
func _i_come(bodies: Array, to: float, time: float) -> bool:
	for body: Array in bodies:
		if body[4] != ME:
			continue
		var k := _nearest(body[0])
		var way := _t[k]
		var rel := (body[0] as Vector2) - _p[k]
		var its := (body[3] as Vector2).dot(way)
		var ahead := _d[k] + rel.dot(way) - _u - base
		return its < -GOES_ON and ahead > 0.0 and absf(rel.dot(Vector2(-way.y, way.x)) - to) < size.x / 2.0 + 1.0 \
				and ahead < (maxf(speed, cruise) - its) * time + STOP_GAP + size.z
	return false


## True when no body is in the way with the offset "to" on the next "far" m. With "time", also no body that
## comes toward the vehicle in this time (s). "waits": how long it stands behind a parked vehicle (s). After PUSH_OUT_S it goes out
## slowly before the two-wheelers that go its way, and after PUSH_COME_S also before those that come and are farther than
## PUSH_COME_M: they go around it (PT-92: at the busy hour one after another came past, and a truck stood behind a parked car).
func _free(bodies: Array, to: float, far: float, time: float, but := -3, waits := 0.0, parked := false) -> bool:
	var rear := _u - (size.z - base) / 2.0 - 1.0
	for body: Array in bodies:
		if body[4] == but:
			continue
		var k := _nearest(body[0])
		var way := _t[k]
		var rel := (body[0] as Vector2) - _p[k]
		var along := _d[k] + rel.dot(way)
		var side := rel.dot(Vector2(-way.y, way.x))
		var its := (body[3] as Vector2).dot(way)
		var reach := (body[2] as Vector2).y / 2.0
		var end := _u + base + far + (maxf(-its, 0.0) + 1.0) * time
		# In the mirror it sees me when I come past in the time that it needs to go out (PT-106, 2026-12-27: a truck went to the left
		# for a scooter before it, into me).
		var mirror := maxf(its - speed, 0.0) * OUT_S if body[4] == ME else 0.0
		if along + reach < rear - mirror or along - reach > end:
			continue
		# One that stands behind it is not in its way (test_wide_traffic, 2026-12-25: a truck stood 253 s behind a parked car,
		# because of the truck behind it).
		if its < GOES_ON and along + reach < _u - (size.z - base) / 2.0:
			continue
		if its > cruise and along > _u + base:
			continue
		# Around a parked vehicle, it goes slowly behind the one that goes on in front of it.
		if parked and its > GOES_ON and along - reach > _u + base + START_M / 2.0:
			continue
		# A rider who waits behind it does not hold it.
		if waits > PUSH_OUT_S and not body[5] and (body[4] != ME or its < GOES_ON) and (its > 1.0 or (its > -0.5 and along + reach < _u + base / 2.0) or (waits > PUSH_COME_S and along - reach > _u + base + PUSH_COME_M)):
			continue
		if absf(side - to) < size.x / 2.0 + (body[2] as Vector2).x / 2.0 + 0.3:
			return false
	return true


## True when it can come back to its line after the place "past" of its way (m): no body that goes its way is there.
## With "parked", the next one of a row at the curb is not in its way: it goes around that one too.
func _gap_after(bodies: Array, past: float, but: int, parked := false, waits := 0.0) -> bool:
	for body: Array in bodies:
		if body[4] == but or (parked and int(body[4]) >= STILL_ID) or (body[1] as Vector2).dot(heading) < 0.3:
			continue
		if parked and (body[5] or waits > PUSH_OUT_S) and (body[3] as Vector2).dot(heading) > GOES_ON:
			continue
		var k := _nearest(body[0])
		var way := _t[k]
		var rel := (body[0] as Vector2) - _p[k]
		var along := _d[k] + rel.dot(way)
		var half := (body[2] as Vector2).y / 2.0
		if along + half < past or along - half > past + size.z + 2.0 * STOP_GAP + 1.0:
			continue
		if absf(rel.dot(Vector2(-way.y, way.x))) < size.x / 2.0 + (body[2] as Vector2).x / 2.0 + 0.2:
			return false
	return true


## True when the way from a to b is on its lane, with no turn. "parked": also on the next lane, when it goes almost straight on.
func _straight(a: float, b: float, parked := false) -> bool:
	if _d[-1] < b:
		return false
	for i in range(_index(a), _d.size()):
		if _d[i] > b:
			break
		if _v[i] < (minf(cruise, BEND_SPEED) if parked else cruise) or (_e[i] != edge and not parked):
			return false
	return true


## Goes on by its speed, when its box then does not come nearer than LEAST_GAP to a body.
func _move(dt: float, bodies: Array) -> void:
	var keep := [_u, shift, pos, heading, edge, s]
	_touched = -3
	_u += speed * dt
	shift = move_toward(shift, shift_to, minf(SHIFT_SPEED, speed * SHIFT_PART) * dt)
	_place()
	if _touches(bodies, keep[2], keep[3], true) != -3:
		# Straight on along its line, if the step to the side is the cause.
		shift = keep[1]
		_place()
		var touched := _touches(bodies, keep[2], keep[3], true)
		if touched != -3 and speed > 1.0:
			# The free part of a long step (0.4 s at 30 km/h is 3.3 m).
			var wanted := speed
			for part: float in [0.75, 0.5, 0.25]:
				speed = wanted * part
				_u = keep[0] + speed * dt
				_place()
				if _touches(bodies, keep[2], keep[3], true) == -3:
					return
		if touched != -3:
			blocker = touched
			_touched = touched
			_u = keep[0]
			pos = keep[2]
			heading = keep[3]
			edge = keep[4]
			s = keep[5]
			speed = 0.0
			last_why = "%d touch" % blocker
			_make_room(touched)


## A wide vehicle is beside it on the same way (test_wide_traffic, 2026-12-25: a car that came back to its line after it
## passed, and the car behind that came beside it). The one farther from its line goes a little more to the side, and the
## other one waits.
func _make_room(beside: int) -> void:
	for other in others:
		if other.id != beside or other.heading.dot(heading) < 0.7:
			continue
		if not _is_outer(other):
			_holds = ASIDE_S
			return
		var last := -(1.0 if routes.is_oneway(edge) else 3.0) * routes.half_of(edge) + size.x / 2.0 + 0.3 - _o[_index(_u)]
		shift_to = minf(maxf(shift - ASIDE_M, last), shift_to)
		_beside = true
		return


func _is_outer(other: WideVehicle) -> bool:
	return absf(shift) > absf(other.shift) + 0.01 or (absf(absf(shift) - absf(other.shift)) <= 0.01 and id > other.id)


## The id of a body that the box comes nearer to than LEAST_GAP, or -3. "forward": the box goes forward. Then a body before it
## that goes the same way and has its step still to make is at its next place.
func _touches(bodies: Array, from: Vector2, its: Vector2, forward := false) -> int:
	var box := Vector2(size.x, size.z)
	for body: Array in bodies:
		var far := (size.z + (body[2] as Vector2).y) / 2.0 + 1.5
		if pos.distance_squared_to(body[0]) > far * far:
			continue
		var at: Vector2 = body[0]
		if forward and body.size() > 6 and (body[1] as Vector2).dot(its) > 0.7 and (at - from).dot(its) > size.z / 2.0:
			at += (body[1] as Vector2) * maxf((body[3] as Vector2).dot(body[1]), 0.0) * float(body[6])
		var gap := box_gap(pos, heading, box, at, body[1], body[2])
		if gap < (LEAST_GAP * 2.0 if body[4] == ME else LEAST_GAP):
			var nearer := box_gap(from, its, box, body[0], body[1], body[2]) - gap
			# Beside me too, down to LEAST_GAP: a van stood 5 s beside me at 0.15 m, and I waited for it (PT-109, 2026-12-27).
			if nearer > (ALONG_GAP if gap > (LEAST_GAP if body[4] == ME else LEAST_GAP / 2.0) else 0.0):
				return body[4]
	return -3


## The gap between two boxes (m, less than 0 when they touch): the largest gap along an axis of one of them.
static func box_gap(a: Vector2, a_heading: Vector2, a_size: Vector2, b: Vector2, b_heading: Vector2, b_size: Vector2) -> float:
	var to := b - a
	var most := -INF
	for axis: Vector2 in [a_heading, Vector2(-a_heading.y, a_heading.x), b_heading, Vector2(-b_heading.y, b_heading.x)]:
		var ra := a_size.y / 2.0 * absf(a_heading.dot(axis)) + a_size.x / 2.0 * absf(a_heading.cross(axis))
		var rb := b_size.y / 2.0 * absf(b_heading.dot(axis)) + b_size.x / 2.0 * absf(b_heading.cross(axis))
		most = maxf(most, absf(to.dot(axis)) - ra - rb)
	return most


# --- The way ---------------------------------------------------------------

func _index(u: float) -> int:
	return clampi(_d.bsearch(u), 0, _d.size() - 1)


## The point of the way that is the nearest to a place. The search starts at the distance of the
## place along the heading, and goes to the nearer point of its two neighbors.
func _nearest(at: Vector2) -> int:
	return _nearest_from(at, _index(_u + base / 2.0 + (at - pos).dot(heading)))


func _nearest_from(at: Vector2, k: int) -> int:
	var last := _p.size() - 1
	var best := at.distance_squared_to(_p[k])
	var way := 1 if k < last and at.distance_squared_to(_p[k + 1]) < best else -1
	while k + way >= 0 and k + way <= last:
		var d := at.distance_squared_to(_p[k + way])
		if d >= best:
			break
		best = d
		k += way
	return k


## The point of the way at the distance u, moved to the right by the shift.
func _at(u: float) -> Vector2:
	var k := clampi(_d.bsearch(u, false) - 1, 0, _d.size() - 2)
	var part := (u - _d[k]) / maxf(_d[k + 1] - _d[k], 0.001)
	var way := _t[k].lerp(_t[k + 1], clampf(part, 0.0, 1.0)).normalized()
	return _p[k].lerp(_p[k + 1], part) + Vector2(-way.y, way.x) * shift


func _place() -> void:
	var rear := _at(_u)
	var front := _at(_u + base)
	pos = (rear + front) / 2.0
	var way := front - rear
	if way.length_squared() > 0.01:
		heading = way.normalized()
	var k := _index(_u + base / 2.0)
	edge = _e[k]
	s = _s[k]


## Adds lanes to the way until it is AHEAD_M long, and cuts the part behind.
func _extend() -> void:
	while _lane >= 0 and (_d.is_empty() or _d[-1] < _u + AHEAD_M):
		_add_lane()
	var first := _index(_u - BEHIND_M) - 1
	if first > 20:
		_u -= _d[first]
		var zero := _d[first]
		for zone: Array in _zones:
			zone[0] -= zero
			zone[1] -= zero
		while not _zones.is_empty() and _zones[0][1] < -20.0:
			_zones.pop_front()
		_near_zone.clear()
		_p = _p.slice(first)
		_t = _t.slice(first)
		_e = _e.slice(first)
		_s = _s.slice(first)
		_o = _o.slice(first)
		_v = _v.slice(first)
		_d = _d.slice(first)
		for i in _d.size():
			_d[i] -= zero


func _add_lane() -> void:
	var lane := _lane
	var length := routes.length(lane)
	var its := ways.offset(kind_class, lane)
	var to := _pick(lane)
	var turn := ways.turn(kind_class, lane, to) if to >= 0 else PackedFloat32Array()
	var end := length - (turn[0] if to >= 0 else 0.0)
	var last := turn[2] if to >= 0 else its
	var blend := ways.blend
	var first := maxi(_p.size() - 2, 0)
	var at := _lane_from
	while true:
		var side := its + (_lane_side - its) * (1.0 - _smooth((at - _lane_from) / blend)) + (last - its) * _smooth((at - end + blend) / blend)
		var place := routes.smooth_at(lane, at)
		_add_point(place[0] + Vector2(-place[1].y, place[1].x) * side, lane, at, side)
		if at >= end - 0.01:
			break
		at = minf(at + STEP_M, end)
		if end - at < 0.3:
			at = end
	next = to
	var turn_from := _d[-1]
	if to < 0:
		# The end of the map: it stops there.
		_lane = -1
	else:
		var a := routes.smooth_at(lane, end)
		var b := routes.smooth_at(to, turn[1])
		var p0 := a[0] + Vector2(-a[1].y, a[1].x) * turn[2]
		var p3 := b[0] + Vector2(-b[1].y, b[1].x) * turn[3]
		var long := p0.distance_to(p3)
		var p1 := p0 + a[1] * long * turn[4]
		var p2 := p3 - b[1] * long * turn[4]
		var count := maxi(2, int(long / 0.5))
		for i in range(1, count):
			var part := float(i) / count
			var early := part < 0.5
			_add_point(p0.bezier_interpolate(p1, p2, p3, part), lane if early else to, end if early else turn[1], turn[2] if early else turn[3])
		_lane = to
		_lane_from = turn[1]
		_lane_side = turn[3]
	_bend(first)
	_near_zone.clear()
	if to < 0:
		_v[-1] = 0.0
	elif ways.meets(routes, lane):
		turn_from = minf(turn_from, turn_from + length - end - ways.stop_before(routes, lane))
		if not _zones.is_empty() and turn_from - _zones[-1][1] < size.z + 2.5:
			# No room for it between the two junctions: they are one zone.
			_zones[-1][1] = _d[-1]
			_zones[-1][3] = to
		else:
			_zone_count += 1
			_zones.append([turn_from, _d[-1], lane, to, _zone_count])


func _add_point(p: Vector2, lane: int, at: float, side: float) -> void:
	var d := 0.0
	if not _p.is_empty():
		d = _p[-1].distance_to(p)
		if d < 0.02:
			return
		d += _d[-1]
	_p.append(p)
	_d.append(d)
	_e.append(lane)
	_s.append(at)
	_o.append(side)
	_t.append(Vector2.RIGHT)
	_v.append(INF)


## The directions, and the most speed in the turns, from the point "first".
func _bend(first: int) -> void:
	var last := _p.size() - 1
	for i in range(first, last + 1):
		var way := _p[mini(i + 1, last)] - _p[maxi(i - 1, 0)]
		_t[i] = way.normalized() if way.length_squared() > 0.0001 else (_t[i - 1] if i > 0 else Vector2.RIGHT)
	for i in range(first, last + 1):
		var a := maxi(i - 2, 0)
		var b := mini(i + 2, last)
		var angle := absf(_t[a].angle_to(_t[b]))
		_v[i] = maxf(sqrt(SIDE_ACCEL * (_d[b] - _d[a]) / angle), TURN_LEAST) if angle > 0.05 else INF


## A lane after a lane, by the chances of the routes. A lane across a short one is not in the routes.
func _pick(lane: int) -> int:
	var some := ways.next_of(kind_class, lane)
	if some.is_empty():
		return -1
	if not plan.is_empty():
		var to := plan[0]
		plan.remove_at(0)
		if to in some:
			return to
		plan.clear()
	var all := routes.next_of(lane)
	var chances := routes.chances_of(lane)
	var total := 0.0
	var parts := PackedFloat32Array()
	for to in some:
		var k := all.find(to)
		parts.append(chances[k] if k >= 0 else PAST_CHANCE)
		total += parts[-1]
	var r: float = chance.call() * total
	for i in some.size():
		r -= parts[i]
		if r <= 0.0:
			return some[i]
	return some[some.size() - 1]


static func _smooth(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
