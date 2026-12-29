class_name TownLook
extends RefCounted
## Plan 0036: the values that the shaders of the town share (town_look.gdshaderinc):
## the choices of the lots, the paints, the accents, and the signs.

const LOTS := "town/lots.png"
const SIGNS := "res://assets/town/signs.png"
## The length of the list "service_signs" of the shader: the picture has room for 64 signs, and 0 is no sign.
const SIGN_COUNT := 65


static func set_values(material: ShaderMaterial, lots: Texture2D = null) -> void:
	var noise := HouseMaterials.noise_textures()
	material.set_shader_parameter("noise_smooth", noise[0])
	material.set_shader_parameter("noise_detail", noise[1])
	material.set_shader_parameter("plaster", load("res://assets/textures/look/plaster/diffuse.jpg"))
	material.set_shader_parameter("paints", HousePalette.town_paints())
	material.set_shader_parameter("accents", HousePalette.town_accents())
	var signs := HousePalette.town_signs()
	material.set_shader_parameter("sign_backs", signs[0])
	material.set_shader_parameter("sign_letters", signs[1])
	material.set_shader_parameter("signs", load(SIGNS))
	material.set_shader_parameter("service_signs", _service_signs())
	if lots != null:
		material.set_shader_parameter("lots", lots)


## 1 for the number of each sign whose shop has a bright room with mirrors and a desk, not shelves ("room" of
## data/world/town_signs.json).
static func _service_signs() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SIGN_COUNT)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/town_signs.json"))
	var list: Array = parsed.get("signs", []) if parsed is Dictionary else []
	for i in mini(list.size(), SIGN_COUNT - 1):
		out[i + 1] = 1.0 if str(list[i].get("room", "")) == "service" else 0.0
	return out
