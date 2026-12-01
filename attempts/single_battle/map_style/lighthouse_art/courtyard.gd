extends RefCounted

const MeshBatch := preload("geometry.gd")
const PITCH := 1.23
const LIFT := 0.064
const PALETTE := [Color("#a39a88"), Color("#898d8f"), Color("#9b949a"), Color("#818780")]

class Slab:
	var face: PackedVector2Array
	var lift: float

var bounds: Rect2
var outline: PackedVector2Array
var slabs: Array[Slab] = []
var bins: Dictionary[Vector2i, Array] = {}
var instance: MeshInstance3D


func _init(rect: Rect2) -> void:
	bounds = rect.grow(-0.36)
	# The paving spreads out from the west gate, then rounds the tower.
	for p: Vector2 in [
		Vector2(0.0, 0.62), Vector2(0.10, 0.44), Vector2(0.21, 0.36),
		Vector2(0.24, 0.19), Vector2(0.38, 0.09), Vector2(0.54, 0.11),
		Vector2(0.71, 0.06), Vector2(0.86, 0.14), Vector2(0.95, 0.30),
		Vector2(0.94, 0.53), Vector2(0.99, 0.71), Vector2(0.89, 0.89),
		Vector2(0.72, 0.94), Vector2(0.61, 0.87), Vector2(0.47, 0.96),
		Vector2(0.28, 0.91), Vector2(0.15, 0.96), Vector2(0.04, 0.82),
	]:
		outline.append(bounds.position + p * bounds.size)


func install(parent: Node3D, height: float, material: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 133027
	var sites := PackedVector2Array()
	var dimensions := Vector2i((bounds.size / PITCH).ceil())
	var stride := bounds.size / Vector2(dimensions)
	for z in dimensions.y:
		for x in dimensions.x:
			var center := Vector2(x + rng.randf_range(0.09, 0.91), z + rng.randf_range(0.09, 0.91))
			sites.append(bounds.position + center * stride)

	var batch := MeshBatch.new()
	for i in sites.size():
		var center := sites[i]
		var rim := distance_to_rim(center)
		var inside := Geometry2D.is_point_in_polygon(center, outline)
		var keep := smoothstep(-0.93, 1.25, rim if inside else -rim) * 0.985
		if rng.randf() >= keep:
			if (inside or rim < 0.67) and rng.randf() < 0.53:
				add_grass(batch, center, height, rng.randf_range(0.08, 0.19))
			continue
		var cell := cell_at(i, sites, dimensions)
		if cell.size() < 3:
			continue
		var gap := rng.randf_range(0.045, 0.135)
		if rim < 0.8:
			gap += rng.randf_range(0.06, 0.21)
		var slab := Slab.new()
		slab.lift = LIFT + rng.randf_range(-0.015, 0.019)
		var tint: Color = PALETTE[rng.randi_range(0, PALETTE.size() - 1)]
		var edge: Array[Vector3] = []
		var top: Array[Vector3] = []
		for p in cell:
			var side := p.lerp(center, gap)
			var face := p.lerp(center, gap + 0.066)
			edge.append(Vector3(side.x, height - 0.038, side.y))
			top.append(Vector3(face.x, height + slab.lift, face.y))
			slab.face.append(face)
		batch.face(top, Vector3.UP, tint, true)
		for j in top.size():
			var next := (j + 1) % top.size()
			var outward := Vector3.UP.cross(edge[next] - edge[j])
			batch.face([edge[j], edge[next], top[next], top[j]], outward, tint.darkened(0.22), true)
		slabs.append(slab)
		var area := Rect2(slab.face[0], Vector2.ZERO)
		for p in slab.face:
			area = area.expand(p)
		var first := Vector2i(area.position.floor())
		var last := Vector2i(area.end.floor())
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				bins.get_or_add(Vector2i(x, y), []).append(slab)
	instance = batch.install(parent, "灯塔院石板", material)


func lift_at(at: Vector2) -> float:
	for slab: Slab in bins.get(Vector2i(at.floor()), []):
		if Geometry2D.is_point_in_polygon(at, slab.face):
			return slab.lift
	return 0.0


func distance_to_rim(at: Vector2) -> float:
	var distance := INF
	for i in outline.size():
		var near := Geometry2D.get_closest_point_to_segment(at, outline[i], outline[(i + 1) % outline.size()])
		distance = minf(distance, at.distance_squared_to(near))
	return sqrt(distance)


func cell_at(index: int, sites: PackedVector2Array, dimensions: Vector2i) -> PackedVector2Array:
	var cell := PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	var center := sites[index]
	var column := index % dimensions.x
	var row := index / dimensions.x
	# Clip the convex cell against the bisectors of the surrounding jittered sites.
	for z in range(maxi(0, row - 3), mini(dimensions.y, row + 4)):
		for x in range(maxi(0, column - 3), mini(dimensions.x, column + 4)):
			var neighbor := z * dimensions.x + x
			if neighbor == index:
				continue
			var axis := sites[neighbor] - center
			var midpoint := (sites[neighbor] + center) * 0.5
			var clipped := PackedVector2Array()
			var a := cell[-1]
			var previous := (a - midpoint).dot(axis)
			for b in cell:
				var current := (b - midpoint).dot(axis)
				if (current > 0.0) != (previous > 0.0):
					clipped.append(a.lerp(b, previous / (previous - current)))
				if current <= 0.0:
					clipped.append(b)
				a = b
				previous = current
			cell = clipped
	return cell


func add_grass(batch: MeshBatch, center: Vector2, height: float, blade: float) -> void:
	var base := Vector3(center.x, height - 0.035, center.y)
	for i in 3:
		var angle := i * TAU / 3.0 + center.x
		var direction := Vector3(cos(angle), 0, sin(angle))
		var root := base + direction * 0.058
		var cross := Vector3.UP.cross(direction) * 0.047
		var tip := root + Vector3.UP * blade + direction * 0.16
		var tint := Color("#697943").lightened(i * 0.045)
		batch.face([root - cross, root + cross, tip], direction, tint, true)
		batch.face([root - cross, root + cross, tip], -direction, tint.darkened(0.10), true)
