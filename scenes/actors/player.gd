class_name Player
extends CharacterBody3D
## The player in first person. The camera is at the eyes. The body is not visible.
##
## The player moves with "move_input" (the joystick or the keys) or walks to a
## point on the navigation mesh (tap to walk). The view turns with look() and
## with the gyroscope offset.

## The player stopped at the end of a tap walk.
signal arrived
## walk_limit stopped the player.
signal blocked
## The player walked or rode some meters (the play tests count them).
signal stepped(meters: float)
## The scooter hit a wall, a house, a person, or a stop (plan 0018, D5).
signal bumped

## A body of this group has only walls with no top (the houses of the town,
## TownField): no part of it is a step. PT-100 (plan 0036): the scooter went up
## such a wall in small steps, onto the roof.
const WALLS_GROUP := &"walls_only"

const WALK_SPEED := 1.4
const EYE_HEIGHT := 1.6
const RADIUS := 0.25
const HEIGHT := 1.7
## The player steps up on a curb or a doorstep of this height or less.
const STEP_HEIGHT := 0.25
## A body this far (m) or less into the top of a part comes up onto it after a step.
const OUT_OF_PART_M := 0.1
## The edge of a step: the floor just past a point of contact of a wall is
## not lower than the point by more than this (m).
const STEP_EDGE_M := 0.03
const GRAVITY := 9.8
const PITCH_LIMIT := 80.0
## The view turns not faster than this, so that the look is smooth (D7).
const MAX_TURN_SPEED := 300.0
const NEAR := 0.05
## A tap walk stops when the player does not move for this time.
const STUCK_SECONDS := 1.5
## During a tap walk, the view turns to the walk direction at this rate.
const WALK_TURN_RATE := 3.0
## Plan 0018, D3: the eye on the seat of a scooter, over the ground.
const RIDE_EYE := 1.45
## The point of the scooter of World under the eye: its distance behind the
## middle of the scooter (the model has its front to +Z).
const RIDE_EYE_BACK := 0.5
## The view looks at least this much down on a scooter; more on a wide
## screen, so that the handlebars show (ride_pitch()).
const RIDE_PITCH := -10.0
## The grips of the handlebars: their angle under the eye (degrees), and the room under them in the view.
const GRIP_ANGLE := 28.0
const GRIP_ROOM := 6.0
## The head turns at most this much to each side on a scooter (D3).
const HEAD_LIMIT := 100.0
## The head comes back to the front this long after the last look, when the scooter moves (D3).
const HEAD_RETURN_S := 1.0
## A scooter rides up a curb or a ramp of this height or less (D5: 15 cm). A
## road has no collision of its own: the floor under it is the ground, and
## the surface of the road is RoadBuilder.LIFT over it. So a curb of 15 cm
## (RoadBuilder.CURB) is 19 cm over the floor of the road.
const RIDE_STEP := RoadBuilder.CURB + RoadBuilder.LIFT + 0.01
## A drop of more than this in front of the wheels stops the scooter (stairs,
## a wall over the sand). A curb down to a road is 19 cm.
const RIDE_DROP := 0.22
## One curb alone can be this high. The end of the median of Quang Trung, at Hạ Long, is 0.14 m to 0.18 m above the road on its
## east side, and 0.24 m to 0.32 m on its west side, because the street slopes across (I measured the floor there). My scooter
## went up on the east side, and could not go down on the west side (PT-85, 2026-12-26). Such a curb has no other step of
## STAIR_STEP or more in the TREAD m before it and the CURB_AFTER m after it.
const CURB_DROP := 0.35
const CURB_AFTER := 0.5
const STAIR_STEP := 0.08
const TREAD := 0.15
## The slope of a street that _drop_ahead() counts is at most this one.
const RIDE_SLOPE := 0.2
## The second look at the floor under a point is this far beside it (m).
const FLOOR_ASIDE := Vector3(0.01, 0.0, 0.007)
## The capsule along the scooter: its radius and its length.
const RIDE_RADIUS := 0.33
## So far under the ground, with no floor below, my body goes back up on the ground (m).
const UNDER_M := 0.3
const RIDE_LENGTH := 1.9
## The distance from the middle of the scooter to each axle (m).
const AXLE := 0.63
## After a step up, the scooter keeps its height for at most this distance (m)
## until a floor is under it (report 0018, D-0018-01).
const CLIMB_MAX := 1.2
## The view and the model follow a step up in this time (s), not in one frame.
const STEP_VIEW_S := 0.15

