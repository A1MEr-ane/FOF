extends RefCounted

const Map := preload("../../siege_map.gd")
const MeshBatch := preload("geometry.gd")
const GROUND := preload("terrain.gdshader")
const SEA := preload("sea.gdshader")
const GRASS := [Color("#54704e"), Color("#687e4b"), Color("#435f53")]
const SAND := Color("#ad977a")
const WET_SAND := Color("#726775")
const ROAD := Color("#a79272")
const RUT := Color("#7e6c5d")
const ROCK := Color("#484559")
const ROAD_BIN := 4
const FOREST_DEPTH := 28.0
const FOREST_MARGIN := 96.0
const WALKABLE_EDGE_SHIFT := 0.29
const ROCK_EDGE_SHIFT := 0.48
const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
const FIELD_SCALE := 2
const FIELD_MARGIN := 4
const SHORE_REACH := 5.2
const COVE_STEPS := 16
const GALLERY_STEPS := 8
const PLATFORM_LIFT := 0.071
const DOCK_LIFT := 0.055

# The trail curves style the visual mesh and share no data with navigation.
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
class CliffEdge:
	var top_a: Vector3
	var top_b: Vector3
	var foot_a: Vector3
	var foot_b: Vector3
	var outward: Vector3
	var sea: bool

var cliffs: Array[CliffEdge] = []
var road_bins: Dictionary[Vector2i, Array] = {}
var detailed_tiles := PackedByteArray()
var ramp_bounds: Array[Rect2] = []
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
	detailed_tiles.resize(map.land.size())
	for trail: Array in TRAILS:
		paint_trail(float(trail[0]), trail[1])
	paint_trail(1.34, [[entry_x, -3.0], [entry_x, 4], [entry_x - 0.48, 9], [entry_x - 2.9, 13]])
	for ramp: Dictionary in map.ramps:
		var rect := MeshBatch.rect(ramp.rect)
		ramp_bounds.append(rect)
		var axis := int(ramp.axis == "z")
		var start := rect.get_center()
		var end := start
		start[axis] = rect.position[axis] + 0.32
		end[axis] = rect.end[axis] - 0.32
		stamp_road(start, end, minf(1.35, rect.size[1 - axis] * 0.5))


func install(parent: Node3D) -> void:
	var batch := MeshBatch.new()
	make_land(batch)
	finish_ramps(batch)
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
	# Fill the shore-distance data before shading the vertex colors of the sand.
	for z in map.depth:
		for x in map.width:
			var tile := Vector2i(x, z)
			var mask := edges[map.index(tile)]
			for side in 4:
				if mask & (1 << side):
					cliff_edge(batch, tile, side, corner_at(tile, side), corner_at(tile, (side + 1) % 4))
	for z in map.depth:
		for x in map.width:
			var tile := Vector2i(x, z)
			if is_land(tile):
				draw_top(batch, tile)
	var north := map.top_height
	batch.face([Vector3(-FOREST_MARGIN, north, -FOREST_DEPTH),
		Vector3(map.width + FOREST_MARGIN, north, -FOREST_DEPTH),
		Vector3(map.width, north, 0), Vector3(0, north, 0)], Vector3.UP, GRASS[2], true)
	draw_forest_trail(batch)


func corner_at(tile: Vector2i, side: int) -> Vector3:
	var corner: Vector2i = tile + CORNERS[side]
	return at_in_tile(tile, Vector2(corner) + corner_offsets[corner_index(corner)])


func draw_top(batch: MeshBatch, tile: Vector2i) -> void:
	var nw := corner_at(tile, 0)
	var ne := corner_at(tile, 1)
	var se := corner_at(tile, 2)
	var sw := corner_at(tile, 3)
	var is_ramp := map.ramp_ids[map.index(tile)] >= 0
	var base := map.levels[map.index(tile)] == 0
	if detailed_tiles[map.index(tile)] != 0:
		var points := PackedVector3Array()
		var pigments := PackedColorArray()
		for z in 5:
			for x in 5:
				var p := nw.lerp(ne, x * 0.25).lerp(sw.lerp(se, x * 0.25), z * 0.25)
				append_top_sample(points, pigments, p, base, is_ramp)
		for z in 4:
			for x in 4:
				var i := z * 5 + x
				if (x + z) % 2 == 0:
					top_tri(batch, points, pigments, i, i + 1, i + 6)
					top_tri(batch, points, pigments, i, i + 6, i + 5)
				else:
					top_tri(batch, points, pigments, i, i + 1, i + 5)
					top_tri(batch, points, pigments, i + 1, i + 6, i + 5)
		return
	var points := PackedVector3Array()
	var pigments := PackedColorArray()
	var outline := [nw, ne, se, sw]
	for side in 4:
		var neighbor: Vector2i = tile + SIDES[side]
		var steps := 4 if is_land(neighbor) and detailed_tiles[map.index(neighbor)] != 0 else 1
		for step in steps:
			var start: Vector3 = outline[side]
			append_top_sample(points, pigments, start.lerp(outline[(side + 1) % 4], float(step) / steps), base, is_ramp)
	if points.size() == 4:
		top_tri(batch, points, pigments, 0, 1, 2)
		top_tri(batch, points, pigments, 0, 2, 3)
	else:
		var count := points.size()
		append_top_sample(points, pigments, (nw + ne + se + sw) * 0.25, base, is_ramp)
		for side in count:
			top_tri(batch, points, pigments, count, side, (side + 1) % count)


