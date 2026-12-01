extends Node

const View := preload("../siege_view.gd")

var view: View
var world


func run(battle_view: View) -> void:
	view = battle_view
	world = view.main
	if view.field.lighthouse_art == null:
		push_error("T126 截图需要正式灯塔地图")
		get_tree().quit(3)
		return
	get_window().size = Vector2i(1600, 900)
	view.interface.hide()
	aim_beam(Vector2(46, 43))
	if not await shot("01-overview.png", Vector3(46, 3.5, 32.8), 68.0, 41.0):
		return
	if not await shot("02-headland-close.png", Vector3(72.8, 9.7, 16.1), 23.5, 39.0):
		return
	if not await shot("03-beach-eagle-close.png", Vector3(20.6, 2.8, 51.3), 28.7, 39.0):
		return
	aim_beam(Vector2(30, 57))
	if not await shot("04-fishing-village.png", Vector3(44.7, 3.35, 42.7), 25.0, 49.0):
		return
	aim_beam(Vector2(45.5, 44.5))
	if not await shot("05-beam-on-village.png", Vector3(49.6, 3.6, 41.1), 28.0, 49.0):
		return
	if not await shot("07-switchback-gate.png", Vector3(54.5, 6.5, 23.1), 16.2, 44.0):
		return
	aim_beam(Vector2(76.0, 59.0))
	if not await shot("08-east-cove-and-cave.png", Vector3(78.8, 1.7, 53.5), 22.5, 45.0):
		return

	# The capture driver freezes the battle and stages the existing oil-loss clock.
	world.zones.oil.owner = "ghost"
	world.beam_fade_started = world.time
	world.time += float(world.lighthouse.beam_fade_seconds) + 1.2
	world.update_lighthouse_beam()
	if not await shot("06-headland-lamp-out.png", Vector3(76.9, 9.8, 14.4), 20.9, 42.0):
		return
	get_tree().quit(0)


func aim_beam(target: Vector2) -> void:
	var turn := fposmod((target - world.beam_origin).angle(), TAU) / TAU
	world.time = turn * float(world.lighthouse.beam_period)
	world.update_lighthouse_beam()


func shot(filename: String, target: Vector3, size: float, pitch: float) -> bool:
	var camera := view.camera
	camera.rotation = Vector3(-deg_to_rad(pitch), 0, 0)
	camera.position = target + camera.basis.z * camera.distance
	camera.size = size
	view.refresh()
	await RenderingServer.frame_post_draw
	var path := view.screenshot_dir.path_join(filename)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		push_error("T126 无法写入 " + path)
		get_tree().quit(3)
		return false
	print("SHOT " + path)
	return true