## The joystick or key input: x is to the right, y is forward. The length is 1 or less.
var move_input := Vector2.ZERO
## True when move_input comes from the keys (plan 0018, D11: on a scooter the
## tight turn starts after 0.4 s of A or D held).
var move_from_keys := false
## True during a tap walk.
var walking := false
## False in a world without a navigation mesh: a tap walk then goes straight to the point.
var use_navigation := true
## When it is set, the player cannot go to a point where walk_limit.call(point, from) is false.
var walk_limit: Callable
## The view direction that the input asks for, in degrees.
var target_yaw := -90.0
var target_pitch := 0.0
## The view direction now, in degrees, after the smooth turn.
var yaw := -90.0
var pitch := 0.0
## The extra view turn from the gyroscope, in degrees.
var gyro_yaw := 0.0
var gyro_pitch := 0.0
var head: Node3D
var camera: Camera3D
var _agent: NavigationAgent3D
var _target := Vector3.ZERO
var _stuck_time := 0.0
## Plan 0018: the motion of the scooter while the player rides, else null.
var ride: ScooterMotion = null
## The scooter of World under the player while the player rides.
var ride_model: WorldModel = null
## Plan 0037, step 4: the light of my scooter at night.
var _ride_light: MeshInstance3D = null
## When it is set, a scooter cannot go to a point where ride_limit.call(point, from) is false (the water, the sand, the stairs).
var ride_limit: Callable
## The height of the ground of the world at x, z (m). When it is set, the player never falls through the ground (_stay_on_ground()).
var ground_at: Callable
## While true, a scooter that stands does not start (the world near it is not
## ready yet: report 0018, D-0018-03). A scooter that moves goes on.
var ride_hold := false
## The turn of the head from the front of the scooter, in degrees (D3).
var head_offset := 0.0
## The pitch of the ground under the two wheels, in degrees (R5).
var ground_pitch := 0.0
var _look_idle := 0.0
## While more than 0: the scooter climbs a curb (the distance that is left, m).
var _climb := 0.0
## The facts of the last hit of the scooter (the play tests write them): the
## shape that it hit, the normal and the height of the contact, the speed, and
## why a step up did not occur.
var hit_note := ""
var _step_note := ""
var _drop_note := ""
## The view and the model are this far under the body after a step up (m, 0 or less).
var _step_view := 0.0
var _walk_shape: CollisionShape3D
## The query of up_out_of_parts(): the capsule 2 cm smaller, against the parts.
var _part_query: PhysicsShapeQueryParameters3D
var _ride_shape: CollisionShape3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.FLOOR | Layers.SOLID | Layers.MOVING
	# A vehicle that touches me does not carry me. The engine takes the last body that I touched as a floor that moves, and the bodies
	# of the traffic go from one vehicle to another: my scooter went 5 to 7 m in one step (PT-98, 2026-12-27).
	platform_floor_layers = Layers.FLOOR | Layers.SOLID
	floor_snap_length = STEP_HEIGHT + 0.05
	floor_max_angle = deg_to_rad(40.0)
	safe_margin = 0.01
	var shape := CollisionShape3D.new()
	shape.name = "Capsule"
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HEIGHT
	shape.shape = capsule
	shape.position = Vector3(0, HEIGHT / 2.0, 0)
	add_child(shape)
	_walk_shape = shape
	# Plan 0018, D4: a capsule along the scooter, off while the player walks.
	_ride_shape = CollisionShape3D.new()
	_ride_shape.name = "RideCapsule"
	var long := CapsuleShape3D.new()
	long.radius = RIDE_RADIUS
	long.height = RIDE_LENGTH
	_ride_shape.shape = long
	_ride_shape.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, RIDE_RADIUS, -RIDE_EYE_BACK))
	_ride_shape.disabled = true
	add_child(_ride_shape)
	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, EYE_HEIGHT, 0)
	add_child(head)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.near = NEAR
	camera.far = 4000.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = 75.0
	camera.current = true
	head.add_child(camera)
	_agent = NavigationAgent3D.new()
	_agent.name = "Agent"
	_agent.radius = RADIUS
	_agent.height = HEIGHT
	_agent.path_desired_distance = 0.3
	_agent.target_desired_distance = 0.1
	_agent.avoidance_enabled = false
	add_child(_agent)
	_apply_view()


## Puts the player at the point at once, with no walk, and looks in the direction (degrees).
func place(point: Vector3, view_yaw: float, view_pitch := 0.0) -> void:
	walking = false
	velocity = Vector3.ZERO
	global_position = point
	_target = point
	target_yaw = view_yaw
	yaw = view_yaw
	target_pitch = view_pitch
	pitch = view_pitch
	if ride != null:
		ride.heading = view_yaw
		ride.speed = 0.0
		head_offset = 0.0
		# On the seat the view looks down to the handlebars (D3; report 0018, D-0018-01).
		target_pitch = ride_pitch() + view_pitch
		pitch = target_pitch
		_end_climb()
	_apply_view()


# --- The scooter (plan 0018) ---------------------------------------------

## True while the player rides a scooter.
func is_riding() -> bool:
	return ride != null


