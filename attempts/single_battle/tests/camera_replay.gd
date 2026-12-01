extends SceneTree
## Play the same fixed-step battle with the actual view plus camera gestures.
const Battle := preload("res://attempts/single_battle/main.tscn")
const View := preload("res://attempts/single_battle/siege_view.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280, 720)
	var world = Battle.instantiate()
	world.args.map = "greytide"
	root.add_child(world)
	world.set_process(false)
	var view := View.new()
	world.add_child(view)
	view.setup(world)
	var camera := view.camera
	var zoomed := false
	var panned := false
	var center := root.get_visible_rect().get_center()
	var limit := ceili(float(world.params.simulation.night_seconds) / float(world.params.simulation.step)) + 3000
	for step in limit:
		var cycle := step % 240
		if cycle in [10, 160]:
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP if cycle == 10 else MOUSE_BUTTON_WHEEL_DOWN
			wheel.pressed = true
			wheel.factor = 5.0
			wheel.position = center + Vector2(65, 42)
			view._unhandled_input(wheel)
		if cycle == 70:
			var drag := InputEventMouseButton.new()
			drag.button_index = MOUSE_BUTTON_MIDDLE
			drag.pressed = true
			drag.position = center
			view._unhandled_input(drag)
			var motion := InputEventMouseMotion.new()
			motion.relative = Vector2(105, -57)
			motion.position = center + motion.relative
			var before := camera.target_focus
			view._input(motion)
			panned = panned or before != camera.target_focus
			drag.pressed = false
			view._input(drag)
		camera.advance(1.0 / 60.0)
		zoomed = zoomed or camera.size < camera.full_size - 1.0
		world.simulate()
		if step % 24 == 0:
			view.refresh()
		if world.finished:
			break
	if not world.finished or not zoomed or not panned:
		push_error("The replay must finish and exercise both camera motions")
		quit(1)
	else:
		print("T90 CAMERA REPLAY: zoomed and panned")
		print("SINGLE_BATTLE " + JSON.stringify(world.result()))
		quit()
	world.free()
