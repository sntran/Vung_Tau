// The dark patch on the ground under a vehicle of the traffic (plan 0032, and plan 0037, step 4). The road is not flat: it
// is higher in its middle. So the patch comes nearer to the eye by ahead_m, and the road never hides a part of it.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/color_space.gdshaderinc"

// How dark it is, and the part of it (from its middle) with the full dark.
uniform float dark = 0.45;
uniform float full = 0.0;
// 1 for the patch of a wide vehicle: it has the form of its box, with soft edges.
uniform float square = 0.0;
uniform float ahead_m = 0.3;

// The height scale of the instance: 1 for a closed vehicle, less for an open one, where the light comes under it.
varying float part;

void vertex() {
	part = length(MODEL_MATRIX[1].xyz);
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(seen * (1.0 - min(ahead_m / max(length(seen), 0.01), 0.5)), 1.0);
}

void fragment() {
	vec2 from = abs(UV * 2.0 - 1.0);
	float edge = max(from.x, from.y);
	// The corners of a wide patch are round.
	float round_edge = length(max(from - vec2(full), vec2(0.0))) / max(1.0 - full, 0.001);
	float soft = mix(length(from), round_edge, square);
	ALBEDO = vec3(0.0);
	ALBEDO = color_out(ALBEDO);
	ALPHA = dark * part * (1.0 - smoothstep(0.0, 1.0, soft)) * step(edge, 1.0);
}
