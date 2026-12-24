// The trial: the asphalt of a street as in the photos of Trương Công Định: a
// smooth, neutral grey that dust makes lighter, with old patches and few cracks.
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_smooth : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_detail : filter_linear_mipmap, repeat_enable;
uniform vec3 tone = vec3(0.176, 0.182, 0.186);
varying vec3 at;
float hash2(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float fine = dot(texture(grain, at.xz * 0.6).rgb, vec3(0.33)) / 0.105;
	float wide = texture(noise_smooth, at.xz * 0.035).r;
	float mid = texture(noise_smooth, at.xz * 0.16 + 0.37).r;
	float dust = texture(noise_detail, at.xz * 0.05).r;
	vec3 c = tone * mix(1.0, clamp(fine, 0.4, 1.5), 0.22);
	c *= 0.86 + 0.28 * wide;
	c *= 0.94 + 0.12 * mid;
	// An old patch of new asphalt.
	vec2 g = mat2(vec2(0.985, 0.17), vec2(-0.17, 0.985)) * at.xz / vec2(5.5, 3.1);
	vec2 cell = floor(g);
	vec2 f = abs(fract(g) - 0.5);
	float patch_ = step(hash2(cell), 0.05) * (1.0 - smoothstep(0.38, 0.4, f.x)) * (1.0 - smoothstep(0.34, 0.37, f.y));
	c = mix(c, tone * 0.68, patch_ * 0.8);
	c = mix(c, vec3(0.25, 0.245, 0.235), 0.2 * smoothstep(0.5, 0.75, dust));
	ALBEDO = c;
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
}
