extends RefCounted

const FullLand := preload("full_land.gd")
const Palette := preload("mesh_palette.gd")

const TREES := ["Coppice", "Alder", "Pine"]
const TREE_SIZES := [0.76, 1.04, 1.28]
const GRASS := Color("#668c73")
const LEAF := Color("#47756d")
const STONE := Color("#8393b2")

var _land: FullLand
var _material: Material
var _rng := RandomNumberGenerator.new()
var _prototypes := {}
var _instances := {}


func _init(land: FullLand, material: Material) -> void:
	_land = land
	_material = material
	_rng.seed = 111
	for shape in TREES.size():
		var mesh := palette()
		_tree(mesh, shape)
		register(TREES[shape], mesh)
	for form in 3:
		var mesh := palette()
		_rock(mesh, form)
		register("Rock%d" % form, mesh)
	var bush := palette()
	_foliage(bush, Vector3(0.0, -0.06, 0.04), Vector3(0.49, 0.52, 0.41), LEAF.lightened(0.06), 0.4)
	_foliage(bush, Vector3(-0.30, -0.035, -0.12), Vector3(0.30, 0.34, 0.31), LEAF, 0.9)
	_foliage(bush, Vector3(0.33, -0.04, -0.13), Vector3(0.28, 0.37, 0.32), LEAF.lightened(0.12), 1.6)
	register("Shrub", bush)
	var tuft := palette()
	_grass(tuft, false)
	register("Grass", tuft)
	var bloom := palette()
	_grass(bloom, true)
	register("Flowers", bloom)
	var fallen := palette()
	for k in 7:
		var angle := k * 2.40
		var at := Vector3(cos(angle), 0.0, sin(angle)) * (0.06 + k * 0.041) + Vector3.UP * 0.017
		var color := Color("#bc8756").lerp(Color("#915d59"), (k % 3) * 0.34)
		_leaflet(fallen, at, Vector2(0.058, 0.038), angle * 1.71, color)
	register("LeafLitter", fallen)
	var stone := palette()
	stone.bevel(Vector3.ZERO, Vector3(0.82, 0.06, 0.52), Color("#a8a1a4"), 0.023)
	register("SteppingStone", stone)


func palette() -> Palette:
	var mesh := Palette.new()
	mesh.cool_shade = FullLand.SHADE
	mesh.moon_white = FullLand.MOON
	return mesh


func register(kind: String, mesh: Palette) -> void:
	_prototypes[kind] = mesh.surface(_material)
	_instances[kind] = []


func place(kind: String, point: Vector2, scale: float, forest := false, sink := 0.0) -> void:
	var axes := Basis(Vector3.UP, _rng.randf_range(0.0, TAU))
	axes = axes.scaled(Vector3(_rng.randf_range(0.89, 1.12), _rng.randf_range(0.90, 1.15), 1.0) * scale)
	var at := Vector3(point.x, _land.height_at(point) - sink, point.y)
	var color := Color(0.47, 0.64, 0.88) if forest else Color.WHITE
	color *= Color(_rng.randf_range(0.86, 1.09), _rng.randf_range(0.90, 1.10), _rng.randf_range(0.88, 1.12))
	_instances[kind].append([Transform3D(axes, at), color])


