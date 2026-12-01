extends Node3D
## These cues follow actual combat transitions and only change the rendered pose.

const Soldier := preload("../siege_unit.gd")
const Feedback := preload("../units3d/feedback_fx.gd")
const SHADOW := preload("../units3d/ground_mark.gdshader")
const SPRITE_FLASH := preload("lighthouse_sprite_flash.gdshader")
const PIKE := preload("lighthouse_pike.gdshader")
const EYE := '<path d="M5 16Q32 -7 59 16Q32 39 5 16Z" fill="#fff0bd" stroke="#382d28" stroke-width="4"/><circle cx="32" cy="16" r="7" fill="#352825"/>'
const ARROW := '<path d="M5 11H36V4L59 16L36 28V21H5Z" fill="#dfebff" stroke="#283348" stroke-width="3" stroke-linejoin="round"/>'
const PANIC := '<path d="M26 4Q32 0 38 4L36 18H28Z" fill="#ffbb77" stroke="#472e27" stroke-width="2.5"/><circle cx="32" cy="25" r="4" fill="#ffbb77" stroke="#472e27" stroke-width="2.5"/>'
const DROP := '<path d="M9 20L55 12M9 20L17 12M9 20L19 24" fill="none" stroke="#d5b49e" stroke-width="3" stroke-linecap="round"/><path d="M48 8L61 11L50 18Z" fill="#ffeece"/>'
const STARS := '<path d="M34 1L36 11L46 14L36 17L34 28L31 17L21 14L31 11Z M15 3L17 8L23 10L17 12L15 17L13 12L7 10L13 8Z M50 17L52 22L58 24L52 26L50 31L48 26L42 24L48 22Z" fill="#ffe394" stroke="#5b3d28" stroke-width="1.5"/>'
const DUST_RING := '<ellipse cx="32" cy="16" rx="28" ry="12" fill="none" stroke="#dfc8a8" stroke-opacity="0.75" stroke-width="3" stroke-dasharray="13 3 7 3"/>'

var world
var config: Dictionary
var feedback: Feedback
var camera_axes := Basis.IDENTITY
var textures := {}
var shadow_mesh := QuadMesh.new()
var shadow_material := ShaderMaterial.new()
var pike_mesh := ArrayMesh.new()
var pike_material := ShaderMaterial.new()
var hit_stop: Dictionary[int, float] = {}
var drop_texture: Texture2D
var dust_texture: Texture2D
var effects: Array[Dictionary] = []
var clock := 0.0


func setup(battle, settings: Dictionary, particles: Feedback) -> void:
	world = battle
	config = settings
	feedback = particles
	textures = {"eye": texture(EYE), "return": texture(ARROW), "panic": texture(PANIC), "cavalry": texture(STARS)}
	drop_texture = texture(DROP)
	dust_texture = texture(DUST_RING)
	shadow_mesh.size = Vector2.ONE
	shadow_mesh.orientation = PlaneMesh.FACE_Y
	shadow_material.shader = SHADOW
	pike_material.shader = PIKE
	var quad := SurfaceTool.new()
	quad.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		quad.set_uv(uv)
		quad.add_vertex(Vector3((uv.x * 2.0 - 1.0) * 2.05, 0, uv.y * 2.05))
	pike_mesh = quad.commit()
	world.hooks.subscribe("hurt", on_hurt)


static func texture(body: String) -> Texture2D:
	var image := Image.new()
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="32" viewBox="0 0 64 32">' + body + '</svg>', 2.0)
	return ImageTexture.create_from_image(image)


func advance(delta: float) -> void:
	clock += delta
	for i in range(effects.size() - 1, -1, -1):
		var effect := effects[i]
		var age := clampf((clock - float(effect.start)) / float(effect.duration), 0.0, 1.0)
		var sprite: Sprite3D = effect.node
		if age >= 1.0:
			sprite.queue_free()
			effects.remove_at(i)
			continue
		sprite.position = effect.origin + effect.drift * age
		sprite.modulate.a = 1.0 - smoothstep(0.42, 1.0, age)
		if effect.ground:
			sprite.scale = Vector3(1.0, 2.2, 1.0) * lerpf(0.38, 1.35, age)
		else:
			sprite.basis = camera_axes.rotated(camera_axes.z, 0.5 + age * 3.2)


func on_hurt(payload: Dictionary) -> void:
	var unit: Soldier = payload.unit
	if payload.get("landing", false):
		spawn_effect(dust_texture, unit.nav_pos + Vector3.UP * 0.05, Vector3.ZERO, 0.38, 2.3, true)
	if payload.get("flank", false):
		hit_stop[unit.id] = clock + float(config.flank_hold_seconds)
		if feedback != null:
			var angle := unit.id * 2.4 + clock * 12.0
			for i in 4:
				var direction := Vector3(cos(angle + i * 1.4), 0.3 + 0.15 * i, sin(angle + i * 1.4))
				feedback.spawn(Feedback.ParticleKind.FRAGMENT, unit.nav_pos + Vector3.UP * 0.65,
					direction * 0.7, 0.26, Vector2(0.16, 0.36), Color("#ff6950"), angle)


func spawn_effect(art: Texture2D, point: Vector3, drift: Vector3, duration: float, width: float, on_ground: bool) -> void:
	var sprite := Sprite3D.new()
	sprite.texture = art
	sprite.pixel_size = width / float(art.get_width())
	sprite.rotation.x = -PI / 2.0 if on_ground else 0.0
	add_child(sprite)
	if not on_ground:
		sprite.basis = camera_axes
	sprite.position = point
	effects.append({"node": sprite, "start": clock, "duration": duration, "origin": point, "drift": drift, "ground": on_ground})


