extends SceneTree
## Plan 0036, step 1 (R2, D4): the pictures of the ground floors and the upper
## floors of the town from their front, for the far walls (town_wall.gdshader).
## Each part (TownParts) is one cell of CELL pixels, in the order of
## TownParts.GROUNDS and TownParts.UPPERS, then the cells of the side walls.
##
## Two files with COLUMNS x ROWS cells:
## - assets/town/fronts.png: the own color of the part, and in the alpha the
##   share of the paint of the house;
## - assets/town/fronts_more.png: the share of the accent (red), of the light
##   at night (green), and of the trim (blue).
## fronts.json has the hash of the sources: a unit test finds an old picture.
##
## Usage: tools/town/bake_fronts.sh

const CELL := 128
## The render is this much larger than a cell, and the tool makes it smaller: a fine line stays.
const FINE := 4
const COLUMNS := 8
const ROWS := 4
const OUT := "res://assets/town/"
const SOURCES: Array[String] = ["res://scenes/world/parts/town_parts.gd", "res://scenes/world/parts/town_look.gdshaderinc",
		"res://scenes/world/parts/town_bake.gdshader", "res://shaders/color_space.gdshaderinc", "res://tools/town/bake_fronts.gd"]


func _init() -> void:
	_run.call_deferred()


static func hash_of_sources() -> String:
	var text := ""
	for path in SOURCES:
		text += FileAccess.get_file_as_string(path).replace("\r", "")
	return text.sha256_text()


## The cells: the name of a part, or a side wall with [x, y, wide, high] of its window.
static func cells() -> Array:
	var out: Array = []
	for name in TownParts.GROUNDS:
		out.append("g_" + name)
	for name in TownParts.UPPERS:
		out.append("u_" + name)
	out.append("side_window")
	out.append("side_vents")
	return out


func _run() -> void:
	var size := CELL * FINE
	var viewport := SubViewport.new()
	viewport.size = Vector2i(size, size)
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.0
	camera.position = Vector3(0.0, 0.5, 10.0)
	camera.near = 0.1
	camera.far = 20.0
	viewport.add_child(camera)
	var part := MeshInstance3D.new()
	viewport.add_child(part)
	var material := ShaderMaterial.new()
	material.shader = load("res://scenes/world/parts/town_bake.gdshader")
	TownLook.set_values(material)
	part.material_override = material
	var color := Image.create_empty(COLUMNS * CELL, ROWS * CELL, false, Image.FORMAT_RGBA8)
	var more := Image.create_empty(COLUMNS * CELL, ROWS * CELL, false, Image.FORMAT_RGB8)
	var names := cells()
	for i in names.size():
		part.mesh = _mesh(names[i])
		var pictures: Array[Image] = []
		for channel in 5:
			material.set_shader_parameter("channel", channel)
			for k in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var image := viewport.get_texture().get_image()
			image.convert(Image.FORMAT_RGBF)
			image.srgb_to_linear() if image.has_method("srgb_to_linear") and image.get_format() == Image.FORMAT_RGB8 else null
			pictures.append(image)
		var at := Vector2i(i % COLUMNS, i / COLUMNS) * CELL
		for y in CELL:
			for x in CELL:
				var sums: Array[Color] = []
				for picture in pictures:
					var sum := Color(0, 0, 0)
					for sy in FINE:
						for sx in FINE:
							sum += picture.get_pixel(x * FINE + sx, y * FINE + sy).srgb_to_linear()
					sums.append(sum / float(FINE * FINE))
				var own: Color = sums[0].linear_to_srgb()
				color.set_pixel(at.x + x, at.y + y, Color(own.r, own.g, own.b, sums[1].r))
				more.set_pixel(at.x + x, at.y + y, Color(sums[2].r, sums[4].r, sums[3].r))
		print("baked %s" % names[i])
	color.save_png(OUT + "fronts.png")
	more.save_png(OUT + "fronts_more.png")
	var file := FileAccess.open(OUT + "fronts.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"note": "Made by tools/town/bake_fronts.gd. Do not change by hand.", "cells": names,
			"columns": COLUMNS, "rows": ROWS, "sources": hash_of_sources()}, "\t") + "\n")
	file.close()
	quit()


static func _mesh(name: String) -> Mesh:
	return TownParts.side(name) if name.begins_with("side_") else TownParts.mesh(name)
