extends Node3D

const Data := preload("../data/catalog.gd")
const Campaign := preload("../run/campaign.gd")
const Battle := preload("../sim/battle.gd")
const Crowd := preload("crowd.gd")
const Effects := preload("effects.gd")
const FONT_PATH := "res://attempts/single_battle/hud/t56-sans.ttf"

const SIZE := Vector2i(1280, 720)
const INK := Color("#e0eee7")
const MUTED := Color("#a0b6ab")
const MINT := Color("#8fe8c2")
const GOLD := Color("#e7ba75")
const PANEL := Color("#111e1a")
const CARD := Color("#1c2d26")
const RULE := Color("#345448")
const SELL_RECT := Rect2(405, 570, 618, 126)
const BENCH_ORIGIN := Vector2(22, 594)
const BENCH_STRIDE := 62
const FIELD_TOP := 72.0
const FIELD_BOTTOM := 548.0

var game: Campaign
var preview: Battle
var initial_seed := -1
var camera: Camera3D
var camera_home: Vector3
var crowd: Crowd
var effects: Effects
var font: FontFile
var surface: Control
var hud: Control
var rail: Control
var market: Control
var modal: Control
var drag_layer: Control
var top_round: Label
var top_lives: Label
var top_fire: Label
var top_cap: Label
var battle_status: Label
var notice: Label
var hint: Label
var go_button: Button
var refresh_button: Button
var highlight: MeshInstance3D
var badges: Control
var sell_cover: Panel
var bench_highlight: Panel
var ghost: Control
var tween: Tween
var drag := {}
var shade: ColorRect
var clock := 0.0
var action_clock := 0.0
var accumulator := 0.0
var result_wait := 0.0
var speed_index := 0
var notice_until := 0.0
var manual := false


func _ready() -> void:
	var window := get_window()
	window.content_scale_size = SIZE
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	if initial_seed < 0:
		initial_seed = int(Time.get_unix_time_from_system())
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with("--seed="):
				initial_seed = int(arg.trim_prefix("--seed="))
	font = FontFile.new()
	font.data = FileAccess.get_file_as_bytes(FONT_PATH)
	make_world()
	make_interface()
	start_run(initial_seed)


func make_world() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#a3b1a2")
	add_child(world)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 27.0
	camera.v_offset = -1.8
	camera.position = Vector3(-3.85, 28, 36)
	add_child(camera)
	camera.look_at(Vector3(-3.85, 0, 0))
	camera_home = camera.position
	camera.current = true
	box(self, Vector3(0, -0.19, 0), Vector3(120, 0.25, 120), Color("#a1aea0"))
	var ground := Node3D.new()
	add_child(ground)
	var cell := float(Data.BOARD.cell)
	var columns := int(Data.BOARD.columns)
	var rows := int(Data.BOARD.rows)
	var gap := int(Data.BOARD.gap)
	box(ground, Vector3(0, -0.08, 0), Vector3(cell * columns + 0.65, 0.13, cell * (2 * rows + gap) + 0.65), Color("#506a5e"))
	box(ground, Vector3(0, -0.01, 0), Vector3(cell * columns + 0.30, 0.05, cell * (2 * rows + gap) + 0.30), Color("#9cac9c"))
	for side in 2:
		for y in rows:
			for x in columns:
				var point := Data.center(Vector2i(x, y), side)
				var color := Color("#adbfb0") if side == 0 else Color("#bbbbae")
				if (x + y) % 2 == 1:
					color = color.darkened(0.045)
				box(ground, Vector3(point.x, 0.017, point.y), Vector3(cell - 0.035, 0.015, cell - 0.035), color)
	for column in columns:
		var point := Data.center(Vector2i(column, 0), 0)
		box(ground, Vector3(point.x, 0.025, 0), Vector3(cell * 0.6, 0.01, 0.025), Color("#798b7e"))
	for x: float in [-1.0, 1.0]:
		var edge := x * (cell * columns * 0.5 + 0.11)
		for z: float in [-1.0, 1.0]:
			var tip := z * (cell * (2 * rows + gap) * 0.5 + 0.11)
			box(ground, Vector3(edge, 0.025, tip - z * 0.5), Vector3(0.07, 0.012, 1.0), Color("#d7e4d6"))
			box(ground, Vector3(edge - x * 0.5, 0.025, tip), Vector3(1.0, 0.012, 0.07), Color("#d7e4d6"))
	highlight = box(ground, Vector3.ZERO, Vector3(cell - 0.15, 0.014, cell - 0.15), MINT)
	highlight.hide()
	crowd = Crowd.new()
	add_child(crowd)
	crowd.setup()


