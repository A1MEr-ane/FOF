extends "settlement.gd"

const FullLand := preload("full_land.gd")

const STONE_LILAC := Color("#a6aac2")
const STONE_SHADOW := Color("#666982")
const COPPER := Color("#c08c62")
const WINE := Color("#984e69")
const INDIGO := Color("#505b91")
const PAVING := Color("#9093a9")

const WATCH_DECK := 0.76
const ROOF_CLAY := Color("#b9514a")
const ROOF_GOLD := Color("#cc934a")
const ROOF_WINE := Color("#893d57")

var watch_position: Vector3
var _watch_rect: Rect2
var _gate_leaves: Node3D
var _gate_ruins: Node3D
var _breakables := {}
var _boat: Node3D
var _mooring: Vector3
var _material := StandardMaterial3D.new()


func install_map(parent: Node3D, map: Dictionary, breakable_walls: Array) -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_mesh.cool_shade = FullLand.SHADE
	_mesh.moon_white = FullLand.MOON

	var openings := [map.gate_rect, map.weak_rect]
	for wall: Dictionary in breakable_walls:
		openings.append(wall.rect)
	var keep := rect_from(map.keep_rect)
	for entry: Array in map.wall_rects:
		var rect := rect_from(entry)
		if entry in map.gate_towers:
			continue
		if maxf(rect.size.x, rect.size.y) > 10.0:
			_wall_with_openings(rect, openings)
		elif keep.encloses(rect):
			if rect.size.x > rect.size.y:
				_roofed_building(rect, ROOF_WINE, true)
			else:
				_roofed_building(rect, ROOF_GOLD)
		elif rect.size == Vector2(3, 2) and rect.position.x < 14.0 and rect.position.y < 30.0:
			_tower(rect, 1.36, INDIGO)
		else:
			var barracks := rect.position.x > 35.0 or rect.position.x < 23.0 and rect.position.y < 22.0
			_roofed_building(rect, ROOF_GOLD if barracks else ROOF_CLAY)
	_finish_batch(parent, "FortificationsAndRoofs")

	_watch_rect = rect_from(map.archer_platform)
	watch_position = _watch_platform(_watch_rect)
	_keep_court(rect_from(map.keep_courtyard))
	_finish_batch(parent, "OpenBattlePositions")

	for wall: Dictionary in breakable_walls:
		_breakable(parent, str(wall.id), rect_from(wall.rect))
	_breakable(parent, "weak_wall", rect_from(map.weak_rect))
	_main_gate(rect_from(map.gate_rect), map.gate_towers, parent)

	_passage(cell_center(map.cave_a), false)
	_passage(cell_center(map.cave_b), true)
	_plantings()
	_finish_batch(parent, "GrovesAndSupplies")
	_harbor_quay(map, parent)


func sync(world) -> void:
	_gate_leaves.visible = not world.terrain.gate_open and not world.terrain.gate_broken
	_gate_ruins.visible = world.terrain.gate_broken
	_breakables.weak_wall.visible = not world.terrain.weak_broken
	for id in world.phase_b.walls:
		_breakables[id].visible = not world.phase_b.walls[id].broken
	if world.retreat_started:
		var duration := float(world.params.retreat.boat_sail_seconds)
		var sailing := clampf(world.time - world.boat_depart_at, 0.0, duration)
		_boat.position = _mooring + Vector3(sailing * 2.5, 0, 0)


func deck_lift(point: Vector3) -> float:
	var rect := _watch_rect
	if point.x < rect.position.x or point.x >= rect.end.x or point.z < rect.position.y:
		return 0.0
	return WATCH_DECK * (1.0 - smoothstep(rect.end.y - 0.45, rect.end.y + 0.95, point.z))


func _breakable(parent: Node3D, id: String, rect: Rect2) -> void:
	_fortification(rect, true)
	_breakables[id] = _finish_batch(parent, id)


static func rect_from(entry: Array) -> Rect2:
	return Rect2(float(entry[0]), float(entry[1]), float(entry[2]), float(entry[3]))


static func cell_center(entry: Array) -> Vector2:
	return Vector2(float(entry[0]) + 0.5, float(entry[1]) + 0.5)


