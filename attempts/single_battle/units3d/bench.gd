extends Node3D

const Atlas := preload("bone_atlas.gd")
const Art := preload("unit_art.gd")
const Catalog := preload("unit_catalog.gd")
const ZOMBIES := 280
const GIANTS := 20
const WARMUP_US := 2_000_000

@onready var _terrain: Node3D = $GreyTide
@onready var _camera: Camera3D = $Camera3D
var _materials: Array[ShaderMaterial] = []
var _playback := PackedVector2Array()
var _last_tick := 0
var _start := 0
var _elapsed := 0.0
var _sample_us := 0
var _samples := PackedFloat64Array()
var _updates := PackedFloat64Array()
var _draw_cpu := PackedFloat64Array()
var _draw_gpu := PackedFloat64Array()
var _empty := false
var _mixed := false
var _counts: Dictionary = {}
var _zombie_variants: Dictionary = {}
var _graphical := false
var _outline := true
var _shadows := true
var _pipeline_start: Dictionary


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var timed := args.has("--benchmark") or args.has("--cpu-only")
	_graphical = DisplayServer.get_name() != "headless" and (
		RenderingServer.get_current_rendering_driver_name() != "dummy")
	if args.has("--benchmark") and (not _graphical or args.has("--cpu-only")):
		_fail("--benchmark requires GPU rendering. Use --cpu-only for a headless check.")
		return
	_empty = args.has("--terrain-only")
	_mixed = args.has("--mixed")
	_outline = not args.has("--no-outline")
	_shadows = not args.has("--no-shadows")
	if args.has("--msaa-2x"):
		get_viewport().msaa_3d = Viewport.MSAA_2X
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
		var layout: Dictionary = {}
		for index in range(ZOMBIES + GIANTS):
			var kind := Catalog.KINDS[index % Catalog.KINDS.size()] if _mixed else (
				&"stitched_giant" if index % 15 == 7 else &"zombie")
			_counts[kind] = _counts.get(kind, 0) + 1
			if _mixed and kind == &"zombie":
				@warning_ignore("integer_division")
				var variant := (index / Catalog.KINDS.size()) % Catalog.ZOMBIE_VARIANTS.size()
				kind = Catalog.ZOMBIE_VARIANTS[variant]
				_zombie_variants[kind] = _zombie_variants.get(kind, 0) + 1
			if not layout.has(kind):
				layout[kind] = PackedInt32Array()
			layout[kind].append(index)
		for kind: StringName in layout:
			_make_crowd(kind, layout[kind], random)
	if timed and _graphical:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_start = Time.get_ticks_usec()
	_last_tick = _start


func _make_crowd(kind: StringName, slots: PackedInt32Array, random: RandomNumberGenerator) -> void:
	var atlas := Atlas.new()
	atlas.bake_kind(kind, self)
	var toon := Art.material(atlas.texture, Catalog.rim_color(kind), _outline)
	atlas.mesh.surface_set_material(0, toon)
	_materials.append(toon)
	if _outline:
		_materials.append(toon.next_pass as ShaderMaterial)
	var figures := _make_batch(atlas.mesh, slots.size(), String(kind))
	var marks: MultiMesh
	if _shadows:
		var mark := Art.shadow_mesh(kind == &"stitched_giant", true)
		mark.size = Catalog.shadow_size(kind)
		_materials.append(mark.material as ShaderMaterial)
		marks = _make_batch(mark, slots.size(), String(kind) + "Shadows")
	for slot in slots.size():
		var index := slots[slot]
		var x := 10.4 + float(index % 30) * 1.21
		@warning_ignore("integer_division")
		var z := 36.8 + float(index / 30) * 0.84
		var home := Vector3(x + random.randf_range(-0.14, 0.14), 0, z + random.randf_range(-0.11, 0.11))
		home.y = _terrain.height_at(home) + 0.005
		var yaw := random.randf_range(0.63, 1.32)
		var speed := random.randf_range(0.92, 1.08)
		var phase := random.randf_range(0.0, Art.LEG_TIME * 2.0)
		_playback.append(Vector2(speed, phase))
		var custom := Color(speed, phase, 0.0, 0.0)
		var basis := Basis(Vector3.UP, yaw)
		figures.set_instance_transform(slot, Transform3D(basis, home))
		figures.set_instance_custom_data(slot, custom)
		if marks != null:
			home.y += Art.SHADOW_LIFT
			marks.set_instance_transform(slot, Transform3D(basis, home))
			marks.set_instance_custom_data(slot, custom)


func _make_batch(mesh: Mesh, count: int, batch_name: String) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = count
	batch.custom_aabb = AABB(Vector3(7, -0.3, 33.5), Vector3(43, 4.3, 13.5))
	var instances := MultiMeshInstance3D.new()
	instances.name = batch_name
	instances.multimesh = batch
	instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instances)
	return batch


func _process(delta: float) -> void:
	var tick := Time.get_ticks_usec()
	_elapsed += delta
	for material in _materials:
		material.set_shader_parameter("crowd_time", _elapsed)
	if _sample_us > 0 and tick - _start >= WARMUP_US:
		_samples.append(float(tick - _last_tick) / 1000.0)
		_updates.append(float(Time.get_ticks_usec() - tick) / 1000.0)
		if _graphical:
			if _pipeline_start.is_empty():
				_pipeline_start = _pipeline_counts()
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


func _pipeline_counts() -> Dictionary:
	return {
		"canvas": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS),
		"mesh": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH),
		"surface": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE),
		"draw": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),
		"specialization": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION),
	}


func _finish() -> void:
	var visible_walk := 0
	var visible_attack := 0
	for playback in _playback:
		var phase := fposmod(_elapsed * playback.x + playback.y, Art.LEG_TIME)
		if phase < Art.WALK_TIME:
			visible_walk += 1
		elif phase < Art.WALK_TIME + Art.ATTACK_TIME:
			visible_attack += 1
	if not _empty and (visible_walk == 0 or visible_attack == 0):
		_fail("Expected simultaneous locomotion and attacks.")
		return
	var result := {
		"renderer": RenderingServer.get_current_rendering_method() if _graphical else "headless (no GPU)",
		"adapter": RenderingServer.get_video_adapter_name() if _graphical else null,
		"size": str(get_viewport().get_visible_rect().size),
		"zombies": _counts.get(&"zombie", 0),
		"giants": _counts.get(&"stitched_giant", 0),
		"counts": _counts,
		"units": _playback.size(),
		"walk_at_end": visible_walk,
		"attack_at_end": visible_attack,
		"camera_size": _camera.size,
		"msaa": int(get_viewport().msaa_3d),
		"outline": not _empty and _outline,
		"shadows": not _empty and _shadows,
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
		var pipelines := _pipeline_counts()
		for key in pipelines:
			pipelines[key] -= _pipeline_start[key]
		result["pipeline_compilations"] = pipelines
	if _mixed:
		result["zombie_variants"] = _zombie_variants
	print(("T104 BENCH " if _mixed else "T92 BENCH ") + JSON.stringify(result))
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
	push_error("T92 bench: " + message)
	get_tree().quit(2)
