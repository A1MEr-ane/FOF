extends Node

const Scenario := preload("res://attempts/single_battle/tests/pathing_scenarios.gd")
const View := preload("res://attempts/single_battle/siege_view.gd")
const TRAIL_SECONDS := 10.0
const MID_SHOT_SECONDS := 5.0
const SAMPLE_STEPS := 3

var scenario: Scenario
var view: View
var directory: String


func start(args: Dictionary) -> void:
	directory = ProjectSettings.globalize_path(str(args.get("out", "res://shots/t112")))
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		stop_with_error("无法建立截图目录 " + directory)
		return
	get_window().size = Vector2i(1440, 900)
	scenario = Scenario.new()
	scenario.configure("P04", "海滩向城门推进", TRAIL_SECONDS, args, Scenario.MAP_FIXTURE)
	scenario.make_world({"structures": {"gate_auto_open": false, "gate_hp": 500}})
	var guard = scenario.add("shield", 1, scenario.zone_center("keep"), "keep")
	guard.speed = 0.0
	guard.hp = 1000.0
	var world = scenario.w
	world.fire = float(Scenario.BEACH_UNITS) * world.phase_b.cost("ghost")
	var trails: Array[PackedVector3Array] = []
	for i in Scenario.BEACH_UNITS:
		if not world.deploy(Scenario.beach_position(i), "ghost", "main"):
			stop_with_error("海滩夹具部署失败，单位编号 %d" % i)
			return
		trails.append(PackedVector3Array([world.units.back().nav_pos]))

	view = View.new()
	add_child(view)
	world.view = view
	view.setup(world)
	var camera := view.camera
	camera.rotation = Vector3(-PI * 0.5, 0, 0)
	camera.update_bounds()
	camera.set_pose(camera.focus, camera.full_size)

	while world.time < TRAIL_SECONDS:
		world.simulate()
		if world.step_number % SAMPLE_STEPS == 0:
			for i in trails.size():
				trails[i].append(world.sides[0].units[i].nav_pos)
		if is_equal_approx(world.time, MID_SHOT_SECONDS):
			if not await save("01-deployed-5s.png"):
				return

	var overlay := CanvasLayer.new()
	add_child(overlay)
	for i in trails.size():
		var points := PackedVector2Array()
		for p in trails[i]:
			points.append(camera.unproject_position(view.field.display_position(p)))
		var trace := Line2D.new()
		trace.points = points
		trace.width = 1.6
		trace.default_color = Color.from_hsv(0.37 + 0.25 * float(i) / float(trails.size()), 0.45, 1.0, 0.8)
		trace.antialiased = true
		overlay.add_child(trace)
	if await save("02-trails-10s.png"):
		get_tree().quit()


func save(filename: String) -> bool:
	view.refresh()
	await RenderingServer.frame_post_draw
	var path := directory.path_join(filename)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		stop_with_error("无法保存 " + path)
		return false
	print("SHOT %s · %.3f s" % [path, scenario.w.time])
	return true


func stop_with_error(message: String) -> void:
	push_error("T112 " + message)
	get_tree().quit(3)


func _exit_tree() -> void:
	if scenario != null:
		scenario.dispose()
