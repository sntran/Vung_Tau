extends GutTest
## Plan 0040, R2 and R3: the finished models (FinishedModel), and the near forms of the nearest vehicles (NearForms).

const MOST_TRIANGLES := {"near": 12000, "low": 2750}
const MOST_PICTURE := {"near": 1024, "low": 256}
## Section 6 of the plan: the near forms of Low.
const ROOM_LOW := 36000


## A node with vehicles, as TrafficView and TownScooters have them.
class Vehicles:
	extends Node3D
	var finished_here: Array = []
	var finished_stamp := 0
	var hidden := {}

	func put(id: String, places: Array) -> void:
		finished_here.clear()
		for i in places.size():
			finished_here.append([i, id, Transform3D(Basis(), places[i]), FinishedModel.copy_color(), Color.RED, self, i])

	func hide_finished(entry: Array, on: bool) -> void:
		hidden[entry[0]] = on


var near: NearForms
var vehicles: Vehicles


func before_each() -> void:
	WorldModel.set_ranges("low")
	vehicles = Vehicles.new()
	add_child_autofree(vehicles)
	near = NearForms.new()
	near.set_process(false)
	near.sources.append(vehicles)
	add_child_autofree(near)


func after_each() -> void:
	WorldModel.set_ranges("low")


## The files of a near form load one in each call.
func _show(eye: Vector3, times := 8) -> void:
	for i in times:
		near.show_near(eye)


func test_each_finished_model_has_its_two_forms_in_their_room() -> void:
	assert_gt(FinishedModel.ids().size(), 1)
	for id: String in FinishedModel.ids():
		assert_true(FinishedModel.low_is_there(id) and FinishedModel.near_is_there(id), "%s has its files" % id)
		for form: String in MOST_TRIANGLES:
			assert_lte(FinishedModel.triangles_of(id, form), MOST_TRIANGLES[form], "%s: the %s form" % [id, form])
			assert_lte(int(FinishedModel.facts_of(id)[form].picture), MOST_PICTURE[form], "%s: the picture of the %s form" % [id, form])
		var mesh := FinishedModel.low_mesh(id)
		assert_eq(mesh.get_surface_count(), 1, "one draw call")
		assert_lte(mesh.surface_get_array_index_len(0) / 3, MOST_TRIANGLES.low)
		assert_gt(FinishedModel.wheels_of(id).size(), 1, "%s has wheels that turn" % id)
	assert_between(float(FinishedModel.facts_of("cub_50").seat_top), 0.6, 1.0, "the seat of the Cub, for its rider")


func test_on_low_only_the_three_nearest_vehicles_within_12_m_have_their_near_form() -> void:
	vehicles.put("cub_50", [Vector3(0, 0, 9), Vector3(0, 0, 3), Vector3(0, 0, 6), Vector3(0, 0, 7.5), Vector3(0, 0, 14)])
	_show(Vector3.ZERO)
	assert_eq(near.shown.map(func(one: Dictionary) -> int: return one.key), [1, 2, 3])
	assert_eq(vehicles.hidden, {1: true, 2: true, 3: true}, "their low forms do not show")
	assert_lte(int(near.cost().triangles), ROOM_LOW)
	assert_eq(near.cost().draw_calls, 1, "the near forms of a model are one draw call")
	# I go on: the vehicle at 3 m is behind me now.
	_show(Vector3(0, 0, 12), 1)
	assert_false(1 in near.shown.map(func(one: Dictionary) -> int: return one.key))
	assert_eq(vehicles.hidden[1], false, "its low form shows again")
	near.on = false
	_show(Vector3(0, 0, 12), 1)
	assert_eq(near.shown.size(), 0)
	assert_eq(vehicles.hidden.values().count(true), 0, "no vehicle stays hidden")


func test_a_vehicle_at_the_limit_does_not_change_its_form_again_and_again() -> void:
	var limit: float = NearForms.REACH.low
	vehicles.put("cub_50", [Vector3(0, 0, limit * 0.96)])
	_show(Vector3.ZERO)
	assert_eq(near.shown.size(), 0, "it comes near: the near form shows a little later than the limit")
	_show(Vector3(0, 0, 2))
	assert_eq(near.shown.size(), 1)
	_show(Vector3.ZERO, 1)
	assert_eq(near.shown.size(), 1, "it goes away: the near form stays to the limit")
	_show(Vector3(0, 0, -1), 1)
	assert_eq(near.shown.size(), 0)


func test_a_source_that_puts_its_vehicles_again_hides_them_again() -> void:
	vehicles.put("cub_50", [Vector3(0, 0, 3)])
	_show(Vector3.ZERO)
	vehicles.hidden.clear()
	_show(Vector3.ZERO, 1)
	assert_eq(vehicles.hidden, {}, "nothing changed: nothing to hide")
	vehicles.finished_stamp += 1
	_show(Vector3.ZERO, 1)
	assert_eq(vehicles.hidden, {0: true})


func test_the_other_presets_have_more_near_forms() -> void:
	for preset: String in ["medium", "high", "ultra"]:
		assert_gt(int(NearForms.MOST[preset]), int(NearForms.MOST.low))
		assert_gt(float(NearForms.REACH[preset]), float(NearForms.REACH.low))


func test_a_parked_cub_shows_its_low_form_in_one_surface() -> void:
	var row := ParkedRows.new_row("Parked_test")
	for i in 3:
		row.add("cub_50", Transform3D(Basis(), Vector3(i * 0.8, 0, 0)), Color("#2f5d4a"), {"stand": Parked.stand_angle("cub_50"), "fork": 20.0})
	row.build()
	add_child_autofree(row)
	assert_eq(row.finished.size(), 3)
	var low: Array = row.find_children("*", "MultiMeshInstance3D", true, false).filter(
			func(node: MultiMeshInstance3D) -> bool: return node.multimesh.mesh == FinishedModel.low_mesh("cub_50"))
	assert_eq(low.size(), 1, "one draw call for the Cubs of a cell")
	assert_eq(low[0].multimesh.instance_count, 3)
	# 20 numbers for each copy: its place, its color, and its custom data.
	var buffer: PackedFloat32Array = low[0].multimesh.buffer
	assert_eq(buffer.size(), 3 * 20)
	assert_almost_eq(buffer[12], 1.0 + deg_to_rad(20.0), 0.01, "the turn of the fork is in the color")
	assert_almost_eq(buffer[17], Color("#2f5d4a").g, 0.01, "the paint is in the custom data")
	assert_eq(row.finished_near(Vector3.ZERO, 1.0).size(), 2, "the Cubs within 1 m")
	row.set_hidden(0, true)
	assert_eq(row.finished_near(Vector3.ZERO, 1.0).size(), 1, "the one that I ride is not there")
