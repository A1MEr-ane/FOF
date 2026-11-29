extends RefCounted

const Land := preload("land.gd")
const Palette := preload("mesh_palette.gd")
const STONE := Color("#a4a8ad")
const PALE := Color("#c6b9aa")
const SLATE := Color("#3e6182")
const SLATE_EDGE := Color("#64869e")
const CLAY := Color("#a15449")
const CLAY_EDGE := Color("#c4795f")
const MORTAR := Color("#474559")
const INK := Color("#3e354a")
const OAK := Color("#865c51")
const WOOD_DARK := Color("#584457")
const LIGHT := Color("#ffc06b")
const FLAME := Color("#ffdea3")
const BRASS := Color("#d1a174")
const DYE := Color("#9e4d56")

var _land: Land
var _mesh := Palette.new()


func _init(land: Land) -> void:
	_land = land


func install(parent: Node3D) -> void:
	var gate := Vector3(-3.4, Land.STEP, 2.08)
	_gate(gate)
	_wall(Vector3(-8.86, Land.STEP, 2.12), 4.18, 0.0)
	_wall(Vector3(2.54, Land.STEP, 2.12), 4.55, 0.0)
	_wall(Vector3(4.85, Land.STEP, 1.08), 2.8, -PI * 0.5)
	_bell_tower(Vector3(-11.75, Land.STEP, 1.10))
	_house(Vector3(-10.30, Land.STEP, -4.11), 0.13, false)
	_house(Vector3(1.55, Land.STEP, -5.35), -0.18, true)
	_watch(Vector3(7.62, Land.STEP * 2, -8.03))
	_dock(Vector3(-11.8, 0.0, 8.72))
	_scenery()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	Land.add_mesh(parent, "Stonework, Timber and Foliage", _mesh.surface(material))


func _gate(at: Vector3) -> void:
	var stone := STONE.lightened(0.04)
	for sign_x: float in [-1.0, 1.0]:
		var pier := at + Vector3(sign_x * 2.84, 0, 0)
		_box(pier, Vector3(1.63, 0.46, 2.02), STONE.darkened(0.27), 0.16)
		_box(pier + Vector3.UP * 0.36, Vector3(1.34, 4.05, 1.78), stone, 0.16)
		for step: float in [0.65, 1.73, 2.89, 4.08]:
			_box(pier + Vector3(0.0, step, 0.91), Vector3(1.24, 0.20, 0.27), PALE, 0.064)
		_box(pier + Vector3(0.0, 0.23, 0.98), Vector3(0.89, 1.45, 0.38), stone.darkened(0.11), 0.10)
		_box(pier + Vector3(0.0, 5.16, 0.04), Vector3(1.50, 0.69, 1.74), stone, 0.16)
		_box(pier + Vector3(0.0, 5.78, 0.04), Vector3(1.60, 0.24, 1.83), PALE, 0.09)
		_banner(pier + Vector3(sign_x * 0.18, 2.02, 1.075), 0.94, 1.51, DYE)
		_torch(pier + Vector3(sign_x * 0.41, 1.67, 1.32), 0.82)
		# Two oak leaves sit open along the passage.
		var hinge := at + Vector3(sign_x * 2.10, 0.14, 0.44)
		var yaw := sign_x * -0.17
		_box(hinge + Vector3(0, 0, -0.61), Vector3(0.23, 2.52, 1.80), WOOD_DARK, 0.093, yaw)
		for rail: float in [0.39, 1.48, 2.18]:
			_box(hinge + Vector3(-sign_x * 0.012, rail, -0.60), Vector3(0.31, 0.15, 1.68), OAK, 0.043, yaw)
	_box(at + Vector3(0.0, 4.63, 0.0), Vector3(6.2, 0.58, 1.68), stone, 0.15)
	_box(at + Vector3(0.0, 5.08, 0.0), Vector3(7.30, 0.16, 1.99), INK, 0.052)
	_box(at + Vector3(0.0, 5.21, 0.0), Vector3(7.20, 0.28, 2.08), PALE, 0.085)
	_arch(at, 2.66, 2.15, 2.56, -0.88, 0.99, MORTAR)
	_arch(at, 2.66, 2.19, 2.71, 0.88, 1.13, PALE)
	_box(at + Vector3(0.0, 4.76, 1.17), Vector3(0.54, 0.69, 0.29), PALE.lightened(0.10), 0.10)
	_box(at + Vector3(0.0, 5.47, -0.07), Vector3(2.05, 0.34, 1.02), SLATE, 0.12)
	_shield(at + Vector3(0.0, 5.45, 0.68))
	_land.shadow(at + Vector3(0.3, 0, -0.2), Vector2(4.15, 1.70), 0.52)
	for x: float in [-2.68, 2.68]:
		_land.shadow(at + Vector3(x, 0, -1.05), Vector2(1.26, 2.85), 0.69)
	_pavers(at + Vector3(0.0, 0.028, 0.86), 3.8, 1.30)


