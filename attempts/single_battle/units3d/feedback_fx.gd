extends Node3D
## 受击与死亡钩子只读。粒子和镜头使用画面时间，随机数属于表现层。
const Soldier := preload("../siege_unit.gd")
const UnitBatches := preload("../battle_units3d.gd")
const DeathTiming := preload("death_timing.gd")
const DEATH_MATERIAL := preload("death_particles.gdshader")
const UNDEAD_RIM := UnitBatches.UNDEAD_RIM
const DEATH_LIMIT := 384
const SOUL_FLAME_PIXELS := 96
const MIN_HURT_INTERVAL := 0.30
const MAX_HURT_STRENGTH := 0.25

enum ParticleKind { DEATH_DUST, DUST, CHIP, FRAGMENT, BREACH_DUST, FRENZY }
enum DeathKind { EMBER, SOUL, RING }

class DeathParticle extends RefCounted:
	var kind: DeathKind
	var origin: Vector3
	var travel: Vector3
	var start: float
	var duration: float
	var size: Vector2
	var turn: float
	var shake := false

class Particle extends RefCounted:
	var sprite := Sprite3D.new()
	var effect_id := -1
	var kind: ParticleKind
	var origin: Vector3
	var travel: Vector3
	var elapsed: float
	var battle_start := -1.0
	var duration: float
	var size: Vector2
	var color: Color
	var turn: float

var config: Dictionary
var visual: Dictionary
var death: Dictionary
var frenzy: Dictionary
var sync_death_clock := false
var unit_stats: Dictionary
var display_position: Callable
var clock := 0.0
var hits: Dictionary[int, float] = {}
var tint_expirations: Array[float] = []
var observed_launches: Dictionary[int, float] = {}
var active: Array[Particle] = []
var available: Array[Particle] = []
var peak_count := 0
var death_peak := 0
var death_particles: Array[DeathParticle] = []
var death_batch: UnitBatches.Batch
var sparks_visible := 0
var flames_visible := 0
var rng := RandomNumberGenerator.new()
var camera_basis := Basis.IDENTITY
var dust: Texture2D
var shard: Texture2D
var shake_started := 0.0
var shake_duration := 0.0
var shake_amplitude := 0.0


func setup(world, tiles: Dictionary, display: Callable, view_params: Dictionary, follow_battle_time := false) -> void:
	config = view_params.feedback
	visual = view_params.reactions
	death = view_params.death
	frenzy = view_params.frenzy
	sync_death_clock = follow_battle_time
	unit_stats = world.params.units
	display_position = display
	rng.seed = world.seed_value
	var fire := ShaderMaterial.new()
	fire.shader = DEATH_MATERIAL
	fire.set_shader_parameter("soul_fire", soul_texture(tiles.fire, float(config.soul_glow_opacity) * 0.65))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	death_batch = UnitBatches.Batch.new(self, quad, fire, true)
	death_batch.allocate(DEATH_LIMIT)
	death_batch.flush()
	dust = tiles.dust
	shard = shard_texture()
	for i in int(config.particle_limit):
		var particle := Particle.new()
		particle.sprite.double_sided = false
		particle.sprite.hide()
		add_child(particle.sprite)
		available.append(particle)
	world.hooks.subscribe("hurt", on_hurt)
	world.hooks.subscribe("death", on_death)


func on_hurt(payload: Dictionary) -> void:
	var unit: Soldier = payload.unit
	var max_hp := float(unit_stats[unit.kind].hp)
	var knocked_down: bool = unit.anim_name == "fall" and unit.anim_t == 0.0 and unit.down_until > unit.main.time
	if (float(payload.damage) >= max_hp * float(config.hurt_damage_fraction)
			or unit.hp <= max_hp * float(config.hurt_low_hp_fraction) or knocked_down):
		start_flash(unit.id)


func start_flash(id: int) -> void:
	var seconds := float(config.hurt_seconds)
	if seconds > 0.0 and tint_expirations.size() < int(config.hurt_limit) and clock >= hits.get(id, -INF) + hurt_interval():
		hits[id] = clock
		tint_expirations.append(clock + seconds)


