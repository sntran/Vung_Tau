shader_type spatial;
uniform sampler2D slabs : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_smooth : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_detail : filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying vec3 facing;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; facing = NORMAL; }
#include "res://shaders/trial_pavement.gdshaderinc"
void fragment() {
	float wide = texture(noise_smooth, at.xz * 0.09).r;
	float fine = texture(noise_detail, at.xz * 0.21).r;
	bool curb = COLOR.r > 0.72 && COLOR.r < 0.9;
	if (facing.y > 0.5 && !curb) {
		ALBEDO = pavers(at.xz, wide, fine, length(VERTEX));
	} else {
		// The curb: pale concrete with black marks of the tires.
		float grain = dot(texture(plaster, vec2(at.x + at.z, at.y + at.x * 0.3) * 0.5).rgb, vec3(0.33)) / 0.27;
		ALBEDO = vec3(0.36, 0.35, 0.32) * mix(1.0, grain, 0.6) * (0.72 + 0.5 * wide);
	}
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
