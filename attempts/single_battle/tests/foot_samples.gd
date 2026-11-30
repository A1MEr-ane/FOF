extends RefCounted
## Reproduce the position skinning of bone_atlas.gdshaderinc on the CPU.

static func lowest_rows(mesh: ArrayMesh, image: Image, span: Vector2i) -> PackedFloat32Array:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var second_weights: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM1]
	var points := PackedVector4Array()
	for vertex in vertices:
		points.append(Vector4(vertex.x, vertex.y, vertex.z, 1.0))
	var minima := PackedFloat32Array()
	for row in range(span.x, span.x + span.y + 1):
		var vertical := PackedVector4Array()
		for joint in image.get_width() / 3:
			var texel := image.get_pixel(joint * 3 + 1, row)
			vertical.append(Vector4(texel.r, texel.g, texel.b, texel.a))
		var lowest := INF
		for vertex in vertices.size():
			var offset := vertex * 4
			var first := joints[offset + 3]
			var second := second_weights[vertex]
			var coefficients := vertical[int(joints[offset])] * first
			if second > 0.0001:
				coefficients += vertical[int(joints[offset + 1])] * second
			var remainder := 1.0 - first - second
			if remainder > 0.0001:
				coefficients += vertical[int(joints[offset + 2])] * remainder
			lowest = minf(lowest, coefficients.dot(points[vertex]))
		minima.append(lowest)
	return minima