func _finish_batch(parent: Node3D, batch_name: String) -> MeshInstance3D:
	var batch := Land.add_mesh(parent, batch_name, _mesh.surface(_material))
	_mesh = Palette.new()
	_mesh.cool_shade = FullLand.SHADE
	_mesh.moon_white = FullLand.MOON
	return batch


func _wall_with_openings(rect: Rect2, openings: Array) -> void:
	var along_x := rect.size.x > rect.size.y
	var axis := 0 if along_x else 1
	var limits: Array[Vector2] = [Vector2(rect.position[axis], rect.end[axis])]
	for entry: Array in openings:
		var gap := rect.intersection(rect_from(entry))
		if not gap.has_area():
			continue
		var remaining: Array[Vector2] = []
		for limit in limits:
			if gap.position[axis] > limit.x:
				remaining.append(Vector2(limit.x, minf(limit.y, gap.position[axis])))
			if gap.end[axis] < limit.y:
				remaining.append(Vector2(maxf(limit.x, gap.end[axis]), limit.y))
		limits = remaining
	for limit in limits:
		var segment := rect
		segment.position[axis] = limit.x
		segment.size[axis] = limit.y - limit.x
		_fortification(segment, false)


func _fortification(rect: Rect2, fractured: bool) -> void:
	var along_x := rect.size.x >= rect.size.y
	var length := maxf(rect.size.x, rect.size.y)
	var yaw := 0.0 if along_x else -PI * 0.5
	var at := _foot(rect.get_center())
	var axes := Basis(Vector3.UP, yaw)
	var stone := STONE_LILAC.darkened(0.11 if fractured else 0.0)
	_box(at, Vector3(length, 0.31, 0.99), STONE_SHADOW, 0.078, yaw)
	_box(at + Vector3.UP * 0.24, Vector3(length, 0.95, 0.94), stone, 0.095, yaw)
	_box(at + Vector3.UP * 1.10, Vector3(length, 0.20, 1.0), PALE.lerp(stone, 0.57), 0.067, yaw)
	var count := maxi(1, roundi(length / 0.86))
	var stride := length / count
	for block in count:
		var x := -length * 0.5 + stride * (block + 0.5)
		var chip := block % 3 == 0 and fractured
		for side: float in [-1.0, 1.0]:
			_box(at + axes * Vector3(x, 1.25, side * 0.27),
				Vector3(stride * 0.62, 0.34 if not chip else 0.16, 0.44),
				stone.lightened(0.05 + 0.045 * sin(block * 17.2)), 0.073, yaw)
		_box(at + axes * Vector3(x, 0.38 + 0.29 * (block % 2), 0.467),
			Vector3(stride * 0.52, 0.17, 0.065), stone.darkened(0.14), 0.028, yaw)
		_land.shadow(at + axes * Vector3(x, 0, -0.43), Vector2(0.92, 1.03), 0.60)
	if fractured:
		for x: float in [-0.19, 0.22]:
			_beam(at + axes * Vector3(x - 0.10, 0.34, 0.51),
				at + axes * Vector3(x + 0.11, 0.91, 0.51), 0.083, MORTAR)

