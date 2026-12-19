extends Node
## An autoload that uses the class Kind, as the autoloads of the game use Quality.


func _ready() -> void:
	print("CHECK the autoload: Kind.preset() = %s" % Kind.preset())
