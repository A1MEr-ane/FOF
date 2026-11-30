class_name EntranceFx
extends Node3D
## One-shot, ground-anchored deployment shapes. Source time also drives the capture grid.

const MINT := Color("#79f4c4")
const PALE := Color("#d2ffb0")
const TEAL := Color("#29c5a1")
const DEEP := Color("#275957")
const INK := Color("#262438")
const VIOLET := Color("#4c3865")
const EARTH := Color("#90725d")
const DUST := Color("#bea080")

static var _meshes: Dictionary
static var _materials: Dictionary

var _kind: StringName
var _variant: int
var _age := 0.0
var _flash: MeshInstance3D
var _flash_ring: MeshInstance3D
var _shapes: Array[MeshInstance3D] = []


static func duration(kind: StringName) -> float:
	match kind:
		&"zombie": return 0.4
		&"stitched_giant": return 1.0
		&"shadow_assassin": return 0.3
		&"lich": return 0.6
	return 0.22


static func play(parent: Node3D, kind: StringName, position: Vector3, variant: int = -1) -> void:
	var effect := make_preview(parent, kind, position, variant)
	effect.set_process(true)


## Capture uses the same geometry but drives it at exact source frames.
static func make_preview(parent: Node3D, kind: StringName, position: Vector3, variant: int = -1) -> EntranceFx:
	var effect := EntranceFx.new()
	effect.top_level = true
	parent.add_child(effect)
	effect.global_position = position
	effect._kind = kind
	effect._variant = posmod(randi(), 3) if variant < 0 else variant
	effect.set_process(false)
	effect._build()
	effect.sample_at(0.0)
	return effect


func _process(delta: float) -> void:
	_age += delta
	if _age >= duration(_kind):
		queue_free()
		return
	sample_at(_age)


func sample_at(seconds: float) -> void:
	var t := clampf(seconds / duration(_kind), 0.0, 1.0)
	var blink := 1.0 - smoothstep(0.04, 0.29, t)
	var flash_size := 1.15 if _kind == &"stitched_giant" else 0.68
	_flash.visible = blink > 0.0
	_flash.position.y = 0.045
	_flash.scale = Vector3(1.0, 0.13, 1.0) * flash_size * (0.30 + 0.70 * blink)
	_flash.rotation.y = PI / 8.0
	_flash_ring.visible = t < 0.31
	_flash_ring.position.y = 0.038
	var radius := flash_size * lerpf(0.19, 1.10, smoothstep(0.0, 0.31, t))
	_flash_ring.scale = Vector3(radius, 0.1 * blink + 0.005, radius)
	match _kind:
		&"zombie": _soil(t)
		&"stitched_giant": _giant(t)
		&"shadow_assassin": _shadow(t)
		&"lich": _sigil(t)


func _build() -> void:
	_flash = _part(&"star", PALE)
	_flash_ring = _part(&"ring", TEAL)
	match _kind:
		&"zombie":
			_shapes.append(_part(&"blob", INK))
			for index in 7:
				var color := DEEP if index == 0 else (EARTH if index % 2 == 0 else DUST)
				_shapes.append(_part(&"rock", color))
		&"stitched_giant":
			_shapes.append(_part(&"blob", DEEP))
			for index in 7:
				_shapes.append(_part(&"spike", [TEAL, MINT, DEEP, PALE][index % 4]))
			_shapes.append(_part(&"ring", EARTH))
			for index in 8:
				_shapes.append(_part(&"blob", DUST if index % 3 else EARTH))
		&"shadow_assassin":
			for index in 5:
				_shapes.append(_part(&"blob", INK if index % 2 == 0 else VIOLET))
			for index in 3:
				_shapes.append(_part(&"spike", [DEEP, TEAL, VIOLET][index]))
		&"lich":
			_shapes.append(_part(&"ring", DEEP))
			_shapes.append(_part(&"ring", MINT))
			_shapes.append(_part(&"ring", TEAL))
			for index in 8:
				_shapes.append(_part(&"rune", PALE if index % 2 == 0 else MINT))
			for index in 4:
				_shapes.append(_part(&"spike", TEAL if index % 2 else MINT))


func _soil(t: float) -> void:
	var delay: float = [0.0, 2.0 / 24.0, 1.0 / 24.0][posmod(_variant, 3)]
	var swell := smoothstep(0.0, 0.22 + delay, t) * (1.0 - smoothstep(0.63, 1.0, t))
	var bed := _shapes[0]
	bed.visible = swell > 0.0
	bed.position.y = 0.033
	bed.scale = Vector3(0.61, 0.058, 0.49) * swell
	for index in 7:
		var progress := clampf((t - 0.13 - delay - float(index % 3) * 0.045) / 0.64, 0.0, 1.0)
		var angle := TAU * index / 7.0 + _variant * 0.71
		var piece := _shapes[index + 1]
		var width := (0.17 + 0.045 * float(index % 3)) * (1.0 - smoothstep(0.66, 1.0, progress))
		piece.visible = progress > 0.0 and progress < 1.0
		var height := sin(progress * PI) * (0.26 + 0.10 * (index % 3))
		piece.position = _radial(angle, 0.16 + progress * 0.75, height + 0.045)
		piece.rotation = Vector3(0.6 + progress * 2.6, angle, progress * 1.2)
		piece.scale = Vector3(width, width * 0.78, width * 0.83)


