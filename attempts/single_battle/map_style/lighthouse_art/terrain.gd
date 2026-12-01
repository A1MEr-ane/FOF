extends RefCounted

const Map := preload("../../siege_map.gd")
const MeshBatch := preload("geometry.gd")
const GROUND := preload("terrain.gdshader")
const SEA := preload("sea.gdshader")
const GRASS := [Color("#786751"), Color("#51583d"), Color("#596048"), Color("#616950")]
const ROCK := Color("#666483")
const RIM := Color("#777c57")
const FIELD_SCALE := 2
const FIELD_MARGIN := 4
const SHORE_REACH := 3.5
const ROAD_TRANSITION := 0.28
const COVE_STEPS := 16
const PLATFORM_LIFT := 0.071
const DOCK_LIFT := 0.055

# The polygon edges come from the elevation grid. These curves only paint the walkable tops.
const TRAILS := [
	[2.9, [[32, 62], [32.7, 57], [34, 53], [34, 50], [35.6, 47], [38.4, 45],
		[40.7, 41], [42.1, 36], [41.5, 32], [41.5, 28], [42.4, 26], [46.2, 25.8],
		[51.6, 27.4], [56.6, 27.5], [59.1, 26], [59.5, 24], [59.5, 20], [59.5, 18.5], [63, 18.5]]],
	[1.08, [[46.7, 58.2], [47, 54], [47, 50], [45, 48.7], [40, 47.4], [36, 47]]],
	[1.45, [[39.5, 43.7], [36, 43.2], [31.7, 44], [27.6, 42.7], [24, 42], [20, 42], [15, 41.7]]],
	[1.25, [[41.7, 37.6], [45.5, 37.1], [49.8, 38.1], [53.1, 40.9], [58, 42],
		[62.4, 45.5], [66, 46], [69, 47.5], [71.4, 50.8], [74.9, 55.2], [75, 59.1]]],
	[0.90, [[74, 31], [75.8, 28.8], [78.5, 26.1], [81.8, 26.0]]],
	[0.82, [[21.4, 59.2], [25.2, 59.9], [29.4, 57.9], [32.7, 57]]],
]

var map: Map
var ground: MeshInstance3D
var details: MeshInstance3D
var water: MeshInstance3D
var ground_material := ShaderMaterial.new()
var water_material := ShaderMaterial.new()
var field_size: Vector2i
var field := PackedByteArray()
var courtyard: Rect2
var cove_stairs: Rect2
var dock: Rect2
var platforms: Array[Rect2] = []
var rim_cells := PackedByteArray()
var cliff_feet: Array[Vector3] = []
var surf_rocks: Array[Vector2] = []
var rng := RandomNumberGenerator.new()


func _init(terrain: Map) -> void:
	map = terrain
	courtyard = MeshBatch.rect(map.cfg.keep_courtyard).grow(-0.25)
	cove_stairs = MeshBatch.rect(map.ramps[3].rect)
	dock = MeshBatch.rect(map.cfg.dock_rect)
	for platform: Array in map.cfg.lighthouse.archer_platforms:
		platforms.append(MeshBatch.rect(platform))
	rng.seed = 126015
	field_size = Vector2i(map.width + FIELD_MARGIN * 2, map.depth + FIELD_MARGIN * 2) * FIELD_SCALE
	field.resize(field_size.x * field_size.y * 4)
	for i in range(1, field.size(), 4):
		field[i] = 255
	rim_cells.resize(map.land.size())


func install(parent: Node3D) -> void:
	var batch := MeshBatch.new()
	make_land(batch)
	for trail: Array in TRAILS:
		paint_trail(float(trail[0]), trail[1])
	for ramp: Dictionary in map.ramps:
		var rect := MeshBatch.rect(ramp.rect)
		var axis := int(ramp.axis == "z")
		var start := rect.get_center()
		var end := start
		start[axis] = rect.position[axis] + 0.32
		end[axis] = rect.end[axis] - 0.32
		stamp_road(start, end, rect.size[1 - axis] * 0.5 + 0.13)
	for rock in surf_rocks:
		stamp_shore(rock, rock, 0.32)
	var texture := ImageTexture.create_from_image(Image.create_from_data(field_size.x, field_size.y,
		false, Image.FORMAT_RGBA8, field))
	ground_material.shader = GROUND
	water_material.shader = SEA
	for material in [ground_material, water_material]:
		material.set_shader_parameter("field", texture)
		material.set_shader_parameter("field_origin", Vector2.ONE * -FIELD_MARGIN)
		material.set_shader_parameter("field_size", Vector2(field_size) / FIELD_SCALE)
	ground_material.set_shader_parameter("base_height", map.base_height)
	ground_material.set_shader_parameter("level_height", map.level_height)
	ground = batch.install(parent, "崖壁与台地", ground_material)

	var detail := MeshBatch.new()
	finish_ramps(detail)
	pave_yard(detail)
	details = detail.install(parent, "台阶、栈道与石板", ground_material, true)

	var plane := PlaneMesh.new()
	plane.size = Vector2(260.0, 260.0)
	water = MeshInstance3D.new()
	water.name = "海面"
	water.position = Vector3(map.width * 0.5, map.water_height, map.depth * 0.5)
	water.mesh = plane
	water.material_override = water_material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(water)


