class_name TownLook
extends RefCounted
## Plan 0036: the values that the shaders of the town share (town_look.gdshaderinc):
## the choices of the lots, the paints, the accents, and the signs.

const LOTS := "town/lots.png"
const SIGNS := "res://assets/town/signs.png"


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
	if lots != null:
		material.set_shader_parameter("lots", lots)
