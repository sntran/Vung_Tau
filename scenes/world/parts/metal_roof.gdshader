// Corrugated metal roof (tôn, plan 0004, R7, R10c). The ridges run down the
// slope. Rust shows in streaks along the ridges.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://scenes/world/parts/house_looks.gdshaderinc"

instance uniform vec4 roof_color : source_color = vec4(0.58, 0.72, 0.72, 1.0);
// 0: new metal. 1: much rust.
instance uniform float rust = 0.3;
instance uniform float seed = 0.0;
// The direction of the ridges in the local space: 0 along x, 1 along z.
instance uniform float ridges_along_z = 1.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	Look look = metal_roof_look(local_pos, color_in_a(roof_color), rust, seed, ridges_along_z);
	ALBEDO = look.color;
	ROUGHNESS = look.roughness;
	METALLIC = look.metallic;
	SPECULAR = look.specular;
	ALBEDO = color_out(ALBEDO);
}
