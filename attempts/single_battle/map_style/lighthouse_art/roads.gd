extends RefCounted
## Ribbon sections partition the visible ground, so their bevel meets the surrounding turf.

const DEPTH := 0.032
const WIDTHS := [-1.0, -0.87, -0.48, -0.31, 0.31, 0.48, 0.87, 1.0]
const PIGMENTS := [
	Color("#8d8066"), Color("#ab9677"), Color("#927e63"), Color("#a38d70"),
	Color("#927e63"), Color("#ab9677"), Color("#8d8066"),
]
const EPSILON := 0.00001

class Section:
	var a: PackedVector2Array
	var b: PackedVector2Array
	var outline: PackedVector2Array
	var bounds: Rect2
	var start: Vector2
	var end: Vector2
	var width_a: float
	var width_b: float
	var depth_a: float
	var depth_b: float

var bins: Dictionary[Vector2i, Array] = {}
var verges := PackedVector2Array()


func add_trail(width: float, control: PackedVector2Array, mark_verges: bool) -> void:
	var centers := PackedVector2Array([control[0]])
	for i in range(1, control.size()):
		var start := control[i - 1]
		var end := control[i]
		var steps := maxi(1, ceili(start.distance_to(end) / 0.78))
		for j in range(1, steps + 1):
			centers.append(start.cubic_interpolate(end, control[maxi(0, i - 2)],
				control[mini(control.size() - 1, i + 1)], float(j) / steps))
	var previous := PackedVector2Array()
	var previous_width := 0.0
	for i in centers.size():
		var p := centers[i]
		var end_row := i == 0 or i == centers.size() - 1
		var tangent := centers[mini(i + 1, centers.size() - 1)] - centers[maxi(i - 1, 0)]
		var across := Vector2(-tangent.y, tangent.x).normalized()
		var span := width + 0.058 * sin(p.x * 0.61 + p.y * 1.33) + 0.032 * sin(p.x * 2.34 - p.y * 0.68)
		if end_row:
			span *= 0.21
		var next := PackedVector2Array()
		for lane: float in WIDTHS:
			next.append(p + across * span * lane)
		if not previous.is_empty():
			var section := Section.new()
			section.a = previous
			section.b = next
			section.start = centers[i - 1]
			section.end = p
			section.width_a = previous_width
			section.width_b = span
			section.depth_a = 0.0 if i == 1 else DEPTH
			section.depth_b = 0.0 if end_row else DEPTH
			section.outline = PackedVector2Array([previous[0], next[0], next[-1], previous[-1]])
			section.bounds = polygon_bounds(section.outline)
			index_section(section)
		if mark_verges and not end_row and i % 5 == 2:
			var side := -1.0 if i % 2 == 0 else 1.0
			verges.append(p + across * side * (span + 0.16))
		previous = next
		previous_width = span


func index_section(section: Section) -> void:
	# Polygon corners along the coast can shift outside their source tile.
	var bounds := section.bounds.grow(0.50)
	var first := Vector2i(bounds.position.floor())
	var last := Vector2i(bounds.end.floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			bins.get_or_add(Vector2i(x, z), []).append(section)


func partition(tile: PackedVector2Array, sections: Array, lanes: Array) -> Array[PackedVector2Array]:
	var remaining: Array[PackedVector2Array] = [tile]
	var bounds := polygon_bounds(tile)
	for section: Section in sections:
		if not bounds.intersects(section.bounds):
			continue
		var outside: Array[PackedVector2Array] = []
		for polygon in remaining:
			var inside := polygon
			var fragments: Array[PackedVector2Array] = []
			for edge in section.outline.size():
				var a := section.outline[edge]
				var b := section.outline[(edge + 1) % section.outline.size()]
				var split := split_polygon(inside, a, b)
				inside = split[0]
				if inside.size() < 3:
					break
				if split[1].size() >= 3:
					fragments.append(split[1])
			if inside.size() < 3:
				outside.append(polygon)
				continue
			outside.append_array(fragments)
			for lane in range(1, WIDTHS.size() - 1):
				var split := split_polygon(inside, section.a[lane], section.b[lane])
				if split[1].size() >= 3:
					lanes.append([split[1], PIGMENTS[lane - 1]])
				inside = split[0]
				if inside.size() < 3:
					break
			if inside.size() >= 3:
				lanes.append([inside, PIGMENTS[-1]])
		remaining = outside
		if remaining.is_empty():
			break
	return remaining


func depth_at(p: Vector2, sections: Array) -> float:
	var depth := 0.0
	for section: Section in sections:
		if not section.bounds.grow(EPSILON).has_point(p):
			continue
		var a := section.a
		var b := section.b
		var left := (b[0] - a[0]).cross(p - a[0])
		var right := (a[-1] - b[-1]).cross(p - b[-1])
		if minf(left, right) < -EPSILON or (a[0] - a[-1]).cross(p - a[-1]) < -EPSILON \
				or (b[-1] - b[0]).cross(p - b[0]) < -EPSILON:
			continue
		var inner_left := (b[1] - a[1]).cross(p - a[1])
		var inner_right := (a[-2] - b[-2]).cross(p - b[-2])
		var bevel := 1.0
		if inner_left < 0:
			bevel = clampf(left / (left - inner_left), 0.0, 1.0)
		if inner_right < 0:
			bevel = clampf(right / (right - inner_right), 0.0, 1.0)
		var along := section.end - section.start
		var t := clampf(along.dot(p - section.start) / along.length_squared(), 0.0, 1.0)
		depth = maxf(depth, bevel * lerpf(section.depth_a, section.depth_b, t))
	return depth


func coverage(at: Vector2) -> float:
	var cover := 0.0
	for section: Section in bins.get(Vector2i(at.floor()), []):
		var point := Geometry2D.get_closest_point_to_segment(at, section.start, section.end)
		var t := point.distance_to(section.start) / section.start.distance_to(section.end)
		var width := lerpf(section.width_a, section.width_b, t)
		cover = maxf(cover, 1.0 - smoothstep(width - 0.10, width + 0.20, at.distance_to(point)))
	return cover


static func polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for p in polygon:
		bounds = bounds.expand(p)
	return bounds


static func split_polygon(polygon: PackedVector2Array, a: Vector2, b: Vector2) -> Array[PackedVector2Array]:
	var inside := PackedVector2Array()
	var outside := PackedVector2Array()
	var previous := polygon[-1]
	var edge := b - a
	var distance := edge.cross(previous - a)
	for point in polygon:
		var next := edge.cross(point - a)
		if (distance > EPSILON and next < -EPSILON) or (distance < -EPSILON and next > EPSILON):
			var crossing := previous.lerp(point, distance / (distance - next))
			inside.append(crossing)
			outside.append(crossing)
		if next >= -EPSILON:
			inside.append(point)
		if next <= EPSILON:
			outside.append(point)
		previous = point
		distance = next
	return [inside, outside]
