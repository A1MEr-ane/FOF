extends Control

const Card := preload("deployment_card.gd")
const INK := Card.INK
const GOLD := Card.GOLD
const TEXT := Card.TEXT
const FIRE := Card.FIRE
const DAWN := Color("#eac58a")
const FONT_PATH := "res://attempts/single_battle/hud/t56-sans.ttf"
const CARD_ROOT := "res://art/units/cards/"
const CLOCK_SIZE := Vector2(218, 62)
const SPEED_SIZE := Vector2(55, 39)
const CARD_GAP := 10.0

class DawnDial extends Control:
	var fraction := 0.0
	var pulse := 0.0

	func _draw() -> void:
		draw_style_box(BattleHudSurface.panel, Rect2(Vector2.ZERO, size))
		const LEFT := 18.0
		var span := size.x - LEFT * 2.0
		var step := span / 32.0
		for i in 32:
			var start := LEFT + i * step
			draw_line(Vector2(start, 48), Vector2(start + step + 0.1, 48),
				Color("#283b67").lerp(DAWN, float(i) / 31.0), 2.0)
		var center := Vector2(LEFT + span * fraction, 48)
		draw_circle(center, 3.1 + pulse, TEXT.lerp(DAWN, fraction), true, -1, true)

class FireGauge extends Control:
	var value := 0.0
	var capacity := 1.0
	var clock := 0.0
	var bold: Font

	func _draw() -> void:
		draw_style_box(BattleHudSurface.panel, Rect2(Vector2.ZERO, size))
		var fill := Rect2(38, 14, size.x - 145.0, 8)
		draw_rect(fill.grow(1.0), Color(GOLD, 0.68), false, 1.0)
		draw_rect(fill, Color("#182c3b"))
		var ratio := clampf(value / capacity, 0.0, 1.0)
		if ratio > 0.0:
			fill.size.x *= ratio
			draw_rect(fill, Color("#3baf9e"))
			draw_rect(Rect2(fill.position, Vector2(fill.size.x, 1.0)), FIRE)
			var glow := fill.end.x - 1.0
			draw_line(Vector2(glow, 13), Vector2(glow, 23), Color(FIRE, 0.78), 1.0)
			for i in 3:
				var phase := fposmod(clock * (0.55 + 0.08 * i) + float(i) / 3.0, 1.0)
				draw_circle(Vector2(glow + sin(TAU * phase + i) * (2.0 + i), 17.0 - phase * 10.0),
					1.4 - phase * 0.65, Color(FIRE, sin(phase * PI) * 0.68), true, -1, true)
		var origin := Vector2(18, 18)
		draw_colored_polygon(PackedVector2Array([origin + Vector2(-7, 3), origin + Vector2(-6, -2),
			origin + Vector2(-1, -5), origin + Vector2(2, -11), origin + Vector2(3, -3),
			origin + Vector2(7, 0), origin + Vector2(7, 5), origin + Vector2(2, 9), origin + Vector2(-3, 9)]), FIRE)
		draw_colored_polygon(PackedVector2Array([origin + Vector2(-2, 6), origin + Vector2(1, 0),
			origin + Vector2(4, 5), origin + Vector2(2, 8)]), Color("#e3fff2"))
		var text := "%d / %d" % [floori(value), int(capacity)]
		var width := bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(bold, Vector2(size.x - 13.0 - width, 24), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)

class BattleHudSurface:
	static var panel: StyleBoxFlat = surface(INK, GOLD, 0.0, true)

	static func surface(color: Color, border: Color, margin: float, around := false) -> StyleBoxFlat:
		var style := StyleBoxFlat.new()
		style.bg_color = color
		style.border_color = border
		style.border_width_top = 1
		style.border_width_bottom = 1
		if around:
			style.border_width_left = 1
			style.border_width_right = 1
		style.set_content_margin_all(margin)
		return style

