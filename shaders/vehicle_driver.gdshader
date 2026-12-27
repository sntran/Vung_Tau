// The person that drives an open vehicle (plan 0037, R16; tools/world/wide_level.py).
// The feet go around with the pedals: a point is mean + cos(turn) * a + sin(turn) * b,
// with a and b in CUSTOM0 and CUSTOM1, and the turn of the crank in INSTANCE_CUSTOM.r.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/color_space.gdshaderinc"

uniform float pedals = 0.0;

void vertex() {
	if (pedals > 0.5) {
		VERTEX += cos(INSTANCE_CUSTOM.r) * CUSTOM0.xyz + sin(INSTANCE_CUSTOM.r) * vec3(CUSTOM0.w, CUSTOM1.xy);
	}
}

void fragment() {
	ALBEDO = vertex_color_in(COLOR.rgb);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	ALBEDO = color_out(ALBEDO);
}