func hurt_interval() -> float:
	return maxf(MIN_HURT_INTERVAL, float(config.hurt_interval))


func unit_flash(unit: Soldier) -> float:
	# A hit can push a unit off a ledge in a later simulation step.
	if unit.fall_started >= 0.0 and unit.fall_started != observed_launches.get(unit.id, -1.0):
		observed_launches[unit.id] = unit.fall_started
		start_flash(unit.id)
	if not hits.has(unit.id):
		return 0.0
	var seconds := float(config.hurt_seconds)
	var age := clock - hits[unit.id]
	if age >= seconds:
		return 0.0
	return clampf(float(config.hurt_strength), 0.0, MAX_HURT_STRENGTH) * (1.0 - smoothstep(0.0, seconds, age))


func on_death(payload: Dictionary) -> void:
	var unit: Soldier = payload.unit
	var origin: Vector3 = display_position.call(unit.nav_pos)
	var large := unit.kind in ["giant", "cavalry"]
	var size := float(config.large_death_scale) if large else 1.0
	var died_at := float(unit.death_at if not unit.alive else unit.main.time)
	var starts := died_at if sync_death_clock else clock
	var land := DeathTiming.landing_time(unit.id)
	var contact := land - float(death.collapse_seconds) * (1.0 - (47.0 if unit.kind == "giant" else 45.0) / 60.0)
	if unit.faction == 1:
		spawn(ParticleKind.DEATH_DUST, origin + Vector3.UP * 0.13, Vector3(0, 0.12, 0),
			0.30, Vector2(0.50, 0.29) * size, Color(0.64, 0.51, 0.48, 0.32), 0.0, contact, died_at)
	else:
		var forward := DeathTiming.fall_direction(unit, payload.get("source"))
		var across := Vector3.UP.cross(forward)
		var dissolve := float(death.dissolve_seconds)
		var count := int(death.spark_count)
		var height := float(unit.main.params.view.sprite_heights.get(unit.kind, 1.5))
		for i in count:
			var phase := (i + 0.5) / float(count)
			var edge := forward * height * lerpf(0.14, 0.83, phase)
			edge += across * rng.randf_range(-0.24, 0.24) * size
			var drift := Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.48, 0.82),
				rng.randf_range(-0.12, 0.12))
			var spark := rng.randf_range(0.105, 0.155) * sqrt(size)
			add_death_particle(DeathKind.EMBER, origin + edge + Vector3.UP * 0.14,
				drift, starts + land + dissolve * lerpf(0.08, 0.71, phase),
				rng.randf_range(0.27, 0.42), Vector2(spark, spark * 1.72), rng.randf_range(-0.42, 0.42))
		add_death_particle(DeathKind.SOUL, origin + forward * 0.83 * size + Vector3.UP * 0.17,
			Vector3(0.14, 0.70, 0.05) * size, starts + land + dissolve * 0.79,
			float(death.flame_seconds), Vector2(0.23, 0.37) * sqrt(size), 0.19)
	if unit.kind == "giant":
		var ground := origin + Vector3.UP * 0.095
		add_death_particle(DeathKind.RING, ground, Vector3.ZERO, starts + contact, 0.33,
			Vector2.ONE * 2.1, 0.0, true)
	elif large:
		shake(float(config.large_death_shake_seconds), float(config.large_death_shake_amplitude))


func add_death_particle(kind: DeathKind, origin: Vector3, travel: Vector3, start: float,
		duration: float, size: Vector2, turn: float, shake_on_contact := false) -> void:
	if death_particles.size() >= DEATH_LIMIT:
		death_particles.pop_front()
	var particle := DeathParticle.new()
	particle.kind = kind
	particle.origin = origin
	particle.travel = travel
	particle.start = start
	particle.duration = duration
	particle.size = size
	particle.turn = turn
	particle.shake = shake_on_contact
	death_particles.append(particle)
	death_peak = maxi(death_peak, death_particles.size())