func _main_gate(rect: Rect2, towers: Array, parent: Node3D) -> void:
	var at := _foot(rect.get_center())
	for entry: Array in towers:
		_tower(rect_from(entry), 2.84, WINE)
	var arch := 2.47
	_box(at + Vector3(0, arch, -0.68), Vector3(5.02, 0.58, 2.66), STONE_LILAC, 0.17)
	_box(at + Vector3(0, arch + 0.46, -0.69), Vector3(5.14, 0.19, 2.74), PALE, 0.08)
	for i in 5:
		_box(at + Vector3((i - 2) * 0.80, arch + 0.61, 0.01),
			Vector3(0.51, 0.38, 0.37), STONE_LILAC, 0.06)
	for side: float in [-1.0, 1.0]:
		_box(at + Vector3(side * 2.24, arch - 0.34, -0.52), Vector3(0.66, 0.63, 2.26), STONE_LILAC, 0.12)
		_torch(at + Vector3(side * 2.83, 0.44, -1.43), 0.93)
		_banner(at + Vector3(side * 1.11, 2.10, 0.17), 0.65, 0.99, WINE)
		_land.shadow(at + Vector3(side * 1.27, 0, -0.53), Vector2(1.66, 1.48), 0.68)
	_shield(at + Vector3(0, 2.50, 0.22))
	_finish_batch(parent, "GateMasonry")

	var half := (rect.size.x - 0.07) * 0.5
	for side: float in [-1.0, 1.0]:
		var leaf := at + Vector3(side * half * 0.5, 0.035, 0.085)
		var stride := half / 5.0
		for plank in 5:
			var x := (plank - 2) * stride
			_box(leaf + Vector3(x, 0, 0), Vector3(stride - 0.022, arch + 0.02, 0.35),
				Color("#ac6949").lightened(0.046 * (plank % 3)), 0.040)
		for y: float in [0.42, 1.52, 2.12]:
			_box(leaf + Vector3(0, y, 0.186), Vector3(half - 0.045, 0.17, 0.12), INK, 0.025)
			for peg: float in [-0.31, 0.31]:
				_box(leaf + Vector3(half * peg, y + 0.054, 0.26), Vector3(0.10, 0.067, 0.055), BRASS, 0.023)
		_beam(leaf + Vector3(-side * 0.69, 0.57, 0.22), leaf + Vector3(side * 0.69, 1.56, 0.22), 0.13, WOOD_DARK)
	_gate_leaves = _finish_batch(parent, "GateLeaves")
	for side: float in [-1.0, 1.0]:
		_box(at + Vector3(side * 1.46, 0.02, 0.39), Vector3(0.53, 0.18, 0.35), OAK, 0.044, side * 0.42)
		_box(at + Vector3(side * 1.56, 0.12, -0.23), Vector3(0.48, 0.24, 0.32), WOOD_DARK, 0.04, side * -0.59)
	_gate_ruins = _finish_batch(parent, "GateDebris")
	_gate_ruins.hide()


func _tower(rect: Rect2, height: float, flag: Color) -> void:
	var at := _foot(rect.get_center())
	var span := rect.size
	_box(at, Vector3(span.x, 0.33, span.y), STONE_SHADOW, 0.12)
	_box(at + Vector3.UP * 0.28, Vector3(span.x - 0.12, height - 0.51, span.y - 0.11), STONE_LILAC, 0.15)
	_box(at + Vector3.UP * (height - 0.29), Vector3(span.x, 0.28, span.y), PALE, 0.09)
	_parapet(at + Vector3.UP * (height - 0.09), span, true)
	_banner(at + Vector3(0, height * 0.37, span.y * 0.5 + 0.02), 0.62, 0.76, flag)
	_flag(at + Vector3(-span.x * 0.28, height - 0.10, -span.y * 0.30), 0.77, 0.95, flag)
	_land.shadow(at + Vector3(0.47, 0, -0.41), span * 0.83, 0.68)


func _parapet(at: Vector3, span: Vector2, front: bool) -> void:
	var columns := maxi(2, roundi(span.x / 0.78))
	for side: float in [-1.0, 1.0]:
		for row in maxi(2, roundi(span.y / 0.72)):
			if not front and row > 1:
				continue
			_box(at + Vector3(side * (span.x * 0.5 - 0.21), 0, -span.y * 0.5 + 0.32 + row * 0.66),
				Vector3(0.40, 0.34, 0.43), STONE_LILAC, 0.068)
		if side > 0.0 and not front:
			continue
		for column in columns:
			var x := span.x * ((column + 0.5) / columns - 0.5)
			_box(at + Vector3(x, 0, side * (span.y * 0.5 - 0.21)), Vector3(0.43, 0.34, 0.42), STONE_LILAC, 0.068)


