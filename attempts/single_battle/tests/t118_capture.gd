extends Node
## Fixed camera and simulation times for the T118 visual acceptance shots.
const Fixture := preload("t118_scenarios.gd")
const View := preload("../siege_view.gd")
const DISSOLVE_A := "01-undead-dissolve-a.png"
const DISSOLVE_B := "01-undead-dissolve-b.png"

var view: View
var world
var dt: float


func run(battle_view: View) -> void:
	view = battle_view
	world = view.main
	dt = float(world.params.simulation.step)
	if view.feedback == null or view.units3d == null:
		fail_capture("需要启用 3D 模型与战斗反馈")
		return
	world.bot = null
	var focus := view.ground(Fixture.MELEE_POINT)
	var undead = world.spawn("giant", 0, focus, "approach")
	undead.look(Vector3.LEFT)
	undead.die(null)
	view.camera.set_pose(focus, view.camera.closest_size)
	advance_until(0.61)
	if not await save_shot(DISSOLVE_A):
		return
	advance_until(1.12)
	if not await save_shot(DISSOLVE_B):
		return

	# Use the gate approach and opposing ranks from the crowd regression fixture.
	focus = view.ground(Vector3(46, 0, 51.5))
	view.camera.set_pose(focus, view.camera.closest_size)
	world.director.next_think = INF
	for i in 30:
		var x := (i % 10 - 4.5) * 0.56
		var row := floorf(i / 10.0) * 0.57
		var north := focus + Vector3(x, 0, -0.55 - row)
		var south := focus + Vector3(x, 0, 0.55 + row)
		var guard = world.spawn("shield", 1, north, "approach")
		guard.anchor = focus + Vector3.BACK * 2.0
		guard.hp = 1.5
		var kind := "giant" if i % 11 == 0 else "lich" if i % 7 == 0 else "ghost"
		world.spawn(kind, 0, south, "approach")
	var deadline: float = world.time + 16.0
	var clustered := 0
	while world.time < deadline and clustered < 5:
		advance_until(world.time + dt)
		clustered = 0
		for stain in view.blood.visible_stains:
			clustered += int(stain.pose.origin.distance_squared_to(focus) < 16.0)
	if clustered < 5:
		fail_capture("混战取景没有记录至少五处血迹")
		return
	advance_until(world.time + 1.1)
	if not await save_shot("02-blood.png"):
		return

	var wall := view.ground(Fixture.WALL_POINT)
	for offset: float in [-0.54, 0.0, 0.54]:
		var unit = world.spawn("ghost", 0, wall + Vector3.RIGHT * offset, "barracks")
		unit.look(Vector3.BACK)
	view.camera.set_pose(wall, view.camera.closest_size)
	view.refresh()
	view.occlusion.clock += 0.20
	view.refresh()
	var faded := false
	for blocker in view.occlusion.blockers:
		if blocker.mesh.name == Fixture.WALL_NAME:
			faded = blocker.opacity <= 0.4
	if not faded:
		fail_capture("目标墙段没有变透明")
		return
	if await save_shot("03-occlusion.png"):
		get_tree().quit(0)


func advance_until(target: float) -> void:
	while world.time + 0.000001 < target and not world.finished:
		view.advance_feedback(dt)
		view.occlusion.clock += dt
		world.simulate()
		view.refresh()
	if world.finished:
		fail_capture("截图夹具提前结束")


func save_shot(name: String) -> bool:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := view.screenshot_dir.path_join(name)
	if image == null or image.is_empty() or image.save_png(path) != OK:
		fail_capture("无法写入 " + path)
		return false
	print("SHOT " + path)
	return true


func fail_capture(message: String) -> void:
	push_error("T118: " + message)
	get_tree().quit(3)
