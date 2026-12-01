extends Node3D

const Land := preload("../map_style/land.gd")
const Settlement := preload("../map_style/settlement.gd")
const Actor := preload("unit_actor.gd")
const Art := preload("unit_art.gd")
const Catalog := preload("unit_catalog.gd")
const FX := preload("entrance_fx.gd")
const CAPTURE_DIR := "res://shots/t104"
const T123_CAPTURE_DIR := "res://shots/t123"
const TILE := Vector2i(288, 216)
const YAW := [-22.0, -16.0, -29.0, 18.0, 16.0, -38.0, -48.0, -26.0]
const PIKE_FRAMES := {
	&"idle": [0, 15, 30, 45, 59],
	&"walk": [0, 13, 30, 43, 59],
	&"brace": [0, 9, 18, 28, 36],
	&"attack": [0, 25, 29, 43, 59],
}
const ZOMBIE_LABELS := ["Tall / broken arm", "Stocky / exposed ribs", "Hunched / tilted head"]
const ACTION_FRAMES := {
	&"idle": [0, 15, 30, 45, 59],
	&"walk": [0, 13, 30, 43, 59],
	&"stealth_walk": [0, 13, 30, 43, 59],
	&"attack": [0, 22, 29, 43, 59],
	&"cast": [0, 25, 30, 45, 59],
	&"shoot": [10, 18, 31, 35, 45],
	&"block": [0, 10, 15, 29, 49],
	&"charge": [0, 12, 20, 24, 43],
	&"hit": [0, 3, 7, 17, 32],
	&"death": [0, 8, 23, 40, 59],
}
const SPAWN_ROWS := [
	[&"zombie", 0, [0, 4, 9, 14, 17, 21, 24]],
	[&"zombie", 1, [0, 6, 11, 14, 17, 22, 24]],
	[&"zombie", 2, [0, 5, 10, 14, 17, 21, 24]],
	[&"stitched_giant", 0, [0, 10, 20, 31, 44, 52, 60]],
	[&"shadow_assassin", 0, [0, 3, 6, 9, 12, 15, 18]],
	[&"lich", 0, [0, 5, 10, 16, 23, 29, 36]],
]

@onready var _camera: Camera3D = $Camera3D
var _land := Land.new()
var _random := RandomNumberGenerator.new()
var _line := Node3D.new()
var _mixed := Node3D.new()
var _names := CanvasLayer.new()
var _stage: SubViewport
var _stage_root: Node3D
var _stage_camera: Camera3D
var _tile_label: Label
var _directory: String
var _spawns: Node3D


func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_2X
	_random.seed = 104
	_land.build_geometry()
	Settlement.new(_land).install(self)
	_land.install(self)
	add_child(_line)
	add_child(_mixed)
	add_child(_names)
	for index in Catalog.KINDS.size():
		var point := Vector2((index - 3.5) * 2.55, 7.45)
		var kind := Catalog.KINDS[index]
		var actor := _place(_line, kind, point, YAW[index])
		actor.pose_at(Art.IDLE, index * 5)
		var label := _label(_names)
		label.text = String(kind).replace("_", " ").capitalize()
		label.custom_minimum_size.x = 150
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for index in 16:
		var kind := Catalog.KINDS[(index * 3) % Catalog.KINDS.size()]
		if kind == &"zombie":
			@warning_ignore("integer_division")
			kind = Catalog.ZOMBIE_VARIANTS[index / 8]
		var row := floori(index / 8.0)
		var point := Vector2((index % 8 - 3.5) * 2.55 + row * 0.58, 6.40 + row * 2.25)
		var actor := _place(_mixed, kind, point, YAW[index % YAW.size()] + row * 34.0)
		var clip := Catalog.action(kind) if index % 3 == 1 else Art.WALK
		var frame := int(Catalog.spec(kind).clips[clip].events.get("impact", 27)) if clip != Art.WALK else index * 3
		actor.pose_at(clip, frame)
	_view(0)
	var args := OS.get_cmdline_user_args()
	if args.has("--capture") or args.has("--capture-t123"):
		if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_driver_name() == "dummy":
			_fail("Capture requires graphical Godot.")
			return
		if args.has("--capture-t123"):
			var before := ""
			for arg in args:
				if arg.begins_with("--before-cavalry="):
					before = arg.trim_prefix("--before-cavalry=")
			_capture_t123(before)
		else:
			_capture()
	elif args.has("--smoke"):
		_smoke()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_3:
			_view(event.physical_keycode - KEY_1)
		elif event.physical_keycode == KEY_4:
			_play_spawns()


