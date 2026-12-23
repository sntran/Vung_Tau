extends GutTest
## The look at the floor under a point finds the ground at each point (report
## 0035, audit 5; PT-98 run 1). The ground of a chunk is a HeightMapShape3D with
## a sample each 2 m. A ray straight down that is one step of a 32-bit number
## beside a line of its samples hits no triangle: at x -90.00001 the scooter
## found "no floor" in front of its wheel on the flat Hạ Long, and stopped with a
## bump.

const SAMPLES := 129
const GRID := 2.0
## The chunk of Hạ Long: x -256 to 0, z 256 to 512.
const MIDDLE := Vector3(-128.0, 0.0, 384.0)
const HEIGHT := 5.3

var _player: Player


func before_each() -> void:
	var heights := PackedFloat32Array()
	heights.resize(SAMPLES * SAMPLES)
	heights.fill(HEIGHT)
	var ground := StaticBody3D.new()
	ground.collision_layer = Layers.FLOOR
	ground.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = TerrainBuilder.height_shape(heights, SAMPLES, GRID)
	shape.scale = Vector3.ONE * GRID
	ground.add_child(shape)
	ground.position = MIDDLE
	add_child_autofree(ground)
	_player = Player.new()
	add_child_autofree(_player)
	_player.place(Vector3(-91.0, HEIGHT + 0.05, 301.0), 0.0)
	await wait_physics_frames(5)


func test_the_floor_is_there_beside_each_line_of_the_samples() -> void:
	var missing: Array = []
	var count := 0
	for line in range(-240, -10, 2):
		for step in range(-4, 5):
			# The numbers of 32 bits next to the line.
			var bytes := PackedFloat32Array([line]).to_byte_array()
			bytes.encode_u32(0, bytes.decode_u32(0) + step)
			var x := bytes.decode_float(0)
			for z: float in [301.9145, 333.3, 400.0]:
				for point: Vector3 in [Vector3(x, HEIGHT, z), Vector3(-101.3, HEIGHT, 384.0 - x - 128.0)]:
					count += 1
					if absf(_player._floor_under(point, HEIGHT + 0.6) - HEIGHT) > 0.01:
						missing.append(point)
	gut.p("%d points, with no floor: %d %s" % [count, missing.size(), missing.slice(0, 3)])
	assert_gt(count, 5000)
	assert_eq(missing.size(), 0, "a floor is under each point of the ground")