func box(parent: Node3D, position: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.position = position
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func make_interface() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	surface = Control.new()
	surface.size = Vector2(SIZE)
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(surface)
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 16
	theme.set_color("font_color", "Label", INK)
	theme.set_color("font_color", "Button", INK)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", MUTED.darkened(0.27))
	theme.set_stylebox("normal", "Button", style(CARD, RULE, 5))
	theme.set_stylebox("hover", "Button", style(Color("#294437"), MINT.darkened(0.42), 5))
	theme.set_stylebox("pressed", "Button", style(Color("#355748"), MINT, 5))
	theme.set_stylebox("disabled", "Button", style(Color("#16231f"), Color("#283b33"), 5))
	theme.set_stylebox("focus", "Button", style(Color(0, 0, 0, 0), MINT, 5))
	theme.set_stylebox("panel", "TooltipPanel", style(PANEL, RULE, 5, 9))
	theme.set_color("font_color", "TooltipLabel", INK)
	surface.theme = theme
	effects = Effects.new()
	effects.camera = camera
	effects.font = font
	effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effects.size = Vector2(SIZE)
	surface.add_child(effects)
	hud = section(surface, Rect2(0, 0, 1280, 72), PANEL)
	label(hud, "亡者归航", Rect2(24, 13, 164, 43), 29)
	line(hud, Rect2(202, 19, 1, 34), RULE)
	top_round = label(hud, "", Rect2(222, 12, 420, 44), 18, MUTED)
	top_lives = label(hud, "", Rect2(698, 12, 146, 44), 18)
	top_fire = label(hud, "", Rect2(859, 12, 150, 44), 18, GOLD)
	top_cap = label(hud, "", Rect2(1039, 12, 220, 44), 18, MINT)
	rail = section(surface, Rect2(0, FIELD_TOP, 244, FIELD_BOTTOM - FIELD_TOP), Color("#17251f"))
	badges = Control.new()
	badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.add_child(badges)
	battle_status = label(surface, "", Rect2(971, 94, 282, 34), 19, Color("#273d31"))
	battle_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	notice = label(surface, "", Rect2(512, 83, 440, 54), 27, Color("#143e32"))
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_color_override("font_outline_color", Color("#c1d4c4"))
	notice.add_theme_constant_override("outline_size", 6)
	hint = label(surface, "", Rect2(270, 499, 790, 41), 16, INK)
	hint.add_theme_color_override("font_outline_color", PANEL)
	hint.add_theme_constant_override("outline_size", 8)
	hint.hide()
	market = section(surface, Rect2(0, FIELD_BOTTOM, 1280, 720 - FIELD_BOTTOM), PANEL)
	modal = Control.new()
	modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.size = Vector2(SIZE)
	surface.add_child(modal)
	drag_layer = Control.new()
	drag_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.add_child(drag_layer)


func style(background: Color, border: Color, radius: int, padding := 0) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = background
	result.border_color = border
	result.set_border_width_all(1)
	result.set_corner_radius_all(radius)
	result.content_margin_left = padding
	result.content_margin_right = padding
	result.content_margin_top = padding
	result.content_margin_bottom = padding
	return result


func place(control: Control, parent: Control, bounds: Rect2) -> void:
	control.position = bounds.position
	control.size = bounds.size
	parent.add_child(control)


func line(parent: Control, bounds: Rect2, color: Color) -> ColorRect:
	var node := ColorRect.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.color = color
	place(node, parent, bounds)
	return node


func section(parent: Control, bounds: Rect2, color: Color, border := Color(0, 0, 0, 0), radius := 0) -> Panel:
	var node := Panel.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", style(color, border, radius))
	place(node, parent, bounds)
	return node


func label(parent: Control, value: String, bounds: Rect2, pixels := 16, color := INK) -> Label:
	var node := Label.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.text = value
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size", pixels)
	node.add_theme_color_override("font_color", color)
	place(node, parent, bounds)
	return node


func centered(parent: Control, value: String, bounds: Rect2, pixels := 16, color := INK) -> Label:
	var node := label(parent, value, bounds, pixels, color)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return node


func button(parent: Control, value: String, bounds: Rect2, action: Callable) -> Button:
	var node := Button.new()
	node.text = value
	node.focus_mode = Control.FOCUS_NONE
	node.pressed.connect(action)
	place(node, parent, bounds)
	return node


func portrait(parent: Control, kind: String, bounds: Rect2) -> void:
	if not crowd.portraits.has(kind):
		return
	var node := TextureRect.new()
	node.texture = crowd.portraits[kind]
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(node, parent, bounds)


func empty(parent: Control) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func start_run(seed_value: int) -> void:
	game = Campaign.new(seed_value)
	effects.reset()
	accumulator = 0.0
	result_wait = 0.0
	notice.text = ""
	rebuild()


func rebuild() -> void:
	update_top()
	build_rail()
	build_market()
	build_modal()
	refresh_badges()
	hint.hide()
	preview = Battle.new(game.deployed(), game.enemy, game.levels, game.seed_value, game.attack_bonus, game.blast_bonus)


func update_top() -> void:
	top_round.text = "第 %s / %s 场     %s" % [game.round_index + 1, Data.ENEMIES.size(), Data.ENEMIES[game.round_index].name]
	top_lives.text = "命　%s" % ("◆".repeat(game.lives) + "◇".repeat(int(Data.RUN.lives) - game.lives))
	top_fire.text = "魂火　%d" % game.fire
	top_cap.text = "上场　%d / %d" % [game.deployed().size(), game.cap()]


func amount(key: String, level: int) -> String:
	var value := Data.value(key, level)
	if key in ["corpse_blast", "chain_blast", "big_blast", "raise", "rise_again", "dirge",
			"reaper", "soul_eater", "shield_wall", "vanguard"]:
		return "%s%%" % str(snappedf(value * 100, 0.01))
	return str(snappedf(value, 0.01))


func boon_note(key: String, level: int) -> String:
	var info: Dictionary = Data.BOONS[key]
	var text: String = info.note % amount(key, level)
	match key:
		"corpse_blast":
			text += " 范围 %.1f。" % float(info.radius)
		"grave_arrow":
			text += " 每层每秒 %d 点，持续 %d 秒。" % [info.damage, info.duration]
		"flashpoint":
			text += " 每层 %d 点。" % (int(info.damage) + (level - 1) * int(info.damage_growth))
		"shield_wall":
			text += " 上限 %d%%。" % roundi(float(info.cap) * 100.0)
		"big_blast":
			text += " 本局累计 %s%%。" % str(snappedf(game.blast_bonus * 100, 0.01))
		"soul_eater":
			text += " 本局累计 %s%%。" % str(snappedf(game.attack_bonus * 100, 0.01))
	return text


func build_rail() -> void:
	empty(rail)
	label(rail, "本局增益", Rect2(22, 15, 200, 35), 19)
	line(rail, Rect2(22, 54, 200, 1), RULE)
	if game.levels.is_empty():
		label(rail, "尚未选择增益", Rect2(22, 66, 200, 30), 14, MUTED)
	var list := ScrollContainer.new()
	place(list, rail, Rect2(19, 65, 207, 325))
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 7)
	list.add_child(stack)
	for key: String in game.levels:
		var info: Dictionary = Data.BOONS[key]
		var level: int = game.levels[key]
		var panel := section(stack, Rect2(), CARD, RULE, 4)
		panel.custom_minimum_size = Vector2(0, 36)
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.tooltip_text = boon_note(key, level)
		label(panel, "%s  %s" % ["/".join(info.paths), info.name], Rect2(9, 0, 154, 36), 15)
		label(panel, "Lv.%d" % level, Rect2(159, 0, 46, 36), 14, MINT)
	if game.phase == Campaign.PREP:
		label(rail, "拖动队伍布阵", Rect2(22, 400, 200, 23), 15, MUTED)
		label(rail, "拖到商店即可卖出", Rect2(22, 429, 200, 22), 14, MUTED)