func append_top_sample(points: PackedVector3Array, pigments: PackedColorArray, p: Vector3,
		beach: bool, is_ramp: bool) -> void:
	var at := Vector2(p.x, p.z)
	var road := road_profile(at)
	var swell := ground_relief(at)
	var tone := 0.5 + 0.5 * sin(at.x * 0.29 + sin(at.y * 0.36) * 1.68)
	var grass: Color = GRASS[0].lerp(GRASS[1] if tone > 0.52 else GRASS[2], absf(tone - 0.52) * 1.75)
	var pixel := field_pixel(at)
	var wet := float(field[(pixel.y * field_size.x + pixel.x) * 4 + 1]) / 255.0
	var paint := (WET_SAND.lerp(SAND, smoothstep(0.035, 0.57, wet)) if beach else grass)
	paint = paint.lerp(ROAD.lerp(RUT, road.y * 0.83), road.x)
	if courtyard.has_point(at):
		var hem := (at - courtyard.position).min(courtyard.end - at)
		var slab := smoothstep(0.0, 0.92, minf(hem.x, hem.y)) * (0.79 + 0.08 * sin(at.x * 0.94 + at.y * 1.15))
		paint = paint.lerp(Color("#77768a"), slab)
	# Ramps keep a shared, planar lip with their neighbouring land and stair treads.
	var relief_weight := 0.0 if is_ramp else ramp_clearance(at)
	p.y += relief_weight * (swell - road.x * 0.032)
	points.append(p)
	pigments.append(paint.lightened(swell * 1.25) if swell > 0.0 else paint.darkened(-swell * 1.65))


func ramp_clearance(at: Vector2) -> float:
	var weight := 1.0
	for rect in ramp_bounds:
		var outside := (rect.position - at).max(at - rect.end).max(Vector2.ZERO)
		weight = minf(weight, smoothstep(0.0, 0.58, maxf(outside.x, outside.y)))
	return weight


static func ground_relief(at: Vector2) -> float:
	return 0.015 * sin(at.x * 1.87 + at.y * 0.91) + 0.007 * sin(at.x * 0.71 - at.y * 2.12)


static func top_tri(batch: MeshBatch, p: PackedVector3Array, colors: PackedColorArray,
		a: int, b: int, c: int) -> void:
	batch.face([p[a], p[b], p[c]], Vector3.UP, Color.WHITE, true, true,
		PackedColorArray([colors[a], colors[b], colors[c]]))


func draw_forest_trail(batch: MeshBatch) -> void:
	for i in int(FOREST_DEPTH * 2.0):
		var z := -i * 0.5
		var a := entry_x + 1.34 * sin(maxf(0.0, -z - 2.7) * 0.072)
		var b := entry_x + 1.34 * sin(maxf(0.0, -z - 2.2) * 0.072)
		var p := Vector3(a, map.top_height + 0.019, z)
		var q := Vector3(b, map.top_height + 0.02, z - 0.5)
		var width := 1.25 + 0.09 * sin(z * 2.0)
		batch.face([p - Vector3.RIGHT * width, p + Vector3.RIGHT * width,
			q + Vector3.RIGHT * width, q - Vector3.RIGHT * width], Vector3.UP, ROAD, true)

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