func plant(map: Dictionary) -> void:
	var grid := Vector2(map.width, map.depth)
	for z in range(-34, int(grid.y), 3):
		for x in range(-39, int(grid.x) + 37, 3):
			var point := Vector2(x, z) + Vector2(_rng.randf_range(-1.20, 1.20), _rng.randf_range(-1.20, 1.20))
			var frame := maxf(maxf(-point.x, point.x - grid.x), -point.y)
			if map.has("cliff_rects") and _land.height_at(point) > 1.0:
				frame = maxf(frame, 2.0)
			if frame < 1.25 or not _land.is_dry(point):
				continue
			if _rng.randf() < (0.09 if frame < 8.0 else 0.27):
				continue
			var size: float = TREE_SIZES[_rng.randi_range(0, 2)]
			_plant_tree(point, size, true)
			if frame < 17.0:
				_place_rock(point + Vector2(0.83, 0.57), size * 0.95, true, 0.11)
				place("Shrub", point + Vector2(-0.82, 0.72), size, true)
				place("Grass", point + Vector2(0.52, -0.79), 0.92, true)

	# Keep the original scenery footprints visually occupied.
	for entry: Array in map.scenery_rects:
		var point := Vector2(entry[0], entry[1]) + Vector2(0.5, 0.5)
		_plant_tree(point, _rng.randf_range(0.45, 0.69), false)
		_clump(point + Vector2(0.68, 0.53), 0.65)
	var groves := [Vector2(3.0, 4.2), Vector2(5.6, 5.4), Vector2(2.5, 11.5), Vector2(6.0, 17.8),
			Vector2(3.3, 27.1), Vector2(4.6, 34.4), Vector2(9.9, 37.6), Vector2(12.2, 43.2),
			Vector2(37.4, 42.4), Vector2(43.1, 34.2), Vector2(51.4, 40.9), Vector2(53.5, 31.0),
			Vector2(54.1, 10.6), Vector2(10.8, 1.9), Vector2(43.8, 1.0)]
	if map.has("coastline"):
		var reef := Vector2(map.cave_a[0], map.cave_a[1])
		groves = [reef + Vector2(2.0, -0.8), reef + Vector2(1.0, 1.8)]
	for point in groves:
		_clump(point, 0.88)
		_place_rock(point + Vector2(0.31, -0.41), 0.89, false, 0.16)
	if not map.has("coastline"):
		for point in [Vector2(12.8, 32.3), Vector2(19.56, 31.7), Vector2(23.59, 37.45),
				Vector2(35.6, 33.8), Vector2(32.2, 43.7), Vector2(45.9, 42.1), Vector2(45.2, 32.5),
				Vector2(24.8, 15.6), Vector2(34.5, 16.85), Vector2(42.9, 26.34)]:
			_clump(point, 0.69)

	var openings: Array = [map.gate_rect, map.weak_rect]
	if map.has("water_gate"):
		openings.append(map.water_gate)
	for entry: Array in map.outer_wall_rects:
		var rect := _rect(entry)
		var horizontal := rect.size.x > rect.size.y
		var tangent := Vector2.RIGHT if horizontal else Vector2.DOWN
		var half := maxf(rect.size.x, rect.size.y) * 0.5
		for k in floori(half * 2.0 / 1.34):
			var center := rect.get_center() + tangent * (-half + (k + 0.5) * 1.34 + _rng.randf_range(-0.22, 0.22))
			if openings.any(func(gap): return _rect(gap).grow(0.82).has_point(center)):
				continue
			for side in [-1.0, 1.0]:
				var point: Vector2 = center + tangent.orthogonal() * side * _rng.randf_range(0.74, 1.04)
				if _rng.randf() > 0.14 and _land.is_dry(point):
					_clump(point, _rng.randf_range(0.48, 0.73))

	for entry: Array in map.wall_rects:
		if entry in map.outer_wall_rects or entry in map.corner_towers or entry in map.gate_towers:
			continue
		var rect := _rect(entry)
		for side in [-1.0, 1.0]:
			var point := Vector2(rect.get_center().x + side * (rect.size.x * 0.5 + 0.28), rect.end.y - 0.43)
			_clump(point, 0.70)
			_clump(point + Vector2(0, -rect.size.y * 0.58), 0.65)
	_rocky_shore(grid)
	_doorsteps(map)


func _doorsteps(map: Dictionary) -> void:
	var gate := _rect(map.gate_rect).get_center()
	for side in [-1.0, 1.0]:
		var door: Vector2 = gate + Vector2(0.0, side * 0.98)
		_land.wear(door, Vector2(2.28, 1.42), 0.95)
		_stepping_stones(door, 0.74)
	for entry: Array in map.wall_rects:
		if entry in map.outer_wall_rects or entry in map.corner_towers or entry in map.gate_towers:
			continue
		var rect := _rect(entry)
		var door := Vector2(rect.get_center().x, rect.end.y + 0.29)
		_land.wear(door, Vector2(1.04, 0.84), 0.83)
		_stepping_stones(door, 0.44)


func _stepping_stones(center: Vector2, scale: float) -> void:
	for offset: Vector2 in [Vector2(-0.76, 0.21), Vector2(0.13, -0.11), Vector2(0.83, 0.36)]:
		place("SteppingStone", center + offset * scale, scale)


