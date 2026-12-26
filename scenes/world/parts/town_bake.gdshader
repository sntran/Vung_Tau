// Plan 0036, step 1 (R2): the picture of a part of a house from its front, for the
// far walls (tools/town/bake_fronts.gd). "channel": 0 the own color, 1 the paint,
// 2 the accent, 3 the trim, 4 the light at night.
shader_type spatial;
render_mode cull_back, unshaded, fog_disabled, shadows_disabled;

#include "res://scenes/world/parts/town_look.gdshaderinc"

uniform int channel = 0;
uniform vec2 size = vec2(4.8, 3.4);
uniform float seed = 40.0;

varying vec4 tint;  // CUSTOM0 of the vertex: the tint, and the look (TownParts)
varying vec3 at;
varying vec3 facing;

void vertex() {
	tint = CUSTOM0;
	at = VERTEX * vec3(size, 1.0);
	facing = NORMAL;
	if (int(tint.a * 32.0 + 0.5) == LOOK_SIGN) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	int look = int(tint.a * 32.0 + 0.5);
	Surface s = part_look(look, tint.rgb, UV, at, facing, size, vec3(0.0, -0.05, -0.99), seed, FRAGCOORD.xy);
	if (s.cut) {
		discard;
	}
	// The light of the day from above: the faces that look down are dark.
	float light = facing.y < -0.5 ? 0.55 : 1.0;
	light *= look == LOOK_ROOM && channel == 0 ? ROOM_SHADE : 1.0;
	ALBEDO = channel == 0 ? s.own * light : vec3((channel == 1 ? s.paint : channel == 2 ? s.accent : channel == 3 ? s.trim : s.light) * (channel == 4 ? 1.0 : light));
	ALBEDO = color_out(ALBEDO);
}
