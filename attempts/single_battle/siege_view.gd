extends Node3D
## 单局展示与输入。部署、集结和法术指令排入模拟步。
const Observer = preload("res://attempts/single_battle/camera/observer.gd")
const BattleCamera = preload("res://attempts/single_battle/camera/battle_camera.gd")
const InkMesh = preload("res://attempts/single_battle/style_frame/ink_mesh.gd")
const PaintedField = preload("res://attempts/single_battle/painted_field.gd")
const Sprites = preload("res://attempts/single_battle/battle_sprites.gd")
const INK := Color("#131c2a")
const GOLD := Color("#c6aa74")
const TEXT := Color("#ece5d5")
const FIRE := Color("#67dbb8")
const CARDS := [
	["ghost", "普通丧尸", "残躯再起"],
	["assassin", "暗影刺客", "潜行背刺"],
	["giant", "缝合巨人", "破城横扫"],
	["lich", "巫妖", "冥火眩晕"],
]
enum Command { DEPLOY, RALLY, SPELL }

var main
var camera := BattleCamera.new()
var field: Node3D
var observer := Observer.new()
var sprites := Sprites.new()
var panel_style: StyleBoxFlat
var interface: Control
var spell_button: Button
var rally_button: Button
var clock_label: Label
var fire_label: Label
var fire_bar: ProgressBar
var hint: Label
var unit_cards := {}
var zone_markers := {}
var reinforcement_markers := {}
var deployment_line: MeshInstance3D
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
var actors := {}
var effect_nodes := {}
var command := Command.DEPLOY
var watch := false
var shot_times: Array = []
var shot_index := 0
var shot_pending := false
var screenshot_dir := ""
var zoom_capture := false

func setup(world) -> void:
	main = world
	watch = world.args.has("watch")
	observer.setup(main)
	add_child(camera)
	camera.setup(main.terrain, main.params.view)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#233546")
	add_child(environment)

	field = PaintedField.new()
	add_child(field)
	field.setup(main)
	for id in observer.ids:
		var marker := world_label(40)
		marker.position = ground(main.zone_point(id)) + Vector3.UP * 2.7
		zone_markers[id] = marker
	deployment_line = build_deployment_line()
	sprites.setup()
	preview = ring(FIRE, 1.0)
	rally_ring = ring(GOLD, float(main.params.economy.rally_radius))
	for name in ["frenzy", "weakness"]:
		markers[name] = ring(effect_color(name), float(main.params.spell[name].radius))
	build_ui()
	get_window().focus_exited.connect(cancel_pointer_actions)
	if main.capture_mode:
		zoom_capture = str(main.args.capture) == "t90"
		shot_times = [10, 10, 10] if zoom_capture else main.params.view.shot_times
		var default_dir := "res://shots/t90" if zoom_capture else "res://shots/t86"
		screenshot_dir = str(main.args.get("out", ProjectSettings.globalize_path(default_dir)))
		var error := DirAccess.make_dir_recursive_absolute(screenshot_dir)
		if error != OK:
			push_error("无法建立截图目录 " + screenshot_dir)
			get_tree().quit(3)
	refresh()

