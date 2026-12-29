extends GutTest
## The lists of the trees and their shaders (plan 0020, R6; plan 0037, step 1).

const TYPE := "fan_palm"

var field: TreeField
var library: TreeLibrary


func before_each() -> void:
	library = TreeLibrary.shared()
	field = TreeField.new()
	add_child_autofree(field)
	field.setup(library)
	field.set_process(false)
	var trees: Array[Transform3D] = []
	for i in 260:
		trees.append(Transform3D(Basis(), Vector3(4.0 + 0.5 * i, 0.0, 0.0)))
	field.add_trees(Vector2i(1, 1), TYPE, trees)


## How much of the near, the middle, and the far form shows at the distance d: tree_forms() of
## shaders/tree_common.gdshaderinc.
func _forms(d: float) -> Vector3:
	var scale := library.range_scale(TYPE)
	var n := TreeLibrary.ranges.x * scale * library.near_scale(TYPE)
	var m := TreeLibrary.ranges.y * scale
	var near := 1.0 - smoothstep(n - TreeField._fade(n), n, d)
	var far := smoothstep(m - TreeField._fade(m), m, d)
	return Vector3(near, 1.0 - near - far, far)


## The places of the trees in the lists of a form.
func _in(form: String) -> Dictionary:
	var out := {}
	for key: String in field._instances:
		var instance: MultiMeshInstance3D = field._instances[key]
		if key.begins_with(form + ":") and instance.visible:
			var numbers := instance.multimesh.buffer
			var stride := 16 if form == "far" else 12
			for i in numbers.size() / stride:
				out[roundi(numbers[i * stride + 3] * 2.0)] = true
	return out


func test_the_file_of_a_mesh_goes_in_a_later_frame() -> void:
	var trees := TreeLibrary.new()
	trees._load()
	var middle := trees.mesh(TYPE, 0, "mid")
	var shade := trees.mesh(TYPE, 0, "shadow")
	assert_ne(middle.surface_get_material(0), shade.surface_get_material(0), "each form has its own materials")
	assert_eq(middle.surface_get_array_len(0), shade.surface_get_array_len(0))
	trees.free_files()
	assert_eq(trees._files.size(), 2, "not in the frame of the load: the renderer waits then")
	await wait_process_frames(4)
	trees.free_files()
	assert_eq(trees._files.size(), 0)
	assert_same(trees.mesh(TYPE, 0, "mid"), middle)


## On 2026-12-25 a trunk on Thùy Vân had holes: I came nearer than the end of the near form, and the tree
## was not in the near list yet, but the shader of the middle form left out the pixels of the near form.
func test_each_form_that_the_shaders_show_is_in_the_lists() -> void:
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	for x: float in [0.0, 1.9, 2.5, 5.0, 5.7, 9.0]:
		camera.global_position = Vector3(x, 1.6, 0.0)
		field._process(0.016)
		assert_almost_eq(field.shader_view, camera.global_position, Vector3.ONE * TreeField.MOVE_STEP)
		var near := _in("near")
		var middle := _in("mid")
		middle.merge(_in("mid_flat"))
		var far := _in("far")
		for i in 260:
			var at := Vector3(4.0 + 0.5 * i, 0.0, 0.0)
			var forms := _forms(field.shader_view.distance_to(at))
			var key := roundi(at.x * 2.0)
			for row: Array in [[forms.x, near, "near"], [forms.y, middle, "middle"], [forms.z, far, "far"]]:
				if row[0] > 0.001 and not (row[1] as Dictionary).has(key):
					assert_true(false, "the %s form of the tree at %.1f m from me (I am at %.1f)" % [row[2], at.x - x, x])
					return
	assert_gt(field.updates, 2)
