extends "settlement.gd"

const FullLand := preload("full_land.gd")

const STONE_LILAC := Color("#a6aac2")
const STONE_SHADOW := Color("#666982")
const COPPER := Color("#c08c62")
const WINE := Color("#984e69")
const INDIGO := Color("#505b91")
const PAVING := Color("#9093a9")

var watch_position: Vector3
var _material := StandardMaterial3D.new()


func install_map(parent: Node3D, map: Dictionary, breakable_walls: Array) -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_mesh.cool_shade = FullLand.SHADE
	_mesh.moon_white = FullLand.MOON

	var openings := [map.gate_rect, map.weak_rect]
	for wall: Dictionary in breakable_walls:
		openings.append(wall.rect)
	for entry: Array in map.wall_rects:
		var rect := rect_from(entry)
		if maxf(rect.size.x, rect.size.y) > 10.0:
			_wall_with_openings(rect, openings)
	_finish_batch(parent, "OuterWalls")

	for entry: Array in map.wall_rects:
		var rect := rect_from(entry)
		if rect.size.x == 4 and rect.size.y == 3:
			var home := rect.position.x > 30.0 if rect.position.y < 21.0 else rect.position.x < 30.0
			_yard(rect, home, rect.position.x < 30.0)
		elif rect.size == Vector2(3, 2):
			if rect.position.x < 14.0 and rect.position.y < 30.0:
				watch_position = _watch_platform(rect)
			elif rect.position.y >= 30.0:
				_yard(rect, true, true)
	_finish_batch(parent, "CourtyardsAndWatch")

	_keep_court(map)
	_finish_batch(parent, "OpenKeep")

	for wall: Dictionary in breakable_walls:
		_fortification(rect_from(wall.rect), true)
		_finish_batch(parent, str(wall.id))
	_fortification(rect_from(map.weak_rect), true)
	_finish_batch(parent, "weak_wall")
	_main_gate(rect_from(map.gate_rect), parent)

	_passage(cell_center(map.cave_a), false)
	_passage(cell_center(map.cave_b), true)
	_plantings()
	_finish_batch(parent, "PathsAndFoliage")
	_harbor_quay(map, parent)


static func rect_from(entry: Array) -> Rect2:
	return Rect2(float(entry[0]), float(entry[1]), float(entry[2]), float(entry[3]))


static func cell_center(entry: Array) -> Vector2:
	return Vector2(float(entry[0]) + 0.5, float(entry[1]) + 0.5)


func _finish_batch(parent: Node3D, batch_name: String) -> void:
	Land.add_mesh(parent, batch_name, _mesh.surface(_material))
	_mesh = Palette.new()
	_mesh.cool_shade = FullLand.SHADE
	_mesh.moon_white = FullLand.MOON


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
	_box(at, Vector3(length, 0.24, 0.94), STONE_SHADOW, 0.08, yaw)
	_box(at + Vector3.UP * 0.19, Vector3(length, 0.65, 0.81), stone, 0.095, yaw)
	_box(at + Vector3.UP * 0.78, Vector3(length, 0.17, 0.91), PALE.lerp(stone, 0.57), 0.067, yaw)
	var count := maxi(1, roundi(length / 0.78))
	var stride := length / count
	for block in count:
		var x := -length * 0.5 + stride * (block + 0.5)
		var chip := block % 3 == 0 and fractured
		_box(at + axes * Vector3(x, 0.92, 0), Vector3(stride * 0.62, 0.27 if not chip else 0.12, 0.72),
			stone.lightened(0.05 + 0.045 * sin(block * 17.2)), 0.073, yaw)
		_box(at + axes * Vector3(x, 0.39 + 0.18 * (block % 2), 0.409),
			Vector3(stride * 0.52, 0.16, 0.072), stone.darkened(0.14), 0.028, yaw)
		_land.shadow(at + axes * Vector3(x, 0, -0.31), Vector2(0.77, 0.88), 0.62)
	if fractured:
		for x: float in [-0.19, 0.22]:
			_beam(at + axes * Vector3(x - 0.10, 0.29, 0.451),
				at + axes * Vector3(x + 0.08, 0.72, 0.451), 0.07, MORTAR)


