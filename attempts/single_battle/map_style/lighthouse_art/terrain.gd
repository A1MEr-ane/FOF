extends RefCounted

const Map := preload("../../siege_map.gd")
const MeshBatch := preload("geometry.gd")
const GROUND := preload("terrain.gdshader")
const SEA := preload("sea.gdshader")
const TOPS := [
	Color("#9d866a"), Color("#4e6045"), Color("#52634d"), Color("#5a6950"),
	Color("#796d60"), Color("#64635d"), Color("#605e59"), Color("#465440"), Color("#354943")
]
const ROCK := Color("#67636a")
const MOSS := Color("#646e48")
const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
const FIELD_SCALE := 2
const FIELD_MARGIN := 4
const SHORE_REACH := 5.2
const ROAD_TRANSITION := 0.33
const COVE_STEPS := 16
const GALLERY_STEPS := 8
const PLATFORM_LIFT := 0.071
const DOCK_LIFT := 0.055

# The polygon edges come from the elevation grid. These curves only paint the walkable tops.
const TRAILS := [
	[1.32, [[32, 65], [32.7, 57], [34, 53], [34, 50], [35.6, 47], [38.4, 45],
		[40.7, 41], [42.1, 36], [41.5, 32], [41.5, 28], [42.4, 26], [46.2, 25.8],
		[47.0, 27.0], [52.6, 28.7], [56.5, 29.5], [59.5, 30.3]]],
	[1.32, [[59.5, 19.3], [59.5, 17.5], [61.2, 16.7], [63.4, 16.3]]],
	[1.08, [[46.7, 58.2], [47, 54], [47, 50], [45, 48.7], [40, 47.4], [36, 47]]],
	[1.45, [[39.5, 43.7], [36, 43.2], [31.7, 44], [27.6, 42.7], [24, 42], [20, 42], [15, 41.7]]],
	[1.25, [[41.7, 37.6], [45.5, 37.1], [49.8, 38.1], [53.1, 40.9], [58, 42],
		[62.4, 45.5], [66, 46], [69, 47.5], [71.4, 50.8], [74.9, 55.2], [75, 59.1]]],
	[0.90, [[74, 31], [75.8, 28.8], [78.5, 26.1], [81.8, 26.0]]],
	[0.82, [[21.4, 59.2], [25.2, 59.9], [29.4, 57.9], [32.7, 57]]],
]

var map: Map
var entry_x: float
var corner_offsets := PackedVector2Array()
var ground: MeshInstance3D
var details: MeshInstance3D
var water: MeshInstance3D
var ground_material := ShaderMaterial.new()
var water_material := ShaderMaterial.new()
var field_size: Vector2i
var field := PackedByteArray()
var courtyard: Rect2
var cove_stairs: Rect2
var gallery_stairs: Rect2
var dock: Rect2
var platforms: Array[Rect2] = []
var rim_cells := PackedByteArray()
var cliff_feet: Array[Vector3] = []
var surf_rocks: Array[Vector2] = []
var rng := RandomNumberGenerator.new()


