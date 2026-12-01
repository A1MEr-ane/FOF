extends Node

const View := preload("../siege_view.gd")

var view: View


func run(battle_view: View) -> void:
	view = battle_view
	var world = view.main
	get_window().size = Vector2i(1280, 720)
	world.bot = null
	if not await shot("01-overview.png"):
		return

	var beach := Vector2(48.5, 56.5)
	var turn := fposmod((beach - world.beam_origin).angle(), TAU) / TAU
	var beam_time: float = turn * float(world.lighthouse.beam_period)
	while world.time < beam_time:
		world.simulate()
	if not await shot("02-beam.png"):
		return

	view.camera.set_pose(Vector3(51.0, 0.0, 24.5), 29.0)
	if not await shot("03-switchback.png"):
		return

	view.camera.set_pose(Vector3(13.5, 0.0, 46.5), 23.0)
	var target := Vector3(12.5, 0.0, 51.3)
	if not world.deploy(target, "ghost", "main"):
		fail_capture("鹰岩截图无法部署丧尸")
		return
	world.sides[0].units.back().speed = 0.0
	var deadline: float = world.time + 8.0
	while world.time < deadline:
		world.simulate()
		for fx in world.effects:
			if fx.kind == "arrow" and world.terrain.zone_at(fx.from) == "eagle":
				for step in 2:
					world.simulate()
				if await shot("04-eagle.png"):
					get_tree().quit(0)
				return
	fail_capture("鹰岩弓手没有对西滩放箭")


func shot(filename: String) -> bool:
	view.refresh()
	await RenderingServer.frame_post_draw
	var path := view.screenshot_dir.path_join(filename)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		fail_capture("无法写入 " + path)
		return false
	print("SHOT " + path)
	return true


func fail_capture(message: String) -> void:
	push_error("T124: " + message)
	get_tree().quit(3)
