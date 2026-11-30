extends Node

const Scenario := preload("jitter_scenarios.gd")
var scenario: Scenario
var directory: String


func start(argv: Dictionary) -> void:
	directory = ProjectSettings.globalize_path(str(argv.get("out", "res://shots/t116")))
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		fail("无法建立截图目录 " + directory)
		return
	open_scene("J01", argv)
	var camera = scenario.view.camera
	if not await save_shot("01-harbor-default.png"):
		return
	camera.set_pose(Scenario.HARBOR_FOCUS, camera.closest_size)
	if not await save_shot("01-harbor-close.png"):
		return
	camera.set_pose(Scenario.HARBOR_FOCUS + Vector3(0.07, 0, 0.03), camera.closest_size + 0.05)
	tick()
	if not await save_shot("01-harbor-close-b.png"):
		return

	open_scene("J02", argv)
	scenario.view.camera.set_pose(Scenario.GATE_FOCUS, scenario.view.camera.closest_size)
	advance_until(1.2)
	if not await save_shot("02-gate-crowd-a.png"):
		return
	tick()
	if not await save_shot("02-gate-crowd-b.png"):
		return

	open_scene("J04", argv)
	scenario.view.camera.set_pose(Scenario.SLOPE_FOCUS, scenario.view.camera.closest_size)
	advance_until(3.0)
	if not await save_shot("03-walk-slope.png"):
		return

	open_scene("J05", argv)
	while scenario.contact < 0.0 and scenario.w.time < 10.0:
		tick()
	if scenario.contact < 0.0:
		fail("两列近战在 10 秒内没有接触")
		return
	advance_until(scenario.contact + 3.0)
	camera = scenario.view.camera
	camera.rotation.x = deg_to_rad(-83.0)
	camera.set_pose(Scenario.MELEE_FOCUS, camera.closest_size)
	if await save_shot("04-melee-spread.png"):
		scenario.dispose()
		scenario = null
		get_tree().quit(0)


func open_scene(id: String, argv: Dictionary) -> void:
	if scenario != null:
		scenario.dispose()
	scenario = Scenario.new()
	scenario.configure(id, id, 0.0, argv)
	scenario.build()
	scenario.attach_view(self)


func advance_until(time: float) -> void:
	while scenario.w.time + 0.000001 < time:
		tick()


func tick() -> void:
	scenario.w.simulate()
	scenario.observe()
	if scenario.view.feedback != null:
		scenario.view.advance_feedback(Scenario.STEP)
	scenario.view.refresh(1.0)


func save_shot(filename: String) -> bool:
	scenario.view.refresh(1.0)
	await RenderingServer.frame_post_draw
	var path := directory.path_join(filename)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		fail("无法保存 " + path)
		return false
	print("SHOT %s · seed %d · %.3fs · %s · zoom %.2f" % [path, scenario.w.seed_value, scenario.w.time,
		scenario.view.camera.focus, scenario.view.camera.size])
	return true


func fail(message: String) -> void:
	push_error("T116 " + message)
	get_tree().quit(3)


func _exit_tree() -> void:
	if scenario != null:
		scenario.dispose()
		scenario = null
