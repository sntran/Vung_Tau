// The houses of a part of the street in one mesh (HouseMerge; report 0035,
// D-0035-13). A renderer links about six programs for each shader, and that is
// slow in the web build: thus one shader has all the looks.
//
// The values of a house are in the vertices: CUSTOM0 to CUSTOM3 have the
// instance uniforms of the shader of the look (plaster, tiles, metal_roof,
// tile_roof), in their order. UV (x, z) and UV2 (y, the turn) have the place of
// the house. The red of the color is the look (HouseMerge.LOOKS).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://scenes/world/parts/house_looks.gdshaderinc"

varying vec3 local_pos;
varying vec3 local_normal;
varying flat float look_of_house;
varying flat vec4 values_a;
varying flat vec4 values_b;
varying flat vec4 values_c;
varying flat vec4 values_d;

void vertex() {
	// The position and the normal in the space of the house: from its place,
	// and the turn of the house back.
	vec3 from_house = VERTEX - vec3(UV.x, UV2.x, UV.y);
	mat3 back = mat3(vec3(cos(UV2.y), 0.0, sin(UV2.y)), vec3(0.0, 1.0, 0.0), vec3(-sin(UV2.y), 0.0, cos(UV2.y)));
	local_pos = back * from_house;
	local_normal = back * NORMAL;
	look_of_house = COLOR.r * 4.0;
	values_a = CUSTOM0;
	values_b = CUSTOM1;
	values_c = CUSTOM2;
	values_d = CUSTOM3;
}

void fragment() {
	Look look;
	if (look_of_house < 0.5) {
		look = plaster_look(local_pos, local_normal, values_a, values_b, values_c,
				values_d.x, values_d.y, values_d.z, values_d.w);
	} else if (look_of_house < 1.5) {
		look = tiles_look(local_pos, local_normal, values_a, values_b, values_c.x, values_c.y, values_c.z);
	} else if (look_of_house < 2.5) {
		look = metal_roof_look(local_pos, values_a, values_b.x, values_b.y, values_b.z);
	} else {
		look = tile_roof_look(local_pos, values_a, values_b.x, values_b.y);
	}
	ALBEDO = look.color;
	ROUGHNESS = look.roughness;
	METALLIC = look.metallic;
	SPECULAR = look.specular;
}