func _roofed_building(rect: Rect2, tile: Color, grand := false) -> void:
	var at := _foot(rect.get_center())
	var span := rect.size
	var height := 2.76 if grand else (1.48 if span.x < 2.5 else 1.89)
	var plaster := Color("#d5b998") if tile != ROOF_GOLD else Color("#ccc4aa")
	var wall := span - Vector2(0.49, 0.54)
	_box(at, Vector3(span.x - 0.06, 0.27, span.y - 0.05), STONE_SHADOW, 0.105)
	_box(at + Vector3.UP * 0.19, Vector3(wall.x, height, wall.y), plaster, 0.14)
	_box(at + Vector3.UP * (height + 0.13), Vector3(wall.x + 0.18, 0.19, wall.y + 0.15), WOOD_DARK, 0.047)
	var face := wall.y * 0.5
	var front := face + 0.052
	for side: float in [-1.0, 1.0]:
		_box(at + Vector3(side * (wall.x * 0.5 - 0.12), 0.24, front), Vector3(0.19, height - 0.10, 0.16), OAK, 0.043)
		if wall.x > 2.4:
			_window(at, Vector3(side * wall.x * 0.30, height * 0.42, front), 0.75 if grand else 0.45,
				0.86 if grand else 0.48, 0)
	var door_width := 1.48 if grand else 0.63
	_box(at + Vector3(0, 0.20, front), Vector3(door_width + 0.26, height * 0.66, 0.18), WOOD_DARK, 0.10)
	_box(at + Vector3(0, 0.24, front + 0.10), Vector3(door_width, height * 0.58, 0.14), OAK, 0.072)
	_box(at + Vector3(door_width * 0.30, height * 0.36, front + 0.20),
		Vector3(0.105, 0.11, 0.08), BRASS, 0.033)
	_hip_roof(at + Vector3.UP * (height + 0.24), span - Vector2(0.11, 0.10), 1.56 if grand else 0.91, tile)
	if span.x > 3.0 and not grand:
		var chimney := at + Vector3(span.x * 0.29, height + 0.54, -span.y * 0.21)
		_box(chimney, Vector3(0.40, 0.73, 0.43), STONE_LILAC, 0.06)
		_box(chimney + Vector3.UP * 0.65, Vector3(0.53, 0.16, 0.51), PALE, 0.047)
	if grand:
		for side: float in [-1.0, 1.0]:
			_banner(at + Vector3(side * 2.20, 0.64, front + 0.26), 0.72, 1.43, WINE)
			_flag(at + Vector3(side * wall.x * 0.34, height + 1.45, 0.0), 1.13, 1.34, WINE)
	_land.lantern(at + Vector3(0.61, 0, face + 0.71), Vector2(1.69, 1.52), 0.56)
	_land.shadow(at + Vector3(0.26, 0, -0.51), Vector2(span.x * 0.75, span.y * 0.81), 0.73)


func _hip_roof(at: Vector3, span: Vector2, rise: float, tile: Color) -> void:
	var half := span * 0.5
	var brim := _mesh._corners(half, 0.22)
	var ridge := _mesh._corners(Vector2(maxf(half.x - 0.68, 0.18), 0.11), 0.07)
	_mesh.form(at, Basis.IDENTITY, [Transform2D.IDENTITY.scaled(Vector2.ONE * 0.96) * brim, brim,
		Transform2D.IDENTITY.scaled(Vector2.ONE * 0.97) * brim, ridge], [0.0, 0.13, 0.25, rise],
		[INK, tile.darkened(0.23), tile], tile.lightened(0.19))
	for side: float in [-1.0, 1.0]:
		for t: float in [0.22, 0.53, 0.81]:
			var lap := at + Vector3(0, lerpf(0.25, rise, t), lerpf(half.y * 0.97, 0.11, t) * side)
			_box(lap, Vector3(lerpf(span.x - 0.48, span.x - 1.42, t), 0.092, 0.14),
				tile.lightened(0.13), 0.034)
	_box(at + Vector3.UP * (rise - 0.015), Vector3(maxf(span.x - 1.25, 0.49), 0.16, 0.35),
		COPPER.lerp(tile, 0.32), 0.065)


func _bench(at: Vector3, length: float, yaw: float) -> void:
	var axis := Basis(Vector3.UP, yaw)
	for side: float in [-1.0, 1.0]:
		_box(at + axis.x * (length * 0.32 * side), Vector3(0.095, 0.24, 0.19), WOOD_DARK, 0.022, yaw)
	_box(at + Vector3.UP * 0.21, Vector3(length, 0.083, 0.23), OAK, 0.034, yaw)


