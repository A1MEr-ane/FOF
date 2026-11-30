extends Button
## Drawn as one card so scale, outline, portrait and its hit area move together.

const INK := Color("#141a2a")
const GOLD := Color("#8f7953")
const BRIGHT_GOLD := Color("#eed29a")
const FIRE := Color("#55dac1")
const TEXT := Color("#ece5d5")
const POOR := Color("#c38988")

var motion: Dictionary
var font: Font
var bold: Font
var portrait: Texture2D
var poor_portrait: Texture2D
var caption: String
var cost: String
var affordable := true
var selected := false
var lifted := 0.0
var entry_offset := 0.0
var hover := 0.0
var confirmation := 1.0
var hover_animation: Tween
var selection_animation: Tween
var confirmation_animation: Tween


func setup(title: String, price: String, texture: Image, regular: Font, strong: Font, settings: Dictionary) -> void:
	motion = settings
	font = regular
	bold = strong
	caption = title
	cost = price
	portrait = ImageTexture.create_from_image(texture)
	texture.adjust_bcs(0.54, 0.86, 0.0)
	poor_portrait = ImageTexture.create_from_image(texture)
	size = Vector2(float(motion.card_size[0]), float(motion.card_size[1]))
	pivot_offset = size * 0.5
	focus_mode = Control.FOCUS_NONE
	toggle_mode = true
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(animate_hover.bind(1.0))
	mouse_exited.connect(animate_hover.bind(0.0))


func animate_hover(target: float) -> void:
	if hover_animation != null:
		hover_animation.kill()
	hover_animation = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	hover_animation.tween_method(set_hover, hover, target, float(motion.hover_seconds))


func set_hover(value: float) -> void:
	hover = value
	update_scale()
	queue_redraw()


func enter(delay: float) -> void:
	modulate.a = 0.0
	entry_offset = 14.0
	position.y = entry_offset
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "modulate:a", 1.0, float(motion.enter_seconds)).set_delay(delay)
	tween.tween_method(set_entry_offset, entry_offset, 0.0, float(motion.enter_seconds)).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_entry_offset(value: float) -> void:
	entry_offset = value
	position.y = entry_offset - lifted


func set_lift(value: float) -> void:
	lifted = value
	position.y = entry_offset - lifted


func show_state(paid: bool, enabled: bool, chosen: bool) -> void:
	if affordable != paid:
		affordable = paid
		queue_redraw()
	disabled = not enabled
	set_pressed_no_signal(chosen)
	if selected == chosen:
		return
	selected = chosen
	queue_redraw()
	if selection_animation != null:
		selection_animation.kill()
	selection_animation = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	selection_animation.tween_method(set_lift, lifted, float(motion.card_raise) if selected else 0.0, float(motion.hover_seconds))


func confirm() -> void:
	if confirmation_animation != null:
		confirmation_animation.kill()
	confirmation_animation = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	confirmation_animation.tween_method(set_confirmation, confirmation, float(motion.confirm_scale), float(motion.confirm_press_seconds))
	confirmation_animation.tween_method(set_confirmation, float(motion.confirm_scale), 1.0, float(motion.confirm_release_seconds))


func set_confirmation(value: float) -> void:
	confirmation = value
	update_scale()
	queue_redraw()


func update_scale() -> void:
	scale = Vector2.ONE * lerpf(1.0, float(motion.hover_scale), hover) * confirmation


func _draw() -> void:
	if portrait == null:
		return
	var outline := GOLD.lerp(BRIGHT_GOLD, 1.0 if selected else hover * 0.70)
	if selected:
		for i in range(4, 0, -1):
			draw_rect(Rect2(Vector2.ZERO, size).grow(float(i)), Color(FIRE, 0.055), false, 2.0)
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var art_size := size.x - 2.0
	var plate := Rect2(1.0, 1.0, art_size, art_size)
	var light := 1.0 + float(motion.hover_brighten) * hover
	draw_texture_rect(portrait if affordable else poor_portrait, plate, false, Color(light, light, light))
	draw_rect(Rect2(1, size.y - 27.0, size.x - 2.0, 26.0), INK)
	draw_line(Vector2(7, size.y - 27.0), Vector2(size.x - 7.0, size.y - 27.0), Color(GOLD, 0.53), 1.0)
	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), outline, false, 1.0)
	var badge := Vector2(17, 17)
	draw_circle(badge, 12.5, Color("#173c40") if affordable else Color("#32282e"), true, -1, true)
	draw_arc(badge, 12.0, 0.0, TAU, 32, FIRE if affordable else Color(POOR, 0.62), 1.0, true)
	var digits := 14 if cost.length() < 4 else 10
	var text_width := bold.get_string_size(cost, HORIZONTAL_ALIGNMENT_LEFT, -1, digits).x
	draw_string(bold, badge + Vector2(-text_width * 0.5, 5.0 if digits == 14 else 3.5), cost,
		HORIZONTAL_ALIGNMENT_LEFT, -1, digits, Color.WHITE if affordable else POOR)
	text_width = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(font, Vector2((size.x - text_width) * 0.5, size.y - 8.5), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT)
