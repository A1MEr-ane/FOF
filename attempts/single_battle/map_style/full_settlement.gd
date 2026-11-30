extends "settlement.gd"

const FullLand := preload("full_land.gd")
const Dressing := preload("full_dressing.gd")
const Occlusion := preload("../camera/building_occlusion.gd")
const WALL_SEGMENT_LENGTH := 6.0

const STONE_LILAC := Color("#a6aac2")
const STONE_SHADOW := Color("#666982")
const COPPER := Color("#c08c62")
const WINE := Color("#984e69")
const INDIGO := Color("#505b91")
const PAVING := Color("#9093a9")

const WATCH_DECK := 0.76
const BRIDGE_DECK := 0.065
const QUAY_DECK := 0.07
const ROOF_CLAY := Color("#c65853")
const ROOF_GOLD := Color("#dda04e")
const ROOF_WINE := Color("#893d57")

var watch_position: Vector3
var _watch_rect: Rect2
var _gate_leaves: Node3D
var _gate_ruins: Node3D
var _breakables := {}
var _boat: Node3D
var _mooring: Vector3
var _material := StandardMaterial3D.new()
var _occluder_material := ShaderMaterial.new()
var _wall_decks: Array[Rect2] = []
var _harbor_deck := Rect2()
var _bridge_deck := Rect2()
var _quay_deck := Rect2()


func install_map(parent: Node3D, map: Dictionary, breakable_walls: Array) -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_occluder_material.shader = Occlusion.SHADER
	_mesh.cool_shade = FullLand.SHADE
	_mesh.moon_white = FullLand.MOON

	var openings: Array = [map.gate_rect, map.weak_rect] + map.gate_towers
	for wall: Dictionary in breakable_walls:
		openings.append(wall.rect)
	var keep := rect_from(map.keep_rect)
	for index in map.wall_rects.size():
		var entry: Array = map.wall_rects[index]
		var rect := rect_from(entry)
		if entry in map.gate_towers:
			continue
		if entry in map.outer_wall_rects:
			_wall_with_openings(parent, rect, openings)
			continue
		elif entry in map.corner_towers:
			_round_tower(rect, 2.15, INDIGO, false)
		elif entry in map.get("inner_wall_rects", []):
			_wall_segments(parent, rect, true)
			continue
		elif keep.encloses(rect):
			if rect.size.x > rect.size.y:
				_roofed_building(rect, ROOF_WINE, true)
			else:
				_roofed_building(rect, ROOF_GOLD)
		elif rect.size == Vector2(3, 2) and rect.position.x < 14.0 and rect.position.y < 30.0:
			_tower(rect, 1.36, INDIGO)
		else:
			var barracks: bool = (entry == map.barracks_rect or entry in map.warehouse_rects) if map.has("barracks_rect") else (
				rect.position.x > 35.0 or rect.position.x < 23.0 and rect.position.y < 22.0)
			_roofed_building(rect, ROOF_GOLD if barracks else ROOF_CLAY)
		var name := "Keep" if keep.encloses(rect) and rect.size.x > rect.size.y else "Structure%d" % index
		_finish_occluder(parent, name)
	if map.has("water_gate"):
		_water_gate(rect_from(map.water_gate))
		_finish_occluder(parent, "WaterGate")

	_watch_rect = rect_from(map.archer_platform)
	watch_position = _watch_platform(_watch_rect)
	if map.has("bridge_rect"):
		_bridge(rect_from(map.bridge_rect))
		_finish_batch(parent, "OpenBattlePositions")
		_harbor_deck = rect_from(map.harbor_tower)
		var tower := _foot(_harbor_deck.get_center())
		var span := _harbor_deck.size
		_box(tower, Vector3(span.x, 1.85, span.y), STONE_SHADOW, 0.14)
		_box(tower + Vector3.UP * 1.72, Vector3(span.x + 0.18, 0.25, span.y + 0.18), STONE_LILAC, 0.09)
		_parapet(tower + Vector3.UP * 1.89, span, true)
		_flag(tower + Vector3.UP * 1.93, 0.75, 1.15, INDIGO)
		_finish_occluder(parent, "HarborTower")
		for entry: Array in map.wall_archer_platforms:
			var deck := rect_from(entry)
			_wall_decks.append(deck)
			var foot := _foot(deck.get_center())
			_box(foot, Vector3(deck.size.x, 1.22, deck.size.y), STONE_SHADOW, 0.11)
			_box(foot + Vector3.UP * 1.20, Vector3(deck.size.x, 0.08, deck.size.y), PAVING, 0.053)
			_finish_occluder(parent, "WallPlatform")
	else:
		_finish_batch(parent, "OpenBattlePositions")
	_keep_court(rect_from(map.keep_courtyard))
	_finish_batch(parent, "KeepCourtyard")

	for wall: Dictionary in breakable_walls:
		_breakable(parent, str(wall.id), rect_from(wall.rect))
	_breakable(parent, "weak_wall", rect_from(map.weak_rect))
	_main_gate(rect_from(map.gate_rect), map.gate_towers, parent)

	_passage(cell_center(map.cave_a), false)
	_passage(cell_center(map.cave_b), true)
	_harbor_quay(map, parent)
	var dressing := Dressing.new(_land, _material)
	dressing.plant(map)
	_add_supplies(dressing, map)
	dressing.install(parent)


