// The person that drives an open vehicle (plan 0037, R16; tools/world/wide_level.py).
// The feet go around with the pedals: a point is mean + cos(turn) * a + sin(turn) * b,
// with a and b in CUSTOM0 and CUSTOM1, and the turn of the crank in INSTANCE_CUSTOM.r.
shader_type spatial;
render_mode cull_disabled;

uniform float pedals = 0.0;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void vertex() {
	if (pedals > 0.5) {
		VERTEX += cos(INSTANCE_CUSTOM.r) * CUSTOM0.xyz + sin(INSTANCE_CUSTOM.r) * vec3(CUSTOM0.w, CUSTOM1.xy);
	}
}

void fragment() {
	ALBEDO = to_linear(COLOR.rgb);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
