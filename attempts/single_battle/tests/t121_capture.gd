extends Node

const View := preload("../siege_view.gd")
const FLOCK := Vector3(45.5, 0, 55.5)

var view: View


func run(battle_view: View) -> void:
	view = battle_view
	var world = view.main
	get_window().size = Vector2i(1280, 720)
	world.bot = null
	if not await shot("01-idle.png"):
		return
	view.select_kind("ghost")
	view.field.deployment_advance_hint(float(view.view_params.deployment_hint.fade_in_seconds))
	if not await shot("02-select.png"):
		return
	view.select_kind("assassin")
	view.field.deployment_advance_hint(float(view.view_params.deployment_hint.fade_in_seconds))
	if not await shot("03-select-assassin.png"):
		return

	view.field.clear_deployment_hint()
	view.interface.hide()
	world.director.next_think = INF
	for i in 12:
		var row := floorf(i / 5.0)
		var offset := Vector3((i % 5 - 2) * 0.83 + row * 0.21, 0, row * 1.06)
		var point: Vector3 = world.terrain.nearest_deploy_point(FLOCK + offset, "ghost")
		if not world.deploy(point, "ghost", "main"):
			fail_capture("无法部署丧尸 %d" % i)
			return
	for step in ceili(0.85 / float(world.params.simulation.step)):
		world.simulate()
	var center := Vector3.ZERO
	var models := {}
	for unit in world.sides[0].units:
		center += unit.nav_pos
		if view.units3d != null:
			models[view.units3d.model_for(unit)] = true
	if models.size() != 3 or models.has(null):
		fail_capture("近景需要三种已加载的丧尸模型")
		return
	center /= world.sides[0].units.size()
	view.camera.rotation.y += PI
	view.camera.set_pose(center, view.camera.closest_size)
	view.camera.size = 8.5
	view.camera.position = center + view.camera.basis.z * view.camera.distance + Vector3.UP * 0.6
	if await shot("04-zombie-variants.png"):
		get_tree().quit(0)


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
	push_error("T121: " + message)
	get_tree().quit(3)
