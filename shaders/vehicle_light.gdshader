// The lights of the vehicles at night (plan 0037, step 4): the lamp in front, the red lamp at the back, and a soft light
// on the road in front. One mesh makes all of them for each vehicle (VehicleLight.mesh()). The instance gives the place, the front
// (+Z), the width between the two lamps (X), the height of the lamps (Y), and the length (Z). It adds to the picture.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/color_space.gdshaderinc"

uniform vec3 front_color : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 back_color : source_color = vec3(1.0, 0.08, 0.04);
uniform float pool = 0.2;
uniform float lamp = 1.5;
// The length of the light on the road (m), its half width near the vehicle, and at its end.
uniform float pool_m = 11.0;
uniform vec2 pool_half = vec2(0.7, 2.3);
// The light on the road also shows on the curb and on a sidewalk this high (m).
uniform float over_m = 0.24;

// 1 for a lamp, 0 for the light on the road.
varying flat float is_lamp;
varying flat float is_front;
varying float strong;

void vertex() {
	vec3 front = normalize(MODEL_MATRIX[2].xyz);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), front));
	is_lamp = UV2.x;
	is_front = step(0.0, UV2.y);
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (is_lamp > 0.5) {
		vec3 to_eye = CAMERA_POSITION_WORLD - at;
		float away = length(to_eye);
		// A lamp shines to its own side. It is not smaller than a small point in the picture.
		strong = smoothstep(0.02, 0.35, dot(to_eye / away, front) * UV2.y);
		vec3 seen = (VIEW_MATRIX * vec4(at + front * UV2.y * 0.06, 1.0)).xyz;
		seen.xy += UV * (0.1 + 0.0035 * away);
		POSITION = PROJECTION_MATRIX * vec4(seen * 0.995, 1.0);
	} else {
		at = MODEL_MATRIX[3].xyz + front * (length(MODEL_MATRIX[2].xyz) * 0.5 + 0.3 + UV.y * pool_m)
				+ right * UV.x * (mix(pool_half.x, pool_half.y, UV.y) + length(MODEL_MATRIX[0].xyz) * 0.5) + vec3(0.0, 0.05, 0.0);
		vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		strong = 1.0 - smoothstep(50.0, 100.0, -seen.z);
		float eye = CAMERA_POSITION_WORLD.y - at.y;
		POSITION = PROJECTION_MATRIX * vec4(seen * clamp((eye - over_m) / max(eye, 0.01), 0.5, 1.0), 1.0);
	}
}

void fragment() {
	if (is_lamp > 0.5) {
		float r = length(UV);
		ALBEDO = mix(color_in(back_color), color_in(front_color), is_front) * lamp * strong * (1.0 - smoothstep(0.35, 1.0, r));
	} else {
		float across = max(1.0 - UV.x * UV.x, 0.0);
		float along = smoothstep(0.0, 0.2, UV.y) * (1.0 - UV.y) * (1.0 - UV.y) * 1.6;
		ALBEDO = color_in(front_color) * pool * strong * across * across * along;
	}
	ALBEDO = color_out(ALBEDO);
}