func make_land(batch: MeshBatch) -> void:
	var flat := PackedInt32Array()
	flat.resize(map.land.size())
	for z in map.depth:
		for x in map.width:
			var tile := Vector2i(x, z)
			var index := map.index(tile)
			if map.land[index] == 0:
				continue
			var height := map.height_in_tile(tile, Vector3(x + 0.5, 0, z + 0.5))
			var color: Color = GRASS[map.levels[index]]
			var border := [
				Vector2(x, z), Vector2(x + 1, z), Vector2(x + 1, z + 1), Vector2(x, z + 1)]
			var directions := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
			var outline: Array[Vector3] = []
			for i in 4:
				var a := at_in_tile(tile, border[i])
				var b := at_in_tile(tile, border[(i + 1) % 4])
				outline.append(a)
				var neighbor: Vector2i = tile + directions[i]
				var sea := not map.in_bounds(neighbor) or map.land[map.index(neighbor)] == 0
				var foot_a := map.water_height - 0.40 if sea else map.height_in_tile(neighbor, a)
				var foot_b := map.water_height - 0.40 if sea else map.height_in_tile(neighbor, b)
				if sea:
					stamp_shore(border[i], border[(i + 1) % 4])
				if maxf(a.y - foot_a, b.y - foot_b) < 0.015:
					continue
				rim_cells[index] = 1
				var outward := Vector3(directions[i].x, 0, directions[i].y)
				var seam := sin((x * 1.8 + z * 3.01 + i * 1.64))
				var center := a.lerp(b, 0.52 + seam * 0.18)
				var dip := minf(0.22, 0.055 + (seam + 1.0) * 0.081) if map.ramp_ids[index] < 0 else 0.0
				center -= outward * dip
				center = at_in_tile(tile, Vector2(center.x, center.z))
				outline.append(center)
				var has_rim := height > map.base_height + map.level_height * 0.4
				draw_cliff(batch, tile, [a, center, b], [foot_a, foot_b], outward, color, has_rim)
				if has_rim and foot_a < a.y - 1.0 and rng.randf() < 0.46:
					cliff_feet.append(Vector3((a.x + b.x) * 0.5, maxf(map.water_height, (foot_a + foot_b) * 0.5),
						(a.z + b.z) * 0.5) + outward * rng.randf_range(0.14, 0.34))
			if rim_cells[index] == 0 and map.ramp_ids[index] < 0:
				flat[index] = map.levels[index] + 1
			else:
				var middle := Vector3(x + 0.5, height, z + 0.5)
				for i in outline.size():
					batch.face([middle, outline[i], outline[(i + 1) % outline.size()]], Vector3.UP, color, true)
	merge_flats(batch, flat)


func draw_cliff(batch: MeshBatch, tile: Vector2i, top: Array[Vector3], feet: Array,
		outward: Vector3, grass: Color, has_rim: bool) -> void:
	var low_a := Vector3(top[0].x, minf(top[0].y, feet[0]), top[0].z)
	var low_b := Vector3(top[2].x, minf(top[2].y, feet[1]), top[2].z)
	var low_c := low_a.lerp(low_b, 0.49) - outward * 0.022
	var bottom := [low_a, low_c, low_b]
	var shoulder := [low_a.lerp(top[0], 0.58), low_c.lerp(top[1], 0.62), low_b.lerp(top[2], 0.58)]
	shoulder[1] -= outward * 0.10
	for i in 2:
		var tone := ROCK.lightened(rng.randf_range(-0.15, 0.15))
		batch.face([bottom[i], bottom[i + 1], shoulder[i + 1], shoulder[i]], outward, tone.darkened(0.15))
		batch.face([shoulder[i], shoulder[i + 1], top[i + 1], top[i]], outward, tone)
		if has_rim:
			var inset := outward * (0.12 if map.ramp_ids[map.index(tile)] < 0 else 0.061)
			var left := top[i] - inset
			var right := top[i + 1] - inset
			left = at_in_tile(tile, Vector2(left.x, left.z))
			right = at_in_tile(tile, Vector2(right.x, right.z))
			var lift := Vector3.UP * (0.009 + 0.004 * (outward.x + 1.0) + 0.002 * outward.z)
			batch.face([top[i] + lift, top[i + 1] + lift, right + lift, left + lift], Vector3.UP,
				RIM, true, false, PackedColorArray([RIM, RIM.darkened(0.10), grass, grass]))


