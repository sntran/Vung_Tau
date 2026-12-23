// The looks of the surfaces of the houses (plan 0004, R7, R8, R9, R10c). The
// shader of one material (plaster, tiles, metal_roof, tile_roof) uses one of
// them, with the values of the house in instance uniforms. The shader of the
// merged houses (house_merged) uses all of them, with the values in the
// vertices (report 0035, D-0035-13).

uniform sampler2D noise_smooth : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_detail : filter_linear_mipmap, repeat_enable;

struct Look {
	vec3 color;
	float roughness;
	float metallic;
	float specular;
};

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Smooth noise from 0 to 1. The scale 1 gives features of about 1 m.
float smooth_noise(vec2 p) {
	return texture(noise_smooth, p * 0.25).r;
}

// Detailed noise from 0 to 1, from a texture (fast without a graphics card).
// The scale 1 gives features of about 0.1 m.
float detail_noise(vec2 p) {
	return texture(noise_detail, p * 0.08).r;
}

// --- Plaster on brick -----------------------------------------------------------

uniform vec3 bare_color : source_color = vec3(0.639, 0.655, 0.6);
uniform vec3 brick_color : source_color = vec3(0.659, 0.333, 0.227);
uniform vec3 mortar_color : source_color = vec3(0.725, 0.694, 0.635);
// The height of the sill above the floor line of each floor.
uniform float sill_height = 0.9;

// Red hollow clay bricks with thick, uneven mortar. "holes" from 0 to 1 shows
// the holes of the bricks (at broken ends and at edges).
vec3 brick(vec2 w, float holes, float seed) {
	float row = floor(w.y / 0.1);
	float offset = mod(row, 2.0) * 0.1;
	float column = floor((w.x + offset) / 0.2);
	vec2 cell = vec2(fract((w.x + offset) / 0.2), fract(w.y / 0.1));
	float joint = 0.07 + detail_noise(w * 0.8) * 0.06;
	float mortar = 1.0 - step(joint, cell.x) * step(cell.x, 1.0 - joint * 0.5)
			* step(joint * 1.6, cell.y) * step(cell.y, 1.0 - joint);
	vec3 one = brick_color * (0.82 + 0.3 * hash(vec2(row, column) + seed));
	// Four holes along each brick.
	vec2 hole_cell = vec2(fract(cell.x * 4.0), cell.y);
	float hole = step(0.25, hole_cell.x) * step(hole_cell.x, 0.75) * step(0.3, hole_cell.y) * step(hole_cell.y, 0.7);
	one = mix(one, one * 0.25, hole * holes);
	return mix(one, mortar_color * (0.9 + 0.2 * detail_noise(w * 0.3)), mortar);
}

// The place in the space of the house: x is along the front, y is up, z is the
// depth. A side wall uses z and y. The values: see plaster.gdshader.
Look plaster_look(vec3 at, vec3 facing, vec4 paint_color, vec4 stripe_color, vec4 wall_info,
		float paint_age, float seed, float bare, float half_width) {
	bool side = abs(facing.z) < 0.5;
	vec2 w = side ? vec2(at.z, at.y) : vec2(at.x, at.y);
	vec2 s = w + vec2(seed * 17.3, seed * 5.7);
	float edge_distance = side ? 10.0 : half_width - abs(at.x);

	vec3 paint = paint_color.rgb;
	if (stripe_color.a > 0.0) {
		paint = mix(paint, stripe_color.rgb, step(0.5, fract(w.y / 0.9)));
	}
	if (bare > 0.5) {
		paint = bare_color;
	}
	// Small changes in tone.
	paint *= 1.0 + (smooth_noise(s * 0.7) - 0.5) * 0.12;
	// Age: the paint fades and gets stains.
	float lum = dot(paint, vec3(0.299, 0.587, 0.114));
	paint = mix(paint, mix(vec3(lum), vec3(1.0), 0.2), paint_age * 0.35);
	float blot = smoothstep(0.6, 0.82, smooth_noise(s * 0.45 + 3.1)) * paint_age;
	paint *= 1.0 - blot * 0.22;

	// Rain streaks from the parapet and below each sill.
	float streak = smoothstep(0.45, 0.8, detail_noise(vec2(s.x * 0.9, s.y * 0.05)));
	float from_top = clamp(1.0 - (wall_info.x - w.y) / 2.2, 0.0, 1.0);
	float floor_height = max(wall_info.y, 0.5);
	float sill_y = ceil((w.y - sill_height) / floor_height) * floor_height + sill_height;
	float below = sill_y - w.y;
	float under_sill = 0.0;
	if (!side && sill_y < wall_info.x - 0.5 && sill_y > floor_height
			&& abs(w.x - wall_info.w) < wall_info.z + 0.1 && below > 0.0) {
		under_sill = clamp(1.0 - below / 1.6, 0.0, 1.0);
	}
	float rain = max(from_top, under_sill) * streak * (0.35 + paint_age);
	paint *= 1.0 - rain * 0.32;

	// Damp and dirt at the base.
	float base = 1.0 - smoothstep(0.15, 0.7 + smooth_noise(s * 1.7) * 0.5, w.y);
	paint = mix(paint, paint * vec3(0.55, 0.56, 0.5), base * (0.35 + 0.5 * paint_age));

	// Patches where the plaster fell off: few and large, mostly low on the
	// wall and at the edges (D-0004-06). A new house (low paint age) has no
	// patch above the ground floor.
	float low = 1.0 - smoothstep(0.3, 1.8, w.y);
	float edge = 1.0 - smoothstep(0.0, 0.6, edge_distance);
	float threshold = 0.95 - paint_age * 0.1 - low * 0.2 - edge * 0.14;
	if (bare > 0.5) {
		threshold -= 0.03;
	}
	float new_house = 1.0 - smoothstep(0.3, 0.45, paint_age);
	threshold += new_house * step(floor_height, w.y);
	float mask = smooth_noise(s * 0.45 + 11.0) * 0.8 + detail_noise(s * 0.3) * 0.2;
	float patch = smoothstep(threshold, threshold + 0.015, mask);
	float rim = smoothstep(threshold - 0.02, threshold, mask) * (1.0 - patch);
	float bricks_here = bare > 1.5 ? 1.0 : patch;
	// The holes show at the broken ends (the border of a patch) and at the edges.
	float holes = clamp(1.0 - smoothstep(threshold + 0.015, threshold + 0.05, mask) + edge, 0.0, 1.0);
	vec3 color = mix(paint, brick(w, holes, seed), bricks_here);
	color = mix(color, color * 1.08, rim);
	return Look(color, 0.92, 0.0, 0.3);
}

