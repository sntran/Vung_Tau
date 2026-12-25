// The light of the street lamps at night (scenes/world/street_poles.gd): a soft
// pool on the road, and the bright lamp above it. Plan 0037, R3. UV is -1 to 1
// over the pool. The lamp has UV2.x = 1. The light adds to the picture, so it
// costs no real light.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/color_space.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0, 0.72, 0.42);
uniform float pool = 0.27;
uniform float lamp = 1.6;
// The pool fades out before the end of the range of its mesh (m).
uniform float far_m = 150.0;
// The pool also shows on a thing that is at most this high over the road: the curb and the sidewalk (m).
uniform float over_m = 0.24;

varying float fade;

void vertex() {
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	fade = 1.0 - smoothstep(0.6 * far_m, 0.95 * far_m, -seen.z);
	// Each point of the pool goes toward the eye until it is over_m over the road. Its place
	// in the picture does not change, but the sidewalk does not hide it.
	float eye = CAMERA_POSITION_WORLD.y - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	float nearer = clamp((eye - over_m) / max(eye, 0.01), 0.5, 1.0);
	POSITION = PROJECTION_MATRIX * vec4(seen * mix(nearer, 1.0, UV2.x), 1.0);
}

void fragment() {
	float r = length(UV);
	float soft = max(1.0 - r * r, 0.0);
	ALBEDO = color_in(color) * mix(pool * soft * soft * fade, lamp, UV2.x);
	ALBEDO = color_out(ALBEDO);
}
