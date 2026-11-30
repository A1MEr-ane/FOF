extends Node3D

const BattleAssets := preload("../battle_assets.gd")
const BattleCamera := preload("../camera/battle_camera.gd")
const BattleMap := preload("../siege_map.gd")
const BattleSprites := preload("../battle_sprites.gd")
const Params := preload("../siege_params.json")
const FullMap := preload("full_map.gd")
const Settlement := preload("full_settlement.gd")
const Art := preload("../units3d/unit_art.gd")
const Actor := preload("../units3d/unit_actor.gd")
const Crowd := preload("crowd.gd")

const SHOTS := ["01-overview", "02-mid", "03-close", "04-courtyard"]
const COURTYARD := Vector2(32.5, 11.0)
const START_CLOCK := 1.75
const BENCH_LANES := [
	Vector4i(5, 39, 45, 6),
	Vector4i(26, 30, 7, 8),
	Vector4i(6, 21, 7, 7),
	Vector4i(16, 15, 31, 13),
	Vector4i(26, 5, 13, 8),
]

@onready var _camera: BattleCamera = $Camera3D
@onready var _terrain_art: FullMap = $TerrainArt
@onready var _figures: Node3D = $Figures
var _nav := BattleMap.new()
var _view: Dictionary
var _clock := START_CLOCK
var _fixed_view := false


func _ready() -> void:
	var params: Dictionary = Params.data.duplicate(true)
	var layout_error := BattleAssets.apply_terrain(params, {"terrain": BattleAssets.LEGACY_NAVIGATION})
	if not layout_error.is_empty():
		_fail(layout_error)
		return
	_nav.setup(params)
	_view = params.view
	_camera.setup(_nav, _view)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	_terrain_art.setup(params.map, params.phase_b.breakable_walls)
	_terrain_art.set_ripple_clock(_clock)

	var args := OS.get_cmdline_user_args()
	var overview_only := args.has("--capture=t100")
	var capture := args.has("--capture") or overview_only
	var benchmark := args.has("--benchmark")
	var cpu_only := args.has("--cpu-only")
	var graphical := DisplayServer.get_name() != "headless" and (
		RenderingServer.get_current_rendering_driver_name() != "dummy")
	if int(capture) + int(benchmark) + int(cpu_only) > 1:
		_fail("Choose one of --capture, --benchmark, or --cpu-only.")
		return
	if (capture or benchmark) and not graphical:
		_fail("A graphical Godot session is required.")
		return
	if benchmark or cpu_only:
		var seconds := _option(args, "--seconds=", "10")
		if not seconds.is_valid_int() or int(seconds) < 1 or int(seconds) > 120:
			_fail("--seconds expects an integer from 1 to 120.")
			return
		var crowd := Crowd.new()
		crowd.name = "Crowd"
		add_child(crowd)
		_fixed_view = true
		crowd.start_at(_benchmark_points(), _terrain_art.land.height_at, int(seconds), benchmark, "T99")
		return
	_add_figures()
	if capture:
		_fixed_view = true
		var shots := ["05-standalone-overview"] if overview_only else SHOTS
		_capture(_option(args, "--out=", "res://shots/t100" if overview_only else "res://shots/t99"), shots)


func _benchmark_points() -> PackedVector2Array:
	var candidates: Array[Vector2] = []
	for lane: Vector4i in BENCH_LANES:
		for z in range(lane.y, lane.y + lane.w):
			for x in range(lane.x, lane.x + lane.z):
				var point := Vector2(x + 0.5, z + 0.5)
				if _nav.is_walkable_at(Vector3(point.x, 0, point.y)):
					candidates.append(point)
	var random := RandomNumberGenerator.new()
	random.seed = 99
	var points := PackedVector2Array()
	for index in Crowd.ZOMBIES + Crowd.GIANTS:
		var slot := random.randi_range(index, candidates.size() - 1)
		var point := candidates[slot]
		candidates[slot] = candidates[index]
		candidates[index] = point
		points.append(point)
	return points


