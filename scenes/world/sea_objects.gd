class_name SeaObjects
extends Node3D
## The objects on the sea of data/geo/build/sea_objects.json (plan 0005,
## R13a): cargo ships at anchor far offshore, small fishing boats in the bay of
## Bãi Trước, the round basket boats (thúng) of the fishermen, rows of fishing
## stakes off Hạ Long (Q6), the pier, and the rock groynes. The ships and the
## boats float: they move up and down with the tide. A boat or a thúng sits on
## the sea floor when the water is lower than its draft. The pier and the
## groynes have collision, so the player can walk on them.

const PILE_SPACING := 6.0
const SEA_FLOOR := -4.0
## The depth of a small boat in the water.
const DRAFT := 0.35
## The thúng chai of World (plan 0026, R8), when data/world/orders.json has it:
## its diameter in the GLB, and how deep it sits in the water.
const BASKET_MODEL := "thung_chai"
const BASKET_MODEL_DIAMETER := 1.84
const BASKET_DRAFT := 0.15
## The fishing boat (ghe) of World (plan 0026, R8, Q10: with the eyes on the
## bow): its length (m, along z, from its receipt), how deep it sits in the
## water (the receipt gives a draft of 1 m with its load; a moored boat has no
## load: a builder value), and the distance (m) after which the plain boat of
## plan 0005 stands in for it (a boat there is a few pixels, and 40 boats of
## 3 000 triangles each are too many for Low).
const BOAT_MODEL := "ghe_danh_ca"
const BOAT_MODEL_LENGTH := 11.15
const BOAT_DRAFT := 0.75
const BOAT_FAR_END := 400.0
## The end of the far level of the ghe for a preset, if not BOAT_FAR_END. On Low
## the far level of a ghe is 3 000 triangles, and the boats of the bay had
## 31 920 triangles in the shot S2 (report 0026, PT-73): past 250 m the plain
## boat is there. The value of the preset at the start; a change of the preset
## later does not change it.
const BOAT_FAR_ENDS := {"low": 250.0}
## The distance (m) to which the pier, the groynes, and the stakes show, for a
## preset that has one (else to the end of the view). On Low, the stakes and
## the groynes far along the coast were many triangles of a few pixels. Each
## pier part, each groyne, and each row of stakes is one mesh, so each one
## leaves the view at its own distance. The value of the preset at the start.
const FIXED_RANGES := {"low": 800.0}

var ships: Array = []
var boats: Array = []
var baskets: Array = []
var stake_count := 0
## The basket boats that are models of World (plan 0026, R8).
var world_baskets := 0
## The fishing boats that are the ghe of World.
var world_boats := 0
var pier_parts := 0
var groyne_count := 0
var _floating: Node3D
var _boats_node: Node3D
## Each boat and thúng: [node, the sea floor under it].
var _afloat: Array = []
var _time := 0.0


func setup(path: String) -> bool:
	if not GeoData.has_file(path):
		return false
	var parsed: Variant = JSON.parse_string(GeoData.read_text(path))
	if not parsed is Dictionary:
		return false
	ships = parsed.get("cargo_ships", [])
	boats = parsed.get("fishing_boats", [])
	_floating = Node3D.new()
	_floating.name = "Ships"
	add_child(_floating)
	_boats_node = Node3D.new()
	_boats_node.name = "Boats"
	add_child(_boats_node)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.75
	var ship_batch := MeshBatch.new()
	for ship: Dictionary in ships:
		_add_ship(ship_batch, ship)
	ship_batch.commit(_floating, {"hull": material}, "Ship")
	for i in boats.size():
		var boat_batch := MeshBatch.new()
		_add_boat(boat_batch, boats[i])
		var holder := _add_afloat(boat_batch, material, "Boat_%d" % i, float(boats[i].get("floor_m", SEA_FLOOR)))
		_add_world_boat(boats[i], holder)
	baskets = parsed.get("basket_boats", [])
	for i in baskets.size():
		if _add_world_basket(baskets[i], "Thung_%d" % i):
			continue
		var basket_batch := MeshBatch.new()
		_add_basket(basket_batch, baskets[i])
		_add_afloat(basket_batch, material, "Thung_%d" % i, float(baskets[i].get("floor_m", SEA_FLOOR)))
	var fixed_end := float(FIXED_RANGES.get(WorldModel.preset, 0.0))
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = Layers.FLOOR
	body.collision_mask = 0
	add_child(body)
	var pier: Dictionary = parsed.get("ferry_pier", {})
	for part: Dictionary in pier.get("parts", []):
		var pier_batch := MeshBatch.new()
		_add_pier(pier_batch, body, part.points, float(pier.get("width_m", 6.0)), float(pier.get("deck_m", 2.8)))
		_commit_part(pier_batch, material, "Pier_%d" % pier_parts, fixed_end)
		pier_parts += 1
	var groynes: Dictionary = parsed.get("groynes", {})
	for line: Dictionary in groynes.get("lines", []):
		var groyne_batch := MeshBatch.new()
		_add_groyne(groyne_batch, body, line.points, float(groynes.get("width_m", 4.0)),
				float(groynes.get("height_m", 1.6)), hash(line.osm))
		_commit_part(groyne_batch, material, "Groyne_%d" % groyne_count, fixed_end)
		groyne_count += 1
	var stakes: Dictionary = parsed.get("fishing_stakes", {})
	var rows: Array = stakes.get("rows", [])
	for i in rows.size():
		var stake_batch := MeshBatch.new()
		for stake: Array in rows[i].stakes:
			_add_stake(stake_batch, stake, float(stakes.get("height_m", 1.8)))
			stake_count += 1
		_commit_part(stake_batch, material, "Stakes_%d" % i, fixed_end)
	return true


