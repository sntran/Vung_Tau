// Plan 0036, step 1 (R3): the near parts of the houses of the town (TownParts,
// TownFronts). One shader has all the looks of the parts (town_look), because a
// renderer links about six programs for each shader (report 0035, D-0035-13).
//
// INSTANCE_CUSTOM (the Compatibility renderer keeps it as half floats): x and y are the
// column and the row of the lot in lots.png, z the floor (from 0) and 64 times
// the group of the part (0: the front, 1: a roof, 2: a small thing in front of the
// house, 3: a vertical sign), and w the number of a vertical sign.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://scenes/world/parts/town_look.gdshaderinc"
#include "res://shaders/surface_detail.gdshaderinc"

const float FLAT_M = 8.0;
// The distance where the parts go flat into the wall, and where the small things go.
uniform float part_end = 45.0;
uniform float extra_end = 32.0;

varying vec4 tint;  // CUSTOM0 of the vertex: the tint, and the look (TownParts)
varying vec3 at;
varying vec3 facing;
varying vec3 ray;
varying flat vec4 lot_paint;
varying flat vec3 lot_trim;
varying flat vec4 lot_values;  // the age, the seed, the sign, the colors of the sign
varying flat vec3 lot_accent;
varying flat vec2 size;
varying flat float floor_number;
varying flat float on_front;

void vertex() {
	tint = CUSTOM0;
	int lot = int(INSTANCE_CUSTOM.x + 0.5) + int(INSTANCE_CUSTOM.y + 0.5) * 512;
	int group = int(INSTANCE_CUSTOM.z + 0.5) / 64;
	vec4 a = lot_a(lot);
	vec4 b = lot_b(lot);
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	at = VERTEX * vec3(size, 1.0);
	facing = NORMAL;
	int look = int(tint.a * 32.0 + 0.5);
	int number = sign_of(a);
	lot_paint = color_in_a(paints[int(a.r + 0.5)]);
	lot_trim = trim_of(lot_paint.rgb, b.a);
	lot_accent = color_in(accents[int(b.g + 0.5) % 16].rgb);
	lot_values = vec4(mod(b.a, 8.0) / 7.0, float(lot % 251), group == 3 ? INSTANCE_CUSTOM.w : float(number), floor(b.g / 16.0));
	floor_number = mod(INSTANCE_CUSTOM.z, 64.0);
	on_front = group == 0 ? 1.0 : 0.0;
	// A lot with no sign has no board.
	if (look == LOOK_SIGN && number == 0) {
		VERTEX = vec3(0.0);
	}
	vec3 middle = MODEL_MATRIX[3].xyz;
	float end = group == 2 ? extra_end : part_end;
	float near = 1.0 - smoothstep(end - FLAT_M, end, distance(middle.xz, CAMERA_POSITION_WORLD.xz));
	if (group == 0) {
		// A ground floor stays on the free ground in front of the house.
		if (floor_number < 0.5 && at.y < 2.35) {
			VERTEX.z = min(VERTEX.z, max(b.b * 0.05, 0.12));
		}
		VERTEX.z = 0.03 + VERTEX.z * near;
	} else {
		VERTEX.y *= max(near, 0.01);
		VERTEX.z += 0.03;
	}
	vec3 from_eye = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	ray = vec3(dot(from_eye, MODEL_MATRIX[0].xyz) / size.x, from_eye.y, dot(from_eye, MODEL_MATRIX[2].xyz));
}

void fragment() {
	int look = int(tint.a * 32.0 + 0.5);
	float seed = lot_values.y;
	if (look == LOOK_SIGN || look == LOOK_SIGN_V) {
		int number = int(lot_values.z + 0.5);
		int pair = int(lot_values.w + 0.5);
		vec2 uv = look == LOOK_SIGN ? UV : vec2(UV.y, 1.0 - UV.x);
		float text = tint.r > 0.5 ? letters(number, uv, dFdx(uv), dFdy(uv)) : 0.0;
		ALBEDO = mix(color_in(sign_backs[pair].rgb) * (tint.r > 0.5 ? 1.0 : 0.6), color_in(sign_letters[pair].rgb), text);
		EMISSION = ALBEDO * night * open_now * 0.7;
		ROUGHNESS = 0.6;
	} else {
		Surface s = part_look(look, tint.rgb, UV, at, facing, size, normalize(ray), seed + floor_number * 37.0 * (look == LOOK_WINDOW ? 1.0 : 0.0), FRAGCOORD.xy);
		if (s.cut) {
			discard;
		}
		vec3 paint = lot_paint.rgb;
		vec3 trim = lot_trim;
		if (s.paint + s.trim > 0.0) {
			vec2 w = abs(facing.x) > 0.5 ? vec2(at.z + 9.0, at.y) : at.xy;
			if (lot_paint.a < 0.9) {
				paint = mix(paint, vec3(0.86, 0.84, 0.78), lines(at.y / 0.9, 0.5));
			}
			float wall_height;
			vec3 old = old_paint_and_height(s.trim > s.paint ? trim : paint, w + vec2(0.0, floor_number * size.y), at.y + floor_number * 50.0, size.y - at.y, lot_values.x, seed, wall_height);
			s.height += wall_height * (1.0 - smoothstep(12.0, 28.0, -VERTEX.z));
			paint = old;
			trim = s.trim > s.paint ? old : trim;
		}
		ALBEDO = s.own + s.paint * paint + s.accent * lot_accent + s.trim * trim;
		float lit = look == LOOK_ROOM ? (s.light > 0.9 ? open_now : 1.0) : step(hash2(vec2(seed, floor_number + floor(UV.x * 3.0) * 7.0)), 0.5);
		EMISSION = (s.light * lit * night * (look == LOOK_ROOM ? 1.6 * ALBEDO + vec3(0.12, 0.09, 0.05) : vec3(0.75, 0.55, 0.28)))
				+ (look == LOOK_ROOM ? ALBEDO * mix(0.06, 0.25, night) : vec3(0.0));
		// The sun does not come into a room: in the photos an open shop is dark by day (plan 0037, R5).
		ALBEDO *= look == LOOK_ROOM ? ROOM_SHADE : 1.0;
		ROUGHNESS = s.roughness;
		METALLIC = s.metallic;
		SPECULAR = 0.35;
		if (look != LOOK_ROOM && look != LOOK_LEAVES) {
			NORMAL = relief(VERTEX, NORMAL, s.height);
		}
		// The corners of a front get less light: under the ledge of each floor, at the
		// ground, in a recess, and below a balcony or an awning.
		float corner = s.open;
		if (on_front > 0.5) {
			float near_wall = 1.0 - smoothstep(0.02, 0.3, at.z);
			corner *= 1.0 - 0.5 * near_wall * exp(-max(size.y - at.y, 0.0) / 0.28);
			corner *= floor_number < 0.5 ? 1.0 - 0.45 * exp(-max(at.y, 0.0) / 0.16) : 1.0;
			corner *= 1.0 - 0.4 * clamp(-at.z / 0.25, 0.0, 1.0);
			corner *= facing.y < -0.5 ? 0.6 : 1.0;
		}
		AO = clamp(corner, 0.0, 1.0);
		AO_LIGHT_AFFECT = 0.45;
		// The sun comes through the cloth of an awning.
		if (look == LOOK_ACCENT) {
			BACKLIGHT = ALBEDO * 0.55;
		}
	}
	ALBEDO = color_out(ALBEDO);
	EMISSION = color_out(EMISSION);
}