var settings: Dictionary
var bold: Font
var cards := {}
var card_row: Control
var clock_label: Label
var clock_digits: Label
var dawn: DawnDial
var fire_bar: FireGauge
var speed_button: Button
var briefing: PanelContainer
var restart_battle: Callable
var battle_clock := 0.0
var warned := false
var warning_start := 0.0
var hud_scale := 1.0
var confirm_sound: AudioStreamPlayer


func setup(motion: Dictionary, roster: Array, prices: Dictionary, toggle_speed: Callable, show_deployment: bool) -> void:
	settings = motion
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = battle_theme()
	dawn = DawnDial.new()
	dawn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dawn.size = CLOCK_SIZE
	add_child(dawn)
	clock_label = clock_part("距天亮", Vector2(26, 8), Vector2(70, 33), 16, theme.default_font)
	clock_digits = clock_part("", Vector2(101, 7), Vector2(91, 33), 25, bold)
	clock_digits.pivot_offset = clock_digits.size * 0.5

	var width := (float(settings.card_size[0]) + CARD_GAP) * roster.size() - CARD_GAP
	card_row = Control.new()
	card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_row.size = Vector2(width, float(settings.card_size[1]))
	add_child(card_row)
	fire_bar = FireGauge.new()
	fire_bar.size = Vector2(width, 36)
	fire_bar.bold = bold
	fire_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fire_bar)

	confirm_sound = AudioStreamPlayer.new()
	confirm_sound.stream = confirm_tone()
	confirm_sound.volume_db = -20.0
	add_child(confirm_sound)
	for i in roster.size():
		var entry: Array = roster[i]
		var kind: String = entry[0]
		var id := "zombie" if kind == "ghost" else kind
		var path := CARD_ROOT.path_join(id + "_256.png")
		var image := Image.load_from_file(path)
		var card := Card.new()
		card_row.add_child(card)
		card.setup(entry[1], str(roundi(float(prices[kind]))), image, theme.default_font, bold, settings)
		card.name = id.capitalize()
		card.tooltip_text = "%s · %s  [%d]" % [entry[1], entry[2], i + 1]
		card.position.x = i * (float(settings.card_size[0]) + CARD_GAP)
		cards[kind] = card

	speed_button = Button.new()
	speed_button.size = SPEED_SIZE
	speed_button.focus_mode = Control.FOCUS_NONE
	speed_button.tooltip_text = "切换倍速  [Tab]"
	speed_button.add_theme_font_override("font", bold)
	speed_button.add_theme_font_size_override("font_size", 20)
	speed_button.pressed.connect(toggle_speed)
	add_child(speed_button)
	speed_button.visible = show_deployment
	card_row.visible = show_deployment
	fire_bar.visible = show_deployment
	resized.connect(layout)
	layout()


func show_lighthouse_briefing() -> void:
	briefing = PanelContainer.new()
	briefing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	briefing.add_theme_stylebox_override("panel", BattleHudSurface.surface(INK, GOLD, 10, true))
	var message := Label.new()
	message.text = "天亮前占领灯塔院子\n1–4 选兵，左键在海面或滩头部署\n用巫妖在坡脚压制枪阵"
	briefing.add_child(message)
	add_child(briefing)
	layout()


func _unhandled_key_input(event: InputEvent) -> void:
	if restart_battle.is_valid() and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_viewport().set_input_as_handled()
		restart_battle.call_deferred()


func battle_theme() -> Theme:
	var skin := Theme.new()
	var font := FontFile.new()
	font.data = FileAccess.get_file_as_bytes(FONT_PATH)
	bold = FontVariation.new()
	bold.base_font = font
	bold.variation_embolden = 0.62
	skin.default_font = font
	skin.default_font_size = 15
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		skin.set_color(state, "Button", TEXT)
	skin.set_color("font_disabled_color", "Button", Color("#82798b"))
	skin.set_color("font_color", "Label", TEXT)
	skin.set_color("font_color", "TooltipLabel", TEXT)
	skin.set_stylebox("normal", "Button", BattleHudSurface.surface(INK, GOLD, 8, true))
	skin.set_stylebox("hover", "Button", BattleHudSurface.surface(Color("#202b3f"), DAWN, 8, true))
	skin.set_stylebox("pressed", "Button", BattleHudSurface.surface(Color("#293442"), DAWN, 8, true))
	skin.set_stylebox("disabled", "Button", BattleHudSurface.surface(INK, Color("#4d4656"), 8, true))
	skin.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	skin.set_stylebox("panel", "TooltipPanel", BattleHudSurface.surface(INK, GOLD, 7))
	return skin


