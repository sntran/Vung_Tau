// The surfaces of the showcase of Bãi Trước (plan 0026, R12): a texture set of
// data/look/textures.json on the world axes (the parts are made by code). A
// face with UV2.x = 1 has UVs in meters along its line (the walk on the sea
// wall of Hạ Long): its tiles follow the line, with no jagged edge (report
// 0026, D-0026-04). The texture repeats each size_m meters. A tint multiplies the
// color. With tones, the dark and the light of the texture become two colors:
// so a set of brown and black tiles gives the grey and white tiles of the
// photo from a drone of 2021. With slabs, a walk of pale stone has rows of dark
// slabs along its line (plan 0037, R7: the photos of 2018 of Quang Trung and Hạ
// Long), and the texture gives only the grain. Far from the camera, the texture
// fades to its mean color (no moire).
shader_type spatial;

#include "res://shaders/color_space.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_texture : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform float size_m = 2.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform bool tones = false;
uniform vec3 tone_dark : source_color = vec3(0.45, 0.45, 0.45);
uniform vec3 tone_light : source_color = vec3(0.85, 0.85, 0.84);
// The luminance (linear) of the dark and of the light parts of the texture.
uniform vec2 tone_range = vec2(0.04, 0.12);
// The length and the width of a dark slab, and the distance of the slabs along and
// across the line (m): each second row is half a distance farther.
uniform vec4 slabs = vec4(0.0);
// The luminance (linear) of the mean of the texture.
uniform float texture_mean = 0.26;
uniform float fade_near = 40.0;
uniform float fade_far = 120.0;
uniform vec3 mean_color : source_color = vec3(0.5);

varying vec3 world_position;
varying vec3 world_normal;
varying float along;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	along = UV2.x;
}

vec4 triplanar(sampler2D tex, vec3 p, vec3 w) {
	return texture(tex, p.zy) * w.x + texture(tex, p.xz) * w.y + texture(tex, p.xy) * w.z;
}

void fragment() {
	vec3 w = pow(abs(world_normal), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = world_position / size_m;
	bool on_line = along > 0.5;
	vec3 color = on_line ? color_in(texture(albedo_texture, UV / size_m).rgb) : color_in(triplanar(albedo_texture, p, w).rgb);
	float l = dot(color, vec3(0.2126, 0.7152, 0.0722));
	if (slabs.x > 0.0) {
		vec2 m = vec2(UV.y, UV.x);
		float row = floor(m.y / slabs.w);
		m.x += mod(row, 2.0) * slabs.z * 0.5;
		vec2 cell = vec2(floor(m.x / slabs.z), row);
		vec2 in_cell = abs(mod(m, slabs.zw) - slabs.zw * 0.5);
		vec2 soft = max(fwidth(UV.yx), vec2(0.004));
		vec2 on = 1.0 - smoothstep(slabs.xy * 0.5 - soft * 0.5, slabs.xy * 0.5 + soft * 0.5, in_cell);
		float dark = on_line ? on.x * on.y : 0.0;
		float tone = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		color = mix(color_in(tone_light), color_in(tone_dark) * (0.85 + 0.3 * tone), dark) * mix(1.0, l / texture_mean, 0.45);
	} else if (tones) {
		color = mix(color_in(tone_dark), color_in(tone_light), smoothstep(tone_range.x, tone_range.y, l));
	}
	float far = smoothstep(fade_near, fade_far, distance(world_position, CAMERA_POSITION_WORLD));
	ALBEDO = mix(color, color_in(mean_color), far) * color_in(tint);
	float rough = on_line ? texture(roughness_texture, UV / size_m).r : triplanar(roughness_texture, p, w).r;
	ROUGHNESS = mix(rough, 0.85, far);
	ALBEDO = color_out(ALBEDO);
}
