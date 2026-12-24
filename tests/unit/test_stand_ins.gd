extends GutTest
## Plan 0036, step 5 (R14): the stand-ins of the known places with no model.

var data: GeoData
var stand_ins: StandIns


func before_all() -> void:
	data = GeoData.open()
	stand_ins = StandIns.new()
	add_child(stand_ins)
	stand_ins.setup(data, func(_x: float, _z: float) -> float: return 0.0)


func after_all() -> void:
	stand_ins.free()


## Each place of data/city/stand_ins.json with a place on the map has a stand-in, in steps
## over the frames: a frame gives the houses of the town at most 4 ms (plan 0036, section 6).
func test_each_known_place_is_built_in_short_steps() -> void:
	StandIns.material()
	HouseMaterials.all()
	var steps: Array[int] = []
	while (stand_ins.busy or not stand_ins.waiting.is_empty()) and steps.size() < 2000:
		var at: Array = stand_ins.waiting[0].at if not stand_ins.waiting.is_empty() else [0.0, 0.0]
		var start := Time.get_ticks_usec()
		stand_ins.update(Vector3(at[0], 0.0, at[1]))
		steps.append(Time.get_ticks_usec() - start)
	assert_eq(stand_ins.places.size(), 9)
	steps.sort()
	gut.p("%d steps, the median %.1f ms, the longest %.1f ms" % [steps.size(), steps[steps.size() / 2] / 1000.0, steps[-1] / 1000.0])
	assert_lt(steps[steps.size() / 2], 4000, "a step in a frame")


## A known place is solid, and its two meshes use one material each (few draw calls).
func test_a_stand_in_is_solid_and_has_few_draw_calls() -> void:
	stand_ins.prepare_at(Vector3.ZERO)
	for id: String in stand_ins.places:
		var node: Node3D = stand_ins.places[id].node
		var meshes := node.get_children().filter(func(child: Node) -> bool: return child is MeshInstance3D)
		assert_between(meshes.size(), 1, 3, "%s: the meshes" % id)
		assert_gt(node.get_node("Solid").get_child_count(), 0, "%s is solid" % id)
		assert_true(node.get_node("Solid").is_in_group(Player.WALLS_GROUP))


## PT-95: the known places build after the first frame, so their shader does not make it later.
func test_the_start_of_the_game_does_not_build_the_known_places() -> void:
	var places: StandIns = add_child_autofree(StandIns.new())
	places.setup(GeoData.open(), func(_x: float, _z: float) -> float: return 0.0)
	var town: TownField = autofree(TownField.new())
	town.stand_ins = places
	var all := places.waiting.size()
	var at := Vector3(places.waiting[0].at[0], 0.0, places.waiting[0].at[1])
	town._prepare_places(at, INF)
	assert_eq(places.waiting.size(), all, "the start builds no place")
	assert_true(town._places_wait, "the first frame did not show")
	RenderingServer.frame_post_draw.emit()
	assert_false(town._places_wait, "after the first frame the places build")
	town._prepare_places(at, INF)
	assert_eq(places.waiting.size(), 0, "a jump builds them at once")