func _view(index: int) -> void:
	if is_instance_valid(_spawns):
		_spawns.queue_free()
		_spawns = null
	_line.visible = index == 0
	_names.visible = _line.visible
	_mixed.visible = index != 0
	match index:
		0:
			_aim(_camera, Vector3(0, 1.15, 7.35), 31.0, 0.0, 21.0)
			_position_labels()
		1: _aim(_camera, Vector3(0, 2.25, 5.3), 43.0, -6.0, 16.0 * 16.0 / 9.0)
		2: _aim(_camera, Vector3(0, 2.4, -0.2), 53.0, -7.0, 42.5 * 16.0 / 9.0)


func _position_labels() -> void:
	for index in _line.get_child_count():
		var actor := _line.get_child(index) as Node3D
		var label := _names.get_child(index) as Label
		var anchor := _camera.unproject_position(actor.global_position + Vector3.BACK * 1.13)
		label.position = anchor - Vector2(label.custom_minimum_size.x * 0.5, 0.0)


func _place(group: Node3D, kind: StringName, point: Vector2, yaw: float) -> Actor:
	var ground := _land.height_at(point)
	return _actor(group, kind, Vector3(point.x, ground, point.y), yaw)


func _actor(group: Node3D, kind: StringName, point: Vector3, yaw: float) -> Actor:
	var actor := Actor.new()
	actor.position = point + Vector3.UP * 0.005
	actor.rotation_degrees.y = yaw
	group.add_child(actor)
	actor.set_ground_height(point.y)
	actor.setup_kind(kind, _random)
	return actor


func _play_spawns() -> void:
	_view(0)
	_line.hide()
	_names.hide()
	_spawns = Node3D.new()
	add_child(_spawns)
	for index in 4:
		var kind := Catalog.KINDS[index]
		_spawn_one(_spawns, kind, Vector2((index - 1.2) * 3.25, 7.5), YAW[index], -1, index * 0.13)
	for index in 3:
		_spawn_one(_spawns, &"zombie", Vector2(-7.35 + index * 1.3, 8.65), -19.0, index, _random.randf_range(0.04, 0.16))


func _spawn_one(group: Node3D, kind: StringName, point: Vector2, yaw: float, variant: int, delay: float) -> void:
	await get_tree().create_timer(delay, false).timeout
	if not is_instance_valid(group) or group.is_queued_for_deletion():
		return
	var recipe := Catalog.ZOMBIE_VARIANTS[variant] if kind == &"zombie" and variant >= 0 else kind
	var actor := _place(group, recipe, point, yaw)
	actor.play_spawn(variant)
	FX.play(group, kind, Vector3(point.x, _land.height_at(point), point.y), variant)
	await get_tree().create_timer(FX.duration(kind), false).timeout
	if is_instance_valid(actor):
		var next := &"stealth_walk" if kind == &"shadow_assassin" else Art.IDLE
		actor.play(next, 0.0, 0.08)


func _aim(camera: Camera3D, target: Vector3, pitch_degrees: float, yaw_degrees: float, size: float) -> void:
	var pitch := deg_to_rad(pitch_degrees)
	var yaw := deg_to_rad(yaw_degrees)
	var ray := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.size = size
	camera.look_at_from_position(target + ray * 50.0, target)


func _capture() -> void:
	_directory = ProjectSettings.globalize_path(CAPTURE_DIR)
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		_fail("Cannot create " + _directory)
		return
	var filenames := ["01-lineup.png", "02-mid.png", "03-overview.png"]
	for index in filenames.size():
		_view(index)
		if not _save(await _snapshot(get_viewport()), filenames[index]):
			return
	_make_stage()
	for kind in Catalog.KINDS.slice(2):
		if not _save(await _action_sheet(kind), "04-actions-%s.png" % kind):
			return
	if _save(await _spawn_sheet(), "05-spawn.png"):
		get_tree().quit()