// --- Corrugated metal roof (tôn) --------------------------------------------------

uniform vec3 rust_color : source_color = vec3(0.45, 0.25, 0.17);

Look metal_roof_look(vec3 at, vec4 roof_color, float rust, float seed, float ridges_along_z) {
	// across: the position across the ridges. down: along the ridges.
	float across = ridges_along_z > 0.5 ? at.x : at.z;
	float down = ridges_along_z > 0.5 ? at.z : at.x;
	float wave = cos(across * 6.2831 / 0.076);
	vec3 color = roof_color.rgb * (0.86 + 0.14 * wave);
	// Each sheet is about 1 m wide, with a small change of tone. Some sheets
	// are newer or were painted again, so their color is stronger: the photo
	// colors of R10c are the means of many sheets (D-0004-09).
	float sheet = hash(vec2(floor(across / 1.0), seed));
	color *= 0.92 + 0.16 * sheet;
	float lum = dot(color, vec3(0.299, 0.587, 0.114));
	color = max(mix(vec3(lum), color, 1.4 + 0.9 * hash(vec2(floor(across / 1.0) + 7.0, seed))), vec3(0.0));
	float streak = detail_noise(vec2(across * 26.0 + seed * 9.0, down * 1.5));
	float rust_mask = smoothstep(0.75 - rust * 0.45, 0.95 - rust * 0.3, streak) * step(0.2, wave);
	color = mix(color, rust_color * (0.8 + 0.4 * detail_noise(at.xz * 4.0)), rust_mask * (0.4 + 0.6 * rust));
	// Painted sheets are almost matte. A shiny metal reflected the pale sky
	// and made the colors grey from above (D-0004-03).
	return Look(color, mix(0.65, 0.9, rust_mask), 0.1 * (1.0 - rust_mask), 0.3);
}

// --- Pitched roof of terracotta tiles ----------------------------------------------

uniform vec3 moss_color : source_color = vec3(0.3, 0.33, 0.2);

Look tile_roof_look(vec3 at, vec4 roof_color, float age, float seed) {
	// Rows of tiles 0.3 m apart up the slope, and curved tiles 0.2 m wide.
	vec2 p = vec2(at.x, at.y * 1.4 + at.z);
	float row = floor(p.y / 0.3);
	float in_row = fract(p.y / 0.3);
	float curve = 0.8 + 0.2 * cos(fract(p.x / 0.2) * 6.2831);
	vec3 color = roof_color.rgb * curve * (0.85 + 0.25 * hash(vec2(floor(p.x / 0.2), row) + seed));
	color *= 0.7 + 0.3 * smoothstep(0.0, 0.25, in_row);
	float moss = smoothstep(0.65 - age * 0.25, 0.9, detail_noise(p * 1.3 + seed * 7.0)) * age;
	color = mix(color, moss_color, moss * 0.7);
	return Look(color * (1.0 - age * 0.15), 0.85, 0.0, 0.5);
}

// --- Tiles on a front or a step ----------------------------------------------------

Look tiles_look(vec3 at, vec3 facing, vec4 tile_color, vec4 second_color, float pattern, float tile_size, float seed) {
	vec2 w = abs(facing.y) > 0.5 ? at.xz : (abs(facing.z) > 0.5 ? at.xy : at.zy);
	vec2 cell = w / tile_size;
	vec2 f = fract(cell);
	float grout = 1.0 - step(0.03, f.x) * step(0.03, f.y);
	vec3 color = tile_color.rgb * (0.94 + 0.12 * hash(floor(cell) + seed));
	if (pattern > 0.5 && pattern < 1.5) {
		color *= 0.85 + 0.3 * hash(floor(w * 120.0));
	} else if (pattern > 1.5) {
		vec2 c = f - 0.5;
		float flower = step(length(c), 0.32) * step(0.18, length(c)) + step(abs(c.x) + abs(c.y), 0.12);
		color = mix(color, second_color.rgb, clamp(flower, 0.0, 1.0));
	}
	return Look(mix(color, vec3(0.6, 0.58, 0.55), grout), pattern > 0.5 && pattern < 1.5 ? 0.25 : 0.4, 0.0, 0.6);
}
