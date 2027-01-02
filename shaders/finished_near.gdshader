// A finished vehicle near me (plan 0040, R2): three pictures of tools/finish/finish.py.
shader_type spatial;
render_mode cull_back;

#include "res://shaders/color_space.gdshaderinc"
#include "res://shaders/finished.gdshaderinc"

// The alpha says how much of a place has the paint of the vehicle.
uniform sampler2D color_picture : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
// Red: the shade of the corners. Green: rough. Blue: metal.
uniform sampler2D shine_picture : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_picture : hint_normal, filter_linear_mipmap, repeat_disable;
#include "res://shaders/finished_light.gdshaderinc"

void vertex() {
	#include "res://shaders/finished_vertex.gdshaderinc"
}

void fragment() {
	vec4 own = color_in_a(texture(color_picture, UV));
	vec3 shine = texture(shine_picture, UV).rgb;
	ALBEDO = own.rgb * mix(vec3(1.0), own_paint, own.a);
	ALBEDO = color_out(ALBEDO);
	ROUGHNESS = shine.g;
	METALLIC = shine.b * METAL_PART;
	SPECULAR = 0.5;
	AO = shine.r;
	AO_LIGHT_AFFECT = CORNER_LIGHT;
	NORMAL_MAP = texture(normal_picture, UV).rgb;
}