func _add_figures() -> void:
	var material := Art.material()
	var random := RandomNumberGenerator.new()
	random.seed = 92
	var figures := [
		[Vector2(18.19, 22.83), -38.0, 17, false, Art.IDLE],
		[Vector2(19.07, 22.31), -44.0, 19, false, Art.ATTACK],
		[Vector2(31.05, 9.30), 16.0, 19, false, Art.IDLE],
		[Vector2(27.68, 30.73), 177.0, 21, true, Art.IDLE],
		[Vector2(28.96, 31.68), 162.0, 6, false, Art.IDLE],
		[Vector2(30.55, 30.99), 177.0, 45, false, Art.IDLE],
		[Vector2(28.91, 39.88), 190.0, 11, false, Art.WALK],
		[Vector2(30.17, 40.48), 189.0, 43, false, Art.WALK],
		[Vector2(9.96, 25.37), -125.0, 12, false, Art.IDLE],
		[Vector2(9.82, 27.00), 178.0, 6, false, Art.IDLE],
	]
	for placement: Array in figures:
		var actor := Actor.new()
		var point: Vector2 = placement[0]
		var height := _terrain_art.land.height_at(point)
		actor.name = "StitchedGiant" if placement[3] else "Zombie%d" % _figures.get_child_count()
		actor.position = Vector3(point.x, height + 0.005, point.y)
		actor.rotation_degrees.y = placement[1]
		_figures.add_child(actor)
		actor.set_ground_height(height)
		actor.setup(placement[3], random, material)
		actor.pose_at(placement[4], placement[2])

	var unit_art := BattleSprites.new()
	for kind: String in ["shield", "archer"]:
		var id: String = BattleSprites.FOLDERS[kind]
		var path := BattleSprites.UNITS.path_join(id).path_join(id)
		unit_art.atlases[kind] = unit_art.load_atlas(path + "_uv.json", path + "_ink.png")
	for point: Vector2 in [Vector2(20.13, 22.11), Vector2(34.80, 10.48), Vector2(33.80, 10.25),
			Vector2(30.63, 27.11), Vector2(27.43, 26.76), Vector2(9.67, 27.32)]:
		var height := _terrain_art.land.height_at(point) + 0.06
		_add_defender(unit_art, "shield", Vector3(point.x, height, point.y))
	for offset: float in [-0.58, 0.58]:
		_add_defender(unit_art, "archer", _terrain_art.settlement.watch_position + Vector3(offset, 0, -0.5))


func _add_defender(unit_art: BattleSprites, kind: String, at: Vector3) -> void:
	var unit := unit_art.appearance(kind, "idle", 0.16)
	var sprite := Sprite3D.new()
	sprite.name = "Archer" if kind == "archer" else "ShieldGuard%d" % _figures.get_child_count()
	sprite.position = at
	sprite.basis = _camera.basis
	sprite.texture = unit.texture
	sprite.pixel_size = float(_view.sprite_heights[kind]) / float(unit.height)
	sprite.flip_h = true
	sprite.offset = Vector2(unit.foot.x - sprite.texture.get_width() * 0.5,
		unit.foot.y - sprite.texture.get_height() * 0.5)
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_figures.add_child(sprite)


func _process(delta: float) -> void:
	if not _fixed_view:
		_clock = fmod(_clock + delta, 600.0)
		_terrain_art.set_ripple_clock(_clock)


func _show_view(index: int) -> void:
	var height := float(_nav.cfg.base_height)
	var gate := Settlement.rect_from(_nav.cfg.gate_rect).get_center()
	var keep := Settlement.rect_from(_nav.cfg.keep_rect).get_center()
	var views := [
		[Vector3(_nav.width * 0.5, height, _nav.depth * 0.5), _camera.full_size],
		[Vector3(gate.x, height, gate.y - 2.5), lerpf(_camera.full_size, _camera.closest_size, 0.60)],
		[Vector3(keep.x, height + 0.45, keep.y), _camera.closest_size],
		[Vector3(COURTYARD.x, height + 0.46, COURTYARD.y), 8.2],
	]
	var shot: Array = views[index]
	var focus: Vector3 = shot[0]
	_camera.position = focus + _camera.basis.z * _camera.distance
	_camera.size = shot[1]


func _unhandled_input(event: InputEvent) -> void:
	if _fixed_view:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
			_show_view(event.physical_keycode - KEY_1)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 0.89 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.89
			var next := clampf(_camera.size * factor, 8.0, _camera.full_size)
			var center := get_viewport().get_visible_rect().get_center()
			_camera.position += _camera.ground_offset(event.position - center, _camera.size - next)
			_camera.size = next
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_camera.position -= _camera.ground_offset(event.relative, _camera.size)


func _capture(output: String, shots: Array) -> void:
	var directory := ProjectSettings.globalize_path(output if output.is_absolute_path() or output.begins_with("res://") else (
		"res://" + output))
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_fail("Cannot create " + directory)
		return
	for index in shots.size():
		_show_view(index)
		for frame in 2:
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var path := directory.path_join(shots[index] + ".png")
		if image == null or image.is_empty() or image.save_png(path) != OK:
			_fail("Cannot save " + path)
			return
		print("SHOT %s %s" % [path, image.get_size()])
	get_tree().quit()


func _option(args: PackedStringArray, prefix: String, fallback: String) -> String:
	for arg in args:
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


func _fail(message: String) -> void:
	push_error("T99 Grey Tide: " + message)
	get_tree().quit(2)