func _main_gate(rect: Rect2, parent: Node3D) -> void:
	var at := _foot(rect.get_center())
	var half := rect.size.x * 0.5
	for side: float in [-1.0, 1.0]:
		var pier := at + Vector3(side * (half - 0.27), 0, 0)
		_box(pier, Vector3(0.52, 0.24, 0.99), STONE_SHADOW, 0.10)
		_box(pier + Vector3.UP * 0.20, Vector3(0.42, 1.12, 0.89), STONE_LILAC, 0.10)
		_box(pier + Vector3.UP * 1.23, Vector3(0.55, 0.18, 0.99), PALE, 0.085)
		_banner(pier + Vector3(0, 0.37, 0.49), 0.39, 0.64, WINE)
		_torch(pier + Vector3(-side * 0.29, 0.27, 0.61), 0.90)
		_land.shadow(pier + Vector3(-0.11, 0, -0.27), Vector2(0.81, 0.94), 0.69)
	for row in 2:
		for col in 6:
			_box(at + Vector3((col - 2.5) * 0.55, 0.026, (row - 0.5) * 0.44),
				Vector3(0.52, 0.06, 0.42), PAVING.lightened(0.065 * ((row + col) % 3)), 0.024)
	_finish_batch(parent, "GateMasonry")
	var leaves := Node3D.new()
	leaves.name = "GateLeaves"
	parent.add_child(leaves)
	for side: float in [-1.0, 1.0]:
		var width := half - 0.28
		var door := at + Vector3(side * width * 0.5, 0.05, 0.03)
		for plank in 6:
			var x := (plank - 2.5) * width / 6.0
			_box(door + Vector3(x, 0, 0), Vector3(width / 6.0 - 0.023, 1.01 + 0.15 * (1.0 - absf(x)),
				0.20), OAK.lightened(0.035 * (plank % 3)), 0.047)
		for y: float in [0.24, 0.79]:
			_box(door + Vector3(0, y, 0.105), Vector3(width - 0.05, 0.105, 0.084), WOOD_DARK, 0.026)
		for offset: float in [-0.66, 0.66]:
			_box(door + Vector3(width * offset * 0.5, 0.27, 0.153), Vector3(0.055, 0.06, 0.045), COPPER, 0.016)
	_finish_batch(leaves, "Closed")


func _yard(rect: Rect2, home: bool, warm: bool) -> void:
	var center := rect.get_center()
	var at := _foot(center)
	var footprint := rect.size - Vector2(0.13, 0.13)
	var trim := CLAY_EDGE if warm else SLATE_EDGE
	var flooring := Color("#aa9085") if warm else Color("#8588a3")
	var rear := -(footprint.y * 0.5 - 0.16)
	var flank := footprint.x * 0.5 - 0.16
	_box(at + Vector3.UP * 0.01, Vector3(footprint.x, 0.075, footprint.y), flooring, 0.037)
	_yard_wall(at + Vector3(0, 0, rear), footprint.x, 0.65, 0.0, trim)
	for side: float in [-1.0, 1.0]:
		_yard_wall(at + Vector3(flank * side, 0, 0), footprint.y, 0.56, PI * 0.5, trim)
		_yard_wall(at + Vector3((flank - 0.30) * side, 0, -rear), 0.75, 0.40, 0.0, trim)
		var post := at + Vector3(flank * side, 0, -rear)
		_box(post, Vector3(0.38, 0.67, 0.40), STONE_LILAC, 0.074)
		_box(post + Vector3.UP * 0.63, Vector3(0.41, 0.13, 0.44), trim, 0.039)
	_land.shadow(at + Vector3(0, 0, -0.29), rect.size * 0.64, 0.35)
	if rect.size.x < 4.0:
		_crate(at + Vector3(-0.64, 0.065, rear + 0.45), 0.45, 0.17)
		_table(at + Vector3(0.35, 0.06, 0.05), true)
	elif home:
		_laundry(at + Vector3(-0.68, 0.07, rear + 0.47), trim)
		_table(at + Vector3(1.01, 0.07, rear + 0.54), false)
	else:
		_firepit(at + Vector3(-1.04, 0.07, rear + 0.67), 0.59)
		_crate(at + Vector3(1.04, 0.07, rear + 0.52), 0.55, -0.19)
		_bench(at + Vector3(1.0, 0.07, 0.16), 0.66, -PI * 0.5)


