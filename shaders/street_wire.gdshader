// The wires of the streets (scenes/world/street_poles.gd). Each vertex is on
// the center line of the wire, and CUSTOM0 is the half width of the wire
// toward the side of the vertex. Far from the camera, a wire of 3 cm is less
// than a pixel and breaks into dashes. Thus the shader makes the wire wider
// with the distance, to about one pixel.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 color : source_color = vec4(0.09, 0.09, 0.09, 1.0);
// The half width of the wire at a distance of 1 m (about half a pixel at
// 720 lines and the field of view of the game).
uniform float half_width_per_meter = 0.0011;

void vertex() {
	vec3 offset = CUSTOM0.xyz;
	float half_width = length(offset);
	if (half_width > 0.0) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float distance_m = length(world - CAMERA_POSITION_WORLD);
		float wanted = max(half_width, distance_m * half_width_per_meter);
		VERTEX += offset * (wanted / half_width);
	}
}

void fragment() {
	ALBEDO = color.rgb;
}