func _arch(at: Vector3, spring: float, inner: float, outer: float, back: float, front: float,
		pigment: Color) -> void:
	const STONES := 9
	for index in STONES:
		var start := PI * index / STONES + 0.007
		var end := PI * (index + 1) / STONES - 0.007
		var rings: Array[Vector3] = []
		for depth: float in [back, front, front + 0.08]:
			var bevel := 0.072 if depth > front else 0.0
			var p := at + Vector3(0, spring, depth)
			rings.append(p + Vector3(cos(start), sin(start), 0) * (inner + bevel))
			rings.append(p + Vector3(cos(end), sin(end), 0) * (inner + bevel))
			rings.append(p + Vector3(cos(end), sin(end), 0) * (outer - bevel))
			rings.append(p + Vector3(cos(start), sin(start), 0) * (outer - bevel))
		var color := pigment.lerp(STONE, 0.16 * (index % 3))
		_mesh.face([rings[8], rings[9], rings[10], rings[11]], Vector3.BACK, color)
		_mesh.face([rings[3], rings[2], rings[1], rings[0]], Vector3.FORWARD, color)
		for edge in 4:
			var next := (edge + 1) % 4
			var middle := (start + end) * 0.5
			var radial := Vector3(cos(middle), sin(middle), 0)
			var normal: Vector3 = [-radial, Vector3(-sin(end), cos(end), 0),
				radial, Vector3(sin(start), -cos(start), 0)][edge]
			_mesh.face([rings[edge], rings[next], rings[next + 4], rings[edge + 4]], normal, color)
			_mesh.face([rings[edge + 4], rings[next + 4], rings[next + 8], rings[edge + 8]],
				normal + Vector3.BACK, color.lightened(0.09))


func _wall(at: Vector3, length: float, yaw: float) -> void:
	var axes := Basis(Vector3.UP, yaw)
	_box(at, Vector3(length + 0.19, 0.42, 1.50), STONE.darkened(0.20), 0.12, yaw)
	_box(at + Vector3.UP * 0.37, Vector3(length, 1.85, 1.22), STONE, 0.20, yaw)
	_box(at + Vector3.UP * 2.12, Vector3(length + 0.09, 0.16, 1.35), MORTAR, 0.052, yaw)
	_box(at + Vector3.UP * 2.23, Vector3(length + 0.20, 0.32, 1.53), PALE, 0.10, yaw)
	var teeth := maxi(2, roundi(length / 1.2))
	for index in teeth:
		var x := (index + 0.5) * length / teeth - length * 0.5
		_box(at + axes * Vector3(x, 2.49, 0.29), Vector3(0.84, 0.58, 0.76), STONE, 0.10, yaw)
	_box(at + axes * Vector3(length * 0.19, 0.53, 0.59), Vector3(0.76, 0.22, 0.11), PALE, 0.046, yaw)
	_box(at + axes * Vector3(-length * 0.19, 1.35, 0.59), Vector3(1.22, 0.21, 0.11), PALE, 0.046, yaw)
	_land.shadow(at + Vector3(0.28, 0.0, -0.42),
		Vector2(1.2, length * 0.65) if yaw != 0.0 else Vector2(length * 0.64, 1.37), 0.74)