func draw_deaths(now: float) -> void:
	death_batch.count = 0
	sparks_visible = 0
	flames_visible = 0
	for i in range(death_particles.size() - 1, -1, -1):
		var particle := death_particles[i]
		var age := (now - particle.start) / particle.duration
		if age < 0.0:
			continue
		if age >= 1.0:
			death_particles.remove_at(i)
			continue
		if particle.shake:
			particle.shake = false
			shake(float(config.large_death_shake_seconds), float(config.large_death_shake_amplitude))
		var basis := camera_basis.rotated(camera_basis.z, particle.turn * age)
		var size := 1.0 - 0.76 * age
		var opacity := smoothstep(0.0, 0.13, age) * (1.0 - smoothstep(0.27, 1.0, age))
		var at := particle.origin + particle.travel * age
		match particle.kind:
			DeathKind.EMBER:
				sparks_visible += 1
			DeathKind.SOUL:
				flames_visible += 1
				at.x += sin(age * PI) * 0.12
			DeathKind.RING:
				basis = Basis(Vector3.RIGHT, -PI * 0.5)
				size = 0.43 + 0.57 * age
				opacity = 0.37 * (1.0 - smoothstep(0.06, 1.0, age))
		basis = basis.scaled_local(Vector3(particle.size.x * size, particle.size.y * size, 1.0))
		death_batch.push(Transform3D(basis, at), 0.0, opacity, 0.0, float(particle.kind))
	death_batch.flush()


func landing_dust(at: Vector3, height: float) -> void:
	spawn(ParticleKind.DUST, at + Vector3.UP * 0.08, Vector3(0.13, 0.16, 0.04) * height,
		float(visual.get("landing_dust_seconds", 0.34)), Vector2(0.75, 0.36) * height, Color("#c1ab9d"), 0.0)

func frenzy_particle(id: int, actor: Dictionary, head: Vector3, now: float, strength: float) -> void:
	var interval := float(frenzy.particle_interval)
	if not actor.has("frenzy_next"):
		actor.frenzy_next = now + fposmod(id * 0.618034, 1.0) * interval
	if now < float(actor.frenzy_next) or available.is_empty():
		return
	actor.frenzy_next = now + interval
	var drift := Vector3(rng.randf_range(-0.19, 0.19), rng.randf_range(0.38, 0.64),
		rng.randf_range(-0.19, 0.19))
	var origin := head + Vector3(drift.x, -0.08, drift.z) * 0.65
	spawn(ParticleKind.FRENZY, origin, drift, float(frenzy.particle_seconds),
		Vector2(0.09, 0.17), Color(Color(frenzy.particle_color), strength),
		rng.randf_range(-0.7, 0.7), 0.0, now)

func structure_hit(id: String, center: Vector3, tangent: Vector3, normal: Vector3, width: float) -> void:
	var origin := center + normal + tangent * rng.randf_range(-0.36, 0.36) * width + Vector3.UP * rng.randf_range(0.4, 0.9)
	var travel := normal * 0.48 + tangent * rng.randf_range(-0.5, 0.5) + Vector3.UP * 0.22
	var color := Color("#e4b782") if id == "gate" else Color("#d0d1ec")
	spawn(ParticleKind.CHIP, origin, travel, float(config.chip_seconds), Vector2(0.49, 0.29), color, rng.randf_range(-0.9, 0.9))


func structure_breached(id: String, center: Vector3, tangent: Vector3, normal: Vector3, width: float) -> void:
	var is_gate := id == "gate"
	var strength := 1.0 if is_gate else float(config.wall_breach_scale)
	var fragments := roundi(float(config.breach_fragments) * strength)
	var color := Color("#bb845e") if is_gate else Color("#9ea6c5")
	for i in fragments:
		var side := -1.0 if i % 2 == 0 else 1.0
		var origin := center + tangent * rng.randf_range(-0.43, 0.43) * width + Vector3.UP * rng.randf_range(0.5, 1.9) * strength
		var travel := (normal * side * rng.randf_range(1.1, 3.1) + tangent * rng.randf_range(-1.4, 1.4)) * strength
		var size := (Vector2(0.25, 0.97) if is_gate else Vector2(0.47, 0.54)) * rng.randf_range(0.75, 1.3)
		travel.y = center.y - origin.y + 0.14
		spawn(ParticleKind.FRAGMENT, origin, travel, float(config.fragment_seconds) * strength,
			size, color.lightened(rng.randf_range(-0.17, 0.22)), side * rng.randf_range(2.8, 5.8))
	var puffs := roundi(float(config.breach_dust_count) * strength)
	for i in puffs:
		var direction := Vector3(cos(TAU * i / puffs), 0, sin(TAU * i / puffs))
		var origin := center + Vector3.UP * 0.15 + direction * (width * 0.36 + 0.28)
		spawn(ParticleKind.BREACH_DUST, origin, (direction * 1.5 + Vector3.UP * 0.28) * strength,
			float(config.breach_dust_seconds) * strength, Vector2(1.17, 0.58) * strength,
			Color(1.27, 1.19, 1.14, 0.87), rng.randf_range(-0.3, 0.3))
	shake(float(config.breach_shake_seconds) * strength, float(config.breach_shake_amplitude) * strength)


