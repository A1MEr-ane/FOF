extends RefCounted

const SiegeMap := preload("../../siege_map.gd")
const ArtTerrain := preload("terrain.gd")
const MeshBatch := preload("geometry.gd")
const Kit := preload("kit/rock_kit.gd")
const Batches := preload("placement_batches.gd")
const PETALS := [Color("#d2c0e1"), Color("#dfdac6"), Color("#9a86c2")]
const STONE_TINTS := [Color("#d6e3f4"), Color("#f1d7e9"), Color("#e3e1f0"), Color.WHITE]
const PINE := "松树"
const LEAF := "阔叶树"
const DISTANT := "远松"
const GRASS := "草簇"
const SHRUB := "灌木"
const FLOWERS := "花丛"
const WRACK := "海草"
const SHELL := "贝壳"

var land: ArtTerrain
var map: SiegeMap
var rng := RandomNumberGenerator.new()
var reef := PackedVector2Array()
var batches: Batches
var occupied: Array[Rect2] = []
var entrances: Array[Vector2] = []


func _init(terrain: ArtTerrain) -> void:
	land = terrain
	map = terrain.map
	rng.seed = 131113
	for entry: Array in map.cfg.building_rects + map.cfg.lighthouse.archer_platforms + [
			map.cfg.keep_courtyard, map.cfg.dock_rect, map.cfg.lighthouse.gallery_rect]:
		occupied.append(MeshBatch.rect(entry).grow(0.42))
	for ramp: Dictionary in map.ramps:
		occupied.append(MeshBatch.rect(ramp.rect).grow(0.28))
	for cave: Vector3 in [map.cave_start, map.cave_end]:
		entrances.append(Vector2(cave.x, cave.z))
	for group: Vector2 in [Vector2(96, 23), Vector2(99, 33), Vector2(93.6, 48),
			Vector2(95.4, 57), Vector2(89, 64), Vector2(10, 68), Vector2(53, 68.6)]:
		for i in rng.randi_range(4, 9):
			var p := group + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.2, 2.75)
			if not map.is_land_at(Vector3(p.x, 0, p.y)):
				reef.append(p)
				land.surf_rocks.append(p)


func install(parent: Node3D, opaque: Material) -> Batches:
	batches = Batches.new()
	var kit := Kit.load_models()
	for kind: StringName in kit:
		for i in kit[kind].size():
			batches.register(model_name(kind, i), kit[kind][i])
	batches.register(PINE, tree_mesh(0).surface(opaque))
	batches.register(LEAF, tree_mesh(1).surface(opaque))
	batches.register(DISTANT, tree_mesh(2).surface(opaque))
	batches.register(GRASS, tuft_mesh(false).surface(opaque))
	batches.register(FLOWERS, tuft_mesh(true).surface(opaque))
	batches.register(WRACK, wrack_mesh().surface(opaque))
	batches.register(SHRUB, shrub_mesh().surface(opaque))
	batches.register(SHELL, shell_mesh().surface(opaque))
	plant_cliffs()
	plant_forest()
	plant_ground()
	plant_road_verges()
	for p in reef:
		var at := Vector3(p.x, map.water_height - rng.randf_range(0.21, 0.50), p.y)
		var size := rng.randf_range(0.70, 1.84)
		stone(Kit.BOULDERS, at, Vector3(size, size * 0.78, size * 1.19))
	batches.install(parent)
	return batches


