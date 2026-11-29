extends Node3D
## Close-range actor. Clip metadata stays in 60 Hz source frames.

signal clip_event(clip: StringName, event: StringName)

const Art := preload("unit_art.gd")
const Catalog := preload("unit_catalog.gd")

var speed: float
var _rig: Skeleton3D
var _player: AnimationPlayer
var _spec: Dictionary
var _dust: GPUParticles3D
var _shadow: MeshInstance3D
var _shadow_material: ShaderMaterial
var _ground_height: float
var _last_position := 0.0
var _hover_shadow := false


func setup(giant: bool, random: RandomNumberGenerator, material: ShaderMaterial) -> void:
	var source := Art.scene(giant).instantiate()
	add_child(source)
	_rig = Art.skeleton(source)
	_player = source.get_node("AnimationPlayer") as AnimationPlayer
	_spec = Art.spec(giant)
	Art.configure_loops(_player, _spec)
	var figure := Art.figure(source)
	figure.material_override = material
	figure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	speed = random.randf_range(0.92, 1.08)
	_player.speed_scale = speed
	_add_ground_mark(giant)
	if giant:
		_add_dust()
	play(Art.WALK, random.randf(), 0.0)


func play(clip: StringName, phase := 0.0, fade := Art.BLEND) -> void:
	if not _player.has_animation(clip):
		return
	_player.play(clip, fade)
	_last_position = phase
	_player.seek(phase)
	if is_zero_approx(phase):
		_emit_at_frame(clip, 0.0)


func pose_at(clip: StringName, frame: int) -> void:
	set_process(false)
	_player.play(clip, 0.0)
	_player.seek(frame / float(_spec.fps), true)
	_player.pause()
	_update_ground_mark()


# Call with the terrain height at the current X/Z whenever the unit moves.
func set_ground_height(height: float) -> void:
	_ground_height = height
	if _shadow != null:
		_update_ground_mark()


func _process(_delta: float) -> void:
	_update_ground_mark()
	var clip := _player.assigned_animation
	var time := _player.current_animation_position
	var events: Dictionary = _spec.clips[clip].events
	for event: String in events:
		var event_time := float(events[event]) / float(_spec.fps)
		var crossed := event_time > _last_position and event_time <= time
		if time < _last_position:
			crossed = event_time > _last_position or event_time <= time
		if crossed:
			_emit(clip, event)
	_last_position = time


func _emit_at_frame(clip: StringName, frame: float) -> void:
	var events: Dictionary = _spec.clips[clip].events
	for event: String in events:
		if float(events[event]) == frame:
			_emit(clip, event)


func _emit(clip: StringName, event: StringName) -> void:
	if _dust != null and clip == Art.WALK and event in [&"step_l", &"step_r"]:
		var foot := _rig.find_bone(&"foot_l" if event == &"step_l" else &"foot_r")
		var world_foot := _rig.to_global(_rig.get_bone_global_pose(foot).origin)
		world_foot.y = global_position.y + 0.035
		_dust.global_position = world_foot
		_dust.restart()
		_dust.emitting = true
	clip_event.emit(clip, event)


func _add_ground_mark(giant: bool) -> void:
	_shadow = MeshInstance3D.new()
	_shadow.name = "ContactShadow"
	_shadow.mesh = Art.shadow_mesh(giant)
	_shadow_material = _shadow.mesh.material as ShaderMaterial
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	add_child(_shadow)
	_update_ground_mark()


func _update_ground_mark() -> void:
	var feet := global_position
	var clearance := maxf(0.0, feet.y - _ground_height)
	if _hover_shadow:
		var root_height := _rig.get_bone_pose_position(_rig.find_bone(&"root")).y
		clearance = maxf(0.0, feet.y - _ground_height + root_height)
	feet.y = _ground_height + Art.SHADOW_LIFT
	var world_size := global_transform.basis.get_scale().abs()
	var ground_basis := Basis(Vector3.UP, global_rotation.y).scaled_local(world_size)
	_shadow.global_transform = Transform3D(ground_basis, feet)
	_shadow_material.set_shader_parameter("clearance", clearance)


func _add_dust() -> void:
	_dust = GPUParticles3D.new()
	_dust.amount = 8
	_dust.lifetime = 0.32
	_dust.one_shot = true
	_dust.explosiveness = 0.9
	_dust.emitting = false
	_dust.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 3, 4))
	var emission := ParticleProcessMaterial.new()
	emission.direction = Vector3.UP
	emission.spread = 77.0
	emission.gravity = Vector3(0.0, -2.2, 0.0)
	emission.initial_velocity_min = 0.5
	emission.initial_velocity_max = 1.25
	emission.scale_min = 0.6
	emission.scale_max = 1.5
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.32))
	fade.add_point(Vector2(0.24, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var size := CurveTexture.new()
	size.curve = fade
	emission.scale_curve = size
	var pebble := SphereMesh.new()
	pebble.radius = 0.067
	pebble.height = 0.093
	pebble.radial_segments = 5
	pebble.rings = 2
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#a79a84")
	pebble.material = material
	_dust.process_material = emission
	_dust.draw_pass_1 = pebble
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)


## Kind-based counterpart to setup. Returns false for a recipe outside this catalog.
func setup_kind(kind: StringName, random: RandomNumberGenerator,
		material: ShaderMaterial = null) -> bool:
	var recipe := Catalog.scene(kind)
	if recipe == null:
		return false
	var giant := kind == &"stitched_giant"
	if material == null:
		material = Art.material(null, Catalog.rim_color(kind))
	if kind == &"zombie" or giant:
		setup(giant, random, material)
		return true
	var source := recipe.instantiate()
	add_child(source)
	_rig = Art.skeleton(source)
	_player = source.get_node("AnimationPlayer") as AnimationPlayer
	_spec = Catalog.spec(kind)
	Art.configure_loops(_player, _spec)
	var figure := Art.figure(source)
	figure.material_override = material
	figure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	speed = random.randf_range(0.92, 1.08)
	_player.speed_scale = speed
	_add_ground_mark(false)
	(_shadow.mesh as QuadMesh).size = Catalog.shadow_size(kind)
	if kind == &"lich":
		_hover_shadow = true
	play(Art.WALK, random.randf(), 0.0)
	return true


## Spawn plays in source time so its landmarks stay aligned with EntranceFx.
func play_spawn(variant: int = 0) -> void:
	var clip := Catalog.spawn_clip(&"zombie", variant)
	if not _player.has_animation(clip):
		clip = &"spawn"
	if not _player.has_animation(clip):
		return
	_player.play(clip, 0.0, 1.0 / _player.speed_scale)
	_last_position = 0.0
	_player.seek(0.0, true)
	_emit_at_frame(clip, 0.0)

