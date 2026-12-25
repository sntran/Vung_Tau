// Plan 0036, step 1 (R2): the walls and the roofs of the boxes of the town
// (TownField). A wall at a street shows the same house as the near parts
// (TownFronts): the ground floor, the upper floors, the paint, and the sign of
// each lot come from the same picture (lots.png), and the parts come from the
// pictures of tools/town/bake_fronts.gd. A side wall has bare or painted
// plaster with stains, and some small windows.
//
// UV: x is the way along the wall from its left end (m), y the height (m, of the world).
// CUSTOM0 of a front: the first lot, the count of the lots, and the height of the
// ground at the left end and at the right end.
// CUSTOM0 of a side wall: the lot that gives the paint (-1: COLOR is the paint),
// 0, the low edge of the wall, and the share of bare plaster.
// CUSTOM0 of a roof: 0, -1, 0, 0. COLOR is its color.
// CUSTOM1: the length of the wall, the top, the count of the floors, and the
// height of the ground.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://scenes/world/parts/town_look.gdshaderinc"

uniform sampler2DArray fronts : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray fronts_more : filter_linear_mipmap_anisotropic, repeat_disable;
// The shade of the street at the foot of a wall (data/world/palette.json).
uniform float foot_shade = 0.6;

const int UPPER_LAYER = 14;
const int SIDE_LAYER = 26;
const vec3 BARE = vec3(0.4, 0.385, 0.35);
const float SIDE_M = 4.8;

varying flat vec4 first_count;
varying flat vec4 wall_size;
varying vec3 place;

void vertex() {
	first_count = CUSTOM0;
	wall_size = CUSTOM1;
	place = VERTEX;
}