func _yard_wall(at: Vector3, length: float, height: float, yaw: float, trim: Color) -> void:
	_box(at, Vector3(length, 0.20, 0.30), STONE_SHADOW, 0.064, yaw)
	_box(at + Vector3.UP * 0.15, Vector3(length, height - 0.15, 0.25), STONE_LILAC.darkened(0.06), 0.073, yaw)
	_box(at + Vector3.UP * height, Vector3(length, 0.125, 0.32), trim, 0.048, yaw)


func _table(at: Vector3, small: bool) -> void:
	var width := 0.69 if small else 0.82
	for side: float in [-1.0, 1.0]:
		_box(at + Vector3(side * (width * 0.5 - 0.12), 0, 0), Vector3(0.10, 0.47, 0.43), WOOD_DARK, 0.022)
	_box(at + Vector3.UP * 0.42, Vector3(width, 0.115, 0.57), OAK, 0.045)
	_box(at + Vector3(-0.12, 0.53, 0.055), Vector3(0.22, 0.062, 0.19), PALE, 0.023, 0.2)
	_box(at + Vector3(0.19, 0.53, -0.032), Vector3(0.12, 0.14, 0.13), CLAY_EDGE, 0.035)
	if not small:
		_bench(at + Vector3(0, 0, 0.47), 0.58, 0.0)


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
	_box(at, Vector3(span.x - 0.10, 0.28, span.y - 0.08), STONE_SHADOW, 0.12)
	_box(at + Vector3.UP * 0.19, Vector3(span.x - 0.29, 0.69, span.y - 0.20), STONE_LILAC, 0.16)
	_box(at + Vector3.UP * 0.76, Vector3(span.x - 0.08, 0.22, span.y - 0.11), PAVING, 0.10)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			_box(at + Vector3((i - 1) * 1.0, 0.94, side * 0.75),
				Vector3(0.47, 0.25, 0.34), STONE_LILAC, 0.065)
		_box(at + Vector3(side * 1.22, 0.94, 0), Vector3(0.38, 0.24, 0.48), STONE_LILAC, 0.067)
		_box(at + Vector3(side * 0.99, 0.13, 0.85), Vector3(0.30, 0.72, 0.20), PALE, 0.07)
	_banner(at + Vector3(0, 0.09, 0.92), 0.51, 0.63, INDIGO)
	_land.shadow(at + Vector3(0.19, 0, -0.22), Vector2(1.87, 1.36), 0.72)
	return at + Vector3.UP * 0.985