func build_market() -> void:
	empty(market)
	var prep := game.phase == Campaign.PREP
	var origin := BENCH_ORIGIN - Vector2(0, FIELD_BOTTOM)
	label(market, "备战席", Rect2(23, 6, 343, 33), 17)
	for slot in int(Data.BOARD.bench):
		var bounds := Rect2(origin + Vector2(slot * BENCH_STRIDE, 0), Vector2(56, 104))
		var squad := game.unit_at(Vector2i(slot, -1))
		var card := section(market, bounds, CARD if not squad.is_empty() else Color("#16251f"), RULE, 5)
		if not squad.is_empty():
			portrait(card, squad.kind, Rect2(0, 2, 56, 65))
			centered(card, Data.UNITS[squad.kind].name, Rect2(0, 64, 56, 20), 14)
			centered(card, "◆".repeat(squad.stars), Rect2(0, 82, 56, 17), 11, GOLD)
		else:
			centered(card, "•", Rect2(0, 1, 56, 102), 22, MUTED.darkened(0.4))
	label(market, "商店", Rect2(406, 6, 610, 33), 17)
	for slot in game.shop.size():
		var kind := game.shop[slot]
		var bounds := Rect2(405 + slot * 125, 46, 117, 104)
		if kind.is_empty():
			var panel := section(market, bounds, Color("#16251f"), RULE, 5)
			centered(panel, "已购", Rect2(0, 0, 117, 104), 14, MUTED)
			continue
		var shop_button := button(market, "", bounds, purchase.bind(slot))
		shop_button.disabled = not prep or not game.can_buy(slot)
		var spec: Dictionary = Data.UNITS[kind]
		if prep and game.merges_on_buy(kind):
			shop_button.add_theme_stylebox_override("normal", style(Color("#345047"), MINT, 6))
			centered(shop_button, "可合成", Rect2(3, 4, 55, 18), 12, MINT)
		portrait(shop_button, kind, Rect2(24, 3, 70, 68))
		label(shop_button, spec.name, Rect2(9, 75, 78, 23), 16)
		var cost := label(shop_button, "◆ %d" % spec.cost, Rect2(73, 75, 36, 23), 13, GOLD)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		shop_button.tooltip_text = unit_note(Data.squad(0, kind, 1, Vector2i.ZERO), 0, false)
	line(market, Rect2(1043, 24, 1, 125), RULE)
	refresh_button = button(market, "刷新　R　◆ %d" % Data.RUN.shop_cost, Rect2(1060, 47, 195, 39), refresh)
	refresh_button.disabled = not prep or game.fire < int(Data.RUN.shop_cost)
	go_button = button(market, "开打　空格", Rect2(1060, 94, 195, 57), take_action)
	go_button.add_theme_stylebox_override("normal", style(Color("#295947"), Color("#548d75"), 6))
	go_button.add_theme_font_size_override("font_size", 20)
	go_button.disabled = not prep or game.deployed().is_empty()
	battle_status.text = "王国军" if prep else ""
	if game.phase in [Campaign.FIGHT, Campaign.AFTER]:
		refresh_button.hide()
		go_button.disabled = game.phase == Campaign.AFTER
		go_button.text = speed_text()
	sell_cover = section(market, Rect2(SELL_RECT.position - Vector2(0, FIELD_BOTTOM), SELL_RECT.size),
		Color(0.13, 0.31, 0.23, 0.96), MINT, 6)
	centered(sell_cover, "", Rect2(Vector2.ZERO, SELL_RECT.size), 21, MINT)
	sell_cover.hide()
	bench_highlight = section(market, Rect2(Vector2.ZERO, Vector2(56, 104)),
		Color(0.25, 0.72, 0.52, 0.25), MINT, 5)
	bench_highlight.hide()


