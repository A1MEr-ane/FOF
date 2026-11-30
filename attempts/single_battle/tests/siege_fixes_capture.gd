extends Node

const Scenario := preload("siege_fixes_scenarios.gd")
const View := preload("../siege_view.gd")
const OLD_OUTPOSTS := [[20, 32, 3, 3], [31, 63, 3, 2], [67, 65, 3, 2]]
const OLD_COLOR := Color("#f2b477")
const NEW_COLOR := Color("#79e1d3")

var scenario: Scenario
var view: View
var overlay: CanvasLayer
var directory: String


func start(args: Dictionary) -> void:
	directory = ProjectSettings.globalize_path(str(args.get("out", "res://shots/t114")))
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		fail_capture("无法建立截图目录 " + directory)
		return
	get_window().size = Vector2i(1440, 900)

	scenario = Scenario.new()
	scenario.configure("G01", "城门攻势", 40.0, args, Scenario.Assets.NAVIGATION)
	scenario.setup_assault()
	attach_view()
	var world = scenario.w
	var center := rect_center(world.params.map.gate_rect)
	view.camera.set_pose(view.ground(center + Vector3.BACK * 0.9), 14.0)
	while world.time < 25.0 and not world.terrain.gate_open:
		step()
		if world.sides[0].units.slice(10).all(func(u): return u.structure_attack):
			break
	if world.terrain.gate_open or not world.sides[0].units.slice(10).all(func(u): return u.structure_attack):
		fail_capture("攻门回放未到达两名巨人同时砸门的时点")
		return
	if not await save("01-gate-assault.png"):
		return

	detach_view()
	scenario.configure("G04", "据点回援", 25.0, args, Scenario.Assets.NAVIGATION)
	scenario.setup_relief()
	attach_view()
	world = scenario.w
	var camera := view.camera
	center = Vector3(42.0, 0, 46.0)
	camera.rotation = Vector3(-PI * 0.5, 0, 0)
	camera.update_bounds()
	camera.set_pose(view.ground(center), 49.0)
	overlay = CanvasLayer.new()
	add_child(overlay)
	var map: Dictionary = world.params.map
	var new_outposts: Array = [map.archer_platform] + map.fishing_huts
	var names := ["桥头哨塔", "西渔棚", "东渔棚"]
	for i in names.size():
		var old_rect: Array = OLD_OUTPOSTS[i]
		var new_rect: Array = new_outposts[i]
		mark_rect(old_rect, OLD_COLOR)
		mark_rect(new_rect, NEW_COLOR)
		mark_position(old_rect, "旧 " + names[i], OLD_COLOR, Vector2(14, -39 if i == 0 else 12))
		mark_position(new_rect, "新 " + names[i], NEW_COLOR, Vector2(-101 if i == 0 else 14, 24 if i == 0 else -43))
	if not await save("02-outposts.png"):
		return
	overlay.free()

	var trails := {}
	for guard in scenario.outposts:
		trails[guard.id] = PackedVector3Array([guard.nav_pos])
	while world.time < 14.0 and not world.finished:
		step()
		if world.step_number % 6 == 0:
			for guard in scenario.outposts:
				trails[guard.id].append(guard.nav_pos)
	if scenario.outpost_movers() != scenario.outposts.size():
		fail_capture("回援回放尚有外岗守军未移动")
		return
	overlay = CanvasLayer.new()
	add_child(overlay)
	for guard in scenario.outposts:
		var points := PackedVector2Array()
		for pos: Vector3 in trails[guard.id]:
			points.append(camera.unproject_position(view.field.display_position(pos)))
		draw_line(points, NEW_COLOR, 1.8)
		var end := points[-1]
		var direction := (end - points[-2]).normalized()
		draw_line(PackedVector2Array([end - direction.rotated(0.5) * 10, end, end - direction.rotated(-0.5) * 10]),
			NEW_COLOR, 1.8)
	if await save("03-reinforce.png"):
		get_tree().quit()


func attach_view() -> void:
	view = View.new()
	add_child(view)
	scenario.w.view = view
	view.setup(scenario.w)


func detach_view() -> void:
	view.free()
	view = null
	scenario.dispose()


func step() -> void:
	scenario.w.simulate()
	view.advance_feedback(float(scenario.w.params.simulation.step))


func rect_center(rect: Array) -> Vector3:
	return Vector3(rect[0] + rect[2] * 0.5, 0, rect[1] + rect[3] * 0.5)


func project(point: Vector3) -> Vector2:
	return view.camera.unproject_position(view.ground(point))


func mark_rect(rect: Array, color: Color) -> void:
	var x := float(rect[0])
	var z := float(rect[1])
	var right := x + float(rect[2])
	var bottom := z + float(rect[3])
	draw_line(PackedVector2Array([
		project(Vector3(x, 0, z)), project(Vector3(right, 0, z)), project(Vector3(right, 0, bottom)),
		project(Vector3(x, 0, bottom)), project(Vector3(x, 0, z))]), color, 2.0)


func mark_position(rect: Array, name: String, color: Color, offset: Vector2) -> void:
	var foot := project(rect_center(rect))
	var label_pos := foot + offset
	var label := Label.new()
	label.text = "%s  %d,%d" % [name, rect[0], rect[1]]
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#151e2b"))
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_font_size_override("font_size", 16)
	label.position = label_pos
	draw_line(PackedVector2Array([foot, Vector2(foot.x, label_pos.y + 11),
		Vector2(label_pos.x if offset.x > 0 else label_pos.x + 97, label_pos.y + 11)]), color, 1.5)
	overlay.add_child(label)


func draw_line(points: PackedVector2Array, color: Color, width: float) -> void:
	var line := Line2D.new()
	line.points = points
	line.width = width
	line.default_color = color
	line.antialiased = true
	overlay.add_child(line)


func save(filename: String) -> bool:
	view.refresh()
	await RenderingServer.frame_post_draw
	var path := directory.path_join(filename)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		fail_capture("无法保存 " + path)
		return false
	print("SHOT %s · %.3f s" % [path, scenario.w.time])
	return true


func fail_capture(message: String) -> void:
	push_error("T114 " + message)
	get_tree().quit(3)


func _exit_tree() -> void:
	if scenario != null:
		scenario.dispose()
