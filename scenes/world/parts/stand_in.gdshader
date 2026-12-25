// The surfaces of the stand-ins of the known places (plan 0036, step 5, StandIns):
// one material for a whole place. The vertex color is the color of the part, and its
// alpha is the look of the house kit (house_looks.gdshaderinc): 1.0 plain, 0.8
// plaster, 0.6 metal roof, 0.4 tile roof, 0.2 glass. A wall and a roof can have each
// direction: the patterns follow the normal.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://scenes/world/parts/house_looks.gdshaderinc"

varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	vec3 base = COLOR.rgb;
	float far = distance(CAMERA_POSITION_WORLD, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	// The direction across the slope or along the wall.
	vec2 slope = local_normal.xz;
	vec2 across = length(slope) > 0.01 ? normalize(vec2(-slope.y, slope.x)) : vec2(1.0, 0.0);
	vec3 at = vec3(dot(local_pos.xz, across), local_pos.y, 0.0);
	Look look = Look(base, 0.85, 0.0, 0.4);
	if (COLOR.a > 0.9) {
		look.color *= 0.95 + 0.1 * smooth_noise(at.xy * 0.8 + local_pos.zx);
	} else if (COLOR.a > 0.7) {
		// The low part of a wall of the house look has patches with bare bricks: a known place is in repair.
		vec3 wall = abs(local_normal.y) > 0.5 ? vec3(local_pos.x, 9.0, 0.0) : vec3(at.x, max(at.y, 0.0) + 2.0, 0.0);
		look = plaster_look(wall, vec3(0.0, 0.0, 1.0), vec4(base, 1.0), vec4(0.0), vec4(99.0, 90.0, 0.0, 0.0), 0.22, 2.0, 0.0, 99.0);
		look.color *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.7, at.y)) * step(abs(local_normal.y), 0.5);
	} else if (COLOR.a > 0.5) {
		look = metal_roof_look(vec3(at.x, 0.0, dot(local_pos.xz, vec2(across.y, -across.x))), vec4(base, 1.0), 0.18, 3.0, 1.0);
		look.color = mix(look.color, base * 0.9, smoothstep(12.0, 45.0, far));
	} else if (COLOR.a > 0.3) {
		look = tile_roof_look(at, vec4(base, 1.0), 0.35, 1.0);
		look.color = mix(look.color, base * 0.72, smoothstep(25.0, 90.0, far));
	} else {
		look = Look(base, 0.15, 0.3, 0.6);
	}
	ALBEDO = look.color;
	ROUGHNESS = look.roughness;
	METALLIC = look.metallic;
	SPECULAR = look.specular;
	ALBEDO = color_out(ALBEDO);
}
