extends RefCounted

const ArtTerrain := preload("../map_style/lighthouse_art/terrain.gd")
const Units := preload("../battle_units3d.gd")
const Occlusion := preload("building_occlusion.gd")
const SHADER := preload("../fx/lighthouse_cliff_silhouette.gdshader")

var edges: Array[ArtTerrain.CliffEdge]
var projected_edges: Dictionary[Vector2i, Array] = {}
var batches: Dictionary = {}
var parent: Node3D
var axes := Basis.IDENTITY
var indexed := false


func _init(container: Node3D, cliffs: Array[ArtTerrain.CliffEdge]) -> void:
	parent = container
	edges = cliffs


func start_frame(occlusion: Occlusion) -> void:
	for batch: Units.Batch in batches.values():
		batch.count = 0
	if indexed and axes.is_equal_approx(occlusion.axes):
		return
	indexed = true
	axes = occlusion.axes
	projected_edges.clear()
	for edge in edges:
		if maxf(edge.top_a.y - edge.foot_a.y, edge.top_b.y - edge.foot_b.y) < 0.75:
			continue
		var rect := Rect2(occlusion.project(edge.top_a), Vector2.ZERO)
		for at: Vector3 in [edge.top_b, edge.foot_a, edge.foot_b]:
			rect = rect.expand(occlusion.project(at))
		var lo := occlusion.cell(rect.position)
		var hi := occlusion.cell(rect.end)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				projected_edges.get_or_add(Vector2i(x, y), []).append(edge)


func hidden(at: Vector3, height: float, occlusion: Occlusion) -> bool:
	return cast(at + Vector3.UP * height * 0.52, occlusion) or cast(at + Vector3.UP * height * 0.86, occlusion)


func cast(at: Vector3, occlusion: Occlusion) -> bool:
	var p := occlusion.project(at)
	if not occlusion.screen.has_point(p):
		return false
	var eye := at + axes.z * (occlusion.eye_plane - at.dot(axes.z))
	for edge: ArtTerrain.CliffEdge in projected_edges.get(occlusion.cell(p), []):
		if at.y >= maxf(edge.top_a.y, edge.top_b.y):
			continue
		if Geometry3D.segment_intersects_triangle(at, eye, edge.top_a, edge.top_b, edge.foot_b) != null \
				or Geometry3D.segment_intersects_triangle(at, eye, edge.top_a, edge.foot_b, edge.foot_a) != null:
			return true
	return false


func push_model(model: Units.Model, faction: int) -> void:
	var source := model.body.instances
	var last := model.body.count - 1
	if not batches.has(model):
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("bone_atlas", model.atlas)
		material.set_shader_parameter("leg_time", 0.5)
		material.set_shader_parameter("walk_distance", 0.0)
		batches[model] = Units.Batch.new(parent, model.mesh, material, true)
	var batch: Units.Batch = batches[model]
	batch.allocate(source.instance_count)
	var pose := source.get_instance_custom_data(last).g
	batch.push(source.get_instance_transform(last), pose, 0.0, 0.0, float(faction))


func finish_frame() -> void:
	for batch: Units.Batch in batches.values():
		batch.flush()
