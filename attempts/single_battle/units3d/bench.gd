extends Node3D

const Atlas := preload("bone_atlas.gd")
const Art := preload("unit_art.gd")
const ZOMBIES := 280
const GIANTS := 20
const WALK_TIME := 1.40
const ATTACK_TIME := 1.00
const TURN_TIME := 0.62
const LEG_TIME := WALK_TIME + ATTACK_TIME + TURN_TIME
const WARMUP_US := 2_000_000
const STRIDE := 16
const WALK_DISTANCE := 0.64

class Crowd:
	var atlas: Atlas
	var multimesh: MultiMesh
	var buffer: PackedFloat32Array
	var homes := PackedVector3Array()
	var angles := PackedFloat32Array()
	var speeds := PackedFloat32Array()
	var phases := PackedFloat32Array()

@onready var _terrain: Node3D = $GreyTide
@onready var _camera: Camera3D = $Camera3D
var _crowds: Array[Crowd] = []
var _last_tick := 0
var _start := 0
var _elapsed := 0.0
var _sample_us := 0
var _samples := PackedFloat64Array()
var _updates := PackedFloat64Array()
var _draw_cpu := PackedFloat64Array()
var _draw_gpu := PackedFloat64Array()
var _empty := false
var _graphical := false
var _visible_walk := 0
var _visible_attack := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var timed := args.has("--benchmark") or args.has("--cpu-only")
	_graphical = DisplayServer.get_name() != "headless" and (
		RenderingServer.get_current_rendering_driver_name() != "dummy")
	if args.has("--benchmark") and (not _graphical or args.has("--cpu-only")):
		_fail("--benchmark requires GPU rendering. Use --cpu-only for a headless check.")
		return
	_empty = args.has("--terrain-only")
	_sample_us = 10_000_000 if timed else 0
	for arg in args:
		if arg.begins_with("--seconds="):
			var seconds := arg.get_slice("=", 1)
			if not timed or not seconds.is_valid_int() or int(seconds) < 1 or int(seconds) > 120:
				_fail("--seconds expects 1..120 seconds in benchmark mode.")
				return
			_sample_us = int(seconds) * 1_000_000
	_terrain.apply_camera(_camera, "overview")
	_terrain.set_time(0.28)
	if not _empty:
		var random := RandomNumberGenerator.new()
		random.seed = 91
		_crowds.append(_make_crowd(false, random))
		_crowds.append(_make_crowd(true, random))
	if timed and _graphical:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_start = Time.get_ticks_usec()
	_last_tick = _start


func _make_crowd(giant: bool, random: RandomNumberGenerator) -> Crowd:
	var group := Crowd.new()
	group.atlas = Atlas.new()
	group.atlas.bake(giant, self)
	var count := GIANTS if giant else ZOMBIES
	for index in range(ZOMBIES + GIANTS):
		if (index % 15 == 7) != giant:
			continue
		var x := 10.4 + float(index % 30) * 1.21
		var z := 36.8 + float(index / 30) * 0.84
		var home := Vector3(x + random.randf_range(-0.14, 0.14), 0, z + random.randf_range(-0.11, 0.11))
		home.y = _terrain.height_at(home) + 0.005
		group.homes.append(home)
		group.angles.append(random.randf_range(0.63, 1.32))
		group.speeds.append(random.randf_range(0.92, 1.08))
		group.phases.append(random.randf_range(0.0, LEG_TIME * 2.0))
	assert(group.homes.size() == count)
	group.multimesh = MultiMesh.new()
	group.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	group.multimesh.use_custom_data = true
	group.multimesh.mesh = group.atlas.mesh
	group.multimesh.instance_count = count
	group.multimesh.custom_aabb = AABB(Vector3(7, -0.3, 33.5), Vector3(43, 4.3, 13.5))
	group.buffer.resize(count * STRIDE)
	var instances := MultiMeshInstance3D.new()
	instances.name = "Giants" if giant else "Zombies"
	instances.multimesh = group.multimesh
	instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instances)
	return group


func _process(delta: float) -> void:
	var tick := Time.get_ticks_usec()
	_elapsed += delta
	_visible_walk = 0
	_visible_attack = 0
	for group in _crowds:
		_update_group(group)
	if _sample_us > 0 and tick - _start >= WARMUP_US:
		_samples.append(float(tick - _last_tick) / 1000.0)
		_updates.append(float(Time.get_ticks_usec() - tick) / 1000.0)
		if _graphical:
			var viewport := get_viewport().get_viewport_rid()
			var cpu := RenderingServer.viewport_get_measured_render_time_cpu(viewport)
			var gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
			if cpu > 0.0:
				_draw_cpu.append(cpu)
			if gpu > 0.0:
				_draw_gpu.append(gpu)
		if tick - _start >= WARMUP_US + _sample_us:
			_finish()
	_last_tick = tick


