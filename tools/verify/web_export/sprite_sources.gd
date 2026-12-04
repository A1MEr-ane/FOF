@tool
extends EditorPlugin

class SpriteSources extends EditorExportPlugin:
	const SAMPLE := "res://attempts/single_battle/style_frame/silhouettes.svg"
	const ATLASES := "res://assets/sprites/units/*/*_ink.png"

	func _get_name() -> String:
		return "BattleSpriteSources"

	func _export_file(path: String, _type: String, features: PackedStringArray) -> void:
		if "web" in features and (path == SAMPLE or path.match(ATLASES)):
			# BattleSprites reads these with FileAccess and rasterizes the SVG at 3×.
			add_file(path, FileAccess.get_file_as_bytes(path), false)
			skip()

var sprite_sources := SpriteSources.new()


func _enter_tree() -> void:
	add_export_plugin(sprite_sources)


func _exit_tree() -> void:
	remove_export_plugin(sprite_sources)