func _bell_tower(at: Vector3) -> void:
	var octagon := _outline(8, 1.0, PI / 8.0)
	_form(at, octagon, [1.71, 1.73, 1.57, 1.43, 1.52, 1.70],
		[0.0, 0.52, 0.70, 4.87, 4.99, 5.37],
		[STONE.darkened(0.18), PALE, STONE, MORTAR, PALE], PALE)
	_form(at, octagon, [1.68, 1.84, 1.82, 1.44, 0.56, 0.21],
		[5.32, 5.49, 5.77, 6.10, 7.20, 7.42],
		[INK, SLATE_EDGE, SLATE, SLATE, SLATE_EDGE], SLATE_EDGE)
	_box(at + Vector3.UP * 7.39, Vector3(0.31, 0.52, 0.31), BRASS, 0.095)
	_window(at, Vector3(0, 3.19, 1.37), 0.51, 1.09, 0.0)
	_window(at, Vector3(1.25, 3.19, 0.53), 0.43, 0.91, PI / 4.0)
	_box(at + Vector3(0, 0.19, 1.51), Vector3(0.98, 1.79, 0.19), MORTAR, 0.115)
	_box(at + Vector3(0, 0.26, 1.65), Vector3(0.70, 1.49, 0.16), WOOD_DARK, 0.078)
	_banner(at + Vector3(0.0, 1.90, 1.47), 0.76, 1.21, SLATE)
	_land.shadow(at + Vector3(0.79, 0, -0.66), Vector2(2.74, 2.64), 0.79)


func _house(at: Vector3, yaw: float, blue: bool) -> void:
	var axes := Basis(Vector3.UP, yaw)
	var width := 3.50 if blue else 3.96
	var depth := 2.94 if blue else 3.37
	var trim := SLATE_EDGE if blue else CLAY_EDGE
	var tile := SLATE if blue else CLAY
	var plaster := Color("#aeb5b1") if blue else Color("#cbb697")
	_box(at, Vector3(width + 0.13, 0.41, depth + 0.14), STONE.darkened(0.21), 0.15, yaw)
	_box(at + Vector3.UP * 0.37, Vector3(width, 2.15, depth), plaster, 0.18, yaw)
	_box(at + Vector3.UP * 2.42, Vector3(width + 0.19, 0.16, depth + 0.22), INK, 0.052, yaw)
	for sign_x: float in [-1.0, 1.0]:
		var post := Vector3(sign_x * (width * 0.5 - 0.18), 0.34, depth * 0.5 + 0.015)
		_box(at + axes * post, Vector3(0.23, 2.15, 0.21), WOOD_DARK, 0.040, yaw)
	var rise := 1.26 if blue else 1.47
	var eave := width * 0.5 + 0.35
	_gable(at, axes, eave, depth, rise, plaster, tile, trim)
	_box(at + axes * Vector3(-0.68, 0.38, depth * 0.5 + 0.07), Vector3(0.94, 1.58, 0.25),
		WOOD_DARK, 0.08, yaw)
	_box(at + axes * Vector3(-0.68, 0.47, depth * 0.5 + 0.22), Vector3(0.71, 1.37, 0.13),
		OAK, 0.081, yaw)
	_box(at + axes * Vector3(-0.48, 1.11, depth * 0.5 + 0.33), Vector3(0.12, 0.13, 0.08),
		BRASS, 0.039, yaw)
	_window(at, Vector3(0.77, 1.24, depth * 0.5 + 0.05), 0.84, 0.75, yaw)
	_window(at, Vector3(width * 0.5 + 0.02, 1.19, 0.17), 0.60, 0.74, yaw, PI * 0.5)
	_window(at, Vector3(0, 2.61, depth * 0.5 + 0.08), 0.48, 0.47, yaw)
	_box(at + axes * Vector3(-0.70, 0.06, depth * 0.5 + 0.23), Vector3(1.13, 0.19, 0.55),
		PALE, 0.076, yaw)
	_box(at + axes * Vector3(eave * 0.47, 3.08, -depth * 0.23), Vector3(0.76, 1.39, 0.69),
		STONE, 0.13, yaw)
	_box(at + axes * Vector3(eave * 0.47, 4.37, -depth * 0.23), Vector3(0.88, 0.24, 0.81),
		PALE, 0.084, yaw)
	_land.shadow(at + Vector3(0.58, 0, -0.44), Vector2(width * 0.89, depth * 0.86), 0.76)
	_land.lantern(at + axes * Vector3(0.80, 0, depth * 0.5 + 0.94), Vector2(1.55, 1.12), 0.24)


