extends "res://attempts/single_battle/map_style/mesh_palette.gd"
## Flat-shaded construction shared by the terrain and the coastal buildings.

const OPAQUE := preload("scenery.gdshader")


func _init() -> void:
	cool_shade = Color(0.44, 0.47, 0.69)
	moon_white = Color(0.88, 0.96, 1.15)


func install(parent: Node3D, label: String, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = surface(material)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func vertex_count() -> int:
	return _points.size()


func mark_ground_detail(first: int) -> void:
	for i in range(first, _uvs.size()):
		_uvs[i] = Vector2.ONE


func surface(material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var indexed := SurfaceTool.new()
	indexed.create_from_arrays(arrays, Mesh.PRIMITIVE_TRIANGLES)
	indexed.index()
	indexed.set_material(material)
	return indexed.commit()

func roof_course(points: Array[Vector3], normal: Vector3, color: Color, course: int) -> void:
	var first := _uvs.size()
	face(points, normal, color)
	for i in range(first, _uvs.size()):
		_uvs[i] = Vector2(1.0, float(course % 2))

func install_instances(parent: Node3D, label: String, material: Material,
		transforms: Array[Transform3D], tints: Array[Color] = []) -> void:
	if transforms.is_empty():
		return
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = not tints.is_empty()
	instances.mesh = surface(material)
	instances.instance_count = transforms.size()
	for i in transforms.size():
		instances.set_instance_transform(i, transforms[i])
		if instances.use_colors:
			instances.set_instance_color(i, tints[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = instances
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

func box(center: Vector3, size: Vector3, color: Color, axes := Basis.IDENTITY, glow := false) -> void:
	var half := size * 0.5
	var base := center - axes.y * half.y
	var rim := PackedVector2Array([Vector2(-half.x, -half.z), Vector2(half.x, -half.z),
		Vector2(half.x, half.z), Vector2(-half.x, half.z)])
	form(base, axes, [rim, rim], [0.0, size.y], [color], color.lightened(0.08), glow)


func timber(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var reference := Vector3.RIGHT if absf(axis.dot(Vector3.FORWARD)) > 0.97 else Vector3.FORWARD
	var right := axis.cross(reference).normalized()
	box((a + b) * 0.5, Vector3(width, a.distance_to(b), width), color,
		Basis(right, axis, right.cross(axis)))


func cylinder(base: Vector3, bottom: float, top_radius: float, height: float, color: Color,
		sides := 10, glow := false) -> void:
	form(base, Basis.IDENTITY, [ring(sides, Vector2.ONE * bottom), ring(sides, Vector2.ONE * top_radius)],
		[0.0, height], [color], color.lightened(0.08), glow)


func stone(base: Vector3, span: Vector3, color: Color, seed: float) -> void:
	var radius := Vector2(span.x, span.z) * 0.5
	var lower := ring(5, radius, seed, 0.22)
	var upper := ring(5, radius * 0.58, seed, 0.22)
	var middle := Transform2D(0, Vector2.ONE * 0.77, 0, Vector2(-span.x * 0.10, 0)) * lower
	for i in upper.size():
		upper[i] += Vector2(-span.x * 0.12, span.z * 0.08)
	form(base, Basis.IDENTITY, [lower, middle, upper], [0.0, span.y * 0.55, span.y],
		[color.darkened(0.12), color], color.lightened(0.12))


static func ring(sides: int, radius: Vector2, phase := 0.0, irregularity := 0.0) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		var angle := i * TAU / sides + phase
		points.append(Vector2.from_angle(angle) * radius * (1.0 + sin(i * 3.23 + phase) * irregularity))
	return points


static func rect(coords: Array) -> Rect2:
	return Rect2(coords[0], coords[1], coords[2], coords[3])