func plant_cliffs() -> void:
	for edge in land.cliffs:
		var span := Vector2(edge.top_b.x - edge.top_a.x, edge.top_b.z - edge.top_a.z).length()
		var count := maxi(1, ceili(span / 1.20))
		var lateral := (edge.top_b - edge.top_a) * Vector3(1, 0, 1)
		var normal := Vector3.UP.cross(lateral).normalized()
		if normal.dot(edge.outward) < 0.0:
			normal = -normal
		for i in count:
			var t := (i + rng.randf_range(0.37, 0.63)) / count
			var top: Vector3 = edge.top_a.lerp(edge.top_b, t)
			var foot: Vector3 = edge.foot_a.lerp(edge.foot_b, t)
			var drop := top.y - foot.y
			var floor_at := foot + normal * 0.62
			var near_access := near_structure(Vector2(top.x, top.z))
			if edge.drop() <= 0.64:
				if not near_access and rng.randf() < 0.37:
					var size := rng.randf_range(0.33, 0.9)
					stone(Kit.BOULDERS, foot + normal * rng.randf_range(0.05, 0.58),
						Vector3(size, size * 0.67, size))
				continue
			var width := clampf(span / count, 0.60, 1.20) * 1.18 * rng.randf_range(0.8, 1.3)
			var height := drop * rng.randf_range(0.86, 1.01)
			var yaw := rng.randf() * TAU
			var column := rng.randi_range(0, Kit.FORMS[Kit.COLUMNS].size() - 1)
			var form: Array = Kit.FORMS[Kit.COLUMNS][column]
			var shift := rng.randf_range(0.16, 0.42)
			if near_access:
				shift *= 0.65
			var origin := foot + normal * shift - Vector3.UP * 0.05
			var tilt := Basis(normal.cross(Vector3.UP), rng.randf_range(-0.102, 0.170))
			var column_scale := Vector3(width / float(form[1]), height / float(form[2]), 1.13 * rng.randf_range(0.8, 1.3))
			var pose := Transform3D((tilt * Basis(Vector3.UP, yaw)).scaled_local(column_scale), origin)
			edge.columns.append(batches.add_piece(model_name(Kit.COLUMNS, column), pose, stone_tint(), edge.bounds()))
			# Some crowns sit below the lip, with the skirt rooted in the rock beneath.
			var crown: Vector2 = form[5] * 1.46
			var turf := pose * Vector3(crown.x, float(form[2]) - 0.20, crown.y)
			if height > drop * 0.90 and rng.randf() < 0.84:
				turf = turf.lerp(top, 0.28) - normal * 0.07 - Vector3.UP * 0.095
				stone(Kit.SOD, turf, Vector3(width * 1.06, 0.93, width * 1.13), yaw)
			if not near_access and drop > 2.2 and rng.randf() < 0.32:
				var bed := foot + normal * rng.randf_range(0.47, 0.68) + lateral * rng.randf_range(-0.42, 0.45)
				bed.y -= 0.12
				stone(Kit.BOULDERS, bed, Vector3(width * 1.23, drop * rng.randf_range(0.45, 0.94), 1.35))
			if not near_access and drop > 1.35 and rng.randf() < 0.19:
				var shelf := top + normal * rng.randf_range(0.22, 0.38) - Vector3.UP * rng.randf_range(0.16, 0.60)
				stone(Kit.LEDGES, shelf, Vector3(width, 1.0, 0.94), atan2(-lateral.z, lateral.x))
			if not near_access and drop > 0.92 and rng.randf() < 0.50:
				for j in rng.randi_range(2, 5):
					var p := floor_at + lateral * rng.randf_range(-0.60, 0.60) + normal * rng.randf_range(-0.27, 0.47)
					if near_structure(Vector2(p.x, p.z)):
						continue
					p.y = (land.foot(Vector2(p.x, p.z)).y if not edge.sea else maxf(map.water_height - 0.17, p.y)) - 0.06
					var size := rng.randf_range(0.48, 1.33)
					stone(Kit.BOULDERS if j == 0 else Kit.RUBBLE, p, Vector3(size, size * 0.8, size))
			if drop > 1.4 and rng.randf() < 0.46:
				var p := top - normal * rng.randf_range(0.13, 0.42)
				if land.roads.coverage(Vector2(p.x, p.z)) < 0.26:
					var size := rng.randf_range(0.54, 0.99)
					var tint := Color("#d7e6c8").lerp(Color.WHITE, rng.randf())
					var plant: String = [GRASS, GRASS, SHRUB, FLOWERS][rng.randi_range(0, 3)]
					decorate(plant, p, Vector3.ONE * size, tint)


func plant_ground() -> void:
	for i in 2230:
		var p := Vector2(rng.randf_range(0.2, map.width - 0.2), rng.randf_range(6.0, 69.0))
		var at := land.foot(p)
		if not map.is_land_at(at) or near_structure(p):
			continue
		var tile := map.index(map.tile(at))
		var edge := land.edge_masks[tile] != 0
		var road := land.roads.coverage(p)
		if road > 0.67:
			continue
		var beach := map.levels[tile] == 0
		var floor := land.relief_at(p)
		at.y += floor - 0.022
		if beach:
			var kind: String = [String(Kit.RUBBLE), SHELL, WRACK][i % 3]
			var size := rng.randf_range(0.39, 1.02)
			if kind == Kit.RUBBLE:
				stone(Kit.RUBBLE, at, Vector3.ONE * size, rng.randf() * TAU, Color("#e6cfb9"))
			elif i % 4 == 0:
				decorate(kind, at, Vector3.ONE * size)
			continue
		if (road > 0.08 and rng.randf() < 0.61) or (edge and rng.randf() < 0.18):
			stone(Kit.RUBBLE, at, Vector3.ONE * rng.randf_range(0.41, 0.88))
		if road > 0.11 or rng.randf() > (0.88 if edge else 0.28):
			continue
		var size := rng.randf_range(0.69, 1.48)
		var kind := SHRUB if i % 8 == 0 else (FLOWERS if i % 5 == 0 else GRASS)
		decorate(kind, at, Vector3.ONE * size, Color("#b7c9c8").lerp(Color.WHITE, rng.randf()))


