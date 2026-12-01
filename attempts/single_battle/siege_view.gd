extends Node3D
## 单局展示与输入。部署、集结和法术指令排入模拟步。
const Observer = preload("res://attempts/single_battle/camera/observer.gd")
const BattleCamera = preload("res://attempts/single_battle/camera/battle_camera.gd")
const Map = preload("res://attempts/single_battle/siege_map.gd")
const InkMesh = preload("res://attempts/single_battle/style_frame/ink_mesh.gd")
const PaintedField = preload("res://attempts/single_battle/painted_field.gd")
const Sprites = preload("res://attempts/single_battle/battle_sprites.gd")
const Units3D = preload("res://attempts/single_battle/battle_units3d.gd")
const FeedbackFx = preload("res://attempts/single_battle/units3d/feedback_fx.gd")
const Soldier = preload("siege_unit.gd")
const BattleHud = preload("hud/battle_hud.gd")
const Occlusion := preload("camera/building_occlusion.gd")
const CliffSilhouettes := preload("camera/cliff_silhouettes.gd")
const LighthouseCombat := preload("fx/lighthouse_combat.gd")
const Blood = preload("units3d/battle_blood.gd")
const VIEW_PARAMS := "res://attempts/single_battle/view_params.json"
const ENTRANCE_FX := "res://attempts/single_battle/units3d/entrance_fx.gd"
const INK := Color("#131c2a")
const GOLD := Color("#c6aa74")
const TEXT := Color("#ece5d5")
const FIRE := Color("#55dac1")
const FRENZY_GROUND := preload("units3d/frenzy_ground.gdshader")
const T98_SHOTS := ["01-zombie-selected.png", "02-giant-selected.png", "03-assassin-selected.png", "04-forbidden-flash.png"]
const FULL_MAP_SHOTS := ["01-full-map.png", "02-deploying-zombie.png", "03-gate.png", "04-keep.png"]
const T105_FIELD_SHOTS := ["01-overview.png", "02-mid.png", "03-close.png"]
const T105_DEPLOY_X := [25.5, 27.1, 28.7, 30.3, 32.2]
const T105_SPAWN_FRAMES := 6
const OVERVIEW_ZONES := ["keep", "plaza", "coast"]
const CARDS := [
	["ghost", "普通丧尸", "残躯再起"],
	["assassin", "暗影刺客", "潜行背刺"],
	["giant", "缝合巨人", "破城横扫"],
	["lich", "巫妖", "冥火眩晕"],
]
enum Command { DEPLOY, RALLY, SPELL }

var main
var camera: BattleCamera
var field: Node3D
var observer := Observer.new()
var sprites := Sprites.new()
var units3d: Units3D
var feedback: FeedbackFx
var cliff_silhouettes: CliffSilhouettes
var lighthouse_fx: LighthouseCombat
var fence_hit_at := -INF
var hurt_color: Color
var frozen_frame: TextureRect
var freeze_requested := 0.0
var freeze_left := 0.0
var blood: Blood
var occlusion := Occlusion.new()
var view_params: Dictionary
var sweep_started: Dictionary[int, float] = {}
var landings: Dictionary[int, float] = {}
var finished_visual_time := 0.0
var entrance_fx: Script
var panel_style: StyleBoxFlat
var interface: Control
var spell_button: Button
var rally_button: Button
var clock_label: Label
var fire_bar: BattleHud.FireGauge
var hud: BattleHud
var pause_panel: PanelContainer
var gate_status: Label
var hint: Label
var unit_cards := {}
var zone_markers := {}
var reinforcement_markers := {}
var gate_marker: Label
var map_label_exclusions: Array[Control] = []
var deployment_drag_region := -1
var card_selected := false
var rejected_cursor: Label
var pan_button := MOUSE_BUTTON_NONE
var pan_start := Vector2.ZERO
var panning := false
var end_panel: PanelContainer
var result_label: Label
var escape_button: Button
var preview: MeshInstance3D
var rally_ring: MeshInstance3D
var markers := {}
var frenzy_fields := {}
var actors := {}
var effect_nodes := {}
var command := Command.DEPLOY
var watch := false
var shot_times: Array = []
var shot_index := 0
var shot_pending := false
var screenshot_dir := ""
var capture_preset := ""
var spawn_frames: Array[Image] = []
var combat_focus := Vector3.ZERO

static func load_view_params(siege_params: Dictionary) -> Dictionary:
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VIEW_PARAMS))
	settings.feedback = siege_params.feedback.merged(settings.get("feedback", {}), true)
	return settings

func setup(world) -> void:
	main = world
	if main.capture_mode and main.args.get("capture") == "t117":
		main.set_process(false)
		capture_t117.call_deferred()
		return
	if main.capture_mode and main.args.get("capture") in ["t107", "t108", "t109"]:
		main.set_process(false)
		var capture = load("res://attempts/single_battle/tests/feedback_capture.gd").new()
		add_child(capture)
		capture.call_deferred("start", main.args)
		return
	watch = world.args.has("watch")
	process_mode = Node.PROCESS_MODE_ALWAYS
	view_params = load_view_params(main.params)
	observer.setup(main)
	camera = BattleCamera.new()
	add_child(camera)
	var camera_config: Dictionary = main.params.view
	if main.terrain.lighthouse and not main.args.has("graybox"):
		camera_config = camera_config.merged({"camera_pitch": view_params.lighthouse.camera_pitch}, true)
	camera.setup(main.terrain, camera_config)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#233546")
	add_child(environment)

	field = PaintedField.new()
	add_child(field)
	field.setup(main, view_params.lighthouse)
	field.deployment_hint_settings = view_params.deployment_hint
	occlusion.setup(field, view_params.occlusion)
	sprites.setup()
	hurt_color = Color(view_params.feedback.hurt_color)
	if not main.args.has("sprites"):
		units3d = Units3D.new()
		add_child(units3d)
		units3d.setup(main.params.view.sprite_heights, hurt_color, Color(view_params.frenzy.unit_tint), main.terrain.lighthouse)
	if field.lighthouse_art != null:
		var contour_parent: Node3D = units3d if units3d != null else self
		cliff_silhouettes = CliffSilhouettes.new(contour_parent, field.lighthouse_art.land.cliffs)
	blood = Blood.new()
	add_child(blood)
	blood.setup(view_params.blood, field.blood_surface, main.seed_value)
	main.hooks.subscribe("death", record_death)
	main.hooks.subscribe("hurt", record_sweep)
	if ResourceLoader.exists(ENTRANCE_FX, "GDScript"):
		entrance_fx = load(ENTRANCE_FX)
	preview = ring(FIRE, 1.0)
	rally_ring = ring(GOLD, float(main.params.economy.rally_radius))
	markers.weakness = ring(effect_color("weakness"), float(main.params.spell.weakness.radius))
	build_ui()
	if DisplayServer.get_name() != "headless" and not main.args.has("no-feedback"):
		setup_feedback()
	if main.terrain.lighthouse:
		lighthouse_fx = LighthouseCombat.new()
		add_child(lighthouse_fx)
		lighthouse_fx.setup(main, view_params.lighthouse, feedback)
		main.fence_struck.connect(show_fence_hit)
	gate_marker = map_label(17)
	gate_marker.text = "城门"
	for id in observer.ids:
		zone_markers[id] = map_label(17)
	get_window().focus_exited.connect(cancel_pointer_actions)
	if main.capture_mode:
		capture_preset = str(main.args.capture)
		var default_dir := "res://shots/t86"
		shot_times = main.params.view.shot_times
		if capture_preset == "t90":
			shot_times = [10, 10, 10]
			default_dir = "res://shots/t90"
		elif capture_preset == "t93":
			shot_times = [0, 0, 0]
			default_dir = "res://shots/t93"
		elif capture_preset == "t94":
			shot_times = [0, 0, 0]
			default_dir = "res://shots/t94"
		elif capture_preset == "t98":
			shot_times = [0, 0, 0, 0]
			default_dir = "res://shots/t98"
		elif capture_preset in ["t100", "t102"]:
			shot_times = [0, 0, 0, 0]
			default_dir = "res://shots/" + capture_preset
		elif capture_preset == "t105":
			shot_times = [0, 0.13, 0.26, 0.39, 0.62, 0.92, 6.2, 6.2, 6.2]
			default_dir = "res://shots/t105"
			if main.bot != null:
				main.bot.next_deploy = 1.0
		screenshot_dir = str(main.args.get("out", ProjectSettings.globalize_path(default_dir)))
		var lighthouse_capture: bool = main.terrain.lighthouse and capture_preset in ["t129", "t131", "t132", "t133"]
		if lighthouse_capture or capture_preset in [
				"t115", "t118", "t120", "t121", "t124", "t125", "t126", "t127"]:
			main.set_process(false)
			screenshot_dir = str(main.args.get("out", ProjectSettings.globalize_path("res://shots/" + capture_preset)))
			var capture_driver := "t131" if capture_preset in ["t132", "t133"] else capture_preset
			var script := ("lighthouse_" if lighthouse_capture else "") + capture_driver + "_capture"
			var driver = load("res://attempts/single_battle/tests/" + script + ".gd").new()
			add_child(driver)
			driver.call_deferred("run", self)
		var error := DirAccess.make_dir_recursive_absolute(screenshot_dir)
		if error != OK:
			push_error("无法建立截图目录 " + screenshot_dir)
			get_tree().quit(3)
	refresh()

