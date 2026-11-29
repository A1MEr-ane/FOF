extends RefCounted

const Ground := preload("../terrain/ground.gd")
const Ink := preload("../style_frame/ink_mesh.gd")
const Land := preload("land.gd")
const Palette := preload("mesh_palette.gd")
const GroundShader := preload("full_ground.gdshader")
const WaterShader := preload("full_water.gdshader")

const FIELD_ORIGIN := Vector2(-4, -4)
const FIELD_SIZE := Vector2(64, 56)
const FIELD_PIXELS := Vector2i(384, 336)
const SHORE_REACH := 4.0
const SHADE := Color(0.49, 0.47, 0.83)
const MOON := Color(1.08, 1.06, 1.13)
const GRASS := Color("#496b61")
const PAVERS := Color("#9495a9")
const FIELD_CHANNELS := 4

var water_y: float
var ground_mesh: MeshInstance3D
var paving_mesh: MeshInstance3D
var water_mesh: MeshInstance3D
var water_material := ShaderMaterial.new()
var ground_material := ShaderMaterial.new()
var _ground := Palette.new()
var _paving := Palette.new()
var _outer: PackedVector2Array
var _lagoon: PackedVector2Array
var _waterlines: Array[PackedVector2Array] = []
var _base: float
var _pixels := PackedByteArray()


func _init(map: Dictionary) -> void:
	_base = float(map.base_height)
	water_y = float(map.water_height)
	_outer = Ground.ring(Ground.COAST)
	_lagoon = Ground.ring(Ground.LAGOON)
	# The west bank follows the flat land strip on the navigation map.
	for i in _lagoon.size():
		if _lagoon[i].x < 14.0 and _lagoon[i].y >= 29.0:
			_lagoon[i].x = 14.18
	_pixels.resize(FIELD_PIXELS.x * FIELD_PIXELS.y * FIELD_CHANNELS)
	for palette in [_ground, _paving]:
		palette.cool_shade = SHADE
		palette.moon_white = MOON


func height_at(_point: Vector2) -> float:
	return _base


func shadow(at: Vector3, radii: Vector2, strength: float) -> void:
	_stamp(Vector2(at.x, at.z), radii, strength, 0)


func lantern(at: Vector3, radii: Vector2, strength: float) -> void:
	_stamp(Vector2(at.x, at.z), radii, strength, 1)


func _stamp(center: Vector2, radii: Vector2, strength: float, channel: int) -> void:
	var ratio := Vector2(FIELD_PIXELS) / FIELD_SIZE
	var low := Vector2i(((center - radii - FIELD_ORIGIN) * ratio).floor()).max(Vector2i.ZERO)
	var high := Vector2i(((center + radii - FIELD_ORIGIN) * ratio).ceil()).min(FIELD_PIXELS)
	for z in range(low.y, high.y):
		for x in range(low.x, high.x):
			var p := FIELD_ORIGIN + (Vector2(x, z) + Vector2(0.5, 0.5)) / ratio
			var d := ((p - center) / radii).length_squared()
			var offset := (z * FIELD_PIXELS.x + x) * FIELD_CHANNELS + channel
			var value := roundi((1.0 - smoothstep(0.20, 1.0, d)) * strength * 255.0)
			_pixels[offset] = maxi(_pixels[offset], value)


