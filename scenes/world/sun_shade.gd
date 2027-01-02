class_name SunShade
extends Node3D
## Plan 0037, R2 and R4: the shade of the sun in the real town.
##
## The houses, the vehicles, and the people of the town cast their shade with
## simple shapes that do not show (D3): the walls and the roof of a house, two
## boxes for a scooter and its rider, three for a person. On Low, the sun sees only
## these shapes, the light form of the trees (TreeField), and the awnings
## (LAYER); on the other presets it also sees the real meshes.
##
## With the shade off, a soft dark spot stays under each person and each street
## tree (the vehicles have their own patch, TrafficView). The mode "auto"
## (Settings, "Sun shade") turns the shade off when the frames are too slow
## (watch()), and it does not turn it on again in this session.

## The render layer of the simple shapes.
const LAYER := 1 << 10
const MODES: Array[String] = ["auto", "on", "off"]
## The cells of the shapes of the houses (m).
const CELL := 64.0
## The walls of the shapes go this much into the ground (m).
const UNDER_GROUND := 0.5
## A low sun gives long shade: a house this much farther than the shade can reach still counts (m).
const REACH_MOST := 80.0
const HOUSE_M := 11.0
const PEOPLE_M := 45.0
const PEOPLE_MOST := 40
## On the presets that also see the real meshes, a person nearer than this casts its real shade, and a person farther
## away the shade of the simple shape (m): a person has 7 000 to 10 000 triangles in each split.
const REAL_M := 12.0
## The most people with their real shade, the nearest first.
const REAL_MOST := 6
const LOOK_S := 0.3
## R4: the middle frame time that is too slow (ms), the time of a measure (s),
## and the time after "can move" with no measure (s).
const SLOW_MS := 40.0
const MEASURE_S := 5.0
const REST_S := 10.0
const SPOT_ALPHA := 0.42
## The spot is weaker when there is real shade.
const SPOT_WITH_SHADE := 0.6

## The mode of Settings, or of the argument "shade".
static var mode := "auto"
## True after "auto" turned the shade off: it stays off in this session.
static var too_slow := false

var world: VungTau
var _houses: Dictionary = {}  # Vector2i -> MeshInstance3D, or null for a cell with no house
var _sources := 0
var _people: Array[WorldModel] = []
var _person_shapes: MultiMeshInstance3D
var _spots: MultiMeshInstance3D
var _tree_spots: MultiMeshInstance3D
var _parked_shapes: MultiMeshInstance3D
var _parked_spots: MultiMeshInstance3D
var _parked_eye := Vector3(INF, 0.0, 0.0)
var _tree_eye := Vector3(INF, 0.0, 0.0)
var _wait := 0.0
var _frames := PackedFloat32Array()
var _measured := 0.0
var _rest := REST_S
var _warm: ShadeWarm


## True when the sun makes shade now.
static func is_on() -> bool:
	return mode == "on" or (mode == "auto" and not too_slow)


## The mode for the value of the settings, with the argument "shade" of the command
## line or of the page first. A play test has the shade on when it does not say it:
## the workspace has no graphics card, so "auto" turned it off in the middle of a run.
static func set_mode(setting: String) -> void:
	var argument := GameState.arg_value("shade")
	if MODES.has(argument):
		mode = argument
	elif GameState.arg_value("playtest") != "":
		mode = "on"
	else:
		mode = setting if MODES.has(setting) else "auto"


func setup(w: VungTau) -> void:
	world = w
	_person_shapes = _new_list("People", person_shape(), true)
	_spots = _new_list("Spots", spot_mesh(), false)
	_tree_spots = _new_list("TreeSpots", spot_mesh(), false)
	_parked_shapes = _new_list("Parked", scooter_shape(), true)
	# The patch of the traffic: a road is higher in its middle, and it hides a flat spot.
	_parked_spots = _new_list("ParkedSpots", TrafficView._patch_mesh(), false)


func _new_list(list_name: String, mesh: Mesh, shape: bool) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = list_name
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.mesh = mesh
	node.multimesh.custom_aabb = AABB(Vector3(-20000, -200, -20000), Vector3(40000, 800, 40000))
	node.visible = false
	if shape:
		as_shape(node)
	else:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