func unit_note(squad: Dictionary, side: int, placed: bool) -> String:
	var spec: Dictionary = Data.UNITS[squad.kind]
	var star: int = squad.stars
	var count := int(spec.count[star - 1])
	var multiplier: float = spec.get("multipliers", Data.BATTLE.stars)[star - 1]
	var health := float(spec.hp) * multiplier * float(squad.get("hp_scale", 1.0))
	var attack := float(spec.attack) * multiplier * float(squad.get("attack_scale", 1.0))
	if side == 0:
		attack *= 1.0 + game.attack_bonus
		if squad.kind == "zombie":
			count += int(Data.value("horde", game.levels.get("horde", 0)))
		if placed and squad.cell.y >= 0:
			var bonus := Data.value("vanguard", game.levels.get("vanguard", 0))
			var rows := int(Data.BOONS.vanguard.rows)
			if squad.cell.y < rows:
				health *= 1.0 + bonus
			if squad.cell.y >= int(Data.BOARD.rows) - rows:
				attack *= 1.0 + bonus
	return "%s  %s　%d 人　生命 %s　攻击 %s　%s" % [spec.name, "◆".repeat(star), count,
		str(snappedf(health, 0.1)), str(snappedf(attack, 0.1)), spec.note]


func refresh_badges() -> void:
	empty(badges)
	for army in [game.deployed(), game.enemy]:
		for squad: Dictionary in army:
			var side := 1 if squad.id < 0 else 0
			var point := Data.center(squad.cell, side)
			var loc := effects.screen(point + Vector2(0, 0.83))
			var width := 62.0
			var panel := section(badges, Rect2(loc - Vector2(width * 0.5, 0), Vector2(width, 20.0)),
				Color("#233d33") if side == 0 else Color("#674d30"), Color(0, 0, 0, 0), 4)
			centered(panel, "%s %s" % [Data.UNITS[squad.kind].name, "◆".repeat(squad.stars)],
				Rect2(0, 0, width, 20.0), 10, INK)
	badges.visible = game.phase in [Campaign.PREP, Campaign.PICK]


