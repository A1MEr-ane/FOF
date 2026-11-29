extends SceneTree

const BATTLE := preload("res://attempts/single_battle/main.tscn")
const OUTPUT := "res://shots/t95"


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("T95 screenshots require a graphical Godot session.")
		quit(2)
		return
	var directory := ProjectSettings.globalize_path(OUTPUT)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_error("Cannot create " + directory)
		quit(2)
		return
	var battle := BATTLE.instantiate()
	root.add_child(battle)
	battle.set_process(false)
	var view = battle.view
	var camera = view.camera
	var gate: Array = battle.params.map.gate_rect
	var harbor: Array = battle.params.map.port
	var y: float = camera.focus.y
	var shots := [
		["01-full-map.png", camera.focus, camera.full_size],
		["02-mid-zoom.png", Vector3(gate[0] + gate[2] * 0.5, y, gate[1] + gate[3] * 0.5),
				lerpf(camera.full_size, camera.closest_size, 0.58)],
		["03-close-zoom.png", Vector3(harbor[0] - 1.0, y, harbor[1] + 0.5), camera.closest_size],
	]
	for shot: Array in shots:
		camera.set_pose(shot[1], shot[2])
		view.refresh()
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var path := directory.path_join(shot[0])
		if image == null or image.is_empty() or image.save_png(path) != OK:
			push_error("Cannot save " + path)
			quit(2)
			return
		print("SHOT %s %s" % [path, image.get_size()])
	quit()
