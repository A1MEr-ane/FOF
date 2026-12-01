extends SceneTree
## godot --headless --path . --script res://attempts/single_battle/map_style/lighthouse_art/kit/export_kit.gd

const Kit := preload("rock_kit.gd")


func _initialize() -> void:
	var pieces := Resource.new()
	pieces.resource_name = "天涯灯塔低模石块套件"
	pieces.set_meta(&"models", Kit.new().models)
	var error := ResourceSaver.save(pieces, Kit.LIBRARY)
	if error != OK:
		printerr("Rock kit export failed: " + error_string(error))
	quit(error)