func _init(terrain: Map, forest_entry: float) -> void:
	map = terrain
	entry_x = forest_entry
	courtyard = MeshBatch.rect(map.cfg.keep_courtyard).grow(-0.25)
	cove_stairs = MeshBatch.rect(map.ramps[3].rect)
	var gallery := MeshBatch.rect(map.cfg.lighthouse.gallery_rect)
	gallery_stairs = Rect2(gallery.position + Vector2(-2.0, 0.42), Vector2(2.0, 1.0))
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
	paint_trail(1.34, [[entry_x, -3.0], [entry_x, 4], [entry_x - 0.48, 9], [entry_x - 2.9, 13]])
	for ramp: Dictionary in map.ramps:
		var rect := MeshBatch.rect(ramp.rect)
		var axis := int(ramp.axis == "z")
		var start := rect.get_center()
		var end := start
		start[axis] = rect.position[axis] + 0.32
		end[axis] = rect.end[axis] - 0.32
		stamp_road(start, end, minf(1.35, rect.size[1 - axis] * 0.5))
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
	var mottling := FastNoiseLite.new()
	mottling.seed = 127034
	mottling.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	mottling.fractal_type = FastNoiseLite.FRACTAL_NONE
	mottling.frequency = 0.086
	ground_material.set_shader_parameter("mottling",
		ImageTexture.create_from_image(mottling.get_seamless_image(128, 128)))
	ground_material.set_shader_parameter("forest_entry_x", entry_x)
	ground_material.set_shader_parameter("yard_min", courtyard.position)
	ground_material.set_shader_parameter("yard_max", courtyard.end)
	water_material.set_shader_parameter("shore_reach", SHORE_REACH)
	ground = batch.install(parent, "崖壁与台地", ground_material)

	var detail := MeshBatch.new()
	finish_ramps(detail)
	details = detail.install(parent, "台阶、栈道与石砌护墙", ground_material, true)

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
	var edges := find_edges()
	var flat := PackedInt32Array()
	flat.resize(map.land.size())
	for z in map.depth:
		for x in map.width:
			var tile := Vector2i(x, z)
			var index := map.index(tile)
			if map.land[index] == 0:
				continue
			var palette := top_palette(tile, index)
			var outline: Array[Vector3] = []
			var warped := false
			for side in 4:
				var corner: Vector2i = tile + CORNERS[side]
				var offset := corner_offsets[corner_index(corner)]
				outline.append(at_in_tile(tile, Vector2(corner) + offset))
				warped = warped or not offset.is_zero_approx()
				if not (edges[index] & (1 << side)):
					continue
				var far_corner: Vector2i = tile + CORNERS[(side + 1) % 4]
				var far := at_in_tile(tile, Vector2(far_corner) + corner_offsets[corner_index(far_corner)])
				var midpoint := outline[-1].lerp(far, 0.5)
				var direction: Vector2i = SIDES[side]
				var neighbor := tile + direction
				var sea := not is_land(neighbor)
				var foot := midpoint
				var outward := Vector3(direction.x, 0, direction.y)
				if map.ramp_ids[index] < 0 and (sea or not map.on_ramp(Vector3(neighbor.x + 0.5, 0, neighbor.y + 0.5))):
					var original := Vector2(tile) + (Vector2(CORNERS[side]) + Vector2(CORNERS[(side + 1) % 4])) * 0.5
					var edge_offset := (Vector2(midpoint.x, midpoint.z) - original).dot(Vector2(direction))
					var limit := 0.55 if sea or not map.walkable(neighbor) else 0.27
					var shift := clampf(edge_offset + coastline_wave(original) * 0.18, -0.27, limit) - edge_offset
					midpoint += outward * shift
					midpoint = at_in_tile(tile, Vector2(midpoint.x, midpoint.z))
				outline.append(midpoint)
				var top: Array[Vector3] = [outline[-2], midpoint, far]
				var bottom: Array[Vector3] = []
				for point: Vector3 in [top[0], midpoint if sea else foot, top[2]]:
					point.y = map.water_height - 0.23 if sea else map.height_in_tile(neighbor, point)
					bottom.append(point)
				if sea:
					for sample in 2:
						stamp_shore(Vector2(top[sample].x, top[sample].z),
							Vector2(top[sample + 1].x, top[sample + 1].z))
				draw_cliff(batch, top, bottom, outward, TOPS[palette])
			if edges[index] == 0 and not warped and map.ramp_ids[index] < 0:
				flat[index] = palette + 1
			else:
				var center := at_in_tile(tile, Vector2(tile) + Vector2.ONE * 0.5)
				for i in outline.size():
					batch.face([center, outline[i], outline[(i + 1) % outline.size()]],
						Vector3.UP, TOPS[palette], true)
	merge_flats(batch, flat)
	var north := map.top_height
	batch.face([Vector3(-100, north, -105), Vector3(map.width + 100, north, -105),
		Vector3(map.width, north, 0), Vector3(0, north, 0)], Vector3.UP, TOPS[8], true)
	for x: float in [0.0, float(map.width)]:
		var side := -1.0 if x == 0.0 else 1.0
		var wall_top: Array[Vector3] = [Vector3(x, north, 0), Vector3(x + side * 100, north, -105)]
		var wall_foot := Vector3.UP * (map.water_height - 0.23 - north)
		batch.face([wall_top[0], wall_top[1], wall_top[1] + wall_foot, wall_top[0] + wall_foot],
			Vector3.RIGHT * side, ROCK.darkened(0.25))


