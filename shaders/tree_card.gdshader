// The leaf cards of the middle form of the trees (plan 0020, D3, D4): a
// picture of a leaf group with alpha scissor. The picture holds the shade,
// the random value, and the kind of each leaf; the vertex color the shade of
// the card in the crown.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/tree_common.gdshaderinc"

uniform sampler2D cards : hint_default_transparent, filter_linear_mipmap, repeat_disable;
// 1: the middle form. 0: the near form of a type with near cards. -1: the
// shadow of a near tree (it never fades).
uniform int form = 1;

varying vec4 card_data;
varying vec3 tree_origin;
varying vec3 leaf_at;

void vertex() {
	tree_origin = MODEL_MATRIX[3].xyz;
	card_data = COLOR;
	float phase = tree_hash(tree_origin) * 6.28;
	vec3 normal_world = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 move = tree_wind(COLOR.g, phase, COLOR.r, normal_world, 1.0, TIME);
	VERTEX += tree_to_local(mat3(MODEL_MATRIX), move);
	leaf_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (form >= 0 && tree_hidden(form, tree_origin, FRAGCOORD.xy)) {
		discard;
	}
	// The sun comes through the gaps of a crown: round spots on the ground.
	if (IN_SHADOW_PASS) {
		vec3 q = leaf_at;
		vec2 g = q.xz + vec2(q.y * 0.35, q.y * -0.2);
		float open = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 c = floor(g / 0.62 - 0.5) + vec2(float(i % 2), float(i / 2));
			float h = tree_hash(vec3(c, 3.0));
			vec2 mid = (c + 0.5 + (vec2(h, tree_hash(vec3(c, 8.0))) - 0.5) * 0.7) * 0.62;
			open = max(open, step(distance(g, mid), 0.1 + 0.2 * fract(h * 7.7)) * step(0.4, fract(h * 3.3)));
		}
		if (open > 0.5) {
			discard;
		}
	}
	vec4 data = texture(cards, UV);
	// The cover gets less in the small mipmaps; this keeps it (alpha to the mip level).
	vec2 size = vec2(textureSize(cards, 0));
	vec2 dx = dFdx(UV * size);
	vec2 dy = dFdy(UV * size);
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	if (data.a * (1.0 + lod * 0.25) < 0.5) {
		discard;
	}
	bool bare;
	vec3 color = tree_leaf_albedo(data.g, data.b, data.r * card_data.a, tree_hash(tree_origin + 7.0), bare);
	if (bare) {
		discard;
	}
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.05;
	BACKLIGHT = color * vec3(1.3, 1.25, 0.6);
}
