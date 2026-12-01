extends Node3D
## Light projection, suspended rays and smoke share the simulation's beam clock.

const GROUND := preload("lighthouse_ground.gdshader")
const AIR := preload("lighthouse_air.gdshader")
const SMOKE := preload("lighthouse_smoke.gdshader")

var world
var lamp: Vector3
var lantern: StandardMaterial3D
var config: Dictionary
var ground_material := ShaderMaterial.new()
var air_material := ShaderMaterial.new()
var sweep_materials: Array[ShaderMaterial] = []
var ground_surfaces: Array[MeshInstance3D] = []
var air: MeshInstance3D
var halo: MeshInstance3D
var smoke: Array[MeshInstance3D] = []
var oil_smoke: Array[MeshInstance3D] = []
var oil_origin: Vector3
var half_angle: float
var warning_angle: float
var warning_radius: float
var sweep_reach: float
var horizon_angle: float
var opacity := 1.0
var warning_strength := 0.0
var last_sweep_time := -INF
var last_sweep_strength := -1.0
var sweep_visible := true


func setup(battle, point: Vector3, material: StandardMaterial3D, settings: Dictionary,
		terrain_surface: MeshInstance3D, opaque_surfaces: Array[ShaderMaterial] = [],
		oil_point := Vector3.INF) -> void:
	world = battle
	lamp = point
	lantern = material
	config = settings
	half_angle = deg_to_rad(float(world.lighthouse.beam_angle_degrees) * 0.5)
	sweep_reach = float(world.lighthouse.beam_range)
	horizon_angle = TAU * float(config.warning_seconds) / float(world.lighthouse.beam_period)
	if terrain_surface != null:
		ground_material.shader = GROUND
		var sea := PlaneMesh.new()
		sea.size = Vector2.ONE * sweep_reach * 2.0
		var water := add_surface(sea, ground_material)
		water.position = Vector3(lamp.x, world.terrain.water_height + 0.025, lamp.z)
		terrain_surface.position.y = 0.020
		terrain_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ground_surfaces.assign([terrain_surface, water])
		sweep_materials.append(ground_material)
	else:
		sweep_materials.assign(opaque_surfaces)
	for surface in sweep_materials:
		surface.set_shader_parameter("origin", world.beam_origin)
		surface.set_shader_parameter("reach", sweep_reach)
		surface.set_shader_parameter("half_tangent", tan(half_angle))
		surface.set_shader_parameter("ceiling", world.terrain.base_height + world.terrain.level_height + 0.023)

	air_material.shader = AIR
	var quad := QuadMesh.new()
	quad.center_offset = Vector3(0, -0.5, 0)
	air = add_surface(quad, air_material)
	air.position = lamp
	halo = add_surface(QuadMesh.new(), air_material)
	halo.set_instance_shader_parameter("halo", true)
	var smoke_material := ShaderMaterial.new()
	smoke_material.shader = SMOKE
	for i in 4:
		smoke.append(add_surface(QuadMesh.new(), smoke_material))
	if oil_point.is_finite():
		oil_origin = oil_point
		for i in 2:
			oil_smoke.append(add_surface(QuadMesh.new(), smoke_material))