func _laundry(at: Vector3, accent: Color) -> void:
	for side: float in [-1.0, 1.0]:
		_box(at + Vector3(side * 0.79, 0, 0), Vector3(0.09, 1.01, 0.11), WOOD_DARK, 0.027)
	var line := at + Vector3.UP * 0.99
	_beam(line + Vector3(-0.8, 0.02, 0), line + Vector3(0.8, 0.02, 0), 0.045, OAK)
	for tile in [[-0.47, 0.36, PALE], [-0.07, 0.26, accent], [0.29, 0.35, INDIGO.lightened(0.14)]]:
		_box(line + Vector3(tile[0], -0.29, 0.018), Vector3(tile[1], 0.30, 0.06), tile[2], 0.019, -0.15)


func _firepit(at: Vector3, scale: float) -> void:
	_form(at, _outline(9, scale, 0.17), [0.42, 0.55, 0.47], [0, 0.12, 0.24],
		[INK, STONE_SHADOW], STONE_LILAC, scale)
	_box(at + Vector3.UP * 0.24 * scale, Vector3(0.64, 0.13, 0.22) * scale, WOOD_DARK, 0.044, 0.46)
	_box(at + Vector3.UP * 0.26 * scale, Vector3(0.59, 0.12, 0.22) * scale, OAK, 0.044, -0.63)
	_form(at + Vector3.UP * (0.34 * scale), _outline(6, scale, 0.17),
		[0.22, 0.30, 0.18, 0.02], [0, 0.18, 0.48, 0.82],
		[Color("#e98058"), LIGHT, FLAME], FLAME, scale, true)
	_box(at + Vector3(-0.06, 0.58, 0.006) * scale, Vector3(0.16, 0.25, 0.16) * scale, FLAME, 0.05, 0.0, true)
	_land.lantern(at + Vector3(0.03, 0, 0.29), Vector2(1.75, 1.58) * scale, 0.83)


func _watch_platform(rect: Rect2) -> Vector3:
	var at := _foot(rect.get_center())
	var span := rect.size
	_box(at, Vector3(span.x, 0.24, span.y), STONE_SHADOW, 0.12)
	_box(at + Vector3.UP * 0.18, Vector3(span.x - 0.15, 0.42, span.y - 0.12), STONE_LILAC, 0.13)
	_box(at + Vector3.UP * 0.56, Vector3(span.x - 0.08, WATCH_DECK - 0.56, span.y - 0.08), PAVING, 0.07)
	_parapet(at + Vector3.UP * 0.71, span, false)
	for step in 4:
		_box(at + Vector3(0, 0, span.y * 0.5 + step * 0.19 - 0.19),
			Vector3(span.x - 0.18, WATCH_DECK - (step + 1) * 0.16, 0.37), STONE_LILAC, 0.04)
	for side: float in [-1.0, 1.0]:
		_torch(at + Vector3(side * 1.23, 0.34, 1.63), 0.56)
	_banner(at + Vector3(0, 0.25, -span.y * 0.5 - 0.025), 0.54, 0.47, INDIGO)
	_land.shadow(at + Vector3(0.28, 0, -0.25), span * 0.67, 0.69)
	return at + Vector3.UP * WATCH_DECK


func _keep_court(rect: Rect2) -> void:
	var center := rect.get_center()
	for side: float in [-1.0, 1.0]:
		_firepit(_foot(Vector2(center.x + side * 3.7, rect.position.y + 0.57)), 0.83)
		_torch(_foot(Vector2(center.x + side * 4.04, rect.end.y - 0.56)) + Vector3.UP * 0.12, 0.72)
		var at := _foot(Vector2(center.x + side * 3.96, center.y + 0.57))
		_bench(at, 1.19, PI * 0.5)
		_flag(at + Vector3(0, 0, -1.0), 0.71, 1.58, WINE)
	var crest := _foot(Vector2(center.x, rect.position.y + 1.05))
	_box(crest + Vector3.UP * 0.04, Vector3(1.24, 0.021, 1.24), COPPER, 0.009, PI * 0.25)
	_box(crest + Vector3.UP * 0.055, Vector3(0.92, 0.018, 0.92), INDIGO, 0.008, PI * 0.25)


