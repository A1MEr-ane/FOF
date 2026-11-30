extends RefCounted

const Ground := preload("../terrain/ground.gd")
const Ink := preload("../style_frame/ink_mesh.gd")
const Land := preload("land.gd")
const Palette := preload("mesh_palette.gd")
const GroundShader := preload("full_ground.gdshader")
const WaterShader := preload("full_water.gdshader")

const SHORE_REACH := 4.0
const SHADE := Color(0.51, 0.50, 0.80)
const MOON := Color(1.10, 1.10, 1.18)
const GRASS := Color("#507779")
const PAVERS := Color("#969ab3")

# The south coast wraps around the peninsula beyond the grid and returns into the east harbor.
const COAST := [
	[-145, 43.7], [-22, 43.7], [-11, 44.05], [-4, 43.81], [3.96, 44.0],
	[4.0, 45.94], [8, 46.09], [13, 45.94], [17.5, 45.88], [22.5, 46.11],
	[28.0, 46.07], [32.5, 45.88], [38, 46.1], [44.6, 45.95], [51.88, 45.99],
	[52.0, 44.0], [55, 43.91], [60, 43.5], [64.5, 41.3], [67, 38.5],
	[68.5, 34.8], [67.8, 31], [65, 28.3], [60, 25.9], [56, 25.05], [49, 25],
	[49, 24], [46, 24], [46, 23], [44, 23], [43.9, 20.8], [44.08, 18.55], [44, 17],
	[46, 17], [46, 16], [49, 16], [49, 15], [56, 15], [60, 14.7], [66, 14.9],
	[75, 14.55], [87, 15.15], [105, 15.28], [165, 14.7],
]

var water_y: float
var ground_mesh: MeshInstance3D
var paving_mesh: MeshInstance3D
var water_mesh: MeshInstance3D
var water_material := ShaderMaterial.new()
var ground_material := ShaderMaterial.new()
var _ground := Palette.new()
var _paving := Palette.new()
var _coast := PackedVector2Array()
var _cap: PackedVector2Array
var _wet_cap: PackedVector2Array
var _base: float
var _field_origin := Vector2(-14, -12)
var _field_size := Vector2(92, 74)
var _field_pixels := Vector2i(460, 370)
var _cliffs: Array[Rect2] = []
var _cliff_height: float
var _bridge := Rect2()
var _pixels := PackedByteArray()
var _wear := PackedByteArray()
var _paving_at: Dictionary[Vector2i, Array] = {}


func _init(map: Dictionary) -> void:
	_base = float(map.base_height)
	water_y = float(map.water_height)
	var outline := Ground.ring(map.get("coastline", COAST))
	if map.has("coastline"):
		_field_origin = Vector2(-27, -27)
		_field_size = Vector2(map.width, map.depth) + Vector2(65, 54)
		_field_pixels = Vector2i(_field_size * 4.0)
		var bridge: Array = map.bridge_rect
		_bridge = Rect2(bridge[0], bridge[1], bridge[2], bridge[3])
		_cliff_height = float(map.cliff_height)
		for entry: Array in map.cliff_rects:
			var rect := Rect2(entry[0], entry[1], entry[2], entry[3])
			if rect.position.x == 0:
				rect.size.x = rect.end.x - outline[0].x
				rect.position.x = outline[0].x
			elif rect.end.x == float(map.width):
				rect.end.x = outline[-1].x
			if rect.position.y == 0:
				rect.position.y = -145.0
				rect.end.y = entry[1] + entry[3]
			_cliffs.append(rect)
	_coast.append(outline[0])
	for i in range(1, outline.size() - 1):
		var point := outline[i]
		var previous := point.move_toward(outline[i - 1], minf(0.50, point.distance_to(outline[i - 1]) * 0.29))
		var next := point.move_toward(outline[i + 1], minf(0.50, point.distance_to(outline[i + 1]) * 0.29))
		_coast.append(previous)
		_coast.append(previous.lerp(point, 0.66).lerp(point.lerp(next, 0.66), 0.5))
		_coast.append(next)
	_coast.append(outline[-1])
	_cap = _coast.duplicate()
	var northern_edge := -192.0 if map.has("coastline") else -145.0
	_cap.append(Vector2(outline[-1].x, northern_edge))
	_cap.append(Vector2(outline[0].x, northern_edge))
	var toe := Ink.inset(_cap, -0.35)
	_wet_cap = _cap.duplicate()
	for i in range(1, _coast.size() - 1):
		_wet_cap[i] = _cap[i].lerp(toe[i], 0.82)
	_pixels.resize(_field_pixels.x * _field_pixels.y * 4)
	_wear.resize(_field_pixels.x * _field_pixels.y)
	for palette in [_ground, _paving]:
		palette.cool_shade = SHADE
		palette.moon_white = MOON


