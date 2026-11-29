extends Node3D

const Art := preload("unit_art.gd")
const Actor := preload("unit_actor.gd")
const CAPTURE_DIR := "res://shots/t92"
const NIGHT_TIME := 0.38
const FOCUS := Vector3(28.0, 1.28, 39.25)
const STAGES := [[&"idle", &"idle", 1.15], [&"walk", &"walk", 2.30],
	[&"attack", &"wall_slam", 1.14], [&"hit", &"hit", 1.12]]

@onready var _terrain: Node3D = $GreyTide
@onready var _camera: Camera3D = $Camera3D
var _zombie := Actor.new()
var _giant := Actor.new()
var _material := Art.material()
var _view := 1
var _yaw := 27.0
var _stage := 1
var _remaining := 2.3
var _automatic := true
var _darkest := false
var _event_counts := {}


func _ready() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 91
	_add_actor(_zombie, false, Vector3(26.60, 0.0, 39.55), -14, random, _material)
	_add_actor(_giant, true, Vector3(29.14, 0.0, 39.08), 10, random, _material)
	_set_night(false)
	_set_view(_view)
	var args := OS.get_cmdline_user_args()
	if args.has("--capture"):
		if DisplayServer.get_name() == "headless":
			_fail("Capture requires a graphical Godot session.")
			return
		_capture()
	elif args.has("--smoke"):
		_smoke()


func _add_actor(actor: Actor, giant: bool, at: Vector3, yaw: float,
		random: RandomNumberGenerator, material: ShaderMaterial) -> void:
	actor.name = "StitchedGiant" if giant else "Zombie"
	at.y = _terrain.height_at(at) + 0.005
	actor.position = at
	actor.rotation_degrees.y = yaw
	add_child(actor)
	actor.set_ground_height(at.y - 0.005)
	actor.setup(giant, random, material)
	actor.clip_event.connect(_on_event.bind(giant))


func _set_view(view: int) -> void:
	_view = view
	if view == 0:
		_terrain.apply_camera(_camera, "overview")
		return
	_terrain.apply_camera(_camera, "coast")
	var pitch := deg_to_rad(39.0 if view == 1 else 27.0)
	var yaw := deg_to_rad(_yaw)
	var direction := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_camera.size = 16.0 if view == 1 else 5.5
	_camera.look_at_from_position(FOCUS + direction * 35.0, FOCUS)


func _process(delta: float) -> void:
	if not _automatic:
		return
	_remaining -= delta
	if _remaining <= 0.0:
		_stage = (_stage + 1) % STAGES.size()
		var stage: Array = STAGES[_stage]
		_zombie.play(stage[0])
		_giant.play(stage[1])
		_remaining = stage[2]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_1, KEY_2, KEY_3: _set_view(event.physical_keycode - KEY_1)
		KEY_Q:
			_yaw -= 18.0
			_set_view(_view)
		KEY_E:
			_yaw += 18.0
			_set_view(_view)
		KEY_I: _manual(&"idle", &"idle")
		KEY_W: _manual(&"walk", &"walk")
		KEY_A: _manual(&"attack", &"attack")
		KEY_S: _manual(&"idle", &"wall_slam")
		KEY_H: _manual(&"hit", &"hit")
		KEY_X: _manual(&"death", &"death")
		KEY_N: _set_night(not _darkest)
		KEY_SPACE: _automatic = true


func _set_night(darkest: bool) -> void:
	_darkest = darkest
	_terrain.set_time(NIGHT_TIME if darkest else 0.28)
	_material.set_shader_parameter("sky_shade", null if darkest else Vector3(0.68, 0.70, 0.77))
	_material.set_shader_parameter("moon_white", null if darkest else Vector3(1.10, 1.07, 1.01))


func _manual(zombie_clip: StringName, giant_clip: StringName) -> void:
	_automatic = false
	_zombie.play(zombie_clip)
	_giant.play(giant_clip)


func _capture() -> void:
	_automatic = false
	_terrain.set_process(false)
	var directory := ProjectSettings.globalize_path(CAPTURE_DIR)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_fail("Cannot create " + directory)
		return
	for index in range(3):
		_set_view(index)
		_zombie.pose_at(Art.IDLE, 16)
		_giant.pose_at(Art.IDLE, 33)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var screenshot := get_viewport().get_texture().get_image()
		if not _save(screenshot, directory.path_join(["01-overview.png", "02-mid.png", "03-close.png"][index])):
			return
	_set_view(2)
	var tile := Vector2i(240, 160)
	var sheet := Image.create_empty(tile.x * 10, tile.y * 6, false, Image.FORMAT_RGB8)
	for frame in range(60):
		_zombie.pose_at(&"attack", frame)
		_giant.pose_at(&"wall_slam", frame)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var viewport := get_viewport().get_texture().get_image()
		if viewport == null or viewport.is_empty():
			_fail("No viewport image for frame %d." % frame)
			return
		var extent := Vector2i(viewport.get_height(), roundi(viewport.get_height() * 2.0 / 3.0))
		if extent.x > viewport.get_width():
			extent.x = viewport.get_width()
			extent.y = roundi(extent.x * 2.0 / 3.0)
		var crop := viewport.get_region(Rect2i((viewport.get_size() - extent) / 2, extent))
		crop.convert(Image.FORMAT_RGB8)
		crop.resize(tile.x, tile.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(crop, Rect2i(Vector2i.ZERO, tile), Vector2i(frame % 10, frame / 10) * tile)
	if not _save(sheet, directory.path_join("04-actions-60fps.png")):
		return
	_set_view(1)
	_set_night(true)
	_zombie.pose_at(Art.IDLE, 16)
	_giant.pose_at(Art.IDLE, 33)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var night := get_viewport().get_texture().get_image()
	if _save(night, directory.path_join("05-night.png")):
		get_tree().quit()


func _save(image: Image, path: String) -> bool:
	if image == null or image.is_empty() or image.save_png(path) != OK:
		_fail("Cannot save " + path)
		return false
	print("T92 CAPTURE %s %s" % [path, image.get_size()])
	return true


func _on_event(clip: StringName, event: StringName, giant: bool) -> void:
	var key := "%s/%s/%s" % ["G" if giant else "Z", clip, event]
	_event_counts[key] = int(_event_counts.get(key, 0)) + 1


func _smoke() -> void:
	await get_tree().create_timer(5.5).timeout
	_manual(&"death", &"death")
	await get_tree().create_timer(1.18).timeout
	var required := ["G/walk/step_l", "G/walk/step_r", "Z/attack/impact", "G/wall_slam/impact",
		"Z/hit/recoil", "G/hit/recoil", "Z/death/ground_contact", "G/death/ground_contact"]
	for key: String in required:
		if int(_event_counts.get(key, 0)) < 1:
			_fail("Missing event " + key)
			return
	print("T92 SHOWCASE " + JSON.stringify(_event_counts))
	get_tree().quit()


func _fail(message: String) -> void:
	push_error("T92 showcase: " + message)
	get_tree().quit(2)
