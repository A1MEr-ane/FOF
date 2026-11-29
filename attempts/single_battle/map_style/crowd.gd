extends Node3D

const Atlas := preload("../units3d/bone_atlas.gd")
const Art := preload("../units3d/unit_art.gd")
const Land := preload("land.gd")
const WARMUP := 2_000_000
const ZOMBIES := 280
const GIANTS := 20

# Rows occupy flat staging lanes at all three heights.
const LANES := [
	[Vector2(-7.25, 10.04), Vector2(7.31, 11.25), 16, 2],
	[Vector2(-0.18, 6.18), Vector2(6.57, 9.50), 8, 5],
	[Vector2(-16.48, -4.48), Vector2(-15.74, 1.03), 2, 8],
	[Vector2(-10.52, -10.48), Vector2(1.17, -7.18), 14, 5],
	[Vector2(-5.33, -6.09), Vector2(-1.51, 3.70), 6, 14],
	[Vector2(5.54, -1.91), Vector2(8.51, 2.44), 4, 6],
	[Vector2(9.93, -10.01), Vector2(12.13, -6.54), 4, 6],
	[Vector2(2.69, -9.07), Vector2(4.03, -5.63), 2, 5],
]

var _materials: Array[ShaderMaterial] = []
var _start := 0
var _last_tick := 0
var _duration := 0
var _clock := 0.0
var _samples := PackedFloat64Array()
var _draw_cpu := PackedFloat64Array()
var _draw_gpu := PackedFloat64Array()
var _graphical := false
var _label := "T96"
var _bounds: AABB


func start(land: Land, seconds: int, graphical: bool) -> void:
	var points := PackedVector2Array()
	for lane: Array in LANES:
		var start: Vector2 = lane[0]
		var end: Vector2 = lane[1]
		for row: int in lane[3]:
			for column: int in lane[2]:
				var weight := Vector2(float(column) / (lane[2] - 1), float(row) / (lane[3] - 1))
				points.append(start + (end - start) * weight)
	start_at(points, land.height_at, seconds, graphical, "T96")


func start_at(points: PackedVector2Array, height_at: Callable, seconds: int, graphical: bool,
		label: String) -> void:
	assert(points.size() == ZOMBIES + GIANTS)
	_graphical = graphical
	_duration = seconds * 1_000_000
	_label = label
	_bounds = AABB(Vector3(points[0].x, height_at.call(points[0]), points[0].y), Vector3.ZERO)
	for point in points:
		_bounds = _bounds.expand(Vector3(point.x, height_at.call(point), point.y))
	_bounds = _bounds.grow(3.0)
	var random := RandomNumberGenerator.new()
	random.seed = 96
	_make_crowd(false, height_at, points, random)
	_make_crowd(true, height_at, points, random)
	if _graphical:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_start = Time.get_ticks_usec()
	_last_tick = _start


func _make_crowd(giant: bool, height_at: Callable, points: PackedVector2Array,
		random: RandomNumberGenerator) -> void:
	var atlas := Atlas.new()
	atlas.bake(giant, self)
	var toon := Art.material(atlas.texture)
	atlas.mesh.surface_set_material(0, toon)
	var mark := Art.shadow_mesh(giant, true)
	_materials.append_array([toon, toon.next_pass as ShaderMaterial, mark.material as ShaderMaterial])
	var count := GIANTS if giant else ZOMBIES
	var kind := "Giants" if giant else "Zombies"
	var figures := _batch(atlas.mesh, count, kind)
	var shadows := _batch(mark, count, kind + "Shadows")
	var slot := 0
	for index in points.size():
		if (index % 15 == 7) != giant:
			continue
		var point := points[index] + Vector2(random.randf_range(-0.055, 0.055), random.randf_range(-0.055, 0.055))
		var home := Vector3(point.x, float(height_at.call(point)) + 0.005, point.y)
		var basis := Basis(Vector3.UP, random.randf_range(0.7, 1.4))
		var playback := Color(random.randf_range(0.92, 1.08), random.randf_range(0.0, Art.LEG_TIME * 2.0), 0, 0)
		figures.set_instance_transform(slot, Transform3D(basis, home))
		figures.set_instance_custom_data(slot, playback)
		shadows.set_instance_transform(slot, Transform3D(basis, home + Vector3.UP * Art.SHADOW_LIFT))
		shadows.set_instance_custom_data(slot, playback)
		slot += 1
	assert(slot == count)


func _batch(mesh: Mesh, count: int, batch_name: String) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = count
	batch.custom_aabb = _bounds
	var item := MultiMeshInstance3D.new()
	item.name = batch_name
	item.multimesh = batch
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return batch


func _process(delta: float) -> void:
	var tick := Time.get_ticks_usec()
	_clock += delta
	for material in _materials:
		material.set_shader_parameter("crowd_time", _clock)
	if tick - _start >= WARMUP:
		_samples.append(float(tick - _last_tick) / 1000.0)
		if _graphical:
			var viewport := get_viewport().get_viewport_rid()
			var cpu := RenderingServer.viewport_get_measured_render_time_cpu(viewport)
			var gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
			if cpu > 0:
				_draw_cpu.append(cpu)
			if gpu > 0:
				_draw_gpu.append(gpu)
		if tick - _start >= WARMUP + _duration:
			set_process(false)
			_finish()
	_last_tick = tick


func _finish() -> void:
	var frame: Dictionary = _stats(_samples)
	var result := {
		"renderer": RenderingServer.get_current_rendering_method() if _graphical else "headless (no GPU)",
		"adapter": RenderingServer.get_video_adapter_name() if _graphical else null,
		"size": str(get_viewport().get_visible_rect().size),
		"msaa": int(get_viewport().msaa_3d), "camera_size": get_viewport().get_camera_3d().size,
		"zombies": ZOMBIES, "giants": GIANTS, "outline": true, "shadows": true,
		"warmup_seconds": WARMUP / 1000000.0, "sample_seconds": _duration / 1000000.0,
		"sample_frames": _samples.size(), "frame_ms": frame if _graphical else null,
		"render_cpu_ms": _stats(_draw_cpu), "render_gpu_ms": _stats(_draw_gpu),
		"draw_calls": get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,
			Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME) if _graphical else null,
	}
	var passes := true
	if _graphical:
		var fps := 1000.0 / float(frame.mean)
		result["fps"] = fps
		passes = fps >= 55.0
	print(_label + " BENCH " + JSON.stringify(result))
	get_tree().quit(0 if passes else 3)


func _stats(values: PackedFloat64Array) -> Variant:
	if values.is_empty():
		return null
	values.sort()
	var total := 0.0
	for value in values:
		total += value
	var count := values.size()
	return {"mean": total / count, "p50": values[ceili(count * 0.50) - 1],
		"p95": values[ceili(count * 0.95) - 1], "p99": values[ceili(count * 0.99) - 1], "max": values[-1]}