func install(parent: Node3D, map: Dictionary) -> void:
	# Split through the lagoon so each cap polygon is simple and has no hole.
	for bounds: Rect2 in [Rect2(-90, -90, 109, 180), Rect2(19, -90, 71, 180)]:
		var half := PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
			bounds.end, Vector2(bounds.position.x, bounds.end.y)])
		for coast in Geometry2D.intersect_polygons(_outer, half):
			for cap in Geometry2D.clip_polygons(coast, _lagoon):
				_ground.top(cap, _base, GRASS)
	_shore_band(_outer, -1.0)
	_shore_band(_lagoon, 1.0)
	_pave(map)
	var field := _light_field()
	ground_material.shader = GroundShader
	ground_material.set_shader_parameter("paint_shore", true)
	water_material.shader = WaterShader
	water_material.set_shader_parameter("harbor", Vector2(map.port[0], map.port[1]) + Vector2(2.5, 0.5))
	var paving_material := ShaderMaterial.new()
	paving_material.shader = GroundShader
	for material in [ground_material, paving_material, water_material]:
		material.set_shader_parameter("field", field)
		material.set_shader_parameter("field_origin", FIELD_ORIGIN)
		material.set_shader_parameter("field_size", FIELD_SIZE)
	ground_mesh = Land.add_mesh(parent, "FlatIsland", _ground.surface(ground_material))
	paving_mesh = Land.add_mesh(parent, "CourtyardPaving", _paving.surface(paving_material))
	var sea := PlaneMesh.new()
	sea.size = Vector2(260, 260)
	sea.material = water_material
	water_mesh = Land.add_mesh(parent, "MoonlitSea", sea)
	water_mesh.position = Vector3(float(map.width) * 0.5, water_y, float(map.depth) * 0.5)


func _shore_band(edge: PackedVector2Array, direction: float) -> void:
	var toe := Ink.inset(edge, direction * 0.60)
	var waterline := PackedVector2Array()
	for i in edge.size():
		waterline.append(edge[i].lerp(toe[i], 0.93))
		var j := (i + 1) % edge.size()
		_ground.face([_at(edge[i]), _at(edge[j]), _at(toe[j], water_y - _base - 0.016),
			_at(toe[i], water_y - _base - 0.016)], Vector3.UP, GRASS, true)
	_waterlines.append(waterline)


