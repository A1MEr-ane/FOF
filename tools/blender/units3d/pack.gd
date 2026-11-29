extends SceneTree
## Pack the Blender export using the same glTF implementation as the Godot editor.

const DEST := "res://assets/models/units"
const UNITS := ["zombie", "stitched_giant"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Pass the absolute Blender output directory after --.")
		quit(2)
		return
	for id: String in UNITS:
		var error := _pack(args[0], id)
		if error != OK:
			push_error("Cannot pack %s: %s." % [id, error_string(error)])
			quit(2)
			return
	quit()


func _pack(source: String, id: String) -> Error:
	var doc := GLTFDocument.new()
	var data := GLTFState.new()
	var error := doc.append_from_file(source.path_join(id + ".glb"), data)
	if error != OK:
		return error
	var node := doc.generate_scene(data, 60.0, true)
	if node == null:
		return ERR_CANT_CREATE
	node.name = id
	var scene := PackedScene.new()
	error = scene.pack(node)
	node.free()
	if error == OK:
		error = ResourceSaver.save(scene, DEST.path_join(id + ".scn"), ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		return error
	var metadata := FileAccess.get_file_as_string(source.path_join(id + ".json"))
	var output := FileAccess.open(DEST.path_join(id + ".json"), FileAccess.WRITE)
	if metadata.is_empty() or output == null:
		return ERR_CANT_CREATE
	output.store_string(metadata)
	print("UNIT3D PACK " + id)
	return OK