func sync(world) -> void:
	_gate_leaves.visible = not world.terrain.gate_open and not world.terrain.gate_broken
	_gate_ruins.visible = world.terrain.gate_broken
	_breakables.weak_wall.visible = not world.terrain.weak_broken
	for id in world.phase_b.walls:
		if _breakables.has(id):
			_breakables[id].visible = not world.phase_b.walls[id].broken
	if world.retreat_started:
		var duration := float(world.params.retreat.boat_sail_seconds)
		var sailing := clampf(world.time - world.boat_depart_at, 0.0, duration)
		_boat.position = _mooring + Vector3(sailing * 2.5, 0, 0)


func deck_lift(point: Vector3) -> float:
	var foot := Vector2(point.x, point.z)
	if _bridge_deck.has_point(foot):
		return BRIDGE_DECK
	if _quay_deck.has_point(foot):
		return QUAY_DECK
	if _harbor_deck.has_point(foot):
		return 1.97
	for deck in _wall_decks:
		if deck.has_point(foot):
			return 1.28
	var rect := _watch_rect
	if point.x < rect.position.x or point.x >= rect.end.x or point.z < rect.position.y or point.z > rect.end.y + 0.76:
		return 0.0
	# Ease the lifted root into each tread from the outer edge.
	var lift := WATCH_DECK * (1.0 - smoothstep(rect.end.y, rect.end.y + 0.08, point.z))
	for step in 4:
		var tread_end := rect.end.y + step * 0.19 - 0.005
		var tread := (WATCH_DECK - (step + 1) * 0.16) * (1.0 - smoothstep(tread_end, tread_end + 0.08, point.z))
		lift = maxf(lift, tread)
	return lift


func _breakable(parent: Node3D, id: String, rect: Rect2) -> void:
	_fortification(rect, true)
	_breakables[id] = _finish_occluder(parent, id)
	_breakables[id].set_meta(Occlusion.DAMAGE_ID, "weak" if id == "weak_wall" else id)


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


func _finish_occluder(parent: Node3D, label: String) -> MeshInstance3D:
	var mesh := _finish_batch(parent, label)
	mesh.material_override = _occluder_material
	mesh.add_to_group(Occlusion.GROUP)
	return mesh


func _wall_with_openings(parent: Node3D, rect: Rect2, openings: Array) -> void:
	var along_x := rect.size.x > rect.size.y
	var axis := 0 if along_x else 1
	var limits: Array[Vector2] = [Vector2(rect.position[axis], rect.end[axis])]
	for entry: Array in openings:
		var gap := rect.intersection(rect_from(entry))
		if not gap.has_area():
			continue
		var remaining: Array[Vector2] = []
		for limit in limits:
			if gap.end[axis] <= limit.x or gap.position[axis] >= limit.y:
				remaining.append(limit)
				continue
			if gap.position[axis] > limit.x:
				remaining.append(Vector2(limit.x, minf(limit.y, gap.position[axis])))
			if gap.end[axis] < limit.y:
				remaining.append(Vector2(maxf(limit.x, gap.end[axis]), limit.y))
		limits = remaining
	for limit in limits:
		var segment := rect
		segment.position[axis] = limit.x
		segment.size[axis] = limit.y - limit.x
		_wall_segments(parent, segment, false)


func _wall_segments(parent: Node3D, rect: Rect2, inner: bool) -> void:
	var axis := 0 if rect.size.x >= rect.size.y else 1
	var count := maxi(1, ceili(rect.size[axis] / WALL_SEGMENT_LENGTH))
	for index in count:
		var segment := rect
		segment.size[axis] = rect.size[axis] / count
		segment.position[axis] += segment.size[axis] * index
		if inner:
			_box(_foot(segment.get_center()), Vector3(segment.size.x, 0.72, segment.size.y), STONE_LILAC, 0.12)
		else:
			_fortification(segment, false)
		_finish_occluder(parent, "WallSegment_%d_%d" % [roundi(segment.position.x), roundi(segment.position.y)])