func merge_flats(batch: MeshBatch, flat: PackedInt32Array) -> void:
	for z in map.depth:
		for x in map.width:
			var tile := Vector2i(x, z)
			var level := flat[map.index(tile)]
			if level == 0:
				continue
			var end_x := x + 1
			while end_x < map.width and flat[z * map.width + end_x] == level:
				end_x += 1
			var end_z := z + 1
			while end_z < map.depth:
				var matches := true
				for column in range(x, end_x):
					if flat[end_z * map.width + column] != level:
						matches = false
						break
				if not matches:
					break
				end_z += 1
			for row in range(z, end_z):
				for column in range(x, end_x):
					flat[row * map.width + column] = 0
			var y := map.base_height + float(level - 1) * map.level_height
			batch.face([Vector3(x, y, z), Vector3(end_x, y, z), Vector3(end_x, y, end_z), Vector3(x, y, end_z)],
				Vector3.UP, GRASS[level - 1], true)


func finish_ramps(batch: MeshBatch) -> void:
	var stone := Color("#8a8190")
	var wood := Color("#806551")
	for i in map.ramps.size():
		var rect := MeshBatch.rect(map.ramps[i].rect)
		var steps := i == 3
		var boards := i == 2
		if steps or boards:
			var count := COVE_STEPS if steps else 9
			var stride := rect.size.x / count
			for n in count:
				var left := rect.position.x + stride * n
				var right := left + stride
				var z := rect.get_center().y
				var high := foot(Vector2(left + 0.001, z)).y
				var low := foot(Vector2(right - 0.001, z)).y
				if steps:
					var height := high - low + 0.022
					batch.box(Vector3((left + right) * 0.5, high - height * 0.5 + 0.024, z),
						Vector3(stride, height, rect.size.y - 0.065), stone.lightened(rng.randf_range(-0.11, 0.10)))
				else:
					var north := rect.position.y + 0.08
					var south := rect.end.y - 0.08
					batch.face([Vector3(left, high + 0.044, north), Vector3(right - 0.028, low + 0.048, north),
						Vector3(right - 0.028, low + 0.048, south), Vector3(left, high + 0.044, south)],
						Vector3.UP, wood.lightened(rng.randf_range(-0.09, 0.15)))
			if boards:
				for side: float in [rect.position.y + 0.10, rect.end.y - 0.10]:
					var a := foot(Vector2(rect.position.x + 0.04, side))
					var b := foot(Vector2(rect.end.x - 0.04, side))
					batch.timber(a + Vector3.UP * 0.28, b + Vector3.UP * 0.28, 0.105, wood)
					for n in 4:
						var p := a.lerp(b, n / 3.0)
						batch.timber(p - Vector3.UP * 0.16, p + Vector3.UP * 0.36, 0.14, wood)
			continue
		if i < 4:
			continue
		for x: float in [rect.position.x + 0.10, rect.end.x - 0.10]:
			for n in 8:
				var p := foot(Vector2(x, rect.position.y + (n + 0.5) * rect.size.y / 8.0))
				batch.stone(p - Vector3.UP * 0.17, Vector3(0.23, 0.33, 0.62),
					stone.darkened(rng.randf_range(0.14, 0.32)), rng.randf() * TAU)


func pave_yard(batch: MeshBatch) -> void:
	var rect := courtyard
	var width := 0.77
	var depth := 0.59
	for row in ceili(rect.size.y / depth):
		var z := rect.position.y + row * depth
		var x := rect.position.x
		var stride := width * (0.5 if row % 2 == 0 else 1.0)
		while x < rect.end.x - 0.07:
			var far := minf(rect.end.x, x + stride)
			var south := minf(rect.end.y, z + depth)
			var center := foot(Vector2((x + far) * 0.5, (z + south) * 0.5)) + Vector3.UP * 0.019
			var color := Color("#66677a").lerp(Color("#737266"), rng.randf()).lightened(rng.randf_range(-0.15, 0.09))
			var half := Vector2(far - x - 0.042, south - z - 0.042) * 0.5
			if minf(half.x, half.y) > 0.019:
				var rim := batch._corners(half, minf(0.079, minf(half.x, half.y) * 0.60))
				var face: Array[Vector3] = []
				for point in rim:
					face.append(center + Vector3(point.x, 0, point.y))
				batch.face(face, Vector3.UP, color, true)
			x = far
			stride = width * rng.randf_range(0.86, 1.14)