func height_at(point: Vector2) -> float:
	return _cliff_height if _cliffs.any(func(rect): return rect.has_point(point)) else _base


func paving_lift(point: Vector2) -> float:
	var tile := Vector2i(point.floor())
	if not _paving_at.has(tile):
		return 0.0
	for slab: Array in _paving_at[tile]:
		if Geometry2D.is_point_in_polygon(point, slab[0]):
			return slab[1]
	return 0.0


func is_dry(point: Vector2) -> bool:
	return _bridge.has_point(point) or _inside_scanline(point.x, _scanline(_cap, point.y))


func _scanline(rim: PackedVector2Array, z: float) -> PackedFloat32Array:
	var edges := PackedFloat32Array()
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		if (a.y > z) != (b.y > z):
			edges.append(lerpf(a.x, b.x, (z - a.y) / (b.y - a.y)))
	edges.sort()
	return edges


func _inside_scanline(x: float, edges: PackedFloat32Array) -> bool:
	for i in range(0, edges.size(), 2):
		if x >= edges[i] and x <= edges[i + 1]:
			return true
	return false


func coastline() -> PackedVector2Array:
	return _coast


func shadow(at: Vector3, radii: Vector2, strength: float) -> void:
	_stamp(Vector2(at.x, at.z), radii, strength, 0)


func lantern(at: Vector3, radii: Vector2, strength: float) -> void:
	_stamp(Vector2(at.x, at.z), radii, strength, 1)


func wear(at: Vector2, radii: Vector2, strength: float) -> void:
	_stamp(at, radii, strength, -1)


func _stamp(center: Vector2, radii: Vector2, strength: float, channel: int) -> void:
	var ratio := Vector2(_field_pixels) / _field_size
	var low := Vector2i(((center - radii - _field_origin) * ratio).floor()).max(Vector2i.ZERO)
	var high := Vector2i(((center + radii - _field_origin) * ratio).ceil()).min(_field_pixels)
	for z in range(low.y, high.y):
		for x in range(low.x, high.x):
			var p := _field_origin + (Vector2(x, z) + Vector2(0.5, 0.5)) / ratio
			var d := ((p - center) / radii).length_squared()
			var index := z * _field_pixels.x + x
			var value := roundi((1.0 - smoothstep(0.18, 1.0, d)) * strength * 255.0)
			if channel < 0:
				_wear[index] = maxi(_wear[index], value)
			else:
				var offset := index * 4 + channel
				_pixels[offset] = maxi(_pixels[offset], value)


func install(parent: Node3D, map: Dictionary) -> void:
	_ground.top(_cap, _base, GRASS)
	_shore_band()
	for cliff in _cliffs:
		_draw_cliff(cliff)
	_pave(map)
	var field := _light_field()
	ground_material.shader = GroundShader
	ground_material.set_shader_parameter("paint_shore", true)
	ground_material.set_shader_parameter("wear_field", ImageTexture.create_from_image(
		Image.create_from_data(_field_pixels.x, _field_pixels.y, false, Image.FORMAT_R8, _wear)))
	water_material.shader = WaterShader
	var paving_material := ShaderMaterial.new()
	paving_material.shader = GroundShader
	for material in [ground_material, paving_material, water_material]:
		material.set_shader_parameter("field", field)
		material.set_shader_parameter("field_origin", _field_origin)
		material.set_shader_parameter("field_size", _field_size)
	for material in [ground_material, paving_material]:
		material.set_shader_parameter("grid_size", Vector2(map.width, map.depth))
		if map.has("plaza_rect"):
			material.set_shader_parameter("town_center", _rect_center(map.plaza_rect))
			material.set_shader_parameter("landing_center", _rect_center(map.approach_rect) + Vector2(0, 7))
	if map.has("dock_rect"):
		ground_material.set_shader_parameter("beach_start", float(map.depth) - 12.0)
		water_material.set_shader_parameter("harbor_center", _rect_center(map.dock_rect) + Vector2(12, 0))
		water_material.set_shader_parameter("reflection_origin", Vector2(map.width - 8.0, 34.0))
	ground_mesh = Land.add_mesh(parent, "Mainland", _ground.surface(ground_material))
	paving_mesh = Land.add_mesh(parent, "CourtyardPaving", _paving.surface(paving_material))
	var sea := PlaneMesh.new()
	sea.size = Vector2(360, 360)
	sea.material = water_material
	water_mesh = Land.add_mesh(parent, "MoonlitSea", sea)
	water_mesh.position = Vector3(float(map.width) * 0.5, water_y, float(map.depth) * 0.5)