func shake(seconds: float, amplitude: float) -> void:
	var remaining := 1.0 - clampf((clock - shake_started) / maxf(shake_duration, 0.001), 0.0, 1.0)
	if amplitude >= shake_amplitude * remaining * remaining:
		shake_started = clock
		shake_duration = seconds
		shake_amplitude = amplitude


func camera_offset() -> Vector2:
	var elapsed := clock - shake_started
	if elapsed >= shake_duration:
		return Vector2.ZERO
	var envelope := 1.0 - elapsed / shake_duration
	var angle := elapsed * TAU * float(config.shake_hz)
	return Vector2(sin(angle), -cos(angle)) * shake_amplitude * envelope * envelope


func spawn(kind: ParticleKind, origin: Vector3, travel: Vector3, seconds: float, size: Vector2,
		color: Color, turn: float, delay := 0.0, died_at := -1.0) -> void:
	if seconds <= 0.0:
		return
	var particle := take_particle()
	if particle == null:
		return
	particle.kind = kind
	particle.origin = origin
	particle.travel = travel
	particle.elapsed = -delay
	particle.battle_start = died_at + delay if sync_death_clock and died_at >= 0.0 else -1.0
	particle.duration = seconds
	particle.size = size
	particle.color = color
	particle.turn = turn
	particle.sprite.texture = shard if kind in [ParticleKind.FRAGMENT, ParticleKind.FRENZY] else dust
	particle.sprite.pixel_size = 1.0 / particle.sprite.texture.get_width()
	particle.sprite.render_priority = 1 if kind == ParticleKind.DEATH_DUST else 0
	draw_particle(particle, 0.0)
	particle.sprite.visible = delay <= 0.0


func take_particle() -> Particle:
	if available.is_empty() and active.is_empty():
		return null
	var particle: Particle = active.pop_front() if available.is_empty() else available.pop_back()
	particle.effect_id = -1
	active.append(particle)
	peak_count = maxi(peak_count, active.size())
	return particle


func begin_battle_dust(id: int) -> Particle:
	var particle := take_particle()
	if particle != null:
		particle.effect_id = id
		particle.sprite.texture = dust
		particle.sprite.pixel_size = 0.005
		particle.sprite.render_priority = 0
		particle.sprite.show()
	return particle


func end_battle_dust(particle: Particle, id: int) -> void:
	# An older effect may still reference the slot after a more recent effect took it.
	if particle.effect_id != id:
		return
	particle.effect_id = -1
	particle.sprite.hide()
	active.erase(particle)
	available.append(particle)


func advance(delta: float) -> void:
	clock += delta
	if not sync_death_clock:
		draw_deaths(clock)
	while not tint_expirations.is_empty() and tint_expirations.front() <= clock:
		tint_expirations.pop_front()
	var hit_lifetime := maxf(hurt_interval(), float(config.hurt_seconds))
	for id in hits.keys():
		if clock >= hits[id] + hit_lifetime:
			hits.erase(id)
	for i in range(active.size() - 1, -1, -1):
		var particle := active[i]
		if particle.effect_id < 0 and particle.battle_start < 0.0:
			update_particle(i, particle.elapsed + delta)


func advance_deaths(now: float) -> void:
	if sync_death_clock:
		draw_deaths(now)
	for i in range(active.size() - 1, -1, -1):
		var particle := active[i]
		if particle.effect_id < 0 and particle.battle_start >= 0.0:
			update_particle(i, now - particle.battle_start)