static func as_shape(node: GeometryInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.layers = LAYER


## The boxes ([middle, size] each) as one mesh.
static func boxes_mesh(boxes: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for box: Array in boxes:
		var c: Vector3 = box[0]
		var h: Vector3 = (box[1] as Vector3) * 0.5
		var first := vertices.size()
		for y: float in [-h.y, h.y]:
			for corner: Vector2 in [Vector2(-h.x, -h.z), Vector2(h.x, -h.z), Vector2(h.x, h.z), Vector2(-h.x, h.z)]:
				vertices.append(c + Vector3(corner.x, y, corner.y))
		for k in 4:
			var n := (k + 1) % 4
			indices.append_array([first + k, first + n, first + 4 + n, first + k, first + 4 + n, first + 4 + k])
		indices.append_array([first + 4, first + 5, first + 6, first + 4, first + 6, first + 7])
		indices.append_array([first, first + 2, first + 1, first, first + 3, first + 2])
	return _mesh_of(vertices, indices)


## The mesh of a box from its 8 corners: the lower four, then the upper four, each from
## (-x, -z) to (x, -z), (x, z), and (-x, z).
static func closed_mesh(corners: PackedVector3Array) -> ArrayMesh:
	var indices := PackedInt32Array([4, 5, 6, 4, 6, 7, 0, 2, 1, 0, 3, 2])
	for k in 4:
		var n := (k + 1) % 4
		indices.append_array([k, n, 4 + n, k, 4 + n, 4 + k])
	return _mesh_of(corners, indices)


static func _mesh_of(vertices: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _shape_material())
	return mesh


static var _material: StandardMaterial3D


## Only the faces that look away from the sun make the shade: a wall in the sun is
## then never in the shade of its own shape.
static func _shape_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.cull_mode = BaseMaterial3D.CULL_FRONT
	return _material


## A person of 1.65 m: the legs, the body with the arms, and the head.
static func person_shape() -> ArrayMesh:
	return boxes_mesh([[Vector3(0, 0.42, 0), Vector3(0.28, 0.84, 0.2)], [Vector3(0, 1.1, 0), Vector3(0.44, 0.56, 0.24)],
			[Vector3(0, 1.52, 0), Vector3(0.2, 0.26, 0.22)]])


## A scooter of 1.9 m with its rider: the wheels and the body, the front with the handlebar, and the person.
static func rider_shape() -> ArrayMesh:
	return boxes_mesh([[Vector3(0, 0.45, -0.05), Vector3(0.3, 0.6, 1.7)], [Vector3(0, 0.85, 0.55), Vector3(0.62, 0.34, 0.16)],
			[Vector3(0, 1.12, -0.3), Vector3(0.46, 0.76, 0.34)], [Vector3(0, 1.6, -0.25), Vector3(0.24, 0.28, 0.26)]])


## The shape of a scooter with no rider.
static func scooter_shape() -> ArrayMesh:
	return boxes_mesh([[Vector3(0, 0.45, -0.05), Vector3(0.3, 0.6, 1.7)], [Vector3(0, 0.85, 0.55), Vector3(0.62, 0.34, 0.16)]])


## A flat soft spot of 1 m, for the ground.
static func spot_mesh() -> PlaneMesh:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.0, 0.0, 0.0, SPOT_ALPHA))
	gradient.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	gradient.add_point(0.45, Color(0.0, 0.0, 0.0, SPOT_ALPHA * 0.75))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 64
	var material := StandardMaterial3D.new()
	material.resource_name = "shade_spot"
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.disable_receive_shadows = true
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = material
	return plane


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if world == null or camera == null or world.starting:
		return
	watch(delta)
	_apply()
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_S
		_find_people(camera.global_position)
	_show_people(camera.global_position)
	_show_tree_spots(camera.global_position)
	_show_parked(camera.global_position)
	if world.sun.shadow_enabled:
		_update_houses(camera.global_position)


## R4: "auto" turns the shade off when the middle frame time of MEASURE_S is more
## than SLOW_MS. The first REST_S after "can move" do not count.
func watch(delta: float) -> void:
	if mode != "auto" or too_slow or _warm != null:
		return
	if _rest > 0.0:
		_rest -= delta
		return
	_frames.append(delta * 1000.0)
	_measured += delta
	if _measured < MEASURE_S:
		return
	var slow := middle(_frames) > SLOW_MS
	_frames.clear()
	_measured = 0.0
	if slow:
		_go_off()


