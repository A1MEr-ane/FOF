extends SceneTree
## Pack the Blender export using the same glTF implementation as the Godot editor.

const DEST := "res://attempts/single_battle/units3d/models"
const UNITS := ["zombie", "zombie_stocky", "zombie_hunched", "stitched_giant",
	"shadow_assassin", "lich", "shieldman", "archer", "cavalry", "pikeman"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass the Blender output directory and optional unit IDs after --.")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(DEST) != OK:
		push_error("Cannot create " + DEST)
		quit(2)
		return
	for id: String in args.slice(1) if args.size() > 1 else UNITS:
		if id not in UNITS:
			push_error("Unknown unit ID: " + id)
			quit(2)
			return
		var error := _pack(args[0], id)
		if error == OK:
			error = _pack(args[0], id + "_lod")
		if error == OK:
			error = _copy_metadata(args[0], id)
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
	return error


func _copy_metadata(source: String, id: String) -> Error:
	var metadata := FileAccess.get_file_as_string(source.path_join(id + ".json"))
	var output := FileAccess.open(DEST.path_join(id + ".json"), FileAccess.WRITE)
	if metadata.is_empty() or output == null:
		return ERR_CANT_CREATE
	output.store_string(metadata)
	print("UNIT3D PACK " + id)
	return OK