func cancel_deploy() -> void:
	main.manual_deploy_held = false
	main.manual_deploy_pos = Vector3.INF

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
	interface.theme = make_theme()

	var header := dock(0.0, 0.0, 0.0, 0.0, 18, 16, 0, 0)
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	header.add_child(top)
	clock_label = label_to(top, "", 15)

	var footer := dock(0.5, 1.0, 0.5, 1.0, -344, -134, 344, -16)
	var command_stack := VBoxContainer.new()
	command_stack.add_theme_constant_override("separation", 7)
	footer.add_child(command_stack)
	var row := HBoxContainer.new()
	command_stack.add_child(row)
	fire_label = label_to(row, "", 15)
	fire_label.add_theme_color_override("font_color", FIRE)
	fire_bar = ProgressBar.new()
	fire_bar.max_value = float(main.params.economy.capacity)
	fire_bar.show_percentage = false
	fire_bar.custom_minimum_size = Vector2(0, 5)
	fire_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fire_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fire_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fire_bar.add_theme_stylebox_override("background", surface(Color("#2a3c49")))
	fire_bar.add_theme_stylebox_override("fill", surface(FIRE))
	row.add_child(fire_bar)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 6)
	command_stack.add_child(controls)
	for i in CARDS.size():
		var entry: Array = CARDS[i]
		var kind: String = entry[0]
		var button := button_to(controls, "%d  %s\n%s 冥火" % [i + 1, entry[1], cost_text(main.phase_b.cost(kind))], select_kind.bind(kind))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.tooltip_text = entry[2]
		unit_cards[kind] = button
	rally_button = button_to(controls, "集结  F\n%s 冥火" % cost_text(float(main.params.economy.rally_cost)), select_command.bind(Command.RALLY))
	spell_button = button_to(controls, "", select_command.bind(Command.SPELL))
	rally_button.toggle_mode = true
	spell_button.toggle_mode = true
	hint = label_to(command_stack, "", 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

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
	if watch:
		footer.hide()

func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 15
	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color("#ffdf9b"))
	theme.set_color("font_disabled_color", "Button", Color("#7f8790"))
	theme.set_stylebox("normal", "Button", surface(Color("#1e2938"), Color("#43483f"), 8))
	theme.set_stylebox("hover", "Button", surface(Color("#303a44"), GOLD, 8))
	theme.set_stylebox("pressed", "Button", surface(Color("#42443b"), GOLD, 8))
	theme.set_stylebox("disabled", "Button", surface(Color("#1b2430"), Color("#323d48"), 8))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	panel_style = surface(Color(INK, 0.96), Color("#776748"), 12)
	return theme

