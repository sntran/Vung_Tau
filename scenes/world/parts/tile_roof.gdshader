// Pitched roof of terracotta tiles (plan 0004, R7, R10c), with age and moss.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://scenes/world/parts/house_looks.gdshaderinc"

instance uniform vec4 roof_color : source_color = vec4(0.83, 0.61, 0.51, 1.0);
instance uniform float age = 0.3;
instance uniform float seed = 0.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	Look look = tile_roof_look(local_pos, color_in_a(roof_color), age, seed);
	ALBEDO = look.color;
	ROUGHNESS = look.roughness;
	METALLIC = look.metallic;
	SPECULAR = look.specular;
	ALBEDO = color_out(ALBEDO);
}