func build_modal() -> void:
	empty(modal)
	if game.phase not in [Campaign.PICK, Campaign.END]:
		return
	shade = line(modal, Rect2(Vector2.ZERO, Vector2(SIZE)), Color(0.04, 0.10, 0.08, 0.72))
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	if game.phase == Campaign.PICK:
		var panel := section(modal, Rect2(196, 135, 888, 459), PANEL, RULE, 10)
		label(panel, "选择增益", Rect2(26, 17, 520, 56), 30)
		var context := "开局选择" if game.round_index == 0 else "第 %d 场获胜" % game.round_index
		label(panel, context, Rect2(29, 76, 370, 27), 15, MUTED)
		for index in game.offers.size():
			var key := game.offers[index]
			var info: Dictionary = Data.BOONS[key]
			var level := int(game.levels.get(key, 0))
			var next := mini(level + 1, int(Data.RUN.boon_cap))
			var card := button(panel, "", Rect2(27 + index * 280, 124, 272, 239), choose.bind(key))
			label(card, "/".join(info.paths), Rect2(20, 15, 221, 24), 14, MINT)
			label(card, info.name, Rect2(20, 46, 230, 42), 23)
			line(card, Rect2(20, 99, 231, 1), RULE)
			var note := label(card, boon_note(key, next), Rect2(20, 111, 232, 72), 15, MUTED)
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var upgrade := "Lv.%d" % next if level == 0 else "Lv.%d  →  Lv.%d" % [level, next]
			label(card, "已满级" if level == next else upgrade, Rect2(20, 195, 231, 27), 15, GOLD)
		var reroll := button(panel, "重抽　◆ %d" % Data.RUN.boon_cost, Rect2(28, 384, 179, 48), reroll_choices)
		reroll.disabled = game.fire < int(Data.RUN.boon_cost)
		label(panel, "魂火　%d" % game.fire, Rect2(231, 384, 160, 48), 17, GOLD)
	else:
		build_result()