## Adds the mesh of a fixed part (a pier part, a groyne, or a row of stakes),
## which shows to the distance end (0: to the end of the view).
func _commit_part(batch: MeshBatch, material: Material, name_text: String, end: float) -> void:
	var meshes := batch.commit(self, {"hull": material}, name_text)
	if end <= 0.0:
		return
	for node: Variant in meshes.values():
		var g := node as GeometryInstance3D
		g.visibility_range_end = end
		g.visibility_range_end_margin = 50.0
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


func _add_afloat(batch: MeshBatch, material: Material, name_text: String, bottom: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = name_text
	_boats_node.add_child(holder)
	batch.commit(holder, {"hull": material}, name_text)
	_afloat.append([holder, bottom])
	return holder


## The ghe of World at the place of a fishing boat, in the holder of the plain
## boat: the ghe to BOAT_FAR_END m, the plain boat beyond (plan 0026, R8, Q10).
func _add_world_boat(boat: Dictionary, holder: Node3D) -> void:
	if WorldModel.order(BOAT_MODEL).is_empty():
		return
	var model := WorldModel.make(BOAT_MODEL, WorldMaterials.DEFAULT_PAINT, "boat")
	if model == null:
		return
	var size := float(boat.length_m) / BOAT_MODEL_LENGTH
	var basis := Basis(Vector3.UP, deg_to_rad(-float(boat.heading_deg))).scaled(Vector3.ONE * size)
	var p: Array = boat.position
	model.transform = Transform3D(basis, Vector3(float(p[0]), -BOAT_DRAFT * size, float(p[1])))
	var far_end := float(BOAT_FAR_ENDS.get(WorldModel.preset, BOAT_FAR_END))
	model.far_end = far_end
	holder.add_child(model)
	model.apply_ranges()
	# The plain boat shows only beyond the ghe.
	for geometry in holder.find_children("*", "GeometryInstance3D", false, false):
		var g := geometry as GeometryInstance3D
		g.visibility_range_begin = far_end
		g.visibility_range_begin_margin = WorldModel.fade_m()
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	world_boats += 1


## Ships and boats float on the sea. The boats rock a little. A boat or a
## thúng sits on the sea floor when the water is lower than DRAFT.
func update_sea(sea_level: float, delta: float) -> void:
	_time += delta
	_floating.position.y = sea_level
	var bob := 0.05 * sin(_time * 1.3)
	for item: Array in _afloat:
		var bottom: float = item[1]
		var holder: Node3D = item[0]
		holder.position.y = sea_level + bob if sea_level - bottom > DRAFT else bottom + DRAFT


static func _place(item: Dictionary) -> Transform3D:
	var p: Array = item.position
	return Transform3D(Basis(Vector3.UP, deg_to_rad(-float(item.heading_deg))), Vector3(p[0], 0.0, p[1]))


## A cargo ship at anchor: the hull, the superstructure at the stern, and the
## cargo (containers, hatches, or tanks). The bow is at -Z.
func _add_ship(batch: MeshBatch, ship: Dictionary) -> void:
	var xform := _place(ship)
	var length := float(ship.length_m)
	var beam := length * 0.15
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ship.seed)
	var hull_colors := [Color("#1E2B3A"), Color("#2F2F33"), Color("#5A2420"), Color("#1F3D2E")]
	var hull: Color = hull_colors[rng.randi() % hull_colors.size()]
	var box := func(size: Vector3, center: Vector3, color: Color) -> void:
		batch.box("hull", size, xform * center, color, xform.basis)
	# The hull: red below the water line, the hull color above it, and a pointed bow.
	box.call(Vector3(beam, 3.0, length * 0.86), Vector3(0, -1.5, length * 0.06), Color("#7A2A22"))
	box.call(Vector3(beam, 7.0, length * 0.86), Vector3(0, 3.5, length * 0.06), hull)
	box.call(Vector3(beam * 0.55, 9.0, length * 0.1), Vector3(0, 2.6, -length * 0.42), hull)
	box.call(Vector3(beam * 0.3, 8.5, length * 0.06), Vector3(0, 2.8, -length * 0.49), hull)
	# The superstructure at the stern, with a funnel.
	var stern := length * 0.4
	box.call(Vector3(beam * 0.9, 10.0, length * 0.08), Vector3(0, 12.0, stern), Color("#E8E6E0"))
	box.call(Vector3(beam * 1.05, 1.0, length * 0.04), Vector3(0, 16.2, stern - length * 0.01), Color("#E8E6E0"))
	box.call(Vector3(beam * 0.25, 5.0, length * 0.03), Vector3(0, 19.0, stern + length * 0.02), Color("#C23A2B"))
	match String(ship.kind):
		"container":
			var colors := [Color("#B8452F"), Color("#2E5E8C"), Color("#D8A93A"), Color("#3E7A4B"), Color("#8C8C88"),
					Color("#6B3A7A")]
			var rows := int(length * 0.6 / 13.0)
			for i in rows:
				var z := -length * 0.32 + i * 13.0
				var height := 2.6 * rng.randi_range(2, 5)
				box.call(Vector3(beam * 0.92, height, 12.2), Vector3(0, 7.0 + height / 2.0, z),
						colors[rng.randi() % colors.size()])
		"bulk":
			for i in 5:
				var z := -length * 0.3 + i * length * 0.13
				box.call(Vector3(beam * 0.7, 1.4, length * 0.09), Vector3(0, 7.7, z), Color("#6B6B66"))
				if i < 4:
					box.call(Vector3(1.0, 12.0, 1.0), Vector3(beam * 0.3, 13.0, z + length * 0.065), Color("#D9B23A"))
		_:
			box.call(Vector3(beam * 0.9, 0.4, length * 0.7), Vector3(0, 7.2, -length * 0.02), Color("#3F5A44"))
			box.call(Vector3(beam * 0.15, 1.2, length * 0.66), Vector3(0, 8.0, -length * 0.02), Color("#B9B5AA"))


