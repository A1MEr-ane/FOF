extends RefCounted

const Palette := preload("mesh_palette.gd")
const GroundShader := preload("moonlit_ground.gdshader")
const WaterShader := preload("still_water.gdshader")
const STEP := 3.06
const WATER_HEIGHT := -0.30
const FIELD_ORIGIN := Vector2(-24.0, -20.0)
const FIELD_SIZE := Vector2(48.0, 40.0)
const FIELD_PIXELS := Vector2i(288, 240)

const COAST := [
	Vector2(-18.1, -4.2), Vector2(-17.0, -8.7), Vector2(-13.7, -12.5),
	Vector2(-8.0, -13.6), Vector2(-2.3, -12.9), Vector2(4.4, -14.2),
	Vector2(12.1, -13.7), Vector2(17.0, -10.2), Vector2(18.3, -5.1),
	Vector2(18.1, -0.4), Vector2(16.2, 3.0), Vector2(15.7, 6.6),
	Vector2(12.8, 10.4), Vector2(8.1, 12.1), Vector2(3.4, 11.8),
	Vector2(-1.7, 13.1), Vector2(-6.7, 12.0), Vector2(-9.4, 10.0),
	Vector2(-13.7, 9.5), Vector2(-17.4, 6.1), Vector2(-18.6, 2.2),
]
const TERRACE := [
	Vector2(-15.1, -5.9), Vector2(-13.0, -10.0), Vector2(-8.7, -11.7),
	Vector2(-3.0, -11.1), Vector2(3.8, -12.2), Vector2(11.7, -12.0),
	Vector2(15.2, -9.5), Vector2(15.9, -5.4), Vector2(15.7, -2.5),
	Vector2(14.4, 0.5), Vector2(14.0, 3.6), Vector2(10.5, 4.3),
	Vector2(6.5, 3.55), Vector2(3.2, 5.3), Vector2(-0.05, 5.2),
	Vector2(-0.8, 4.2), Vector2(-6.0, 4.2), Vector2(-7.25, 5.15),
	Vector2(-10.9, 4.85), Vector2(-13.8, 2.9), Vector2(-15.3, -1.2),
]
const RIDGE := [
	Vector2(1.8, -8.0), Vector2(3.3, -10.2), Vector2(5.9, -11.35),
	Vector2(9.5, -11.5), Vector2(12.7, -10.4), Vector2(14.5, -8.6),
	Vector2(14.9, -6.1), Vector2(13.8, -4.6), Vector2(10.2, -4.6),
	Vector2(8.5, -3.35), Vector2(6.3, -3.55), Vector2(4.1, -3.8),
	Vector2(2.45, -5.1),
]
const MAIN_CREST := 15
const SIDE_CREST := 7
const MAIN_FOOT := [Vector2(-0.05, 9.75), Vector2(-6.75, 9.75)]
const SIDE_FOOT := [Vector2(13.6, 1.65), Vector2(9.46, 1.65)]
const GRASS := Color("#458e6c")
const HIGH_GRASS := Color("#50946b")
const BEACH := Color("#b6a18a")
const ROAD := Color("#a27357")
const ROCKS := [
	Color("#525e7c"), Color("#68728c"), Color("#7c798b"),
	Color("#656b85"), Color("#828994"), Color("#6b6984"),
]

var ground := Palette.new()
var water_material := ShaderMaterial.new()
var ground_material := ShaderMaterial.new()
var _shore: PackedVector2Array
var _terrace: PackedVector2Array
var _ridge: PackedVector2Array
var _main: PackedVector2Array
var _side: PackedVector2Array
var _shade := PackedFloat32Array()
var _warm := PackedFloat32Array()


func _init() -> void:
	# Trim the major corners once; the ramp mouths remain exact shared edges.
	_shore = _chamfer(COAST, 0.59)
	_terrace = _chamfer(TERRACE, 0.40, MAIN_CREST)
	_ridge = _chamfer(RIDGE, 0.43, SIDE_CREST)
	_main = PackedVector2Array([TERRACE[MAIN_CREST], TERRACE[MAIN_CREST + 1], MAIN_FOOT[1], MAIN_FOOT[0]])
	_side = PackedVector2Array([RIDGE[SIDE_CREST], RIDGE[SIDE_CREST + 1], SIDE_FOOT[1], SIDE_FOOT[0]])
	_shade.resize(FIELD_PIXELS.x * FIELD_PIXELS.y)
	_warm.resize(_shade.size())


