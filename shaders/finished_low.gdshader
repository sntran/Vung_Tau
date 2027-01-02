// A finished vehicle that is not near me (plan 0040, R2): one small picture with the colors of the near form, and with the
// dark corners in it.
shader_type spatial;
// The inside of a tire and the back of a thin plate show too: the form has no second surface for them.
render_mode cull_disabled;

#include "res://shaders/color_space.gdshaderinc"
#include "res://shaders/finished.gdshaderinc"

uniform sampler2D color_picture : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
#include "res://shaders/finished_light.gdshaderinc"

varying flat vec2 shine;

void vertex() {
	shine = fract(abs(UV2) + 0.03) - 0.03;
	#include "res://shaders/finished_vertex.gdshaderinc"
}

void fragment() {
	vec4 own = color_in_a(texture(color_picture, UV));
	ALBEDO = own.rgb * mix(vec3(1.0), own_paint, own.a);
	ALBEDO = color_out(ALBEDO);
	METALLIC = clamp(shine.x / 0.9, 0.0, 1.0) * METAL_PART;
	ROUGHNESS = clamp(shine.y / 0.9, 0.05, 1.0);
	SPECULAR = 0.5;
}