func _fortification(rect: Rect2, fractured: bool) -> void:
	var along_x := rect.size.x >= rect.size.y
	var length := maxf(rect.size.x, rect.size.y)
	var thickness := minf(rect.size.x, rect.size.y)
	var yaw := 0.0 if along_x else -PI * 0.5
	var at := _foot(rect.get_center())
	var axes := Basis(Vector3.UP, yaw)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(rect.position.x * 139 + rect.position.y * 271) + 111
	var stone := STONE_LILAC.darkened(0.15 if fractured else 0.0)
	_box(at, Vector3(length, 1.27, thickness - 0.14), STONE_SHADOW, 0.074, yaw)
	for row in 3:
		var x := -length * 0.5
		while x < length * 0.5 - 0.025:
			var width := minf(rng.randf_range(0.70, 1.18), length * 0.5 - x)
			if length * 0.5 - x - width < 0.24:
				width = length * 0.5 - x
			var y := row * 0.41 + rng.randf_range(-0.018, 0.018)
			var color := stone.lerp(Color("#c9c1c8"), rng.randf_range(0.02, 0.35))
			_box(at + axes * Vector3(x + width * 0.5, y, rng.randf_range(-0.018, 0.018)),
				Vector3(width - 0.017, rng.randf_range(0.40, 0.43), thickness - (0.02 if row == 0 else 0.04)),
				color, rng.randf_range(0.049, 0.069), yaw)
			x += width
	var count := maxi(1, roundi(length / 0.86))
	var stride := length / count
	for block in count:
		var x := -length * 0.5 + stride * (block + 0.5)
		var worn := fractured and block % 2 == 0
		for side: float in [-1.0, 1.0]:
			var top := stone.lightened(rng.randf_range(0.06, 0.15))
			_box(at + axes * Vector3(x + rng.randf_range(-0.041, 0.041), 1.22, side * (thickness * 0.5 - 0.235)),
				Vector3(stride * 0.70, 0.22 if worn else rng.randf_range(0.35, 0.42), 0.46), top, 0.098, yaw)
		_land.shadow(at + axes * Vector3(x, 0, -0.38), Vector2(0.88, 0.93), 0.64)
	if fractured:
		var outside := 1.0 if along_x else -1.0
		_beam(at + axes * Vector3(-0.14, 0.53, 0.51 * outside),
			at + axes * Vector3(0.10, 0.95, 0.51 * outside), 0.057, MORTAR)


func _round_tower(rect: Rect2, height: float, flag: Color, gate := false) -> void:
	var at := _foot(rect.get_center())
	var radius := rect.size.x * 0.54
	var outline := _outline(16, 1.0, 0.05)
	_form(at, outline, [radius * 0.99, radius * 1.04, radius * 0.94], [0.0, 0.14, 0.38],
		[STONE_SHADOW, STONE_LILAC.darkened(0.13)], STONE_LILAC)
	_form(at + Vector3.UP * 0.22, outline, [radius * 0.91, radius * 0.89],
		[0.0, height - 0.37], [STONE_SHADOW], STONE_SHADOW)
	var rows := roundi((height - 0.38) / 0.38)
	var stride := (height - 0.37) / rows
	for row in rows:
		for k in 10:
			var angle := TAU * (k + (row % 2) * 0.5) / 10.0
			var direction := Vector3(cos(angle), 0, sin(angle))
			var color := STONE_LILAC.lerp(Color("#c9c1cb"), 0.16 + 0.12 * sin(k * 7.2 + row * 4.1))
			_box(at + direction * radius * 0.90 + Vector3.UP * (0.26 + stride * row),
				Vector3(radius * 0.253, stride - 0.009, radius * 0.55), color, 0.058, -angle)
	_form(at + Vector3.UP * (height - 0.18), outline, [radius * 0.98, radius * 1.06, radius * 1.02],
		[0.0, 0.08, 0.21], [STONE_LILAC, STONE_LILAC.lightened(0.11)], Color("#bcbdd0"))
	for k in 9:
		var angle := TAU * (k + 0.3) / 9.0
		var direction := Vector3(cos(angle), 0, sin(angle))
		_box(at + direction * radius * 0.82 + Vector3.UP * height,
			Vector3(0.40, 0.38, 0.45), STONE_LILAC.lightened(0.13), 0.091, -angle)
	_land.shadow(at + Vector3(0.62, 0, -0.43), rect.size * 0.81, 0.77)
	if gate:
		_torch(at + Vector3(-0.025, 0.76, radius * 0.96), 1.0)
	else:
		_flag(at + Vector3(0.13, height, -0.21), 0.71, 0.95, flag)


