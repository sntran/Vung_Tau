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

	## The speed of the ride along -Z (m/s); 0: at rest.
	var speed := 0.0
	## The first body of a vehicle that the scooter hit: "" if none.
	var hit := ""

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
		velocity.z = -speed
		if is_on_floor():
			velocity.y = 0.0
		else:
			velocity.y -= Player.GRAVITY * delta
		move_and_slide()
		for i in get_slide_collision_count():
			var other := get_slide_collision(i).get_collider()
			if other is AnimatableBody3D and hit == "":
				hit = "%s at z %.2f" % [(other as Node).name, global_position.z]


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


## PT-91, CI run 48921767587: frames of 333 ms, and about 20 physics steps in
## each frame. I rode at 23.5 km/h. A vehicle crossed in front of me, and in
## each frame the vehicles that I saw had a gap from my scooter. But my
## scooter hit the body of that vehicle at the place where the vehicle was at
## the last frame. Here the traffic places the bodies one time in 20 physics
## steps, at the true places of the vehicle. Each case has a vehicle that
## leaves my line "lead" s before my front comes to its side. The scooter must
## not hit a body when the vehicle at its true place in each physics step does
## not come nearer than 0.1 m to my body on the ride with no hit.
func test_the_body_of_a_vehicle_that_crossed_my_line_does_not_stop_my_scooter() -> void:
	const STEPS := 20
	const MY_SPEED := 6.5
	const ITS_SPEED := 8.75
	var bad: Array[String] = []
	var cases := 0
	var counted := 0
	for z_lane: float in [-3.0, -4.5]:
		for lead: float in [0.1, 0.2]:
			for phase: int in [0, 5, 10, 15]:
				cases += 1
				var t: Traffic = await _traffic()
				var me: Scooter = await _scooter()
				if me == null:
					bad.append("the scooter is not on the ground before the ride")
					t.queue_free()
					continue
				var start := me.global_position
				# My front at the side of its lane, and when the vehicle is at x = 0.
				var front_time := (-z_lane - Traffic.BODY_SIZE.x / 2.0 + MIDDLE.z - Player.RIDE_LENGTH / 2.0) / MY_SPEED
				var leaves := (Traffic.BODY_SIZE.z / 2.0 + Player.RIDE_RADIUS) / ITS_SPEED
				var crosses := front_time - leaves - lead
				t.my_place = func() -> Vector3: return me.global_position + MIDDLE
				var heading := Vector2(-1.0, 0.0)
				var basis := Basis.looking_at(-Vector3(heading.x, 0.0, heading.y), Vector3.UP)
				var least := INF
				me.speed = MY_SPEED
				var first := Engine.get_physics_frames()
				var step := 0
				while me.global_position.z > start.z + z_lane - 2.0 and step < 120:
					var time := step / float(Engine.physics_ticks_per_second)
					var its := Vector2(ITS_SPEED * (crosses - time), z_lane)
					# My place on the ride with no hit.
					var mine := Vector2(start.x, start.z + MIDDLE.z - MY_SPEED * time)
					least = minf(least, float(Traffic.gap_to_box(its, heading, mine, Vector2(0.0, -1.0), Player.RIDE_LENGTH / 2.0 - Player.RIDE_RADIUS, Player.RIDE_RADIUS)[0]))
					if (step + phase) % STEPS == 0 or step == 0:
						# A frame: the traffic knows my place and the place of the vehicle.
						t.set_player(me.global_position + MIDDLE, me.velocity, true, Vector3.FORWARD)
						t._set_bodies([[2.0, Transform3D(basis, Vector3(its.x, 0.0, its.y)), Vector3(heading.x, 0.0, heading.y) * ITS_SPEED]])
					# One physics step (wait_physics_frames(1) can wait for two).
					await get_tree().physics_frame
					step = Engine.get_physics_frames() - first
				if least >= 0.1:
					counted += 1
					if me.hit != "":
						bad.append("lane z %.1f lead %.1f s phase %d: hit %s (the least true gap %.2f m)" % [z_lane, lead, phase, me.hit, least])
				me.queue_free()
				t.queue_free()
	assert_gt(counted, cases / 2, "the cases with a true gap of 0.1 m: %d of %d" % [counted, cases])
	assert_eq(bad.size(), 0, "%d of %d cases: %s" % [bad.size(), counted, bad])


