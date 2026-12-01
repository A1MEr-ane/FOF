extends Node3D
## Stream whole sectors into one MultiMesh per model.

const SECTOR := 10.0
const MARGIN := 1.25
const STRIDE := 16

class Piece:
	var label: String
	var data: PackedFloat32Array
	var bounds: AABB
	var slot := -1

class Model:
	var instance := MultiMesh.new()
	var sectors: Dictionary[Vector2i, Array] = {}
	var active: Array[Piece] = []
	var count := 0

var models: Dictionary[String, Model] = {}
var sector_bounds: Dictionary[Vector2i, AABB] = {}
var coverage: Dictionary[Vector2i, bool] = {}
var last_pose := Transform3D()
var last_size := -1.0
var last_viewport := Rect2()


func register(label: String, mesh: ArrayMesh) -> void:
	var model := Model.new()
	model.instance.transform_format = MultiMesh.TRANSFORM_3D
	model.instance.use_colors = true
	model.instance.mesh = mesh
	models[label] = model


func add_piece(label: String, pose: Transform3D, tint := Color.WHITE, cliff := AABB()) -> Piece:
	var p := pose.origin
	var axes := pose.basis
	var sector := Vector2i((Vector2(p.x, p.z) / SECTOR).floor())
	var model: Model = models[label]
	var piece := Piece.new()
	piece.label = label
	piece.data = PackedFloat32Array([
		axes.x.x, axes.y.x, axes.z.x, p.x,
		axes.x.y, axes.y.y, axes.z.y, p.y,
		axes.x.z, axes.y.z, axes.z.z, p.z,
		tint.r, tint.g, tint.b, tint.a,
	])
	piece.bounds = pose * model.instance.mesh.get_aabb()
	var extent := piece.bounds.merge(cliff) if cliff.has_surface() else piece.bounds
	sector_bounds[sector] = sector_bounds[sector].merge(extent) if sector_bounds.has(sector) else extent
	model.sectors.get_or_add(sector, []).append(piece)
	model.count += 1
	return piece


func install(parent: Node3D) -> void:
	name = "分区环境模型"
	parent.add_child(self)
	for label: String in models:
		var model: Model = models[label]
		if model.count == 0:
			continue
		model.instance.instance_count = model.count
		model.instance.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.name = label
		node.multimesh = model.instance
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


func refresh(camera: Camera3D) -> void:
	var pose := camera.get_camera_transform()
	var viewport := camera.get_viewport().get_visible_rect()
	if pose == last_pose and viewport == last_viewport and camera.size == last_size:
		return
	last_pose = pose
	last_viewport = viewport
	last_size = camera.size
	var frustum := camera.get_frustum()
	var next: Dictionary[Vector2i, bool] = {}
	for sector: Vector2i in sector_bounds:
		if intersects_frustum(sector_bounds[sector].grow(MARGIN), frustum):
			next[sector] = true
	if next == coverage:
		return
	coverage = next
	for model: Model in models.values():
		update_model(model)


func update_model(model: Model) -> void:
	for piece in model.active:
		piece.slot = -1
	model.active.clear()
	for sector: Vector2i in model.sectors:
		if coverage.has(sector):
			model.active.append_array(model.sectors[sector])
	if model.active.is_empty():
		model.instance.visible_instance_count = 0
		return
	var buffer := PackedFloat32Array()
	buffer.resize(model.count * STRIDE)
	var bounds := model.active[0].bounds
	for i in model.active.size():
		var piece := model.active[i]
		piece.slot = i
		bounds = bounds.merge(piece.bounds)
		for column in STRIDE:
			buffer[i * STRIDE + column] = piece.data[column]
	# Publish the entire prefix and its bounds together when a model's sectors change.
	model.instance.custom_aabb = bounds.grow(0.01)
	model.instance.buffer = buffer
	model.instance.visible_instance_count = model.active.size()


static func intersects_frustum(bounds: AABB, planes: Array[Plane]) -> bool:
	var center := bounds.get_center()
	var half := bounds.size * 0.5
	for plane in planes:
		if plane.distance_to(center) > half.dot(plane.normal.abs()):
			return false
	return true