func _masonry_arch(at: Vector3, axes: Basis, half: float, spring: float, rise: float, depth: float, deck: float) -> void:
	const COURSE := 11
	for i in COURSE:
		var a := PI * i / COURSE + 0.008
		var b := PI * (i + 1) / COURSE - 0.008
		var vertices: Array[Vector3] = []
		for z in [-depth, depth]:
			for point: Vector2 in [Vector2(cos(a), sin(a)), Vector2(cos(b), sin(b))]:
				vertices.append(at + axes * Vector3(point.x * half, spring + point.y * rise, z))
				vertices.append(at + axes * Vector3(point.x * (half + 0.37), spring + point.y * (rise + 0.37), z))
		var color := STONE_LILAC.lerp(Color("#d4c9cb"), 0.31 + 0.19 * sin(i * 6.13))
		_mesh.face([vertices[4], vertices[6], vertices[7], vertices[5]], axes.z, color)
		_mesh.face([vertices[0], vertices[2], vertices[3], vertices[1]], -axes.z, color)
		_mesh.face([vertices[0], vertices[2], vertices[6], vertices[4]], -axes.y, color.darkened(0.15))
		_mesh.face([vertices[1], vertices[3], vertices[7], vertices[5]], axes.y, color.lightened(0.07))
		for j in [1, 5]:
			var left := vertices[j] - axes.z * signf(j - 3) * 0.055
			var right := vertices[j + 2] - axes.z * signf(j - 3) * 0.055
			var top_left := Vector3(left.x, at.y + deck, left.z)
			var top_right := Vector3(right.x, at.y + deck, right.z)
			_mesh.face([left, right, top_right, top_left], axes.z * signf(j - 3), color.darkened(0.08))


func _water_gate(rect: Rect2) -> void:
	var at := _foot(rect.get_center())
	var axes := Basis(Vector3.UP, -PI * 0.5)
	var width := rect.size.y
	_masonry_arch(at, axes, width * 0.50, 0.68, 1.50, 0.56, 2.56)
	_box(at + Vector3.UP * 2.48, Vector3(width + 0.94, 0.27, 1.09), STONE_LILAC, 0.084, -PI * 0.5)
	for i in 8:
		var z := (i - 3.5) * (width + 0.38) / 8.0
		_box(at + Vector3(0.0, 2.71, z), Vector3(0.81, 0.35, 0.50), STONE_LILAC.lightened(0.12), 0.082)
	for side: float in [-1.0, 1.0]:
		_box(at + Vector3(0, -0.27, side * (width * 0.5 + 0.15)),
			Vector3(1.12, 1.08, 0.60), STONE_LILAC, 0.13)


