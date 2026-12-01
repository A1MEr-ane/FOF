extends SceneTree

const Entry := preload("../hud/demo_entry.gd")
const View := preload("../siege_view.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1280, 720)
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	if path != "res://attempts/single_battle/main.tscn" or change_scene_to_file(path) != OK:
		printerr("T135 FAIL: the project must open the single-battle scene")
		quit(1)
		return
	await scene_changed
	var world := current_scene as Entry
	world.set_process(false)
	if not world.terrain.lighthouse or world.strategy != "manual":
		printerr("T135 FAIL: the default map must support manual play on Lighthouse")
		quit(1)
		return
	var view := attach_view(world)
	check(view.hud.briefing.visible and not view.end_panel.visible, "opening instructions are visible")
	check(view.fire_bar.capacity == 200.0 and view.clock_label.text == "05:00", "the HUD shows the fire cap and five-minute night")

	key(KEY_4)
	var beach: Vector3 = world.terrain.vec(world.params.strategies.deploy_points.main)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = view.camera.unproject_position(view.ground(beach))
	root.push_input(click)
	world.simulate()
	click.pressed = false
	root.push_input(click)
	check(world.spawned[0] == 1 and world.sides[0].units[0].kind == "lich" and not world.manual_deploy_held,
		"key 4, a beach click and release deploy exactly one lich")

	world.time = float(world.params.simulation.night_seconds)
	world.resolve_outcome()
	view.refresh()
	check(world.finished and view.result_label.text.contains("破晓已至"), "dawn settles the battle as a loss")
	check_result(view)
	var previous_id := world.get_instance_id()
	key(KEY_R)
	await process_frame
	if current_scene == null:
		await scene_changed
	if current_scene.get_instance_id() == previous_id:
		printerr("T135 FAIL: R did not reload the battle scene")
		quit(1)
		return
	world = current_scene as Entry
	world.set_process(false)
	view = attach_view(world)
	check(world.terrain.lighthouse and world.time == 0.0 and world.spawned[0] == 0
		and world.fire == float(world.params.economy.initial) and view.hud.briefing.visible and not view.end_panel.visible,
		"R restores the Lighthouse opening state and hides the result")

	# Stage control of the courtyard to exercise the normal capture timer and result UI.
	for defender in world.sides[1].units:
		defender.die(null)
	var attacker = world.spawn("ghost", 0, world.zone_point("keep"), "keep")
	attacker.speed = 0.0
	var step := float(world.params.simulation.step)
	for tick in ceili(float(world.params.capture.seconds) / step):
		world.simulate()
	view.refresh()
	check(world.finished and world.victory_method == "summit_capture" and view.result_label.text.contains("岬顶已攻占"),
		"capturing the courtyard settles the battle as a win")
	check_result(view)
	print("T135 DEMO FLOW: %d failures" % failures)
	quit(0 if failures == 0 else 1)


func attach_view(world: Entry) -> View:
	var view := View.new()
	world.view = view
	world.add_child(view)
	view.setup(world)
	world.setup_demo_hud()
	return view


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event)


func check_result(view: View) -> void:
	check(view.end_panel.visible and not view.hud.briefing.visible and not view.can_play() and not view.escape_button.visible,
		"the Lighthouse result hides the briefing and ends deployment directly")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("T135 FAIL: " + message)
