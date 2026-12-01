extends "t126_capture.gd"


func run(battle_view: View) -> void:
	view = battle_view
	world = view.main
	if not world.terrain.lighthouse:
		push_error("T127 截图需要灯塔地图")
		get_tree().quit(3)
		return
	get_window().size = Vector2i(1600, 900)
	view.interface.hide()
	if world.args.has("graybox"):
		world.beam_strength = 0.0
		if await shot("00-layout.png", Vector3(48, 3.7, 32), 72.0, 60.0):
			get_tree().quit(0)
		return
	aim_beam(Vector2(43, 48))
	if not await shot("01-overview.png", Vector3(48, 4.4, 33), 61.0, 43.0):
		return
	if not await shot("02-headland-close.png", Vector3(72.8, 13.5, 16.1), 28.5, 38.0):
		return
	if not await shot("03-beach-eagle-close.png", Vector3(20.6, 2.8, 52.3), 28.7, 39.0):
		return
	aim_beam(Vector2(30, 57))
	if not await shot("04-fishing-village.png", Vector3(43.7, 3.35, 42.7), 25.0, 49.0):
		return
	aim_beam(Vector2(45.5, 44.5))
	if not await shot("05-beam-on-village.png", Vector3(59.4, 10.5, 31.8), 48.0, 48.0):
		return
	if not await shot("07-switchback-gate.png", Vector3(56.9, 8.0, 20.1), 16.2, 46.0):
		return
	aim_beam(Vector2(76.0, 59.0))
	if not await shot("08-east-cove-and-cave.png", Vector3(78.8, 1.7, 52.5), 23.5, 45.0):
		return
	if not await shot("09-long-ramp.png", Vector3(55.5, 7.4, 24.2), 20.0, 52.0):
		return

	world.zones.oil.owner = "ghost"
	world.beam_fade_started = world.time
	world.time += float(world.lighthouse.beam_fade_seconds) + 1.2
	world.update_lighthouse_beam()
	if not await shot("06-headland-lamp-out.png", Vector3(76.9, 13.7, 14.4), 24.9, 42.0):
		return
	get_tree().quit(0)
