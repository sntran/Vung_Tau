// The colors of the shaders in all renderers (plan 0037, step 1).
//
// The shaders of the game calculate in linear light. In the Mobile and the Forward+
// renderers, Godot gives the colors of source_color as linear values, and it takes
// ALBEDO and EMISSION as linear values. In the Compatibility renderer (the web),
// source_color changes nothing: the colors come as sRGB, and Godot takes ALBEDO and
// EMISSION as sRGB. Without these functions, the web shows each color of a constant,
// of a product, and of a mix too dark.
//
// color_in(): a color of a source_color uniform or picture, as linear light.
// color_out(): the linear color for ALBEDO and EMISSION.
// A color of a vertex or of a copy (COLOR, CUSTOM0) comes with no change in each
// renderer: vertex_color_in() changes a color of the scripts (sRGB) to linear light.

// The curve of sRGB, with an error of at most 0.002, and with no pow().
vec3 vertex_color_in(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY

vec3 color_in(vec3 c) {
	return vertex_color_in(c);
}

vec4 color_in_a(vec4 c) {
	return vec4(color_in(c.rgb), c.a);
}

vec3 color_out(vec3 c) {
	return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0));
}

#else

vec3 color_in(vec3 c) {
	return c;
}

vec4 color_in_a(vec4 c) {
	return c;
}

vec3 color_out(vec3 c) {
	return c;
}

#endif