func find_edges() -> PackedByteArray:
	var edges := PackedByteArray()
	edges.resize(map.land.size())
	var corner_count := (map.width + 1) * (map.depth + 1)
	corner_offsets.resize(corner_count)
	var limits := PackedFloat32Array()
	limits.resize(corner_count)
	limits.fill(0.57)
	var fixed := PackedByteArray()
	fixed.resize(corner_count)
	for i in map.land.size():
		if map.land[i] == 0:
			continue
		var tile := Vector2i(i % map.width, i / map.width)
		if map.ramp_ids[i] >= 0:
			for corner: Vector2i in CORNERS:
				fixed[corner_index(tile + corner)] = 1
		for side in 4:
			var direction: Vector2i = SIDES[side]
			if tile.y == 0 and direction == Vector2i.UP:
				continue
			var neighbor := tile + direction
			var a_index := corner_index(tile + CORNERS[side])
			var b_index := corner_index(tile + CORNERS[(side + 1) % 4])
			if is_land(neighbor):
				var a := Vector2(tile + CORNERS[side])
				var b := Vector2(tile + CORNERS[(side + 1) % 4])
				if maxf(at_in_tile(tile, a).y - at_in_tile(neighbor, a).y,
						at_in_tile(tile, b).y - at_in_tile(neighbor, b).y) < 0.014:
					continue
				if map.walkable(neighbor):
					limits[a_index] = 0.23
					limits[b_index] = 0.23
			edges[i] |= 1 << side
			corner_offsets[a_index] += Vector2(direction)
			corner_offsets[b_index] += Vector2(direction)
		rim_cells[i] = int(edges[i] != 0)
	for i in corner_count:
		var direction := corner_offsets[i]
		var z := i / (map.width + 1)
		if direction.is_zero_approx() or z == 0 or fixed[i] != 0:
			corner_offsets[i] = Vector2.ZERO
			continue
		var p := Vector2(i % (map.width + 1), z)
		var corner_rounding := 0.12 if direction.x != 0.0 and direction.y != 0.0 else 0.0
		var offset := clampf(coastline_wave(p) - corner_rounding, -0.23, limits[i])
		corner_offsets[i] = direction.normalized() * offset
	return edges


func draw_cliff(batch: MeshBatch, top: Array[Vector3], bottom: Array[Vector3], outward: Vector3, grass: Color) -> void:
	var drop := top[1].y - bottom[1].y
	if drop > 0.84:
		var foot := bottom[1] + outward * 0.16
		if rng.randf() < 0.36:
			cliff_feet.append(Vector3(foot.x, maxf(map.water_height, foot.y), foot.z))
		var lower := PackedVector3Array()
		var upper := PackedVector3Array()
		for i in 3:
			var p := top[i]
			var undulation := coastline_wave(Vector2(p.x + p.y * 0.5, p.z))
			lower.append(bottom[i].lerp(p, 0.43 + undulation * 0.16) + outward * (0.06 + undulation * 0.13))
			upper.append(bottom[i].lerp(p, 0.86 + undulation * 0.14) - outward * (0.02 + undulation * 0.09))
		for i in 2:
			var seam := coastline_wave(Vector2(top[i].x - top[i].y * 0.3, top[i].z + 1.6))
			var stone := ROCK.lightened(seam * 0.13)
			batch.face([bottom[i], bottom[i + 1], lower[i + 1], lower[i]], outward, stone, false, false,
				PackedColorArray([stone.darkened(0.30), stone.darkened(0.30), stone.darkened(0.10), stone.darkened(0.10)]))
			batch.face([lower[i], lower[i + 1], upper[i + 1], upper[i]], outward, stone, false, false,
				PackedColorArray([stone.darkened(0.10), stone.darkened(0.10), stone.lightened(0.10), stone.lightened(0.10)]))
			var moss := MOSS.lerp(grass, 0.48)
			batch.face([upper[i], upper[i + 1], top[i + 1], top[i]], outward, moss, false, false,
				PackedColorArray([stone.lightened(0.10), stone.lightened(0.10), moss, moss]))
	else:
		for i in 2:
			batch.face([bottom[i], bottom[i + 1], top[i + 1], top[i]], outward, grass.darkened(0.29))


