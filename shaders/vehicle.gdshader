// The body, the wheels, and the pedals of a vehicle of the traffic that is not a
// motorbike (plan 0037, R16; tools/world/wide_level.py). COLOR has the color of
// each point, or the picture has it. The alpha is 1 where the vehicle has its own
// paint: INSTANCE_CUSTOM.rgb. INSTANCE_CUSTOM.a says a taxi in white and green.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D picture : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
// The roughness of the paint and of the dark glass, and of all the rest.
uniform float paint_rough = 0.38;
uniform float glass_rough = 0.12;
uniform float rough = 0.75;
// Below this height the paint of a green taxi is green (m).
uniform float belt = 0.82;
uniform vec3 taxi_green : source_color = vec3(0.09, 0.45, 0.27);

varying vec3 own_paint;
varying float height;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void vertex() {
	own_paint = to_linear(INSTANCE_CUSTOM.rgb);
	height = INSTANCE_CUSTOM.a < 0.7 ? VERTEX.y : 100.0;
}

void fragment() {
	vec4 own = texture(picture, UV);
	vec3 color = own.rgb * to_linear(COLOR.rgb);
	float mask = own.a * COLOR.a;
	vec3 paint = height < belt ? taxi_green : own_paint;
	ALBEDO = color * mix(vec3(1.0), paint, mask);
	// The glass is the dark part of a picture.
	float dark = 1.0 - smoothstep(0.02, 0.06, dot(color, vec3(0.333)));
	ROUGHNESS = mix(mix(rough, glass_rough, dark), paint_rough, mask);
	SPECULAR = 0.45;
}