## Gets on the scooter: "model" is a WorldModel of the scooter, "at" the
## transform of the scooter in the world (its front to +Z). The player sits
## on it, and the body becomes a capsule along it (D4).
func start_ride(model: WorldModel, at: Transform3D) -> void:
	walking = false
	velocity = Vector3.ZERO
	var front := at.basis.z
	var heading := rad_to_deg(atan2(-front.x, -front.z))
	ride = ScooterMotion.new()
	ride.heading = heading
	ride_model = model
	if model.get_parent() != null:
		model.get_parent().remove_child(model)
	add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -RIDE_EYE_BACK))
	model.set_pose({"stand": 0.0, "side_stand": 0.0, "fork": 0.0})
	_ride_light = VehicleLight.node_for(Vector3(2.0 * RIDE_RADIUS, 1.1, RIDE_LENGTH))
	model.add_child(_ride_light)
	# The eye over the seat: the middle of the scooter is RIDE_EYE_BACK in front of the eye.
	var middle := at.origin
	global_position = middle - ride.forward() * RIDE_EYE_BACK
	_walk_shape.disabled = true
	_ride_shape.disabled = false
	floor_snap_length = RIDE_STEP + 0.1
	floor_max_angle = deg_to_rad(25.0)
	head.position = Vector3(0, RIDE_EYE, 0)
	head_offset = 0.0
	yaw = heading
	target_yaw = heading
	target_pitch = ride_pitch()
	pitch = target_pitch
	ground_pitch = 0.0
	_look_idle = 0.0
	_end_climb()
	_apply_view()


## True during the climb of a curb: the scooter is up at the height of the
## step until a floor is under it.
func is_climbing() -> bool:
	return _climb > 0.0


## Stops a climb at once (a new place, get on, get off).
func _end_climb() -> void:
	_climb = 0.0
	_step_view = 0.0
	if ride != null:
		floor_snap_length = RIDE_STEP + 0.1


## Gets off (D9): returns the scooter model and its transform in the world
## (its front to +Z). The caller parks it. The player stands at the left side.
func end_ride() -> Dictionary:
	if ride == null:
		return {}
	_end_climb()
	var model := ride_model
	model.position = Vector3(0, 0, -RIDE_EYE_BACK)
	var at := model.global_transform
	# The model leans and follows the ground: it stands up straight on its stand.
	var front := ride.forward()
	at = Transform3D(Basis.looking_at(-front, Vector3.UP), at.origin)
	remove_child(model)
	var heading := ride.heading
	ride = null
	ride_model = null
	if _ride_light != null:
		_ride_light.queue_free()
		_ride_light = null
	_ride_shape.disabled = true
	_walk_shape.disabled = false
	floor_snap_length = STEP_HEIGHT + 0.05
	floor_max_angle = deg_to_rad(40.0)
	head.position = Vector3(0, EYE_HEIGHT, 0)
	head.rotation = Vector3.ZERO
	head_offset = 0.0
	ground_pitch = 0.0
	velocity = Vector3.ZERO
	# The left side of the scooter, away from the traffic (D9); the right side when the left is not free.
	var left := Vector3.UP.cross(front).normalized()
	var spot := at.origin + left * 0.75
	for side: Vector3 in [left, -left]:
		var place_at := at.origin + side * 0.75
		place_at.y = global_position.y
		var xform := Transform3D(Basis(), place_at + Vector3(0, 0.05, 0))
		if not test_move(xform, Vector3(0, 0.01, 0)):
			spot = place_at
			break
	place(Vector3(spot.x, global_position.y + 0.05, spot.z), heading, 0.0)
	return {"model": model, "transform": at}


## The pitch of the view on a scooter (D3): the grips of the handlebars show
## at the bottom of the view at each aspect of the screen. The camera keeps
## the horizontal field of view, so a wide screen sees less up and down.
func ride_pitch() -> float:
	var size := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16, 9)
	var half := rad_to_deg(atan(tan(deg_to_rad(camera.fov / 2.0)) * size.y / maxf(size.x, 1.0)))
	return clampf(-(GRIP_ANGLE - half + GRIP_ROOM), -25.0, RIDE_PITCH)


## The speed of the scooter in km/h, or 0.
func ride_speed_kmh() -> float:
	return ride.speed_kmh() if ride != null else 0.0


## The middle of the scooter under the player.
func ride_middle() -> Vector3:
	if ride == null:
		return global_position
	return global_position + ride.forward() * RIDE_EYE_BACK


