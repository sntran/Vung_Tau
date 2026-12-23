shader_type spatial;
// A trial for plan 0036: the parts of the fronts near me. The color of the vertex; alpha 1: times the paint of the lot (INSTANCE color).
varying vec3 tint;
vec3 lin(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }
void vertex() { tint = INSTANCE_CUSTOM.rgb; }
void fragment() {
	ALBEDO = lin(COLOR.a > 0.5 ? COLOR.rgb * tint : COLOR.rgb);
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
}