func _rocky_shore(grid: Vector2) -> void:
	var coast := _land.coastline()
	var next_group := 0.0
	for i in range(coast.size() - 1):
		var start := coast[i]
		var end := coast[i + 1]
		var heading := start.direction_to(end)
		var distance := start.distance_to(end)
		while next_group < distance:
			var point := start + heading * next_group
			if point.x > -38.0 and point.x < grid.x + 38.0 and point.y > -36.0:
				var landward := heading.orthogonal()
				if not _land.is_dry(point + landward * 0.65):
					landward = -landward
				for n in _rng.randi_range(2, 4):
					var offset := heading * _rng.randf_range(-0.49, 0.63) + landward * _rng.randf_range(-0.08, 0.30)
					_place_rock(point + offset, _rng.randf_range(0.32, 1.07), false, _rng.randf_range(0.16, 0.25))
				_clump(point + landward * 0.92, _rng.randf_range(0.48, 0.67))
			next_group += _rng.randf_range(0.82, 1.82)
		next_group -= distance


func install(parent: Node3D) -> void:
	var dressing := Node3D.new()
	dressing.name = "MapDressing"
	parent.add_child(dressing)
	var total := 0
	for kind: String in _prototypes:
		var entries: Array = _instances[kind]
		if entries.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = _prototypes[kind]
		batch.instance_count = entries.size()
		for i in entries.size():
			batch.set_instance_transform(i, entries[i][0])
			batch.set_instance_color(i, entries[i][1])
		var node := MultiMeshInstance3D.new()
		node.name = kind
		node.multimesh = batch
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dressing.add_child(node)
		total += entries.size()
	dressing.set_meta("instance_count", total)


func _plant_tree(point: Vector2, size: float, frame: bool) -> void:
	place(TREES[_rng.randi_range(0, TREES.size() - 1)], point, size, frame)
	_land.shadow(Vector3(point.x + 0.46 * size, 0, point.y - 0.22 * size), Vector2(1.40, 1.06) * size, 0.71)


func _place_rock(point: Vector2, scale: float, forest: bool, sink: float) -> void:
	place("Rock%d" % _rng.randi_range(0, 2), point, scale, forest, sink)


func _clump(point: Vector2, size: float) -> void:
	if not _land.is_dry(point):
		return
	place("Shrub" if _rng.randf() < 0.61 else "Grass", point, size)
	_land.shadow(Vector3(point.x + 0.08, 0, point.y), Vector2(0.65, 0.53) * size, 0.37)
	for i in _rng.randi_range(2, 4):
		var near := point + Vector2.from_angle(i * 2.40 + _rng.randf_range(-0.4, 0.4)) * size * _rng.randf_range(0.54, 1.16)
		if _land.is_dry(near):
			var form: String = ["Grass", "Grass", "Flowers", "LeafLitter"][_rng.randi_range(0, 3)]
			place(form, near, size * _rng.randf_range(0.63, 1.02))


func _tree(mesh: Palette, shape: int) -> void:
	var bark := Color("#7b645c")
	mesh.form(Vector3.ZERO, Basis.IDENTITY, [_ring(6, Vector2(0.29, 0.24), 0.2),
		_ring(6, Vector2(0.17, 0.15), 0.2), _ring(6, Vector2(0.13, 0.14), 0.2)],
		[-0.08, 0.24, 1.47], [bark.darkened(0.17), bark], bark)
	var color := LEAF.lerp(Color("#47748c"), 0.20 + shape * 0.22)
	if shape == 2:
		for layer in 3:
			var base := 0.63 + layer * 0.61
			var width := 1.0 - layer * 0.21
			var rim := _ring(9, Vector2(width, width * 0.88), layer * 0.33)
			var tint := color.lightened(layer * 0.078)
			mesh.form(Vector3(0.027 * layer, base, 0), Basis.IDENTITY,
				[_scale(rim, 0.80), rim, _scale(rim, 0.70), _scale(rim, 0.13)],
				[0.0, 0.14, 0.46, 1.04], [tint.darkened(0.13), tint, tint.lightened(0.11)], tint)
		return
	var wide := 1.23 if shape == 0 else 0.84
	var rise := 1.03 if shape == 0 else 1.54
	_foliage(mesh, Vector3(0, 1.10, 0.03), Vector3(wide * 0.80, rise, 0.84), color, 0.4)
	for k in 3:
		var angle := k * TAU / 3.0 + shape * 0.63
		var out := Vector3(cos(angle), 0, sin(angle))
		_foliage(mesh, Vector3(0, 0.79 + k * 0.18, 0) + out * wide * 0.48,
			Vector3(wide * (0.52 - k * 0.055), rise * (0.71 - k * 0.035), 0.59 - k * 0.042),
			color.lightened(k * 0.063), angle)
	_foliage(mesh, Vector3(-0.25, 1.60, -0.27), Vector3(wide * 0.56, rise * 0.72, 0.56),
		color.lightened(0.15), 1.2)


