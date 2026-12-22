class_name WorldMaterials
extends RefCounted
## The materials of the game for the material roles of World (plan 0023, D3).
##
## data/world/materials.json gives a material of the game for each role. The
## GLB files of World name each material by its role. Several roles can have
## one material: a house merges its roles into 6 materials (plan 0009, R7a,
## the set "house").

const PATH := "res://data/world/materials.json"
## The default color of a paint material.
const DEFAULT_PAINT := Color("#8E9092")

static var _shared: WorldMaterials = null

var data: Dictionary = {}
var _cache: Dictionary = {}  # material name, or name + "/" + paint -> Material
## Plan 0033, D4: true when the lamps are on (DayLight.lamps_on()).
var lamps := false
## The materials of World with a light of their own (a glow image or an
## emission color): weak references, so that a level that the game releases
## does not stay in memory.
var _glowing: Array[WeakRef] = []
var _glowing_ids: Dictionary = {}  # instance id -> true


## The library, loaded one time.
static func shared() -> WorldMaterials:
	if _shared == null:
		_shared = WorldMaterials.new()
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_shared.data = parsed
		else:
			push_error("WorldMaterials: cannot read %s." % PATH)
	return _shared


## The name of the game material of a role, or "" when the role has none.
## A set ("house") has its own roles first.
func material_name(role: String, material_set := "") -> String:
	if material_set != "":
		var roles: Dictionary = data.get(material_set, {}).get("roles", {})
		if roles.has(role):
			return str(roles[role])
	var all_roles: Dictionary = data.get("roles", {})
	if all_roles.has(role):
		return str(all_roles[role])
	var patterns: Dictionary = data.get("patterns", {})
	for pattern: String in patterns:
		if role.match(pattern):
			return str(patterns[pattern])
	return ""


## The values of a game material.
func values(material: String, material_set := "") -> Dictionary:
	if material_set != "" and data.get(material_set, {}).get("materials", {}).has(material):
		return data[material_set].materials[material]
	return data.get("materials", {}).get(material, {})


## True when the material shows the paint color of the model.
func is_paint(material: String, material_set := "") -> bool:
	return bool(values(material, material_set).get("paint", false))


## True when a surface with this role shows nothing (the collision boxes of a house).
func is_hidden(role: String, material_set := "") -> bool:
	return bool(values(material_name(role, material_set), material_set).get("hidden", false))


## The material of the game for a surface of a GLB. "source" is the material
## of the GLB (its texture stays when the game material asks for it). Gives
## null for a role with no material.
func material_for(role: String, source: Material, paint := DEFAULT_PAINT, material_set := "") -> Material:
	var name := material_name(role, material_set)
	if name == "":
		return null
	var v := values(name, material_set)
	if v.is_empty():
		return null
	# A building or a sculpture of World keeps its own maps (plan 0026, D4).
	if bool(v.get("keep", false)) and source != null:
		_follow_lamps(source)
		return source
	var keep_source := bool(v.get("texture", false)) or bool(v.get("vertex_mean", false))
	var key := "%s/%s" % [material_set, name]
	if bool(v.get("paint", false)):
		key += "/" + paint.to_html(false)
	if keep_source:
		key += "/%d" % (source.get_instance_id() if source else 0)
	if _cache.has(key):
		return _cache[key]
	var m: StandardMaterial3D
	if keep_source and source is StandardMaterial3D:
		m = (source as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		m = StandardMaterial3D.new()
	m.resource_name = name
	if bool(v.get("hidden", false)):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0, 0, 0, 0)
		_cache[key] = m
		return m
	# A material that keeps the GLB material keeps its color (the tint of the
	# order: the hair color, the clothes colors), its texture, and its
	# transparency (the edges of the hair). Only the roughness and the
	# metallic value are the values of the game.
	if not keep_source:
		var color := Color(str(v.get("color", "#FFFFFF")))
		if bool(v.get("paint", false)):
			color = paint
		if v.has("alpha"):
			color.a = float(v.alpha)
		m.albedo_color = color
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if v.has("alpha") else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.vertex_color_use_as_albedo = false
	m.roughness = float(v.get("roughness", 0.8))
	m.metallic = float(v.get("metallic", 0.0))
	m.metallic_specular = 0.5
	if keep_source:
		_follow_lamps(m)
	_cache[key] = m
	return m


## Plan 0033, D4: the lamps go on or off. A material of World with a light of
## its own (a lit pane: the glow image of a level with a bake) glows only when
## the lamps are on; by day the pane shows its glass.
func set_lamps(on: bool) -> void:
	lamps = on
	var kept: Array[WeakRef] = []
	for ref in _glowing:
		var m := ref.get_ref() as StandardMaterial3D
		if m == null:
			continue
		kept.append(ref)
		_apply_lamps(m)
	if kept.size() != _glowing.size():
		_glowing_ids.clear()
		for ref in kept:
			_glowing_ids[(ref.get_ref() as Object).get_instance_id()] = true
	_glowing = kept


## A material of World with a light of its own follows the lamps from now.
## Its glow when the lamps are on is the glow of the GLB.
func _follow_lamps(material: Material) -> void:
	var m := material as StandardMaterial3D
	if m == null or not m.emission_enabled or _glowing_ids.has(m.get_instance_id()):
		return
	if m.emission_texture == null and m.emission == Color.BLACK:
		return
	# (A copy of a material that follows the lamps has the glow of the GLB in
	# its meta already.)
	if not m.has_meta(&"world_glow"):
		m.set_meta(&"world_glow", m.emission_energy_multiplier)
	_glowing_ids[m.get_instance_id()] = true
	_glowing.append(weakref(m))
	_apply_lamps(m)


func _apply_lamps(m: StandardMaterial3D) -> void:
	m.emission_energy_multiplier = float(m.get_meta(&"world_glow", 1.0)) if lamps else 0.0


## True when the material of the role keeps the look of the GLB (a building, a
## sculpture, the skin, the hair, and the clothes of people), not a look of the
## game.
func keeps_look(role: String, material_set := "") -> bool:
	var v := values(material_name(role, material_set), material_set)
	return bool(v.get("keep", false)) or bool(v.get("texture", false)) or bool(v.get("vertex_mean", false))


## A kept material of a GLB that shows the colors at the points of its mesh,
## when it has no image map (a sculpture from edits of data/world/drawings/).
## A material with a map stays as it is: its map has the colors already.
func with_vertex_colors(source: Material) -> Material:
	var m := source as StandardMaterial3D
	if m == null or m.albedo_texture != null or m.vertex_color_use_as_albedo:
		return source
	var key := "vertex/%d" % m.get_instance_id()
	if not _cache.has(key):
		var copy := m.duplicate() as StandardMaterial3D
		copy.vertex_color_use_as_albedo = true
		_cache[key] = copy
	return _cache[key]


## The color of the game for a role, with no light (the impostor pictures and
## the MultiMesh colors use it).
func color_of(role: String, material_set := "") -> Color:
	return Color(str(values(material_name(role, material_set), material_set).get("color", "#FFFFFF")))