## PT-99, CI run 51785287946: at Lê Hồng Phong, my scooter was 0.7 m under the ground beside a vehicle, and it fell 78 m. The
## player goes back up on the ground, on foot and on the scooter. In a cut of the ground with a floor, the player stays.
func test_the_player_does_not_fall_through_the_ground() -> void:
	var pit := StaticBody3D.new()
	pit.collision_layer = Layers.FLOOR
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(4.0, 0.2, 4.0)
	pit.add_child(shape)
	add_child_autofree(pit)
	pit.global_position = Vector3(40.0, -1.6, 40.0)
	for rides: bool in [false, true]:
		var me := Player.new()
		add_child_autofree(me)
		me.ground_at = func(_x: float, _z: float) -> float: return 0.0
		me.place(Vector3(0.0, 0.05, 0.0), 0.0)
		if rides:
			me.start_ride(WorldModel.new(), Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.05, 0.0)))
		await wait_physics_frames(10)
		me.global_position.y = -0.7
		await wait_physics_frames(40)
		assert_between(me.global_position.y, -0.05, 0.1, "the player is on the ground again (on the scooter: %s)" % rides)
		me.global_position = Vector3(40.0, -1.45, 40.0)
		await wait_physics_frames(40)
		assert_between(me.global_position.y, -1.6, -1.4, "in a cut with a floor the player stays there (on the scooter: %s)" % rides)
		me.queue_free()
		await wait_physics_frames(2)


## A vehicle that touches me does not carry me. The bodies change from one vehicle to another, so a body goes some meters in one
## step. PT-98, 2026-12-27: the engine took the car that touched my scooter as a floor that moves, and put me 5 to 7 m away, also
## when I stood.
func test_a_vehicle_that_touches_me_does_not_carry_me() -> void:
	for rides: bool in [false, true]:
		var me := Player.new()
		add_child_autofree(me)
		me.ground_at = func(_x: float, _z: float) -> float: return 0.0
		me.place(Vector3(0.0, 0.05, 0.0), 0.0)
		if rides:
			me.start_ride(WorldModel.new(), Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.05, 0.0)))
		await wait_physics_frames(10)
		var car := AnimatableBody3D.new()
		car.sync_to_physics = false
		car.collision_layer = Layers.MOVING
		car.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.8, 1.8, 4.7)
		shape.shape = box
		shape.position.y = 0.9
		car.add_child(shape)
		car.position = me.global_position + Vector3(0.0, 0.0, -5.0)
		add_child_autofree(car)
		await wait_physics_frames(2)
		var most := 0.0
		var touched := 0
		var before := me.global_position
		for step in 300:
			# I go slowly to the car. When I touch it, its body goes to another vehicle, and comes back to its place.
			me.move_input = Vector2(0.0, 0.2)
			var place := car.position
			var touches := false
			for i in me.get_slide_collision_count():
				touches = touches or me.get_slide_collision(i).get_collider() == car
			if touches:
				touched += 1
				car.position += Vector3(5.0, 0.0, 6.0)
			await wait_physics_frames(1)
			car.position = place
			most = maxf(most, Vector2(me.global_position.x - before.x, me.global_position.z - before.z).length())
			before = me.global_position
			if touched > 5:
				break
		gut.p("%s: %d steps with a touch, and at most %.2f m in one step" % ["I ride" if rides else "I walk", touched, most])
		assert_gt(touched, 3, "I touch the car")
		assert_lt(most, 0.3, "the vehicle does not carry me")
		me.queue_free()
		car.queue_free()
		await wait_physics_frames(2)