func _gable(at: Vector3, axes: Basis, eave: float, depth: float, rise: float,
		plaster: Color, tile: Color, trim: Color) -> void:
	var wall := eave - 0.35
	var attic := at + Vector3.UP * 2.51
	for side: float in [-1.0, 1.0]:
		var face_z := side * depth * 0.5
		var siding: Array[Vector3] = []
		for point: Vector3 in [Vector3(-wall, 0, face_z), Vector3(wall, 0, face_z),
				Vector3(0, rise - 0.13, face_z)]:
			siding.append(attic + axes * point)
		_mesh.face(siding, axes.z * side, plaster.darkened(0.11))
		var inclination := atan(rise / eave) * -side
		var tilt := axes.rotated(axes.z, inclination)
		var slope := sqrt(rise * rise + eave * eave)
		var mid := attic + axes * Vector3(side * eave * 0.5, rise * 0.5, 0)
		_mesh.bevel(mid, Vector3(slope + 0.15, 0.27, depth + 0.65), INK, 0.12, tilt)
		_mesh.bevel(mid + tilt.y * 0.13, Vector3(slope + 0.095, 0.42, depth + 0.56),
			tile, 0.156, tilt)
		for row in [0.24, 0.58, 0.89]:
			var lap := attic + axes * Vector3(side * eave * row, rise * (1.0 - row), 0)
			_mesh.bevel(lap + tilt.y * 0.49, Vector3(0.22, 0.092, depth + 0.45),
				tile.lerp(trim, row * 0.46), 0.040, tilt)
	_mesh.bevel(attic + Vector3.UP * (rise + 0.36), Vector3(0.44, 0.28, depth + 0.72), trim, 0.11, axes)


func _watch(at: Vector3) -> void:
	_box(at, Vector3(3.55, 0.49, 3.05), STONE.darkened(0.20), 0.19)
	_box(at + Vector3.UP * 0.40, Vector3(2.96, 2.63, 2.51), STONE, 0.20)
	_box(at + Vector3.UP * 2.80, Vector3(3.18, 0.25, 2.76), PALE, 0.10)
	_box(at + Vector3.UP * 3.00, Vector3(3.98, 0.21, 3.55), INK, 0.081)
	_box(at + Vector3.UP * 3.17, Vector3(4.12, 0.38, 3.65), OAK, 0.123)
	for x: float in [-1.57, 1.57]:
		for z: float in [-1.30, 1.30]:
			_box(at + Vector3(x, 3.44, z), Vector3(0.34, 2.15, 0.35), WOOD_DARK, 0.093)
			_box(at + Vector3(x, 3.70, z), Vector3(0.43, 0.13, 0.43), BRASS, 0.059)
	_box(at + Vector3(0, 3.80, 1.51), Vector3(3.72, 0.29, 0.23), OAK, 0.09)
	for x: float in [-1.91, 1.91]:
		_box(at + Vector3(x, 3.80, 0), Vector3(0.21, 0.29, 2.90), OAK, 0.078)
	for x: float in [-1.58, -0.79, 0.0, 0.79, 1.58]:
		_box(at + Vector3(x, 3.48, 1.47), Vector3(0.17, 0.53, 0.19), WOOD_DARK, 0.055)
	var roof := Palette._corners(Vector2(2.26, 1.93), 0.36)
	_form(at, roof, [0.95, 1.0, 0.96, 0.80, 0.35, 0.26],
		[5.06, 5.27, 5.51, 5.72, 6.43, 6.51],
		[INK, SLATE_EDGE, SLATE, SLATE, SLATE_EDGE], SLATE_EDGE)
	_box(at + Vector3(0.38, 6.51, 0), Vector3(0.13, 1.12, 0.13), OAK, 0.045)
	_flag(at + Vector3(0.44, 7.18, 0.01), 1.26, 0.70, DYE)
	_box(at + Vector3(0.47, 0.25, 1.24), Vector3(0.77, 1.44, 0.18), WOOD_DARK, 0.09)
	_window(at, Vector3(-0.66, 1.15, 1.28), 0.43, 0.98, 0.0)
	_torch(at + Vector3(1.53, 1.40, 1.38), 0.55)
	_banner(at + Vector3(0.0, 2.13, 1.67), 1.14, 1.39, SLATE)
	_land.shadow(at + Vector3(0.72, 0.0, -0.47), Vector2(2.7, 2.43), 0.83)


