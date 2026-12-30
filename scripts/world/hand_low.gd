class_name HandLow
extends SkeletonModifier3D
## Plan 0038, R1: a person who crosses the street holds one hand low to the side of the traffic, with the palm to the riders. The
## walk of the person goes on: this modifier only turns one arm. Each level of a model of World has its own skeleton, and its
## own modifier (hold()).

const UP_S := 0.5
## The directions of the upper arm and of the forearm: to the side, up, and to the front.
const UPPER := Vector3(0.62, -0.74, 0.26)
const LOWER := Vector3(0.78, -0.42, 0.46)
## Plan 0038, R8: the arm of a person who calls a taxi: out to the street at the height of the shoulder. The forearm goes up and
## down a little, HAIL_HZ times in a second.
const HAIL_UPPER := Vector3(0.3, -0.12, 0.95)
const HAIL_LOWER := Vector3(0.22, 0.1, 0.97)
const HAIL_HZ := 1.1
const HAIL_MOVE := 0.16

## 1: the left arm. -1: the right arm. 0: no arm.
var side := 0
## True: the arm calls a taxi.
var hails := false
var weight := 0.0
var _arm := 0
var _model: Node3D


## The person holds the hand of this side low: 1 the left hand, -1 the right hand, 0 none.
static func hold(model: Node3D, to: int, call := false) -> void:
	for skeleton: Node in model.find_children("*", "Skeleton3D", true, false):
		var own := skeleton.get_node_or_null("HandLow") as HandLow
		if own == null:
			if to == 0:
				continue
			own = HandLow.new()
			own.name = "HandLow"
			own._model = model
			skeleton.add_child(own)
		own.side = to
		own.hails = call
		if to != 0:
			own.active = true


func _process_modification_with_delta(delta: float) -> void:
	if _arm != side and weight <= 0.0:
		_arm = side
	weight = move_toward(weight, 1.0 if _arm == side and side != 0 else 0.0, delta / UP_S)
	if weight <= 0.0:
		if side == 0:
			active = false
		return
	var skeleton := get_skeleton()
	if skeleton == null or _model == null:
		return
	var to_skeleton := (skeleton.global_basis.inverse() * _model.global_basis).orthonormalized()
	var end := "l" if _arm > 0 else "r"
	var part := smoothstep(0.0, 1.0, weight)
	# The front of a model of World is +Z, and its left is +X.
	var up := Vector3.UP * sin(Time.get_ticks_msec() / 1000.0 * TAU * HAIL_HZ) * HAIL_MOVE
	for one: Array in [["upperarm_", HAIL_UPPER if hails else UPPER], ["lowerarm_", HAIL_LOWER + up if hails else LOWER]]:
		var bone := skeleton.find_bone(str(one[0]) + end)
		if bone < 0:
			return
		var pose := skeleton.get_bone_global_pose(bone)
		var to: Vector3 = one[1]
		var want := (to_skeleton * Vector3(to.x * _arm, to.y, to.z)).normalized()
		var now := pose.basis.z.normalized()
		var turn := Quaternion.IDENTITY.slerp(Quaternion(now, want), part)
		skeleton.set_bone_global_pose(bone, Transform3D(Basis(turn) * pose.basis, pose.origin))