func _draw_cliff(rect: Rect2) -> void:
	var rim := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y)])
	for x in range(floori(rect.end.x), ceili(rect.position.x), -3):
		rim.append(Vector2(x, rect.end.y - absf(sin(x * 1.13)) * 0.38))
	rim.append(Vector2(rect.position.x, rect.end.y))
	_ground.top(rim, _cliff_height, Color("#456462"))
	for i in range(1, rim.size()):
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var normal := Vector3(a.y - b.y, 0, b.x - a.x)
		_ground.face([Vector3(a.x, _base, a.y), Vector3(b.x, _base, b.y),
			Vector3(b.x, _cliff_height, b.y), Vector3(a.x, _cliff_height, a.y)],
			-normal, Color("#686984").lightened(0.06 * sin(i * 2.19)))


func _rect_center(rect: Array) -> Vector2:
	return Vector2(rect[0] + rect[2] * 0.5, rect[1] + rect[3] * 0.5)


func _shore_band() -> void:
	var shoulder := Ink.inset(_cap, -0.17)
	var toe := Ink.inset(_cap, -0.35)
	for i in range(_coast.size() - 1):
		var j := i + 1
		_ground.face([_at(_cap[i]), _at(_cap[j]), _at(shoulder[j], -0.046),
			_at(shoulder[i], -0.046)], Vector3.UP, Color("#807a72"), true)
		_ground.face([_at(shoulder[i], -0.046), _at(shoulder[j], -0.046),
			_at(toe[j], water_y - _base - 0.037), _at(toe[i], water_y - _base - 0.037)],
			Vector3.UP, Color("#656477"), true)


func _light_field() -> ImageTexture:
	var distances := PackedFloat32Array()
	distances.resize(_field_pixels.x * _field_pixels.y)
	distances.fill(SHORE_REACH * SHORE_REACH)
	var ratio := Vector2(_field_pixels) / _field_size
	var reach := Vector2.ONE * SHORE_REACH
	for i in range(_coast.size() - 1):
		var a := _wet_cap[i]
		var b := _wet_cap[i + 1]
		var low := Vector2i(((a.min(b) - reach - _field_origin) * ratio).floor()).max(Vector2i.ZERO)
		var high := Vector2i(((a.max(b) + reach - _field_origin) * ratio).ceil()).min(_field_pixels)
		for z in range(low.y, high.y):
			for x in range(low.x, high.x):
				var point := _field_origin + (Vector2(x, z) + Vector2(0.5, 0.5)) / ratio
				var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
				var index := z * _field_pixels.x + x
				distances[index] = minf(distances[index], point.distance_squared_to(closest))
	var grass := FastNoiseLite.new()
	grass.seed = 111
	grass.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grass.fractal_type = FastNoiseLite.FRACTAL_NONE
	grass.frequency = 0.235
	var detail := FastNoiseLite.new()
	detail.seed = 117
	detail.fractal_type = FastNoiseLite.FRACTAL_NONE
	detail.frequency = 0.84
	for z in _field_pixels.y:
		var world_z := _field_origin.y + (z + 0.5) / ratio.y
		var shore_edges := _scanline(_wet_cap, world_z)
		for x in _field_pixels.x:
			var i := z * _field_pixels.x + x
			var p := Vector2(_field_origin.x + (x + 0.5) / ratio.x, world_z)
			var on_land := _inside_scanline(p.x, shore_edges)
			var magnitude := sqrt(distances[i]) / SHORE_REACH
			_pixels[i * 4 + 2] = roundi((0.5 - magnitude * 0.5 if on_land else 0.5 + magnitude * 0.5) * 255.0)
			var edge := detail.get_noise_2dv(p)
			var warp := Vector2(edge, detail.get_noise_2dv(p + Vector2(13.2, 7.1))) * 0.71
			var tint := grass.get_noise_2dv(p + warp) * 0.92 + edge * 0.105
			_pixels[i * 4 + 3] = roundi(clampf(0.5 + tint * 0.53, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(
		_field_pixels.x, _field_pixels.y, false, Image.FORMAT_RGBA8, _pixels))


func _pave(map: Dictionary) -> void:
	var plaza := Ground.ring([[26.2,18.65],[28.9,18.28],[33.8,18.42],[35.1,19.48],
		[34.78,21.34],[34.98,22.31],[32.8,23.16],[30.5,22.89],[27.31,22.95],[25.9,21.4]])
	if map.has("plaza_rect"):
		var r: Array = map.plaza_rect
		var rect := Rect2(r[0], r[1], r[2], r[3]).grow(-0.18)
		plaza = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])
	var court := Rect2(map.keep_courtyard[0], map.keep_courtyard[1],
		map.keep_courtyard[2], map.keep_courtyard[3]).grow(-0.23)
	var keep := PackedVector2Array([court.position + Vector2(0.44, 0), Vector2(court.end.x - 0.48, court.position.y),
		Vector2(court.end.x, court.position.y + 0.74), court.end - Vector2(0, 0.88),
		court.end - Vector2(0.62, 0), Vector2(court.position.x + 0.63, court.end.y),
		Vector2(court.position.x, court.end.y - 0.75), court.position + Vector2(0, 0.61)])
	_slabs(plaza, Vector2(0.94, 0.70), PAVERS, 111)
	_slabs(keep, Vector2(0.88, 0.72), Color("#a5aac2"), 112)


