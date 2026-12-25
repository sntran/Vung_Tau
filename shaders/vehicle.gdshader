// The body, the wheels, and the pedals of a vehicle of the traffic (plan 0037, R16;
// tools/world/wide_level.py), and a motorbike near me (TrafficView._one_mesh()). COLOR has the color of
// each point, or the picture has it. The alpha is 1 where the vehicle has its own
// paint: INSTANCE_CUSTOM.rgb. A red of less than 0 says a taxi in white and green.
// The wheels and the crank are in the mesh of the body: UV2 has the middle that a point
// turns around (z, and the height with 10 for a wheel or 20 for the crank), and
// INSTANCE_CUSTOM.a has how far the wheels turned (WideModel.TURNS turns are 1).
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/color_space.gdshaderinc"

uniform sampler2D picture : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
// The roughness of the paint and of the dark glass, and of all the rest.
uniform float paint_rough = 0.38;
uniform float glass_rough = 0.12;
uniform float rough = 0.75;
uniform float paint_metal = 0.0;
uniform float metal = 0.0;
// Below this height the paint of a green taxi is green (m).
uniform float belt = 0.82;
uniform vec3 taxi_green : source_color = vec3(0.09, 0.45, 0.27);

varying vec3 own_paint;
varying float height;
varying flat float on_wheel;

const float TURNS = 5.0;
const float GEAR = 2.5;

void vertex() {
	bool green = INSTANCE_CUSTOM.r < 0.0;
	own_paint = green ? vec3(1.0) : vertex_color_in(INSTANCE_CUSTOM.rgb);
	height = green ? VERTEX.y : 100.0;
	on_wheel = step(5.0, UV2.y);
	if (UV2.y > 5.0) {
		bool crank = UV2.y > 15.0;
		vec2 middle = vec2(UV2.y - (crank ? 20.0 : 10.0), UV2.x);
		float turn = INSTANCE_CUSTOM.a * TURNS * TAU / (crank ? GEAR : 1.0);
		mat2 round_x = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		VERTEX.yz = middle + round_x * (VERTEX.yz - middle);
		NORMAL.yz = round_x * NORMAL.yz;
	}
}

void fragment() {
	// A wheel has no place in the picture.
	vec4 own = mix(color_in_a(texture(picture, UV)), vec4(1.0), on_wheel);
	vec3 color = own.rgb * vertex_color_in(COLOR.rgb);
	float mask = own.a * COLOR.a;
	vec3 paint = height < belt ? color_in(taxi_green) : own_paint;
	ALBEDO = color * mix(vec3(1.0), paint, mask);
	// The glass is the dark part of a picture.
	float dark = 1.0 - smoothstep(0.02, 0.06, dot(color, vec3(0.333)));
	ROUGHNESS = mix(mix(rough, glass_rough, dark), paint_rough, mask);
	METALLIC = mix(metal, paint_metal, mask);
	SPECULAR = 0.45;
	ALBEDO = color_out(ALBEDO);
}
