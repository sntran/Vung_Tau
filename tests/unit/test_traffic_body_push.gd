extends GutTest
## The bodies of the vehicles do not put my scooter under the ground or on a
## vehicle (PT-91, CI run 48905468068: after a bump the scooter was 0.68 m
## under the ground and fell; in my probe it stood on the roof of a vehicle,
## 1.2 m over the ground). The bodies come from Traffic, the scooter has the
## ride capsule of Player, the ground is a HeightMapShape3D (as the chunks of
## the world), and the physics steps are real.


## The scooter at rest: the ride capsule of Player, the settings of a ride.
class Scooter:
	extends CharacterBody3D

	func _init() -> void:
		collision_layer = 0
		collision_mask = Layers.FLOOR | Layers.SOLID | Layers.MOVING
		safe_margin = 0.01
		floor_snap_length = Player.RIDE_STEP + 0.1
		floor_max_angle = deg_to_rad(25.0)
		var shape := CollisionShape3D.new()
		var long := CapsuleShape3D.new()
		long.radius = Player.RIDE_RADIUS
		long.height = Player.RIDE_LENGTH
		shape.shape = long
		shape.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, Player.RIDE_RADIUS, -Player.RIDE_EYE_BACK))
		add_child(shape)

	func _physics_process(delta: float) -> void:
		velocity.x = 0.0
		velocity.z = 0.0
		if is_on_floor():
			velocity.y = 0.0
		else:
			velocity.y -= Player.GRAVITY * delta
		move_and_slide()


## The middle of my scooter (the scooter at the origin, forward along -Z).
const MIDDLE := Vector3(0.0, 0.0, -Player.RIDE_EYE_BACK)
## A vehicle far from me.
const FAR := Vector3(12.0, 0.0, 12.0)


func before_each() -> void:
	# A flat ground of 32 m at y = 0, as a chunk of the world.
	var n := 33
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	heights.fill(0.0)
	# One low corner: a map that is all flat has no height in its bounds.
	heights[0] = -1.0
	var ground := StaticBody3D.new()
	ground.collision_layer = Layers.FLOOR
	ground.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = TerrainBuilder.height_shape(heights, n, 1.0)
	ground.add_child(shape)
	add_child_autofree(ground)


## A new scooter at the origin, on the ground; null if it does not settle.
func _scooter() -> Scooter:
	var me := Scooter.new()
	add_child_autofree(me)
	# As start_at(): 0.05 m over the ground; the scooter settles on it.
	me.global_position = Vector3(0.0, 0.05, 0.0)
	await wait_physics_frames(20)
	return me if me.is_on_floor() else null


## The traffic, with one body for a vehicle at FAR. In the world, the bodies
## of the traffic are there before I come.
func _traffic() -> Traffic:
	var t := Traffic.new()
	add_child_autofree(t)
	t._set_bodies([[0.0, Transform3D(Basis.IDENTITY, FAR)]])
	await wait_physics_frames(2)
	return t


## Where my scooter went in "frames" physics frames from "from": "" if it
## stays on the ground at its place.
func _moved(me: Scooter, from: Vector3, frames: int) -> String:
	var most := 0.0
	var where := from
	for f in frames:
		await wait_physics_frames(1)
		var d := me.global_position.distance_to(from)
		if d > most:
			most = d
			where = me.global_position
	if most <= 0.02:
		return ""
	return "the scooter went %.2f m, to %s" % [most, where]


## PT-91: a body that is not in use (no vehicle near) keeps a place. I ride
## to that place. Then the traffic uses the body again for a far vehicle.
## The layer of a body changes at once, but the physics gets its new place
## one physics frame later. The scooter must stay on the ground at its place.
func test_a_body_that_the_traffic_uses_again_does_not_move_my_scooter() -> void:
	var bad: Array[String] = []
	var cases := 0
	for dy: float in [-0.3, 0.0, 0.3, 0.6]:
		for dx: float in [0.0, 0.4, -0.4]:
			for heading: float in [0.0, 90.0]:
				cases += 1
				var t: Traffic = await _traffic()
				# The body for a vehicle where my scooter comes, then for no vehicle.
				var last := Transform3D(Basis(Vector3.UP, deg_to_rad(heading)), MIDDLE + Vector3(dx, dy, 0.0))
				t._set_bodies([[0.0, last]])
				await wait_physics_frames(2)
				t._set_bodies([])
				await wait_physics_frames(2)
				var me: Scooter = await _scooter()
				if me == null:
					bad.append("dy %.2f dx %.2f heading %.0f: the scooter is not on the ground before the change" % [dy, dx, heading])
				else:
					var from := me.global_position
					t._set_bodies([[0.0, Transform3D(Basis.IDENTITY, FAR)]])
					var moved: String = await _moved(me, from, 30)
					if moved != "":
						bad.append("dy %.2f dx %.2f heading %.0f: %s" % [dy, dx, heading, moved])
					me.queue_free()
				t.queue_free()
	assert_eq(bad.size(), 0, "%d of %d cases: %s" % [bad.size(), cases, bad])