func _capture_t123(before_path: String) -> void:
	if before_path.is_empty() or not ResourceLoader.exists(before_path, "PackedScene"):
		_fail("--before-cavalry must point to the original cavalry SCN.")
		return
	var before := load(before_path) as PackedScene
	_directory = ProjectSettings.globalize_path(T123_CAPTURE_DIR)
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		_fail("Cannot create " + _directory)
		return
	if not _save(await _snapshot(get_viewport()), "01-lineup.png"):
		return
	_make_stage()
	if not _save(await _action_sheet(&"pikeman"), "02-pikeman-actions.png"):
		return
	if not _save(await _cavalry_sheet(before), "03-cavalry.png"):
		return
	if not _save(await _zombie_sheet(), "04-zombies.png"):
		return
	_stage.size = Vector2i(1280, 720)
	_aim(_stage_camera, Vector3(0, 0.74, 0), 34.0, -7.0, 7.0)
	_tile_label.text = ""
	_zombie_crowd()
	if _save(await _snapshot(_stage), "05-zombies-mixed.png"):
		get_tree().quit()


func _make_stage() -> void:
	_stage = SubViewport.new()
	_stage.own_world_3d = true
	_stage.size = TILE
	_stage.msaa_3d = Viewport.MSAA_2X
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_stage)
	_stage_root = Node3D.new()
	_stage.add_child(_stage_root)
	_stage_camera = Camera3D.new()
	_stage_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_stage_root.add_child(_stage_camera)
	_stage_camera.make_current()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#405858")
	var plane := PlaneMesh.new()
	plane.size = Vector2(20.0, 20.0)
	plane.material = material
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = plane
	_stage_root.add_child(floor_mesh)
	var text := CanvasLayer.new()
	_stage.add_child(text)
	_tile_label = _label(text)
	_tile_label.position = Vector2(10.0, 7.0)


func _action_sheet(kind: StringName) -> Image:
	var pike := kind == &"pikeman"
	var actor := _actor(_stage_root, kind, Vector3.ZERO,
		-64.0 if pike else (-49.0 if kind == &"archer" or kind == &"cavalry" else -26.0))
	var spec := Catalog.spec(kind)
	var poses := PIKE_FRAMES if pike else ACTION_FRAMES
	var clips: Array = poses.keys().filter(func(name: StringName) -> bool: return spec.clips.has(name))
	var size := 4.20 if pike or kind == &"cavalry" else 3.03
	var center := Vector3(-0.34, 1.28, 0.0) if pike else Vector3(0.0, spec.height * 0.41, 0.0)
	_aim(_stage_camera, center, 22.0 if pike else 29.0, 0.0, size)
	var sheet := Image.create_empty(TILE.x * 5, TILE.y * clips.size(), false, Image.FORMAT_RGBA8)
	for row in clips.size():
		var clip := StringName(clips[row])
		var frames: Array = poses[clip]
		if clip == &"attack":
			var events: Dictionary = spec.clips[clip].events
			frames = [0, events.windup, events.impact, 43, 59]
		for column in frames.size():
			var frame: int = frames[column]
			actor.pose_at(clip, frame)
			_tile_label.text = "%s  /  %02df" % [clip, frame]
			_blit(sheet, await _snapshot(_stage), column, row)
	actor.queue_free()
	return sheet


func _cavalry_sheet(before: PackedScene) -> Image:
	var sheet := Image.create_empty(TILE.x * 2, TILE.y * 2, false, Image.FORMAT_RGBA8)
	_aim(_stage_camera, Vector3(0, 1.28, 0), 22.0, 0.0, 3.7)
	var recipes := [before, Catalog.scene(&"cavalry")]
	var spec := Catalog.spec(&"cavalry")
	for column in recipes.size():
		var horse := recipes[column].instantiate() as Node3D
		_stage_root.add_child(horse)
		horse.rotation_degrees.y = -74.0
		var figure := Art.figure(horse)
		figure.material_override = Art.material(null, Catalog.GUARD_RIM)
		figure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mark := MeshInstance3D.new()
		mark.mesh = Art.shadow_mesh(false)
		(mark.mesh as QuadMesh).size = Catalog.shadow_size(&"cavalry")
		mark.position.y = Art.SHADOW_LIFT
		horse.add_child(mark)
		var player := horse.get_node("AnimationPlayer") as AnimationPlayer
		for row in 2:
			var clip := Art.IDLE if row == 0 else &"charge"
			var frame: int = 0 if row == 0 else spec.clips.charge.events.impact
			player.play(clip)
			player.seek(frame / float(spec.fps), true)
			player.pause()
			_tile_label.text = "%s  /  %s %02df" % ["Before" if column == 0 else "After", clip, frame]
			_blit(sheet, await _snapshot(_stage), column, row)
		horse.free()
	return sheet