func build_geometry() -> void:
	var dry := _inset(_shore, 0.68)
	var sand := _inset(_shore, 0.21)
	var wet := _inset(_shore, -0.46)
	_band(wet, -0.65, _shore, WATER_HEIGHT, Color("#6d8b8c"))
	_band(_shore, WATER_HEIGHT, sand, -0.12, Color("#9c9e90"))
	_band(sand, -0.12, dry, 0.0, Color("#b09d86"))
	ground.top(dry, 0.0, BEACH)
	_meadow_patch([Vector2(-17.5, -4.1), Vector2(-16.7, -8.45), Vector2(-13.3, -12.0),
		Vector2(-10.2, -12.3), Vector2(-11.7, -4.2), Vector2(-13.1, 2.0), Vector2(-16.1, 3.55),
		Vector2(-17.45, 2.0)], Color("#649a77"), 0.0)
	_meadow_patch([Vector2(8.9, 3.0), Vector2(14.75, 2.55), Vector2(14.8, 6.13),
		Vector2(12.55, 9.45), Vector2(9.4, 10.14), Vector2(6.95, 8.7),
		Vector2(7.15, 7.2), Vector2(4.65, 6.15)], Color("#609473"), 0.0)

	_plateau(_terrace, 0.0, GRASS, _terrace.find(TERRACE[MAIN_CREST]))
	_plateau(_ridge, STEP, HIGH_GRASS, _ridge.find(RIDGE[SIDE_CREST]))
	_ramp(_main, 0.0, GRASS)
	_ramp(_side, STEP, HIGH_GRASS)
	_meadow_patch([Vector2(-14.35, -4.4), Vector2(-12.2, -6.1), Vector2(-7.1, -6.7),
		Vector2(-6.2, -5.0), Vector2(-8.3, -3.45), Vector2(-8.35, -0.7),
		Vector2(-11.1, 0.65), Vector2(-13.6, 0.55)], Color("#43836a"), STEP)
	_meadow_patch([Vector2(0.45, 2.68), Vector2(3.2, 3.95), Vector2(5.95, 2.65),
		Vector2(7.7, 1.1), Vector2(7.35, -1.0), Vector2(4.4, -0.72), Vector2(1.25, 0.32)],
		Color("#579e72"), STEP)
	_meadow_patch([Vector2(2.9, -7.8), Vector2(4.2, -9.55), Vector2(6.27, -10.46),
		Vector2(9.2, -10.14), Vector2(9.8, -7.5), Vector2(8.1, -4.8), Vector2(6.0, -4.4),
		Vector2(4.35, -4.95)], Color("#4b906d"), STEP * 2.0)

	# Roads and landings share exact cross-sections at the slope endpoints.
	_road(Vector2(-12.0, 7.96), Vector2(-12.4, 9.53), [
		[Vector2(-9.73, 8.05), Vector2(-10.02, 10.07)],
		[Vector2(-7.73, 8.40), Vector2(-8.55, 10.64)],
		[Vector2(-6.50, 8.90), Vector2(-6.78, 11.13)],
		[Vector2(-5.58, 9.36), Vector2(-3.77, 11.19)],
		[_main[2].lerp(_main[3], 0.186567164), _main[2].lerp(_main[3], 0.813432836)],
	], 0.0)
	_road(_main[1].lerp(_main[0], 0.18), _main[1].lerp(_main[0], 0.82), [
		[Vector2(-5.35, 2.0), Vector2(-1.44, 2.0)],
		[Vector2(-5.32, -1.0), Vector2(-1.24, -1.1)],
		[Vector2(-5.90, -3.9), Vector2(-0.90, -3.75)],
		[Vector2(-5.15, -6.2), Vector2(-1.03, -6.5)],
		[Vector2(-5.03, -7.8), Vector2(-1.76, -8.24)],
		[Vector2(-4.12, -8.6), Vector2(-2.88, -8.79)],
	], STEP)
	_road(Vector2(-0.90, -3.75), Vector2(-1.24, -1.1), [
		[Vector2(1.8, -3.82), Vector2(1.60, -1.63)], [Vector2(4.35, -3.08), Vector2(3.94, -1.04)],
		[Vector2(6.30, -1.46), Vector2(5.35, 0.22)], [Vector2(7.91, -0.48), Vector2(6.98, 1.65)],
		[Vector2(9.17, 0.0), Vector2(8.90, 2.05)],
		[_side[2].lerp(_side[3], 0.18), _side[2].lerp(_side[3], 0.82)],
	], STEP)
	_road(_side[1].lerp(_side[0], 0.18), _side[1].lerp(_side[0], 0.82), [
		[Vector2(10.24, -6.10), Vector2(12.63, -6.63)],
		[Vector2(9.60, -6.72), Vector2(11.20, -7.87)],
		[Vector2(8.49, -7.15), Vector2(8.68, -8.77)],
	], STEP * 2.0)