func _ride_physics(delta: float) -> void:
	var start := global_position
	var input := move_input
	if ride_hold and absf(ride.speed) < 0.05:
		input = Vector2.ZERO
	ride.step(delta, maxf(input.y, 0.0), maxf(-input.y, 0.0), input.x, move_from_keys)
	rotation = Vector3(0, deg_to_rad(ride.heading), 0)
	var v := ride.velocity()
	velocity.x = v.x
	velocity.z = v.z
	if is_on_floor() or _climb > 0.0:
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	var wanted := Vector3(v.x, 0, v.z) * delta
	# Stairs down, a wall over the sand: a drop in front of the wheels stops the scooter.
	# Not during the climb of a curb: the body is up at the height of the step
	# there, not on a floor, and a move back ends the climb on the road
	# (_climb_on()); a brake on the curb gave a bump (CI of plan 0018, PT-80 run 2).
	if _climb <= 0.0 and absf(ride.speed) > 0.01 and _drop_ahead(signf(ride.speed), wanted.length()):
		hit_note = "%.1f km/h; a drop ahead: %s" % [ride.speed * 3.6, _drop_note]
		_hit()
		velocity.x = 0.0
		velocity.z = 0.0
		wanted = Vector3.ZERO
	move_and_slide()
	# D5: the water, the sand, and the stairs, at the leading wheel (the front
	# wheel, or the rear wheel when the scooter goes back), so that the
	# scooter stops before it goes there (report 0018, D-0018-04).
	var lead := ride.forward() * (AXLE if ride.speed >= 0.0 else -AXLE) + ride.forward() * RIDE_EYE_BACK
	var limited: bool = ride_limit.is_valid() and not ride_limit.call(global_position + lead, start + lead)
	if limited:
		var limiter := ride_limit.get_object()
		hit_note = "%.1f km/h; the limit of the ride: %s" % [ride.speed * 3.6, limiter.get("refusal") if limiter != null else "?"]
		global_position = Vector3(start.x, global_position.y, start.z)
		# The bump and its caption; not the caption of a walk into the water
		# ("blocked"), which showed at the sand and the stairs (report 0018).
		_hit()
	elif wanted.length() > 0.0001 and is_on_wall():
		var moved := Vector3(global_position.x - start.x, 0, global_position.z - start.z)
		# A curb or a ramp goes up at each angle: also at a small angle, where the
		# scooter slid along it (report 0018, D-0018-01).
		var stepped_up := false
		_step_note = "not a step (the ground)"
		if _wall_is_step():
			_step_note = ""
			var before_y := global_position.y
			_try_ride_step(wanted - moved)
			stepped_up = global_position.y > before_y + 0.01
		# A hit: the scooter goes into a wall at more than 30° from its face, or
		# stops (D5). Along a wall (a smaller angle) it slides.
		var into := _into_wall(wanted.normalized()) > 0.5 or moved.length() < wanted.length() * 0.5
		if into and not stepped_up:
			hit_note = "%.1f km/h; %s; %s" % [ride.speed * 3.6, _contacts_text(), _step_note]
			_hit()
			velocity.x = 0.0
			velocity.z = 0.0
	_stay_on_ground()
	var rode := Vector2(global_position.x - start.x, global_position.z - start.z).length()
	if _climb > 0.0:
		_climb_on(rode)
	_update_ground_pitch()
	if rode > 0.0001:
		stepped.emit(rode)


## A vehicle that comes into my body can push it down through the ground, and there the body fell for all time (PT-91; PT-99
## in CI run 51785287946: 78 m under Lê Hồng Phong). When my body is UNDER_M under the ground and no floor is below it, it goes
## back up on the ground. A cut in the ground with its own floor (a stair, a cellar) is no such place.
func _stay_on_ground() -> void:
	if not ground_at.is_valid():
		return
	var ground: float = ground_at.call(global_position.x, global_position.z)
	if global_position.y > ground - UNDER_M or _floor_under(global_position, global_position.y + 0.1) > -INF:
		return
	global_position.y = ground + 0.05
	velocity.y = 0.0


## The largest part of the direction that goes into a wall of the last move
## (0: along the wall, 1: straight into it).
func _into_wall(direction: Vector3) -> float:
	var most := 0.0
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if normal.y > 0.7:
			continue
		var flat := Vector3(normal.x, 0.0, normal.z)
		if flat.length() < 0.01:
			continue
		most = maxf(most, -direction.dot(flat.normalized()))
	return most


## Stops the scooter at a hit, with the sound of a bump when it moved.
func _hit() -> void:
	if absf(ride.speed) > 0.3:
		bumped.emit()
	ride.stop()


## True when the ground in front of the front wheel (or behind the rear wheel
## when the scooter goes back) is more than RIDE_DROP lower than the scooter (one high curb alone: CURB_DROP).
func _drop_ahead(direction: float, step: float) -> bool:
	var middle := ride_middle()
	var front := ride.forward() * direction
	var point := middle + front * (AXLE + 0.25 + step)
	var floor_y := _floor_under(point, global_position.y + RIDE_STEP + 0.3)
	# From the floor under the middle of the scooter, when it is lower than the
	# body: at the edge of a curb (the body up at the height of the step, or on
	# the edge), the middle is over the road, and the road behind is no drop
	# (CI of plan 0018, PT-80 run 2). On stairs down the middle is on the top step.
	var here := minf(global_position.y, _floor_under(middle, global_position.y + 0.3))
	if here == -INF:
		here = global_position.y
	_drop_note = "the floor at %.3f m under %s, the floor under the middle at %.3f m, the scooter at %.3f m" % [
			floor_y, point, here, global_position.y]
	if floor_y >= here - RIDE_DROP:
		return false
	var slope := _slope_down(middle, global_position.y + 0.3, front)
	if floor_y >= here - RIDE_DROP - slope * (AXLE + 0.25 + step):
		return false
	if floor_y < here - CURB_DROP - slope * (AXLE + 0.25 + step):
		return true
	# One high curb: no second step just before it or after it, as on a stair.
	var before := _floor_under(point - front * TREAD, here + 0.3)
	if before > floor_y + STAIR_STEP and before < here - STAIR_STEP - slope * (AXLE + 0.25 + step):
		return true
	return _floor_under(point + front * CURB_AFTER, floor_y + 0.3) < floor_y - STAIR_STEP - slope * CURB_AFTER


