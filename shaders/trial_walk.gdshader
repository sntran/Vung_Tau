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
	float far = smoothstep(22.0, 70.0, length(VERTEX));
	if (facing.y > 0.5) {
		float slab = dot(texture(slabs, at.xz / 2.4).rgb, vec3(0.3, 0.55, 0.15)) / 0.19;
		ALBEDO = pavement(at.xz, slab, wide, fine, far);
	} else {
		float grain = dot(texture(plaster, vec2(at.x + at.z, at.y) * 0.5).rgb, vec3(0.33)) / 0.27;
		ALBEDO = vec3(0.33, 0.32, 0.29) * grain * (0.75 + 0.5 * wide);
	}
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
