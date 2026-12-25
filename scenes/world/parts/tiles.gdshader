// Polished granite or ceramic tiles on a house front or a step (plan 0004, R7,
// R11). pattern 0: plain square tiles. 1: granite with speckles. 2: tiles
// with a printed pattern.
shader_type spatial;
render_mode cull_back, diffuse_burley;

#include "res://scenes/world/parts/house_looks.gdshaderinc"

instance uniform vec4 tile_color : source_color = vec4(0.72, 0.7, 0.66, 1.0);
instance uniform vec4 second_color : source_color = vec4(0.55, 0.36, 0.29, 1.0);
instance uniform float pattern = 0.0;
instance uniform float tile_size = 0.3;
instance uniform float seed = 0.0;

varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	Look look = tiles_look(local_pos, local_normal, color_in_a(tile_color), color_in_a(second_color), pattern, tile_size, seed);
	ALBEDO = look.color;
	ROUGHNESS = look.roughness;
	METALLIC = look.metallic;
	SPECULAR = look.specular;
	ALBEDO = color_out(ALBEDO);
}