## Turns the shade off for the session. In a world, the shaders of a sun without shade
## come first, some in each frame (ShadeWarm).
func _go_off() -> void:
	if world == null or not is_inside_tree():
		_off()
		return
	_warm = ShadeWarm.new()
	_warm.name = "ShadeWarm"
	add_child(_warm)
	_warm.start(world, world.environment, get_viewport().get_camera_3d().global_position)
	_warm.done.connect(_off)


func _off() -> void:
	_warm = null
	too_slow = true
	print("SunShade: the frames are slow, so the shade of the sun is off")


static func middle(values: PackedFloat32Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


## The sun and the layers for the mode and the preset.
func _apply() -> void:
	var sun := world.sun
	var on := is_on()
	if sun.shadow_enabled != on:
		sun.shadow_enabled = on
		# The web needs another light for a sun with shade (Grading).
		world.update_time(world.time_shown.x, world.time_shown.y)
	var low := VungTau.ground_preset == "low"
	sun.shadow_caster_mask = LAYER if low else 0xFFFFFFFF
	_person_shapes.set_meta("use", on)
	_person_shapes.set_meta("real_m", 0.0 if low else REAL_M)
	for cell: Vector2i in _houses:
		if _houses[cell] != null:
			(_houses[cell] as Node3D).visible = on


# --- The houses ---------------------------------------------------------------

## The distance of the farthest house that can shade the ground near the eye.
func house_reach() -> float:
	var down := maxf(-world.sun.global_basis.z.dot(Vector3.DOWN), 0.05)
	var along := sqrt(maxf(1.0 - down * down, 0.0))
	return world.sun.directional_shadow_max_distance + minf(HOUSE_M * along / down, REACH_MOST)


## Makes the shapes of the houses near the eye, one cell in a frame, the nearest first.
func _update_houses(eye: Vector3) -> void:
	if world.town == null:
		return
	# The boxes of a chunk come later than the world: the cells near it are made again.
	var sources: int = world.town.made_chunks()
	if sources != _sources:
		_sources = sources
		for cell: Vector2i in _houses.keys():
			if _houses[cell] == null or int((_houses[cell] as Node).get_meta("sources")) != _count(cell):
				_free_cell(cell)
	var reach := house_reach()
	var at := Vector2(eye.x, eye.z)
	var lo := Vector2i(floori((at.x - reach) / CELL), floori((at.y - reach) / CELL))
	var hi := Vector2i(floori((at.x + reach) / CELL), floori((at.y + reach) / CELL))
	var best := Vector2i.MAX
	var best_d := INF
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var cell := Vector2i(x, z)
			var d := _distance(cell, at)
			if d < reach and d < best_d and not _houses.has(cell):
				best = cell
				best_d = d
	if best != Vector2i.MAX:
		_houses[best] = _make_cell(best)
	for cell: Vector2i in _houses.keys():
		if _distance(cell, at) > reach + CELL:
			_free_cell(cell)


## All the shapes of the houses near a point now (a picture, a test).
func prepare_at(eye: Vector3) -> void:
	_apply()
	for i in 200:
		var before := _houses.size()
		_update_houses(eye)
		if _houses.size() <= before:
			return


static func _distance(cell: Vector2i, at: Vector2) -> float:
	var near := at.clamp(Vector2(cell) * CELL, Vector2(cell + Vector2i.ONE) * CELL)
	return near.distance_to(at)


func _free_cell(cell: Vector2i) -> void:
	if _houses[cell] != null:
		(_houses[cell] as Node).queue_free()
	_houses.erase(cell)


func _count(cell: Vector2i) -> int:
	return _rings(cell).size()


## The houses with their middle in the cell: [outline, base, top] each.
func _rings(cell: Vector2i) -> Array:
	var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL
	var out: Array = []
	for box: Array in world.town.boxes_near(middle, CELL * 0.71) + _other_houses():
		var c := Vector2.ZERO
		for p: Vector2 in box[0]:
			c += p / (box[0] as PackedVector2Array).size()
		if Vector2i(floori(c.x / CELL), floori(c.y / CELL)) == cell:
			out.append(box)
	return out


var _others: Array = []
var _others_built := false


## The buildings that are no box of the town: the models and the simple buildings of the
## showcase, and the known places with an outline.
func _other_houses() -> Array:
	var built := world.showcase == null or world.showcase.is_built()
	if _others_built or not built:
		return _others
	_others_built = true
	if world.showcase:
		for entry: Dictionary in world.showcase.models:
			var box: AABB = entry.box
			if box.size.y > 2.5:
				_others.append([entry.footprint, float(entry.base), float(entry.base) + box.end.y])
				# On High, the sun sees the real meshes too: this house has its shape, and does not cast its shade two times.
				(entry.model as WorldModel).set_shade(false)
		for entry: Dictionary in world.showcase.stand_ins:
			_others.append([entry.outline, (entry.center as Vector3).y, float(entry.top)])
	if world.town.stand_ins:
		for box: Array in world.town.stand_ins.houses():
			_others.append(box)
	return _others


func _make_cell(cell: Vector2i) -> MeshInstance3D:
	var rings := _rings(cell)
	var origin := Vector3((cell.x + 0.5) * CELL, 0.0, (cell.y + 0.5) * CELL)
	var mesh := houses_mesh(rings, origin)
	if mesh == null:
		return null
	var node := MeshInstance3D.new()
	node.name = "Houses_%d_%d" % [cell.x, cell.y]
	node.mesh = mesh
	node.position = origin
	node.set_meta("sources", rings.size())
	as_shape(node)
	add_child(node)
	return node


## The houses ([outline, base, top] each) as closed shapes. Null with no house.
static func houses_mesh(rings: Array, origin: Vector3) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for box: Array in rings:
		var ring: PackedVector2Array = (box[0] as PackedVector2Array).duplicate()
		if ring.size() > 3 and ring[0].distance_to(ring[-1]) < 0.01:
			ring.remove_at(ring.size() - 1)
		if ring.size() < 3:
			continue
		if _area(ring) < 0.0:
			ring.reverse()
		var first := vertices.size()
		for p in ring:
			vertices.append(Vector3(p.x - origin.x, float(box[1]) - UNDER_GROUND, p.y - origin.z))
			vertices.append(Vector3(p.x - origin.x, float(box[2]), p.y - origin.z))
		for k in ring.size():
			var a := first + k * 2
			var b := first + (k + 1) % ring.size() * 2
			indices.append_array([a, b, b + 1, a, b + 1, a + 1])
		var flat := Geometry2D.triangulate_polygon(ring)
		for k in range(0, flat.size(), 3):
			var t: Array[int] = [flat[k], flat[k + 1], flat[k + 2]]
			if _area(PackedVector2Array([ring[t[0]], ring[t[1]], ring[t[2]]])) < 0.0:
				t = [t[0], t[2], t[1]]
			for m in t:
				indices.append(first + m * 2 + 1)
			for m: int in [t[0], t[2], t[1]]:
				indices.append(first + m * 2)
	return _mesh_of(vertices, indices) if not vertices.is_empty() else null


## Two times the area of a ring, positive when it turns right on the map (x to the right, z down).
static func _area(ring: PackedVector2Array) -> float:
	var sum := 0.0
	for k in ring.size():
		sum += ring[k].cross(ring[(k + 1) % ring.size()])
	return sum


# --- The people and the spots ---------------------------------------------------

## The people near the eye: the models with a skeleton (WorldModel) that show.
func _find_people(eye: Vector3) -> void:
	var near: Array = []
	for node: Node in get_tree().get_nodes_in_group(WorldModel.PEOPLE):
		var model := node as WorldModel
		var d := eye.distance_to(model.global_position)
		if d < PEOPLE_M:
			near.append([d, model])
		else:
			model.set_shade(false)
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_people.clear()
	for entry: Array in near.slice(0, PEOPLE_MOST):
		_people.append(entry[1])


func _show_people(eye: Vector3) -> void:
	var shapes := PackedFloat32Array()
	var spots := PackedFloat32Array()
	var with_shapes: bool = _person_shapes.get_meta("use", false)
	var real_m: float = _person_shapes.get_meta("real_m", 0.0)
	var spot := SPOT_WITH_SHADE if is_on() else 1.0
	var reals := 0
	for node in _people:
		if not is_instance_valid(node) or not node.is_visible_in_tree():
			continue
		var t := node.global_transform
		var is_real := with_shapes and reals < REAL_MOST and eye.distance_to(t.origin) < real_m
		reals += int(is_real)
		node.set_shade(is_real)
		if with_shapes and not is_real:
			shapes.append_array(TreeField._transform_floats(t))
		spots.append_array(TreeField._transform_floats(Transform3D(
				Basis.from_scale(Vector3(0.8, 1.0, 0.8) * lerpf(0.8, 1.0, spot)), t.origin + Vector3(0, 0.025, 0))))
	_fill(_person_shapes, shapes)
	_fill(_spots, spots)


## The parked motorbikes near the eye: their shapes with the shade, and a soft spot under each one. The
## spot is the only dark place under a motorbike that stands in the shade of a tree or a house (plan 0040).
func _show_parked(eye: Vector3) -> void:
	var on := is_on()
	if _wait < LOOK_S and eye.distance_to(_parked_eye) < 3.0:
		return
	_parked_eye = eye
	var places := PackedFloat32Array()
	if world.town and world.town.scooters:
		places.append_array(world.town.scooters.places_near(eye, PEOPLE_M))
	if world.parked:
		places.append_array(_row_places(eye))
	_fill(_parked_shapes, places.duplicate() if on else PackedFloat32Array())
	var spots := PackedFloat32Array()
	# The height of the patch gives its darkness.
	for i in range(0, places.size(), 12):
		var x := Vector3(places[i], places[i + 4], places[i + 8])
		var y := Vector3(places[i + 1], places[i + 5], places[i + 9])
		var z := Vector3(places[i + 2], places[i + 6], places[i + 10])
		spots.append_array(TreeField._transform_floats(Transform3D(Basis(x, y, z),
				Vector3(places[i + 3], places[i + 7] + 0.03, places[i + 11]))))
	_fill(_parked_spots, spots)


func _row_places(eye: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for row: Dictionary in world.parked.rows.values():
		var points: Array = row.points
		if points.is_empty() or not (row.node as Node3D).is_visible_in_tree():
			continue
		# A row is at most 40 m long.
		if eye.distance_to(points[0]) > PEOPLE_M + 60.0:
			continue
		for model_id: String in Parked.MODELS:
			for item: Dictionary in (row.node as WorldRow).items_of(model_id):
				var at: Transform3D = item.at
				if not item.hidden and eye.distance_to(at.origin) < PEOPLE_M:
					out.append_array(TreeField._transform_floats(at))
	return out


## With the shade off, a wide soft spot under each tree near the eye.
func _show_tree_spots(eye: Vector3) -> void:
	if is_on():
		_tree_spots.visible = false
		_tree_eye = Vector3(INF, 0.0, 0.0)
		return
	if eye.distance_to(_tree_eye) < 8.0 or world.trees == null:
		return
	_tree_eye = eye
	var spots := PackedFloat32Array()
	for tree: Array in world.trees.all_trees_near(eye, 60.0):
		var p: Vector3 = tree[0]
		var ground := world.ground_height(p.x, p.z)
		var radius := 5.0
		# The slope of the ground under the spot.
		var dx := world.ground_height(p.x + 1.5, p.z) - world.ground_height(p.x - 1.5, p.z)
		var dz := world.ground_height(p.x, p.z + 1.5) - world.ground_height(p.x, p.z - 1.5)
		var b := Basis(Vector3(radius, dx / 3.0 * radius, 0), Vector3.UP, Vector3(0, dz / 3.0 * radius, radius))
		spots.append_array(TreeField._transform_floats(Transform3D(b, Vector3(p.x, ground + 0.05, p.z))))
	_fill(_tree_spots, spots)


static func _fill(node: MultiMeshInstance3D, floats: PackedFloat32Array) -> void:
	var count := floats.size() / 12
	node.visible = count > 0
	if count == 0:
		return
	var multimesh := node.multimesh
	if multimesh.instance_count < count:
		multimesh.instance_count = nearest_po2(maxi(count, 16))
	floats.resize(multimesh.instance_count * 12)
	multimesh.buffer = floats
	multimesh.visible_instance_count = count
