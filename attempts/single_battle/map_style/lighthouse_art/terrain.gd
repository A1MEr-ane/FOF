extends RefCounted

const Map := preload("../../siege_map.gd")
const MeshBatch := preload("geometry.gd")
const GROUND := preload("terrain.gdshader")
const SEA := preload("sea.gdshader")
const GRASS := Color("#56664e")
const ROCK := Color("#67636a")
const MOSS := Color("#656e50")
const FOREST_DEPTH := 28.0
const FOREST_MARGIN := 96.0
const WALKABLE_EDGE_SHIFT := 0.29
const ROCK_EDGE_SHIFT := 0.48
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
var corner_normals := PackedVector2Array()
var ground: MeshInstance3D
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
	var first_detail := batch.vertex_count()
	finish_ramps(batch)
	batch.mark_ground_detail(first_detail)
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
			var outline: Array[Vector3] = []
			var warped := false
			for corner: Vector2i in CORNERS:
				var at := tile + corner
				var offset := corner_offsets[corner_index(at)]
				outline.append(at_in_tile(tile, Vector2(at) + offset))
				warped = warped or offset != Vector2.ZERO
			for side in 4:
				if edges[index] & (1 << side):
					var next := (side + 1) % 4
					draw_cliff(batch, tile, side, outline[side], outline[next])
			if edges[index] == 0 and not warped and map.ramp_ids[index] < 0:
				flat[index] = map.levels[index] + 1
			else:
				var center := at_in_tile(tile, Vector2(tile) + Vector2.ONE * 0.5)
				for i in outline.size():
					batch.face([center, outline[i], outline[(i + 1) % outline.size()]], Vector3.UP, GRASS, true)
	merge_flats(batch, flat)
	var north := map.top_height
	# The mainland extends behind the playable grid. Only the canopy and its floor
	# meet the horizon, with no vertical faces at the edges of this extension.
	batch.face([Vector3(-FOREST_MARGIN, north, -FOREST_DEPTH),
		Vector3(map.width + FOREST_MARGIN, north, -FOREST_DEPTH),
		Vector3(map.width, north, 0), Vector3(0, north, 0)], Vector3.UP, GRASS, true)


func find_edges() -> PackedByteArray:
	var edges := PackedByteArray()
	edges.resize(map.land.size())
	var corner_count := (map.width + 1) * (map.depth + 1)
	corner_offsets.resize(corner_count)
	corner_normals.resize(corner_count)
	var turns := PackedVector2Array()
	turns.resize(corner_count)
	var links := PackedByteArray()
	links.resize(corner_count)
	var limits := PackedFloat32Array()
	limits.resize(corner_count)
	limits.fill(ROCK_EDGE_SHIFT)
	for i in map.land.size():
		if map.land[i] == 0:
			continue
		var tile := Vector2i(i % map.width, i / map.width)
		var limit := ROCK_EDGE_SHIFT
		if map.ramp_ids[i] >= 0:
			limit = 0.0
		elif map.walkable(tile):
			limit = WALKABLE_EDGE_SHIFT
		for corner: Vector2i in CORNERS:
			var j := corner_index(tile + corner)
			limits[j] = minf(limits[j], limit)
		for side in 4:
			var direction: Vector2i = SIDES[side]
			if tile.y == 0 and direction == Vector2i.UP:
				continue
			var neighbor := tile + direction
			var a: Vector2i = tile + CORNERS[side]
			var b: Vector2i = tile + CORNERS[(side + 1) % 4]
			if is_land(neighbor) and maxf(
					at_in_tile(tile, Vector2(a)).y - at_in_tile(neighbor, Vector2(a)).y,
					at_in_tile(tile, Vector2(b)).y - at_in_tile(neighbor, Vector2(b)).y) < 0.014:
				continue
			edges[i] |= 1 << side
			var first := corner_index(a)
			var last := corner_index(b)
			corner_normals[first] += Vector2(direction)
			corner_normals[last] += Vector2(direction)
			turns[first] += Vector2(b - a)
			turns[last] += Vector2(a - b)
			links[first] += 1
			links[last] += 1
		rim_cells[i] = int(edges[i] != 0)
	for i in corner_count:
		if links[i] == 0 or limits[i] == 0.0 or i < map.width + 1:
			continue
		var p := Vector2(i % (map.width + 1), i / (map.width + 1))
		var normal := corner_normals[i].normalized()
		var bend := turns[i] * 0.41 if links[i] == 2 else Vector2.ZERO
		corner_offsets[i] = (bend + normal * coastline_wave(p)).limit_length(limits[i])
	return edges


func draw_cliff(batch: MeshBatch, tile: Vector2i, side: int, a: Vector3, b: Vector3) -> void:
	var direction: Vector2i = SIDES[side]
	var neighbor := tile + direction
	var sea := not is_land(neighbor)
	var a_floor := a
	var b_floor := b
	a_floor.y = map.water_height - 0.23 if sea else minf(a.y, map.height_in_tile(neighbor, a))
	b_floor.y = map.water_height - 0.23 if sea else minf(b.y, map.height_in_tile(neighbor, b))
	var drop := maxf(a.y - a_floor.y, b.y - b_floor.y)
	if drop < 0.014:
		return
	var center := a_floor.lerp(b_floor, 0.5)
	var outward := Vector3(direction.x, 0, direction.y)
	if sea:
		stamp_shore(Vector2(a.x, a.z), Vector2(b.x, b.z))
	if drop > 0.84 and direction != Vector2i.UP and rng.randf() < 0.29:
		cliff_feet.append(Vector3(center.x, maxf(map.water_height, center.y), center.z) + outward * 0.21)
	# Skip north faces that stay back-facing even at the battle camera's yaw.
	var span := b - a
	if direction == Vector2i.UP and span.x > absf(span.z) * 0.14:
		return
	var a_tint := cliff_color(tile + CORNERS[side])
	var b_tint := cliff_color(tile + CORNERS[(side + 1) % 4])
	var upper_a := a_floor.lerp(a, 0.81 + 0.15 * coastline_wave(Vector2(a.x + a.y, a.z)))
	var upper_b := b_floor.lerp(b, 0.81 + 0.15 * coastline_wave(Vector2(b.x + b.y, b.z)))
	batch.face([upper_a, upper_b, b, a], outward, ROCK, false, true,
		PackedColorArray([a_tint, b_tint, b_tint.lerp(MOSS, 0.66), a_tint.lerp(MOSS, 0.66)]))
	batch.face([a_floor, b_floor, upper_b, upper_a], outward, ROCK, false, true,
		PackedColorArray([a_tint.darkened(0.22), b_tint.darkened(0.22), b_tint, a_tint]))


func cliff_color(corner: Vector2i) -> Color:
	var normal := corner_normals[corner_index(corner)].normalized()
	var moon := normal.dot(Vector2(-0.79, 0.31))
	return ROCK.lightened(0.17 + moon * 0.10 + coastline_wave(Vector2(corner)) * 0.24)


func corner_index(corner: Vector2i) -> int:
	return corner.y * (map.width + 1) + corner.x


func is_land(tile: Vector2i) -> bool:
	return map.in_bounds(tile) and map.land[map.index(tile)] != 0


static func coastline_wave(p: Vector2) -> float:
	return 0.16 * sin(p.x * 0.68 + p.y * 0.39) + 0.11 * sin(p.y * 1.41 - p.x * 0.79)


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
				Vector3.UP, GRASS, true)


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
