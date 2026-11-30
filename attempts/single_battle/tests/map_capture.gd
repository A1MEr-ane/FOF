extends Node

const Melee := preload("feedback_scenarios.gd")
const View := preload("../siege_view.gd")

var _directory: String


func run(world) -> void:
	var view: View = world.view
	if view.field.grey_tide == null:
		_fail("T111 截图需要默认整图")
		return
	_directory = ProjectSettings.globalize_path(str(world.args.get("out", "res://shots/t111")))
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		_fail("无法建立截图目录 " + _directory)
		return
	await get_tree().process_frame
	var camera := view.camera
	var center := camera.focus
	view.refresh()
	if not await _save("01-full-map.png"):
		return

	var rect: Array = world.params.map.gate_rect
	var gate := Vector3(float(rect[0]) + float(rect[2]) * 0.5, 0, float(rect[1]) + 0.35)
	camera.set_pose(view.ground(gate), lerpf(camera.closest_size, camera.full_size, 0.12))
	view.refresh_world_markers()
	if not await _save("02-gate.png"):
		return

	# Exercise the far limit with a wider view to expose the land outside the playfield.
	get_window().size = Vector2i(1600, 720)
	await get_tree().process_frame
	camera.zoom_at(get_viewport().get_visible_rect().get_center(), 100.0)
	camera.set_pose(center, camera.target_size)
	view.refresh_world_markers()
	if not await _save("03-max-zoom-out.png"):
		return

	get_window().size = Vector2i(1280, 720)
	var replay := Melee.new()
	replay.configure("T111", "城门外混战", Melee.MELEE_SECONDS, {"watch": true})
	replay.build_melee()
	var battle_view := View.new()
	world.add_child(battle_view)
	view.hide()
	# The HUD has its own CanvasLayer and does not inherit Node3D visibility.
	for child in view.get_children():
		if child is CanvasLayer:
			child.hide()
	battle_view.setup(replay.w)
	while replay.w.time < Melee.MELEE_SECONDS and int(replay.w.hooks.counts.get("hurt", 0)) < 8:
		replay.w.simulate()
		battle_view.advance_feedback(float(replay.w.params.simulation.step))
		battle_view.refresh()
	if int(replay.w.hooks.counts.get("hurt", 0)) < 8:
		battle_view.free()
		replay.dispose()
		_fail("T111 混战回放未触发至少八次伤害")
		return
	var saved := await _save("04-battle.png")
	battle_view.free()
	replay.dispose()
	if saved:
		get_tree().quit()


func _save(filename: String) -> bool:
	await RenderingServer.frame_post_draw
	var path := _directory.path_join(filename)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		_fail("截图失败 " + path)
		return false
	print("SHOT " + path)
	return true


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(3)