func plant_road_verges() -> void:
	for p in land.roads.verges:
		var at := land.foot(p)
		if not map.is_land_at(at) or near_structure(p) or land.roads.coverage(p) > 0.55:
			continue
		at.y += land.relief_at(p) - 0.022
		var size := rng.randf_range(0.62, 0.99)
		if rng.randf() < 0.60:
			stone(Kit.RUBBLE, at, Vector3.ONE * size)
		else:
			decorate(GRASS, at, Vector3.ONE * size)


func plant_forest() -> void:
	for row in 8:
		var z := 7.1 - row * (2.38 + row * 0.34)
		var minimum_x := minf(0.0, z * 1.26)
		var gap := 2.49 + row * 0.45
		for column in ceili((map.width - minimum_x * 2.0) / gap):
			var x := minimum_x + (column + 0.38 + (0.34 if row % 2 == 0 else 0.0)) * gap
			x += rng.randf_range(-0.78, 0.82)
			var p := Vector2(x, z + rng.randf_range(-0.82, 0.88))
			var road_x := land.entry_x + sin(maxf(0.0, -p.y - 2.7) * 0.072) * 1.34
			if absf(p.x - road_x) < 2.8:
				continue
			var at := land.foot(p)
			if p.y < 0.0:
				at.y = map.top_height
			elif not map.is_land_at(at) or map.is_walkable_at(at):
				continue
			var size := rng.randf_range(1.08, 1.61)
			var kind := DISTANT if row >= 4 else (LEAF if (column + row) % 6 == 0 else PINE)
			var tint := Color("#9cbebd").lerp(Color.WHITE, rng.randf())
			decorate(kind, at, Vector3(size, size * rng.randf_range(0.88, 1.29), size), tint)
	var landmarks := [
		Vector2(9, 36.45), Vector2(17.8, 35.9), Vector2(28.4, 23.7), Vector2(52, 22.9),
		Vector2(68.8, 36.4), Vector2(86.9, 28.7), Vector2(89.1, 17.75),
		Vector2(61.85, 10.2), Vector2(87, 8.2), Vector2(12.5, 47.3), Vector2(84, 36.5),
	]
	for i in landmarks.size():
		var p: Vector2 = landmarks[i]
		var at := land.foot(p)
		if map.is_land_at(at) and not near_structure(p):
			decorate(LEAF if i % 3 != 0 else PINE, at, Vector3.ONE * rng.randf_range(0.63, 0.99))


func tree_mesh(kind: int) -> MeshBatch:
	var tree := MeshBatch.new()
	var wood := Color("#674d49")
	tree.cylinder(Vector3.ZERO, 0.214, 0.071, 1.53, wood, 5)
	if kind == 1:
		for i in 5:
			var angle := i * TAU / 4.0
			var offset := Vector3(cos(angle) * 0.61, 0.87 + 0.14 * i, sin(angle) * 0.56)
			if i == 4:
				offset = Vector3(0, 1.60, 0)
			tree.stone(offset, Vector3(1.56, 1.06, 1.42),
				Color("#416f61").lightened(i * 0.046), angle + 0.7)
	else:
		for i in (2 if kind == 2 else 3):
			var width := 1.13 - i * 0.24
			var color := (Color("#315867") if kind == 2 else Color("#3c6c68")).lightened(i * 0.053)
			var sides := 5 if kind == 2 else 7
			var full := MeshBatch.ring(sides, Vector2(width, width * 0.94), 0.31 * i, 0.13)
			var knee := MeshBatch.ring(sides, Vector2.ONE * width * 0.72, 0.31 * i, 0.12)
			var tip := MeshBatch.ring(sides, Vector2.ONE * 0.032, 0.31 * i)
			tree.form(Vector3.UP * (0.53 + i * 0.60), Basis.IDENTITY, [full, knee, tip],
				[0.0, 0.34, 1.22 - i * 0.069], [color.darkened(0.18), color], color.lightened(0.11))
	return tree


