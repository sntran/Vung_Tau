shader_type spatial;
// Plan 0037, step 2 (R6, R7): the asphalt, the concrete of the hẻm, the lines, and
// the sidewalks. One shader for the four, so that the game makes few pipelines at
// the start. scripts/geo/road_builder.gd and scenes/world/data_lots.gd make the meshes.
render_mode cull_disabled;

const int LOOK_ASPHALT = 0;
const int LOOK_HEM = 1;
const int LOOK_LINE = 2;
const int LOOK_WALK = 3;

uniform int look = 0;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// The web draws each surface in the sun two times: with no anisotropic filter the middle frame is 8 % shorter.
uniform sampler2D grain_texture : source_color, filter_linear_mipmap, repeat_enable;
#else
uniform sampler2D grain_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform sampler2D noise_smooth : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_detail : filter_linear_mipmap, repeat_enable;
// The mean of the grain texture (linear).
uniform float grain_mean = 0.105;
// The asphalt in the photos of Trương Công Định (L 45 to 60 in the sun): a neutral grey that dust makes lighter.
uniform vec3 asphalt = vec3(0.096, 0.099, 0.101);
// The pale concrete of the curb and the gutter.
uniform vec3 curb = vec3(0.36, 0.35, 0.32);
// The ground of the houses (scenes/world/town_ground.gd): red is the look of the
// house, green the direction of its front.
uniform sampler2D yard_mask : filter_linear, repeat_enable, hint_default_black;
uniform float paved_side = 1024.0;
// The top of the curb (m), and the sidewalk of brick up to here (m from the curb).
uniform float curb_top = 0.18;
uniform float brick_wide = 3.2;

varying vec3 at;
varying vec3 facing;

#include "res://shaders/color_space.gdshaderinc"
#include "res://shaders/street_ground.gdshaderinc"
#include "res://shaders/surface_detail.gdshaderinc"

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
}

void fragment() {
	vec2 p = at.xz;
	float wide = texture(noise_smooth, p * 0.035).r;
	float fine = texture(noise_detail, p * 0.16).r;
	float rough = clamp(dot(color_in(texture(grain_texture, p * 0.6).rgb), vec3(0.333)) / grain_mean, 0.4, 1.5);
	float pixel = max(length(dFdx(p)), length(dFdy(p)));
	vec3 c;
	float height = 0.0;
	if (look == LOOK_WALK) {
		// UV is in meters: x from the curb (below 0 the gutter), y along the street.
		// The red of the vertex is 1 on a street with brick.
		float line = texture(noise_smooth, p * 0.11).r;
		if (abs(facing.y) < 0.5 || UV.x < curb_top) {
			c = curb * mix(1.0, rough, 0.35) * (0.72 + 0.5 * line);
			// The joints of the curb stones each meter, and the dirt of the gutter.
			float joint = 1.0 - smoothstep(0.008, 0.02, abs(fract(UV.y) - 0.5));
			c *= 1.0 - 0.45 * joint * step(0.0, UV.x) * shows(0.05, pixel);
			height = (-0.012 * joint + 0.004 * rough) * shows(0.05, pixel);
			// The gutter gets less light at the foot of the curb.
			AO = 1.0 - 0.5 * smoothstep(-0.16, 0.0, UV.x) * (1.0 - step(0.002, UV.x));
			float dirt = smoothstep(-0.12, 0.0, UV.x) * (1.0 - step(0.002, UV.x)) + (1.0 - smoothstep(-0.42, -0.26, UV.x));
			c = mix(c, vec3(0.17, 0.16, 0.14), clamp(dirt, 0.0, 1.0) * (0.25 + 0.6 * fine));
			if (abs(facing.y) > 0.5 && pixel < LEAF_PIXEL) {
				vec4 leaf = dry_leaves(UV, 0.03 + 0.22 * smoothstep(0.45, 0.75, line) * (1.0 - step(0.0, UV.x)));
				c = mix(c, leaf.rgb, leaf.a * shows(0.12, pixel));
			}
		} else if (COLOR.r > 0.5 && UV.x < brick_wide) {
			c = brick_ground(UV, line, fine, pixel);
			height = brick_height(UV, pixel);
		} else {
			float house = texture(yard_mask, p / paved_side).r;
			c = house_ground(UV, house > 0.0 && UV.x > 2.0 ? house : 0.28, rough, line, fine, pixel);
			height = house_height(UV, house > 0.0 && UV.x > 2.0 ? house : 0.28, rough, pixel);
		}
		ROUGHNESS = 0.92;
		SPECULAR = 0.2;
	} else if (look == LOOK_HEM) {
		// UV is in parts of a texture of 4 m (RoadBuilder.TEXTURE_M).
		float line = texture(noise_smooth, p * 0.11).r;
		// The dust of the tires takes the warm color out of it, and makes it darker than a yard.
		c = concrete_ground(UV * 4.0 + vec2(1.2, 0.0), 0.2, rough, line, fine, pixel) * (0.6 + 0.3 * line);
		c = mix(c, vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), 0.25);
		c = mix(c, c * 0.6, smoothstep(0.55, 0.76, fine * 0.6 + line * 0.4));
		height = concrete_height(UV * 4.0 + vec2(1.2, 0.0), rough, pixel);
		ROUGHNESS = 0.92;
		SPECULAR = 0.2;
	} else {
		c = asphalt * mix(1.0, rough, 0.22);
		c *= 0.86 + 0.28 * wide;
		c *= 0.94 + 0.12 * fine;
		// An old patch of new asphalt.
		vec2 g = mat2(vec2(0.985, 0.17), vec2(-0.17, 0.985)) * p / vec2(5.5, 3.1);
		vec2 f = abs(fract(g) - 0.5);
		float patched = step(street_hash(floor(g)), 0.05) * (1.0 - smoothstep(0.38, 0.4, f.x)) * (1.0 - smoothstep(0.34, 0.37, f.y));
		c = mix(c, asphalt * 0.68, patched * 0.8);
		// The dust.
		c = mix(c, vec3(0.17, 0.168, 0.163), 0.2 * smoothstep(0.5, 0.75, texture(noise_detail, p * 0.05).r));
		if (look == LOOK_LINE) {
			// Old paint: the tires took a part of it away.
			float worn = smoothstep(0.35, 0.8, fine * 0.6 + rough * 0.35);
			c = mix(c, COLOR.rgb * COLOR.rgb, 0.92 - 0.45 * worn);
		}
		// The tires polish two bands of each half of the road, and the oil makes the middle darker.
		float side = abs(UV.x * 4.0);
		float band = exp(-pow((side - 1.35) / 0.45, 2.0)) + exp(-pow((side - 3.1) / 0.45, 2.0));
		float oil = exp(-pow((side - 2.2) / 0.4, 2.0)) * smoothstep(0.25, 0.7, wide);
		float polish = clamp(band, 0.0, 1.0) * (0.55 + 0.45 * fine);
		if (look == LOOK_ASPHALT) {
			c *= 1.0 + 0.1 * polish - 0.22 * oil;
		}
		height = 0.0035 * rough * shows(0.045, pixel) * (1.0 - 0.6 * polish) + 0.02 * fine * shows(0.6, pixel) - 0.004 * patched * shows(0.05, pixel);
		ROUGHNESS = 0.9 - 0.32 * polish - 0.12 * oil;
		SPECULAR = 0.5;
	}
	NORMAL = relief(VERTEX, NORMAL, height);
	AO_LIGHT_AFFECT = 0.4;
	ALBEDO = c;
	ALBEDO = color_out(ALBEDO);
}