func capture_t117() -> void:
	var scenario = load("res://attempts/single_battle/tests/strobe_scenarios.gd").new()
	scenario.configure("K01", "T117 逐帧亮度与截图", 10.0, main.args)
	var directory := ProjectSettings.globalize_path(str(main.args.get("out", "res://shots/t117")))
	await scenario.run_rendered(get_window(), directory)
	scenario.print_result()
	var passed: bool = scenario.failures.is_empty()
	scenario.dispose()
	get_tree().quit(0 if passed else 1)

func cancel_deploy() -> void:
	main.manual_deploy_held = false
	main.manual_deploy_pos = Vector3.INF
	deployment_drag_region = -1

func cancel_pointer_actions() -> void:
	cancel_deploy()
	pan_button = MOUSE_BUTTON_NONE
	panning = false

func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	interface = Control.new()
	interface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(interface)
	interface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud = BattleHud.new()
	interface.add_child(hud)
	var prices := {}
	for entry in CARDS:
		prices[entry[0]] = main.phase_b.cost(entry[0])
	hud.setup(view_params.hud, CARDS, prices, toggle_speed, not watch)
	hud.confirm_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	interface.theme = hud.theme
	panel_style = BattleHud.BattleHudSurface.surface(Color(INK, 0.98), GOLD, 14)
	clock_label = hud.clock_digits
	fire_bar = hud.fire_bar
	unit_cards = hud.cards
	for kind in unit_cards:
		unit_cards[kind].pressed.connect(select_kind.bind(kind))

	pause_panel = dock(0.5, 0.26, 0.5, 0.26, -185, 0, 185, 0)
	var paused := VBoxContainer.new()
	paused.add_theme_constant_override("separation", 8)
	pause_panel.add_child(paused)
	var title := label_to(paused, "战斗暂停", 21)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gate_status = label_to(paused, "", 16)
	rally_button = button_to(paused, "集结  [F]  ·  %s 冥火" % cost_text(float(main.params.economy.rally_cost)), select_command.bind(Command.RALLY))
	spell_button = button_to(paused, "", select_command.bind(Command.SPELL))
	rally_button.toggle_mode = true
	spell_button.toggle_mode = true
	hint = label_to(paused, "", 14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button_to(paused, "继续战斗  [P]", toggle_pause)
	pause_panel.hide()

	rejected_cursor = label_to(interface, "✕", 26)
	rejected_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rejected_cursor.add_theme_color_override("font_color", Color("#ff7775"))
	rejected_cursor.add_theme_color_override("font_outline_color", INK)
	rejected_cursor.add_theme_constant_override("outline_size", 4)
	rejected_cursor.hide()

	end_panel = dock(0.5, 0.27, 0.5, 0.27, -175, 0, 175, 0)
	var conclusion := VBoxContainer.new()
	end_panel.add_child(conclusion)
	result_label = label_to(conclusion, "", 21)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	escape_button = button_to(conclusion, "跳过守军撤离", func(): main.queue_input("skip_retreat"))
	button_to(conclusion, "再战   R", restart)
	end_panel.hide()
	map_label_exclusions.assign([pause_panel, end_panel])

func effective_speed() -> float:
	return float(main.args.get("speed", main.params.view.capture_speed if main.capture_mode else main.params.view.simulation_speed))

func toggle_speed() -> void:
	if not watch and not main.finished:
		main.args["speed"] = 2 if effective_speed() < 2.0 else 1
		main.set_simulation_speed(float(main.args["speed"]))
		hud.confirm_sound.play()
		refresh_hud()

func toggle_pause() -> void:
	if watch or main.capture_mode or main.finished:
		return
	cancel_pointer_actions()
	get_tree().paused = not get_tree().paused
	pause_panel.visible = get_tree().paused
	field.clear_deployment_hint()
	preview.hide()
	rejected_cursor.hide()
	refresh_hud()

func dock(x: float, y: float, right: float, bottom: float, l: float, t: float, r: float, b: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_style)
	interface.add_child(panel)
	panel.anchor_left = x
	panel.anchor_top = y
	panel.anchor_right = right
	panel.anchor_bottom = bottom
	panel.offset_left = l
	panel.offset_top = t
	panel.offset_right = r
	panel.offset_bottom = b
	return panel

static func label_to(parent: Control, value: String, size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	return label

static func button_to(parent: Control, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button

static func cost_text(value: float) -> String:
	return String.num(value, 2)

func restart() -> void:
	if watch:
		return
	var current_scene := get_tree().current_scene
	if current_scene != null:
		get_tree().paused = false
		get_tree().reload_current_scene()

func select_kind(kind: String) -> void:
	cancel_deploy()
	if main.phase_b.available(kind):
		if main.selected_kind != kind:
			field.clear_deployment_flash()
		main.selected_kind = kind
		command = Command.DEPLOY
		card_selected = true
		if can_play() or main.capture_mode:
			field.show_deployment_hint(main.terrain.deployment_area(kind))
		if main.fire >= main.phase_b.cost(kind):
			unit_cards[kind].confirm()
			hud.confirm_sound.play()

func select_command(value: Command) -> void:
	cancel_deploy()
	var button := rally_button if value == Command.RALLY else spell_button
	if not button.disabled:
		command = Command.DEPLOY if command == value else value
		card_selected = false
		field.clear_deployment_hint()
		if pause_panel.visible:
			toggle_pause()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			cancel_deploy()
		elif pan_button != MOUSE_BUTTON_NONE and event.button_index == pan_button:
			if pan_button == MOUSE_BUTTON_RIGHT and not panning:
				command = Command.DEPLOY
				card_selected = false
				field.clear_deployment_hint()
				cancel_deploy()
			pan_button = MOUSE_BUTTON_NONE
			panning = false
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and pan_button != MOUSE_BUTTON_NONE:
		var movement: Vector2 = event.position - pan_start
		if panning:
			camera.pan(event.relative)
		elif movement.length_squared() >= 16.0:
			panning = true
			camera.pan(movement)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				if pause_panel.visible:
					toggle_pause()
				else:
					command = Command.DEPLOY
					card_selected = false
					field.clear_deployment_hint()
					cancel_deploy()
			KEY_P: toggle_pause()
			KEY_TAB: toggle_speed()
			KEY_R: restart()
			KEY_F: select_command(Command.RALLY)
			KEY_G: select_command(Command.SPELL)
			KEY_SPACE:
				if not watch:
					main.queue_input("skip_retreat")
			KEY_1, KEY_2, KEY_3, KEY_4:
				select_kind(CARDS[event.physical_keycode - KEY_1][0])
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if pause_panel.visible:
		return
	var zoom_factor := float(main.params.view.zoom_factor)
	if event is InputEventMagnifyGesture and event.factor > 0.0:
		camera.zoom_at(event.position, 1.0 / event.factor)
	elif event is InputEventPanGesture:
		camera.zoom_at(event.position, pow(zoom_factor, event.delta.y))
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var steps: float = event.factor if event.factor > 0.0 else 1.0
				var direction := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
				camera.zoom_at(event.position, pow(zoom_factor, steps * direction))
			MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
				if pan_button != MOUSE_BUTTON_NONE:
					return
				cancel_deploy()
				pan_button = event.button_index
				pan_start = event.position
			MOUSE_BUTTON_LEFT:
				if not can_play() or pan_button != MOUSE_BUTTON_NONE:
					return
				target_at(event.position)
			_:
				return
	else:
		return
	get_viewport().set_input_as_handled()

func can_play() -> bool:
	return not watch and not pause_panel.visible and main.bot == null and main.outcome == main.Outcome.ACTIVE

func target_at(screen: Vector2) -> void:
	var deploy_mode := command == Command.DEPLOY
	var p := mouse_world(screen, deploy_mode, deploy_mode)
	if command == Command.DEPLOY:
		main.manual_deploy_pos = p
		main.manual_deploy_held = true
		if main.can_deploy(p, main.selected_kind):
			main.queue_input("deploy", p)
			var step := float(main.params.simulation.step)
			main.next_manual_deploy = main.time + step + float(main.params.economy.deploy_interval)
		else:
			main.next_manual_deploy = main.time
			update_deployment_drag(p)
			if p.is_finite():
				field.show_deployment_hint(main.terrain.deployment_area(main.selected_kind))
	elif p.is_finite():
		main.queue_input("rally" if command == Command.RALLY else "spell", p)
		command = Command.DEPLOY

func update_camera_and_pointer(delta: float) -> void:
	hud.advance(delta)
	if main.finished:
		finished_visual_time += delta * effective_speed()
	camera.advance(delta)
	occlusion.clock += delta
	if feedback != null:
		advance_feedback(delta)
	if lighthouse_fx != null:
		lighthouse_fx.advance(delta)
		field.shake_fence(lighthouse_fx.clock - fence_hit_at)
	field.deployment_advance_flash(delta)
	field.deployment_advance_hint(delta)
	var screen := get_viewport().get_mouse_position()
	var aiming := can_play() and capture_preset != "t98" and pan_button == MOUSE_BUTTON_NONE and get_viewport().gui_get_hovered_control() == null
	update_pointer(screen, aiming)

func update_pointer(screen: Vector2, aiming: bool) -> void:
	var deploy_mode := command == Command.DEPLOY
	var p := mouse_world(screen, deploy_mode, deploy_mode) if aiming else Vector3.INF
	if main.manual_deploy_held:
		main.manual_deploy_pos = p
		update_deployment_drag(p)
	var valid: bool = main.can_deploy(p, main.selected_kind) if deploy_mode else p.is_finite()
	rejected_cursor.visible = aiming and deploy_mode and not valid
	if rejected_cursor.visible:
		rejected_cursor.position = screen - rejected_cursor.size * 0.5
	preview.visible = aiming and valid
	if preview.visible:
		var radius := 0.53
		var color := FIRE
		if command == Command.RALLY:
			radius = float(main.params.economy.rally_radius)
			color = GOLD
		elif command == Command.SPELL:
			radius = float(main.params.spell[main.params.spell.active].radius)
			color = effect_color(main.params.spell.active)
		preview.position = p + Vector3.UP * 0.07
		preview.scale = Vector3(radius, 1, radius)
		preview.material_override.albedo_color = color

func update_deployment_drag(p: Vector3) -> void:
	var area: Map.DeploymentArea = main.terrain.deployment_area(main.selected_kind)
	var region := area.region_at(p)
	if p.is_finite() and not area.allow_water and not main.terrain.is_land_at(p):
		region = Map.DEPLOYMENT_WATER_REGION
	if region != deployment_drag_region:
		field.deployment_flash(area, region, p)
		deployment_drag_region = region

func mouse_world(screen: Vector2, include_blocked := false, include_water := false) -> Vector3:
	var origin := camera.project_ray_origin(screen)
	var normal := camera.project_ray_normal(screen)
	if main.terrain.level_height > 0 or not main.terrain.surfaces.is_empty():
		return main.terrain.pick_surface(origin, normal, include_blocked, include_water)
	var map: Dictionary = main.params.map
	var heights: Array = [map.base_height, map.highland_height, map.keep_height]
	for section in map.get("height_rects", []):
		heights.append(section.height)
	heights.sort()
	heights.reverse()
	for value in heights:
		var p = Plane(Vector3.UP, float(value)).intersects_ray(origin, normal)
		if p != null and main.terrain.is_land_at(p) and (include_blocked or main.terrain.is_walkable_at(p)) and is_equal_approx(main.terrain.height_at(p), float(value)):
			return p
	return main.terrain.pick_water(origin, normal) if include_water else Vector3.INF

func refresh(alpha := 1.0) -> void:
	observer.poll()
	if field.lighthouse_art != null:
		field.lighthouse_art.dressing_batches.refresh(camera)
	if lighthouse_fx != null:
		lighthouse_fx.camera_axes = camera.basis
	field.sync(camera.basis)
	if feedback != null:
		field.update_damage_marks(feedback.clock)
	refresh_frenzy_fields(main.time + finished_visual_time)
	refresh_units(alpha)
	refresh_effects()
	refresh_hud()
	refresh_world_markers()
	if main.finished:
		field.clear_deployment_hint()
	rally_ring.visible = main.rally_until > main.time and main.outcome == main.Outcome.ACTIVE
	rally_ring.position = ground(main.rally_pos) + Vector3.UP * 0.07
	for name in markers:
		var marker: MeshInstance3D = markers[name]
		marker.hide()
	for cast in main.spell_casts:
		if cast.spell == "weakness" and main.time < float(cast.until):
			var marker: MeshInstance3D = markers[cast.spell]
			marker.show()
			marker.position = ground(Vector3(cast.point[0], 0, cast.point[1])) + Vector3.UP * 0.09

func refresh_frenzy_fields(now: float) -> void:
	var settings: Dictionary = view_params.frenzy
	for i in main.spell_casts.size():
		var cast: Dictionary = main.spell_casts[i]
		if cast.spell != "frenzy":
			continue
		var remaining := float(cast.until) - now
		if remaining <= 0.0:
			if frenzy_fields.has(i):
				var expired: MeshInstance3D = frenzy_fields[i].mesh
				expired.hide()
				expired.queue_free()
				frenzy_fields.erase(i)
			continue
		if not frenzy_fields.has(i):
			var center := Vector3(cast.point[0], 0.0, cast.point[1])
			var members := {}
			for id in cast.units:
				members[id] = true
			frenzy_fields[i] = {"mesh": frenzy_ground(center), "center": center, "members": members}
		var node: MeshInstance3D = frenzy_fields[i].mesh
		var material := node.material_override as ShaderMaterial
		var age := now - float(cast.time)
		var fade := smoothstep(0.0, float(settings.fade_seconds), remaining)
		var flicker := 0.82 + 0.18 * cos(TAU * float(settings.fade_hz) * remaining)
		material.set_shader_parameter("cast_progress", clampf(age / float(settings.cast_seconds), 0.0, 1.0))
		material.set_shader_parameter("rune_phase", age * float(settings.rune_angular_speed))
		material.set_shader_parameter("visibility", fade * lerpf(flicker, 1.0, fade))

func frenzy_ground(center: Vector3) -> MeshInstance3D:
	var settings: Dictionary = view_params.frenzy
	var radius := float(main.params.spell.frenzy.radius)
	var divisions := ceili(radius * 4.0)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	var points := PackedVector3Array()
	points.resize((divisions + 1) * (divisions + 1))
	for z in divisions + 1:
		for x in divisions + 1:
			var offset := Vector2(x, z) / divisions * (radius * 2.0) - Vector2.ONE * radius
			points[z * (divisions + 1) + x] = field.blood_surface(center + Vector3(offset.x, 0.0, offset.y))
	for z in divisions:
		for x in divisions:
			var index := z * (divisions + 1) + x
			var tile := [points[index], points[index + 1], points[index + divisions + 2], points[index + divisions + 1]]
			if not (tile[0].is_finite() and tile[1].is_finite() and tile[2].is_finite() and tile[3].is_finite()):
				continue
			for corner in [0, 1, 2, 0, 2, 3]:
				surface.set_uv((Vector2(x, z) + corners[corner]) / divisions)
				surface.add_vertex(tile[corner] + Vector3.UP * 0.047)
	var material := ShaderMaterial.new()
	material.shader = FRENZY_GROUND
	material.set_shader_parameter("ground_color", Color(settings.ground_color))
	material.set_shader_parameter("fill_alpha", float(settings.fill_alpha))
	material.set_shader_parameter("rim_alpha", float(settings.rim_alpha))
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func refresh_hud() -> void:
	var interactive := can_play()
	hud.update_state(main.fire, float(main.params.economy.capacity), main.time,
		float(main.params.simulation.night_seconds), effective_speed())
	hud.speed_button.disabled = main.finished
	for kind in unit_cards:
		var paid: bool = main.fire >= main.phase_b.cost(kind)
		unit_cards[kind].show_state(paid, interactive and main.phase_b.available(kind) and paid,
			command == Command.DEPLOY and card_selected and kind == main.selected_kind)
	var commands_available: bool = not watch and main.bot == null and main.outcome == main.Outcome.ACTIVE
	rally_button.set_pressed_no_signal(command == Command.RALLY)
	rally_button.disabled = not commands_available or main.fire < float(main.params.economy.rally_cost)
	var name: String = main.params.spell.active
	var left: int = int(main.params.spell.charges) - main.spell_uses
	spell_button.set_pressed_no_signal(command == Command.SPELL)
	spell_button.disabled = not commands_available or left <= 0 or main.fire < float(main.params.spell[name].cost)
	if pause_panel.visible:
		gate_status.text = "%s  %d / %d" % ["木栅" if main.terrain.lighthouse else "城门",
			ceili(maxf(0.0, main.gate_hp)), int(main.params.structures.gate_hp)]
		spell_button.text = "%s  [G]  ·  %d/%d 次  ·  %s 冥火" % ["狂化" if name == "frenzy" else "虚弱", left,
			int(main.params.spell.charges), cost_text(float(main.params.spell[name].cost))]
		match command:
			Command.RALLY: hint.text = "点击地面集结，右键取消。"
			Command.SPELL: hint.text = "点击地面施法，右键取消。"
			_: hint.text = "1–4 选择兵种 · 点击或拖动部署\n滚轮缩放 · 右键拖动平移 · Tab 切换倍速"
		if not main.input_events.is_empty() and not main.input_events.back().accepted:
			hint.text += "\n上一次指令未执行。请检查目标位置、冥火和法术次数。"
	end_panel.visible = main.outcome != main.Outcome.ACTIVE
	if main.won:
		result_label.text = "胜利\n%s" % ("主堡攻占 · 登船 %d" % main.escaped if main.retreat_started else "守军全歼")
		if main.terrain.lighthouse:
			result_label.text = "胜利\n岬顶已攻占"
	elif main.finished:
		result_label.text = "攻城失败\n%s" % ("冥火耗尽" if main.loss_reason == "fire_exhausted" else "破晓已至")
	escape_button.visible = main.presentation == main.Presentation.RETREAT

func map_label(font_size: int) -> Label:
	var marker := label_to(interface, "", font_size)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marker.add_theme_color_override("font_outline_color", INK)
	marker.add_theme_constant_override("outline_size", 5)
	return marker

func place_map_label(marker: Label, anchor: Vector3, opacity: float, occupied: Array[Rect2]) -> void:
	marker.hide()
	if opacity <= 0.0:
		return
	var extent := marker.get_minimum_size()
	var bounds := Rect2((camera.unproject_position(anchor) - extent * 0.5).round(), extent)
	var padded := bounds.grow(4.0)
	if not get_viewport().get_visible_rect().encloses(padded):
		return
	for higher_priority in occupied:
		if higher_priority.intersects(padded):
			return
	occupied.append(padded)
	marker.position = bounds.position
	marker.size = extent
	marker.modulate.a = opacity
	marker.show()

func refresh_world_markers() -> void:
	var zoom := 1.0 - (camera.size - camera.closest_size) / maxf(camera.full_size - camera.closest_size, 0.001)
	var secondary_opacity := smoothstep(0.20, 0.45, zoom)
	var occupied := hud.excluded_rects()
	for control in map_label_exclusions:
		if control.visible:
			occupied.append(control.get_global_rect())
	var gate: Array = main.params.map.gate_rect
	var gate_center := Vector3(gate[0] + gate[2] * 0.5, 0, gate[1] + gate[3] * 0.5)
	if main.terrain.lighthouse:
		gate_marker.hide()
	else:
		place_map_label(gate_marker, ground(gate_center) + Vector3.UP * 2.5, 1.0, occupied)
	var overview := ["keep", "switchback", "eagle", "oil", "cove", "coast"] if main.terrain.lighthouse else OVERVIEW_ZONES
	for id in overview:
		if zone_markers.has(id):
			place_zone_label(id, zoom, 1.0, occupied)
	for id in observer.ids:
		if id not in overview:
			place_zone_label(id, zoom, secondary_opacity, occupied)
	for marker in reinforcement_markers.values():
		marker.hide()
	if secondary_opacity <= 0.0:
		return
	var seen := {}
	for u in main.sides[1].units:
		if not u.targetable() or not u.marching or u.retreating:
			continue
		var route: String = u.mission_from + ":" + u.assigned
		if seen.has(route):
			continue
		seen[route] = true
		if not reinforcement_markers.has(route):
			var label := map_label(15)
			label.add_theme_color_override("font_color", Color("#ffcf75"))
			reinforcement_markers[route] = label
		var marker: Label = reinforcement_markers[route]
		var p: Vector3 = u.nav_pos if u.cave_until < 0.0 else u.cave_exit
		var goal: Vector3 = main.zone_point(u.assigned)
		var direction := Vector3(goal.x - p.x, 0, goal.z - p.z)
		var aim := Vector2(direction.dot(camera.basis.x), -direction.dot(camera.basis.y)).angle()
		var arrow: String = ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"][posmod(roundi(aim / (PI * 0.25)), 8)]
		marker.text = "%s 增援赴%s" % [arrow, observer.labels[u.assigned]]
		place_map_label(marker, ground(p) + Vector3.UP * 2.1, secondary_opacity, occupied)

func place_zone_label(id: String, zoom: float, opacity: float, occupied: Array[Rect2]) -> void:
	var marker: Label = zone_markers[id]
	var alert: Dictionary = observer.latest.get(id, {})
	var caption: String = observer.labels[id]
	if main.terrain.lighthouse:
		var state: Dictionary = main.zones[id]
		if state.progress > 0.0 or state.retake > 0.0:
			var capture_cfg: Dictionary = main.params.capture
			var taking: bool = state.progress > 0.0
			var ratio: float = state.progress / capture_cfg.seconds if taking else state.retake / capture_cfg.defender_seconds
			caption += "\n%s %d%%" % ["攻占" if taking else "夺回", floori(ratio * 100.0)]
		if id == "switchback":
			caption += "\n已破坏" if main.terrain.gate_broken else "\n耐久 %d / %d" % [ceili(main.gate_hp), int(main.params.structures.gate_hp)]
		if id == "oil" and main.beam_fade_started >= 0.0:
			caption += "\n灯塔已熄灭" if main.beam_strength <= 0.0 else "\n灯火 %d%%" % ceili(main.beam_strength * 100.0)
	if zoom >= 0.42:
		var count: Array = observer.counts[id]
		caption += "\n%s · 亡%d / 守%d" % [observer.zone_status(id), count[0], count[1]]
		if zoom >= 0.65 and not alert.is_empty():
			caption += "\n" + str(alert.message)
	marker.text = caption
	marker.add_theme_color_override("font_color", GOLD if not alert.is_empty() else (FIRE if main.zones[id].owner == "ghost" else TEXT))
	place_map_label(marker, ground(main.zone_point(id)) + Vector3.UP * 2.7, opacity, occupied)

func record_death(payload: Dictionary) -> void:
	var unit: Soldier = payload.unit
	if unit.faction == 1:
		blood.record(unit.nav_pos, unit.death_at + float(view_params.death.fall_seconds))

func record_sweep(payload: Dictionary) -> void:
	var unit: Soldier = payload.unit
	var source: Soldier = payload.source
	if source != null and source.kind == "giant" and unit.sweep_push and unit.knockback_source == source:
		sweep_started[unit.id] = main.time

func refresh_units(alpha: float) -> void:
	if units3d != null:
		units3d.begin_frame(main.units)
	occlusion.start_frame(get_viewport().get_camera_3d())
	if cliff_silhouettes != null:
		cliff_silhouettes.start_frame(occlusion)
	var now: float = main.time + finished_visual_time
	var step := float(main.params.simulation.step)
	var visual_time := now + (alpha - 1.0) * step
	var fall := float(view_params.death.fall_seconds)
	if feedback != null:
		feedback.advance_deaths(visual_time)
	for u: Soldier in main.units:
		var model := units3d.model_for(u) if units3d != null else null
		var modeled := model != null
		var death_age := 0.0
		var death_length := 0.0
		var dying := false
		if not u.alive and not u.escaped and u.anim_name == "death":
			death_age = maxf(0.0, visual_time - u.death_at)
			death_length = action_seconds(u, "death", modeled)
			dying = death_age < death_length - 0.000001
		var visible_here: bool = (u.alive and (u.cave_until < 0.0 or u.transit_kind == "cliff")) or dying
		if not visible_here:
			sweep_started.erase(u.id)
			landings.erase(u.id)
			if lighthouse_fx != null and u.kind == "shield":
				lighthouse_fx.hit_stop.erase(u.id)
			if actors.has(u.id):
				actors[u.id].root.hide()
				actors[u.id].root.queue_free()
				actors.erase(u.id)
			continue
		if not actors.has(u.id):
			var root := Node3D.new()
			add_child(root)
			var sprite: Sprite3D
			if not modeled:
				sprite = sprite_node(root)
			var stun := sprite_node(root)
			stun.texture = sprites.sample_tiles.stun
			stun.pixel_size = 0.005
			stun.offset = Vector2.ZERO
			actors[u.id] = {"root": root, "sprite": sprite, "stun": stun}
		var actor: Dictionary = actors[u.id]
		var action := "idle"
		var clock: float = main.time
		if dying:
			action = "death"
			clock = minf(death_age, fall)
		elif u.entrance_until >= 0.0:
			action = "spawn"
			clock = clampf(inverse_lerp(u.spawn_time, u.entrance_until, main.time), 0.0, 1.0)
		else:
			action = pose_for(u, modeled)
			if modeled and u.kind == "pike":
				action = Units3D.pike_pose(u, action, actor, visual_time)
			clock = main.time + float(u.id) * 0.13 if action in ["idle", "walk", "retreat", "stealth"] else u.anim_t
			if action == "brace":
				clock = visual_time - float(actor.brace_started)
			if action == "hurt":
				var started := u.hurt_until - float(main.params.combat.animation_lengths.hurt)
				if modeled:
					# Overlapping hits extend the reaction without rewinding its pose.
					started = actor.get_or_add("hurt_started", started)
				clock = main.time - started
		if action != "hurt" and actor.has("hurt_started"):
			actor.erase("hurt_started")
		var point := u.previous_pos.lerp(u.nav_pos, alpha)
		var surface := Vector3.INF
		if main.terrain.is_land_at(point):
			surface = field.walking_surface(point)
		var position := point
		if surface.is_finite():
			# Sample the floor at the actual drawn point. Air and cliff
			# traversal retain their independent elevation and reaction arc.
			position = surface if u.alive and u.falling_until < 0.0 and u.cave_until < 0.0 else field.display_position(point)
		var aim := u.facing
		if lighthouse_fx != null and action in ["idle", "walk"] and main.time - u.beam_glance_at < 0.32:
			var lit := u.beam_glance_point - point
			lit.y = 0.0
			if lit.length_squared() > 0.01:
				aim = lit.normalized()
		var yaw := update_model_yaw(actor, aim, alpha)
		var height := float(main.params.view.sprite_heights.get(u.kind, main.params.view.sprite_heights.shield))
		var reaction := display_reaction(u, action, clock, point, height, alpha)
		if reaction.x >= 0.0 and not dying:
			action = "launch"
		elif reaction.z > 0.0 and not dying:
			action = "land"
		position.y += reaction.y
		if u.alive:
			occlusion.sample(position, height)
		var root: Node3D = actor.root
		root.basis = camera.basis
		root.position = position
		actor.stun.visible = u.targetable() and (u.fall_stun_until > main.time
			or (u.faction == 1 and u.stun_until > main.time and u.spell_stun_until > main.time))
		actor.stun.position.y = height * 0.88
		var stealth: bool = u.kind == "assassin" and not main.phase_b.visible(u) and u.alive and action != "spawn"
		var flash := feedback.unit_flash(u) if feedback != null else 0.0
		var shadow_scale := 1.0
		var beam_flash := 0.0
		var pose_held := false
		if lighthouse_fx != null:
			lighthouse_fx.refresh_unit(u, actor, position, surface, height, yaw, card_selected)
			var flash_age := now - u.beam_revealed_at
			if u.targetable() and flash_age < float(view_params.lighthouse.outline_seconds):
				beam_flash = 1.0 - smoothstep(0.09, float(view_params.lighthouse.outline_seconds), flash_age)
			if surface.is_finite():
				var levels := clampf((surface.y - main.terrain.base_height) / main.terrain.level_height, 0.0, 3.0)
				shadow_scale += levels * float(view_params.lighthouse.high_shadow_scale)
			if u.kind == "shield" and u.alive:
				pose_held = lighthouse_fx.clock < lighthouse_fx.hit_stop.get(u.id, -INF) and actor.has("last_action")
				if pose_held:
					action = actor.last_action
					clock = actor.last_clock
					yaw = actor.last_yaw
		var frenzy := unit_frenzy_tint(u, actor, point, now)
		if frenzy > 0.0 and feedback != null and actor.frenzy_seen_at == now:
			feedback.frenzy_particle(u.id, actor, position + Vector3.UP * height, now, frenzy)
		var squash := reaction.w
		var lean := 0.0
		if action == "launch":
			lean = deg_to_rad(float(view_params.reactions.launch_lean_degrees)) * sin(clampf(reaction.x, 0.0, 1.0) * PI)
		# Complete the mask before releasing the instance at the end of the action.
		var death_progress := 0.0
		if dying:
			death_progress = clampf((death_age - fall) / maxf(0.001, death_length - fall - step * 0.5), 0.0, 1.0)
		if modeled and action == "idle" and stealth:
			action = "stealth"
		var phase := model_phase(u, action, clock, height, alpha) if modeled else 0.0
		if pose_held:
			phase = actor.last_phase
		elif lighthouse_fx != null and u.kind == "shield":
			actor.last_action = action
			actor.last_clock = clock
			actor.last_phase = phase
			actor.last_yaw = yaw
		var behind_cliff := cliff_silhouettes != null and u.alive and not stealth \
			and cliff_silhouettes.hidden(position, height, occlusion)
		if modeled:
			# The lighthouse silhouette reads the negative half of the instance flash channel.
			units3d.push(model, u, action, phase, position, surface, height, stealth,
				-0.25 * beam_flash if beam_flash > 0.0 else flash, squash, lean, yaw,
				death_progress if u.faction == 0 else -death_progress, frenzy, shadow_scale)
			if behind_cliff:
				cliff_silhouettes.push_model(model, u.faction)
		else:
			refresh_sprite(u, actor.sprite, action, clock, height, stealth, flash, squash, lean, yaw, death_progress, frenzy)
			update_cliff_sprite(actor, behind_cliff, u.faction)
			if lighthouse_fx != null:
				lighthouse_fx.refresh_sprite_effects(actor, surface, height, shadow_scale, death_progress, beam_flash)
	if units3d != null:
		units3d.end_frame()
	blood.update(now)
	occlusion.finish_frame()
	if cliff_silhouettes != null:
		cliff_silhouettes.finish_frame()

func update_cliff_sprite(actor: Dictionary, behind: bool, faction: int) -> void:
	var contour: Sprite3D = actor.get("cliff_sprite")
	if not behind:
		if contour != null:
			contour.hide()
		return
	if contour == null:
		contour = sprite_node(actor.root)
		contour.no_depth_test = true
		actor.cliff_sprite = contour
	var sprite: Sprite3D = actor.sprite
	contour.texture = sprite.texture
	contour.pixel_size = sprite.pixel_size
	contour.offset = sprite.offset
	contour.flip_h = sprite.flip_h
	contour.transform = sprite.transform
	contour.modulate = Color("#a4eade87") if faction == 0 else Color("#f6d6ae87")
	contour.show()

func unit_frenzy_tint(unit: Soldier, actor: Dictionary, point: Vector3, now: float) -> float:
	if not unit.alive or unit.faction != 0:
		return 0.0
	if unit.frenzy_until > main.time and not frenzy_fields.is_empty():
		var radius := float(main.params.spell.frenzy.radius)
		for id in frenzy_fields:
			var zone: Dictionary = frenzy_fields[id]
			var center: Vector3 = zone.center
			if zone.members.has(unit.id) and Vector2(point.x - center.x, point.z - center.z).length_squared() <= radius * radius:
				actor.frenzy_seen_at = now
				break
	if not actor.has("frenzy_seen_at"):
		return 0.0
	var settings: Dictionary = view_params.frenzy
	var elapsed := now - float(actor.frenzy_seen_at)
	var duration := float(settings.tint_return_seconds)
	if elapsed >= duration:
		actor.erase("frenzy_seen_at")
		return 0.0
	var fade := 1.0 - smoothstep(0.0, duration, elapsed)
	var pulse := 0.77 + 0.23 * cos(now * TAU * float(settings.tint_pulse_hz) + unit.id * 2.4)
	return float(settings.tint_strength) * fade * pulse

func update_model_yaw(actor: Dictionary, intent: Vector3, alpha: float) -> float:
	var desired := atan2(intent.x, intent.z)
	var clock := float(main.time) - float(main.params.simulation.step) * (1.0 - alpha)
	var elapsed := maxf(0, clock - float(actor.get("yaw_clock", clock)))
	var yaw := float(actor.get("yaw", desired))
	var max_turn := deg_to_rad(float(view_params.motion.turn_degrees_per_second)) * elapsed
	yaw = wrapf(yaw + clampf(angle_difference(yaw, desired), -max_turn, max_turn), -PI, PI)
	actor["yaw_clock"] = clock
	actor["yaw"] = yaw
	return yaw


func display_reaction(u: Soldier, action: String, clock: float, point: Vector3, height: float, alpha: float) -> Vector4:
	var settings: Dictionary = view_params.reactions
	var now: float = main.time - float(main.params.simulation.step) * (1.0 - alpha)
	var air := -1.0
	var landing := -INF
	var flat_start := sweep_started.get(u.id, -INF) as float
	if u.falling_until >= 0.0:
		air = clampf(inverse_lerp(u.fall_started, u.falling_until, now), 0.0, 1.0)
		sweep_started.erase(u.id)
	elif u.fall_stun_until > main.time and u.fall_started >= flat_start:
		landing = u.fall_stun_until - float(main.params.elevation.fall_stun_seconds)
		sweep_started.erase(u.id)
	elif flat_start > -INF:
		landing = flat_start + float(settings.sweep_air_seconds)
		if now < landing:
			air = clampf(inverse_lerp(flat_start, landing, now), 0.0, 1.0)
		elif now >= landing + float(settings.landing_seconds):
			sweep_started.erase(u.id)
	var squash := 1.0
	var lift := 0.0
	var landed := 0.0
	if air >= 0.0:
		lift = float(settings.launch_lift_in_heights) * height * (4.0 * air * (1.0 - air))
	elif now >= landing and now < landing + float(settings.landing_seconds):
		var phase := (now - landing) / float(settings.landing_seconds)
		squash -= float(settings.landing_squash) * (1.0 - phase) * cos(TAU * phase)
		landed = 1.0
		if landings.get(u.id, -INF) != landing:
			landings[u.id] = landing
			if feedback != null and main.terrain.is_land_at(point):
				feedback.landing_dust(field.display_position(ground(point)), height)
	elif action in ["fall", "down", "rise", "reassemble"]:
		var floor := float(settings.down_height)
		match action:
			"fall": squash = lerpf(1.0, floor, smoothstep(0.0, float(main.params.combat.animation_lengths.fall), clock))
			"down": squash = floor
			_: squash = lerpf(floor, 1.0, smoothstep(0.0, float(main.params.combat.animation_lengths.rise), clock))
	return Vector4(air, lift, landed, squash)

func refresh_sprite(u: Soldier, sprite: Sprite3D, action: String, clock: float, height: float,
		stealth: bool, flash: float, squash: float, lean: float, yaw: float, death_progress: float,
		frenzy: float) -> void:
	var sprite_action := "idle" if action in ["spawn", "launch", "land"] else action
	if action in ["fall", "down", "rise", "reassemble"]:
		var clip: String = Sprites.CLIP_NAMES.get(action, action)
		if sprites.atlases.has(u.kind) and sprites.atlases[u.kind].animations.has(clip):
			squash = 1.0
		else:
			sprite_action = "idle"
	if action == "death" and not sprites.atlases.has(u.kind):
		squash = lerpf(1.0, float(view_params.reactions.down_height), smoothstep(0.0, float(view_params.death.fall_seconds), clock))
	var sprite_clock := clock if sprite_action == action else 0.0
	if sprite_action == action and action in ["walk", "retreat", "stealth", "charge"]:
		var duration := float(sprites.clip_for(u.kind, action).get("duration", 1.0))
		var cycles := Units3D.ZOMBIE_RUN_CYCLES if u.kind == "ghost" and action == "walk" else 1
		sprite_clock = fposmod(model_phase(u, action, clock, height) * cycles, 1.0) * duration
	if action == "death":
		var clip := sprites.clip_for(u.kind, "death")
		sprite_clock *= float(clip.get("duration", 1.0)) / float(view_params.death.fall_seconds)
	var art := sprites.appearance("shield" if u.kind == "pike" else u.kind, sprite_action, sprite_clock)
	var texture: Texture2D = art.texture
	var facing := Vector3(sin(yaw), 0, cos(yaw)) * (1.0 if art.faces_right else -1.0)
	var flipped := camera.basis.x.dot(facing) < 0
	var foot: Vector2 = art.foot
	var offset := Vector2(texture.get_width() * 0.5 - foot.x, foot.y - texture.get_height() * 0.5)
	offset.x *= -1.0 if flipped else 1.0
	sprite.texture = texture
	sprite.pixel_size = height / float(art.height)
	sprite.offset = offset
	sprite.flip_h = flipped
	var hop := 0.0
	var tilt := lean * (-1.0 if flipped else 1.0)
	if not sprites.atlases.has(u.kind) and action in ["walk", "charge", "retreat", "stealth"]:
		hop = absf(sin(u.walked * 3.9)) * float(main.params.combat.hop_height)
	sprite.scale = Vector3(1.0 + (1.0 - squash) * 0.36, squash, 1.0)
	if action == "spawn":
		var deformation := Units3D.emergence(clock, height)
		sprite.scale = Vector3(deformation.x, deformation.y, 1.0)
		hop = deformation.w
		if u.kind == "ghost":
			tilt = (u.id % 3 - 1) * sin(PI * clock) * 0.13
	var root := sprite.get_parent() as Node3D
	root.position.y += hop
	sprite.rotation.z = tilt
	var tint: Color = field.sprite_light
	if stealth:
		tint.a = 0.53
	if u.rallying:
		tint = tint.lerp(Color("#f1dab1", tint.a), 0.35)
	if frenzy > 0.0:
		tint *= Color.WHITE.lerp(Color(view_params.frenzy.unit_tint), frenzy)
	if main.time < u.weakness_until:
		tint = tint.lerp(effect_color("weakness"), 0.35)
	if death_progress > 0.0:
		if u.faction == 0:
			tint = tint.lerp(FIRE, sqrt(death_progress))
		tint.a *= 1.0 - death_progress
	sprite.modulate = tint * Color.WHITE.lerp(Color(hurt_color, 1.0), flash)

func model_phase(u: Soldier, action: String, clock: float, height: float, alpha := 1.0) -> float:
	match action:
		"spawn": return clock
		"idle": return fposmod(clock, 1.0)
		"death": return clock / float(view_params.death.fall_seconds)
		"walk", "retreat", "stealth", "charge":
			var strides := lerpf(u.previous_walked, u.walked, alpha) / height
			if u.kind == "ghost" and action == "walk":
				strides = strides * float(view_params.motion.zombie_run_rate) / Units3D.ZOMBIE_RUN_CYCLES
				return fposmod(strides + float(u.id) * 0.381966, 1.0)
			if lighthouse_fx != null and u.returning and action == "walk":
				strides *= float(view_params.lighthouse.return_stride_scale)
			return fposmod(strides + float(u.id) * 0.13, 1.0)
	return clock / action_seconds(u, action, true)

func action_seconds(u: Soldier, action: String, modeled: bool) -> float:
	if action == "death":
		var death: Dictionary = view_params.death
		return float(death.fall_seconds) + float(death.dissolve_seconds if u.faction == 0 else death.defender_fade_seconds)
	var fallback := 0.48
	if not modeled:
		return float(sprites.clip_for(u.kind, action).get("duration", fallback))
	if action == "reassemble":
		action = "rise"
	return float(main.params.combat.animation_lengths.get(action, Units3D.ACTION_LENGTHS.get(action, fallback)))

func pose_for(u, modeled := false) -> String:
	if u.falling_until >= 0: return "launch"
	if u.cave_until >= 0 and u.transit_kind == "cliff": return "stealth"
	if u.retreating: return "retreat"
	if main.time < u.rise_until:
		if main.time >= u.down_until: return u.anim_name if u.anim_name == "reassemble" else "rise"
		return u.anim_name
	if main.time < u.hurt_until: return "hurt"
	if u.charge_target != null: return "charge"
	if u.anim_name in ["attack", "shoot", "backstab", "slam", "sweep", "cast", "parry", "clash", "charge_impact"]:
		var duration := action_seconds(u, u.anim_name, modeled)
		if u.anim_t < duration:
			return u.anim_name
	if u.walk_dir.length_squared() > 0.03:
		return "stealth" if u.kind == "assassin" and not main.phase_b.visible(u) else "walk"
	return "idle"

func setup_feedback() -> void:
	feedback = FeedbackFx.new()
	add_child(feedback)
	feedback.setup(main, sprites.sample_tiles, field.display_position, view_params, true)
	feedback.camera_basis = camera.basis
	field.setup_damage(view_params.feedback)
	for blocker in occlusion.blockers:
		var id: String = blocker.mesh.get_meta(Occlusion.DAMAGE_ID, "")
		if field.damage_marks.has(id):
			var marks: PaintedField.DamageMarks = field.damage_marks[id]
			blocker.overlays.assign([marks.cracks, marks.chips])
	field.structure_hit.connect(feedback.structure_hit)
	field.structure_breached.connect(show_breach)

	if main.terrain.lighthouse:
		return
	var snapshot_layer := CanvasLayer.new()
	snapshot_layer.layer = 2
	add_child(snapshot_layer)
	frozen_frame = TextureRect.new()
	frozen_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frozen_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	snapshot_layer.add_child(frozen_frame)
	frozen_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frozen_frame.hide()

func show_fence_hit() -> void:
	fence_hit_at = lighthouse_fx.clock
	field.shake_fence(0.0)
	if feedback != null:
		var marks: PaintedField.DamageMarks = field.damage_marks.gate
		feedback.structure_hit("gate", marks.center - marks.normal * 0.74, marks.tangent, marks.normal, marks.width)

func show_breach(id: String, center: Vector3, tangent: Vector3, normal: Vector3, width: float) -> void:
	feedback.structure_breached(id, center, tangent, normal, width)
	camera.set_feedback_offset(feedback.camera_offset())
	if frozen_frame == null:
		return
	var strength := 1.0 if id == "gate" else float(feedback.config.wall_breach_scale)
	var duration := float(feedback.config.breach_freeze_seconds) * strength
	if frozen_frame != null and freeze_left > 0.0:
		freeze_left = maxf(freeze_left, duration)
	elif duration > 0.0:
		freeze_requested = maxf(freeze_requested, duration)
		if not RenderingServer.frame_post_draw.is_connected(freeze_breach_frame):
			RenderingServer.frame_post_draw.connect(freeze_breach_frame, CONNECT_ONE_SHOT)

func freeze_breach_frame() -> void:
	# Latch one rendered frame while the fixed-step world and the live view continue.
	var image := get_viewport().get_texture().get_image()
	if image != null and not image.is_empty():
		frozen_frame.texture = ImageTexture.create_from_image(image)
		frozen_frame.show()
		freeze_left = freeze_requested
	freeze_requested = 0.0

func advance_feedback(delta: float) -> void:
	feedback.advance(delta)
	camera.set_feedback_offset(feedback.camera_offset())
	if frozen_frame != null and freeze_left > 0.0:
		freeze_left = maxf(0.0, freeze_left - delta)
		if freeze_left == 0.0:
			frozen_frame.hide()
			frozen_frame.texture = null

func refresh_effects() -> void:
	var active := {}
	for fx in main.effects:
		if main.time >= float(fx.end):
			continue
		var key: int = fx.id
		active[key] = true
		var age := clampf(inverse_lerp(float(fx.start), float(fx.end), main.time), 0, 1)
		var a: Vector3 = fx.from
		var b: Vector3 = fx.to
		var kind: String = fx.kind
		if kind == "frenzy":
			continue
		if kind == "entrance" and entrance_fx != null:
			if not effect_nodes.has(key):
				entrance_fx.play(self, StringName(Sprites.FOLDERS[fx.unit_kind]), field.display_position(a))
				effect_nodes[key] = null
			continue
		if feedback != null and kind in ["dust", "sweep"]:
			if not effect_nodes.has(key):
				effect_nodes[key] = feedback.begin_battle_dust(key)
			var particle: FeedbackFx.Particle = effect_nodes[key]
			if particle != null and particle.effect_id == key:
				place_battle_effect(particle.sprite, kind, a, b, age)
			continue
		if not effect_nodes.has(key):
			var sprite := sprite_node(self)
			var tile := "clash"
			match kind:
				"fire_bolt", "fire_impact", "reassemble", "weakness", "entrance": tile = "fire"
				"dust", "sweep": tile = "dust"
			sprite.texture = sprites.sample_tiles[tile]
			sprite.pixel_size = 0.009 if kind == "fire_impact" else 0.005
			effect_nodes[key] = sprite
		var sprite: Sprite3D = effect_nodes[key]
		place_battle_effect(sprite, kind, a, b, age)
		if kind == "entrance":
			sprite.position = field.display_position(a) + Vector3.UP * 0.22
			sprite.scale = Vector3.ONE * (0.92 + age * 0.75) * (1.4 if fx.unit_kind == "giant" else 1.0)
	for key in effect_nodes.keys():
		if not active.has(key):
			var node = effect_nodes[key]
			if node is FeedbackFx.Particle:
				feedback.end_battle_dust(node, key)
			elif node != null:
				node.queue_free()
			effect_nodes.erase(key)

func place_battle_effect(sprite: Sprite3D, kind: String, a: Vector3, b: Vector3, age: float) -> void:
	sprite.basis = camera.basis
	sprite.position = a if kind == "clash" else (
		field.display_position(ground(a)).lerp(field.display_position(ground(b)), age) + Vector3.UP * (0.65 + sin(age * PI) * 0.32))
	sprite.modulate = effect_color(kind)
	sprite.modulate.a = 1.0 - smoothstep(0.25, 1.0, age) if kind != "fire_bolt" else 1.0
	sprite.scale = Vector3.ONE * (0.75 + age * 0.65)

static func effect_color(kind: String) -> Color:
	match kind:
		"reassemble", "fire_bolt", "fire_impact", "entrance": return Color("#71ecc6")
		"weakness": return Color("#c1ade0")
		"backstab", "clash", "arrow": return Color("#fae0a0")
		_: return Color.WHITE

func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, main.terrain.height_at(p), p.z)

static func sprite_node(parent: Node3D) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sprite.double_sided = false
	parent.add_child(sprite)
	return sprite

func ring(color: Color, radius: float) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.outer_radius = radius
	mesh.inner_radius = maxf(0.01, radius - 0.075)
	mesh.rings = 64
	mesh.ring_segments = 6
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = PaintedField.solid(color)
	node.hide()
	add_child(node)
	return node

func next_shot_due() -> bool:
	return shot_index < shot_times.size() and main.time + 0.000001 >= float(shot_times[shot_index])

func capture_if_due() -> void:
	if shot_pending:
		return
	if shot_index >= shot_times.size():
		if main.finished:
			get_tree().quit()
		return
	if not next_shot_due():
		return
	shot_pending = true
	if capture_preset == "t105":
		await capture_t105()
		return
	if capture_preset in ["t100", "t102"]:
		match shot_index:
			1:
				select_kind("ghost")
			2:
				card_selected = false
				field.clear_deployment_hint()
				var gate: Array = main.params.map.gate_rect
				var point := Vector3(float(gate[0]) + float(gate[2]) * 0.5, 0, float(gate[1]))
				camera.set_pose(ground(point), lerpf(camera.closest_size, camera.full_size, 0.19))
			3:
				camera.set_pose(ground(main.zone_point("keep") + Vector3.FORWARD * 0.45), camera.closest_size)
		refresh()
	elif capture_preset == "t93":
		if shot_index == 1:
			select_kind("ghost")
		elif shot_index == 2:
			field.show_deployment_hint(main.terrain.deployment_area(main.selected_kind))
			camera.set_pose(camera.focus, lerpf(camera.full_size, camera.closest_size, 0.48))
		refresh()
	elif capture_preset == "t94":
		match shot_index:
			0:
				select_kind("ghost")
			1:
				var gate: Array = main.params.map.gate_rect
				var position := Vector3(float(gate[0]) + float(gate[2]) * 0.5, 0, float(gate[1]) - 2.5)
				position = ground(position)
				target_at(camera.unproject_position(position))
				cancel_deploy()
			2:
				field.deployment_advance_flash(PaintedField.DEPLOYMENT_FLASH_SECONDS)
				field.show_deployment_hint(main.terrain.deployment_area(main.selected_kind))
				camera.set_pose(camera.focus, lerpf(camera.full_size, camera.closest_size, 0.48))
		refresh()
	elif capture_preset == "t98":
		if shot_index < 3:
			select_kind(["ghost", "giant", "assassin"][shot_index])
		else:
			var forbidden := ground(Vector3(21.25, 0, 25.5))
			target_at(camera.unproject_position(forbidden))
			cancel_deploy()
		refresh()
	elif capture_preset == "t90":
		field.show_deployment_hint(main.terrain.deployment_area(main.selected_kind))
		if shot_index > 0:
			var point := camera.focus
			for u in main.sides[0].units:
				if u.kind == "ghost" and u.targetable():
					point = u.nav_pos
					break
			var zoom := lerpf(camera.closest_size, camera.full_size, 0.40) if shot_index == 1 else camera.closest_size
			camera.set_pose(point, zoom)
			refresh_world_markers()
	if is_zero_approx(field.deployment_hint_strength):
		field.deployment_advance_hint(float(view_params.deployment_hint.fade_in_seconds))
	await RenderingServer.frame_post_draw
	var name := "battle_seed%d_%03d.png" % [main.seed_value, int(shot_times[shot_index])]
	if capture_preset == "t90":
		name = ["01-full-map.png", "02-mid-zoom.png", "03-close-zoom.png"][shot_index]
	elif capture_preset == "t93":
		name = ["01-full-map.png", "02-full-map-deploying.png", "03-mid-zoom.png"][shot_index]
	elif capture_preset == "t94":
		name = ["01-full-map-deploying.png", "02-forbidden-flash.png", "03-mid-zoom-deploying.png"][shot_index]
	elif capture_preset == "t98":
		name = T98_SHOTS[shot_index]
	elif capture_preset in ["t100", "t102"]:
		name = FULL_MAP_SHOTS[shot_index]
	var path := screenshot_dir.path_join(name)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		push_error("截图失败 " + path)
		get_tree().quit(3)
		return
	print("SHOT " + path)
	shot_index += 1
	shot_pending = false
	if capture_preset in ["t90", "t93", "t94", "t98", "t100", "t102"] and shot_index == shot_times.size():
		get_tree().quit()

func capture_t105() -> void:
	var path := ""
	var spawning := shot_index < T105_SPAWN_FRAMES
	if spawning:
		if shot_index == 0 and not deploy_for_capture("giant", T105_DEPLOY_X[4]):
			return
		if shot_index < 4 and not deploy_for_capture("ghost", T105_DEPLOY_X[shot_index]):
			return
		camera.set_pose(ground(Vector3(29, 0, 37.5)), camera.closest_size)
	else:
		var battle_shot := shot_index - T105_SPAWN_FRAMES
		match battle_shot:
			0:
				combat_focus = capture_combat_focus()
				camera.set_pose(Vector3(main.terrain.width * 0.5, 0, main.terrain.depth * 0.5), camera.full_size)
			1:
				camera.set_pose(combat_focus, lerpf(camera.closest_size, camera.full_size, 0.32))
			2:
				camera.set_pose(combat_focus, camera.closest_size)
		path = screenshot_dir.path_join(T105_FIELD_SHOTS[battle_shot])
	preview.hide()
	rejected_cursor.hide()
	refresh()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		main.fail("T105 截图无法读取视口")
		return
	if spawning:
		var size := image.get_size()
		var crop := Rect2i(Vector2i(size.x / 16, size.y / 9), Vector2i(size.x * 7 / 8, size.y * 2 / 3))
		spawn_frames.append(image.get_region(crop))
		if spawn_frames.size() == T105_SPAWN_FRAMES:
			var frame_size := crop.size
			image = Image.create_empty(frame_size.x * 3, frame_size.y * 2, false, image.get_format())
			for index in spawn_frames.size():
				image.blit_rect(spawn_frames[index], Rect2i(Vector2i.ZERO, frame_size),
					Vector2i(index % 3 * frame_size.x, index / 3 * frame_size.y))
			path = screenshot_dir.path_join("04-spawn.png")
			spawn_frames.clear()
	if not path.is_empty():
		if image.save_png(path) != OK:
			main.fail("T105 无法保存 " + path)
			return
		print("SHOT " + path)
	shot_index += 1
	shot_pending = false
	if shot_index == shot_times.size():
		get_tree().quit()

func deploy_for_capture(kind: String, x: float) -> bool:
	var p: Vector3 = main.terrain.nearest_deploy_point(Vector3(x, 0, 37.5), kind)
	if main.deploy(p, kind, "main"):
		return true
	main.fail("T105 无法部署截图队列中的 " + kind)
	return false

func capture_combat_focus() -> Vector3:
	var focus := Vector3(29, 0, 31)
	var best := -1
	for unit: Soldier in main.sides[0].units:
		if not unit.targetable() or unit.enemy_dist > 2.0:
			continue
		var point := unit.nav_pos.lerp(unit.enemy.nav_pos, 0.5)
		var density: int = main.nearby_count(point, 3.0, 0) + main.nearby_count(point, 3.0, 1)
		if density > best:
			focus = point
			best = density
	return focus
