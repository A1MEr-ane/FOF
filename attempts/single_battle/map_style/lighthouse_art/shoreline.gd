extends RefCounted

const MeshBatch := preload("geometry.gd")
const WET_SAND := Color("#7b6b65")
const DRY_SAND := Color("#b4a084")
const WATER_LIP := 0.012
const SUBMERGED_DEPTH := 0.14

var links: Dictionary[Vector2i, Vector2i] = {}
var rim: Dictionary[Vector2i, Vector3] = {}
var waterlines: Array[PackedVector2Array] = []


func add_edge(from: Vector2i, to: Vector2i, a: Vector3, b: Vector3) -> void:
	links[from] = to
	rim[from] = a
	rim[to] = b


func install(batch: MeshBatch, water_height: float, stamp: Callable) -> void:
	var ends := {}
	for corner: Vector2i in links.values():
		ends[corner] = true
	var pending := links.duplicate()
	for corner: Vector2i in links:
		if not ends.has(corner):
			draw_strip(trace(corner, pending), batch, water_height, stamp)
	# An isolated sandbar can also give a closed run.
	while not pending.is_empty():
		draw_strip(trace(pending.keys()[0], pending), batch, water_height, stamp)


func trace(start: Vector2i, pending: Dictionary) -> PackedVector3Array:
	var path := PackedVector3Array([rim[start]])
	var corner := start
	while pending.has(corner):
		var next: Vector2i = pending[corner]
		pending.erase(corner)
		path.append(rim[next])
		corner = next
	return path


func draw_strip(path: PackedVector3Array, batch: MeshBatch, water_height: float, stamp: Callable) -> void:
	var closed := path[0] == path[-1]
	var last := path.size() - 1
	var points := PackedVector2Array()
	for i in path.size():
		var p := Vector2(path[i].x, path[i].z)
		var before := sample(path, i - 1, closed) * 0.25 + sample(path, i - 2, closed) * 0.0625
		var after := sample(path, i + 1, closed) * 0.25 + sample(path, i + 2, closed) * 0.0625
		points.append(p * 0.375 + before + after)
	var bank := PackedVector2Array()
	for i in points.size():
		var previous := points[posmod(i - 1, last) if closed else maxi(0, i - 1)]
		var ahead := points[posmod(i + 1, last) if closed else mini(last, i + 1)]
		var tangent := (ahead - previous).normalized()
		var normal := Vector2(tangent.y, -tangent.x)
		var taper := 1.0 if closed else smoothstep(0.0, 3.0, minf(i, last - i))
		var noise := 0.25 * sin(points[i].x * 0.63 + points[i].y * 0.47)
		var original := Vector2(path[i].x, path[i].z)
		bank.append(original.lerp(points[i] + normal * (1.19 + noise), taper))
	var shore := PackedVector2Array()
	for i in last * 3 + 1:
		var segment := mini(last - 1, i / 3)
		var f := i / 3.0 - segment
		var p := bank[segment].cubic_interpolate(bank[segment + 1],
			bank[posmod(segment - 1, last) if closed else maxi(0, segment - 1)],
			bank[posmod(segment + 2, last) if closed else mini(last, segment + 2)], f)
		shore.append(p)

	var submerged := PackedVector2Array()
	var contact := PackedVector2Array()
	var steps := shore.size() - 1
	for i in shore.size():
		var previous := shore[posmod(i - 1, steps) if closed else maxi(0, i - 1)]
		var ahead := shore[posmod(i + 1, steps) if closed else mini(steps, i + 1)]
		var tangent := (ahead - previous).normalized()
		var taper := 1.0 if closed else smoothstep(0.0, 3.0, minf(i, steps - i) / 3.0)
		var p := shore[i]
		submerged.append(p + Vector2(tangent.y, -tangent.x) * 0.48 * taper)
		contact.append(p.lerp(submerged[i], WATER_LIP / (WATER_LIP + SUBMERGED_DEPTH)))
		if i > 0:
			stamp.call(contact[i - 1], contact[i])
	waterlines.append(contact)

	var start := 0
	for i in range(1, last + 1):
		if i == last or (i - start >= 3 and can_cut(path, shore, i)):
			draw_bank(path.slice(start, i + 1), shore.slice(start * 3, i * 3 + 1), batch, water_height + WATER_LIP)
			start = i
	for i in range(1, shore.size()):
		batch.face([point(shore[i - 1], water_height + WATER_LIP), point(submerged[i - 1], water_height - SUBMERGED_DEPTH),
			point(submerged[i], water_height - SUBMERGED_DEPTH), point(shore[i], water_height + WATER_LIP)],
			Vector3.UP, WET_SAND, true)


func can_cut(path: PackedVector3Array, shore: PackedVector2Array, i: int) -> bool:
	var from := Vector2(path[i].x, path[i].z)
	var to := shore[i * 3]
	for j in range(maxi(0, i - 4), mini(path.size() - 1, i + 4)):
		if j == i or j == i - 1:
			continue
		if Geometry2D.segment_intersects_segment(from, to,
				Vector2(path[j].x, path[j].z), Vector2(path[j + 1].x, path[j + 1].z)) != null:
			return false
	for j in range(maxi(0, i * 3 - 12), mini(shore.size() - 1, i * 3 + 12)):
		if j == i * 3 or j == i * 3 - 1:
			continue
		if Geometry2D.segment_intersects_segment(from, to, shore[j], shore[j + 1]) != null:
			return false
	return true


func draw_bank(path: PackedVector3Array, shore: PackedVector2Array, batch: MeshBatch, lip_height: float) -> void:
	var vertices := path.duplicate()
	for i in range(shore.size() - 1, -1, -1):
		var p := point(shore[i], lip_height)
		if Vector2(p.x, p.z).distance_squared_to(Vector2(path[0].x, path[0].z)) < 0.0000001 \
				or Vector2(p.x, p.z).distance_squared_to(Vector2(path[-1].x, path[-1].z)) < 0.0000001:
			continue
		vertices.append(p)
	var outline := PackedVector2Array()
	for p in vertices:
		outline.append(Vector2(p.x, p.z))
	var indices := Geometry2D.triangulate_polygon(outline)
	if indices.is_empty():
		push_error("Cannot triangulate the Lighthouse beach strip at %s" % path[0])
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var center := (a + b + c) / 3.0
		var dry := clampf((center.y - lip_height) / 0.19, 0.0, 1.0)
		var tint := WET_SAND.lerp(DRY_SAND, 0.11 + dry * 0.65)
		tint = tint.lightened(0.026 * sin(center.x * 2.84 + center.z * 2.71))
		batch.face([a, b, c], Vector3.UP, tint, true)


static func sample(path: PackedVector3Array, i: int, closed: bool) -> Vector2:
	var last := path.size() - 1
	var p := path[posmod(i, last) if closed else clampi(i, 0, last)]
	return Vector2(p.x, p.z)


static func point(at: Vector2, height: float) -> Vector3:
	return Vector3(at.x, height, at.y)