func _update_group(group: Crowd) -> void:
	for index in range(group.homes.size()):
		var time := fposmod(_elapsed * group.speeds[index] + group.phases[index], 2.0 * LEG_TIME)
		var reversed := time >= LEG_TIME
		var stage_time := fmod(time, LEG_TIME)
		var direction := -1.0 if reversed else 1.0
		var yaw := group.angles[index] + (PI if reversed else 0.0)
		var home := group.homes[index]
		var progress := clampf(stage_time / WALK_TIME, 0.0, 1.0)
		var position_offset := direction * WALK_DISTANCE * (progress - 0.5)
		var position_x := home.x + sin(group.angles[index]) * position_offset
		var position_z := home.z + cos(group.angles[index]) * position_offset
		var phase: float
		var prior: float
		var blend: float
		if stage_time < WALK_TIME:
			_visible_walk += 1
			phase = group.atlas.coordinate(Art.WALK, fmod(stage_time, 1.0))
			prior = group.atlas.coordinate(Art.IDLE, TURN_TIME + stage_time)
			blend = smoothstep(0.0, Art.BLEND, stage_time)
		elif stage_time < WALK_TIME + ATTACK_TIME:
			_visible_attack += 1
			var attack := stage_time - WALK_TIME
			phase = group.atlas.coordinate(Art.ATTACK, attack)
			prior = group.atlas.coordinate(Art.WALK, fmod(stage_time, 1.0))
			blend = smoothstep(0.0, Art.BLEND, attack)
		else:
			var turn := stage_time - WALK_TIME - ATTACK_TIME
			yaw += PI * smoothstep(0.0, TURN_TIME, turn)
			phase = group.atlas.coordinate(Art.IDLE, turn)
			prior = group.atlas.coordinate(Art.ATTACK, 1.0)
			blend = smoothstep(0.0, Art.BLEND, turn)
		var start := index * STRIDE
		var sine := sin(yaw)
		var cosine := cos(yaw)
		# MultiMesh stores affine rows, followed by the instance custom data.
		group.buffer[start] = cosine
		group.buffer[start + 1] = 0.0
		group.buffer[start + 2] = sine
		group.buffer[start + 3] = position_x
		group.buffer[start + 4] = 0.0
		group.buffer[start + 5] = 1.0
		group.buffer[start + 6] = 0.0
		group.buffer[start + 7] = home.y
		group.buffer[start + 8] = -sine
		group.buffer[start + 9] = 0.0
		group.buffer[start + 10] = cosine
		group.buffer[start + 11] = position_z
		group.buffer[start + 12] = phase
		group.buffer[start + 13] = prior
		group.buffer[start + 14] = blend
		group.buffer[start + 15] = 0.0
	group.multimesh.buffer = group.buffer


func _finish() -> void:
	if not _empty and (_visible_walk == 0 or _visible_attack == 0):
		_fail("Expected simultaneous locomotion and attacks.")
		return
	var result := {
		"renderer": RenderingServer.get_current_rendering_method() if _graphical else "headless (no GPU)",
		"adapter": RenderingServer.get_video_adapter_name() if _graphical else null,
		"size": str(get_viewport().get_visible_rect().size),
		"zombies": 0 if _empty else ZOMBIES,
		"giants": 0 if _empty else GIANTS,
		"walk_at_end": _visible_walk,
		"attack_at_end": _visible_attack,
		"camera_size": _camera.size,
		"sample_frames": _samples.size(),
		"sample_seconds": _sample_us / 1_000_000.0,
		"frame_ms": _stats(_samples),
		"update_cpu_ms": _stats(_updates),
		"render_cpu_ms": _stats(_draw_cpu),
		"render_gpu_ms": _stats(_draw_gpu),
		"draw_calls": null if not _graphical else get_viewport().get_render_info(
			Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
	}
	if _graphical:
		result["fps"] = 1000.0 / result.frame_ms.mean
	print("T91 BENCH " + JSON.stringify(result))
	get_tree().quit()


func _stats(values: PackedFloat64Array) -> Variant:
	if values.is_empty():
		return null
	values.sort()
	var sum := 0.0
	for value in values:
		sum += value
	return {"mean": sum / values.size(), "p50": values[ceili(values.size() * 0.5) - 1],
		"p95": values[ceili(values.size() * 0.95) - 1],
		"p99": values[ceili(values.size() * 0.99) - 1], "max": values[-1]}


func _fail(message: String) -> void:
	push_error("T91 bench: " + message)
	get_tree().quit(2)