func _light_field() -> ImageTexture:
	var distances := PackedFloat32Array()
	distances.resize(FIELD_PIXELS.x * FIELD_PIXELS.y)
	distances.fill(SHORE_REACH * SHORE_REACH)
	var ratio := Vector2(FIELD_PIXELS) / FIELD_SIZE
	var reach := Vector2.ONE * SHORE_REACH
	for line in _waterlines:
		for i in line.size():
			var a := line[i]
			var b := line[(i + 1) % line.size()]
			var low := Vector2i(((a.min(b) - reach - FIELD_ORIGIN) * ratio).floor()).max(Vector2i.ZERO)
			var high := Vector2i(((a.max(b) + reach - FIELD_ORIGIN) * ratio).ceil()).min(FIELD_PIXELS)
			for z in range(low.y, high.y):
				for x in range(low.x, high.x):
					var point := FIELD_ORIGIN + (Vector2(x, z) + Vector2(0.5, 0.5)) / ratio
					var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
					var i_pixel := z * FIELD_PIXELS.x + x
					distances[i_pixel] = minf(distances[i_pixel], point.distance_squared_to(closest))
	var grass := FastNoiseLite.new()
	grass.seed = 102
	grass.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grass.fractal_type = FastNoiseLite.FRACTAL_NONE
	grass.frequency = 0.085
	for z in FIELD_PIXELS.y:
		for x in FIELD_PIXELS.x:
			var i := z * FIELD_PIXELS.x + x
			var p := FIELD_ORIGIN + (Vector2(x, z) + Vector2(0.5, 0.5)) / ratio
			var on_land := Geometry2D.is_point_in_polygon(p, _waterlines[0]) and (
				not Geometry2D.is_point_in_polygon(p, _waterlines[1]))
			var magnitude := sqrt(distances[i]) / SHORE_REACH
			_pixels[i * FIELD_CHANNELS + 2] = roundi((0.5 - magnitude * 0.5 if on_land else 0.5 + magnitude * 0.5) * 255.0)
			_pixels[i * FIELD_CHANNELS + 3] = roundi(clampf(0.5 + grass.get_noise_2dv(p) * 0.5, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(
		FIELD_PIXELS.x, FIELD_PIXELS.y, false, Image.FORMAT_RGBA8, _pixels))


func _pave(map: Dictionary) -> void:
	var parade := Ground.ring([[26.2,18.6],[29.4,18.0],[34.0,18.3],[35.2,19.8],
		[34.7,22.5],[31.9,23.1],[27.4,22.8],[25.9,21.3]])
	_paving.top(parade, _base + 0.027, Color("#777f99"))
	_slabs(parade, Vector2(1.06, 0.72), 0.045, PAVERS)
	_plaza_inlay(parade)

	var court := Rect2(map.keep_courtyard[0], map.keep_courtyard[1],
		map.keep_courtyard[2], map.keep_courtyard[3]).grow(-0.32)
	var keep := PackedVector2Array([court.position + Vector2(0.44, 0), Vector2(court.end.x - 0.48, court.position.y),
		Vector2(court.end.x, court.position.y + 0.74), court.end - Vector2(0, 0.88),
		court.end - Vector2(0.62, 0), Vector2(court.position.x + 0.63, court.end.y),
		Vector2(court.position.x, court.end.y - 0.75), court.position + Vector2(0, 0.61)])
	_paving.top(keep, _base + 0.031, Color("#7683a4"))
	_slabs(keep, Vector2(0.94, 0.75), 0.051, Color("#9ba0b8"))

	var center := Vector2(map.gate_rect[0] + map.gate_rect[2] * 0.5, map.gate_rect[1] + 0.5)
	for side: float in [-1.0, 1.0]:
		var apron := PackedVector2Array([Vector2(-1.91, 0.24), Vector2(2.04, 0.24), Vector2(2.17, 1.05),
			Vector2(1.38, 1.56), Vector2(-1.47, 1.50), Vector2(-2.09, 1.07)])
		for i in apron.size():
			apron[i] = center + apron[i] * Vector2(1, side)
		_paving.top(apron, _base + 0.022, Color("#788198"))
		_slabs(apron, Vector2(0.58, 0.53), 0.038, PAVERS)


func _plaza_inlay(plaza: PackedVector2Array) -> void:
	var center := Vector2.ZERO
	for corner in plaza:
		center += corner
	center /= plaza.size()
	var rim := PackedVector2Array()
	for i in 8:
		rim.append(center + Vector2.from_angle(i * TAU / 8.0 + PI / 8.0) * 1.26)
	_paving.top(rim, _base + 0.087, Color("#a79a95"))
	for i in 8:
		rim[i] = center + (rim[i] - center) * 0.86
	_paving.top(rim, _base + 0.092, Color("#686c91"))
	for i in 4:
		var reach := Vector2.from_angle(i * TAU / 4.0)
		var tip := center + reach * (0.92 if i % 2 == 0 else 0.73)
		var edge := reach.orthogonal() * 0.18
		_paving.face([_at(tip, 0.097), _at(center - edge, 0.097),
			_at(center + edge, 0.097)], Vector3.UP, Color("#d1bc9b"), true)


func _slabs(rim: PackedVector2Array, stride: Vector2, height: float, base_color: Color) -> void:
	var bounds := Rect2(rim[0], Vector2.ZERO)
	for corner in rim:
		bounds = bounds.expand(corner)
	for row in ceili(bounds.size.y / stride.y):
		for column in ceili(bounds.size.x / stride.x):
			var center := bounds.position + Vector2(column + 0.5 * (row % 2), row) * stride
			var half := stride * 0.46
			var inside := true
			for sign_corner: Vector2 in [Vector2.ONE, -Vector2.ONE, Vector2(1,-1), Vector2(-1,1)]:
				inside = inside and Geometry2D.is_point_in_polygon(center + half * sign_corner, rim)
			if inside:
				var color := base_color.lerp(base_color.lightened(0.15), 0.5 + 0.5 * sin(row * 78.3 + column * 36.7))
				_paving.bevel(_at(center, height - 0.015), Vector3(half.x * 2, 0.036, half.y * 2), color, 0.012)


func _at(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, _base + lift, p.y)
