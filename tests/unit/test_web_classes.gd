extends GutTest
## The web build of Godot 4.8 has no RenderingDevice and no class of the
## renderers that use it (plan 0034, F3 in docs/engine/godot-4-8.md). A script
## that names one of these classes does not compile in the web build, and each
## function of that script then gives an empty value with no other error.

## The classes of the web build of 4.7.2 that the web build of 4.8 does not
## have (the small project docs/engine/godot-4-8/web-rendering-device/).
const NOT_ON_THE_WEB: Array[String] = [
	"FramebufferCacheRD", "IPWeb", "RDAccelerationStructureGeometry", "RDAccelerationStructureInstance",
	"RDAttachmentFormat", "RDFramebufferPass", "RDHitGroup", "RDPipelineColorBlendState",
	"RDPipelineColorBlendStateAttachment", "RDPipelineDepthStencilState", "RDPipelineMultisampleState",
	"RDPipelineRasterizationState", "RDPipelineShader", "RDPipelineSpecializationConstant", "RDSamplerState",
	"RDShaderFile", "RDShaderSPIRV", "RDShaderSource", "RDTextureFormat", "RDTextureView", "RDUniform",
	"RDVertexAttribute", "RenderDataRD", "RenderSceneBuffersRD", "RenderSceneDataRD", "RenderingDevice",
	"Texture2DArrayRD", "Texture2DRD", "Texture3DRD", "TextureCubemapArrayRD", "TextureCubemapRD",
	"TextureLayeredRD", "UniformSetCacheRD",
]

## The folders of the scripts that the preset Web exports. The preset leaves
## out tests/, playtests/, tools/, and addons/gut/.
const FOLDERS: Array[String] = ["res://autoload", "res://scenes", "res://scripts", "res://addons/gpu_instancing"]


func test_no_script_of_the_web_build_names_a_class_that_the_web_engine_does_not_have() -> void:
	var regex := RegEx.create_from_string("\\b(%s)\\b" % "|".join(NOT_ON_THE_WEB))
	var scripts: Array[String] = []
	for folder: String in FOLDERS:
		_add_scripts(folder, scripts)
	assert_gt(scripts.size(), 100, "the test finds the scripts of the game")
	var found: Array[String] = []
	for path: String in scripts:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var line := lines[i].strip_edges()
			if line.begins_with("#"):
				continue
			for result: RegExMatch in regex.search_all(line):
				found.append("%s:%d %s" % [path, i + 1, result.get_string()])
	assert_eq(found, [] as Array[String], "no script of the web build names a class that the web engine of 4.8 does not have")


func _add_scripts(folder: String, scripts: Array[String]) -> void:
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			scripts.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		_add_scripts(folder.path_join(sub), scripts)
