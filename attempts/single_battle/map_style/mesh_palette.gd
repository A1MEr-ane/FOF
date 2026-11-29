extends RefCounted

const MOON := Vector3(-0.58, 0.80, 0.18)
const COOL_SHADE := Color(0.36, 0.40, 0.72)
const MOON_WHITE := Color(0.96, 1.05, 1.29)

var cool_shade := COOL_SHADE
var moon_white := MOON_WHITE
var _points := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()


func surface(material: Material) -> ArrayMesh:
	var data: Array = []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _points
	data[Mesh.ARRAY_COLOR] = _colors
	data[Mesh.ARRAY_TEX_UV] = _uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.surface_set_material(0, material)
	return mesh


func face(points: Array[Vector3], outward: Vector3, pigment: Color, receives_ground_light := false,
		glow := false, vertex_pigments := PackedColorArray()) -> void:
	var normal := (points[2] - points[0]).cross(points[1] - points[0]).normalized()
	var reverse := normal.dot(outward) < 0.0
	if reverse:
		normal = -normal
	var ray := smoothstep(-0.38, 0.90, normal.dot(MOON))
	var light := cool_shade.lerp(moon_white, ray)
	var colors := PackedColorArray()
	for index in points.size():
		var color := (pigment if vertex_pigments.is_empty() else vertex_pigments[index]).srgb_to_linear()
		if not glow:
			color *= light
		colors.append(Color(color.r, color.g, color.b))
	for index in range(1, points.size() - 1):
		var b := index + 1 if reverse else index
		var c := index if reverse else index + 1
		for corner: int in [0, b, c]:
			_points.append(points[corner])
			_colors.append(colors[corner])
			_uvs.append(Vector2(float(receives_ground_light), 0.0))


func top(outline: PackedVector2Array, height: float, pigment: Color) -> void:
	var indices := Geometry2D.triangulate_polygon(outline)
	assert(not indices.is_empty(), "Invalid plateau contour")
	for index in range(0, indices.size(), 3):
		var tri: Array[Vector3] = []
		for corner in range(3):
			var point := outline[indices[index + corner]]
			tri.append(Vector3(point.x, height, point.y))
		face(tri, Vector3.UP, pigment, true)


func bevel(at: Vector3, size: Vector3, pigment: Color, rounding: float,
		basis := Basis.IDENTITY, glow := false) -> void:
	var half := Vector2(size.x, size.z) * 0.5
	var rim := minf(rounding, minf(half.x, minf(half.y, size.y * 0.5)) * 0.75)
	var chamfer := minf(rim * 1.6, minf(half.x, half.y) * 0.62)
	var outer := _corners(half, chamfer)
	var inner := _corners(half - Vector2.ONE * (rim * 0.66), chamfer * 0.66)
	form(at, basis, [inner, outer, outer, inner], [0.0, rim, size.y - rim, size.y],
		[pigment.darkened(0.055), pigment, pigment.lightened(0.10)], pigment, glow)


func form(at: Vector3, basis: Basis, outlines: Array, heights: Array, pigments: Array,
		top_color: Color, glow := false) -> void:
	var rings: Array[Array] = []
	for level in outlines.size():
		var ring: Array[Vector3] = []
		for point: Vector2 in outlines[level]:
			ring.append(at + basis * Vector3(point.x, heights[level], point.y))
		rings.append(ring)
	var top_face: Array[Vector3] = []
	top_face.assign(rings[-1])
	face(top_face, basis.y, top_color, false, glow)
	var underside: Array[Vector3] = []
	underside.assign(rings[0])
	face(underside, -basis.y, pigments[0], false, glow)
	for level in range(rings.size() - 1):
		var lower := rings[level]
		var upper := rings[level + 1]
		for index in lower.size():
			var next := (index + 1) % lower.size()
			var edge: Vector3 = lower[next] - lower[index]
			var outward := basis.y.cross(edge)
			face([lower[index], lower[next], upper[next], upper[index]], outward,
				pigments[level], false, glow)


static func _corners(half: Vector2, chamfer: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-half.x + chamfer, -half.y), Vector2(half.x - chamfer, -half.y),
		Vector2(half.x, -half.y + chamfer), Vector2(half.x, half.y - chamfer),
		Vector2(half.x - chamfer, half.y), Vector2(-half.x + chamfer, half.y),
		Vector2(-half.x, half.y - chamfer), Vector2(-half.x, -half.y + chamfer),
	])
