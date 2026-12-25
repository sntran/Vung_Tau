// Plaster on brick (plan 0004, R8, R9). Houses in Vũng Tàu are red hollow
// clay brick (gạch ống) under plaster and paint. The values of each house are
// instance uniforms, so many houses share this material.
//
// The patterns use the vertex positions in the local space of the house
// (plaster_look() in house_looks.gdshaderinc).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://scenes/world/parts/house_looks.gdshaderinc"

// The paint. When stripe_color.a is more than 0, the wall has two-color stripes.
instance uniform vec4 paint_color : source_color = vec4(0.91, 0.89, 0.86, 1.0);
instance uniform vec4 stripe_color : source_color = vec4(0.0);
// x: the top of the wall, y: the floor height, z: the half width of the
// windows, w: the center of the windows (along the wall).
instance uniform vec4 wall_info = vec4(9.6, 3.2, 1.1, 0.0);
// 0 is a new house with clean paint. 1 is an old house: faded and stained.
instance uniform float paint_age = 0.3;
instance uniform float seed = 0.0;
// 0: painted plaster. 1: bare grey plaster. 2: bare brick.
instance uniform float bare = 0.0;
// The half width of the wall (the distance from the center to an edge).
instance uniform float half_width = 2.25;

varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	Look look = plaster_look(local_pos, local_normal, color_in_a(paint_color), color_in_a(stripe_color), wall_info,
			paint_age, seed, bare, half_width);
	ALBEDO = look.color;
	ROUGHNESS = look.roughness;
	METALLIC = look.metallic;
	SPECULAR = look.specular;
	ALBEDO = color_out(ALBEDO);
}
