extends RefCounted

const MeshBatch := preload("geometry.gd")
const LIFT := 0.061
const PALETTE := [Color("#a09b92"), Color("#898b8b"), Color("#97929d"), Color("#8e928e")]

var bounds: Rect2
var rows: Array[Array] = []
var pitch: float
var instance: MultiMeshInstance3D


func _init(rect: Rect2) -> void:
	bounds = rect.grow(-0.46)


func install(parent: Node3D, height: float, material: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 132027
	var row_count := ceili(bounds.size.y / 1.03)
	pitch = bounds.size.y / row_count
	var transforms: Array[Transform3D] = []
	var tints := PackedColorArray()
	for row in row_count:
		var slabs: Array[Rect2] = []
		rows.append(slabs)
		var z := bounds.position.y + row * pitch
		var t := (row + 0.5) / row_count
		var west := bounds.position.x + lerpf(0.64, 1.42, 0.5 + 0.5 * sin(t * 7.0))
		var east := bounds.end.x - lerpf(0.34, 2.85, pow(absf(t * 2.0 - 1.0), 1.8))
		west += 3.4 * minf(1.0, maxf(0.0, 0.64 - t) * 3.1)
		var cursor := west
		var span := 0.94 if row % 2 == 0 else 1.75
		while east - cursor >= 0.65:
			var end := minf(cursor + span, east)
			if east - end < 0.65:
				end = east
			var stone := Rect2(cursor + 0.045, z + 0.045, end - cursor - 0.09, pitch - 0.09)
			var center := stone.get_center()
			var y := height + rng.randf_range(-0.007, 0.008)
			var axes := Basis.from_scale(Vector3(stone.size.x, 1, stone.size.y))
			transforms.append(Transform3D(axes, Vector3(center.x, y, center.y)))
			var tint: Color = PALETTE[rng.randi_range(0, PALETTE.size() - 1)]
			tints.append(tint.lightened(rng.randf_range(-0.07, 0.07)).srgb_to_linear())
			slabs.append(stone)
			cursor = end
			span = rng.randf_range(1.34, 2.20)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = slab_mesh(material)
	batch.instance_count = transforms.size()
	var extent := transforms[0] * batch.mesh.get_aabb()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
		batch.set_instance_color(i, tints[i])
		extent = extent.merge(transforms[i] * batch.mesh.get_aabb())
	batch.custom_aabb = extent.grow(0.01)
	instance = MultiMeshInstance3D.new()
	instance.name = "灯塔院石板"
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


func lift_at(at: Vector2) -> float:
	if not bounds.has_point(at) or rows.is_empty():
		return 0.0
	var index := mini(rows.size() - 1, floori((at.y - bounds.position.y) / pitch))
	for slab: Rect2 in rows[index]:
		if slab.has_point(at):
			return LIFT
	return 0.0


static func slab_mesh(material: Material) -> ArrayMesh:
	var shape := PackedVector2Array([
		Vector2(-0.47, -0.5), Vector2(0.42, -0.49), Vector2(0.5, -0.34),
		Vector2(0.49, 0.37), Vector2(0.41, 0.49), Vector2(-0.41, 0.5),
		Vector2(-0.5, 0.38), Vector2(-0.49, -0.37),
	])
	var mesh := MeshBatch.new()
	var top: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	for p in shape:
		top.append(Vector3(p.x * 0.93, LIFT, p.y * 0.91))
		bottom.append(Vector3(p.x, -0.040, p.y))
	mesh.face(top, Vector3.UP, Color.WHITE, true)
	for i in shape.size():
		var j := (i + 1) % shape.size()
		var outward := Vector3.UP.cross(bottom[j] - bottom[i])
		mesh.face([bottom[i], bottom[j], top[j], top[i]], outward, Color("#d6d1ce"), true)
	return mesh.surface(material)