func _main_gate(rect: Rect2, towers: Array, parent: Node3D) -> void:
	var at := _foot(rect.get_center())
	for index in towers.size():
		_round_tower(rect_from(towers[index]), 3.05, WINE, true)
		_finish_occluder(parent, "GateTower%d" % index)
	var half := (rect.size.x - 0.07) * 0.5
	var spring := 1.46
	var rise := 0.99
	_masonry_arch(at, Basis.IDENTITY, half - 0.015, spring, rise, 0.54, 2.88)
	_box(at + Vector3.UP * 2.72, Vector3(5.02, 0.26, 1.06), STONE_LILAC, 0.082)
	for i in 6:
		_box(at + Vector3((i - 2.5) * 0.79, 2.94, 0.05),
			Vector3(0.56, 0.40, 0.83), STONE_LILAC.lightened(0.11), 0.092)
	for side: float in [-1.0, 1.0]:
		_box(at + Vector3(side * 2.09, 0.0, 0), Vector3(0.49, spring, 1.13), STONE_LILAC, 0.097)
		_land.shadow(at + Vector3(side * 1.27, 0, -0.42), Vector2(1.65, 1.38), 0.65)
	var arch := _finish_occluder(parent, "GateMasonry")
	# Leave the path through the open arch outside the occlusion proxies.
	var boxes: Array[AABB] = [AABB(at + Vector3(-2.51, spring + rise * 0.75, -0.58), Vector3(5.02, 1.2, 1.16))]
	for side: float in [-1.0, 1.0]:
		boxes.append(AABB(at + Vector3(side * 2.09 - 0.28, 0, -0.56), Vector3(0.56, spring + rise, 1.12)))
	arch.set_meta(Occlusion.BOXES, boxes)

	for side: float in [-1.0, 1.0]:
		var leaf := at + Vector3(side * half * 0.5, 0.03, 0.18)
		var stride := half / 7.0
		for plank in 7:
			var x := (plank - 3) * stride
			var arch_x := clampf(absf(x + side * half * 0.5) / half, 0, 1)
			var top := spring + rise * sqrt(1.0 - arch_x * arch_x)
			_box(leaf + Vector3(x, 0, 0), Vector3(stride - 0.014, top, 0.29),
				Color("#ae7350").lightened(0.053 * (plank % 3)), 0.036)
		for y: float in [0.46, 1.33]:
			_box(leaf + Vector3(0, y, 0.172), Vector3(half - 0.045, 0.135, 0.10), INK, 0.025)
			for peg: float in [-0.35, 0.35]:
				_box(leaf + Vector3(half * peg, y + 0.047, 0.237), Vector3(0.081, 0.052, 0.052), BRASS, 0.018)
		var latch := leaf + Vector3(-side * half * 0.30, 0.92, 0.184)
		_box(latch, Vector3(0.13, 0.25, 0.085), INK, 0.034)
		_box(latch + Vector3(0, 0.105, 0.056), Vector3(0.094, 0.091, 0.073), BRASS, 0.028)
	_gate_leaves = _finish_occluder(parent, "GateLeaves")
	_gate_leaves.set_meta(Occlusion.DAMAGE_ID, "gate")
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


func _firepit(at: Vector3, scale: float) -> void:
	_form(at, _outline(9, scale, 0.17), [0.42, 0.55, 0.47], [0, 0.12, 0.24],
		[INK, STONE_SHADOW], STONE_LILAC, scale)
	_box(at + Vector3.UP * 0.24 * scale, Vector3(0.64, 0.13, 0.22) * scale, WOOD_DARK, 0.044, 0.46)
	_box(at + Vector3.UP * 0.26 * scale, Vector3(0.59, 0.12, 0.22) * scale, OAK, 0.044, -0.63)
	_form(at + Vector3.UP * (0.34 * scale), _outline(6, scale, 0.17),
		[0.22, 0.30, 0.18, 0.02], [0, 0.18, 0.48, 0.82],
		[Color("#e98058"), LIGHT, FLAME], FLAME, scale, true)
	_box(at + Vector3(-0.06, 0.58, 0.006) * scale, Vector3(0.16, 0.25, 0.16) * scale, FLAME, 0.05, 0.0, true)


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
		_torch(_foot(Vector2(center.x + side * 4.04, rect.end.y - 0.56)) + Vector3.UP * 0.12, 0.72)
		var at := _foot(Vector2(center.x + side * 3.96, center.y + 0.57))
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


func _add_supplies(dressing: Dressing, map: Dictionary) -> void:
	var architecture := _mesh
	_mesh = dressing.palette()
	_crate(Vector3.ZERO, 1.0, 0.0)
	dressing.register("Crate", _mesh)
	_mesh = dressing.palette()
	_barrel(Vector3.ZERO, 1.0)
	dressing.register("Barrel", _mesh)
	_mesh = dressing.palette()
	_firepit(Vector3.ZERO, 1.0)
	dressing.register("Brazier", _mesh)
	_mesh = dressing.palette()
	_bench(Vector3.ZERO, 1.19, 0.0)
	dressing.register("Bench", _mesh)
	_mesh = architecture

	var court := rect_from(map.keep_courtyard)
	for side in [-1.0, 1.0]:
		dressing.place("Bench", court.get_center() + Vector2(side * 3.96, 0.57), 1.0)
	if map.has("dock_rect"):
		var dock := rect_from(map.dock_rect)
		dressing.place("Crate", dock.position + Vector2(1.3, 2.8), 0.64)
		dressing.place("Barrel", dock.end - Vector2(1.2, 2.4), 0.73)
		var brazier := cell_center(map.barracks_anchor) + Vector2(1.5, 0.4)
		dressing.place("Brazier", brazier, 0.71)
		_land.lantern(_foot(brazier), Vector2(1.29, 1.10), 0.85)
		return
	var quay := cell_center(map.port) + Vector2(1.52, 0.84)
	for point in [Vector2(5.7, 39.4), Vector2(19.1, 27.14), Vector2(36.52, 23.47),
			Vector2(41.16, 18.65), Vector2(25.57, 10.3), Vector2(37.2, 12.69), Vector2(34.12, 22.93), quay]:
		dressing.place("Crate", point, 0.48)
		dressing.place("Barrel", point + Vector2(0.43, 0.14), 0.54)
		_land.shadow(_foot(point), Vector2(0.72, 0.54), 0.42)
	for point in [Vector2(5.1, 39.06), Vector2(10.75, 27.9), Vector2(25.94, 22.56),
			Vector2(34.65, 18.65), Vector2(40.12, 18.17),
			Vector2(28.45, 8.60), Vector2(36.55, 8.60)]:
		dressing.place("Brazier", point, 0.71)
		_land.lantern(_foot(point + Vector2(0.03, 0.23)), Vector2(1.29, 1.10), 0.85)


