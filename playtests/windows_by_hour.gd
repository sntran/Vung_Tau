extends RefCounted
# windows_by_hour. PT-97 (plan 0033, D4 and R4): the lit panes of the houses
# of World glow only when the lamps are on. The row of houses of World on
# Quang Trung (data/world/places/bai_truoc.json) at 12:00 (run 1) and at
# 20:00 (run 2). For each house, the eye stands EYE_M in front of the middle of
# its front and looks at its front at LOOK_UP_M. Three frames:
#   - the frame of the game;
#   - a mask of the house: each surface of the house draws MASK_COLOR;
#   - a mask of the light: each surface of World with a light of its own draws
#     white where its glow is over LIT_MASK and its base color is glass, gray
#     where its glow is over LIT_MASK and its base color is not glass (a lit
#     sign), and black where it has no glow. Each other surface draws black.
# The two masks draw with no tone map, no color change, no bloom, and no fog
# (a setup of the frame, not of the game), and then the game gets them back.
# World makes a lit pane with the color of glass in its base color (39, 49, 61)
# and its light only in the glow image. A base color is glass when its
# luminance is GLASS_MAX or less. A lit sign has a light color in its base
# color: by day it shows that color, and this test does not check it.
# A lit pane is a group of joined white pixels of the mask of the light, of at
# least PANE_PX pixels. Its ring is the pixels of the house with no glow,
# RING_PX or less from the box of the pane. By day no lit pane is brighter (the
# mean of its pixels in the frame of the game) than its ring; at night each lit
# pane is brighter than its ring.
# sizes: 1280x720
# No traffic: the masks come some frames after the picture, and the lamps of a
# vehicle that goes past in that time looked like panes of the house (CI run
# 51133435050, with the houses of the data and the traffic as the default).
# phase: --world=vung_tau --start-time=12:00 --quality=low --traffic=off
# phase: --world=vung_tau --start-time=20:00 --quality=low --traffic=off

