extends GutTest
## Plan 0037, step 1: each shader of the game gives the same colors on the web as in the
## other renderers (shaders/color_space.gdshaderinc).

const FUNCTIONS := "color_space.gdshaderinc"
## These shaders give a color of a uniform to ALBEDO with no change, so the engine changes it.
const PLAIN: Array[String] = ["street_wire.gdshader"]


func test_each_shader_gives_its_colors_through_color_out() -> void:
	var paths := _files(".gdshader")
	assert_gt(paths.size(), 15, "the shaders of the game")
	for path in paths:
		var code := _code(path)
		for name: String in ["ALBEDO", "EMISSION"]:
			if code.contains(name + " =") and not PLAIN.has(path.get_file()):
				assert_true(code.contains("%s = color_out(%s);" % [name, name]), "%s: %s goes through color_out()" % [path, name])


## Each color of a uniform or of a picture comes through color_in() in the file that has it.
func test_each_color_comes_through_color_in() -> void:
	var input := RegEx.create_from_string("uniform +(vec3|vec4|sampler2D|sampler2DArray) +(\\w+)[^:;]*:[^;=]*source_color")
	var colors := 0
	for path in _files(".gdshader") + _files(".gdshaderinc"):
		if PLAIN.has(path.get_file()) or path.ends_with(FUNCTIONS):
			continue
		var code := _code(path)
		for found in input.search_all(code):
			colors += 1
			var name := found.get_string(2)
			for line in RegEx.create_from_string("[^\\n]*\\b%s\\b[^\\n]*" % name).search_all(code):
				var text := line.get_string().strip_edges()
				# The trees choose one of their colors, and then change it (tree_common.gdshaderinc).
				if text.contains("source_color") or (text.ends_with("color = %s;" % name) and code.contains("color_in(color)")):
					continue
				assert_true(text.contains("color_in"), "%s: %s: %s" % [path, name, text])
	assert_gt(colors, 40, "the colors of the shaders")


## The code of a file with no comments.
func _code(path: String) -> String:
	var out := ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		out += line.get_slice("//", 0) + "\n"
	return out


func _files(end: String, folder := "") -> Array[String]:
	if folder == "":
		return _files(end, "res://shaders") + _files(end, "res://scenes")
	var out: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(end):
			out.append(folder.path_join(file))
	for name in DirAccess.get_directories_at(folder):
		out.append_array(_files(end, folder.path_join(name)))
	return out
