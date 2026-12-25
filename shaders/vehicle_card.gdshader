// The far picture of a vehicle of the traffic with its driver (plan 0037, R16;
// tools/world/wide_level.py): a card that turns to the camera, as
// shaders/world_impostor.gdshader, with cells that are not square, and a row for
// each driver. INSTANCE_CUSTOM.rgb is the paint. INSTANCE_CUSTOM.a is the row
// ((row + 0.5) / rows), or says a taxi in white and green (one row).
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

uniform sampler2D card : source_color, hint_default_transparent, filter_linear_mipmap, repeat_disable;
uniform sampler2D card_normal : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float views = 8.0;
uniform float rows = 1.0;
uniform vec2 cell_size = vec2(2.0);
uniform float belt = 0.82;
uniform vec3 taxi_green : source_color = vec3(0.09, 0.45, 0.27);

varying vec2 cell;
varying mat3 model_basis;
varying vec3 own_paint;
varying float height;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	model_basis = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	float scale = length(MODEL_MATRIX[0].xyz);
	vec3 to_camera = CAMERA_POSITION_WORLD - origin;
	vec3 flat_dir = vec3(to_camera.x, 0.0, to_camera.z);
	vec3 forward = length(flat_dir) > 0.001 ? normalize(flat_dir) : vec3(0.0, 0.0, 1.0);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), forward));
	vec2 corner = vec2(UV.x - 0.5, 1.0 - UV.y) * cell_size;
	VERTEX = origin + (right * corner.x + vec3(0.0, 1.0, 0.0) * corner.y) * scale;
	NORMAL = forward;
	vec3 local = transpose(model_basis) * to_camera;
	float at = atan(local.x, local.z) / (6.2831853 / views);
	cell = vec2(mod(floor(at + 0.5) + views, views), rows > 1.5 ? floor(INSTANCE_CUSTOM.a * rows) : 0.0);
	own_paint = to_linear(INSTANCE_CUSTOM.rgb);
	height = rows < 1.5 && INSTANCE_CUSTOM.a < 0.7 ? corner.y : 100.0;
}

void fragment() {
	vec2 uv = (cell + UV) / vec2(views, rows);
	vec4 color = texture(card, uv);
	if (color.a < 0.5) {
		discard;
	}
	vec4 n = texture(card_normal, uv);
	ALBEDO = color.rgb * mix(vec3(1.0), height < belt ? taxi_green : own_paint, n.a);
	NORMAL = normalize((VIEW_MATRIX * vec4(model_basis * (n.xyz * 2.0 - 1.0), 0.0)).xyz);
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
}
