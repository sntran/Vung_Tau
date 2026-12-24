// The trial: the pavement of the town (tiles of 40 cm with worn color, moss in the joints, dry leaves).
float pave_hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
// Dry leaves on the ground: the color and the cover.
vec4 leaves(vec2 p, float many) {
	vec4 r = vec4(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p / 0.2 + float(i) * vec2(0.41, 0.73);
		vec2 cell = floor(q);
		float h = pave_hash(cell + float(i) * 17.0);
		if (h < many) {
			float turn = pave_hash(cell + 3.7) * 6.28;
			vec2 f = fract(q) - 0.5 - (vec2(pave_hash(cell + 9.1), pave_hash(cell + 5.3)) - 0.5) * 0.5;
			f = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * f;
			float leaf = 1.0 - smoothstep(0.85, 1.0, length(f * vec2(4.6, 9.0)));
			vec3 c = mix(vec3(0.3, 0.17, 0.05), vec3(0.42, 0.33, 0.08), pave_hash(cell + 1.3));
			c = pave_hash(cell + 6.6) < 0.25 ? vec3(0.13, 0.17, 0.05) : c;
			r = mix(r, vec4(c, 1.0), leaf);
		}
	}
	return r;
}

// The sidewalk: small red pavers that the sun and the dust made pale
// (photos of Trương Công Định and Ba Cu).
vec3 pavers(vec2 xz, float wide, float fine, float far) {
	vec2 p = mat2(vec2(0.857, 0.515), vec2(-0.515, 0.857)) * xz;
	vec2 q = p / vec2(0.2, 0.1);
	q.x += 0.5 * mod(floor(q.y), 2.0);
	vec2 cell = floor(q);
	vec2 f = abs(fract(q) - 0.5);
	float near = 1.0 - smoothstep(6.0, 16.0, far);
	float joint = max(smoothstep(0.455, 0.485, f.x), smoothstep(0.41, 0.46, f.y));
	vec3 c = mix(vec3(0.305, 0.168, 0.135), vec3(0.265, 0.17, 0.142), pave_hash(cell + 3.0));
	c *= mix(1.0, 0.78 + 0.44 * pave_hash(cell), near);
	c = mix(c, vec3(0.17, 0.125, 0.095), joint * near * 0.7);
	c = mix(c, vec3(0.31, 0.262, 0.222), 0.32 + 0.36 * smoothstep(0.35, 0.75, wide));
	c *= 0.82 + 0.3 * wide;
	c = mix(c, c * 0.62, smoothstep(0.58, 0.78, fine * 0.65 + wide * 0.35));
	vec4 leaf = leaves(xz, 0.02 + 0.14 * smoothstep(0.5, 0.8, wide));
	return mix(c, leaf.rgb, leaf.a * (1.0 - smoothstep(18.0, 40.0, far)));
}

// The ground in front of the houses: old concrete that each house made itself.
vec3 forecourt(vec2 xz, float slab, float wide, float fine, float far) {
	vec2 p = mat2(vec2(0.857, 0.515), vec2(-0.515, 0.857)) * xz;
	vec2 tile = floor(p / 0.4);
	vec2 f = abs(fract(p / 0.4) - 0.5);
	float near = 1.0 - smoothstep(12.0, 30.0, far);
	float house = pave_hash(floor(p / vec2(9.6, 14.0)) + 5.0);
	float joint = smoothstep(0.47, 0.488, max(f.x, f.y)) * near;
	vec3 c = house < 0.45 ? vec3(0.235, 0.228, 0.21) : (house < 0.72 ? vec3(0.27, 0.215, 0.165) : vec3(0.2, 0.2, 0.195));
	c *= mix(1.0, slab, 0.3);
	if (house >= 0.45) {
		c *= mix(1.0, 0.9 + 0.2 * pave_hash(tile), near) * mix(1.0, 0.68, joint);
	}
	c *= 0.8 + 0.38 * wide;
	c = mix(c, c * 0.6, smoothstep(0.55, 0.76, fine * 0.6 + wide * 0.4));
	vec4 leaf = leaves(xz, 0.02 + 0.12 * smoothstep(0.5, 0.8, wide));
	return mix(c, leaf.rgb, leaf.a * (1.0 - smoothstep(18.0, 40.0, far)));
}