func cliff_edge(batch: MeshBatch, tile: Vector2i, side: int, a: Vector3, b: Vector3) -> void:
	var direction: Vector2i = SIDES[side]
	var neighbor := tile + direction
	var edge := CliffEdge.new()
	edge.sea = not is_land(neighbor)
	edge.top_a = a
	edge.top_b = b
	edge.foot_a = a
	edge.foot_b = b
	edge.foot_a.y = map.water_height - 0.23 if edge.sea else minf(a.y, map.height_in_tile(neighbor, a))
	edge.foot_b.y = map.water_height - 0.23 if edge.sea else minf(b.y, map.height_in_tile(neighbor, b))
	edge.outward = Vector3(direction.x, 0, direction.y)
	var drop := maxf(a.y - edge.foot_a.y, b.y - edge.foot_b.y)
	if drop < 0.014:
		return
	if edge.sea:
		stamp_shore(Vector2(a.x, a.z), Vector2(b.x, b.z))
	if drop > 0.64 or edge.sea:
		cliffs.append(edge)
	if drop <= 0.64:
		batch.face([edge.foot_a, edge.foot_b, b + Vector3.UP * 0.024, a + Vector3.UP * 0.024],
			edge.outward, WET_SAND)
		return
	# Adjacent faces reuse the same corner breaks below the turf.
	var corner_a: Vector2i = tile + CORNERS[side]
	var corner_b: Vector2i = tile + CORNERS[(side + 1) % 4]
	var shoulder_a := cliff_break(edge.foot_a, a, corner_a, 0.68, 0.11)
	var shoulder_b := cliff_break(edge.foot_b, b, corner_b, 0.68, 0.11)
	var rim_a := cliff_break(edge.foot_a, a, corner_a, 0.93, 0.045)
	var rim_b := cliff_break(edge.foot_b, b, corner_b, 0.93, 0.045)
	var pigment := ROCK.lerp(Color("#666780"), 0.15 + coastline_wave(Vector2(tile)))
	batch.face([edge.foot_a, edge.foot_b, shoulder_b, shoulder_a], edge.outward, pigment.darkened(0.11))
	batch.face([shoulder_a, shoulder_b, rim_b, rim_a], edge.outward, pigment)
	batch.face([rim_a, rim_b, b + Vector3.UP * 0.024, a + Vector3.UP * 0.024],
		edge.outward, pigment.lerp(GRASS[2], 0.59))


func cliff_break(footing: Vector3, top: Vector3, corner: Vector2i, level: float, push: float) -> Vector3:
	var waviness := coastline_wave(Vector2(corner))
	var normal := corner_normals[corner_index(corner)].normalized()
	var drop := top.y - footing.y
	var point := footing.lerp(top, level + waviness * 0.19)
	return point + Vector3(normal.x, 0, normal.y) * minf(1.0, drop) * (push + waviness * 0.26)

func corner_index(corner: Vector2i) -> int:
	return corner.y * (map.width + 1) + corner.x


func is_land(tile: Vector2i) -> bool:
	return map.in_bounds(tile) and map.land[map.index(tile)] != 0


static func coastline_wave(p: Vector2) -> float:
	return 0.16 * sin(p.x * 0.68 + p.y * 0.39) + 0.11 * sin(p.y * 1.41 - p.x * 0.79)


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
	var bounds := Rect2(a.min(b), (b - a).abs()).grow(radius + 0.72)
	var first := Vector2i((bounds.position / ROAD_BIN).floor())
	var last := Vector2i((bounds.end / ROAD_BIN).floor())
	var segment := [a, b, radius]
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			road_bins.get_or_add(Vector2i(x, z), []).append(segment)
	var min_tile := Vector2i(bounds.position.floor()).max(Vector2i.ZERO)
	var max_tile := Vector2i(bounds.end.floor()).min(Vector2i(map.width - 1, map.depth - 1))
	for z in range(min_tile.y, max_tile.y + 1):
		for x in range(min_tile.x, max_tile.x + 1):
			detailed_tiles[z * map.width + x] = 1


func road_profile(at: Vector2) -> Vector2:
	var key := Vector2i((at / ROAD_BIN).floor())
	var result := Vector2.ZERO
	var closest := INF
	for segment: Array in road_bins.get(key, []):
		var radius: float = segment[2]
		var d := at.distance_to(Geometry2D.get_closest_point_to_segment(at, segment[0], segment[1]))
		var cover := 1.0 - smoothstep(radius - 0.11, radius + 0.16, d)
		if cover <= 0.0 or cover < result.x or (cover == result.x and d / radius >= closest):
			continue
		closest = d / radius
		var rut := 1.0 - smoothstep(0.09, 0.24, absf(d - radius * 0.38))
		result = Vector2(cover, rut)
	return result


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