func _window(at: Vector3, center: Vector3, width: float, height: float, yaw: float,
		facing := 0.0) -> void:
	var axes := Basis(Vector3.UP, yaw)
	var face_yaw := yaw + facing
	var forward := Basis(Vector3.UP, face_yaw).z
	var frame := at + axes * center
	_box(frame, Vector3(width + 0.26, height + 0.24, 0.17), WOOD_DARK, 0.095, face_yaw)
	_box(frame + Vector3.UP * 0.10 + forward * 0.092, Vector3(width, height, 0.09), LIGHT, 0.081, face_yaw, true)
	_box(frame + Vector3.UP * 0.16 + forward * 0.125, Vector3(width * 0.62, height * 0.44, 0.072),
		FLAME, 0.075, face_yaw, true)
	_box(frame + Vector3.UP * 0.085 + forward * 0.177, Vector3(0.105, height + 0.02, 0.08),
		OAK, 0.032, face_yaw)
	_box(frame + forward * 0.076 - Vector3.UP * 0.052, Vector3(width + 0.38, 0.14, 0.33),
		PALE, 0.050, face_yaw)


func _banner(at: Vector3, width: float, height: float, color: Color) -> void:
	_box(at + Vector3(0, height, -0.03), Vector3(width + 0.27, 0.12, 0.16), BRASS, 0.041)
	for sign_x: float in [-1.0, 1.0]:
		var top := at + Vector3(width * sign_x * 0.5, height, 0.01)
		var hem := at + Vector3(width * sign_x * 0.5, height * 0.17, 0.12)
		var hem_tip := at + Vector3(0.0, 0.02, 0.18)
		var ridge := at + Vector3(0.0, height, 0.095)
		var out := Vector3.BACK + Vector3(sign_x * 0.24, 0, 0)
		_mesh.face([top, hem, hem_tip, ridge], out, color.lerp(PALE, 0.10 if sign_x < 0.0 else 0.0))
	_mesh.face([at + Vector3(0.0, height * 0.75, 0.153), at + Vector3(width * 0.26, height * 0.55, 0.20),
		at + Vector3(0.0, height * 0.32, 0.166), at + Vector3(-width * 0.26, height * 0.55, 0.20)],
		Vector3.BACK, BRASS)


func _flag(at: Vector3, length: float, height: float, color: Color) -> void:
	var top := at + Vector3.UP * height * 0.42
	var base := at - Vector3.UP * height * 0.52
	var shoulder := top + Vector3(length * 0.47, -0.095, 0.12)
	var lower := base + Vector3(length * 0.43, -0.16, 0.12)
	var tip := at + Vector3(length, -0.08, 0.07)
	for side: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
		_mesh.face([top, shoulder, lower, base], side, color)
		_mesh.face([shoulder, tip, lower], side, color.lightened(0.09))


func _shield(at: Vector3) -> void:
	_mesh.bevel(at, Vector3(1.04, 0.61, 0.23), BRASS, 0.11)
	_mesh.bevel(at + Vector3(0.0, 0.09, 0.13), Vector3(0.79, 0.46, 0.18), SLATE, 0.08)
	_mesh.face([at + Vector3(-0.25, 0.33, 0.226), at + Vector3(0, 0.34, 0.23),
		at + Vector3(0.22, 0.43, 0.226), at + Vector3(0.10, 0.21, 0.226),
		at + Vector3(-0.11, 0.20, 0.226)], Vector3.BACK, BRASS)


func _torch(at: Vector3, strength: float) -> void:
	_box(at - Vector3.BACK * 0.19, Vector3(0.22, 0.67, 0.19), WOOD_DARK, 0.066)
	_box(at + Vector3.UP * 0.35, Vector3(0.30, 0.15, 0.45), BRASS, 0.052)
	_box(at + Vector3.UP * 0.52, Vector3(0.36, 0.23, 0.33), INK, 0.076)
	var flame := _outline(6, 1.0, 0.0)
	var start := at + Vector3.UP * 0.69
	_form(start, flame, [0.11, 0.20, 0.14, 0.039], [0.0, 0.14, 0.34, 0.58],
		[Color("#ed7849"), LIGHT, FLAME], FLAME, true)
	var foot := Vector3(at.x + 0.20, _land.height_at(Vector2(at.x, at.z)), at.z + 0.50)
	_land.lantern(foot, Vector2(1.83, 1.54), strength)