func build_result() -> void:
	var panel := section(modal, Rect2(237, 105, 806, 520), PANEL, RULE, 10)
	label(panel, "王都已破" if game.won else "远征结束", Rect2(26, 17, 430, 60), 33)
	label(panel, "通过 %d / %d 场     最长连爆 %d     最大一击 %s" % [
		Data.ENEMIES.size() if game.won else game.round_index, Data.ENEMIES.size(), game.longest_chain,
		str(snappedf(game.max_hit, 0.1))], Rect2(28, 76, 744, 36), 18, GOLD)
	line(panel, Rect2(28, 125, 749, 1), RULE)
	label(panel, "队伍总伤害", Rect2(29, 137, 420, 38), 18)
	label(panel, "本局增益", Rect2(476, 137, 293, 38), 18)
	var stats := ScrollContainer.new()
	place(stats, panel, Rect2(27, 181, 421, 239))
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(list)
	for entry: Dictionary in game.ranking():
		var spec: Dictionary = Data.UNITS[entry.kind]
		var row := section(list, Rect2(), CARD, RULE, 4)
		row.custom_minimum_size = Vector2(0, 33)
		var unit_name: String = spec.name if entry.id != Battle.RAISED_SQUAD else "招魂丧尸"
		label(row, "#%d   %s %s" % [entry.id, unit_name, "◆".repeat(entry.stars)], Rect2(10, 0, 246, 33), 15)
		var damage := label(row, "%s" % str(snappedf(entry.damage, 0.1)), Rect2(260, 0, 137, 33), 15, MINT)
		damage.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var list_text := PackedStringArray()
	for key: String in game.levels:
		list_text.append("%s Lv.%d" % [Data.BOONS[key].name, game.levels[key]])
	var notes := label(panel, "　".join(list_text), Rect2(476, 181, 299, 226), 16, MUTED)
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	button(panel, "再来一局", Rect2(28, 441, 217, 49), func() -> void: start_run(game.seed_value + 1))


func choose(key: String) -> void:
	if game.choose(key):
		rebuild()


func reroll_choices() -> void:
	if game.reroll():
		update_top()
		build_modal()


func purchase(slot: int) -> void:
	if game.buy(slot):
		rebuild()


func refresh() -> void:
	if game.refresh():
		update_top()
		build_market()


func speed_text() -> String:
	return "速度　%d×" % int(Data.BATTLE.speeds[speed_index])


func take_action() -> void:
	if game.phase == Campaign.FIGHT:
		speed_index = (speed_index + 1) % Data.BATTLE.speeds.size()
		go_button.text = speed_text()
	elif game.phase == Campaign.PREP and drag.is_empty() and game.start(true):
		begin_battle(true)


func begin_battle(predict: bool) -> void:
	effects.reset()
	effects.battle = game.battle
	if predict:
		mark_largest_hits()
	accumulator = 0.0
	action_clock = 0.0
	result_wait = 0.0
	speed_index = 0
	notice.text = ""
	build_market()
	build_rail()
	hint.hide()
	badges.hide()


func mark_largest_hits() -> void:
	var prediction := Battle.new(game.deployed(), game.enemy, game.levels, game.battle_seed,
		game.attack_bonus, game.blast_bonus)
	prediction.sample_damage = true
	while prediction.outcome.is_empty():
		prediction.advance(90)
	var hits := prediction.damage_samples
	var indices: Array[int] = []
	indices.resize(hits.size())
	for index in hits.size():
		indices[index] = index
	indices.sort_custom(func(a: int, b: int) -> bool: return hits[a] > hits[b] if hits[a] != hits[b] else a < b)
	var count := floori(hits.size() * float(Data.RULES.view.damage_fraction))
	for rank in count:
		effects.largest[indices[rank] + 1] = true


func finish_battle() -> void:
	game.settle()
	effects.reset()
	effects.queue_redraw()
	if game.phase == Campaign.PREP:
		notice.text = "再战同一敌阵"
		notice_until = clock + 1.9
	elif game.phase != Campaign.END:
		notice.text = ""
	rebuild()


