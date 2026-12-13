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