func _keep_court(map: Dictionary) -> void:
	var keep_center := rect_from(map.keep_rect).get_center()
	var main := Rect2()
	for entry: Array in map.wall_rects:
		var block := rect_from(entry)
		if block.get_center().y >= keep_center.y + 2.0 or not rect_from(map.keep_rect).encloses(block):
			continue
		if block.size.x > block.size.y:
			main = block
		else:
			_keep_wing(block)
	var rear := _foot(Vector2(main.get_center().x, main.position.y + 0.48))
	_yard_wall(rear, main.size.x - 0.13, 1.13, 0.0, PALE)
	var return_length := main.end.y - rear.z + 0.17
	for side: float in [-1.0, 1.0]:
		var corner := rear + Vector3(side * (main.size.x * 0.5 - 0.24), 0, return_length * 0.5)
		_yard_wall(corner, return_length, 0.90, PI * 0.5, PALE)
	for i in 6:
		var x := (i - 2.5) * (main.size.x - 0.80) / 5.0
		var pier := rear + Vector3(x, 0, 0.35)
		_box(pier, Vector3(0.57, 0.29, 0.67), STONE_SHADOW, 0.095)
		_box(pier + Vector3.UP * 0.21, Vector3(0.39, 1.35, 0.50), STONE_LILAC, 0.085)
		_box(pier + Vector3.UP * 1.48, Vector3(0.52, 0.18, 0.63), PALE, 0.075)
		if i in [1, 4]:
			_banner(pier + Vector3(0, 0.31, 0.35), 0.48, 0.87, WINE)
		_land.shadow(pier + Vector3(0.17, 0, -0.19), Vector2(0.71, 0.82), 0.63)
	var dais := rear + Vector3(0, 0.045, 1.44)
	_box(dais, Vector3(3.16, 0.13, 1.58), STONE_SHADOW, 0.060)
	_box(dais + Vector3.UP * 0.12, Vector3(2.92, 0.10, 1.43), STONE_LILAC, 0.045)
	_box(dais + Vector3(0, 0.18, -0.32), Vector3(0.78, 0.38, 0.58), WOOD_DARK, 0.06)
	_box(dais + Vector3(0, 0.46, -0.52), Vector3(0.72, 0.66, 0.20), WINE, 0.085)
	_box(dais + Vector3(0, 0.95, -0.50), Vector3(0.62, 0.15, 0.22), COPPER, 0.052)
	for side: float in [-1.0, 1.0]:
		_firepit(dais + Vector3(side * 2.3, 0, 0.45), 0.80)
		_bench(_foot(Vector2(keep_center.x + side * 3.13, keep_center.y + 0.54)) + Vector3.UP * 0.05, 1.15, PI * 0.5)
	var runner := _foot(keep_center + Vector2(0, 0.06)) + Vector3.UP * 0.077
	_box(runner, Vector3(1.85, 0.026, 3.20), WINE.darkened(0.13), 0.009)
	for side: float in [-1.0, 1.0]:
		_box(runner + Vector3(side * 0.79, 0.028, 0), Vector3(0.067, 0.013, 3.04), COPPER, 0.004)
	_box(runner + Vector3.UP * 0.026, Vector3(0.56, 0.021, 0.56), COPPER, 0.007, PI * 0.25)
	_box(runner + Vector3.UP * 0.045, Vector3(0.29, 0.018, 0.29), INDIGO, 0.006, PI * 0.25)


func _keep_wing(rect: Rect2) -> void:
	var at := _foot(rect.get_center())
	_box(at, Vector3(rect.size.x - 0.13, 0.12, rect.size.y - 0.13), PAVING, 0.046)
	_yard_wall(at + Vector3(0, 0, -1.34), rect.size.x, 0.82, 0, STONE_LILAC)
	_yard_wall(at + Vector3(0, 0, 1.19), rect.size.x - 0.16, 0.62, 0, INDIGO.lightened(0.16))
	var sign_x := -1.0 if rect.get_center().x < 32.0 else 1.0
	_yard_wall(at + Vector3(0.72 * sign_x, 0, 0), rect.size.y - 0.16, 0.88, PI * 0.5, PALE)
	var pillar := at + Vector3(0.61 * sign_x, 0, 1.11)
	_box(pillar, Vector3(0.49, 1.14, 0.52), STONE_LILAC, 0.083)
	_box(pillar + Vector3.UP * 1.10, Vector3(0.60, 0.16, 0.63), PALE, 0.043)
	_banner(pillar + Vector3(0, 0.28, 0.27), 0.32, 0.54, INDIGO)
	_crate(at + Vector3(-0.31 * sign_x, 0.10, -0.56), 0.60, sign_x * 0.15)
	_land.shadow(at + Vector3(0.10, 0, -0.22), rect.size * 0.65, 0.51)