## How much the floor under a point goes down in a direction (m for each m, 0 to RIDE_SLOPE). Its floor is flat on a stair, so a
## stair stays a drop. A curb of 17 cm on a street that goes down has 23 cm from the middle of the scooter to a point before its
## front wheel: my scooter stood on the sidewalk of Hạ Long and could not go down to the road (PT-85, 2026-12-26).
func _slope_down(point: Vector3, top: float, direction: Vector3) -> float:
	var from := Vector3(point.x, top, point.z)
	var query := PhysicsRayQueryParameters3D.create(from, from - Vector3(0.0, 3.0, 0.0), Layers.FLOOR | Layers.SOLID)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
		return 0.0
	return clampf((hit.normal as Vector3).dot(direction) / (hit.normal as Vector3).y, 0.0, RIDE_SLOPE)


## The height of the floor under the point, from "top" down, or -INF. A ray
## straight down exactly beside a line of the samples of the ground goes between
## two triangles of its HeightMapShape3D: when it hits nothing, a second ray goes
## down FLOOR_ASIDE from it (report 0035, audit 5: the scooter stopped at "no
## floor" on the flat Hạ Long).
func _floor_under(point: Vector3, top: float) -> float:
	for aside: Vector3 in [Vector3.ZERO, FLOOR_ASIDE]:
		var from := Vector3(point.x, top, point.z) + aside
		var query := PhysicsRayQueryParameters3D.create(from, from - Vector3(0.0, 3.0, 0.0), Layers.FLOOR | Layers.SOLID)
		query.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			return float(hit.position.y)
	return -INF


## A curb or a ramp of RIDE_STEP or less: up, and on. A stair (a second step
## right after the first) stops the scooter (D5).
func _try_ride_step(motion: Vector3) -> void:
	var up := Vector3(0, RIDE_STEP, 0)
	if test_move(global_transform, up):
		_step_note = "no room above"
		return
	var raised := global_transform.translated(up)
	if test_move(raised, motion):
		_step_note = "higher than a step"
		return
	# A stair: the floor 0.5 m further on is one more step up (a slope after a curb is not).
	var ahead := ride_middle() + Vector3(motion.x, 0.0, motion.z).normalized() * (AXLE + 0.75)
	if _floor_under(ahead, global_position.y + 2.0 * RIDE_STEP + 0.3) > global_position.y + RIDE_STEP + 0.1:
		_step_note = "a stair"
		return
	var lead := ride.forward() * (AXLE + RIDE_EYE_BACK)
	if ride_limit.is_valid() and not ride_limit.call(global_position + motion + lead, global_position + lead):
		_step_note = "a limit of the ride"
		return
	var before_y := global_position.y
	global_position += up + motion
	if _floor_ahead_of_step():
		apply_floor_snap()
	else:
		# The round front of the capsule is still over the edge: at a low speed the
		# step of one frame is a few cm, and a snap down puts it on the edge again
		# (the scooter stuck across the curb, report 0018, D-0018-01). It keeps its
		# height until a floor is under it.
		_climb = CLIMB_MAX
		floor_snap_length = 0.0
	_step_view -= global_position.y - before_y


## True when the round end of the capsule in front (in the direction of the
## motion) is over a floor near the height of the body: the top of the curb,
## not the road under its edge. Then a snap down puts the scooter on the curb.
func _floor_ahead_of_step() -> bool:
	var direction := ride.forward() * (1.0 if ride.speed >= 0.0 else -1.0)
	var end := ride_middle() + direction * (RIDE_LENGTH / 2.0 - RIDE_RADIUS)
	var floor_y := _floor_under(end, global_position.y + 0.3)
	return floor_y >= global_position.y - RIDE_STEP + 0.03


## The climb of a curb: on until a floor is under the body, then down onto it.
## A climb ends also after CLIMB_MAX, or when the scooter goes back.
func _climb_on(rode: float) -> void:
	_climb -= rode
	if _floor_ahead_of_step() or _climb <= 0.0 or ride.speed < 0.0:
		_climb = 0.0
		floor_snap_length = RIDE_STEP + 0.1
		var before_y := global_position.y
		apply_floor_snap()
		_step_view -= global_position.y - before_y


