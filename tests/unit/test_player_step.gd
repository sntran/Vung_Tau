extends GutTest
## A step up of the player goes to the top of the step, not higher (PT-09, CI
## run 49122663822, run 8: after a walk in the hẻm the player was 0.26 m over
## the floor and fell. Player._try_step() raised the body by STEP_HEIGHT and
## called apply_floor_snap(), which does nothing while the body is on the floor
## of the last move: the body went up 0.25 m and fell back in the next frames).

## The height of the curb (m).
const CURB := 0.15

var _player: Player


func before_each() -> void:
	# A flat floor at y 0, and a curb of CURB along the z axis from x 1 m.
	var ground := StaticBody3D.new()
	ground.collision_layer = Layers.FLOOR
	ground.collision_mask = 0
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(20.0, 0.2, 20.0)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0.0, -0.1, 0.0)
	ground.add_child(floor_shape)
	add_child_autofree(ground)
	var curb := StaticBody3D.new()
	curb.collision_layer = Layers.SOLID
	curb.collision_mask = 0
	var curb_shape := CollisionShape3D.new()
	var curb_box := BoxShape3D.new()
	curb_box.size = Vector3(4.0, CURB, 20.0)
	curb_shape.shape = curb_box
	curb_shape.position = Vector3(3.0, CURB / 2.0, 0.0)
	curb.add_child(curb_shape)
	add_child_autofree(curb)
	_player = Player.new()
	add_child_autofree(_player)
	# Along +x: the yaw of -90° turns the forward (-z) to +x.
	_player.place(Vector3(0.0, 0.02, 0.0), -90.0)
	await wait_physics_frames(10)


## The player walks onto the curb with the stick; returns the highest point
## of the body over the curb and the steps that it is off the floor.
func _walk_onto_curb() -> Dictionary:
	var highest := -INF
	var off := 0
	_player.move_input = Vector2(0, 1)
	for i in 90:
		await wait_physics_frames(1)
		highest = maxf(highest, _player.global_position.y)
		if not _player.is_on_floor():
			off += 1
	_player.move_input = Vector2.ZERO
	return {"highest": highest, "off": off}


func test_the_step_lands_on_the_curb() -> void:
	assert_true(_player.is_on_floor(), "the player stands on the floor")
	var walk := await _walk_onto_curb()
	assert_gt(_player.global_position.x, 1.5, "the player is on the curb (x %.2f)" % _player.global_position.x)
	assert_almost_eq(_player.global_position.y, CURB, 0.03, "the player stands on the curb")
	assert_lt(walk.highest, CURB + 0.03, "the body does not go up over the curb (%.3f m, %d steps off the floor)" % [walk.highest, walk.off])



## A thin border of a bed (0.18 m high, 4 cm wide) is a step too: the player
## goes over it. Its top is not under the point 0.30 m in front of the body
## (PT-74, CI run 49137428653, run 4: the player stopped at the end of the
## border of a bed of the park at (7.7, 220.0)).
func test_the_player_steps_over_a_thin_border() -> void:
	var border := StaticBody3D.new()
	border.collision_layer = Layers.SOLID
	border.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.04, 0.18, 20.0)
	shape.shape = box
	shape.position = Vector3(-1.02, 0.09, 0.0)
	border.add_child(shape)
	add_child_autofree(border)
	# Along -x: the yaw of 90° turns the forward (-z) to -x.
	_player.place(Vector3(0.0, 0.02, 0.0), 90.0)
	await wait_physics_frames(10)
	var highest := -INF
	_player.move_input = Vector2(0, 1)
	for i in 120:
		await wait_physics_frames(1)
		highest = maxf(highest, _player.global_position.y)
	_player.move_input = Vector2.ZERO
	await wait_physics_frames(20)
	assert_lt(_player.global_position.x, -1.5, "the player is over the border (x %.2f)" % _player.global_position.x)
	assert_lt(highest, 0.18 + 0.03, "the body does not go up over the border (%.3f m)" % highest)
	assert_true(_player.is_on_floor(), "the player stands on the floor after the border")


## A vehicle of the traffic stands in front of my scooter (PT-106, plan 0037): I stop at it. In very small moves the
## scooter went up on the roof of a parked car, one step after the other.
func test_the_scooter_stops_at_a_car_and_does_not_go_up_on_it() -> void:
	var car := AnimatableBody3D.new()
	car.sync_to_physics = false
	car.collision_layer = Layers.MOVING
	car.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.42, 4.4)
	shape.shape = box
	shape.position = Vector3(0.0, 0.71, 0.0)
	car.add_child(shape)
	add_child_autofree(car)
	# It stands across a part of my way, as a car at the curb.
	car.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(12.0)), Vector3(-6.4, 0.0, -5.0))
	_player.start_ride(WorldModel.new(), Transform3D(Basis(Vector3.UP, PI), Vector3(-6.0, 0.05, 5.0)))
	await wait_physics_frames(10)
	var highest := -INF
	for i in 420:
		# To the car, and then again and again with a small push.
		_player.move_input = Vector2(0.15 if i % 60 < 30 else -0.15, 1.0 if i < 200 or i % 3 == 0 else 0.0)
		await wait_physics_frames(1)
		highest = maxf(highest, _player.global_position.y)
	_player.move_input = Vector2.ZERO
	assert_lt(highest, 0.1, "the scooter stays on the road beside the car (%.2f m over it)" % highest)
	assert_lt(_player.ride_middle().z, 0.0, "the scooter came to the car: z %.2f" % _player.ride_middle().z)
