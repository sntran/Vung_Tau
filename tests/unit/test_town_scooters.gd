extends GutTest
## Tests for the parked motorbikes at the shops of the town (plan 0036, R12,
## TownScooters): they are on the free ground between the front and the road.

const PLACES := [Vector2(1520.0, -1560.0), Vector2(1386.0, -1101.0), Vector2(610.0, -960.0), Vector2(2539.0, -1647.0)]
const RADIUS := 220.0

var _data: GeoData
var _fronts: TownFronts
var _scooters: TownScooters
var _items: Array = []


func before_all() -> void:
	_data = GeoData.open()
	var image := Image.new()
	image.load_png_from_buffer(FileAccess.get_file_as_bytes(_data.root.path_join(TownLook.LOTS)))
	_fronts = TownFronts.new()
	add_child(_fronts)
	_fronts.set_process(false)
	_fronts.setup(null, ImageTexture.create_from_image(image))
	for place: Vector2 in PLACES:
		var middle := _data.chunk_of(place.x, place.y)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var key := "%d_%d" % [middle.x + dx, middle.y + dz]
				if not _fronts.fronts_of(key).is_empty():
					continue
				var path := _data.root.path_join("town").path_join(key + ".json")
				if not GeoData.has_file(path):
					continue
				var walls := TownWalls.new(Vector3.ZERO)
				for b: Array in TownField.records_of(JSON.parse_string(GeoData.read_text(path)), true):
					var flat := PackedFloat32Array(b[6])
					var ring := PackedVector2Array()
					for i in flat.size() / 2:
						ring.append(Vector2(flat[i * 2], flat[i * 2 + 1]))
					walls.add(b, ring, ring[0])
				_fronts.add_chunk(key, walls.fronts, walls.cells)
	_scooters = TownScooters.new()
	add_child(_scooters)
	_scooters.set_process(false)
	_scooters.setup(null, _fronts)
	_scooters.data = _data
	for place: Vector2 in PLACES:
		for cell in _fronts.cells_near(place, RADIUS):
			_items.append_array(_scooters.items_of(cell))


func after_all() -> void:
	_scooters.free()
	_fronts.free()


func test_the_shops_have_motorbikes_and_none_is_on_the_asphalt() -> void:
	assert_gt(_items.size(), 300, "motorbikes at %d places" % PLACES.size())
	var on_road := []
	for item: Dictionary in _items:
		var at: Vector3 = (item.at as Transform3D).origin
		var road := _data.road_at(at.x, at.z)
		if road.is_empty() or str(road.type) in RoadCut.FOOT_TYPES:
			continue
		var line := RoadBuilder.carriageway_line(road)
		var far := INF
		for i in line.size() - 1:
			far = minf(far, Vector2(at.x, at.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), line[i], line[i + 1])))
		if far < RoadBuilder.carriageway_half(road):
			on_road.append("%s: %s %.1f m" % [at, road.name, RoadBuilder.carriageway_half(road) - far])
	assert_eq(on_road.size(), 0, "%d of %d are on the asphalt" % [on_road.size(), _items.size()])
	gut.p("%d motorbikes, %d on the asphalt: %s" % [_items.size(), on_road.size(), on_road])


func test_the_motorbikes_of_a_lot_do_not_touch() -> void:
	var by_lot := {}
	var near := 0
	for item: Dictionary in _items:
		var at: Vector3 = (item.at as Transform3D).origin
		for other: Vector3 in by_lot.get(item.lot, []):
			near += 1 if other.distance_to(at) < 0.6 else 0
		if not by_lot.has(item.lot):
			by_lot[item.lot] = []
		by_lot[item.lot].append(at)
	assert_eq(near, 0, "motorbikes nearer than 0.6 m to another one of the lot")


func test_at_night_most_of_them_are_gone() -> void:
	_fronts.update_time(1.0, false)
	var night := 0
	for place: Vector2 in PLACES:
		for cell in _fronts.cells_near(place, RADIUS):
			night += _scooters.items_of(cell).size()
	_fronts.update_time(0.0, true)
	assert_between(night, 1, _items.size() / 2)


func test_a_view_has_few_draw_calls_and_few_meshes() -> void:
	TownScooters.preset = "low"
	var eye: Vector3 = (_items[40].at as Transform3D).origin + Vector3(0.0, 1.7, 3.0)
	for i in 60:
		_scooters.place(eye, true)
		if _scooters._near.size() == Parked.MODELS.size():
			break
		await wait_physics_frames(2)
	_scooters.place(eye, true)
	assert_gt(_scooters.cards, 20)
	assert_between(_scooters.meshes, 1, TownScooters.RANGES.low.z)
	var shown := 0
	var triangles := 0
	for node: MultiMeshInstance3D in _scooters.get_children():
		if node.visible:
			shown += 1
			for i in node.multimesh.mesh.get_surface_count():
				triangles += node.multimesh.visible_instance_count * node.multimesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX].size() / 3 \
						if node.multimesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] == null \
						else node.multimesh.visible_instance_count * node.multimesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size() / 3
	gut.p("cards %d, meshes %d, nodes %d, triangles %d, %d us, slowest %d us" % [_scooters.cards, _scooters.meshes, shown, triangles, _scooters.last_us, _scooters.slowest_us])
	assert_lte(shown, 9)
	assert_lt(triangles, 30000)


func test_on_the_web_a_frame_has_at_most_one_new_kind_of_material() -> void:
	var other := TownScooters.new()
	add_child_autofree(other)
	other.set_process(false)
	other.setup(null, _fronts)
	other.data = _data
	other.one_kind = true
	FirstDraw.clear()
	TownScooters.preset = "low"
	var beside: Vector3 = (_items[0].at as Transform3D).origin + Vector3(3.0, 1.6, 0.0)
	var seen := {}
	var frames := 0
	other._dirty = true
	while other._dirty and frames < 200:
		other.place(beside)
		frames += 1
		var new_kinds := 0
		for node: MultiMeshInstance3D in other.get_children():
			var kind := FirstDraw.kind_of(node.multimesh.mesh)
			if node.visible and not seen.has(kind):
				seen[kind] = true
				new_kinds += 1
		assert_lte(new_kinds, 1, "frame %d" % frames)
		await wait_physics_frames(1)
	assert_false(other._dirty, "all the motorbikes are there")
	assert_eq(seen.size(), 3, "the cards, and the two materials of the near meshes")
	assert_gt(other.cards, 0)
	assert_gt(other.meshes, 0)
