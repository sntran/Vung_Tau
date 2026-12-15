extends Node


func _ready() -> void:
	print("CHECK %s" % Engine.get_version_info().string)
	print("CHECK ClassDB.class_exists(\"RenderingDevice\") = %s" % ClassDB.class_exists("RenderingDevice"))
	print("CHECK the autoload has its script: %s" % (get_node("/root/Early").get_script() != null))
	print("CHECK the main scene: Kind.preset() = %s" % Kind.preset())
	var names := Array(ClassDB.get_class_list())
	names.sort()
	for name: String in names:
		print("CHECK class ", name)
	print("CHECK classes %d" % names.size())
