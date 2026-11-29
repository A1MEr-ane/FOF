extends Node3D

const Land := preload("land.gd")
const Settlement := preload("settlement.gd")
const Art := preload("../units3d/unit_art.gd")
const Actor := preload("../units3d/unit_actor.gd")
const Crowd := preload("crowd.gd")

const VIEWS := [
	["01-overview", Vector3(0.0, 2.4, -0.2), 53.0, -7.0, 42.5],
	["02-mid", Vector3(0.0, 2.85, 0.15), 49.0, -9.0, 31.1],
	["03-close", Vector3(-3.35, 3.45, 4.25), 38.0, -12.0, 15.6],
	["04-cliff", Vector3(8.15, 7.10, -3.72), 38.0, 22.0, 17.4],
]
const FIGURES := [
	[true, Vector2(-4.12, 10.08), -22.0, 11],
	[false, Vector2(-5.79, 10.42), -13.0, 22],
	[false, Vector2(-2.48, 10.36), 21.0, 39],
	[false, Vector2(-1.23, 11.16), -30.0, 6],
	[false, Vector2(-3.95, -0.30), 24.0, 15],
]

@onready var _camera: Camera3D = $Camera3D
var _land := Land.new()
var _actors: Array[Actor] = []
var _ripple_clock := 0.0
var _fixed_view := false


func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_2X
	_land.build_geometry()
	Settlement.new(_land).install(self)
	_land.install(self)
	_show_view(0)
	var args := OS.get_cmdline_user_args()
	var graphical := DisplayServer.get_name() != "headless" and (
		RenderingServer.get_current_rendering_driver_name() != "dummy")
	var capture := args.has("--capture")
	var benchmark := args.has("--benchmark")
	var cpu_only := args.has("--cpu-only")
	if int(capture) + int(benchmark) + int(cpu_only) > 1:
		_fail("Choose one of --capture, --benchmark, or --cpu-only.")
		return
	if (capture or benchmark) and not graphical:
		_fail("A graphical Godot session is required.")
		return
	if benchmark or cpu_only:
		_fixed_view = true
		var seconds := _option(args, "--seconds=", "10")
		if not seconds.is_valid_int() or int(seconds) < 1 or int(seconds) > 120:
			_fail("--seconds expects an integer from 1 to 120.")
			return
		var crowd := Crowd.new()
		crowd.name = "Crowd"
		add_child(crowd)
		crowd.start(_land, int(seconds), graphical and not cpu_only)
		return
	_add_figures()
	if capture:
		_fixed_view = true
		_capture(_option(args, "--out=", "res://shots/t96"))


func _add_figures() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 92
	var material := Art.material()
	for placement: Array in FIGURES:
		var actor := Actor.new()
		var point: Vector2 = placement[1]
		var height := _land.height_at(point)
		actor.name = "StitchedGiant" if placement[0] else "Zombie%d" % _actors.size()
		actor.position = Vector3(point.x, height + 0.005, point.y)
		actor.rotation_degrees.y = placement[2]
		add_child(actor)
		actor.set_ground_height(height)
		actor.setup(placement[0], random, material)
		actor.pose_at(Art.IDLE, placement[3])
		_actors.append(actor)


func _process(delta: float) -> void:
	if not _fixed_view:
		_ripple_clock = fmod(_ripple_clock + delta, 600.0)
		_land.water_material.set_shader_parameter("ripple_clock", _ripple_clock)


func _show_view(index: int) -> void:
	var view: Array = VIEWS[index]
	var target: Vector3 = view[1]
	var pitch := deg_to_rad(view[2])
	var yaw := deg_to_rad(view[3])
	var ray := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_camera.size = view[4]
	_camera.look_at_from_position(target + ray * 75.0, target)


func _unhandled_input(event: InputEvent) -> void:
	if _fixed_view:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
			_show_view(event.physical_keycode - KEY_1)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera.size = maxf(10.0, _camera.size * 0.91)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera.size = minf(61.0, _camera.size / 0.91)


func _capture(output: String) -> void:
	var directory := ProjectSettings.globalize_path(output if output.is_absolute_path() or output.begins_with("res://") else (
		"res://" + output))
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_fail("Cannot create " + directory)
		return
	for index in VIEWS.size():
		_show_view(index)
		# Let camera transforms and the paused skeletal poses reach the viewport.
		for frame in 2:
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var filename := directory.path_join(VIEWS[index][0] + ".png")
		if image == null or image.is_empty() or image.save_png(filename) != OK:
			_fail("Cannot save " + filename)
			return
		print("T96 CAPTURE %s %s" % [filename, image.get_size()])
	get_tree().quit()


func _option(args: PackedStringArray, prefix: String, fallback: String) -> String:
	for arg in args:
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


func _fail(message: String) -> void:
	push_error("T96 sample: " + message)
	get_tree().quit(2)