func clock_part(value: String, at: Vector2, extent: Vector2, font_size: int, font: Font) -> Label:
	var part := Label.new()
	part.text = value
	part.position = at
	part.size = extent
	part.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	part.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	part.add_theme_font_override("font", font)
	part.add_theme_font_size_override("font_size", font_size)
	dawn.add_child(part)
	return part


func layout() -> void:
	hud_scale = minf(size.y / float(settings.design_height), size.x / 640.0)
	for control in [dawn, card_row, fire_bar, speed_button]:
		control.scale = Vector2.ONE * hud_scale
	dawn.position = Vector2((size.x - CLOCK_SIZE.x * hud_scale) * 0.5, 19.0 * hud_scale).round()
	card_row.position = Vector2((size.x - card_row.size.x * hud_scale) * 0.5,
		size.y - (card_row.size.y + 20.0) * hud_scale).round()
	fire_bar.position = card_row.position - Vector2(0, (fire_bar.size.y + 18.0) * hud_scale)
	speed_button.position = (size - (SPEED_SIZE + Vector2(22, 20)) * hud_scale).round()
	if briefing != null:
		briefing.scale = Vector2.ONE * hud_scale
		var position_hint := Vector2(22, 19) * hud_scale
		if position_hint.x + briefing.get_combined_minimum_size().x * hud_scale >= dawn.position.x - 8.0 * hud_scale:
			position_hint.y += (CLOCK_SIZE.y + 8.0) * hud_scale
		briefing.position = position_hint.round()


func update_state(fire: float, capacity: float, now: float, night: float, speed: float) -> void:
	var remaining := ceili(maxf(0.0, night - now))
	clock_label.text = "距天亮"
	clock_digits.text = "%02d:%02d" % [remaining / 60, remaining % 60]
	var warning := remaining <= float(settings.dawn_warning_seconds)
	if warning and not warned:
		warning_start = battle_clock
	warned = warning
	var pulse := sin(PI * clampf((battle_clock - warning_start) / 0.42, 0.0, 1.0)) if warned else 0.0
	clock_digits.scale = Vector2.ONE * (1.0 + pulse * 0.055)
	clock_digits.add_theme_color_override("font_color", DAWN if warning else TEXT)
	dawn.fraction = clampf(now / night, 0.0, 1.0)
	dawn.pulse = pulse
	dawn.queue_redraw()
	fire_bar.value = fire
	fire_bar.capacity = capacity
	fire_bar.clock = battle_clock
	fire_bar.queue_redraw()
	speed_button.text = "%s×" % String.num(speed, 2)


func advance(delta: float) -> void:
	battle_clock += delta


func excluded_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = [dawn.get_global_rect()]
	for control in [card_row, fire_bar, speed_button]:
		if control.visible:
			rects.append(control.get_global_rect())
	if briefing != null and briefing.visible:
		rects.append(briefing.get_global_rect())
	return rects


static func confirm_tone() -> AudioStreamWAV:
	var tone := AudioStreamWAV.new()
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = 22050
	var samples := PackedByteArray()
	var duration := 0.12
	samples.resize(roundi(duration * tone.mix_rate) * 2)
	for i in samples.size() / 2:
		var t := float(i) / tone.mix_rate
		var envelope := minf(t / 0.004, 1.0) * exp(-35.0 * t)
		var wave := 0.66 * sin(TAU * 523.25 * t) + 0.34 * sin(TAU * 783.99 * t)
		samples.encode_s16(i * 2, roundi(wave * envelope * 32767.0))
	tone.data = samples
	return tone