static func surface(color: Color, border := Color.TRANSPARENT, margin := 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	if border.a > 0:
		style.border_width_top = 1
		style.border_width_bottom = 1
	style.set_content_margin_all(margin)
	return style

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
		get_tree().reload_current_scene()

func select_kind(kind: String) -> void:
	cancel_deploy()
	if main.phase_b.available(kind):
		main.selected_kind = kind
		command = Command.DEPLOY

func select_command(value: Command) -> void:
	cancel_deploy()
	var button := rally_button if value == Command.RALLY else spell_button
	if not button.disabled:
		command = Command.DEPLOY if command == value else value

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			cancel_deploy()
		elif pan_button != MOUSE_BUTTON_NONE and event.button_index == pan_button:
			if pan_button == MOUSE_BUTTON_RIGHT and not panning:
				command = Command.DEPLOY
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
				command = Command.DEPLOY
				cancel_deploy()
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
	return not watch and main.bot == null and main.outcome == main.Outcome.ACTIVE

func target_at(screen: Vector2) -> void:
	var p := mouse_world(screen)
	if command == Command.DEPLOY:
		main.manual_deploy_pos = p
		main.manual_deploy_held = true
		if main.can_deploy(p):
			main.queue_input("deploy", p)
			var step := float(main.params.simulation.step)
			main.next_manual_deploy = main.time + step + float(main.params.economy.deploy_interval)
		else:
			main.next_manual_deploy = main.time
	elif p.is_finite():
		main.queue_input("rally" if command == Command.RALLY else "spell", p)
		command = Command.DEPLOY

func update_camera_and_pointer(delta: float) -> void:
	camera.advance(delta)
	var screen := get_viewport().get_mouse_position()
	var aiming := can_play() and pan_button == MOUSE_BUTTON_NONE and get_viewport().gui_get_hovered_control() == null
	update_pointer(screen, aiming)

func update_pointer(screen: Vector2, aiming: bool) -> void:
	var p := mouse_world(screen) if aiming else Vector3.INF
	if main.manual_deploy_held:
		main.manual_deploy_pos = p
	var deploy_mode := command == Command.DEPLOY
	var valid: bool = main.can_deploy(p) if deploy_mode else p.is_finite()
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

func mouse_world(screen: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(screen)
	var normal := camera.project_ray_normal(screen)
	if not main.terrain.surfaces.is_empty():
		return main.terrain.pick_surface(origin, normal)
	var map: Dictionary = main.params.map
	var heights: Array = [map.base_height, map.highland_height, map.keep_height]
	for section in map.get("height_rects", []):
		heights.append(section.height)
	heights.sort()
	heights.reverse()
	for value in heights:
		var p = Plane(Vector3.UP, float(value)).intersects_ray(origin, normal)
		if p != null and main.terrain.is_walkable_at(p) and is_equal_approx(main.terrain.height_at(p), float(value)):
			return p
	return Vector3.INF

func refresh(alpha := 1.0) -> void:
	observer.poll()
	field.sync()
	refresh_units(alpha)
	refresh_effects()
	refresh_world_markers()
	refresh_hud()
	deployment_line.visible = (can_play() and command == Command.DEPLOY) or zoom_capture
	rally_ring.visible = main.rally_until > main.time and main.outcome == main.Outcome.ACTIVE
	rally_ring.position = ground(main.rally_pos) + Vector3.UP * 0.07
	for name in markers:
		var marker: MeshInstance3D = markers[name]
		marker.hide()
	for cast in main.spell_casts:
		if main.time < float(cast.until):
			var marker: MeshInstance3D = markers[cast.spell]
			marker.show()
			marker.position = ground(Vector3(cast.point[0], 0, cast.point[1])) + Vector3.UP * 0.09

func refresh_hud() -> void:
	var interactive := can_play()
	var remaining := ceili(maxf(0, float(main.params.simulation.night_seconds) - main.time))
	clock_label.text = "距破晓  %02d:%02d" % [remaining / 60, remaining % 60]
	fire_label.text = "冥火  %d / %d" % [floori(main.fire), int(main.params.economy.capacity)]
	fire_bar.value = main.fire
	for kind in unit_cards:
		var button: Button = unit_cards[kind]
		button.disabled = not interactive or not main.phase_b.available(kind) or main.fire < main.phase_b.cost(kind)
		button.set_pressed_no_signal(command == Command.DEPLOY and kind == main.selected_kind)
	rally_button.set_pressed_no_signal(command == Command.RALLY)
	rally_button.disabled = not interactive or main.fire < float(main.params.economy.rally_cost)
	var name: String = main.params.spell.active
	var left: int = int(main.params.spell.charges) - main.spell_uses
	spell_button.set_pressed_no_signal(command == Command.SPELL)
	spell_button.disabled = not interactive or left <= 0 or main.fire < float(main.params.spell[name].cost)
	spell_button.text = "%s G  %d/%d\n%s 冥火" % ["狂化" if name == "frenzy" else "虚弱", left, int(main.params.spell.charges), cost_text(float(main.params.spell[name].cost))]
	match command:
		Command.RALLY: hint.text = "点击地面集结  ·  右键取消"
		Command.SPELL: hint.text = "点击地面施法  ·  右键取消"
		_: hint.text = "边线外长按或左键拖动部署  ·  滚轮缩放  ·  右键拖动平移"
	if not main.input_events.is_empty() and main.step_number - int(main.input_events.back().step) < 40 and not main.input_events.back().accepted:
		hint.text = "指令未执行  ·  检查冥火、目标位置或法术剩余次数"
	end_panel.visible = main.outcome != main.Outcome.ACTIVE
	if main.won:
		result_label.text = "胜利\n%s" % ("主堡攻占 · 登船 %d" % main.escaped if main.retreat_started else "守军全歼")
	elif main.finished:
		result_label.text = "攻城失败\n破晓已至"
	escape_button.visible = main.presentation == main.Presentation.RETREAT

func build_deployment_line() -> MeshInstance3D:
	var mesh := InkMesh.new()
	var line: PackedVector2Array = main.terrain.deployment_line
	var drew_segment := false
	for i in line.size():
		var start := line[i]
		var end := line[(i + 1) % line.size()]
		var length := start.distance_to(end)
		var direction := (end - start) / length
		var side := Vector3(-direction.y, 0, direction.x) * 0.10
		for dash in ceili(length / 1.1):
			for part in 3:
				var from := float(dash) * 1.1 + float(part) * 0.22
				if from >= length:
					break
				var a := start + direction * from
				var b := start + direction * minf(from + 0.22, length)
				var p := Vector3(a.x, 0, a.y)
				var q := Vector3(b.x, 0, b.y)
				if not main.terrain.is_land_at((p + q) * 0.5):
					continue
				p = ground(p) + Vector3.UP * 0.08
				q = ground(q) + Vector3.UP * 0.08
				mesh.quad(p - side, p + side, q + side, q - side, Color.WHITE)
				drew_segment = true
	if drew_segment:
		return mesh.instance(self, "Deployment line", PaintedField.solid(FIRE))
	var empty := MeshInstance3D.new()
	add_child(empty)
	return empty

func world_label(font_size: int) -> Label3D:
	var marker := Label3D.new()
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.pixel_size = 0.018
	marker.font_size = font_size
	marker.outline_size = 10
	marker.outline_modulate = INK
	add_child(marker)
	return marker

func refresh_world_markers() -> void:
	for id in observer.ids:
		var marker: Label3D = zone_markers[id]
		var count: Array = observer.counts[id]
		var alert: Dictionary = observer.latest.get(id, {})
		var status := "%s · 亡%d / 守%d" % [observer.zone_status(id), count[0], count[1]]
		var caption := "%s\n%s" % [observer.labels[id], status]
		if not alert.is_empty():
			caption += "\n" + str(alert.message)
		marker.text = caption
		marker.modulate = GOLD if not alert.is_empty() else (FIRE if main.zones[id].owner == "ghost" else TEXT)

	for marker in reinforcement_markers.values():
		marker.hide()
	for u in main.sides[1].units:
		if not u.targetable() or not u.marching or u.retreating:
			continue
		var route: String = u.mission_from + ":" + u.assigned
		if not reinforcement_markers.has(route):
			var label := world_label(39)
			label.modulate = Color("#ffcf75")
			reinforcement_markers[route] = label
		var marker: Label3D = reinforcement_markers[route]
		if marker.visible and not marker.text.is_empty():
			continue
		var p: Vector3 = u.nav_pos if u.cave_until < 0.0 else u.cave_exit
		var goal: Vector3 = main.zone_point(u.assigned)
		var direction := Vector3(goal.x - p.x, 0, goal.z - p.z)
		var aim := Vector2(direction.dot(camera.basis.x), -direction.dot(camera.basis.y)).angle()
		var arrow: String = ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"][posmod(roundi(aim / (PI * 0.25)), 8)]
		marker.text = "%s 增援赴%s" % [arrow, observer.labels[u.assigned]]
		marker.position = ground(p) + Vector3.UP * 2.1
		marker.show()

func refresh_units(alpha: float) -> void:
	for u in main.units:
		var death_length := float(sprites.clip_for(u.kind, "death").get("duration", 0.45))
		var dead: bool = not u.alive and not u.escaped and u.anim_name == "death" and main.time < u.death_at + death_length
		var bones: bool = not dead and not u.alive and u.bones_until > main.time
		var visible_here: bool = (u.alive and u.cave_until < 0.0) or bones or dead
		if not visible_here:
			if actors.has(u.id):
				actors[u.id].root.queue_free()
				actors.erase(u.id)
			continue
		if not actors.has(u.id):
			var root := Node3D.new()
			add_child(root)
			var sprite := sprite_node(root)
			var stun := sprite_node(root)
			stun.texture = sprites.sample_tiles.stun
			stun.pixel_size = 0.005
			stun.position.y = 1.42
			stun.offset = Vector2(0, 0)
			actors[u.id] = {"root": root, "sprite": sprite, "stun": stun}
		var actor: Dictionary = actors[u.id]
		var sprite: Sprite3D = actor.sprite
		var action := "idle"
		var clock: float = main.time
		if dead:
			action = "death"
			clock = main.time - u.death_at
		elif bones:
			action = "bone_pile"
		else:
			action = pose_for(u)
			clock = main.time + float(u.id) * 0.13 if action in ["idle", "walk", "retreat", "stealth"] else u.anim_t
			if action == "hurt":
				clock = float(main.params.combat.animation_lengths.hurt) - (u.hurt_until - main.time)
		var art := sprites.appearance(u.kind, action, clock)
		sprite.texture = art.texture
		sprite.pixel_size = float(main.params.view.sprite_heights[u.kind]) / float(art.height)
		sprite.offset = Vector2(sprite.texture.get_width() * 0.5 - art.foot.x, art.foot.y - sprite.texture.get_height() * 0.5)
		var facing: Vector3 = -u.facing if not art.faces_right else u.facing
		sprite.flip_h = camera.basis.x.dot(facing) < 0
		if sprite.flip_h:
			sprite.offset.x = -sprite.offset.x
		var hop := 0.0
		var tilt := 0.0
		if not bones and not sprites.atlases.has(u.kind):
			if action in ["walk", "charge", "retreat", "stealth"]:
				hop = absf(sin(u.walked * 3.9)) * float(main.params.combat.hop_height)
			elif action in ["attack", "backstab", "slam", "sweep", "cast", "hurt", "parry", "charge_impact"]:
				tilt = sin(clampf(clock * 4.0, 0, PI)) * 0.19 * (-1 if sprite.flip_h else 1)
			elif action in ["fall", "down", "death", "launch"]:
				tilt = -1.05 * smoothstep(0.01, 0.24, clock)
		var root: Node3D = actor.root
		root.basis = camera.basis
		root.position = u.previous_pos.lerp(u.nav_pos, alpha) + Vector3.UP * hop
		sprite.rotation.z = tilt
		sprite.modulate = field.sprite_light
		if bones:
			sprite.modulate = Color("#afbaa8")
		elif u.kind == "assassin" and not main.phase_b.visible(u):
			sprite.modulate.a = 0.53
		if u.rallying:
			sprite.modulate = sprite.modulate.lerp(Color("#f1dab1", sprite.modulate.a), 0.35)
		if main.time < u.frenzy_until:
			sprite.modulate = sprite.modulate.lerp(effect_color("frenzy"), 0.35)
		elif main.time < u.weakness_until:
			sprite.modulate = sprite.modulate.lerp(effect_color("weakness"), 0.35)
		if dead and u.bones_until < 0.0:
			sprite.modulate.a *= 1.0 - smoothstep(death_length * 0.72, death_length, clock)
		actor.stun.visible = u.targetable() and u.faction == 1 and u.stun_until > main.time and u.spell_stun_until > main.time
		actor.stun.position.y = float(main.params.view.sprite_heights[u.kind]) * 0.88

func pose_for(u) -> String:
	if u.falling_until >= 0: return "launch"
	if u.retreating: return "retreat"
	if main.time < u.rise_until:
		if main.time >= u.down_until: return u.anim_name if u.anim_name == "reassemble" else "rise"
		return u.anim_name
	if main.time < u.hurt_until: return "hurt"
	if u.charge_target != null: return "charge"
	if u.anim_name in ["attack", "shoot", "backstab", "slam", "sweep", "cast", "parry", "clash", "charge_impact"]:
		var duration := float(sprites.clip_for(u.kind, u.anim_name).get("duration", 0.48))
		if u.anim_t < duration:
			return u.anim_name
	if u.walk_dir.length_squared() > 0.03:
		return "stealth" if u.kind == "assassin" and not main.phase_b.visible(u) else "walk"
	return "idle"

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
		if not effect_nodes.has(key):
			var sprite := sprite_node(self)
			var tile := "clash"
			match kind:
				"fire_bolt", "fire_impact", "reassemble", "frenzy", "weakness": tile = "fire"
				"dust", "sweep": tile = "dust"
			sprite.texture = sprites.sample_tiles[tile]
			sprite.pixel_size = 0.009 if kind == "fire_impact" else 0.005
			effect_nodes[key] = sprite
		var sprite: Sprite3D = effect_nodes[key]
		sprite.basis = camera.basis
		sprite.position = ground(a).lerp(ground(b), age) + Vector3.UP * (0.65 + sin(age * PI) * 0.32)
		if kind == "clash":
			sprite.position = a
		sprite.modulate = effect_color(kind)
		sprite.modulate.a = 1.0 - smoothstep(0.25, 1.0, age) if kind != "fire_bolt" else 1.0
		sprite.scale = Vector3.ONE * (0.75 + age * 0.65)
	for key in effect_nodes.keys():
		if not active.has(key):
			effect_nodes[key].queue_free()
			effect_nodes.erase(key)

static func effect_color(kind: String) -> Color:
	match kind:
		"frenzy", "reassemble", "fire_bolt", "fire_impact": return Color("#71ecc6")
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
	if zoom_capture and shot_index > 0:
		var point := camera.focus
		for u in main.sides[0].units:
			if u.kind == "ghost" and u.targetable():
				point = u.nav_pos
				break
		var zoom := lerpf(camera.closest_size, camera.full_size, 0.40) if shot_index == 1 else camera.closest_size
		camera.set_pose(point, zoom)
	await RenderingServer.frame_post_draw
	var name := "battle_seed%d_%03d.png" % [main.seed_value, int(shot_times[shot_index])]
	if zoom_capture:
		name = ["01-full-map.png", "02-mid-zoom.png", "03-close-zoom.png"][shot_index]
	var path := screenshot_dir.path_join(name)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		push_error("截图失败 " + path)
		get_tree().quit(3)
		return
	print("SHOT " + path)
	shot_index += 1
	shot_pending = false
	if zoom_capture and shot_index == shot_times.size():
		get_tree().quit()
