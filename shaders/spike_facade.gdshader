shader_type spatial;
render_mode cull_back;
// A trial for plan 0036: the front of a lot from far. UV: x from the middle of the lot (m), y over the base (m). UV2: x the width of the lot, y the floor height + 10 * variant. UV.y < 0: plain.
varying flat vec2 lot;
vec3 lin(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }
float box1(float x, float a, float b, float w) { return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x)); }
void vertex() { lot = UV2; }
void fragment() {
	vec3 c = COLOR.rgb;
	float rough = 0.92;
	if (UV2.x > 0.0) {
		float fh = mod(lot.y, 10.0);
		int variant = int(floor(lot.y / 10.0 + 0.01));
		int g = variant % 4;
		int u = (variant / 4) % 4;
		float hw = lot.x * 0.5;
		float x = UV.x;
		float y = UV.y;
		float w = max(fwidth(UV.x), fwidth(UV.y)) * 0.7;
		float sharp = clamp(1.6 - w * 2.0, 0.0, 1.0);
		float f = floor(y / fh);
		float ly = y - f * fh;
		vec3 d = c;
		// The line of each floor and the joint between two houses.
		d = mix(d, c * 0.82, box1(ly, fh - 0.18, fh + 0.2, w));
		d = mix(d, c * 0.6, 1.0 - box1(x, -hw + 0.05, hw - 0.05, w));
		if (f < 0.5) {
			float o = box1(x, -hw + 0.35, hw - 0.35, w) * box1(ly, -1.0, 2.75, w);
			vec3 inner = g == 0 ? vec3(0.13, 0.12, 0.12) : (g == 1 ? vec3(0.55, 0.57, 0.58) : (g == 2 ? vec3(0.17, 0.27, 0.33) : vec3(0.33, 0.21, 0.13)));
			if (g == 1) inner *= 0.86 + 0.14 * step(0.5, fract(ly * 5.0));
			d = mix(d, inner, o);
			if (g == 0) d = mix(d, variant % 3 == 0 ? vec3(0.75, 0.18, 0.14) : (variant % 3 == 1 ? vec3(0.12, 0.36, 0.62) : vec3(0.93, 0.72, 0.2)), box1(ly, 2.8, 3.35, w) * box1(x, -hw + 0.15, hw - 0.15, w));
		} else {
			float ow = u == 2 ? hw - 0.5 : 0.85;
			float lo = u == 1 ? 0.95 : 0.1;
			float frame = box1(x, -ow - 0.1, ow + 0.1, w) * box1(ly, lo - 0.1, 2.45, w);
			float glass = box1(x, -ow, ow, w) * box1(ly, lo, 2.35, w);
			d = mix(d, vec3(0.9, 0.9, 0.87), frame);
			d = mix(d, vec3(0.2, 0.26, 0.3), glass);
			d = mix(d, vec3(0.85), glass * (1.0 - smoothstep(0.03 - w, 0.03 + w, abs(x))));
			if (u != 1) d = mix(d, c * 0.72, box1(x, -hw + 0.15, hw - 0.15, w) * box1(ly, -0.05, 0.14, w));
		}
		c = mix(c * 0.86, d, sharp);
	}
	ALBEDO = lin(c);
	ROUGHNESS = rough;
	SPECULAR = 0.2;
}