func _foliage(mesh: Palette, at: Vector3, size: Vector3, color: Color, seed: float) -> void:
	var rim := _ring(7, Vector2(size.x, size.z), seed)
	mesh.form(at, Basis.IDENTITY, [_scale(rim, 0.68), rim, _scale(rim, 0.77), _scale(rim, 0.35)],
		[0.0, size.y * 0.41, size.y * 0.78, size.y],
		[color.darkened(0.18), color, color.lightened(0.11)], color.lightened(0.17))


func _rock(mesh: Palette, form: int) -> void:
	var rim := _ring(6 + form % 2, Vector2(0.44 + form * 0.055, 0.44 - form * 0.045), form * 1.24)
	var face := _scale(rim, 0.71)
	var top := _scale(rim, 0.44)
	for i in face.size():
		face[i] += Vector2(0.06, -0.022)
		top[i] += Vector2(0.12, -0.08)
	mesh.form(Vector3.ZERO, Basis.IDENTITY, [_scale(rim, 0.74), rim, face, top],
		[-0.045, 0.11, 0.38 + form * 0.061, 0.51 + form * 0.074],
		[STONE.darkened(0.27), STONE, STONE.lightened(0.11)], STONE.lightened(0.10 + 0.04 * form))


func _grass(mesh: Palette, flowering: bool) -> void:
	for i in (4 if flowering else 6):
		var angle := i * 2.399
		var out := Vector3(cos(angle), 0, sin(angle))
		var edge := out.cross(Vector3.UP) * (0.049 + i % 3 * 0.009)
		var at := out * (i * 0.027)
		var high := 0.20 + (i % 3) * 0.043
		var arc := at + out * 0.082 + Vector3.UP * high * 0.76
		var tip := at + out * (0.15 if flowering else 0.24) + Vector3.UP * high
		var color := GRASS.lerp(Color("#8bae8d"), i * 0.15)
		mesh.face([at - edge * 0.44, at + edge * 0.44, arc + edge, arc - edge], Vector3.UP + out, color)
		mesh.face([arc - edge, arc + edge, tip + edge * 0.29, tip - edge * 0.29], Vector3.UP, color.lightened(0.14))
		if flowering and i < 3:
			for petal in 4:
				var a := petal * TAU / 4.0 + i * 0.29
				var patch := tip + Vector3(cos(a) * 0.049, 0.008, sin(a) * 0.049)
				_leaflet(mesh, patch, Vector2(0.045, 0.033), -a,
					Color("#bcaeda") if i % 2 == 0 else Color("#dfb6b0"))
			_leaflet(mesh, tip + Vector3.UP * 0.024, Vector2(0.026, 0.026), 0.0, Color("#e6ba80"))


func _leaflet(mesh: Palette, at: Vector3, radius: Vector2, yaw: float, color: Color) -> void:
	var rim := _ring(5, radius, 0.5)
	mesh.form(at, Basis(Vector3.UP, yaw), [rim, _scale(rim, 0.67)],
		[0.0, 0.019], [color.darkened(0.15)], color)


func _ring(count: int, radius: Vector2, seed: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for i in count:
		var angle := TAU * i / count
		outline.append(Vector2.from_angle(angle) * radius * (0.95 + sin(i * 2.6 + seed) * 0.095))
	return outline


func _scale(rim: PackedVector2Array, factor: float) -> PackedVector2Array:
	return Transform2D(0.0, Vector2.ONE * factor, 0.0, Vector2.ZERO) * rim


func _rect(entry: Array) -> Rect2:
	return Rect2(entry[0], entry[1], entry[2], entry[3])