func _dock(at: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		_box(at + Vector3(side * 1.11, -0.10, 2.80), Vector3(0.29, 0.41, 6.52), WOOD_DARK, 0.084)
	for index in 13:
		var z := 0.46 * index
		var board := OAK.lerp(BRASS, 0.15 + 0.12 * cos(index * 2.5))
		_box(at + Vector3(0.043 * sin(index), 0.19, z), Vector3(2.66, 0.23, 0.47), board, 0.062)
		if index % 2 == 0:
			for x: float in [-1.02, 1.02]:
				_box(at + Vector3(x, 0.402, z), Vector3(0.12, 0.042, 0.14), WOOD_DARK, 0.023)
	for z: float in [0.20, 2.28, 4.61, 5.60]:
		for x: float in [-1.21, 1.21]:
			_post(at + Vector3(x, -1.24, z), 2.34 if z != 4.61 else 2.05, 0.32)
	_box(at + Vector3(0.17, -0.01, -0.78), Vector3(2.33, 0.20, 1.76), OAK, 0.106)
	_box(at + Vector3(-1.20, 0.99, 2.28), Vector3(0.32, 0.37, 0.32), LIGHT, 0.08, 0.0, true)
	_box(at + Vector3(-1.20, 1.31, 2.28), Vector3(0.45, 0.19, 0.45), INK, 0.075)
	_barrel(at + Vector3(0.70, 0.42, 1.64), 0.88)
	_crate(at + Vector3(-0.65, 0.43, 4.33), 0.76, 0.17)
	_land.shadow(at + Vector3(0.36, 0.0, -0.44), Vector2(1.83, 1.45), 0.66)
	_land.lantern(at + Vector3(-1.18, 0.0, 0.25), Vector2(2.15, 2.04), 0.33)


func _post(at: Vector3, height: float, width: float) -> void:
	_box(at, Vector3(width, height, width), OAK, 0.075)
	_box(at + Vector3.UP * (height - 0.26), Vector3(width + 0.08, 0.13, width + 0.08),
		BRASS.darkened(0.13), 0.052)
	_box(at + Vector3.UP * (height - 0.062), Vector3(width + 0.075, 0.11, width + 0.075),
		BRASS, 0.053)


func _pavers(at: Vector3, width: float, depth: float) -> void:
	for row in 3:
		for column in 4:
			var offset := Vector3((column - 1.5) * width / 4.0 + 0.08 * (row % 2),
				0, (row - 1.0) * depth / 3.0)
			var color := STONE.lerp(PALE, 0.14 * ((column + 2 * row) % 4))
			_box(at + offset, Vector3(width / 4.0 - 0.064, 0.085, depth / 3.0 - 0.05),
				color, 0.048, 0.028 * sin(column + row))


func _barrel(at: Vector3, scale: float) -> void:
	var round := _outline(9, scale, 0.11)
	_form(at, round, [0.31, 0.39, 0.42, 0.39, 0.32], [0, 0.11, 0.48, 0.80, 0.87],
		[WOOD_DARK, OAK, OAK.lightened(0.10), BRASS.darkened(0.18)], OAK.lightened(0.21), scale)
	for high: float in [0.20, 0.66]:
		_form(at + Vector3.UP * high * scale, round, [0.415, 0.435, 0.416], [0.0, 0.046, 0.105],
			[INK, MORTAR], MORTAR, scale)


func _crate(at: Vector3, scale: float, yaw: float) -> void:
	var axes := Basis(Vector3.UP, yaw)
	_box(at, Vector3(1.0, 0.77, 0.89) * scale, WOOD_DARK, 0.09 * scale, yaw)
	_box(at + axes * Vector3(0, 0.10, 0.435) * scale, Vector3(0.86, 0.58, 0.12) * scale, OAK, 0.06, yaw)
	_beam(at + axes * Vector3(-0.35, 0.17, 0.51) * scale,
		at + axes * Vector3(0.35, 0.65, 0.51) * scale, 0.116 * scale, BRASS)


func _fence(a: Vector3, b: Vector3, segments: int) -> void:
	for index in range(segments + 1):
		var point := a.lerp(b, index / float(segments))
		_post(point, 0.85, 0.21)
		if index == segments:
			continue
		var next := a.lerp(b, (index + 1) / float(segments))
		_beam(point + Vector3.UP * 0.28, next + Vector3.UP * 0.32, 0.14, WOOD_DARK)
		_beam(point + Vector3.UP * 0.57, next + Vector3.UP * 0.64, 0.18, OAK)


func _tree(at: Vector3, scale: float, seed: int) -> void:
	var axes := Basis(Vector3.UP, seed * 0.72)
	var split := at + axes * Vector3(-0.26, 1.91, -0.09) * scale
	_beam(at + Vector3.UP * 0.09, split, 0.43 * scale, OAK)
	_beam(at + Vector3.UP * 0.81 * scale, at + axes * Vector3(0.79, 1.92, -0.50) * scale,
		0.29 * scale, WOOD_DARK)
	_crown(split - Vector3.UP * 0.28 * scale, Vector3(1.36, 2.48, 1.16) * scale, Color("#367e6d"), seed)
	_crown(at + axes * Vector3(0.80, 1.39, -0.37) * scale, Vector3(0.97, 1.79, 0.96) * scale,
		Color("#519575"), seed + 2)
	_crown(at + axes * Vector3(-0.96, 1.27, 0.21) * scale, Vector3(0.94, 1.54, 0.83) * scale,
		Color("#42886f"), seed + 4)
	_land.shadow(at + Vector3(0.69 * scale, 0, -0.51 * scale), Vector2(1.93, 1.41) * scale, 0.65)


func _crown(at: Vector3, size: Vector3, color: Color, seed: int) -> void:
	var footprint := _outline(7, 1.0, seed * 0.59)
	var squashed := PackedVector2Array()
	for point in footprint:
		squashed.append(point * Vector2(size.x, size.z))
	_form(at, squashed, [0.46, 0.93, 1.0, 0.72, 0.28], [0.0, 0.24, 0.55, 0.85, 1.0],
		[color.darkened(0.22), color, color.lightened(0.04), color.lightened(0.15)],
		color.lightened(0.19), size.y)


func _rock(at: Vector3, size: Vector3, seed: int, color := Color("#8b929d")) -> void:
	var footprint := _outline(6, 1.0, seed * 0.59)
	var stretched := PackedVector2Array()
	for point in footprint:
		stretched.append(point * Vector2(size.x, size.z))
	_form(at, stretched, [0.72, 1.0, 0.91, 0.53], [0.0, 0.27, 0.71, 1.0],
		[color.darkened(0.18), color, color.lightened(0.11)], color.lightened(0.15), size.y)
	_land.shadow(at + Vector3(0.15, 0, -0.09), Vector2(size.x, size.z) * 1.24, 0.47)


func _scenery() -> void:
	for placement: Vector4 in [
			Vector4(-15.6, 0, 2.3, 0.93), Vector4(-13.9, 0, 5.0, 0.86),
			Vector4(11.2, 0, 7.0, 0.87), Vector4(13.1, 0, 5.0, 0.67),
			Vector4(-12.11, Land.STEP, -6.95, 1.10), Vector4(-7.7, Land.STEP, -9.4, 0.82),
			Vector4(-13.64, Land.STEP, -4.98, 0.73), Vector4(-0.2, Land.STEP, -8.25, 0.83),
			Vector4(3.8, Land.STEP * 2, -8.66, 0.80), Vector4(12.52, Land.STEP * 2, -8.39, 0.70),
		]:
		_tree(Vector3(placement.x, placement.y, placement.z), placement.w, roundi(placement.x * 2))
	_fence(Vector3(-5.75, Land.STEP, -6.0), Vector3(-7.2, Land.STEP, -7.64), 2)
	_fence(Vector3(0.52, Land.STEP, -2.4), Vector3(3.32, Land.STEP, -2.1), 2)
	_fence(Vector3(7.1, 0, 9.42), Vector3(4.75, 0, 10.24), 2)
	_fence(Vector3(11.0, Land.STEP * 2, -10.43), Vector3(12.76, Land.STEP * 2, -9.82), 2)
	_barrel(Vector3(-7.33, Land.STEP, -2.77), 0.89)
	_barrel(Vector3(-7.47, Land.STEP, -3.56), 0.72)
	_crate(Vector3(3.78, Land.STEP, -3.42), 0.78, -0.18)
	_barrel(Vector3(4.33, Land.STEP, 1.20), 0.77)
	_barrel(Vector3(8.85, Land.STEP * 2, -7.20), 0.73)
	for stone: Vector3 in [
			Vector3(-5.19, 0.03, -5.55), Vector3(-5.38, 0.028, -5.13), Vector3(-4.97, 0.025, -5.06),
			Vector3(-1.85, 0.02, -7.50), Vector3(-2.20, 0.025, -7.81), Vector3(-2.86, 0.02, -8.43),
			Vector3(8.85, 3.08, -7.92), Vector3(9.32, 3.08, -7.66),
		]:
		_box(stone + Vector3.UP * Land.STEP, Vector3(0.48, 0.075, 0.31),
			PALE.lerp(STONE, 0.30), 0.052, stone.x * 0.34)
	_rock(Vector3(-8.32, 0.0, 6.32), Vector3(0.94, 0.74, 0.60), 4)
	_rock(Vector3(-9.49, 0.0, 5.73), Vector3(1.17, 1.15, 0.57), 2)
	_rock(Vector3(0.91, 0.0, 6.99), Vector3(0.69, 0.56, 0.49), 3)
	_rock(Vector3(1.18, 0.0, 5.39), Vector3(0.94, 1.65, 0.62), 4, Color("#777c8f"))
	_rock(Vector3(4.34, 0.0, 4.94), Vector3(1.11, 1.31, 0.62), 3, Color("#747f90"))
	_rock(Vector3(13.58, 0.0, 4.65), Vector3(0.83, 1.44, 0.61), 1, Color("#7d8494"))
	_rock(Vector3(14.0, 0.0, 7.40), Vector3(0.83, 0.62, 0.55), 5)
	_rock(Vector3(-15.63, 0.0, -3.71), Vector3(1.08, 0.89, 0.60), 3)
	_rock(Vector3(8.21, Land.STEP, -1.52), Vector3(0.48, 0.53, 0.42), 5)
	for index in 3:
		# Warm, projecting handholds sit on one short, otherwise closed rock face.
		var perch := Vector3(5.82 + index * 0.34, Land.STEP + 0.34 + index * 0.83,
			-3.24 + 0.055 * index)
		_rock(perch, Vector3(0.88 - index * 0.09, 0.37, 0.59), index + 3, Color("#a69c98"))
	_rock(Vector3(4.71, Land.STEP, -2.77), Vector3(0.93, 0.51, 0.73), 1, Color("#9b9b9b"))
	_rock(Vector3(5.77, Land.STEP * 2, -4.24), Vector3(0.50, 0.31, 0.37), 3, Color("#a69c98"))
	var shrubs := [
		Vector2(-15.8, 6.0), Vector2(-14.6, 4.48), Vector2(-16.8, 0.19), Vector2(-14.9, -7.16),
		Vector2(-8.74, 6.64), Vector2(-7.49, 10.20), Vector2(-0.94, 10.71), Vector2(3.14, 9.89),
		Vector2(7.96, 8.9), Vector2(9.55, 5.7), Vector2(13.4, 6.4), Vector2(-12.5, -9.0),
		Vector2(-7.26, -6.22), Vector2(3.8, 3.26), Vector2(5.51, 2.88), Vector2(7.53, -1.77),
		Vector2(12.68, -5.72), Vector2(5.04, -4.7), Vector2(5.51, -9.5), Vector2(10.56, -9.72),
	]
	for index in shrubs.size():
		var point: Vector2 = shrubs[index]
		var at := Vector3(point.x, _land.height_at(point), point.y)
		var size := 0.37 + 0.15 * absf(cos(index * 2.3))
		_crown(at, Vector3(size * 1.34, size * 1.15, size), Color("#437e71"), index)
		_crown(at + Vector3(size * 0.62, -0.02, 0.21), Vector3(size * 0.93, size * 0.83, size),
			Color("#62956e"), index + 1)


func _box(at: Vector3, size: Vector3, color: Color, bevel: float, yaw := 0.0, glow := false) -> void:
	_mesh.bevel(at, size, color, bevel, Basis(Vector3.UP, yaw), glow)


func _beam(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var direction := a.direction_to(b)
	var axes := Basis(Quaternion(Vector3.UP, direction))
	_mesh.bevel(a, Vector3(width, a.distance_to(b), width), color, width * 0.26, axes)


static func _outline(sides: int, radius: float, turn: float) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for side in sides:
		var angle := TAU * side / sides + turn
		ring.append(Vector2(cos(angle), sin(angle)) * radius)
	return ring


func _form(at: Vector3, ring: PackedVector2Array, scales: Array, heights: Array, pigments: Array,
		top_color: Color, height_scale := 1.0, glow := false) -> void:
	var outlines: Array[PackedVector2Array] = []
	for scale: float in scales:
		var outline := PackedVector2Array()
		for point in ring:
			outline.append(point * scale)
		outlines.append(outline)
	var levels: Array[float] = []
	for level: float in heights:
		levels.append(level * height_scale)
	_mesh.form(at, Basis.IDENTITY, outlines, levels, pigments, top_color, glow)