func _giant(t: float) -> void:
	var column := smoothstep(0.01, 0.19, t) * (1.0 - smoothstep(0.48, 0.77, t))
	_shapes[0].visible = column > 0.0
	_shapes[0].position.y = 0.06
	_shapes[0].scale = Vector3(0.85, 0.11, 0.73) * column
	for index in 7:
		var angle := index * TAU / 7.0 + 0.5
		var tongue := _shapes[index + 1]
		var height := (1.42 + 0.24 * (index % 4)) * column
		tongue.visible = column > 0.0
		tongue.position = _radial(angle, (0.58 + 0.16 * (index % 2)) * column, height * 0.51)
		tongue.rotation = Vector3(0.0, -angle, -0.32 + column * 0.23)
		tongue.scale = Vector3(0.33 * column, height, 0.28 * column)
	var dust_t := clampf((t - 47.0 / 60.0) / (13.0 / 60.0), 0.0, 1.0)
	var dust_size := sin(dust_t * PI)
	var ring := _shapes[8]
	ring.visible = dust_size > 0.0
	ring.position = Vector3(0.0, 0.036, 0.23)
	ring.scale = Vector3(1.4, 0.18 * dust_size, 1.26) * lerpf(0.44, 1.18, dust_t)
	for index in 8:
		var angle := index * TAU / 8.0
		var dust := _shapes[index + 9]
		dust.visible = dust_size > 0.0
		dust.position = _radial(angle, lerpf(0.45, 1.59, dust_t), 0.065 + dust_size * 0.14)
		dust.position.z += 0.23
		dust.scale = Vector3(0.38, 0.23, 0.30) * dust_size


func _shadow(t: float) -> void:
	var pool := (0.5 + 0.5 * smoothstep(0.0, 0.32, t)) * (1.0 - smoothstep(0.54, 1.0, t))
	for index in 5:
		var angle := index * TAU / 5.0
		var patch := _shapes[index]
		patch.visible = pool > 0.0
		patch.position = _radial(angle, 0.30 * pool, 0.025 + 0.009 * (index % 2))
		patch.scale = Vector3(0.47, 0.045, 0.54) * pool
	var rise := sin(clampf((t - 0.10) / 0.77, 0.0, 1.0) * PI)
	for index in 3:
		var spike := _shapes[index + 5]
		spike.visible = rise > 0.0
		spike.position = _radial(index * TAU / 3.0 + 0.65, 0.46 - 0.16 * t, 0.25 * rise)
		spike.rotation.y = index * 1.4
		spike.rotation.z = -0.55
		spike.scale = Vector3(0.23, 0.78, 0.21) * rise


func _sigil(t: float) -> void:
	var seal := (0.28 + 0.72 * smoothstep(0.0, 0.27, t)) * (1.0 - smoothstep(0.64, 1.0, t))
	for index in 3:
		var circle := _shapes[index]
		var radius: float = seal * [1.02, 0.98, 0.70][index]
		circle.visible = seal > 0.0
		circle.position.y = 0.036 + 0.012 * index
		circle.scale = Vector3(radius, 0.07, radius)
	for index in 8:
		var angle := index * TAU / 8.0 + 0.46 * t
		var rune := _shapes[3 + index]
		rune.visible = seal > 0.0
		rune.position = _radial(angle, 0.81 * seal, 0.064)
		rune.rotation.y = -angle
		rune.scale = Vector3(0.17, 0.075, 0.14) * seal
	for index in 4:
		var angle := index * TAU / 4.0 + 0.48
		var tongue := _shapes[11 + index]
		var lift := sin(clampf((t - 0.13) / 0.76, 0.0, 1.0) * PI)
		tongue.visible = lift > 0.0
		tongue.position = _radial(angle, lerpf(0.82, 0.43, t), 0.17 + 0.67 * t)
		tongue.rotation.y = -angle
		tongue.scale = Vector3(0.12, 0.39, 0.12) * lift


func _radial(angle: float, radius: float, height: float) -> Vector3:
	return Vector3(cos(angle) * radius, height, sin(angle) * radius)


func _part(shape: StringName, color: Color) -> MeshInstance3D:
	if not _meshes.has(shape):
		_meshes[shape] = _make_mesh(shape)
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_color = color
		_materials[color] = material
	var part := MeshInstance3D.new()
	part.mesh = _meshes[shape]
	part.material_override = _materials[color]
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _make_mesh(shape: StringName) -> Mesh:
	match shape:
		&"ring":
			var ring := TorusMesh.new()
			ring.inner_radius = 0.84
			ring.outer_radius = 1.0
			ring.rings = 32
			ring.ring_segments = 6
			return ring
		&"spike", &"rune":
			var point := PrismMesh.new()
			point.left_to_right = 0.33 if shape == &"spike" else 0.74
			return point
		&"star":
			var fan := SurfaceTool.new()
			fan.begin(Mesh.PRIMITIVE_TRIANGLES)
			for index in 8:
				fan.add_vertex(Vector3.ZERO)
				for tip in [index, index + 1]:
					fan.add_vertex(_radial(tip * TAU / 8.0, 1.0 if tip % 2 == 0 else 0.3, 0.0))
			return fan.commit()
	var blob := SphereMesh.new()
	blob.radius = 1.0
	blob.height = 2.0
	blob.radial_segments = 8 if shape == &"blob" else 5
	blob.rings = 3 if shape == &"blob" else 2
	return blob