func _slabs(rim: PackedVector2Array, stride: Vector2, base_color: Color, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var bounds := Rect2(rim[0], Vector2.ZERO)
	for corner in rim:
		bounds = bounds.expand(corner)
	wear(bounds.get_center(), bounds.size * 0.66, 0.64)
	var z := bounds.position.y + 0.04
	var row := 0
	while z < bounds.end.y:
		var depth := stride.y * rng.randf_range(0.81, 1.13)
		var x := bounds.position.x - stride.x * (0.51 if row % 2 else 0.04)
		while x < bounds.end.x:
			var width := stride.x * rng.randf_range(0.71, 1.31)
			var shape := PackedVector2Array([
				Vector2(x + 0.022, z + 0.019), Vector2(x + width - 0.022, z + 0.019),
				Vector2(x + width - 0.022, z + depth - 0.021), Vector2(x + 0.022, z + depth - 0.021),
			])
			var wear_roll := rng.randf()
			if wear_roll > 0.045:
				for clipped: PackedVector2Array in Geometry2D.intersect_polygons(shape, rim):
					if Geometry2D.triangulate_polygon(clipped).is_empty():
						continue
					var color := base_color.lerp(Color("#c1b9b4"), rng.randf_range(0.0, 0.53))
					var height := rng.randf_range(0.043, 0.075)
					var center := Vector2.ZERO
					for point in clipped:
						center += point
					center /= clipped.size()
					var stone := PackedVector2Array()
					for i in clipped.size():
						var bevel := 0.23 if wear_roll < 0.19 and i == 0 else 0.058
						stone.append(clipped[i].lerp(center, bevel))
					if Geometry2D.triangulate_polygon(stone).is_empty():
						continue
					_paving.top(stone, _base + height, color)
					var slab_bounds := Rect2(clipped[0], Vector2.ZERO)
					for point in clipped:
						slab_bounds = slab_bounds.expand(point)
					for tile_z in range(floori(slab_bounds.position.y), ceili(slab_bounds.end.y)):
						for tile_x in range(floori(slab_bounds.position.x), ceili(slab_bounds.end.x)):
							var slabs: Array = _paving_at.get_or_add(Vector2i(tile_x, tile_z), [])
							slabs.append([clipped, height])
					for i in clipped.size():
						var j := (i + 1) % clipped.size()
						_paving.face([_at(clipped[i], 0.014), _at(clipped[j], 0.014),
							_at(stone[j], height), _at(stone[i], height)], Vector3.UP, color.darkened(0.18), true)
			x += width
		z += depth
		row += 1


func _at(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, _base + lift, p.y)
