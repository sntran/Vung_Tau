// Plan 0036, step 1: the looks of the fronts of the town. The shader of the near
// parts (town_part) and the tool that paints the far fronts (town_bake) use the
// same looks, so a house keeps its look when I come nearer (D4). The far wall
// (town_wall) reads the pictures of the tool.
//
// data/geo/build/town/lots.png has two pixels for each lot (tools/geo/geodata/fronts.py).

#include "res://shaders/color_space.gdshaderinc"

uniform sampler2D lots : filter_nearest, repeat_disable;
// The paints of the lots (HousePalette.town_paints()); alpha 0.5: with white stripes.
uniform vec4 paints[32] : source_color;
uniform vec4 accents[16] : source_color;
uniform vec4 sign_backs[16] : source_color;
uniform vec4 sign_letters[16] : source_color;
// The texts of the signs, white on black: 2 columns of SIGN_ROWS rows.
uniform sampler2D signs : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_smooth : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_detail : filter_linear_mipmap, repeat_enable;
// 0 by day, 1 when the lamps of the town are on. "open_now" is 1 while the shops are open.
uniform float night = 0.0;
uniform float open_now = 1.0;

const float SIGN_ROWS = 32.0;
// The place of the sign on a ground floor: x and y of the lot and the floor from
// 0 to 1 (TownParts.SIGN).
const vec4 SIGN_AT = vec4(0.0417, 0.8059, 0.9583, 0.9588);

const int LOOK_PAINT = 0;
const int LOOK_TRIM = 1;
const int LOOK_ACCENT = 2;
const int LOOK_PLAIN = 3;
const int LOOK_WINDOW = 4;
const int LOOK_LOUVER = 5;
const int LOOK_BARS = 6;
const int LOOK_SHUTTER = 7;
const int LOOK_ROOM = 8;
// The part of the light of the street that comes into a room by day.
const float ROOM_SHADE = 0.32;
const int LOOK_SIGN = 9;
const int LOOK_SHEET = 10;
const int LOOK_TILES = 11;
const int LOOK_LATTICE = 12;
const int LOOK_BALUSTER = 13;
const int LOOK_BREEZE = 14;
const int LOOK_LEAVES = 15;
const int LOOK_DOOR = 16;
const int LOOK_ROOF_TILES = 17;
const int LOOK_GOODS = 18;
const int LOOK_SIGN_V = 19;
const int LOOK_SHEET_WALL = 20;
const int LOOK_BAGS = 21;

const int FLAG_WHITE = 16;