func paint_trail(radius: float, points: Array) -> void:
	for i in range(1, points.size()):
		var p0 := coordinate(points[maxi(0, i - 2)])
		var p1 := coordinate(points[i - 1])
		var p2 := coordinate(points[i])
		var p3 := coordinate(points[mini(points.size() - 1, i + 1)])
		var last := p1
		var pieces := maxi(1, ceili(p1.distance_to(p2) / 2.0))
		for j in range(1, pieces + 1):
			var next := p1.cubic_interpolate(p2, p0, p3, float(j) / pieces)
			stamp_road(last, next, radius)
			last = next


func stamp_road(a: Vector2, b: Vector2, radius: float) -> void:
	var bounds := Rect2(a.min(b), (b - a).abs()).grow(radius + ROAD_TRANSITION)
	var from := field_pixel(bounds.position)
	var to := field_pixel(bounds.end)
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var p := field_point(x, y)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			var weight := 1.0 - smoothstep(radius - ROAD_TRANSITION, radius + ROAD_TRANSITION, d)
			var k := (y * field_size.x + x) * 4
			field[k] = maxi(field[k], roundi(weight * 255.0))


func stamp_shore(a: Vector2, b: Vector2, inset := 0.0) -> void:
	var bounds := Rect2(a.min(b), (b - a).abs()).grow(SHORE_REACH)
	var from := field_pixel(bounds.position)
	var to := field_pixel(bounds.end)
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var p := field_point(x, y)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			var k := (y * field_size.x + x) * 4 + 1
			field[k] = mini(field[k], roundi(clampf((d - inset) / SHORE_REACH, 0.0, 1.0) * 255.0))


func stamp_light(center: Vector3, radius: float, strength: float) -> void:
	var at := Vector2(center.x, center.z)
	var from := field_pixel(at - Vector2.ONE * radius)
	var to := field_pixel(at + Vector2.ONE * radius)
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var p := field_point(x, y)
			var ground_point := foot(p)
			if absf(ground_point.y - center.y) > 0.75:
				continue
			var falloff := 1.0 - smoothstep(radius * 0.04, radius, p.distance_to(at))
			var k := (y * field_size.x + x) * 4 + 2
			field[k] = mini(255, field[k] + roundi(falloff * strength * 255.0))


func field_pixel(p: Vector2) -> Vector2i:
	return Vector2i(((p + Vector2.ONE * FIELD_MARGIN) * FIELD_SCALE).floor()).clamp(Vector2i.ZERO, field_size - Vector2i.ONE)


func field_point(x: int, y: int) -> Vector2:
	return (Vector2(x, y) + Vector2.ONE * 0.5) / FIELD_SCALE - Vector2.ONE * FIELD_MARGIN


func on_road(p: Vector2) -> bool:
	var pixel := field_pixel(p)
	return field[(pixel.y * field_size.x + pixel.x) * 4] > 90


func surface_lift(p: Vector3) -> float:
	var ramp: int = map.ramp_ids[map.index(map.tile(p))] if map.is_land_at(p) else -1
	if ramp == 3:
		var stride := cove_stairs.size.x / COVE_STEPS
		var front := cove_stairs.position.x + floorf((p.x - cove_stairs.position.x) / stride) * stride
		var tread := foot(Vector2(front + 0.001, p.z)).y + 0.024
		return tread - map.height_at(p)
	if ramp == 2:
		return 0.044
	var at := Vector2(p.x, p.z)
	for platform in platforms:
		if platform.has_point(at):
			return PLATFORM_LIFT
	if dock.has_point(at):
		return DOCK_LIFT
	if courtyard.has_point(at):
		return 0.019
	return 0.0


func foot(p: Vector2) -> Vector3:
	var point := Vector3(p.x, 0, p.y)
	point.y = map.height_at(point)
	return point


func at_in_tile(tile: Vector2i, p: Vector2) -> Vector3:
	var point := Vector3(p.x, 0, p.y)
	point.y = map.height_in_tile(tile, point)
	return point


static func coordinate(entry: Array) -> Vector2:
	return Vector2(entry[0], entry[1])
