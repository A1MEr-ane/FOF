extends Node3D

const Land := preload("../map_style/land.gd")
const Settlement := preload("../map_style/settlement.gd")
const Art := preload("unit_art.gd")
const Actor := preload("unit_actor.gd")
const CAPTURE_DIR := "res://shots/t101"
const PAVER_TOP := 0.028 + 0.085
const VIEWS := [
	[Vector3(0.0, 2.4, -0.2), 53.0, -7.0, 42.5],
	[Vector3(-0.5, 4.55, 2.55), 45.0, -9.0, 16.0],
	[Vector3(2.14, 4.35, 3.85), 35.0, -12.0, 5.65],
	[Vector3(-3.40, 4.44, 2.94), 36.0, 4.0, 5.65],
]
const FIGURES := [
	[false, Vector2(1.15, 3.89), -14.0, 16, 0.0],
	[true, Vector2(3.17, 3.84), 10.0, 33, 0.0],
	[false, Vector2(-4.34, 2.95), -14.0, 16, PAVER_TOP],
	[true, Vector2(-2.55, 2.94), 10.0, 33, PAVER_TOP],
]

@onready var _camera: Camera3D = $Camera3D
var _land := Land.new()
var _actors: Array[Actor] = []


func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_2X
	_land.build_geometry()
	Settlement.new(_land).install(self)
	_land.install(self)
	var random := RandomNumberGenerator.new()
	random.seed = 91
	var material := Art.material()
	for placement: Array in FIGURES:
		var actor := Actor.new()
		var point: Vector2 = placement[1]
		var height := _land.height_at(point) + float(placement[4])
		actor.position = Vector3(point.x, height + 0.005, point.y)
		actor.rotation_degrees.y = placement[2]
		add_child(actor)
		actor.set_ground_height(height)
		actor.setup(placement[0], random, material)
		actor.pose_at(Art.IDLE, placement[3])
		_actors.append(actor)
	_view(0)
	var args := OS.get_cmdline_user_args()
	if args.has("--capture"):
		if DisplayServer.get_name() == "headless":
			_fail("Capture requires a graphical Godot session.")
			return
		var before_path := ""
		for arg in args:
			if arg.begins_with("--before-giant="):
				before_path = arg.trim_prefix("--before-giant=")
		_capture(before_path)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
			_view(event.physical_keycode - KEY_1)


func _view(index: int) -> void:
	var settings: Array = VIEWS[index]
	_aim(settings[0], settings[1], settings[2], settings[3])


func _aim(target: Vector3, pitch_degrees: float, yaw_degrees: float, size: float) -> void:
	var pitch := deg_to_rad(pitch_degrees)
	var yaw := deg_to_rad(yaw_degrees)
	var ray := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_camera.size = size
	_camera.look_at_from_position(target + ray * 75.0, target)


func _capture(before_path: String) -> void:
	var directory := ProjectSettings.globalize_path(CAPTURE_DIR)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_fail("Cannot create " + directory)
		return
	for index in [0, 1]:
		_view(index)
		var filename: String = ["03-overview.png", "02-mid.png"][index]
		if not _save(await _snapshot(), directory.path_join(filename)):
			return
	_view(2)
	var grass := await _snapshot()
	_view(3)
	var stone := await _snapshot()
	if not _save(_side_by_side(grass, stone), directory.path_join("01-close.png")):
		return
	if not FileAccess.file_exists(before_path):
		_fail("Pass the original giant scene as --before-giant=/absolute/path/stitched_giant.scn.")
		return
	var before_scene := load(before_path) as PackedScene
	if before_scene == null:
		_fail("Cannot load " + before_path)
		return
	var original := before_scene.instantiate()
	var old_figure := Art.figure(original)
	var giant := _actors[3]
	var figure := Art.figure(giant)
	_aim(giant.position + Vector3.UP * 2.16, 39.0, 5.0, 1.80)
	var after := await _snapshot()
	figure.mesh = old_figure.mesh
	figure.skin = old_figure.skin
	original.free()
	var before := await _snapshot()
	if _save(_side_by_side(before, after), directory.path_join("04-giant-head.png")):
		get_tree().quit()


func _snapshot() -> Image:
	for frame in 2:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _side_by_side(left: Image, right: Image) -> Image:
	if left == null or left.is_empty() or right == null or right.is_empty():
		return null
	var half_width := left.get_width() >> 1
	var crop := Rect2i(half_width >> 1, 0, half_width, left.get_height())
	var sheet := Image.create_empty(half_width * 2, crop.size.y, false, left.get_format())
	sheet.blit_rect(left, crop, Vector2i.ZERO)
	sheet.blit_rect(right, crop, Vector2i(half_width, 0))
	return sheet


func _save(image: Image, path: String) -> bool:
	if image == null or image.is_empty() or image.save_png(path) != OK:
		_fail("Cannot save " + path)
		return false
	print("T101 CAPTURE %s %s" % [path, image.get_size()])
	return true


func _fail(message: String) -> void:
	push_error("T101 moonlit showcase: " + message)
	get_tree().quit(2)