float hash1(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// The colors in the scripts are sRGB.
vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

float smooth_noise(vec2 p) {
	return texture(noise_smooth, p * 0.25).r;
}

float detail_noise(vec2 p) {
	return texture(noise_detail, p * 0.08).r;
}

vec4 lot_a(int lot) {
	return texelFetch(lots, ivec2((lot % 512) * 2, lot / 512), 0) * 255.0;
}

vec4 lot_b(int lot) {
	return texelFetch(lots, ivec2((lot % 512) * 2 + 1, lot / 512), 0) * 255.0;
}

// The number of the sign of a lot (0: none).
int sign_of(vec4 a) {
	return 255 - int(a.a + 0.5);
}

vec3 trim_of(vec3 paint, float flags) {
	return (int(flags + 0.5) / FLAG_WHITE) % 2 == 1 ? vec3(0.8, 0.79, 0.75) : paint * 0.62;
}

// The part of the letters (0 to 1) at a place of a sign ("at" from 0 to 1, y down).
float letters(int number, vec2 at, vec2 dx, vec2 dy) {
	float k = float(number - 1);
	vec2 cell = vec2(mod(k, 2.0), floor(k / 2.0));
	vec2 scale = vec2(0.5, 1.0 / SIGN_ROWS);
	return textureGrad(signs, (cell + clamp(at, 0.01, 0.99)) * scale, dx * scale, dy * scale).r;
}

// The grain of old plaster (assets/textures/look/plaster).
uniform sampler2D plaster : source_color, filter_linear_mipmap, repeat_enable;

// Old paint on old plaster (plan 0037, R8): stains from the top and from each ledge,
// small peeled spots, and moss at the foot. "over" is the height over the ground,
// "under" the distance to the top (m), "age" from 0 (new) to 1.
vec3 old_paint_and_height(vec3 paint, vec2 w, float over, float under, float age, float seed, out float height) {
	vec2 s = w + vec2(seed * 17.3, seed * 5.7);
	vec3 rough = color_in(texture(plaster, s * 0.36).rgb);
	float grain = dot(rough, vec3(0.299, 0.587, 0.114)) / 0.26;
	float wide = smooth_noise(s * 0.3 + 1.7);
	float tone = smooth_noise(s * 0.9);
	float fine = detail_noise(s * 2.2);
	// The sun takes the color away, more near the top.
	float lum = dot(paint, vec3(0.299, 0.587, 0.114));
	// The sun of some years takes a part of a strong color away: a pale paint keeps its color.
	float most = max(paint.r, max(paint.g, paint.b));
	float pure = 1.0 - min(paint.r, min(paint.g, paint.b)) / max(most, 0.001);
	vec3 strong = max(mix(vec3(lum), paint, mix(1.35, 0.8, smoothstep(0.45, 0.95, pure))), vec3(0.0));
	vec3 c = mix(strong, vec3(lum) * vec3(1.04, 1.0, 0.92), age * 0.12);
	c *= 0.93 + (tone - 0.5) * 0.3 + (wide - 0.5) * 0.2;
	c *= mix(1.0, grain, 0.32) * 0.74;
	// Paint that came off: the grey plaster under it, with a light edge.
	float peel = wide * 0.6 + fine * 0.4 + (1.0 - smoothstep(0.0, 1.6, over)) * 0.16 + age * 0.1;
	float off = smoothstep(0.79, 0.81, peel);
	float edge = smoothstep(0.77, 0.79, peel) * (1.0 - off);
	c = mix(c, c * 1.18 + 0.03, edge * 0.7);
	c = mix(c, vec3(0.34, 0.325, 0.295) * grain, off * 0.9);
	// Black mould that runs down from the top and from each ledge.
	float run = detail_noise(vec2(s.x * 2.6, s.y * 0.1));
	float run_fine = detail_noise(vec2(s.x * 7.0, s.y * 0.25 + 4.0));
	float from_top = exp(-max(under, 0.0) * (0.75 - age * 0.3));
	float mould = from_top * smoothstep(0.34, 0.72, run * 0.65 + run_fine * 0.35) * (0.16 + 0.5 * age);
	c = mix(c, vec3(0.12, 0.118, 0.1), clamp(mould, 0.0, 0.7));
	float long_run = smoothstep(0.62, 0.8, run) * smoothstep(0.4, 0.7, wide) * age;
	c *= 1.0 - 0.32 * long_run;
	// Damp and moss at the foot, and the splash of the street.
	float foot = 1.0 - smoothstep(0.05, 0.55 + tone * 0.9, over);
	c = mix(c, c * vec3(0.5, 0.5, 0.43), foot * (0.45 + 0.4 * age));
	float moss = foot * smoothstep(0.52, 0.7, fine) * (0.3 + 0.5 * age);
	c = mix(c, vec3(0.075, 0.105, 0.04), moss * 0.6);
	// The relief (m): the hand of the mason, the grain, the edge of the paint, and the moss.
	height = 0.012 * tone + 0.0022 * grain - 0.004 * off + 0.004 * moss;
	return c;
}

vec3 old_paint(vec3 paint, vec2 w, float over, float under, float age, float seed) {
	float height;
	return old_paint_and_height(paint, w, over, under, age, seed, height);
}

// What a surface shows: a color of its own, and the parts of it that take the
// paint, the accent, and the trim of the lot. "light" is the part that a lamp
// behind it lights at night.
struct Surface {
	vec3 own;
	float paint;
	float accent;
	float trim;
	float light;
	float roughness;
	float metallic;
	bool cut;
	float height;  // the relief (m)
	float open;  // the part of the light of the sky that comes to it
};

// A line of "wide" (from 0 to 1) in each period of p, soft when it is far.
float lines(float p, float wide) {
	float w = fwidth(p);
	float f = abs(fract(p) - 0.5);
	return mix(1.0 - smoothstep(wide * 0.5 - w, wide * 0.5 + w, f), wide, clamp(w * 2.0 - 0.6, 0.0, 1.0));
}

// A cut surface far away is a net of pixels with the same share.
bool cut_off(float share, vec2 pixel) {
	if (share > 0.97) return false;
	if (share < 0.03) return true;
	float d = fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
	return share <= max(d, 0.02);
}

vec3 goods_color(vec2 cell) {
	float h = hash2(cell);
	float v = 0.45 + 0.5 * hash2(cell + 31.7);
	vec3 c = h < 0.17 ? vec3(0.5, 0.1, 0.07) : h < 0.31 ? vec3(0.62, 0.44, 0.13) : h < 0.42 ? vec3(0.13, 0.25, 0.42)
			: h < 0.55 ? vec3(0.17, 0.31, 0.15) : h < 0.82 ? vec3(0.6, 0.58, 0.52) : vec3(0.27, 0.17, 0.11);
	return c * v;
}

// The room behind an open front: a box of "room" m, seen through the front
// ("at": the place on the front from the low left corner in m, "ray": into the room).
vec4 room_look(int kind, vec2 at, vec3 room, vec3 ray, float seed) {
	ray.z = min(ray.z, -0.05);
	ray.x = abs(ray.x) < 1e-3 ? 1e-3 : ray.x;
	ray.y = abs(ray.y) < 1e-3 ? 1e-3 : ray.y;
	float tz = -room.z / ray.z;
	float tx = (ray.x > 0.0 ? room.x - at.x : -at.x) / ray.x;
	float ty = (ray.y > 0.0 ? room.y - at.y : -at.y) / ray.y;
	float t = min(tz, min(tx, ty));
	vec3 p = vec3(at, 0.0) + ray * t;
	float deep = clamp(-p.z / room.z, 0.0, 1.0);
	vec3 wall = kind == 2 ? vec3(0.42, 0.3, 0.2) : kind == 6 ? vec3(0.4, 0.42, 0.42) : kind == 5 ? vec3(0.72, 0.62, 0.47)
			: kind == 7 ? vec3(0.72, 0.62, 0.36) : kind == 4 ? vec3(0.4, 0.42, 0.38) : vec3(0.72, 0.72, 0.68);
	vec3 color;
	if (t == ty) {
		// The floor of tiles, or the ceiling.
		vec2 tile = abs(fract(p.xz / 0.5) - 0.5);
		color = ray.y < 0.0 ? vec3(0.5, 0.46, 0.4) * (0.88 + 0.12 * step(max(tile.x, tile.y), 0.47)) : vec3(0.7, 0.69, 0.66);
	} else {
		vec2 w = t == tz ? p.xy : vec2(-p.z + 7.3, p.y);
		color = wall;
		if (kind <= 1 || (kind == 6 && w.y > 0.9)) {
			// Shelves with goods, or a board with tools: some of the same kind side by side.
			float level = floor(w.y / 0.36);
			float wide = 0.07 + 0.09 * hash1(seed + level);
			vec2 cell = vec2(w.x / wide, w.y / 0.36);
			vec2 f = fract(cell);
			vec2 group = vec2(floor(cell.x / 4.0 + hash1(level + seed) * 3.0), level);
			float full = step(0.1, f.x) * step(f.y, 0.4 + 0.45 * hash2(group + seed)) * step(0.1, f.y);
			vec3 shelf = vec3(0.24, 0.22, 0.19) * (f.y < 0.1 ? 1.7 : 0.6);
			color = mix(shelf, goods_color(group + seed) * (0.85 + 0.3 * hash2(floor(cell))) * (kind == 6 ? 0.45 : 1.0), full);
			// Far away the shelves have their mean color.
			color = mix(color, mix(shelf, goods_color(group + seed), 0.6), clamp(fwidth(w.x) / wide * 1.5 - 0.5, 0.0, 1.0));
			color = w.y > 2.16 ? wall : color;
		} else if (kind == 3) {
			// An eatery: white tiles to 1.4 m, and posters over them.
			color = w.y < 1.4 ? vec3(0.76, 0.78, 0.76) * (0.9 + 0.1 * step(0.06, fract(w.x / 0.25)) * step(0.06, fract(w.y / 0.25))) : vec3(0.75, 0.68, 0.5);
			vec2 cell = vec2(w.x / 0.9 + seed, w.y);
			if (w.y > 1.5 && w.y < 2.15 && fract(cell.x) > 0.2) color = goods_color(vec2(floor(cell.x), 3.0));
		} else if (kind == 2) {
			// A café: a wall of wood with pictures, and a counter.
			color *= 0.85 + 0.15 * step(0.08, fract(w.x / 0.22));
			if (w.y > 1.2 && w.y < 1.9 && fract(w.x / 1.1 + seed) > 0.45) color = goods_color(vec2(floor(w.x / 1.1 + seed), 5.0));
			if (t == tz && w.y < 1.05) color = vec3(0.24, 0.15, 0.1);
		} else if (kind == 4) {
			// The front room of a home: a cabinet, and a red altar over it.
			if (t == tz && w.y < 1.0 && w.x > room.x * 0.3 && w.x < room.x * 0.75) color = vec3(0.22, 0.12, 0.07);
			if (t == tz && w.y > 1.45 && w.y < 1.95 && w.x > room.x * 0.4 && w.x < room.x * 0.64) color = vec3(0.6, 0.12, 0.05);
		} else if (kind == 5) {
			if (t == tz && w.y < 1.1 && w.x > room.x * 0.25 && w.x < room.x * 0.8) color = vec3(0.32, 0.19, 0.11);
			if (t == tz && w.y > 1.5 && w.y < 1.75 && w.x > room.x * 0.4 && w.x < room.x * 0.65) color = vec3(0.85, 0.6, 0.2);
		} else if (kind == 7) {
			float door = fract(w.x / 2.0 + 0.2);
			if (w.y < 2.1 && door < 0.42) color = vec3(0.18, 0.32, 0.28);
			else if (w.y > 1.0 && w.y < 2.1 && door > 0.55) color = vec3(0.2, 0.24, 0.26);
		}
	}
	// Tables, a counter, or a motorbike in the middle of the room.
	float mid = -room.z * (0.3 + 0.2 * hash1(seed + 4.0));
	vec3 m = vec3(at, 0.0) + ray * (mid / ray.z);
	if (kind != 7 && mid > p.z && m.x > 0.1 && m.x < room.x - 0.1) {
		float cell = floor(m.x / 1.1 + seed);
		float f = fract(m.x / 1.1 + seed);
		if (kind == 2 || kind == 3) {
			if ((m.y < 0.72 && m.y > 0.66 && f > 0.1 && f < 0.75) || (m.y < 0.66 && abs(f - 0.42) < 0.03)
					|| (m.y < 0.42 && (abs(f - 0.05) < 0.1 || abs(f - 0.85) < 0.1))) {
				color = kind == 3 && m.y > 0.6 ? vec3(0.62, 0.64, 0.65) : kind == 3 ? vec3(0.6, 0.12, 0.09) : vec3(0.28, 0.17, 0.1);
				deep = 0.35;
			}
		} else if (kind <= 1) {
			if (m.y < 0.9 && m.x > room.x * 0.55 && m.x < room.x * 0.92) {
				color = m.y > 0.84 ? vec3(0.62, 0.6, 0.55) : goods_color(vec2(floor(m.x / 0.42), floor(m.y / 0.28)) + seed) * 0.8;
				deep = 0.35;
			}
		} else if (kind == 4 || kind == 6) {
			// A scooter from its side: two wheels and a body.
			vec2 b = vec2(m.x - room.x * (0.3 + 0.3 * hash1(seed)), m.y);
			float wheels = min(length(b - vec2(-0.6, 0.28)), length(b - vec2(0.6, 0.28)));
			if (wheels < 0.27) { color = vec3(0.05); deep = 0.35; }
			else if (b.y > 0.3 && b.y < 0.78 - 0.25 * abs(b.x) && abs(b.x) < 0.75) { color = goods_color(vec2(seed, cell)); deep = 0.35; }
		}
	}
	return vec4(color * mix(0.62, 0.2, sqrt(deep)), deep);
}

// The surface of a part. "at": the place in the lot (x from its middle, y over the
// floor, z from the wall, in m); "size": the width of the lot and the height of
// the floor; "ray": from the eye, in the space of the lot; "seed": 0 to 255 for the lot;
// "pixel": the place on the screen.
Surface part_look(int look, vec3 tint, vec2 uv, vec3 at, vec3 n, vec2 size, vec3 ray, float seed, vec2 pixel) {
	Surface s = Surface(vec3(0.0), 0.0, 0.0, 0.0, 0.0, 0.85, 0.0, false, 0.0, 1.0);
	float shade = tint.r;
	// Along the surface: x on a front, z on a side.
	float along = abs(n.x) > 0.5 ? at.z : at.x;
	if (look == LOOK_PAINT) {
		s.paint = shade;
		s.roughness = 0.92;
	} else if (look == LOOK_TRIM) {
		s.trim = shade;
	} else if (look == LOOK_ACCENT) {
		// Cloth or metal with a light stripe on some awnings.
		float stripe = hash1(seed + 2.0) < 0.4 && abs(n.y) + abs(n.z) > 0.5 ? lines(at.x / 0.5, 0.5) : 0.0;
		s.accent = shade * (1.0 - stripe);
		s.own = vec3(0.8, 0.78, 0.72) * shade * stripe;
	} else if (look == LOOK_PLAIN) {
		s.own = to_linear(tint);
		s.roughness = 0.6;
	} else if (look == LOOK_WINDOW) {
		float panes = floor(tint.g * 16.0 + 0.5);
		float pane = floor(uv.x * panes);
		float frame = max(lines(uv.x * panes + 0.5, 0.1), lines((uv.y - 0.28) + 0.5, 0.035));
		frame = max(frame, 1.0 - step(0.02, uv.x) * step(uv.x, 0.98) * step(0.02, uv.y) * step(uv.y, 0.98));
		// A curtain behind some panes, and the light of the sky on the glass.
		float curtain = step(hash2(vec2(pane, seed + floor(at.y))), 0.4) * (0.75 + 0.25 * sin(uv.x * panes * 40.0) * step(fwidth(uv.x * panes), 0.06));
		vec3 glass = mix(vec3(0.05, 0.07, 0.085), vec3(0.24, 0.31, 0.36), clamp(0.75 - uv.y * 0.8 - ray.y * 0.4, 0.0, 0.7));
		glass = mix(glass, vec3(0.5, 0.46, 0.4), curtain * 0.55);
		s.own = mix(glass, hash1(seed + 1.0) < 0.55 ? vec3(0.62, 0.64, 0.64) : vec3(0.26, 0.17, 0.11), frame) * shade;
		s.light = (1.0 - frame);
		s.roughness = mix(0.08, 0.5, frame);
		s.height = 0.025 * frame;
		s.open = 1.0 - 0.55 * exp(-uv.y / 0.09) - 0.25 * (exp(-uv.x / 0.05) + exp(-(1.0 - uv.x) / 0.05));
		s.metallic = 0.0;
	} else if (look == LOOK_LOUVER) {
		// Two leaves of wood with slats (cửa chớp).
		float frame = max(lines(uv.x * 2.0 + 0.5, 0.09), 1.0 - step(0.045, uv.x) * step(uv.x, 0.955) * step(0.05, uv.y) * step(uv.y, 0.95));
		frame = max(frame, lines(uv.y + 0.0, 0.05));
		float w = fwidth(at.y / 0.085);
		float slat = mix(0.62 + 0.38 * fract(at.y / 0.085), 0.81, clamp(w * 2.0 - 0.5, 0.0, 1.0));
		s.accent = shade * mix(slat * 0.85, 0.95, frame);
		s.height = mix(0.03 * fract(at.y / 0.085) * step(w, 0.4), 0.03, frame);
		s.open = (1.0 - 0.45 * exp(-uv.y / 0.08)) * mix(0.55 + 0.45 * fract(at.y / 0.085), 1.0, max(frame, step(0.4, w)));
		s.roughness = 0.6;
	} else if (look == LOOK_BARS) {
		float style = floor(hash1(seed + 5.0) * 3.0);
		float share = lines(along / 0.115, 0.2);
		float y = 1.0 - uv.y;
		if (style > 0.5) {
			// A row of rings or of crossed bars in the middle.
			vec2 c = vec2((fract(along / 0.23) - 0.5) * 0.23, (y - 0.5) * 0.95);
			float ring = style > 1.5 ? abs(length(c) - 0.085) : min(abs(c.x - c.y), abs(c.x + c.y));
			if (abs(c.y) < 0.11) share = max(share, 1.0 - smoothstep(0.012, 0.012 + fwidth(along), ring));
		}
		share = max(share, step(0.96, y) + step(y, 0.05));
		s.own = to_linear(tint);
		s.roughness = 0.5;
		s.cut = cut_off(share, pixel);
	} else if (look == LOOK_SHUTTER) {
		float w = fwidth(at.y / 0.1);
		float slat = mix(0.72 + 0.28 * smoothstep(0.0, 0.35, fract(at.y / 0.1)), 0.93, clamp(w * 2.0 - 0.5, 0.0, 1.0));
		float painted = step(hash1(seed + 3.0), 0.45);
		s.accent = slat * painted;
		s.own = vec3(0.5, 0.52, 0.53) * slat * (1.0 - painted);
		s.roughness = 0.42;
		s.metallic = 0.2;
		s.height = 0.02 * sin(fract(at.y / 0.1) * 3.1416) * step(w, 0.4);
		s.open = 1.0 - 0.5 * exp(-uv.y / 0.07);
	} else if (look == LOOK_ROOM) {
		int kind = int(tint.r * 16.0);
		vec3 room = vec3(size.x * 0.89, size.y * 0.77, 4.5);
		vec4 c = room_look(kind, vec2(uv.x * room.x, (1.0 - uv.y) * room.y), room, ray, seed);
		s.own = c.rgb;
		if (kind == 1 || kind == 5) {
			// Glass in front of the room.
			s.own = mix(s.own, vec3(0.34, 0.42, 0.47), 0.16 + 0.2 * clamp(1.0 + ray.z, 0.0, 1.0));
			s.roughness = 0.2;
		}
		s.light = kind == 4 ? 0.45 : 1.0;
	} else if (look == LOOK_SHEET || look == LOOK_SHEET_WALL) {
		float w = fwidth(at.x / 0.2);
		float wave = mix(0.84 + 0.16 * cos(at.x / 0.2 * 6.2831), 0.84, clamp(w * 2.0 - 0.5, 0.0, 1.0));
		float rust = smoothstep(0.62, 0.8, detail_noise(vec2(at.x * 2.0 + seed, at.z * 0.6 + at.y * 0.3)));
		if (look == LOOK_SHEET) {
			float painted = step(hash1(seed + 6.0), 0.55);
			s.accent = wave * shade * painted * (1.0 - rust * 0.6) * 0.85;
			s.own = (vec3(0.5, 0.5, 0.48) * (1.0 - painted) * (1.0 - rust) + vec3(0.3, 0.16, 0.09) * rust * 0.6) * wave * shade;
		} else {
			s.paint = wave * shade * (1.0 - rust * 0.3);
		}
		s.roughness = 0.5;
		s.height = 0.02 * cos(at.x / 0.2 * 6.2831) * step(w, 0.4);
	} else if (look == LOOK_TILES) {
		vec2 w = abs(n.y) > 0.5 ? at.xz : vec2(along, at.y);
		vec2 f = abs(fract(w / 0.4) - 0.5);
		float grout = step(max(f.x, f.y), 0.475);
		vec3 c = hash1(seed + 7.0) < 0.5 ? vec3(0.46, 0.42, 0.37) : vec3(0.4, 0.27, 0.21);
		s.own = c * (0.8 + 0.2 * grout) * shade;
		s.roughness = mix(0.8, 0.22, grout);
		s.height = 0.003 * grout;
	} else if (look == LOOK_LATTICE) {
		// A folding iron gate (cửa xếp): bars, and crossed bars between them.
		float share = lines(at.x / 0.13, 0.22);
		vec2 c = vec2(at.x / 0.26, at.y / 0.42);
		share = max(share, max(lines(c.x + c.y, 0.09), lines(c.x - c.y, 0.09)));
		share = max(share, step(0.96, uv.y) + step(uv.y, 0.04));
		float painted = step(hash1(seed + 8.0), 0.5);
		s.accent = 0.7 * painted;
		s.own = vec3(0.3, 0.31, 0.31) * (1.0 - painted);
		s.cut = cut_off(share, pixel);
	} else if (look == LOOK_BALUSTER) {
		// Vase balusters (con tiện).
		float y = 1.0 - uv.y;
		float body = 0.2 + 0.17 * smoothstep(0.1, 0.32, y) * (1.0 - smoothstep(0.36, 0.75, y)) + 0.08 * step(0.88, y) + 0.14 * step(y, 0.08);
		float f = abs(fract(along / 0.2) - 0.5);
		float w = fwidth(along / 0.2);
		s.trim = shade * (1.0 - 0.45 * smoothstep(0.0, 0.4, f));
		s.cut = cut_off(mix(step(f, body), body * 1.7, clamp(w * 3.0 - 0.6, 0.0, 1.0)), pixel);
	} else if (look == LOOK_BREEZE) {
		// Concrete blocks with holes (gạch bông gió).
		vec2 f = fract(at.xy / 0.2) - 0.5;
		float hole = step(length(f), 0.4) * step(0.1, abs(abs(f.x) - abs(f.y)) + 0.02);
		hole = mix(hole, 0.42, clamp(fwidth(at.x / 0.2) * 2.0 - 0.5, 0.0, 1.0));
		s.trim = 0.92 * (1.0 - hole);
		s.own = vec3(0.05) * hole;
	} else if (look == LOOK_LEAVES) {
		// Small leaves in two layers; fewer at the edge of the plant.
		vec2 c = vec2(uv.x - 0.5, 0.58 - uv.y) * vec2(2.0, 1.85);
		float edge = length(c + vec2(0.0, 0.05)) + 0.35 * (detail_noise(vec2(at.x + at.z, at.y) * 1.3 + seed) - 0.5);
		float leaf = 0.0;
		float tone = 0.0;
		for (int i = 0; i < 2; i++) {
			vec2 q = vec2(at.x + at.z * 1.3, at.y) / 0.11 + float(i) * vec2(0.5, 0.37) + seed;
			vec2 cell = floor(q);
			float h = hash2(cell + float(i) * 19.0);
			float turn = (h - 0.5) * 2.4 + 0.8 * float(i);
			vec2 f = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * (fract(q) - 0.5);
			float one = 1.0 - smoothstep(0.75, 0.95, length(f * vec2(1.15, 2.1)) * 2.0);
			one *= step(edge + 0.25 * (fract(h * 7.3) - 0.5), 0.95);
			tone = one > leaf ? fract(h * 13.7) : tone;
			leaf = max(leaf, one);
		}
		// Far away the plant is one shape.
		float whole = clamp(fwidth(at.y) / 0.11 * 2.0 - 0.5, 0.0, 1.0);
		s.cut = mix(leaf, step(edge, 0.85), whole) < 0.5;
		tone = mix(tone, 0.4, whole);
		vec3 green = mix(vec3(0.045, 0.1, 0.03), vec3(0.16, 0.28, 0.07), tone);
		// Bougainvillea on some houses.
		float flower = step(hash1(seed + 9.0), 0.3) * step(0.55, detail_noise(vec2(at.x - at.z, at.y) * 1.1 + 5.0)) * step(0.3, tone);
		s.own = mix(green, vec3(0.5, 0.06, 0.25) * (0.7 + 0.5 * tone), flower) * (0.55 + 0.45 * tint.r) * (1.15 - 0.4 * uv.y);
		s.roughness = 0.9;
	} else if (look == LOOK_DOOR) {
		float leaf = lines(uv.x * 2.0 + 0.5, 0.05);
		vec2 f = abs(vec2(fract(uv.x * 2.0), fract(uv.y * 2.0 + 0.05)) - 0.5);
		float panel = step(max(f.x * 1.15, f.y), 0.36);
		float edge = 1.0 - step(0.05, uv.x) * step(uv.x, 0.95) * step(0.03, uv.y);
		float k = (0.75 + 0.25 * panel) * (1.0 - 0.6 * leaf) * mix(1.0, 0.8, edge);
		float painted = step(hash1(seed + 10.0), 0.5);
		s.accent = 0.8 * k * painted;
		s.own = vec3(0.3, 0.17, 0.09) * k * (1.0 - painted);
		s.roughness = 0.45;
		s.height = 0.014 * panel - 0.012 * leaf;
		s.open = 1.0 - 0.5 * exp(-uv.y / 0.06) - 0.25 * (exp(-uv.x / 0.05) + exp(-(1.0 - uv.x) / 0.05));
	} else if (look == LOOK_ROOF_TILES) {
		float row = fract(uv.y * 5.0);
		float wave = 0.78 + 0.22 * cos(at.x / 0.22 * 6.2831) * step(fwidth(at.x / 0.22), 0.5);
		s.own = vec3(0.5, 0.21, 0.11) * wave * (0.65 + 0.35 * smoothstep(0.0, 0.3, 1.0 - row))
				* (0.8 + 0.35 * hash2(vec2(floor(at.x / 0.22), floor(uv.y * 5.0) + seed)));
		s.height = (0.04 * cos(at.x / 0.22 * 6.2831) - 0.04 * row) * step(fwidth(at.x / 0.22), 0.4);
	} else if (look == LOOK_BAGS) {
		// Bags of snacks on strings: each string has bags of one kind.
		vec2 w = vec2(along, at.y);
		vec2 cell = w / vec2(0.135, 0.2);
		float row = floor(cell.x + tint.r * 7.0);
		cell.y += hash1(row + seed) * 0.8;
		vec2 id = vec2(row, floor(cell.y));
		vec2 f = vec2(fract(cell.x + tint.r * 7.0), fract(cell.y)) - 0.5;
		float bag = step(abs(f.x), 0.42 - 0.05 * cos(f.y * 6.28)) * step(abs(f.y), 0.45);
		float thread = step(abs(f.x), 0.03);
		vec3 c = goods_color(vec2(row, 3.0) + seed) * 1.35;
		// The picture on the bag, and its shine.
		vec3 mark = goods_color(vec2(row, 9.0) + seed) * 1.5;
		c = mix(c, mark, step(length(f * vec2(1.0, 1.3) - vec2(0.0, 0.05)), 0.22));
		c *= 0.8 + 0.5 * smoothstep(-0.4, 0.1, f.x) * (1.0 - smoothstep(0.1, 0.4, f.x));
		s.own = mix(vec3(0.3), c, bag);
		s.cut = max(bag, thread) < 0.5 || at.y < 1.05 + 0.4 * hash1(row * 1.7 + seed);
		s.roughness = 0.35;
	} else if (look == LOOK_GOODS) {
		vec2 w = abs(n.y) > 0.5 ? at.xz : vec2(along, at.y);
		vec2 cell = w / vec2(0.13, 0.27);
		vec2 f = fract(cell);
		float gap = step(0.08, f.x) * step(0.12, f.y);
		vec2 group = vec2(floor(cell.x / 3.0), floor(cell.y));
		s.own = mix(vec3(0.1, 0.08, 0.06), goods_color(group + seed + tint.r * 50.0) * (0.85 + 0.3 * hash2(floor(cell))), gap);
		s.height = 0.03 * gap * (0.6 + 0.4 * hash2(floor(cell))) * step(fwidth(cell.x), 0.4);
		s.roughness = 0.5;
	}
	return s;
}