func update_particle(index: int, elapsed: float) -> void:
	var particle := active[index]
	particle.elapsed = elapsed
	if elapsed >= particle.duration:
		particle.sprite.hide()
		active.remove_at(index)
		available.append(particle)
	elif elapsed >= 0.0:
		draw_particle(particle, elapsed / particle.duration)
		particle.sprite.show()


func draw_particle(particle: Particle, age: float) -> void:
	var sprite := particle.sprite
	var fade := 1.0 - smoothstep(0.25, 1.0, age)
	var size := 1.0 + age * 0.75
	var at := particle.origin + particle.travel * age
	var turn := particle.turn * age
	match particle.kind:
		ParticleKind.FRAGMENT:
			var flight := minf(1.0, age / 0.69)
			at = particle.origin + particle.travel * flight
			at.y += 1.1 * 4.0 * flight * (1.0 - flight)
			size = 1.0
			turn = particle.turn * flight
			fade = 1.0 - smoothstep(0.68, 1.0, age)
		ParticleKind.CHIP:
			size = 1.0 - age * 0.48
			at.y += sin(age * PI) * 0.18
		ParticleKind.FRENZY:
			size = 1.0 - age * 0.59
			fade = smoothstep(0.0, 0.19, age) * (1.0 - smoothstep(0.25, 1.0, age))
	sprite.position = at
	sprite.basis = camera_basis.rotated(camera_basis.z, turn).scaled_local(
		Vector3(particle.size.x * size, particle.size.y * size, 1.0))
	sprite.modulate = Color(particle.color, particle.color.a * fade)


static func soul_texture(fire: Texture2D, glow_opacity: float) -> Texture2D:
	# Bake the halo and the flame into one texture shared by the pooled sprites.
	var flame := fire.get_image()
	flame.resize(SOUL_FLAME_PIXELS, SOUL_FLAME_PIXELS, Image.INTERPOLATE_BILINEAR)
	var padding := 16
	var extent := SOUL_FLAME_PIXELS + 2 * padding
	var half := extent * 0.5
	var image := Image.create_empty(extent, extent, false, Image.FORMAT_RGBA8)
	var flame_rect := Rect2i(padding, padding, SOUL_FLAME_PIXELS, SOUL_FLAME_PIXELS)
	var shade := Color("#203d39")
	var core := Color("#effff9")
	for y in extent:
		for x in extent:
			var radius := Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
			var pixel := Color(UNDEAD_RIM, glow_opacity * (1.0 - smoothstep(0.18, 1.0, radius)))
			var point := Vector2i(x, y)
			if flame_rect.has_point(point):
				var flame_pixel := flame.get_pixelv(point - flame_rect.position)
				var light := flame_pixel.get_luminance()
				var tint := shade.lerp(UNDEAD_RIM, smoothstep(0.16, 0.71, light))
				tint = tint.lerp(core, smoothstep(0.72, 0.94, light))
				pixel = pixel.blend(Color(tint, flame_pixel.a))
			image.set_pixel(x, y, pixel)
	return ImageTexture.create_from_image(image)


static func shard_texture() -> Texture2D:
	var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	var outline := PackedVector2Array([Vector2(7, 0), Vector2(27, 3), Vector2(32, 11),
		Vector2(24, 31), Vector2(14, 27), Vector2(1, 30), Vector2(4, 11)])
	var facet := PackedVector2Array([Vector2(9, 2), Vector2(26, 5), Vector2(29, 10),
		Vector2(22, 28), Vector2(14, 24), Vector2(4, 28), Vector2(7, 11)])
	for y in image.get_height():
		for x in image.get_width():
			var point := Vector2(x + 0.5, y + 0.5)
			if Geometry2D.is_point_in_polygon(point, facet):
				image.set_pixel(x, y, Color("#fff1db") if x < 14 else Color("#a99282"))
			elif Geometry2D.is_point_in_polygon(point, outline):
				image.set_pixel(x, y, Color("#382e36"))
	return ImageTexture.create_from_image(image)
