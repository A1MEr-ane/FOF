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
var ground_surfaces: Array[MeshInstance3D] = []
var air: MeshInstance3D
var smoke: Array[MeshInstance3D] = []
var half_angle: float
var warning_angle: float
var opacity := 1.0
var warning_strength := 1.0


func setup(battle, point: Vector3, material: StandardMaterial3D, settings: Dictionary, terrain_surface: MeshInstance3D) -> void:
	world = battle
	lamp = point
	lantern = material
	config = settings
	half_angle = deg_to_rad(float(world.lighthouse.beam_angle_degrees) * 0.5)
	var reach := float(world.lighthouse.beam_range)
	ground_material.shader = GROUND
	ground_material.set_shader_parameter("origin", world.beam_origin)
	ground_material.set_shader_parameter("reach", reach)
	ground_material.set_shader_parameter("half_tangent", tan(half_angle))
	ground_material.set_shader_parameter("ceiling", world.terrain.base_height + world.terrain.level_height + 0.023)
	var sea := PlaneMesh.new()
	sea.size = Vector2.ONE * reach * 2.0
	var water := add_surface(sea, ground_material)
	water.position = Vector3(lamp.x, world.terrain.water_height + 0.025, lamp.z)
	terrain_surface.position.y = 0.020
	terrain_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground_surfaces.assign([terrain_surface, water])

	air_material.shader = AIR
	var quad := QuadMesh.new()
	quad.center_offset = Vector3(0, -0.5, 0)
	air = add_surface(quad, air_material)
	air.position = lamp
	air.custom_aabb = AABB(Vector3.ONE * -2.0, Vector3.ONE * 4.0)
	var smoke_material := ShaderMaterial.new()
	smoke_material.shader = SMOKE
	for i in 4:
		smoke.append(add_surface(QuadMesh.new(), smoke_material))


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
	var warning_seconds := float(config.warning_seconds)
	warning_angle = world.beam_angle + half_angle + TAU * warning_seconds / float(world.lighthouse.beam_period)
	warning_strength = minf(1.0, opacity * 2.0) if on and (fade_start < 0.0 or now + warning_seconds < fade_end) else 0.0
	var axis := Vector2.from_angle(world.beam_angle)
	for surface in ground_surfaces:
		surface.visible = on
	air.visible = on
	if on:
		ground_material.set_shader_parameter("axis", axis)
		ground_material.set_shader_parameter("strength", opacity)
		ground_material.set_shader_parameter("warning", warning_strength)
		ground_material.set_shader_parameter("warning_axis", Vector2.from_angle(warning_angle))
		air_material.set_shader_parameter("strength", opacity)
		air_material.set_shader_parameter("clock", now)
		var reach := float(world.lighthouse.beam_range)
		var ray := Vector3(axis.x * reach, (world.terrain.base_height - lamp.y) * 0.75, axis.y * reach)
		var across := ray.cross(camera_axes.z).normalized()
		air.basis = Basis(across * reach * tan(half_angle) * 1.52, -ray, across.cross(-ray).normalized())
	lantern.albedo_color = Color(config.ember_color).lerp(Color(config.lamp_color), clampf(opacity * 1.7, 0.0, 1.0))
	for i in smoke.size():
		var puff := smoke[i]
		var age := (now - fade_end) / 3.5 - float(i) / smoke.size()
		puff.visible = not on and age >= 0.0
		if puff.visible:
			age = fposmod(age, 1.0)
			var size := lerpf(0.7, 3.2, age)
			puff.position = lamp + Vector3(sin(age * TAU) * 0.36 + age * 1.25, 0.8 + age * 4.0, age * 0.7)
			puff.basis = camera_axes.scaled_local(Vector3(size, size * 1.4, 1.0))
			puff.set_instance_shader_parameter("age", age)
