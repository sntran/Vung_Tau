extends GutTest
## The player does not end a physics step inside the top of a part (PT-74,
## CI run 49122663822, run 8: on the land end of the jetty of Cầu Đá the ground
## is a slope of 35° under the deck, and after the floor snap the body was
## 2.5 cm to 4 cm under the top of the deck for one step). After a step, a body
## a few cm into the flat top of a part comes up onto the top. A body in a wall
## at its side does not go up.

## The top of the part.
const TOP := 0.0

var _player: Player


func before_each() -> void:
	# A flat part of 8 m × 8 m, 0.6 m high, with its top at TOP, and a wall on it at x 2 m.
	var part := StaticBody3D.new()
	part.collision_layer = Layers.FLOOR | Layers.SOLID
	part.collision_mask = 0
	var deck := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 0.6, 8.0)
	deck.shape = box
	deck.position = Vector3(0.0, TOP - 0.3, 0.0)
	part.add_child(deck)
	var wall := CollisionShape3D.new()
	var high := BoxShape3D.new()
	high.size = Vector3(0.3, 1.7, 8.0)
	wall.shape = high
	wall.position = Vector3(2.15, TOP + 0.85, 0.0)
	part.add_child(wall)
	add_child_autofree(part)
	_player = Player.new()
	add_child_autofree(_player)
	_player.place(Vector3(0.0, TOP + 0.05, 0.0), 0.0)
	await wait_physics_frames(4)


## True when the capsule of the check of PT-74 (2 cm smaller) is in a part.
func _inside() -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = Player.RADIUS - 0.02
	capsule.height = Player.HEIGHT - 0.04
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis(), _player.global_position + Vector3(0, Player.HEIGHT / 2.0, 0))
	query.exclude = [_player.get_rid()]
	query.collision_mask = Layers.SOLID
	return not _player.get_world_3d().direct_space_state.intersect_shape(query, 4).is_empty()


func test_a_body_in_the_top_comes_up_onto_it() -> void:
	for depth: float in [0.025, 0.04, 0.08]:
		_player.global_position = Vector3(0.0, TOP - depth, 0.0)
		assert_true(_inside(), "%.3f m under the top, the body is in the part" % depth)
		_player.up_out_of_parts()
		assert_false(_inside(), "%.3f m under the top: the body comes out of the part" % depth)
		assert_almost_eq(_player.global_position.y, TOP, 0.02, "%.3f m under the top: the body stands on the top" % depth)


func test_a_body_on_the_top_does_not_move() -> void:
	_player.global_position = Vector3(0.0, TOP + 0.01, 0.0)
	_player.up_out_of_parts()
	assert_eq(_player.global_position, Vector3(0.0, TOP + 0.01, 0.0))


func test_a_body_in_a_wall_does_not_go_up() -> void:
	# 5 cm into the wall at its side, on the top.
	var at := Vector3(2.0 - Player.RADIUS + 0.05, TOP + 0.01, 0.0)
	_player.global_position = at
	assert_true(_inside(), "the body is in the wall")
	_player.up_out_of_parts()
	assert_eq(_player.global_position, at)


func test_a_body_deep_in_a_part_does_not_go_up() -> void:
	# Deeper than a step: not the snap of the floor; the body stays.
	var at := Vector3(0.0, TOP - 0.3, 0.0)
	_player.global_position = at
	_player.up_out_of_parts()
	assert_eq(_player.global_position, at)
