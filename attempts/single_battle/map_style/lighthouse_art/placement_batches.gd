extends Node3D
## Stream conservative orthographic ground sectors into one batch per mesh.

const SECTOR := 10.0
const MARGIN := 2.6

class Model:
	var instance := MultiMesh.new()
	var sectors: Dictionary[Vector2i, Array] = {}
	var count := 0

var models: Dictionary[String, Model] = {}
var coverage := Rect2i()
var ready_to_stream := false
var minimum_y: float
var maximum_y: float


func register(label: String, mesh: ArrayMesh) -> void:
	var model := Model.new()
	model.instance.transform_format = MultiMesh.TRANSFORM_3D
	model.instance.use_colors = true
	model.instance.mesh = mesh
	models[label] = model


func add_piece(label: String, pose: Transform3D, tint := Color.WHITE) -> void:
	var p := pose.origin
	var sector := Vector2i((Vector2(p.x, p.z) / SECTOR).floor())
	var model: Model = models[label]
	model.sectors.get_or_add(sector, []).append([pose, tint])
	model.count += 1


func install(parent: Node3D, lowest: float, highest: float) -> void:
	name = "分区环境模型"
	minimum_y = lowest
	maximum_y = highest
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
	var viewport := camera.get_viewport().get_visible_rect().size
	var ray := pose.basis.z
	var ground_right := pose.basis.x - ray * (pose.basis.x.y / ray.y)
	var ground_up := pose.basis.y - ray * (pose.basis.y.y / ray.y)
	var half := camera.size * 0.5
	var half_x := half * viewport.x / maxf(1.0, viewport.y)
	var extent := Vector2(absf(ground_right.x) * half_x + absf(ground_up.x) * half,
		absf(ground_right.z) * half_x + absf(ground_up.z) * half)
	var low := pose.origin + ray * ((minimum_y - pose.origin.y) / ray.y)
	var high := pose.origin + ray * ((maximum_y - pose.origin.y) / ray.y)
	var a := Vector2(low.x, low.z).min(Vector2(high.x, high.z)) - extent - Vector2.ONE * MARGIN
	var b := Vector2(low.x, low.z).max(Vector2(high.x, high.z)) + extent + Vector2.ONE * MARGIN
	var first := Vector2i((a / SECTOR).floor())
	var last := Vector2i((b / SECTOR).floor())
	var next := Rect2i(first, last - first + Vector2i.ONE)
	if ready_to_stream and next == coverage:
		return
	coverage = next
	ready_to_stream = true
	for model: Model in models.values():
		var i := 0
		for sector: Vector2i in model.sectors:
			if not coverage.has_point(sector):
				continue
			for piece: Array in model.sectors[sector]:
				model.instance.set_instance_transform(i, piece[0])
				model.instance.set_instance_color(i, piece[1])
				i += 1
		if model.count > 0:
			model.instance.visible_instance_count = i