## R5: the pitch of the scooter from the ground under its two wheels.
func _update_ground_pitch() -> void:
	var middle := ride_middle()
	var front := ride.forward()
	var top := global_position.y + 1.0
	var a := _floor_under(middle + front * AXLE, top)
	var b := _floor_under(middle - front * AXLE, top)
	if a == -INF or b == -INF:
		return
	ground_pitch = rad_to_deg(atan2(a - b, 2.0 * AXLE))


## Turns the view by a drag or a key. The values are in degrees.
func look(delta_yaw: float, delta_pitch: float) -> void:
	if ride != null:
		# On a scooter the head turns, up to HEAD_LIMIT to each side (D3).
		head_offset = clampf(head_offset + delta_yaw, -HEAD_LIMIT, HEAD_LIMIT)
		target_pitch = clampf(target_pitch + delta_pitch, -PITCH_LIMIT, PITCH_LIMIT)
		_look_idle = 0.0
		return
	target_yaw += delta_yaw
	target_pitch = clampf(target_pitch + delta_pitch, -PITCH_LIMIT, PITCH_LIMIT)


## Returns the point on the navigation mesh that is nearest to the point.
func nearest_walk_point(point: Vector3) -> Vector3:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return point
	return NavigationServer3D.map_get_closest_point(map, point)


## Walks to the point on the navigation mesh (tap to walk).
func walk_to(point: Vector3) -> void:
	if not use_navigation:
		_target = point
		walking = true
		_stuck_time = 0.0
		return
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		await get_tree().physics_frame
	_target = nearest_walk_point(point)
	_agent.target_position = _target
	walking = true
	_stuck_time = 0.0


## Stops a tap walk without the "arrived" signal.
func stop() -> void:
	walking = false
	_agent.target_position = global_position


func target() -> Vector3:
	return _target


## The position of the eyes.
func eye_position() -> Vector3:
	return camera.global_position


## The direction of the view.
func view_forward() -> Vector3:
	return -camera.global_basis.z


