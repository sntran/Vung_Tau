extends GutTest
## A curb down to the road stops no scooter, also on a street that goes down (PT-85, 2026-12-26: my scooter stood on the
## sidewalk of Hạ Long). A stair and a wall over the sand stop it (plan 0018, D5).

var player: Player


func before_each() -> void:
	player = Player.new()
	add_child_autofree(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.ride = ScooterMotion.new()
	player.ride.heading = 0.0


## A floor from z = "from" to z = "to" (the scooter goes to -z), with its top at y at the start, and a slope down (m for each m).
func _floor(from: float, to: float, y: float, slope := 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.FLOOR
	var shape := CollisionShape3D.new()
	var faces := ConcavePolygonShape3D.new()
	var end := y - slope * (from - to)
	var a := Vector3(-5.0, y, from)
	var b := Vector3(5.0, y, from)
	var c := Vector3(5.0, end, to)
	var e := Vector3(-5.0, end, to)
	faces.set_faces(PackedVector3Array([a, e, b, b, e, c]))
	faces.backface_collision = true
	shape.shape = faces
	body.add_child(shape)
	add_child_autofree(body)


## True when a drop stops the scooter at one of its places before the edge at z = 0 (each 5 cm).
func _stops(slope := 0.0) -> bool:
	await wait_physics_frames(2)
	for k in 40:
		var z := 2.0 - k * 0.05
		# The middle of the scooter is at z.
		player.global_position = Vector3(0.0, -slope * (z * -1.0), z) - player.ride.forward() * Player.RIDE_EYE_BACK
		if player._drop_ahead(1.0, 0.05):
			return true
	return false


func test_a_curb_down_to_a_flat_road_is_no_drop() -> void:
	_floor(5.0, 0.0, 0.0)
	_floor(0.0, -5.0, -0.19)
	assert_false(await _stops(), player._drop_note)


func test_a_curb_down_to_a_road_that_goes_down_is_no_drop() -> void:
	_floor(5.0, 0.0, 0.065 * 5.0, 0.065)
	_floor(0.0, -5.0, -0.19, 0.065)
	assert_false(await _stops(0.065), player._drop_note)


func test_a_stair_is_a_drop() -> void:
	_floor(5.0, 0.0, 0.0)
	for k in 8:
		_floor(-0.3 * k, -0.3 * (k + 1), -0.17 * (k + 1))
	assert_true(await _stops(), player._drop_note)


func test_a_wall_over_the_sand_is_a_drop_also_on_a_slope() -> void:
	_floor(5.0, 0.0, 0.065 * 5.0, 0.065)
	_floor(0.0, -5.0, -0.5)
	assert_true(await _stops(0.065), player._drop_note)


func test_one_high_curb_is_no_drop() -> void:
	_floor(5.0, 0.0, 0.0)
	_floor(0.0, -5.0, -0.32)
	assert_false(await _stops(), player._drop_note)


func test_a_stair_of_two_steps_is_a_drop() -> void:
	_floor(5.0, 0.0, 0.0)
	_floor(0.0, -0.3, -0.16)
	_floor(-0.3, -5.0, -0.32)
	assert_true(await _stops(), player._drop_note)


func test_a_high_curb_and_a_step_after_it_is_a_drop() -> void:
	_floor(5.0, 0.0, 0.0)
	_floor(0.0, -0.4, -0.3)
	_floor(-0.4, -5.0, -0.45)
	assert_true(await _stops(), player._drop_note)