func height_at(point: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(point, _side):
		return STEP * (1.0 + clampf(inverse_lerp(SIDE_FOOT[0].y, RIDGE[SIDE_CREST].y, point.y), 0.0, 1.0))
	if Geometry2D.is_point_in_polygon(point, _ridge):
		return STEP * 2.0
	if Geometry2D.is_point_in_polygon(point, _main):
		return STEP * clampf(inverse_lerp(MAIN_FOOT[0].y, TERRACE[MAIN_CREST].y, point.y), 0.0, 1.0)
	return STEP if Geometry2D.is_point_in_polygon(point, _terrace) else 0.0


func _inset(outline: PackedVector2Array, distance: float, opening := -1) -> PackedVector2Array:
	var result := PackedVector2Array()
	for index in outline.size():
		var here := outline[index]
		if opening >= 0 and index in [opening, opening + 1]:
			result.append(here)
			continue
		var before := (here - outline[(index - 1 + outline.size()) % outline.size()]).normalized()
		var after := (outline[(index + 1) % outline.size()] - here).normalized()
		var inside := (before + after).orthogonal().normalized() * -1.0
		var miter := maxf(0.52, inside.dot(-after.orthogonal()))
		result.append(here + inside * distance / miter)
	return result


func _chamfer(outline: Array, amount: float, opening := -2) -> PackedVector2Array:
	var result := PackedVector2Array()
	for index in outline.size():
		var here: Vector2 = outline[index]
		if index in [opening, opening + 1]:
			result.append(here)
			continue
		var before: Vector2 = outline[(index - 1 + outline.size()) % outline.size()]
		var after: Vector2 = outline[(index + 1) % outline.size()]
		result.append(here.move_toward(before, minf(amount, here.distance_to(before) * 0.28)))
		result.append(here.move_toward(after, minf(amount, here.distance_to(after) * 0.28)))
	return result


func _band(lower: PackedVector2Array, bottom: float, upper: PackedVector2Array, top: float,
		color: Color) -> void:
	for index in lower.size():
		var next := (index + 1) % lower.size()
		var edge := lower[next] - lower[index]
		ground.face([_at(lower[index], bottom), _at(lower[next], bottom),
			_at(upper[next], top), _at(upper[index], top)], Vector3(edge.y, 0, -edge.x),
			color.lerp(BEACH, 0.042 * (index % 4)), true)


func _plateau(outline: PackedVector2Array, bottom: float, grass: Color, opening: int) -> void:
	var height := bottom + STEP
	var bands := [
		[0.0, -0.58], [0.34, -0.35], [0.83, 0.01], [1.22, -0.12],
		[1.49, 0.02], [2.12, 0.09], [2.62, -0.06], [2.76, -0.14], [2.9, -0.11], [STEP, 0.24],
	]
	var rings: Array[PackedVector3Array] = []
	for level in bands.size():
		var row := _inset(outline, bands[level][1], opening)
		var ring := PackedVector3Array()
		for index in row.size():
			var wave := sin(index * 0.92 + bottom) * 0.14 + cos(index * 0.41) * 0.10
			var is_flat := level == 0 or level >= 7
			var elevation: float = bottom + bands[level][0] + (0.0 if is_flat else wave)
			ring.append(_at(row[index], elevation))
		rings.append(ring)
	for index in outline.size():
		if index == opening:
			continue
		var next := (index + 1) % outline.size()
		var edge := outline[next] - outline[index]
		var outward := Vector3(edge.y, 0, -edge.x)
		var foot_direction := outward.normalized()
		var stamps := maxi(1, ceili(edge.length() / 0.9))
		for stamp in stamps:
			var foot := outline[index].lerp(outline[next], (stamp + 0.5) / stamps)
			shadow(_at(foot, bottom) + foot_direction * 0.59, Vector2(1.06, 1.06),
				0.49 - foot_direction.dot(Palette.MOON) * 0.20)
		var tint := 0.075 * sin(index * 2.2 + bottom)
		for level in range(rings.size() - 1):
			var color: Color
			if level < ROCKS.size():
				color = ROCKS[level].lightened(tint)
			else:
				color = [Color("#344759"), grass.darkened(0.27), grass.lightened(0.15)][level - 6]
			var a := rings[level][index]
			var b := rings[level][next]
			var c := rings[level + 1][next]
			var d := rings[level + 1][index]
			ground.face([a, b, c], outward, color)
			ground.face([a, c, d], outward, color)
	ground.top(_inset(outline, bands[-1][1], opening), height, grass)


func _ramp(corners: PackedVector2Array, bottom: float, grass: Color) -> void:
	var high := bottom + STEP
	var left: Vector2 = corners[1]
	var right: Vector2 = corners[0]
	var foot_a: Vector2 = corners[2]
	var foot_b: Vector2 = corners[3]
	var top_a := left.lerp(right, 0.18)
	var top_b := left.lerp(right, 0.82)
	var low_a := foot_a.lerp(foot_b, 0.18 if bottom > 0.0 else 0.186567164)
	var low_b := foot_a.lerp(foot_b, 0.82 if bottom > 0.0 else 0.813432836)
	var high_a := _at(top_a, high)
	var high_b := _at(top_b, high)
	var flat_a := _at(low_a, bottom)
	var flat_b := _at(low_b, bottom)
	ground.face([_at(left, high), high_a, flat_a, _at(foot_a, bottom)], Vector3.UP, grass.darkened(0.08), true)
	ground.face([high_b, _at(right, high), _at(foot_b, bottom), flat_b], Vector3.UP, grass.darkened(0.08), true)
	_road_section(flat_a + Vector3.UP * 0.016, flat_b + Vector3.UP * 0.016,
		high_a + Vector3.UP * 0.016, high_b + Vector3.UP * 0.016, 0.0, 0.0)
	for index in [0, 1]:
		var high_edge := _at(corners[index], high)
		var low_edge := _at(corners[3 - index], bottom)
		var base := _at(corners[index], bottom)
		var middle := base.lerp(high_edge, 0.58)
		var on_slope := low_edge.lerp(high_edge, 0.58)
		var outward := Vector3.RIGHT if index == 0 else Vector3.LEFT
		ground.face([base, middle, on_slope, low_edge], outward, ROCKS[1])
		ground.face([middle, high_edge, on_slope], outward, ROCKS[3])


func _road(first: Vector2, second: Vector2, sections: Array, height: float) -> void:
	var level := height + 0.016
	for index in sections.size():
		var a: Vector2 = sections[index][0]
		var b: Vector2 = sections[index][1]
		var variation := 0.02 * sin(index * 1.81)
		var next_variation := 0.02 * sin((index + 1) * 1.81) if index < sections.size() - 1 else 0.0
		_road_section(_at(first, level), _at(second, level), _at(a, level), _at(b, level),
			variation, next_variation)
		first = a
		second = b


func _road_section(a: Vector3, b: Vector3, c: Vector3, d: Vector3, near_tint: float, far_tint: float) -> void:
	const BANDS := [0.0, 0.095, 0.29, 0.71, 0.915, 1.0]
	const TONES := [0.16, 0.07, 0.0, 0.018, 0.10, 0.17]
	for index in range(BANDS.size() - 1):
		var start: float = BANDS[index]
		var finish: float = BANDS[index + 1]
		var first := a.lerp(b, start)
		var second := a.lerp(b, finish)
		var third := c.lerp(d, finish)
		var fourth := c.lerp(d, start)
		var colors := PackedColorArray([
			ROAD.darkened(TONES[index] + near_tint), ROAD.darkened(TONES[index + 1] + near_tint),
			ROAD.darkened(TONES[index + 1] + far_tint), ROAD.darkened(TONES[index] + far_tint),
		])
		ground.face([first, second, third, fourth], Vector3.UP, ROAD, true, false, colors)


func _meadow_patch(contour: Array, color: Color, height: float) -> void:
	ground.top(_chamfer(contour, 0.30), height + 0.009, color)


func _at(point: Vector2, height: float) -> Vector3:
	return Vector3(point.x, height, point.y)


func shadow(at: Vector3, radii: Vector2, strength: float) -> void:
	_stamp(Vector2(at.x, at.z), radii, at.y, strength, false)


func lantern(at: Vector3, radii: Vector2, strength: float) -> void:
	_stamp(Vector2(at.x, at.z), radii, at.y, strength, true)


func _stamp(center: Vector2, radii: Vector2, height: float, strength: float, warm: bool) -> void:
	var ratio := Vector2(FIELD_PIXELS) / FIELD_SIZE
	var minimum := Vector2i(((center - radii - FIELD_ORIGIN) * ratio).floor()).max(Vector2i.ZERO)
	var maximum := Vector2i(((center + radii - FIELD_ORIGIN) * ratio).ceil()).min(FIELD_PIXELS - Vector2i.ONE)
	for y in range(minimum.y, maximum.y + 1):
		for x in range(minimum.x, maximum.x + 1):
			var point := FIELD_ORIGIN + (Vector2(x, y) + Vector2(0.5, 0.5)) / ratio
			var fade := 1.0 - smoothstep(0.85, 1.42, absf(height_at(point) - height))
			var distance := ((point - center) / radii).length_squared()
			var weight := (1.0 - smoothstep(0.16 if warm else 0.30, 1.0, distance)) * strength * fade
			var index := y * FIELD_PIXELS.x + x
			if warm:
				_warm[index] = maxf(_warm[index], weight)
			else:
				_shade[index] = maxf(_shade[index], weight)


func _light_field() -> ImageTexture:
	var pixels := PackedByteArray()
	pixels.resize(FIELD_PIXELS.x * FIELD_PIXELS.y * 3)
	var scale := FIELD_SIZE / Vector2(FIELD_PIXELS)
	for y in FIELD_PIXELS.y:
		for x in FIELD_PIXELS.x:
			var point := FIELD_ORIGIN + (Vector2(x, y) + Vector2(0.5, 0.5)) * scale
			var index := y * FIELD_PIXELS.x + x
			var shore_distance := 36.0
			for corner in _shore.size():
				var next := (corner + 1) % _shore.size()
				var nearest := Geometry2D.get_closest_point_to_segment(point, _shore[corner], _shore[next])
				shore_distance = minf(shore_distance, point.distance_squared_to(nearest))
			shore_distance = sqrt(shore_distance)
			if Geometry2D.is_point_in_polygon(point, _shore):
				shore_distance = -shore_distance
			pixels[index * 3] = roundi(_shade[index] * 255.0)
			pixels[index * 3 + 1] = roundi(_warm[index] * 255.0)
			pixels[index * 3 + 2] = roundi(clampf((shore_distance + 2.0) / 8.0, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(
		FIELD_PIXELS.x, FIELD_PIXELS.y, false, Image.FORMAT_RGB8, pixels))


func install(parent: Node3D) -> void:
	var field := _light_field()
	ground_material.shader = GroundShader
	ground_material.set_shader_parameter("light_field", field)
	water_material.shader = WaterShader
	water_material.set_shader_parameter("shore_field", field)
	for material in [ground_material, water_material]:
		material.set_shader_parameter("field_origin", FIELD_ORIGIN)
		material.set_shader_parameter("field_size", FIELD_SIZE)
	add_mesh(parent, "Terraces", ground.surface(ground_material))
	var sea := PlaneMesh.new()
	sea.size = Vector2(260.0, 260.0)
	sea.material = water_material
	var water := add_mesh(parent, "Sea", sea)
	water.position.y = WATER_HEIGHT


static func add_mesh(parent: Node3D, name: String, mesh: Mesh) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = name
	item.mesh = mesh
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item
