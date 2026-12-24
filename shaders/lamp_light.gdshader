// The light of the street lamps at night (scenes/world/street_poles.gd): a soft
// pool on the road, and the bright lamp above it. Plan 0037, R3. UV is -1 to 1
// over the pool. The lamp has UV2.x = 1. The light adds to the picture, so it
// costs no real light.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.72, 0.42);
uniform float pool = 0.27;
uniform float lamp = 1.6;
// The pool fades out before the end of the range of its mesh (m).
uniform float far_m = 150.0;

varying float fade;

void vertex() {
	fade = 1.0 - smoothstep(0.6 * far_m, 0.95 * far_m, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z);
}

void fragment() {
	float r = length(UV);
	float soft = max(1.0 - r * r, 0.0);
	ALBEDO = color * mix(pool * soft * soft * fade, lamp, UV2.x);
}
