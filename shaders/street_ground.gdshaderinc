// Plan 0037, step 2 (R6, R7): the looks of the ground of a street: red brick, the
// ground that each house made in front of its door, and dry leaves. The shader of the
// roads and the sidewalks (street.gdshader) and the shader of the ground
// (terrain.gdshader) use the same looks. All places are in meters.

float street_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// A dry leaf shows only where a pixel is smaller than this (m): shows() of 12 cm is 0 there.
const float LEAF_PIXEL = 0.084;

// Dry leaves on the ground: the color and the cover. "many" is the part of the
// cells of 20 cm that have a leaf.
vec4 dry_leaves(vec2 p, float many) {
	vec4 result = vec4(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p / 0.2 + float(i) * vec2(0.41, 0.73);
		vec2 cell = floor(q);
		if (street_hash(cell + float(i) * 17.0) < many) {
			float turn = street_hash(cell + 3.7) * 6.28;
			vec2 f = fract(q) - 0.5 - (vec2(street_hash(cell + 9.1), street_hash(cell + 5.3)) - 0.5) * 0.5;
			f = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * f;
			float leaf = 1.0 - smoothstep(0.85, 1.0, length(f * vec2(4.6, 9.0)));
			vec3 c = mix(vec3(0.3, 0.17, 0.05), vec3(0.42, 0.33, 0.08), street_hash(cell + 1.3));
			c = street_hash(cell + 6.6) < 0.25 ? vec3(0.13, 0.17, 0.05) : c;
			result = mix(result, vec4(c, 1.0), leaf);
		}
	}
	return result;
}

// 1 where a pattern of this size (m) is larger than a pixel, 0 where it is not.
// "pixel" is the side of a pixel on the ground (m).
float shows(float size, float pixel) {
	return 1.0 - smoothstep(0.25, 0.7, pixel / size);
}

// Small red bricks that the sun and the dust made pale (photos of Trương Công Định and
// Ba Cu). "wide" and "fine" are noises from 0 to 1.
vec3 brick_ground(vec2 p, float wide, float fine, float pixel) {
	vec2 q = p / vec2(0.2, 0.1);
	q.x += 0.5 * mod(floor(q.y), 2.0);
	vec2 cell = floor(q);
	vec2 f = abs(fract(q) - 0.5);
	float near = shows(0.1, pixel);
	float joint = max(smoothstep(0.455, 0.485, f.x), smoothstep(0.41, 0.46, f.y));
	vec3 c = mix(vec3(0.33, 0.176, 0.14), vec3(0.29, 0.183, 0.153), mix(0.5, street_hash(cell + 3.0), near));
	c *= mix(1.0, 0.78 + 0.44 * street_hash(cell), near);
	c = mix(c, vec3(0.18, 0.133, 0.1), mix(0.24, joint, near) * 0.7);
	// The dust.
	c = mix(c, vec3(0.37, 0.312, 0.262), 0.34 + 0.36 * smoothstep(0.35, 0.75, wide));
	c *= 0.86 + 0.3 * wide;
	c = mix(c, c * 0.66, smoothstep(0.58, 0.78, fine * 0.65 + wide * 0.35));
	if (pixel > LEAF_PIXEL) {
		return c;
	}
	vec4 leaf = dry_leaves(p, 0.02 + 0.14 * smoothstep(0.5, 0.8, wide));
	return mix(c, leaf.rgb, leaf.a * shows(0.12, pixel));
}

// The square tiles of Thùy Vân (photos of 2014-06-22): cream, and in each second column
// each second tile is black. x is from the curb, y along the street (m).
vec3 tile_ground(vec2 p, float wide, float fine, float pixel) {
	vec2 q = p / 0.4;
	vec2 cell = floor(q);
	vec2 f = abs(fract(q) - 0.5);
	float near = shows(0.4, pixel);
	float black = step(mod(cell.x, 2.0), 0.5) * step(mod(cell.y, 2.0), 0.5);
	vec3 c = mix(vec3(0.5, 0.45, 0.35), vec3(0.044, 0.046, 0.05), mix(0.25, black, near));
	c *= mix(1.0, 0.9 + 0.2 * street_hash(cell), near);
	float joint = smoothstep(0.482, 0.492, max(f.x, f.y));
	c = mix(c, vec3(0.2, 0.18, 0.15), 0.7 * joint * shows(0.06, pixel));
	// The sand and the dust of the beach.
	c = mix(c, vec3(0.38, 0.33, 0.25), 0.1 + 0.3 * smoothstep(0.4, 0.8, wide));
	c *= 0.84 + 0.3 * wide;
	c = mix(c, c * 0.72, smoothstep(0.6, 0.8, fine * 0.65 + wide * 0.35));
	if (pixel > LEAF_PIXEL) {
		return c;
	}
	vec4 leaf = dry_leaves(p, 0.02 + 0.1 * smoothstep(0.5, 0.8, wide));
	return mix(c, leaf.rgb, leaf.a * shows(0.12, pixel));
}

// Old concrete, poured in slabs, with stains.
vec3 concrete_ground(vec2 p, float tone, float grain, float wide, float fine, float pixel) {
	vec3 c = mix(vec3(0.175, 0.173, 0.166), vec3(0.262, 0.258, 0.246), tone) * mix(1.0, grain, 0.3);
	vec2 slab = p / vec2(2.4, 3.1);
	vec2 f = (0.5 - abs(fract(slab) - 0.5)) * vec2(2.4, 3.1);
	float joint = 1.0 - smoothstep(0.008, 0.028, min(f.x, f.y));
	c *= mix(1.0, mix(0.93, 1.06, street_hash(floor(slab))), 0.8) * (1.0 - 0.45 * joint * shows(0.05, pixel));
	return c;
}

// The ground in front of a house: each house made its own. "house" is from 0 to 1:
// below 0.55 old concrete, light or dark, and over it tiles of 30 or 40 cm, red
// brown, grey, or cream.
vec3 house_ground(vec2 p, float house, float grain, float wide, float fine, float pixel) {
	vec3 c = concrete_ground(p, clamp(house / 0.55, 0.0, 1.0), grain, wide, fine, pixel);
	float tiled = smoothstep(0.54, 0.56, house);
	if (tiled > 0.0) {
		float kind = (house - 0.55) / 0.45;
		vec2 q = p / (kind < 0.5 ? 0.3 : 0.4);
		vec2 f = abs(fract(q) - 0.5);
		vec3 tile = mix(vec3(0.27, 0.163, 0.125), vec3(0.235, 0.23, 0.22), smoothstep(0.38, 0.42, kind));
		tile = mix(tile, vec3(0.27, 0.252, 0.22), smoothstep(0.7, 0.74, kind));
		float near = shows(0.3, pixel);
		tile *= mix(1.0, 0.88 + 0.24 * street_hash(floor(q)), near);
		tile *= 1.0 - 0.4 * smoothstep(0.47, 0.488, max(f.x, f.y)) * shows(0.05, pixel);
		c = mix(c, tile * mix(1.0, grain, 0.12), tiled);
	}
	c *= 0.82 + 0.36 * wide;
	c = mix(c, c * 0.62, smoothstep(0.55, 0.76, fine * 0.6 + wide * 0.4));
	if (pixel > LEAF_PIXEL) {
		return c;
	}
	vec4 leaf = dry_leaves(p, 0.015 + 0.1 * smoothstep(0.5, 0.8, wide));
	return mix(c, leaf.rgb, leaf.a * shows(0.12, pixel));
}