func _passage(point: Vector2, inside: bool) -> void:
	var at := _foot(point - Vector2(0, 0.79))
	var rim := _outline(9, 1.0, 0.13)
	_form(at, rim, [0.82, 0.77], [0.02, 0.09], [STONE_SHADOW], INK)
	for i in 7:
		var angle := i * TAU / 9.0 + 0.22
		var block := at + Vector3(cos(angle) * 0.76, 0.02, -sin(angle) * 0.80)
		var height := 0.38 + 0.36 * sin(angle) if i < 5 else 0.27
		_box(block, Vector3(0.43, height, 0.49), STONE_LILAC.darkened(0.12), 0.08, angle)
	_box(at + Vector3(0, 0.48, -0.57), Vector3(0.83, 0.25, 0.38), STONE_SHADOW, 0.067)
	if inside:
		_box(at + Vector3(0, 0.09, 0.53), Vector3(0.78, 0.05, 0.28), PAVING, 0.019)
	_land.shadow(at, Vector2(1.07, 0.90), 0.59)


func _plantings() -> void:
	var grove_centers := [
		Vector2(4.42, 20.1), Vector2(4.55, 25.65), Vector2(10.30, 18.90), Vector2(12.8, 20.25),
		Vector2(4.47, 37.0), Vector2(4.31, 43.5), Vector2(9.7, 45.37), Vector2(16.28, 44.94),
		Vector2(21.9, 45.04), Vector2(34.7, 45.09), Vector2(42.3, 44.85), Vector2(50.4, 44.19),
		Vector2(51.49, 38.2), Vector2(46.76, 36.62), Vector2(39.6, 36.48), Vector2(35.19, 40.42),
		Vector2(20.6, 36.97), Vector2(15.8, 37.68), Vector2(17.1, 41.0), Vector2(24.64, 37.82),
		Vector2(17.39, 14.46), Vector2(23.1, 14.6), Vector2(24.8, 17.0), Vector2(25.58, 5.1),
		Vector2(39.6, 4.62), Vector2(39.49, 11.7), Vector2(46.41, 14.66), Vector2(47.31, 24.54),
		Vector2(44.2, 27.0), Vector2(39.28, 27.25), Vector2(19.55, 27.43), Vector2(23.25, 24.23),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 100
	for index in grove_centers.size():
		var at := _foot(grove_centers[index])
		var frame := index < 19 or index in [20, 21, 23, 24, 26, 27]
		var scale := rng.randf_range(0.51, 0.82) if frame else rng.randf_range(0.36, 0.53)
		_grove_tree(at, scale, index, frame)
		for j in 3:
			var angle := index * 1.51 + j * 2.05
			var spread := rng.randf_range(0.45, 0.78)
			var nearby := at + Vector3(cos(angle), 0, sin(angle)) * spread
			if j == 0 and frame:
				_grove_tree(nearby, scale * 0.61, index + 105, true)
			elif j == 1:
				_rock(nearby, Vector3(0.50, 0.37, 0.39) * (scale + 0.49), index, Color("#a1a6b0"))
			else:
				_bush(nearby, index, scale + 0.48)

	for point: Vector2 in [Vector2(13.4, 41.9), Vector2(18.8, 39.4), Vector2(21.5, 42.8),
			Vector2(25.1, 42.3), Vector2(33.8, 41.8), Vector2(41.9, 40.4), Vector2(46.1, 42.5),
			Vector2(8.5, 37.38), Vector2(11.0, 29.6), Vector2(12.9, 31.0), Vector2(12.9, 34.6),
			Vector2(6.06, 23.27), Vector2(11.37, 24.42), Vector2(37.14, 21.88), Vector2(41.28, 23.4),
			Vector2(42.9, 17.54), Vector2(17.05, 21.16), Vector2(22.74, 17.67), Vector2(25.72, 11.12)]:
		for n in 5:
			var scattered := point + Vector2.from_angle(n * 2.4) * rng.randf_range(0.20, 0.91)
			_grass_tuft(_foot(scattered), rng.randi_range(0, 120), n == 2)

	_laundry(_foot(Vector2(7.06, 41.58)), CLAY_EDGE)
	_fence(_foot(Vector2(5.23, 42.43)), _foot(Vector2(6.77, 42.71)), 2)
	_fence(_foot(Vector2(20.12, 26.94)), _foot(Vector2(21.14, 27.12)), 2)
	_fence(_foot(Vector2(41.23, 26.43)), _foot(Vector2(42.65, 26.65)), 2)
	_fence(_foot(Vector2(16.10, 17.31)), _foot(Vector2(16.31, 15.54)), 2)
	_laundry(_foot(Vector2(18.89, 23.64)), WINE)
	for point: Vector2 in [Vector2(6.16, 38.62), Vector2(20.67, 26.94), Vector2(38.33, 24.14),
			Vector2(36.94, 16.87), Vector2(40.51, 26.22), Vector2(44.67, 19.14)]:
		var at := _foot(point)
		_crate(at, 0.49, rng.randf_range(-0.4, 0.4))
		_barrel(at + Vector3(0.43, 0, 0.15), 0.49)
	for point: Vector2 in [Vector2(5.76, 41.12), Vector2(39.62, 23.89), Vector2(19.34, 17.58)]:
		_hay(_foot(point))
	for point: Vector2 in [Vector2(5.09, 38.2), Vector2(10.75, 27.9), Vector2(24.07, 28.02),
			Vector2(34.23, 27.62), Vector2(26.38, 22.8), Vector2(34.35, 18.18), Vector2(36.28, 22.73),
			Vector2(40.47, 17.61), Vector2(23.52, 20.20), Vector2(43.88, 23.51)]:
		_firepit(_foot(point), rng.randf_range(0.55, 0.84))


func _grove_tree(at: Vector3, scale: float, seed: int, frame: bool) -> void:
	var axes := Basis(Vector3.UP, seed * 0.72)
	var pigment := Color("#365f50") if frame else Color("#42735b")
	var bark := Color("#826b59")
	var fork := at + axes * Vector3(-0.22, 2.35, -0.06) * scale
	_beam(at + Vector3.UP * 0.035, fork, 0.33 * scale, bark)
	_beam(at + Vector3.UP * 1.12 * scale, at + axes * Vector3(0.67, 2.12, -0.36) * scale,
		0.20 * scale, bark)
	_crown(fork - Vector3.UP * 0.38 * scale, Vector3(0.98, 1.66, 0.95) * scale, pigment, seed)
	_crown(at + axes * Vector3(0.60, 1.83, -0.31) * scale, Vector3(0.69, 1.34, 0.72) * scale,
		pigment.lightened(0.08), seed + 2)
	_crown(at + axes * Vector3(-0.63, 1.76, 0.15) * scale, Vector3(0.69, 1.32, 0.67) * scale,
		pigment.darkened(0.10), seed + 4)
	_land.shadow(at + Vector3(0.52, 0, -0.42) * scale, Vector2(1.84, 1.38) * scale, 0.68)


func _bush(at: Vector3, seed: int, scale: float) -> void:
	var color := Color("#4d7461")
	_crown(at, Vector3(0.46, 0.36, 0.45) * scale, color, seed)
	_crown(at + Vector3(0.22, 0, -0.13) * scale, Vector3(0.37, 0.25, 0.34) * scale,
		color.lightened(0.08), seed + 2)
	_land.shadow(at, Vector2(0.54, 0.40) * scale, 0.40)


func _hay(at: Vector3) -> void:
	var straw := Color("#be8958")
	_box(at, Vector3(0.91, 0.44, 0.63), straw, 0.12, 0.10)
	_box(at + Vector3(-0.17, 0.43, -0.025), Vector3(0.65, 0.32, 0.54), straw.lightened(0.13), 0.105, -0.19)
	for side: float in [-1.0, 1.0]:
		_box(at + Vector3(side * 0.29, 0.41, 0.036), Vector3(0.075, 0.056, 0.60), WOOD_DARK, 0.026, 0.10)
	_land.shadow(at, Vector2(0.58, 0.45), 0.48)


func _grass_tuft(at: Vector3, seed: int, flowering: bool) -> void:
	for i in 4:
		var angle := (i + seed * 0.38) * TAU / 4.0
		var lean := Vector3(cos(angle), 0, sin(angle))
		var tangent := lean.cross(Vector3.UP) * 0.044
		var foot := at + lean * (0.08 + 0.022 * i)
		var tip := foot + lean * 0.10 + Vector3.UP * (0.17 + 0.065 * sin(seed + i * 7.1))
		var tint := Color("#405a75").lerp(Color("#7794a8"), i * 0.24)
		_mesh.face([foot - tangent, foot + tangent, tip], lean, tint)
		_mesh.face([foot - tangent, foot + tangent, tip], -lean, tint)
		if flowering and i % 2 == 0:
			_box(tip, Vector3(0.10, 0.065, 0.09), Color("#b792ad") if i == 0 else Color("#9d91b4"), 0.027)


func _harbor_quay(map: Dictionary, parent: Node3D) -> void:
	var at := _foot(cell_center(map.port) + Vector2(1.47, 0))
	_box(at + Vector3.DOWN * 0.19, Vector3(3.68, 0.25, 2.20), STONE_SHADOW, 0.11)
	_box(at + Vector3.UP * 0.01, Vector3(3.68, 0.13, 2.20), PAVING, 0.058)
	for side: float in [-1.0, 1.0]:
		for block in 5:
			var cap := at + Vector3((block - 2.0) * 0.71, 0.11, side * 0.94)
			_box(cap, Vector3(0.65, 0.19, 0.29), STONE_LILAC.lightened(0.04 * (block % 3)), 0.045)
		_box(at + Vector3(1.44, 0.12, side * 0.80), Vector3(0.23, 0.39, 0.24), WOOD_DARK, 0.053)
	_torch(at + Vector3(-0.81, 0.11, -0.78), 0.63)
	_crate(at + Vector3(0.08, 0.14, 0.84), 0.43, 0.08)
	_finish_batch(parent, "GarrisonQuay")
	var anchor := cell_center(map.boat) + Vector2(1.16, 0)
	_skiff(anchor, 0.42, INDIGO)
	_boat = _finish_batch(parent, "GarrisonSkiff")
	_mooring = _boat.position
	_skiff(anchor + Vector2(1.00, 2.37), -0.32, WINE)
	_finish_batch(parent, "ReserveSkiff")


func _skiff(anchor: Vector2, yaw: float, trim: Color) -> void:
	var at := Vector3(anchor.x, _land.water_y - 0.12, anchor.y)
	var axes := Basis(Vector3.UP, yaw)
	var rim := PackedVector2Array([
		Vector2(-0.43,-1.03), Vector2(0.35,-1.03), Vector2(0.64,-0.52), Vector2(0.68,0.40),
		Vector2(0.40,1.05), Vector2(0.02,1.60), Vector2(-0.43,1.04), Vector2(-0.68,0.34),
		Vector2(-0.67,-0.54)])
	_mesh.form(at, axes, [Transform2D(0, Vector2(0.58, 0.72), 0, Vector2.ZERO) * rim,
		Transform2D(0, Vector2(0.83, 0.91), 0, Vector2.ZERO) * rim], [0.0, 0.37],
		[WOOD_DARK], OAK.darkened(0.19))
	for i in rim.size():
		var j := (i + 1) % rim.size()
		var first := rim[i]
		var end := rim[j]
		var y := 0.59 + maxf(first.y - 0.6, 0.0) * 0.16
		var next_y := 0.59 + maxf(end.y - 0.6, 0.0) * 0.16
		var outward := axes.y.cross(axes * Vector3(end.x - first.x, 0, end.y - first.y))
		var low := at + axes * Vector3(first.x * 0.82, 0.28, first.y * 0.91)
		var next_low := at + axes * Vector3(end.x * 0.82, 0.28, end.y * 0.91)
		var top := at + axes * Vector3(first.x, y, first.y)
		var next_top := at + axes * Vector3(end.x, next_y, end.y)
		_mesh.face([low, next_low, next_top, top], outward, trim)
		_mesh.face([top, next_top, next_low + Vector3.UP * 0.10, low + Vector3.UP * 0.10],
			-outward, OAK.lightened(0.12))
		_beam(top, next_top, 0.082, PALE.lerp(OAK, 0.37))
	for z: float in [-0.62, 0.02, 0.64]:
		_box(at + axes * Vector3(0, 0.43, z), Vector3(1.08, 0.11, 0.21), OAK.lightened(0.18), 0.033, yaw)
	_beam(at + axes * Vector3(-0.35, 0.56, -0.80), at + axes * Vector3(0.38, 0.50, 0.99), 0.073, COPPER)


func _foot(point: Vector2) -> Vector3:
	return Vector3(point.x, _land.height_at(point), point.y)