func _passage(point: Vector2, inside: bool) -> void:
	var at := _foot(point)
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
	var i := 0
	for tile: Vector3 in [
			Vector3(5, 0.49, 22.8), Vector3(5.5, 0.51, 26.9), Vector3(9.4, 0.57, 19.6),
			Vector3(11.5, 0.44, 20.4), Vector3(12.4, 0.50, 25.8), Vector3(6.1, 0.43, 28.1),
			Vector3(17.3, 0.39, 18.3), Vector3(23.7, 0.51, 15.2), Vector3(25.3, 0.46, 16.2),
			Vector3(43.9, 0.49, 15.7), Vector3(46.2, 0.55, 15.0), Vector3(45.2, 0.46, 25.8),
			Vector3(38.8, 0.45, 12.5), Vector3(25.7, 0.42, 12.5), Vector3(39.2, 0.36, 4.7),
			Vector3(6.0, 0.50, 37.2), Vector3(14.7, 0.44, 36.8), Vector3(18.8, 0.50, 37.9),
			Vector3(21.2, 0.39, 37.4), Vector3(36.9, 0.43, 37.0), Vector3(47.4, 0.44, 37.7),
			Vector3(50.1, 0.48, 39.4)]:
		var at := _foot(Vector2(tile.x, tile.z))
		_tree(at, tile.y, i)
		_rock(at + Vector3(0.62, 0, 0.37), Vector3(0.37, 0.36, 0.27), i, STONE_LILAC.darkened(0.13))
		i += 1
	for point: Vector2 in [Vector2(4.4, 45.2), Vector2(12.1, 45.1), Vector2(32.6, 45.6),
			Vector2(39.8, 44.3), Vector2(48.0, 43.1), Vector2(51.0, 41.5), Vector2(23.8, 34.5),
			Vector2(15.1, 34.6), Vector2(33.6, 31.7), Vector2(43.4, 35.8), Vector2(47.9, 24.5)]:
		var at := _foot(point)
		_rock(at, Vector3(0.46, 0.32, 0.38), i, PAVING)
		_rock(at + Vector3(0.46, 0, 0.25), Vector3(0.25, 0.18, 0.24), i + 1, PALE.darkened(0.16))
		i += 1
	for point: Vector2 in [Vector2(6.0,23.5), Vector2(11.4,26.8), Vector2(5.6,39.0),
			Vector2(13.3,38.2), Vector2(17.1,40.6), Vector2(21.4,38.7), Vector2(34.9,40.0),
			Vector2(42.7,37.1), Vector2(47.8,41.1), Vector2(16.1,22.1), Vector2(22.5,25.7),
			Vector2(35.7,23.5), Vector2(44.7,24.4), Vector2(43.2,16.6), Vector2(36.9,12.65)]:
		_grass_tuft(_foot(point), i)
		i += 1


func _grass_tuft(at: Vector3, seed: int) -> void:
	for i in 5:
		var angle := (i + seed * 0.38) * TAU / 5.0
		var lean := Vector3(cos(angle), 0, sin(angle))
		var tangent := lean.cross(Vector3.UP) * 0.058
		var foot := at + lean * (0.10 + 0.023 * i)
		var tip := foot + lean * 0.13 + Vector3.UP * (0.20 + 0.092 * sin(seed + i * 7.1))
		var tint := Color("#406f69").lerp(Color("#719790"), i * 0.20)
		_mesh.face([foot - tangent, foot + tangent, tip], lean, tint)
		_mesh.face([foot - tangent, foot + tangent, tip], -lean, tint)


func _harbor_quay(map: Dictionary, parent: Node3D) -> void:
	var at := _foot(cell_center(map.port) + Vector2(2.10, 0))
	_box(at + Vector3.DOWN * 0.19, Vector3(3.90, 0.25, 2.66), STONE_SHADOW, 0.11)
	_box(at + Vector3.UP * 0.01, Vector3(3.96, 0.13, 2.53), PAVING, 0.058)
	for side: float in [-1.0, 1.0]:
		for block in 5:
			var cap := at + Vector3((block - 2.0) * 0.75, 0.11, side * 1.12)
			_box(cap, Vector3(0.71, 0.19, 0.30), STONE_LILAC.lightened(0.04 * (block % 3)), 0.045)
		_box(at + Vector3(1.44, 0.12, side * 0.80), Vector3(0.23, 0.39, 0.24), WOOD_DARK, 0.053)
	_torch(at + Vector3(-0.81, 0.11, -0.78), 0.63)
	_crate(at + Vector3(0.08, 0.14, 0.84), 0.43, 0.08)
	_finish_batch(parent, "GarrisonQuay")
	var anchor := cell_center(map.boat) + Vector2(1.16, 0)
	_skiff(anchor, 0.42, INDIGO)
	_finish_batch(parent, "GarrisonSkiff")
	_skiff(anchor + Vector2(1.00, 2.37), -0.32, WINE)
	_finish_batch(parent, "ReserveSkiff")


func _skiff(anchor: Vector2, yaw: float, trim: Color) -> void:
	var at := Vector3(anchor.x, FullLand.WATER_Y - 0.12, anchor.y)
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
