extends GutTest
## Report 0009, D-0009-33: a tap on a person goes to the touch area of the
## person, not to the solid body that stops the player. The game picks the
## first collider on the ray (Main.pick()). When the body comes first, the tap
## is a walk to a point on the floor, and the person does not talk.

const MARGIN := 0.02


func _person(height: float) -> Npc:
	var npc := Npc.new()
	npc.npc_id = "test_person"
	npc.height = height
	add_child_autofree(npc)
	return npc


## The touch area holds the whole body, with a margin on each side. Then each
## ray that gets to the body goes through the touch area first.
func test_the_touch_area_holds_the_body() -> void:
	for height: float in [1.0, 1.55, 1.75]:
		var npc := _person(height)
		var capsule_node := npc.body.get_child(0) as CollisionShape3D
		var capsule := capsule_node.shape as CapsuleShape3D
		var box_node := npc.touch_area.get_child(0) as CollisionShape3D
		var box := box_node.shape as BoxShape3D
		var body_min := capsule_node.position - Vector3(capsule.radius, capsule.height / 2.0, capsule.radius)
		var body_max := capsule_node.position + Vector3(capsule.radius, capsule.height / 2.0, capsule.radius)
		var box_min := box_node.position - box.size / 2.0
		var box_max := box_node.position + box.size / 2.0
		for axis in [0, 2]:
			assert_gte(body_min[axis] - box_min[axis], MARGIN,
					"height %.2f m, axis %d: the touch area goes %.2f m out of the body (%.2f m or more)"
					% [height, axis, body_min[axis] - box_min[axis], MARGIN])
			assert_gte(box_max[axis] - body_max[axis], MARGIN,
					"height %.2f m, axis %d: the touch area goes %.2f m out of the body (%.2f m or more)"
					% [height, axis, box_max[axis] - body_max[axis], MARGIN])
		assert_gte(box_max.y - body_max.y, MARGIN, "height %.2f m: the touch area goes above the head" % height)


## A ray from the front to the middle of the person (as a tap on the middle of
## the figure) hits the touch area first.
func test_a_ray_to_the_middle_of_the_person_hits_the_touch_area() -> void:
	var npc := _person(1.55)
	await wait_physics_frames(2)
	var space := npc.get_world_3d().direct_space_state
	for angle_deg: float in [0.0, 45.0, 90.0, 180.0, 270.0]:
		var direction := Vector3(sin(deg_to_rad(angle_deg)), 0.0, cos(deg_to_rad(angle_deg)))
		var target := npc.global_position + Vector3(0, 1.0, 0)
		var origin := target + direction * 3.0 + Vector3(0, 0.6, 0)
		var query := PhysicsRayQueryParameters3D.create(origin, target,
				Layers.FLOOR | Layers.TOUCH | Layers.SOLID | Layers.MOVING)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		var hit := space.intersect_ray(query)
		assert_eq(hit.get("collider"), npc.touch_area, "a ray from %d° hits the touch area, not %s"
				% [angle_deg, hit.get("collider")])