func top_palette(tile: Vector2i, index: int) -> int:
	if tile.y < 6 and map.blocked[index] != 0:
		return 8
	var rock := not map.rock_cells.is_empty() and map.rock_cells[index] != 0
	return map.levels[index] + (4 if rock else 0)


func corner_index(corner: Vector2i) -> int:
	return corner.y * (map.width + 1) + corner.x


func is_land(tile: Vector2i) -> bool:
	return map.in_bounds(tile) and map.land[map.index(tile)] != 0


static func coastline_wave(p: Vector2) -> float:
	return 0.32 * sin(p.x * 1.08 + p.y * 0.33) + 0.22 * sin(p.y * 1.32 - p.x * 0.48)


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
			var terrace := 3 if level == 9 else (level - 1) % 4
			var y := map.base_height + float(terrace) * map.level_height
			batch.face([Vector3(x, y, z), Vector3(end_x, y, z), Vector3(end_x, y, end_z), Vector3(x, y, end_z)],
				Vector3.UP, TOPS[level - 1], true)


func finish_ramps(batch: MeshBatch) -> void:
	var stone := Color("#858180")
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
			else:
				for side: float in [rect.position.y + 0.11, rect.end.y - 0.11]:
					for n in 5:
						var p := foot(Vector2(rect.position.x + (n + 0.5) * rect.size.x / 5.0, side))
						batch.stone(p, Vector3(0.37, 0.22, 0.29),
							stone.darkened(rng.randf_range(0.09, 0.25)), rng.randf() * TAU)
			continue
		if i < 4:
			continue
		var stones := ceili(rect.size.y / 0.65)
		var pitch := rect.size.y / stones
		for x: float in [rect.position.x + 0.11, rect.end.x - 0.11]:
			for n in stones:
				var p := foot(Vector2(x, rect.position.y + (n + 0.5) * pitch))
				var tint := stone.darkened(rng.randf_range(0.14, 0.28))
				batch.box(p - Vector3.UP * 0.045, Vector3(0.23, 0.29, pitch * 0.94), tint)
				if n % 3 == 1:
					batch.box(p - Vector3.UP * 0.23 + Vector3.BACK * pitch * 0.19,
						Vector3(0.25, 0.22, pitch * 0.85), tint.darkened(0.14))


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
			var rut := 1.0 - smoothstep(0.045, 0.15, absf(d - radius * 0.37))
			field[k + 3] = maxi(field[k + 3], roundi(rut * weight * 255.0))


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
			var same_surface := 1.0 - smoothstep(0.42, 1.26, absf(ground_point.y - center.y))
			var falloff := 1.0 - smoothstep(0.0, radius * radius, p.distance_squared_to(at))
			falloff *= falloff * same_surface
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
	if gallery_stairs.has_point(at):
		var tread := floorf((at.x - gallery_stairs.position.x) / gallery_stairs.size.x * GALLERY_STEPS) + 1.0
		return map.level_height * 0.5 * tread / GALLERY_STEPS
	for platform in platforms:
		if platform.has_point(at):
			return PLATFORM_LIFT
	if dock.has_point(at):
		return DOCK_LIFT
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