func advance_visual_tick(steps := 1) -> void:
	for _step in steps:
		if game.phase != Campaign.FIGHT:
			break
		action_clock += Data.STEP
		effects.clock = action_clock
		game.advance()
		effects.collect(game.battle.events)
		if game.phase == Campaign.AFTER:
			go_button.disabled = true
			result_wait = float(Data.RULES.view.result_delay)
			break


func _process(delta: float) -> void:
	if game == null:
		return
	clock += delta
	if not manual:
		if game.phase == Campaign.FIGHT:
			accumulator += minf(delta, 0.25) * float(Data.BATTLE.speeds[speed_index])
			while accumulator >= Data.STEP and game.phase == Campaign.FIGHT:
				advance_visual_tick()
				accumulator -= Data.STEP
		elif game.phase == Campaign.AFTER:
			result_wait -= delta
			action_clock += delta
			if result_wait <= 0.0:
				finish_battle()
	draw_current(delta)


func draw_current(delta: float) -> void:
	crowd.animate_portraits(clock)
	if game.phase in [Campaign.FIGHT, Campaign.AFTER]:
		var sim := game.battle
		var effect_tick := sim.tick + roundi(maxf(0.0, action_clock - sim.tick * Data.STEP) / Data.STEP)
		crowd.draw_armies(sim.units, effect_tick, action_clock, effects.leaps, true)
		effects.update_fx(action_clock)
		var shake := effects.shake
		effects.shake = move_toward(shake, 0.0, delta * 0.9)
		camera.position = camera_home + Vector3(sin(action_clock * 83.0) * shake, cos(action_clock * 67.0) * shake * 0.4, 0)
		battle_status.text = "天快亮了" if sim.dawn else "%05.1f 秒" % (sim.tick * Data.STEP)
		if effects.chain > 0 and action_clock < effects.chain_time:
			notice.text = "连爆 ×%d" % effects.chain
		else:
			notice.text = ""
		update_battle_hover(surface.get_local_mouse_position())
	else:
		camera.position = camera_home
		crowd.draw_armies(preview.units, 0, clock, {}, false)
		if clock >= notice_until:
			notice.text = ""
		if game.phase == Campaign.PREP:
			update_pointer(surface.get_local_mouse_position())


func update_battle_hover(point: Vector2) -> void:
	hint.hide()
	if point.x < 244.0 or point.y < FIELD_TOP or point.y >= FIELD_BOTTOM:
		return
	var nearest
	var best := 18.0 * 18.0
	for army: Array in game.battle.armies:
		for unit in army:
			if unit.hp <= 0.0:
				continue
			var distance := point.distance_squared_to(effects.screen(unit.pos, 0.75))
			if distance < best:
				best = distance
				nearest = unit
	if nearest == null:
		return
	var count := 0
	for unit in game.battle.armies[nearest.side]:
		if unit.hp > 0.0 and unit.squad == nearest.squad and unit.kind == nearest.kind:
			count += 1
	var attack: float = nearest.attack * (1.0 + game.battle.attack_bonus if nearest.side == 0 else 1.0)
	hint.text = "%s  %s　%d 人　生命 %s / %s　攻击 %s　%s" % [nearest.spec.name, "◆".repeat(nearest.stars), count,
		str(snappedf(nearest.hp, 0.1)), str(snappedf(nearest.max_hp, 0.1)), str(snappedf(attack, 0.1)), nearest.spec.note]
	hint.show()


func bench_cell(point: Vector2) -> Vector2i:
	for slot in int(Data.BOARD.bench):
		if Rect2(BENCH_ORIGIN + Vector2(slot * BENCH_STRIDE, 0), Vector2(56, 104)).has_point(point):
			return Vector2i(slot, -1)
	return Vector2i(-1, -1)


func board_cell(point: Vector2, side: int) -> Vector2i:
	if point.x < 244.0 or point.y < FIELD_TOP or point.y >= FIELD_BOTTOM:
		return Vector2i(-1, -2)
	var origin := camera.project_ray_origin(point)
	var normal := camera.project_ray_normal(point)
	var hit := origin + normal * ((0.03 - origin.y) / normal.y)
	var cell := float(Data.BOARD.cell)
	var x := floori(hit.x / cell + float(Data.BOARD.columns) * 0.5)
	var row := floori((hit.z if side == 0 else -hit.z) / cell - float(Data.BOARD.gap) * 0.5)
	var position := Vector2i(x, row)
	if row < 0 or not game.valid_cell(position):
		return Vector2i(-1, -2)
	return position