func add_surface(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func sync(camera_axes: Basis) -> void:
	var now: float = world.time
	var fade_start: float = world.beam_fade_started
	var fade_end := fade_start + float(world.lighthouse.beam_fade_seconds)
	var on: bool = world.beam_strength > 0.0
	opacity = world.beam_strength if on else 0.0
	if fade_start >= 0.0 and on:
		# Two visible falters near the end of the existing fuel countdown.
		var remaining := fade_end - now
		opacity = (0.36 + 0.64 * opacity) * smoothstep(0.0, 0.18, remaining)
		var first := 1.0 - smoothstep(0.05, 0.22, absf(remaining - 0.92))
		var second := 1.0 - smoothstep(0.035, 0.15, absf(remaining - 0.43))
		opacity *= 1.0 - 0.89 * maxf(first, second)
	if not sweep_visible:
		on = false
		opacity = 0.0
	var axis := Vector2.from_angle(world.beam_angle)
	if now != last_sweep_time or opacity != last_sweep_strength:
		last_sweep_time = now
		last_sweep_strength = opacity
		warning_strength = 0.0
		if on:
			var until_dark := horizon_angle if fade_start < 0.0 else (
				TAU * (fade_end - now) / float(world.lighthouse.beam_period))
			find_warning(minf(horizon_angle, until_dark))
		for surface in ground_surfaces:
			surface.visible = on
		air.visible = on
		halo.visible = on
		for surface in sweep_materials:
			surface.set_shader_parameter("strength", opacity)
			surface.set_shader_parameter("warning", warning_strength)
			if on:
				surface.set_shader_parameter("axis", axis)
			if warning_strength > 0.0:
				surface.set_shader_parameter("warning_axis", Vector2.from_angle(warning_angle))
				surface.set_shader_parameter("warning_radius", warning_radius)
		if on:
			air_material.set_shader_parameter("strength", opacity)
			var ray := Vector3(axis.x * sweep_reach, world.terrain.water_height + 1.4 - lamp.y, axis.y * sweep_reach)
			var across := Vector3(-axis.y, 0, axis.x)
			air.basis = Basis(across * sweep_reach * tan(half_angle) * 2.0, -ray, across.cross(-ray).normalized())
	if on:
		halo.position = lamp + camera_axes.z * 1.65
		halo.basis = camera_axes.scaled_local(Vector3(7.4, 7.4, 1.0))
	var light_color := Color(config.ember_color).lerp(Color(config.lamp_color), clampf(opacity * 1.7, 0.0, 1.0))
	if lantern.albedo_color != light_color:
		lantern.albedo_color = light_color
	for i in smoke.size():
		var puff := smoke[i]
		var age := (now - fade_end) / 3.5 - float(i) / smoke.size()
		puff.visible = world.beam_strength <= 0.0 and age >= 0.0
		if puff.visible:
			age = fposmod(age, 1.0)
			var size := lerpf(0.7, 3.2, age)
			puff.position = lamp + Vector3(sin(age * TAU) * 0.36 + age * 1.25, 0.8 + age * 4.0, age * 0.7)
			puff.basis = camera_axes.scaled_local(Vector3(size, size * 1.4, 1.0))
			puff.set_instance_shader_parameter("age", age)

	for i in oil_smoke.size():
		var puff := oil_smoke[i]
		var age := (now - fade_start) / 2.6 - float(i) / oil_smoke.size()
		puff.visible = fade_start >= 0.0 and age >= 0.0
		if puff.visible:
			age = fposmod(age, 1.0)
			var size := lerpf(0.22, 1.46, age)
			puff.position = oil_origin + Vector3(age * 0.79, age * 2.0, sin(age * TAU) * 0.17)
			puff.basis = camera_axes.scaled_local(Vector3(size, size * 1.4, 1.0))
			puff.set_instance_shader_parameter("age", age)


func find_warning(horizon: float) -> void:
	var leading: float = world.beam_angle + half_angle
	var origin: Vector2 = world.beam_origin
	var mid := Vector2.from_angle(leading + horizon * 0.5)
	var cone := cos(horizon * 0.5) ** 2
	var ceiling: float = world.terrain.base_height + world.terrain.level_height + 0.00001
	var range_squared: float = world.beam_range_sq
	var closest := horizon
	for unit in world.sides[0].units:
		var position: Vector3 = unit.nav_pos
		if position.y > ceiling:
			continue
		var offset := Vector2(position.x, position.z) - origin
		var radius_sq := offset.length_squared()
		var ahead := offset.dot(mid)
		if radius_sq > range_squared or radius_sq < 0.001 or ahead <= 0.0 or ahead * ahead < radius_sq * cone:
			continue
		var turn := fposmod(offset.angle() - leading, TAU)
		if turn > closest or not unit.targetable():
			continue
		closest = turn
		warning_angle = leading + turn
		warning_radius = sqrt(radius_sq)
		warning_strength = minf(1.0, opacity * 2.0)
