extends Node

const Gate = preload("res://attempts/single_battle/tests/scenarios/w01_gate_priority.gd")
const Line = preload("res://attempts/single_battle/tests/scenarios/w05_shield_line.gd")
const View = preload("res://attempts/single_battle/siege_view.gd")

const SHOTS := [
	{"script": Gate, "file": "01-gate.png", "seconds": 5.0, "focus": Vector3(29.5, 0, 29.5)},
	{"script": Line, "file": "02-line.png", "seconds": 5.5, "focus": Vector3(29.5, 0, 31.5)},
]

var scenario
var view


func start(args: Dictionary) -> void:
	var directory := ProjectSettings.globalize_path(str(args.get("out", "res://shots/t106")))
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		stop_with_error("无法建立截图目录 " + directory)
		return
	var replay_args := args.duplicate()
	replay_args["watch"] = true
	get_window().size = Vector2i(1440, 900)
	for shot in SHOTS:
		scenario = shot.script.new()
		scenario.configure("T106", shot.file, shot.seconds, replay_args)
		scenario.build()
		var world = scenario.w
		var ready := false
		while world.time < shot.seconds:
			world.simulate()
			scenario.observe()
			if shot.script == Gate:
				var giant = scenario.giant
				ready = scenario.first_hit >= 0 and giant.distance_to(giant.breach_approach) <= giant.radius and not world.terrain.gate_open
			else:
				ready = scenario.first_cross >= 0
			if ready:
				break
		if not ready:
			stop_with_error("未达到截图的战斗状态 " + shot.file)
			return
		view = View.new()
		add_child(view)
		world.view = view
		view.setup(world)
		view.camera.set_pose(view.ground(shot.focus), view.camera.closest_size)
		view.refresh()
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var path := directory.path_join(shot.file)
		if image == null or image.is_empty() or image.save_png(path) != OK:
			stop_with_error("无法保存 " + path)
			return
		print("SHOT %s · %.3f s" % [path, world.time])
		release_scene()
	get_tree().quit()


func release_scene() -> void:
	if view != null:
		view.free()
		view = null
	if scenario != null:
		scenario.dispose()
		scenario = null


func stop_with_error(message: String) -> void:
	push_error("T106 " + message)
	get_tree().quit(3)


func _exit_tree() -> void:
	release_scene()
