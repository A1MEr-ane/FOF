extends Node

const View := preload("../siege_view.gd")
const RUN_POINT := Vector3(45.5, 0, 55.5)
const CAST_POINT := Vector3(46.0, 0, 51.5)
const ASSASSIN_SURFACES := [Vector3(25.5, 0, 54.5), Vector3(45.5, 0, 68.5), Vector3(46.5, 0, 32.5)]

var view: View
var world
var staged: Array = []


func run(battle_view: View) -> void:
	view = battle_view
	world = view.main
	if view.units3d == null or view.feedback == null:
		fail_capture("需要启用 3D 模型与战斗反馈")
		return
	get_window().size = Vector2i(1280, 720)
	world.bot = null
	world.director.next_think = INF
	view.interface.hide()

	for i in 14:
		var row := floorf(i / 5.0)
		var offset := Vector3((i % 5 - 2) * 0.83 + row * 0.21, 0, row * 1.06)
		spawn("ghost", RUN_POINT + offset, Vector3.FORWARD)
	advance(18)
	if staged.filter(func(unit): return view.pose_for(unit, true) == "walk").size() < 8:
		fail_capture("奔跑夹具中至少要有八名丧尸处于跑姿")
		return
	var direction := view.camera.rotation
	view.camera.rotation.y += PI
	frame(RUN_POINT + Vector3.FORWARD * 0.62, 9.0)
	if not write(await snapshot(), "01-zombie-run.png"):
		return
	view.camera.rotation = direction

	var panels: Array[Image] = []
	for center: Vector3 in ASSASSIN_SURFACES:
		clear_staged()
		var left := view.camera.basis.x.slide(Vector3.UP).normalized() * 0.95
		spawn("assassin", center - left, Vector3.BACK)
		spawn("ghost", center + left, Vector3.BACK)
		frame(center, 5.6)
		var image := await snapshot()
		if image == null or image.is_empty():
			fail_capture("刺客取景未渲染")
			return
		panels.append(image)
	var panel_size := Vector2i(396, 400)
	var lineup := Image.create_empty(3 * panel_size.x + 16, panel_size.y, false, Image.FORMAT_RGB8)
	lineup.fill(Color("#233546"))
	for i in panels.size():
		panels[i].convert(Image.FORMAT_RGB8)
		var origin := (panels[i].get_size() - panel_size) / 2
		lineup.blit_rect(panels[i], Rect2i(origin, panel_size), Vector2i(i * (panel_size.x + 8), 0))
	if not write(lineup, "02-assassin.png"):
		return

	clear_staged()
	for i in 16:
		var distance := 1.25 + (i % 4) * 1.4
		var angle := TAU * float(i) / 16.0
		var offset := Vector3(cos(angle), 0, sin(angle)) * distance
		spawn("giant" if i == 9 else "ghost", CAST_POINT + offset, Vector3.BACK)
	if not world.cast_spell(CAST_POINT):
		fail_capture("狂化施放被拒绝")
		return
	var cast: Dictionary = world.spell_casts.back()
	if cast.units.is_empty() or cast.units.size() == staged.size():
		fail_capture("狂化摄影视野内需要同时有圈内和圈外亡灵")
		return
	# Hold positions for the two shots so the same units show the effect in both frames.
	for elapsed: float in [0.14, 1.38]:
		world.time = float(cast.time) + elapsed
		frame(CAST_POINT, 12.0)
		var filename := "03-frenzy-cast.png" if elapsed < 0.2 else "04-frenzy-active.png"
		if not write(await snapshot(), filename):
			return
	get_tree().quit(0)


func spawn(kind: String, at: Vector3, facing: Vector3) -> void:
	var unit = world.spawn(kind, 0, view.ground(at), "approach")
	unit.look(facing)
	staged.append(unit)


func clear_staged() -> void:
	for unit in staged:
		unit.alive = false
		unit.anim_name = "idle"
	staged.clear()


func advance(steps: int) -> void:
	for i in steps:
		view.advance_feedback(float(world.params.simulation.step))
		world.simulate()


func frame(point: Vector3, size: float) -> void:
	view.camera.set_pose(point, size)
	# Art inspection of the individual models also uses a tighter crop.
	view.camera.size = size
	view.camera.position += Vector3.UP * (view.ground(point).y - view.camera.focus.y + 0.66)
	view.refresh()


func snapshot() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func write(image: Image, name: String) -> bool:
	var path := view.screenshot_dir.path_join(name)
	if image == null or image.is_empty() or image.save_png(path) != OK:
		fail_capture("无法写入 " + path)
		return false
	print("SHOT %s · seed %d · %.3fs" % [path, world.seed_value, world.time])
	return true


func fail_capture(message: String) -> void:
	push_error("T120: " + message)
	get_tree().quit(3)
