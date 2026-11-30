extends Node

const View := preload("../siege_view.gd")

var directory: String


func run(world) -> void:
	var map: Dictionary = world.params.map
	if not map.has("dock_rect") or world.view.field.grey_tide == null:
		fail("需要灰潮港 v2 整图")
		return
	directory = ProjectSettings.globalize_path(str(world.args.get("out", "res://shots/t113")))
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		fail("无法建立截图目录 " + directory)
		return
	var view: View = world.view
	var camera := view.camera
	var center := camera.focus
	var window_size := get_window().size
	await get_tree().process_frame
	if not await save(view, "01-full-map.png"):
		return

	get_window().size = Vector2i(1600, 720)
	await get_tree().process_frame
	camera.set_pose(center, camera.closest_size)
	camera.zoom_at(get_viewport().get_visible_rect().get_center(), 100.0)
	camera.set_pose(center, camera.target_size)
	if not await save(view, "02-max-zoom-out.png"):
		return

	get_window().size = window_size
	await get_tree().process_frame
	var gate := rect_center(map.gate_rect)
	camera.set_pose(view.ground(gate + Vector3.BACK * 2.0), 22.0)
	if not await save(view, "03-gate.png"):
		return
	var dock := rect_center(map.dock_rect)
	camera.set_pose(view.ground(dock + Vector3(6.0, 0.0, -5.0)), 27.0)
	if not await save(view, "04-harbor.png"):
		return
	var bridge := rect_center(map.bridge_rect)
	camera.set_pose(view.ground(bridge.lerp(rect_center(map.weak_rect), 0.5)), 24.0)
	if not await save(view, "05-west-river.png"):
		return

	var step := float(world.params.simulation.step)
	# 累积近战接触再拍，弓箭首轮命中时不提前停帧。
	while world.time < 100.0 and not world.finished and world.hooks.counts.get("death", 0) < 3:
		world.simulate()
		view.advance_feedback(step)
		view.refresh()
	if world.hooks.counts.get("death", 0) < 3:
		fail("混战回放在时限内未触发三次死亡")
		return
	var battle := gate
	for undead in world.sides[0].units:
		if undead.alive and undead.enemy != null and undead.enemy_dist < 2.5:
			battle = undead.nav_pos.lerp(undead.enemy.nav_pos, 0.5)
			break
	camera.set_pose(view.ground(battle), camera.closest_size)
	if await save(view, "06-battle.png"):
		get_tree().quit()


func rect_center(rect: Array) -> Vector3:
	return Vector3(rect[0] + rect[2] * 0.5, 0, rect[1] + rect[3] * 0.5)


func save(view: View, filename: String) -> bool:
	view.refresh()
	await RenderingServer.frame_post_draw
	var path := directory.path_join(filename)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		fail("无法保存截图 " + path)
		return false
	print("SHOT %s · %.3f s" % [path, view.main.time])
	return true


func fail(message: String) -> void:
	push_error("T113 " + message)
	get_tree().quit(3)