const HOUSES: Array[String] = ["quang_trung_4_10", "quang_trung_12_18", "quang_trung_20_26"]
const PLACES := "res://data/world/places/bai_truoc.json"
const EYE_M := 14.0
const LOOK_UP_M := 5.0
const MASK_COLOR := Color(1.0, 0.0, 1.0)
## The most difference of a pixel of the house mask from MASK_COLOR (each channel).
const MASK_TOLERANCE := 0.1
const LIT_MASK := 0.25
## The most luminance of the base color of glass (World: 39, 49, 61 is 0.18).
const GLASS_MAX := 0.3
## The mask of the light: a lit pane draws 1.0, a lit sign SIGN (linear light).
const SIGN := 0.1
const PANE_MASK := 0.75
const LIGHT_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D glow : filter_nearest, repeat_enable;
uniform sampler2D base : filter_nearest, repeat_enable;
uniform vec4 glow_color;
uniform vec4 base_color;
uniform vec3 uv_scale;
uniform vec3 uv_offset;
uniform float lit_min;
uniform float glass_max;
uniform float sign_value;
void fragment() {
	vec2 uv = UV * uv_scale.xy + uv_offset.xy;
	vec3 lum = vec3(0.2126, 0.7152, 0.0722);
	float g = dot(texture(glow, uv).rgb * glow_color.rgb, lum);
	float b = dot(texture(base, uv).rgb * base_color.rgb, lum);
	ALBEDO = vec3(g > lit_min ? (b <= glass_max ? 1.0 : sign_value) : 0.0);
}
"""
const PANE_PX := 12
const RING_PX := 6


func run(d: PlaytestDriver) -> void:
	var w := d.world()
	if not d.expect(w != null and w.showcase != null, "the Vũng Tàu world has the showcase"):
		return
	var night := d.phase == 2
	d.step("run %d: %s; the lamps are %s" % [d.phase, "20:00" if night else "12:00",
			"on" if WorldMaterials.shared().lamps else "off"])
	d.expect(WorldMaterials.shared().lamps == night, "the materials of World follow the lamps (%s)" % ("on" if night else "off"))
	var places := _places()
	var checked := 0
	for id in HOUSES:
		if not places.has(id):
			d.expect(false, "the place of %s is in %s" % [id, PLACES])
			continue
		var place: Dictionary = places[id]
		var facing := Vector2(float(place.facing[0]), float(place.facing[1])).normalized()
		var front := Vector3(float(place.front[0]), 0.0, float(place.front[1]))
		var eye := front + Vector3(facing.x, 0.0, facing.y) * EYE_M
		w.prepare_at(eye)
		if not await d.wait_showcase():
			return
		var model := _model(w, id)
		if not d.expect(model != null, "the model %s is in the showcase" % id):
			continue
		eye.y = w.ground_height(eye.x, eye.z) + Player.EYE_HEIGHT
		var target := front + Vector3(0.0, w.ground_height(front.x, front.z) + LOOK_UP_M, 0.0)
		await d.fly_to(eye, target)
		await d.wait_frames(20)
		await d.screenshot("%s_%s" % [id, "2000" if night else "1200"])
		var frame := d.last_image
		var house := await _mask(d, model, false)
		var lit := await _mask(d, model, true)
		var panes := _panes(lit, house)
		var signs := _count_signs(lit, house)
		var worse := 0
		var lines: Array[String] = []
		for pane: Dictionary in panes:
			var bright := _mean(frame, pane.pixels)
			var ring := _mean(frame, _ring(pane, lit, house))
			if night != (bright > ring):
				worse += 1
			if lines.size() < 6:
				lines.append("%.2f/%.2f" % [bright, ring])
		d.step("%s: %d lit panes in view (the pane/the ring, the first ones: %s); %d pixels of lit signs" % [id, panes.size(), ", ".join(lines), signs])
		if panes.is_empty():
			continue
		checked += 1
		if night:
			d.expect(worse == 0, "%s at 20:00: each lit pane is brighter than the wall next to it (%d of %d are not)" % [id, worse, panes.size()])
		else:
			d.expect(worse == 0, "%s at 12:00: no lit pane is brighter than the wall next to it (%d of %d are)" % [id, worse, panes.size()])
	d.fly_end()
	d.expect(checked > 0, "at least one house has lit panes in view (%d)" % checked)


func _places() -> Dictionary:
	var out := {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLACES))
	if parsed is Dictionary:
		for place: Dictionary in parsed.get("places", []):
			out[str(place.id)] = place
	return out


func _model(w: VungTau, id: String) -> WorldModel:
	for node in w.showcase.find_children("*", "WorldModel", true, false):
		if (node as WorldModel).id == id:
			return node
	return null


## A frame where each surface of the model draws MASK_COLOR (lit_only false),
## or the mask of the light (lit_only true: LIGHT_SHADER, and black for a
## surface with no light).
func _mask(d: PlaytestDriver, model: WorldModel, lit_only: bool) -> Image:
	var env: Environment = d.main().environment
	var saved := [env.tonemap_mode, env.tonemap_exposure, env.adjustment_enabled, env.glow_enabled, env.fog_enabled]
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = false
	env.glow_enabled = false
	env.fog_enabled = false
	var undo: Array = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		for i in mesh_node.mesh.get_surface_count():
			undo.append([mesh_node, i, mesh_node.get_surface_override_material(i)])
			var source := mesh_node.get_active_material(i) as StandardMaterial3D
			if lit_only and source != null and source.has_meta(&"world_glow"):
				mesh_node.set_surface_override_material(i, _light_material(source))
				continue
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.disable_fog = true
			m.albedo_color = Color.BLACK if lit_only else MASK_COLOR
			mesh_node.set_surface_override_material(i, m)
	await d.wait_frames(3)
	await RenderingServer.frame_post_draw
	var image := d.viewport().get_texture().get_image()
	for entry: Array in undo:
		(entry[0] as MeshInstance3D).set_surface_override_material(entry[1], entry[2])
	env.tonemap_mode = saved[0]
	env.tonemap_exposure = saved[1]
	env.adjustment_enabled = saved[2]
	env.glow_enabled = saved[3]
	env.fog_enabled = saved[4]
	await d.wait_frames(2)
	return image


func _light_material(source: StandardMaterial3D) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = LIGHT_SHADER
	var m := ShaderMaterial.new()
	m.shader = shader
	var one := Image.create_empty(1, 1, false, Image.FORMAT_RGB8)
	one.fill(Color.WHITE)
	var white := ImageTexture.create_from_image(one)
	m.set_shader_parameter(&"glow", source.emission_texture if source.emission_texture != null else white)
	m.set_shader_parameter(&"base", source.albedo_texture if source.albedo_texture != null else white)
	m.set_shader_parameter(&"glow_color", source.emission)
	m.set_shader_parameter(&"base_color", source.albedo_color)
	m.set_shader_parameter(&"uv_scale", source.uv1_scale)
	m.set_shader_parameter(&"uv_offset", source.uv1_offset)
	m.set_shader_parameter(&"lit_min", LIT_MASK)
	m.set_shader_parameter(&"glass_max", GLASS_MAX)
	m.set_shader_parameter(&"sign_value", SIGN)
	return m


func _is_house(house: Image, x: int, y: int) -> bool:
	var c := house.get_pixel(x, y)
	return absf(c.r - MASK_COLOR.r) < MASK_TOLERANCE and absf(c.g - MASK_COLOR.g) < MASK_TOLERANCE \
			and absf(c.b - MASK_COLOR.b) < MASK_TOLERANCE


## A pixel of the house with a glow (a lit pane or a lit sign).
func _is_lit(lit: Image, house: Image, x: int, y: int) -> bool:
	return _is_house(house, x, y) and lit.get_pixel(x, y).get_luminance() > LIT_MASK


func _is_pane(lit: Image, house: Image, x: int, y: int) -> bool:
	return _is_house(house, x, y) and lit.get_pixel(x, y).get_luminance() > PANE_MASK


func _count_signs(lit: Image, house: Image) -> int:
	var count := 0
	for y in lit.get_height():
		for x in lit.get_width():
			if _is_lit(lit, house, x, y) and not _is_pane(lit, house, x, y):
				count += 1
	return count


## The lit panes: [{pixels: Array[Vector2i], box: Rect2i}].
func _panes(lit: Image, house: Image) -> Array[Dictionary]:
	var size := lit.get_size()
	var seen := {}
	var out: Array[Dictionary] = []
	for y in size.y:
		for x in size.x:
			if seen.has(Vector2i(x, y)) or not _is_pane(lit, house, x, y):
				continue
			var pixels: Array[Vector2i] = []
			var stack: Array[Vector2i] = [Vector2i(x, y)]
			seen[Vector2i(x, y)] = true
			var box := Rect2i(x, y, 1, 1)
			while not stack.is_empty():
				var p: Vector2i = stack.pop_back()
				pixels.append(p)
				box = box.expand(p)
				for n: Vector2i in [p + Vector2i(1, 0), p + Vector2i(-1, 0), p + Vector2i(0, 1), p + Vector2i(0, -1)]:
					if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y or seen.has(n):
						continue
					if _is_pane(lit, house, n.x, n.y):
						seen[n] = true
						stack.append(n)
			if pixels.size() >= PANE_PX:
				out.append({"pixels": pixels, "box": box})
	return out


func _ring(pane: Dictionary, lit: Image, house: Image) -> Array[Vector2i]:
	var size := lit.get_size()
	var box: Rect2i = pane.box
	var out: Array[Vector2i] = []
	for y in range(maxi(box.position.y - RING_PX, 0), mini(box.end.y + RING_PX + 1, size.y)):
		for x in range(maxi(box.position.x - RING_PX, 0), mini(box.end.x + RING_PX + 1, size.x)):
			if box.has_point(Vector2i(x, y)):
				continue
			if _is_house(house, x, y) and not _is_lit(lit, house, x, y):
				out.append(Vector2i(x, y))
	return out


func _mean(image: Image, pixels: Array[Vector2i]) -> float:
	if pixels.is_empty():
		return 0.0
	var total := 0.0
	for p in pixels:
		total += image.get_pixel(p.x, p.y).get_luminance()
	return total / pixels.size()