func _harbor_quay(map: Dictionary, parent: Node3D) -> void:
	if map.has("dock_rect"):
		var dock := rect_from(map.dock_rect)
		_quay_deck = dock
		var center := _foot(dock.get_center())
		_box(center + Vector3.DOWN * 0.26, Vector3(dock.size.x, 0.20, dock.size.y), STONE_SHADOW, 0.12)
		for z in int(dock.size.y):
			var row := _foot(Vector2(dock.get_center().x, dock.position.y + z + 0.5))
			_box(row, Vector3(dock.size.x, QUAY_DECK, 0.97), PAVING.darkened(0.10 * absf(sin(z * 1.81))), 0.034)
			if z % 3 == 0:
				_box(row + Vector3.RIGHT * (dock.size.x * 0.5 - 0.18), Vector3(0.23, 0.30, 0.25), WOOD_DARK, 0.045)
		_finish_batch(parent, "GarrisonQuay")
		_skiff(cell_center(map.boat), 0.0, INDIGO)
		_boat = _finish_batch(parent, "GarrisonSkiff")
		_mooring = _boat.position
		return
	var at := _foot(cell_center(map.port) + Vector2(1.47, 0))
	_box(at + Vector3.DOWN * 0.19, Vector3(3.68, 0.25, 2.20), STONE_SHADOW, 0.11)
	_box(at + Vector3.UP * 0.01, Vector3(3.68, 0.13, 2.20), PAVING, 0.058)
	for side: float in [-1.0, 1.0]:
		for block in 5:
			var cap := at + Vector3((block - 2.0) * 0.71, 0.11, side * 0.94)
			_box(cap, Vector3(0.65, 0.19, 0.29), STONE_LILAC.lightened(0.04 * (block % 3)), 0.045)
		_box(at + Vector3(1.44, 0.12, side * 0.80), Vector3(0.23, 0.39, 0.24), WOOD_DARK, 0.053)
	_torch(at + Vector3(-0.81, 0.11, -0.78), 0.63)
	_finish_batch(parent, "GarrisonQuay")
	var anchor := cell_center(map.boat) + Vector2(1.16, 0)
	_skiff(anchor, 0.42, INDIGO)
	_boat = _finish_batch(parent, "GarrisonSkiff")
	_mooring = _boat.position
	_skiff(anchor + Vector2(1.00, 2.37), -0.32, WINE)
	_finish_batch(parent, "ReserveSkiff")

func _bridge(rect: Rect2) -> void:
	_bridge_deck = rect
	var at := _foot(rect.get_center())
	_box(at + Vector3.DOWN * 0.16, Vector3(rect.size.x + 0.28, 0.19, rect.size.y), WOOD_DARK, 0.062)
	for plank in int(rect.size.x * 3):
		var x := rect.position.x + (plank + 0.5) / 3.0
		_box(Vector3(x, at.y, at.z), Vector3(0.31, BRIDGE_DECK, rect.size.y), OAK.lightened(0.08 * sin(plank * 1.62)), 0.038)
	for side: float in [-1.0, 1.0]:
		var edge := at + Vector3(0, 0.38, side * (rect.size.y * 0.5 - 0.10))
		_box(edge, Vector3(rect.size.x, 0.12, 0.13), WOOD_DARK, 0.038)
		for x: float in [-0.39, 0.0, 0.39]:
			_box(edge + Vector3(x * rect.size.x, -0.35, 0), Vector3(0.17, 0.51, 0.19), OAK, 0.052)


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