func _physics_process(delta: float) -> void:
	if ride != null:
		_ride_physics(delta)
		return
	var start := global_position
	var horizontal := Vector3.ZERO
	if move_input.length() > 0.01:
		walking = false
		var basis_yaw := Basis(Vector3.UP, deg_to_rad(yaw + gyro_yaw))
		var direction := basis_yaw * Vector3(move_input.x, 0, -move_input.y)
		horizontal = direction * WALK_SPEED
	elif walking:
		horizontal = _walk_velocity(delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	var wanted := horizontal * delta
	move_and_slide()
	var limited: bool = walk_limit.is_valid() and not walk_limit.call(global_position, start)
	if limited:
		global_position = Vector3(start.x, global_position.y, start.z)
		velocity = Vector3.ZERO
		if walking:
			walking = false
			arrived.emit()
		blocked.emit()
	# Step up on a curb or a doorstep when a low wall stops the player. A steep
	# slope of the ground (a height map) is not a step.
	if horizontal.length() > 0.01 and is_on_wall() and _wall_is_step():
		var moved := Vector3(global_position.x - start.x, 0, global_position.z - start.z)
		if moved.length() < wanted.length() * 0.5:
			_try_step(wanted - moved)
	# On a walkable slope of a height map, move_and_slide can stop: the motion
	# hits the floor triangle (also reported as a wall) and does not slide (the
	# edge of the Hải Đăng road at a hairpin, PT-36). When all the contacts are
	# walkable, a small step up goes on. A slope steeper than floor_max_angle
	# still stops the player.
	elif horizontal.length() > 0.01 and not limited and is_on_floor() and _contacts_are_walkable():
		var moved := Vector3(global_position.x - start.x, 0, global_position.z - start.z)
		if moved.length() < wanted.length() * 0.1:
			_try_step(wanted - moved)
	up_out_of_parts()
	_stay_on_ground()
	var walked := Vector2(global_position.x - start.x, global_position.z - start.z).length()
	if walked > 0.0001:
		stepped.emit(walked)
	if walking:
		_check_arrival(walked, delta)


func _walk_velocity(_delta: float) -> Vector3:
	var next := _target
	if use_navigation:
		if _agent.is_navigation_finished():
			return Vector3.ZERO
		next = _agent.get_next_path_position()
	var to_next := Vector3(next.x - global_position.x, 0, next.z - global_position.z)
	if to_next.length() < 0.001:
		return Vector3.ZERO
	var direction := to_next.normalized()
	# The view turns to the walk direction, as a person looks where they walk.
	var walk_yaw := rad_to_deg(atan2(-direction.x, -direction.z))
	target_yaw += wrapf(walk_yaw - (target_yaw + gyro_yaw), -180.0, 180.0) * minf(1.0, WALK_TURN_RATE * _delta)
	var speed := WALK_SPEED
	var left := Vector2(_target.x - global_position.x, _target.z - global_position.z).length()
	if left < WALK_SPEED * _delta:
		speed = left / maxf(_delta, 0.001)
	return direction * speed


func _check_arrival(walked: float, delta: float) -> void:
	var left := Vector2(_target.x - global_position.x, _target.z - global_position.z).length()
	if left < 0.12 or (use_navigation and _agent.is_navigation_finished()):
		walking = false
		arrived.emit()
		return
	_stuck_time = _stuck_time + delta if walked < 0.2 * WALK_SPEED * delta else 0.0
	if _stuck_time > STUCK_SECONDS:
		walking = false
		arrived.emit()


## The contacts of the last move: the shape, the normal, and the height over the scooter.
func _contacts_text() -> String:
	var parts: Array[String] = []
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		# One move can have more than one contact: a floor and a wall.
		for k in collision.get_collision_count():
			var body := collision.get_collider(k) as CollisionObject3D
			var shape_name := "?"
			if body != null:
				var shape := body.shape_owner_get_shape(body.shape_find_owner(collision.get_collider_shape_index(k)), 0)
				shape_name = "%s/%s" % [body.name, shape.get_class() if shape != null else "?"]
			var n := collision.get_normal(k)
			parts.append("%s n(%.2f, %.2f, %.2f) at %+.2f m" % [shape_name, n.x, n.y, n.z, collision.get_position(k).y - global_position.y])
	return ", ".join(parts)


func _wall_is_step() -> bool:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		# The round front of the scooter touches a low edge (3 cm to 10 cm) at 25° to 45°: that is no floor for it, and it goes up on it.
		if collision.get_angle(0, up_direction) <= floor_max_angle:
			continue
		var owner_id := collision.get_collider_shape_index()
		var body := collision.get_collider() as CollisionObject3D
		# A person or a vehicle is no step: in very small moves the scooter went up on the roof of a car, one
		# step after the other (PT-106, plan 0037).
		if body == null or body.is_in_group(WALLS_GROUP) or body.collision_layer == Layers.MOVING:
			continue
		var shape := body.shape_owner_get_shape(body.shape_find_owner(owner_id), 0)
		if not shape is HeightMapShape3D:
			return true
	return false


## True when each contact of the last move_and_slide is a walkable floor (not steeper than floor_max_angle).
func _contacts_are_walkable() -> bool:
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_angle(0, up_direction) > floor_max_angle:
			return false
	return true


## The floor snap of a step can put the body a few cm into the flat top of a
## part where the part meets a steep slope of the ground (PT-74, CI run
## 49122663822: on the land end of the jetty of Cầu Đá the ground is a slope of
## 35° under the deck, and the body was 2.5 cm to 4 cm under the top of the deck
## for one step). Then the body comes up onto the top. A body in a wall at its
## side, or deeper in a part than OUT_OF_PART_M, stays where it is.
func up_out_of_parts() -> void:
	if not _in_part(global_position):
		return
	var up := Vector3(0, OUT_OF_PART_M, 0)
	var raised := global_transform.translated(up)
	if _in_part(raised.origin):
		return
	var hit := KinematicCollision3D.new()
	if not test_move(raised, -up, hit):
		return
	var top := raised.origin + hit.get_travel()
	if top.y <= global_position.y or _in_part(top):
		return
	global_position = top


## True when the body at the point, 2 cm smaller than its capsule, is in a part
## (not the ground, not a person or a vehicle).
func _in_part(point: Vector3) -> bool:
	if _part_query == null:
		var capsule := CapsuleShape3D.new()
		capsule.radius = RADIUS - 0.02
		capsule.height = HEIGHT - 0.04
		_part_query = PhysicsShapeQueryParameters3D.new()
		_part_query.shape = capsule
		_part_query.exclude = [get_rid()]
		_part_query.collision_mask = Layers.SOLID
	_part_query.transform = Transform3D(Basis(), point + Vector3(0, HEIGHT / 2.0, 0))
	return not get_world_3d().direct_space_state.intersect_shape(_part_query, 1).is_empty()


## The rise of the step in front of the body (m): the highest floor that is
## over the feet and not more than STEP_HEIGHT over them, or 0. One ray down
## 0.30 m in front of the middle of the body, and one at each edge of a step
## that the body touches. The top of a thin border is near the body: the body
## touches a border of 0.18 m at 0.24 m from its middle, and a border of 4 cm
## is not under the point 0.30 m in front (PT-74, CI run 49137428653, run 4:
## the border of a bed of the park). A point of contact is the edge of a step
## when the floor 1 cm past it is at its height or higher. A person or a post
## has no floor there: a contact with a body does not make a step on the
## slope of the ground behind it (a ray at each point in front of the body
## found that slope, and the player went into a walker in PT-74, run 2).
func _step_rise(motion: Vector3) -> float:
	var forward := Vector3(motion.x, 0.0, motion.z).normalized()
	var top := global_position.y + STEP_HEIGHT + 0.05
	var ahead := _floor_under(global_position + forward * (RADIUS + 0.05), top) - global_position.y + safe_margin
	# A floor in front that is higher than a step: no step.
	if ahead > STEP_HEIGHT + safe_margin:
		return 0.0
	var rise := maxf(ahead, 0.0)
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision.get_normal().y > 0.7:
			continue
		var contact := collision.get_position()
		var floor_y := _floor_under(contact + forward * 0.01, top)
		if floor_y < contact.y - STEP_EDGE_M:
			continue
		var up := floor_y - global_position.y + safe_margin
		if up <= STEP_HEIGHT + safe_margin:
			rise = maxf(rise, up)
	return rise


func _try_step(motion: Vector3) -> void:
	# The body goes up to the top of the step, not higher: the floor under the
	# front of the body, over the feet and not more than STEP_HEIGHT over them.
	# Before, the body went up STEP_HEIGHT and the snap after it did nothing
	# (apply_floor_snap() does nothing while the body is on the floor of the last
	# move), so the body was in the air up to 0.25 m over the floor for some
	# frames (PT-09, CI run 49122663822: 0.26 m in the hẻm). With no higher floor
	# in front (a person or a post stops the body), there is no step.
	var rise := _step_rise(motion)
	if rise < 0.02:
		return
	var up := Vector3(0, rise, 0)
	if test_move(global_transform, up):
		return
	var raised := global_transform.translated(up)
	if test_move(raised, motion):
		return
	if walk_limit.is_valid() and not walk_limit.call(global_position + motion, global_position):
		return
	global_position += up + motion
	velocity.y = 0.0


func _process(delta: float) -> void:
	if ride != null:
		_ride_view(delta)
		return
	# The smooth look: the view turns to the target, not faster than the limit.
	var max_step := MAX_TURN_SPEED * delta
	var yaw_error := wrapf(target_yaw - yaw, -180.0, 180.0)
	yaw += clampf(yaw_error * minf(1.0, 18.0 * delta), -max_step, max_step)
	var pitch_error := target_pitch - pitch
	pitch += clampf(pitch_error * minf(1.0, 18.0 * delta), -max_step, max_step)
	_apply_view()


## The view on a scooter (D3): the head turns on the scooter and comes back to
## the front 1 s after the last look while the scooter moves; the view
## follows the ground and leans into a turn. The scooter of World shows its
## wheels, its handlebars, and its fork (R5).
func _ride_view(delta: float) -> void:
	_look_idle += delta
	if _look_idle > HEAD_RETURN_S and absf(ride.speed) > 0.5:
		head_offset = move_toward(head_offset, 0.0, 120.0 * delta)
		target_pitch = move_toward(target_pitch, ride_pitch(), 60.0 * delta)
	var max_step := MAX_TURN_SPEED * delta
	pitch += clampf((target_pitch - pitch) * minf(1.0, 18.0 * delta), -max_step, max_step)
	yaw = ride.heading + head_offset
	target_yaw = yaw
	# A step up: the view and the model come up in STEP_VIEW_S, not in one frame.
	_step_view = clampf(move_toward(_step_view, 0.0, (RIDE_STEP / STEP_VIEW_S) * delta), -2.0 * RIDE_STEP, 2.0 * RIDE_STEP)
	head.position = Vector3(0, RIDE_EYE + _step_view, 0)
	if ride_model != null:
		# The rider and the scooter are one body: the pitch of the ground turns the
		# model about the eye, as it turns the view, so that the handlebars keep
		# their place in the view (D3; on a curb the pitch is about 9°, and a turn
		# about the base of the model put the grips under the view, D-0018-01).
		var pivot := Vector3(0, RIDE_EYE + _step_view, 0)
		var base := Vector3(0, _step_view, -RIDE_EYE_BACK)
		ride_model.position = pivot + Basis(Vector3.RIGHT, deg_to_rad(ground_pitch)) * (base - pivot)
		ride_model.set_pose({"fork": -ride.steer, "front_wheel": ride.wheel_turn, "rear_wheel": ride.wheel_turn})
		# Turned by PI: the pitch and the lean of the model have the other sign.
		ride_model.rotation = Vector3(deg_to_rad(-ground_pitch), PI, deg_to_rad(ride.lean))
		if _ride_light != null:
			_ride_light.visible = WorldMaterials.shared().lamps
	_apply_view()


func _apply_view() -> void:
	if head == null:
		return
	if ride != null:
		rotation = Vector3(0, deg_to_rad(ride.heading), 0)
		head.rotation = Vector3(deg_to_rad(clampf(pitch + gyro_pitch + ground_pitch, -PITCH_LIMIT, PITCH_LIMIT)),
				deg_to_rad(head_offset + gyro_yaw), deg_to_rad(-ride.lean))
		return
	rotation = Vector3(0, deg_to_rad(yaw + gyro_yaw), 0)
	head.rotation = Vector3(deg_to_rad(clampf(pitch + gyro_pitch, -PITCH_LIMIT, PITCH_LIMIT)), 0, 0)