func nearest_cell(point: Vector2) -> Vector2i:
	var bench := bench_cell(point)
	return bench if bench.x >= 0 else board_cell(point, 0)


func update_pointer(point: Vector2) -> void:
	hint.hide()
	if not drag.is_empty() and drag.has("active"):
		var location := nearest_cell(point)
		var valid := game.can_move(drag.id, location)
		highlight.visible = location.y >= 0 and location.x >= 0
		if highlight.visible:
			var center := Data.center(location, 0)
			highlight.position = Vector3(center.x, 0.034, center.y)
			highlight.material_override.albedo_color = Color("#9bf6c7") if valid else Color("#dfad98")
		bench_highlight.visible = location.y == -1 and valid
		if bench_highlight.visible:
			bench_highlight.position = BENCH_ORIGIN + Vector2(location.x * BENCH_STRIDE, -FIELD_BOTTOM)
		sell_cover.visible = SELL_RECT.has_point(point)
		if sell_cover.visible:
			sell_cover.get_child(0).text = "卖出　◆ %d" % game.sell_value(game.by_id(drag.id))
		ghost.position = point - ghost.size * 0.5
		return
	highlight.hide()
	bench_highlight.hide()
	sell_cover.hide()
	var squad := game.unit_at(nearest_cell(point))
	if not squad.is_empty():
		hint.text = unit_note(squad, 0, true)
		hint.show()
		return
	var enemy_cell := board_cell(point, 1)
	for enemy: Dictionary in game.enemy:
		if enemy.cell == enemy_cell:
			hint.text = unit_note(enemy, 1, true)
			hint.show()
			break


func _input(event: InputEvent) -> void:
	if game == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE and game.phase in [Campaign.PREP, Campaign.FIGHT]:
			take_action()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R and game.phase in [Campaign.PREP, Campaign.PICK]:
			if game.phase == Campaign.PICK:
				reroll_choices()
			else:
				refresh()
			get_viewport().set_input_as_handled()
	if game.phase != Campaign.PREP:
		return
	var point := surface.get_local_mouse_position()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var squad := game.unit_at(nearest_cell(point))
			if not squad.is_empty():
				drag = {"id": squad.id, "start": point, "cell": squad.cell}
				get_viewport().set_input_as_handled()
		elif not drag.is_empty():
			end_drag(point)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and not drag.is_empty() and not drag.has("active"):
		if point.distance_to(drag.start) >= 5.0:
			begin_drag(point)


func begin_drag(point: Vector2) -> void:
	if tween != null:
		tween.kill()
	empty(drag_layer)
	var squad := game.by_id(drag.id)
	drag["active"] = true
	ghost = section(drag_layer, Rect2(point - Vector2(44, 46), Vector2(88, 92)), Color("#244338"), MINT, 7)
	portrait(ghost, squad.kind, Rect2(9, 0, 70, 65))
	centered(ghost, "%s %s" % [Data.UNITS[squad.kind].name, "◆".repeat(squad.stars)], Rect2(1, 64, 86, 24), 13)


func end_drag(point: Vector2) -> void:
	var previous := drag
	drag = {}
	highlight.hide()
	bench_highlight.hide()
	sell_cover.hide()
	if not previous.has("active"):
		return
	var accepted := game.sell(previous.id) if SELL_RECT.has_point(point) else game.move(previous.id, nearest_cell(point))
	if accepted:
		empty(drag_layer)
		rebuild()
	else:
		var source: Vector2i = previous.cell
		var home := BENCH_ORIGIN + Vector2(source.x * BENCH_STRIDE + 28, 53) if source.y < 0 else effects.screen(Data.center(source, 0))
		tween = create_tween()
		tween.tween_property(ghost, "position", home - ghost.size * 0.5, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_callback(empty.bind(drag_layer))