void fragment() {
	vec3 color = to_linear(COLOR.rgb);
	float rough = 0.92;
	vec3 glow = vec3(0.0);
	float shade = 1.0;
	float far = length(VERTEX);
	int count = int(floor(first_count.y + 0.5));
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	if (count > 0) {
		float wide = wall_size.x / float(count);
		float k = clamp(floor(UV.x / wide), 0.0, float(count) - 1.0);
		int lot = int(first_count.x + 0.5) + int(k);
		vec4 a = lot_a(lot);
		vec4 b = lot_b(lot);
		float ground = mix(first_count.z, first_count.w, (k + 0.5) / float(count));
		float high = (wall_size.y - ground) / wall_size.z;
		float y = UV.y - ground;
		float number = clamp(floor(y / high), 0.0, wall_size.z - 1.0);
		vec2 in_cell = vec2(UV.x / wide - k, y / high - number);
		vec2 scale = vec2(1.0 / wide, -1.0 / high);
		vec4 paint = color_in_a(paints[int(a.r + 0.5)]);
		vec3 accent = color_in(accents[int(b.g + 0.5) % 16].rgb);
		float seed = float(lot % 251);
		int part = int(a.g + 0.5);
		// At night a shop with its shutter down (TownFronts.closed()).
		if (open_now < 0.5 && (part < 4 || part == 8) && lot % 7 != 0) {
			part = 4;
		}
		int layer = number < 0.5 ? part : UPPER_LAYER + int(a.b + 0.5);
		vec3 at = vec3(clamp(in_cell.x, 0.004, 0.996), clamp(1.0 - in_cell.y, 0.004, 0.996), float(layer));
		vec4 own = color_in_a(textureGrad(fronts, at, dx * scale, dy * scale));
		vec3 more = textureGrad(fronts_more, at, dx * scale, dy * scale).rgb;
		vec3 wall = paint.rgb;
		if (paint.a < 0.9 && far < 160.0) {
			wall = mix(wall, vec3(0.86, 0.84, 0.78), lines(y / 0.9, 0.5));
		}
		if (far < 260.0) {
			// The same places as in town_part.gdshader: no line shows where the near parts end.
			wall = old_paint(wall, vec2((in_cell.x - 0.5) * wide, y), y, (1.0 - in_cell.y) * high, mod(b.a, 8.0) / 7.0, seed);
		} else {
			wall *= 0.94;
		}
		color = own.rgb + own.a * wall + more.r * accent + more.b * trim_of(paint.rgb, b.a);
		int sign_number = sign_of(a);
		if (number < 0.5 && sign_number > 0) {
			vec2 s = (in_cell - SIGN_AT.xy) / (SIGN_AT.zw - SIGN_AT.xy);
			if (s.x > 0.0 && s.x < 1.0 && s.y > 0.0 && s.y < 1.0) {
				vec2 to_sign = scale / (SIGN_AT.zw - SIGN_AT.xy);
				int pair = int(floor(b.g / 16.0));
				float text = far < 220.0 ? letters(sign_number, vec2(s.x, 1.0 - s.y), dx * to_sign, dy * to_sign) : 0.25;
				color = mix(color_in(sign_backs[pair].rgb), color_in(sign_letters[pair].rgb), text);
				glow = color * night * open_now * 0.7;
			}
		}
		float lit = number < 0.5 ? open_now : step(hash2(vec2(seed, number + floor(in_cell.x * 3.0) * 7.0)), 0.5);
		glow += more.g * lit * night * vec3(0.7, 0.5, 0.26);
		// A window reflects the sky.
		rough = mix(0.9, 0.35, more.g);
		// A part casts its shade on the wall under it: the top of each floor is darker.
		shade = 1.0 - 0.16 * smoothstep(0.72, 1.0, in_cell.y);
		if (y < 0.0) {
			color = wall * 0.6;
		}
	} else if (count == 0) {
		int lot = int(first_count.x + 0.5);
		vec3 paint = first_count.x < -0.5 ? color : color_in(paints[int(lot_a(max(lot, 0)).r + 0.5)].rgb);
		float seed = float(max(lot, 0) % 251) + floor(wall_size.x * 7.0);
		paint = mix(paint, BARE, first_count.w);
		float over = UV.y - wall_size.w;
		color = far < 260.0 ? old_paint(paint, vec2(UV.x + seed, over), over, wall_size.y - UV.y, 0.55 + 0.45 * first_count.w, seed) : paint * 0.88;
		// Small windows and holes for the air in most of the cells: a long side wall
		// at a hẻm or at an empty lot is a part of the street too (step 4).
		float high = (wall_size.y - wall_size.w) / wall_size.z;
		float cells = max(floor(wall_size.x / SIDE_M + 0.5), 1.0);
		float wide = wall_size.x / cells;
		vec2 cell = vec2(floor(UV.x / wide), clamp(floor(over / high), 0.0, wall_size.z - 1.0));
		float h = hash2(cell + vec2(seed * 1.7, seed * 0.3));
		// One window at least in each floor (TownWalls.has_window()).
		if (cell.x == floor(hash1(seed + cell.y * 7.0 + 0.5) * cells * 0.999)) {
			h *= 0.4;
		}
		bool whole = wall_size.w + cell.y * high > first_count.z - 0.2;
		if (h < 0.75 && whole && wide > 1.7) {
			vec2 in_cell = vec2((UV.x / wide - cell.x - 0.5) * (wide / SIDE_M) + 0.5, over / high - cell.y);
			vec2 scale = vec2(1.0 / SIDE_M, -1.0 / high);
			vec3 at = vec3(clamp(in_cell.x, 0.004, 0.996), clamp(1.0 - in_cell.y, 0.004, 0.996), float(SIDE_LAYER + (h < 0.5 ? 0 : 1)));
			vec4 own = color_in_a(textureGrad(fronts, at, dx * scale, dy * scale));
			vec3 more = textureGrad(fronts_more, at, dx * scale, dy * scale).rgb;
			color = own.rgb + own.a * color + more.b * color * 0.8;
			glow = more.g * night * step(h, 0.2) * vec3(0.7, 0.5, 0.26);
		}
	} else if (far < 400.0) {
		// A roof: old water and dust.
		color *= 0.8 + 0.4 * smooth_noise(place.xz * 0.35);
	}
	if (count >= 0) {
		shade *= mix(foot_shade, 1.0, smoothstep(-0.3, 1.6, UV.y - wall_size.w ));
	}
	// A far house has no eaves, no balconies, and no shade of its neighbor: its mean
	// is darker than its paint (plan 0037, R3).
	shade *= mix(1.0, 0.82, smoothstep(250.0, 600.0, far));
	ALBEDO = color * shade;
	EMISSION = glow;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	ALBEDO = color_out(ALBEDO);
	EMISSION = color_out(EMISSION);
}