## A small wooden fishing boat (ghe): a blue hull with a red line, and a cabin.
func _add_boat(batch: MeshBatch, boat: Dictionary) -> void:
	var xform := _place(boat)
	var length := float(boat.length_m)
	var beam := length * 0.3
	var box := func(size: Vector3, center: Vector3, color: Color) -> void:
		batch.box("hull", size, xform * center, color, xform.basis)
	box.call(Vector3(beam, 1.1, length * 0.8), Vector3(0, 0.15, 0.05 * length), Color("#2F64A8"))
	box.call(Vector3(beam * 0.6, 1.0, length * 0.2), Vector3(0, 0.35, -0.48 * length), Color("#2F64A8"))
	box.call(Vector3(beam * 1.02, 0.18, length * 0.82), Vector3(0, 0.62, 0.05 * length), Color("#B8312A"))
	box.call(Vector3(beam * 0.7, 1.4, length * 0.25), Vector3(0, 1.4, 0.18 * length), Color("#D9D2BE"))
	box.call(Vector3(beam * 0.8, 0.12, length * 0.3), Vector3(0, 2.15, 0.18 * length), Color("#3C6A9E"))
	box.call(Vector3(0.12, 3.5, 0.12), Vector3(0, 2.2, -0.15 * length), Color("#6B4E33"))


## The thúng chai of World at the place of a basket boat, on the water with the
## tide (plan 0026, R8). False when the game has no such model.
func _add_world_basket(basket: Dictionary, name_text: String) -> bool:
	if WorldModel.order(BASKET_MODEL).is_empty():
		return false
	var model := WorldModel.make(BASKET_MODEL, WorldMaterials.DEFAULT_PAINT, "boat")
	if model == null:
		return false
	var p: Array = basket.position
	var holder := Node3D.new()
	holder.name = name_text
	holder.position = Vector3(float(p[0]), 0.0, float(p[1]))
	_boats_node.add_child(holder)
	var size := float(basket.diameter_m) / BASKET_MODEL_DIAMETER
	var basis := Basis(Vector3.UP, deg_to_rad(float(basket.heading_deg))).scaled(Vector3.ONE * size)
	model.transform = Transform3D(basis, Vector3(0.0, -BASKET_DRAFT, 0.0))
	holder.add_child(model)
	model.apply_ranges()
	_afloat.append([holder, float(basket.get("floor_m", SEA_FLOOR))])
	world_baskets += 1
	return true