func _zombie_sheet() -> Image:
	var sheet := Image.create_empty(TILE.x * 3, TILE.y, false, Image.FORMAT_RGBA8)
	_aim(_stage_camera, Vector3(0, 0.82, 0), 18.0, 0.0, 2.08)
	for index in Catalog.ZOMBIE_VARIANTS.size():
		var actor := _actor(_stage_root, Catalog.ZOMBIE_VARIANTS[index], Vector3.ZERO, -22.0)
		actor.pose_at(Art.IDLE, 0)
		_tile_label.text = ZOMBIE_LABELS[index]
		_blit(sheet, await _snapshot(_stage), index, 0)
		actor.free()
	return sheet


func _zombie_crowd() -> void:
	for index in 20:
		@warning_ignore("integer_division")
		var row := index / 5
		var point := Vector3((index % 5 - 2) * 1.76 + (row % 2 - 0.5) * 0.64, 0.0, (row - 1.5) * 1.36)
		var kind := Catalog.ZOMBIE_VARIANTS[index % Catalog.ZOMBIE_VARIANTS.size()]
		var actor := _actor(_stage_root, kind, point, _random.randf_range(-39.0, 22.0))
		actor.pose_at(Art.WALK, index * 17 % 60)


func _spawn_sheet() -> Image:
	var sheet := Image.create_empty(TILE.x * 7, TILE.y * SPAWN_ROWS.size(), false, Image.FORMAT_RGBA8)
	var group := _stage_root
	_aim(_stage_camera, Vector3(0.0, 0.99, 0.0), 32.0, 0.0, 3.85)
	for row in SPAWN_ROWS.size():
		var kind: StringName = SPAWN_ROWS[row][0]
		var variant: int = SPAWN_ROWS[row][1]
		var frames: Array = SPAWN_ROWS[row][2]
		var spec := Catalog.spec(kind)
		var clip := Catalog.spawn_clip(kind, variant)
		var recipe := Catalog.ZOMBIE_VARIANTS[variant] if kind == &"zombie" else kind
		var actor := _actor(group, recipe, Vector3.ZERO, -19.0)
		var fx := FX.make_preview(group, kind, Vector3.ZERO, variant)
		for column in frames.size():
			var frame: int = frames[column]
			actor.pose_at(clip, frame)
			fx.sample_at(frame / float(spec.fps))
			var label := "%s %d" % [kind, variant + 1] if kind == &"zombie" else String(kind)
			_tile_label.text = "%s  /  %02df" % [label, frame]
			_blit(sheet, await _snapshot(_stage), column, row)
		actor.queue_free()
		fx.queue_free()
	return sheet


func _label(parent: Node) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color("#f5eddc"))
	label.add_theme_color_override("font_outline_color", Color("#242237"))
	label.add_theme_constant_override("outline_size", 5)
	parent.add_child(label)
	return label


func _snapshot(viewport: Viewport) -> Image:
	for frame in 2:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _blit(sheet: Image, tile: Image, column: int, row: int) -> void:
	tile.convert(Image.FORMAT_RGBA8)
	sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, TILE), Vector2i(column, row) * TILE)


func _save(image: Image, filename: String) -> bool:
	var path := _directory.path_join(filename)
	if image == null or image.is_empty() or image.save_png(path) != OK:
		_fail("Cannot save " + path)
		return false
	print("T104 CAPTURE %s %s" % [path, image.get_size()])
	return true


func _smoke() -> void:
	# Check the presentation cameras and one round of live deployments.
	for index in 3:
		_view(index)
		var actors := _line if index == 0 else _mixed
		for actor: Node3D in actors.get_children():
			var pixel := _camera.unproject_position(actor.global_position + Vector3.UP)
			if not get_viewport().get_visible_rect().has_point(pixel):
				_fail("Camera %d misses %s." % [index + 1, actor])
				return
	_play_spawns()
	await get_tree().create_timer(1.5).timeout
	if not is_instance_valid(_spawns) or _spawns.get_child_count() != 7:
		_fail("Expected seven actors after the flash and ground effects expired.")
		return
	print("T123 LINEUP 8 close, 16 mid/overview, 7 deployments finished")
	get_tree().quit()


func _fail(message: String) -> void:
	push_error("Unit lineup: " + message)
	get_tree().quit(2)