func tuft_mesh(flowering: bool) -> MeshBatch:
	var tuft := MeshBatch.new()
	for i in (6 if flowering else 5):
		var angle := i * TAU / 2.618
		var lean := Vector3(cos(angle), 0, sin(angle))
		var base := lean * rng.randf_range(0.03, 0.18)
		var width := lean.cross(Vector3.UP) * 0.069
		var tip := base + lean * 0.13 + Vector3.UP * rng.randf_range(0.18, 0.37)
		var green := Color("#778d50").lightened(rng.randf_range(-0.17, 0.16))
		tuft.face([base - width, base + width, tip], Vector3.UP + lean, green)
		tuft.face([base + width, base + lean * 0.042, tip], Vector3.UP - lean, green.darkened(0.20))
		if flowering and i < 4:
			var petals := MeshBatch.ring(5, Vector2.ONE * 0.089, angle, 0.17)
			var bloom: Array[Vector3] = []
			for corner in petals:
				bloom.append(tip + Vector3(corner.x, corner.y * 0.31, corner.y))
			tuft.face(bloom, Vector3.UP, PETALS[i % PETALS.size()])
	return tuft


func shrub_mesh() -> MeshBatch:
	var shrub := MeshBatch.new()
	for i in 4:
		var a := i * 2.39
		var center := Vector3(cos(a) * 0.23, -0.09 + i * 0.053, sin(a) * 0.23)
		shrub.stone(center, Vector3(0.57, 0.43, 0.51), Color("#608451").lightened(i * 0.065), a)
	return shrub


func shell_mesh() -> MeshBatch:
	var shell := MeshBatch.new()
	var hinge := Vector3(0, 0.016, -0.038)
	var last := hinge + Vector3(-0.082, 0.039, 0.015)
	for i in range(1, 6):
		var angle := i * PI / 5.0
		var next := hinge + Vector3(-cos(angle) * 0.084, 0.027 + sin(angle) * 0.033, sin(angle) * 0.116 + 0.015)
		var ridge := hinge.lerp(next, 0.52) + Vector3.UP * 0.027
		shell.face([hinge, last, ridge], Vector3.UP, Color("#d4a989").lightened(i * 0.057))
		shell.face([ridge, last, next], Vector3.UP, Color("#e1c6ac").darkened(i * 0.055))
		last = next
	return shell


func wrack_mesh() -> MeshBatch:
	var wrack := MeshBatch.new()
	for i in 4:
		var direction := Vector3(cos(i * 2.4), 0.0, sin(i * 2.4))
		var width := direction.cross(Vector3.UP) * 0.029
		var middle := direction * 0.08 + Vector3.UP * (0.04 + i * 0.038)
		var tip := middle + direction * 0.114 + Vector3.UP * 0.11
		var tone := Color("#575f47").lightened(i * 0.061)
		wrack.face([-width, width, middle + width, middle - width], Vector3.UP, tone)
		wrack.face([middle - width, middle + width, tip], Vector3.UP, tone.lightened(0.12))
	return wrack


func stone(kind: StringName, at: Vector3, size: Vector3, yaw := INF, tint := Color.TRANSPARENT) -> void:
	var variant := rng.randi_range(0, Kit.FORMS[kind].size() - 1)
	var shade := stone_tint() if tint == Color.TRANSPARENT else tint
	decorate(model_name(kind, variant), at, size, shade, yaw)


func decorate(label: String, at: Vector3, size: Vector3, tint := Color.WHITE, yaw := INF) -> void:
	var turn := rng.randf() * TAU if is_inf(yaw) else yaw
	batches.add_piece(label, Transform3D(Basis(Vector3.UP, turn).scaled_local(size), at), tint)


func stone_tint() -> Color:
	var tone: Color = STONE_TINTS[rng.randi_range(0, STONE_TINTS.size() - 1)]
	var value := rng.randf_range(0.78, 1.0)
	return Color(tone.r * value, tone.g * value, tone.b * value)


func near_structure(point: Vector2) -> bool:
	for bounds in occupied:
		if bounds.has_point(point):
			return true
	for cave in entrances:
		if cave.distance_squared_to(point) < 2.25:
			return true
	return false


static func model_name(kind: StringName, index: int) -> String:
	return "%s %02d" % [kind, index + 1]
