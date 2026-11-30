extends Node3D
## Blood shares one ground batch. A fading stain keeps its slot until it is gone.
const BLOOD_MARK := preload("blood_mark.gdshader")
const LIFT := 0.044
const PROBES := [
	Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 0),
	Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0),
]

class Stain extends RefCounted:
	var pose: Transform3D
	var style: int
	var grain: float
	var ready_at: float
	var fade_at: float
	var opacity := 1.0

var config: Dictionary
var surface_at: Callable
var batch := MultiMesh.new()
var visible_stains: Array[Stain] = []
var waiting: Array[Stain] = []
var peak_count := 0
var rng := RandomNumberGenerator.new()


func setup(settings: Dictionary, surface: Callable, seed_value: int) -> void:
	config = settings
	surface_at = surface
	rng.seed = seed_value
	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	quad.size = Vector2(2, 2)
	var material := ShaderMaterial.new()
	material.shader = BLOOD_MARK
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = int(config.limit)
	batch.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func record(point: Vector3, ready_at: float) -> void:
	var center: Vector3 = surface_at.call(point)
	if not center.is_finite():
		return
	var direction := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
	var size := rng.randf_range(0.47, 0.76)
	# Fit within one dry surface. On a ramp the quad follows the local grade.
	for attempt in 6:
		var axes := fit_surface(center, direction, size)
		if axes.is_finite():
			var stain := Stain.new()
			stain.pose = Transform3D(axes, center + Vector3.UP * LIFT)
			stain.style = rng.randi_range(0, 2)
			stain.grain = rng.randf()
			stain.ready_at = ready_at
			stain.fade_at = ready_at + float(config.hold_seconds)
			waiting.append(stain)
			return
		size *= 0.5


func fit_surface(center: Vector3, direction: Basis, size: float) -> Basis:
	var offsets := PackedFloat32Array()
	for probe: Vector2 in PROBES:
		var surface: Vector3 = surface_at.call(center + (direction.x * probe.x + direction.z * probe.y) * size)
		if not surface.is_finite():
			return Basis(Vector3.INF, Vector3.INF, Vector3.INF)
		offsets.append(surface.y - center.y)
	var dx := (offsets[3] - offsets[7]) * 0.5
	var dz := (offsets[5] - offsets[1]) * 0.5
	for i in PROBES.size():
		if absf(offsets[i] - (dx * PROBES[i].x + dz * PROBES[i].y)) > 0.01:
			return Basis(Vector3.INF, Vector3.INF, Vector3.INF)
	return Basis(direction.x * size + Vector3.UP * dx, Vector3.UP, direction.z * size + Vector3.UP * dz)


func update(now: float) -> void:
	var dirty := false
	var duration := float(config.fade_seconds)
	while not visible_stains.is_empty() and now >= visible_stains.front().fade_at + duration:
		visible_stains.pop_front()
		dirty = true
	var limit := int(config.limit)
	while visible_stains.size() < limit and not waiting.is_empty() and waiting.front().ready_at <= now:
		var stain: Stain = waiting.pop_front()
		if now < stain.fade_at + duration:
			visible_stains.append(stain)
			dirty = true
	var overflow := 0
	for stain in waiting:
		if stain.ready_at > now:
			break
		overflow += 1
	for i in mini(overflow, visible_stains.size()):
		visible_stains[i].fade_at = minf(visible_stains[i].fade_at, now)
	if overflow > limit:
		waiting = waiting.slice(overflow - limit)
	if not dirty and (visible_stains.is_empty() or now < visible_stains.front().fade_at):
		return
	for i in visible_stains.size():
		var stain := visible_stains[i]
		stain.opacity = 1.0 - smoothstep(0.0, duration, now - stain.fade_at)
		batch.set_instance_transform(i, stain.pose)
		batch.set_instance_custom_data(i, Color(stain.opacity, stain.style * 0.5, stain.grain, 0.0))
	batch.visible_instance_count = visible_stains.size()
	peak_count = maxi(peak_count, visible_stains.size())
