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

// slab: the light of the slab texture (mean 1), wide and fine: noise from 0 to 1.
vec3 pavement(vec2 xz, float slab, float wide, float fine, float far) {
	vec2 p = mat2(vec2(0.986, 0.165), vec2(-0.165, 0.986)) * xz;
	vec2 tile = floor(p / 0.4);
	vec2 f = abs(fract(p / 0.4) - 0.5);
	float joint = smoothstep(0.472, 0.49, max(f.x, f.y)) * (1.0 - far);
	float red = step(abs(mod(tile.x + tile.y, 4.0) - 1.0), 0.1);
	vec3 c = mix(vec3(0.225, 0.208, 0.18), vec3(0.21, 0.135, 0.103), red * 0.6 * (1.0 - far)) * mix(slab, 1.0, 0.35);
	c *= mix(0.9 + 0.2 * pave_hash(tile), 1.0, far);
	c *= mix(1.0, 0.62, joint);
	c = mix(c, vec3(0.07, 0.09, 0.04), joint * smoothstep(0.5, 0.7, fine) * 0.8);
	c *= 0.74 + 0.5 * wide;
	c = mix(c, c * 0.6, smoothstep(0.55, 0.75, fine * 0.6 + wide * 0.4));
	vec4 leaf = leaves(xz, 0.03 + 0.16 * smoothstep(0.5, 0.8, wide));
	return mix(c, leaf.rgb, leaf.a * (1.0 - far));
}