## A round basket boat (thúng chai): woven bamboo, dark with tar, with a rim.
func _add_basket(batch: MeshBatch, basket: Dictionary) -> void:
	var p: Array = basket.position
	var radius := float(basket.diameter_m) / 2.0
	var center := Vector3(p[0], 0.05, p[1])
	batch.cylinder("hull", radius, 0.6, center, Color("#3A2F25"), 12)
	batch.cylinder("hull", radius + 0.05, 0.1, center + Vector3(0, 0.32, 0), Color("#6B5638"), 12)
	batch.box("hull", Vector3(radius * 1.6, 0.06, 0.25), center + Vector3(0, 0.2, 0), Color("#7A6446"),
			Basis(Vector3.UP, deg_to_rad(float(basket.heading_deg))))


## A fishing stake: a thin wood pole from the sea floor to height above the mean sea level.
func _add_stake(batch: MeshBatch, stake: Array, height: float) -> void:
	var bottom := float(stake[2])
	batch.box("hull", Vector3(0.12, height - bottom, 0.12), Vector3(stake[0], (height + bottom) / 2.0, stake[1]),
			Color("#6E5B43"))


## The ferry pier: a concrete deck on piles, with a low rail.
func _add_pier(batch: MeshBatch, body: StaticBody3D, points: Array, width: float, deck: float) -> void:
	for i in points.size() - 1:
		var a := Vector3(points[i][0], deck, points[i][1])
		var b := Vector3(points[i + 1][0], deck, points[i + 1][1])
		var length := a.distance_to(b)
		if length < 0.1:
			continue
		var basis := Basis.looking_at((b - a).normalized(), Vector3.UP)
		var middle := (a + b) / 2.0
		batch.box("hull", Vector3(width, 0.5, length + 0.5), middle, Color("#B9B4A8"), basis)
		for side in [-1.0, 1.0]:
			batch.box("hull", Vector3(0.15, 0.9, length), middle + basis * Vector3(side * (width / 2.0 - 0.1), 0.7, 0),
					Color("#D8D4CA"), basis)
		var count := int(length / PILE_SPACING) + 1
		for j in count:
			var at := a.lerp(b, float(j) / maxf(count - 1, 1))
			for side in [-1.0, 1.0]:
				var pile := at + basis * Vector3(side * (width / 2.0 - 0.4), 0, 0)
				batch.box("hull", Vector3(0.5, deck - SEA_FLOOR, 0.5), Vector3(pile.x, (deck + SEA_FLOOR) / 2.0 - 0.25,
						pile.z), Color("#8E8A80"))
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(width, 0.5, length + 0.5)
		shape.shape = box_shape
		shape.transform = Transform3D(basis, middle)
		body.add_child(shape)


## A groyne: a line of rough rocks from the sea wall into the sea.
func _add_groyne(batch: MeshBatch, body: StaticBody3D, points: Array, width: float, height: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in points.size() - 1:
		var a := Vector3(points[i][0], 0.0, points[i][1])
		var b := Vector3(points[i + 1][0], 0.0, points[i + 1][1])
		var length := a.distance_to(b)
		if length < 0.1:
			continue
		var count := int(length / 1.2) + 1
		for j in count:
			var at := a.lerp(b, float(j) / maxf(count - 1, 1))
			for k in 3:
				var size := Vector3(rng.randf_range(1.0, 1.8), rng.randf_range(0.8, 1.4), rng.randf_range(1.0, 1.8))
				var offset := Vector3(rng.randf_range(-width / 2.0, width / 2.0), 0, rng.randf_range(-0.5, 0.5))
				var top := height - absf(offset.x) * 0.25 + rng.randf_range(-0.2, 0.1)
				var tint := rng.randf_range(0.85, 1.1)
				batch.box("hull", Vector3(size.x, top - SEA_FLOOR, size.z), at + offset + Vector3(0, (top + SEA_FLOOR) / 2.0, 0),
						Color("#6E6A62") * tint, Basis(Vector3.UP, rng.randf() * TAU))
		var basis := Basis.looking_at((b - a).normalized(), Vector3.UP)
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(width * 0.8, 0.6, length)
		shape.shape = box_shape
		shape.transform = Transform3D(basis, (a + b) / 2.0 + Vector3(0, height - 0.5, 0))
		body.add_child(shape)
