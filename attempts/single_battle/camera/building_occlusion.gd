extends RefCounted
## A grid projected along the orthographic view groups candidates for the two body rays.
const GROUP := &"battle_occluders"
const BOXES := &"occluder_boxes"
const DAMAGE_ID := &"occluder_damage_id"
const SHADER := preload("../map_style/occluder.gdshader")
const CELL_SIZE := 4.0

class Blocker extends RefCounted:
	var mesh: MeshInstance3D
	var bounds: AABB
	var boxes: Array[AABB] = []
	var overlays: Array[MeshInstance3D] = []
	var last_seen := -INF
	var last_switch := -INF
	var faded := false
	var opacity := 1.0

var config: Dictionary
var blockers: Array[Blocker] = []
var grid: Dictionary[Vector2i, Array] = {}
var axes := Basis.IDENTITY
var ready := false
var eye_plane: float
var screen: Rect2
var clock := 0.0


func setup(field: Node3D, settings: Dictionary) -> void:
	config = settings
	for node: MeshInstance3D in field.find_children("*", "MeshInstance3D", true, false):
		if not node.is_in_group(GROUP):
			continue
		var blocker := Blocker.new()
		blocker.mesh = node
		blocker.bounds = node.global_transform * node.get_aabb()
		for box: AABB in node.get_meta(BOXES, []):
			blocker.boxes.append(node.global_transform * box)
		if blocker.boxes.is_empty():
			blocker.boxes.append(blocker.bounds)
		blockers.append(blocker)


func start_frame(camera: Camera3D) -> void:
	var pose := camera.get_camera_transform()
	if not ready or not axes.is_equal_approx(pose.basis):
		axes = pose.basis
		rebuild_grid()
		ready = true
	var viewport := camera.get_viewport().get_visible_rect().size
	var half := Vector2(viewport.x / maxf(1.0, viewport.y), 1.0) * (camera.size * 0.5)
	screen = Rect2(project(pose.origin) - half, half * 2.0).grow(1.0)
	eye_plane = pose.origin.dot(axes.z) - camera.near


func project(at: Vector3) -> Vector2:
	return Vector2(at.dot(axes.x), at.dot(axes.y))


func cell(at: Vector2) -> Vector2i:
	return Vector2i((at / CELL_SIZE).floor())


func rebuild_grid() -> void:
	grid.clear()
	for blocker in blockers:
		var b := blocker.bounds
		var projected := Rect2(project(b.position), Vector2.ZERO)
		for corner in range(1, 8):
			projected = projected.expand(project(b.get_endpoint(corner)))
		var lo := cell(projected.position)
		var hi := cell(projected.end)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				grid.get_or_add(Vector2i(x, y), []).append(blocker)


func sample(at: Vector3, height: float) -> void:
	cast(at + Vector3.UP * (height * 0.52))
	cast(at + Vector3.UP * (height * 0.94))


func cast(at: Vector3) -> void:
	var point := project(at)
	if not screen.has_point(point):
		return
	var key := cell(point)
	if not grid.has(key):
		return
	var eye_distance := eye_plane - at.dot(axes.z)
	if eye_distance <= 0.0:
		return
	var eye := at + axes.z * eye_distance
	for blocker: Blocker in grid[key]:
		if blocker.last_seen == clock or not blocker.mesh.is_visible_in_tree():
			continue
		for box in blocker.boxes:
			if not box.has_point(at) and box.intersects_segment(at, eye) != null:
				blocker.last_seen = clock
				break


func finish_frame() -> void:
	for blocker in blockers:
		var target := clock <= blocker.last_seen + float(config.hold_seconds)
		if target != blocker.faded and clock >= blocker.last_switch + float(config.switch_interval):
			blocker.faded = target
			blocker.last_switch = clock
		var low := float(config.opacity)
		var progress := smoothstep(0.0, float(config.fade_seconds if blocker.faded else config.restore_seconds),
			clock - blocker.last_switch)
		var value := lerpf(1.0, low, progress) if blocker.faded else lerpf(low, 1.0, progress)
		if not is_equal_approx(value, blocker.opacity):
			blocker.opacity = value
			blocker.mesh.set_instance_shader_parameter("occlusion_opacity", value)
			for overlay in blocker.overlays:
				overlay.set_instance_shader_parameter("occlusion_opacity", value)