func marker_for(u: Soldier, now: float) -> String:
	if not u.targetable():
		return ""
	if u.faction == 0:
		return "eye" if u.beam_seen_until > now else ""
	if u.returning and now - u.departed_at < float(config.return_marker_seconds):
		return "return"
	if u.kind == "archer" and now - u.bow_pressed_at < 0.16:
		return "panic"
	if u.kind == "cavalry" and now < u.charge_recover_until:
		return "cavalry"
	return ""


func refresh_unit(u: Soldier, actor: Dictionary, position: Vector3, ground: Vector3, height: float, yaw: float, selected: bool) -> void:
	var now: float = world.time
	var cue := marker_for(u, now)
	var glyph: Sprite3D = actor.get("lighthouse_glyph")
	if not cue.is_empty():
		if glyph == null:
			glyph = Sprite3D.new()
			glyph.no_depth_test = true
			glyph.render_priority = 4
			actor.root.add_child(glyph)
			actor.lighthouse_glyph = glyph
		if actor.get("lighthouse_cue") != cue:
			glyph.texture = textures[cue]
			actor.lighthouse_cue = cue
		var width := 0.88 if cue == "eye" or cue == "return" else 0.97 if cue == "panic" else 0.56
		glyph.pixel_size = width / float(glyph.texture.get_width())
		glyph.position = Vector3(0, height + 0.40, 0.1)
		glyph.rotation.z = 0.0
		if cue == "return":
			var direction: Vector3 = u.anchor - position
			direction.y = 0.0
			glyph.rotation.z = atan2(direction.dot(camera_axes.y), direction.dot(camera_axes.x))
		elif cue == "panic":
			glyph.position.x = 0.07 * sin(now * 47.0 + u.id)
			glyph.rotation.z = 0.18 * cos(now * 42.0)
	if glyph != null:
		glyph.visible = not cue.is_empty()
	if u.kind == "pike":
		refresh_pike(u, actor, ground, yaw, selected)
	elif u.kind == "archer" and now - u.bow_dropped_at < 0.34 and actor.get("bow_drop_shown_at", -INF) != u.bow_dropped_at:
		actor.bow_drop_shown_at = u.bow_dropped_at
		spawn_effect(drop_texture, position + Vector3.UP * (height * 0.64), u.facing * 0.44 - Vector3.UP * height * 0.60,
			0.34, 0.68, false)


func refresh_pike(u: Soldier, actor: Dictionary, ground: Vector3, yaw: float, selected: bool) -> void:
	var braced: bool = u.targetable() and ground.is_finite() and u.pike_braced() and not u.retreating
	var notice: bool = braced and (selected or undead_near(u.nav_pos))
	var fan: MeshInstance3D = actor.get("pike_fan")
	if notice:
		if fan == null:
			fan = MeshInstance3D.new()
			fan.mesh = pike_mesh
			fan.material_override = pike_material
			fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			actor.root.add_child(fan)
			actor.pike_fan = fan
		fan.global_transform = Transform3D(Basis(Vector3.UP, yaw), ground + Vector3.UP * 0.055)
	if fan != null:
		fan.visible = notice
	# Spawn only after a real stop-to-brace transition.
	if braced and actor.get("pike_was_moving", false):
		if feedback != null:
			var forward := Vector3(sin(yaw), 0.0, cos(yaw))
			var tip := ground + Vector3.UP * 0.67 + forward * 1.12
			feedback.spawn(Feedback.ParticleKind.FRAGMENT, tip, forward * 0.28, 0.20,
				Vector2(0.085, 0.52), Color("#fff0ba"), PI * 0.38)
		actor.pike_was_moving = false
	elif not braced and u.targetable():
		actor.pike_was_moving = true


func undead_near(at: Vector3) -> bool:
	for u: Soldier in world.sides[0].units:
		if u.nav_pos.distance_squared_to(at) <= 16.0 and u.targetable():
			return true
	return false

func refresh_sprite_effects(actor: Dictionary, floor: Vector3, height: float, shadow_scale: float,
		death_progress: float, beam_flash: float) -> void:
	var sprite: Sprite3D = actor.sprite
	if beam_flash > 0.0:
		if not actor.has("sprite_flash"):
			var material := ShaderMaterial.new()
			material.shader = SPRITE_FLASH
			actor.sprite_flash = material
		sprite.material_override = actor.sprite_flash
		var atlas := sprite.texture as AtlasTexture
		sprite.material_override.set_shader_parameter("art", atlas.atlas if atlas != null else sprite.texture)
		sprite.material_override.set_shader_parameter("strength", beam_flash)
	elif sprite.material_override != null:
		sprite.material_override = null
	var mark: MeshInstance3D = actor.get("lighthouse_shadow")
	if floor.is_finite() and death_progress < 0.99:
		if mark == null:
			mark = MeshInstance3D.new()
			mark.mesh = shadow_mesh
			mark.material_override = shadow_material
			mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			actor.root.add_child(mark)
			actor.lighthouse_shadow = mark
		var size := height * 0.92 * shadow_scale * (1.0 - death_progress)
		mark.global_transform = Transform3D(Basis.from_scale(Vector3(size, 1.0, size)), floor + Vector3.UP * 0.055)
	if mark != null:
		mark.visible = floor.is_finite() and death_progress < 0.99
