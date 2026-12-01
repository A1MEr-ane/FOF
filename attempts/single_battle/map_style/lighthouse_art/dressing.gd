extends RefCounted

const SiegeMap := preload("../../siege_map.gd")
const ArtTerrain := preload("terrain.gd")
const MeshBatch := preload("geometry.gd")
const ROCK := Color("#706b70")
const PETALS := [Color("#aa91be"), Color("#d5c9da"), Color("#8c77aa")]

var land: ArtTerrain
var map: SiegeMap
var rng := RandomNumberGenerator.new()
var reef := PackedVector2Array()


func _init(terrain: ArtTerrain) -> void:
	land = terrain
	map = terrain.map
	rng.seed = 127113
	for i in 56:
		var p := Vector2(rng.randf_range(87.2, 98.0), rng.randf_range(23.5, 65.0))
		var at := land.foot(p)
		if at.y > map.base_height + 0.3:
			continue
		reef.append(p)
		if not map.is_land_at(at):
			land.surf_rocks.append(p)


func install(parent: Node3D, opaque: Material) -> void:
	plant_forest(parent, opaque)

	var stone_mesh := MeshBatch.new()
	boulder(stone_mesh, Vector3.ZERO, Vector3.ONE, ROCK, 2.14)
	var stones: Array[Transform3D] = []
	var stone_tints: Array[Color] = []
	for p in reef:
		var foot := land.foot(p)
		var dry := map.is_land_at(foot)
		foot.y -= 0.07 if dry else 0.30
		var size := rng.randf_range(0.27, 0.88) if dry else rng.randf_range(0.46, 1.44)
		stones.append(placement(foot, Vector3(size * 1.24, size * 0.61, size)))
		stone_tints.append(Color("#abb1be").lerp(Color.WHITE, rng.randf()))

	for point in land.cliff_feet:
		var size := rng.randf_range(0.29, 0.79)
		for i in (2 if size > 0.63 else 1):
			var base := point + Vector3(rng.randf_range(-0.25, 0.25), -0.11, rng.randf_range(-0.25, 0.25))
			stones.append(placement(base, Vector3(size * 1.40, size * 0.56, size)))
			stone_tints.append(Color("#85838b").lerp(Color.WHITE, rng.randf()))
			size *= 0.53

	var foliage: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
	var foliage_tints: Array[Color] = []
	var occupied: Array = map.cfg.building_rects + map.cfg.lighthouse.archer_platforms + [
		map.cfg.keep_courtyard, map.cfg.dock_rect, map.cfg.lighthouse.gallery_rect]
	for i in 1390:
		var p := Vector2(rng.randf_range(0.2, map.width - 0.2), rng.randf_range(6.0, 68.0))
		var at := land.foot(p)
		if not map.is_land_at(at) or map.on_ramp(at) or near_structure(p, occupied):
			continue
		var near_edge := land.rim_cells[map.index(map.tile(at))] != 0
		var on_road := land.on_road(p)
		var beach := at.y < map.base_height + 0.05
		if (beach and i % 3 == 0) or (near_edge and i % 5 == 0) or (on_road and i % 9 == 0):
			var size := rng.randf_range(0.075, 0.35 if near_edge else 0.22)
			stones.append(placement(at - Vector3.UP * 0.021, Vector3(size, size * 0.42, size * 1.2)))
			stone_tints.append(Color("#d1b3a2") if beach else Color("#c5b7a9"))
		if on_road or (near_edge and i % 4 != 0) or (beach and i % 16 != 0):
			continue
		var tuft := rng.randf_range(0.47, 0.71) if near_edge else rng.randf_range(0.74, 1.28)
		var transform := placement(at, Vector3(tuft, tuft * (0.65 if beach else 1.0), tuft))
		if i % 10 == 0 and not beach:
			flowers.append(transform)
		else:
			foliage.append(transform)
			foliage_tints.append(Color("#635d42") if beach else Color("#a4bd9a").lerp(Color.WHITE, rng.randf()))
	stone_mesh.install_instances(parent, "崖脚碎石、鹅卵石与礁石", opaque, stones, stone_tints)
	tuft_mesh(false).install_instances(parent, "草簇与海草", opaque, foliage, foliage_tints)
	tuft_mesh(true).install_instances(parent, "紫花和白花", opaque, flowers)


func plant_forest(parent: Node3D, opaque: Material) -> void:
	var conifers: Array[Transform3D] = []
	var broadleaf: Array[Transform3D] = []
	var tints: Array[Color] = []
	var distant: Array[Transform3D] = []
	for row in 8:
		var z := 7.1 - row * (2.38 + row * 0.34)
		var minimum_x := minf(0.0, z * 1.55)
		var gap := 2.6 + row * 0.46
		for column in ceili((map.width - minimum_x * 2.0) / gap):
			var x := minimum_x + (column + 0.38 + (0.34 if row % 2 == 0 else 0.0)) * gap
			x += rng.randf_range(-0.79, 0.83)
			var p := Vector2(x, z + rng.randf_range(-0.82, 0.88))
			var road_x := land.entry_x + sin(maxf(0.0, -p.y - 2.7) * 0.072) * 1.34
			if absf(p.x - road_x) < 2.8:
				continue
			var at := land.foot(p)
			if p.y < 0.0:
				at.y = map.top_height
			elif not map.is_land_at(at) or map.is_walkable_at(at):
				continue
			var size := rng.randf_range(1.0, 1.60)
			var transform := placement(at, Vector3(size, size * rng.randf_range(0.88, 1.32), size))
			if row >= 4:
				distant.append(transform)
			elif (column + row) % 5 == 0:
				broadleaf.append(transform)
			else:
				conifers.append(transform)
				tints.append(Color("#9fb6b0").lerp(Color.WHITE, rng.randf()))
	for p: Vector2 in [Vector2(9.0, 36.45), Vector2(17.8, 35.9), Vector2(28.4, 23.7),
			Vector2(52.0, 22.9), Vector2(68.8, 36.4), Vector2(86.9, 28.7),
			Vector2(89.1, 17.75), Vector2(61.85, 10.2), Vector2(87.0, 8.2)]:
		var at := land.foot(p)
		if map.is_land_at(at):
			broadleaf.append(placement(at, Vector3.ONE * rng.randf_range(0.58, 0.86)))
	tree_mesh(false).install_instances(parent, "北岸近林", opaque, conifers, tints)
	tree_mesh(true).install_instances(parent, "阔叶树", opaque, broadleaf)
	var silhouettes := MeshBatch.new()
	for tier in 2:
		silhouettes.cylinder(Vector3.UP * (0.44 + tier * 0.61), 1.13 - tier * 0.28,
			0.025, 1.32 - tier * 0.09, Color("#293c42").lightened(tier * 0.035), 5)
	silhouettes.install_instances(parent, "薄雾里的远林", opaque, distant)


func tree_mesh(rounded: bool) -> MeshBatch:
	var tree := MeshBatch.new()
	var bough := Color("#3e574f") if rounded else Color("#374c4b")
	var trunk := Color("#604c47")
	tree.cylinder(Vector3.ZERO, 0.205, 0.071, 1.58, trunk, 5)
	if rounded:
		for i in 4:
			var angle := float(i) * TAU / 3.0
			var offset := Vector3(cos(angle) * 0.54, 0.74 + i * 0.18, sin(angle) * 0.54)
			if i == 3:
				offset = Vector3(0, 1.55, 0)
			boulder(tree, offset, Vector3(1.46, 0.92, 1.33), bough.lightened(i * 0.05), angle)
	else:
		for i in 3:
			var width := 1.08 - i * 0.22
			var color := bough.lightened(i * 0.064)
			var full := MeshBatch.ring(6, Vector2(width, width * 0.92), i * 0.31, 0.13)
			var tip := MeshBatch.ring(6, Vector2.ONE * 0.032, i * 0.31)
			tree.form(Vector3.UP * (0.56 + i * 0.52), Basis.IDENTITY, [full, tip],
				[0.0, 1.01 - i * 0.07], [color], color.lightened(0.13))
	return tree


func tuft_mesh(flowering: bool) -> MeshBatch:
	var tuft := MeshBatch.new()
	for i in 4:
		var angle := rng.randf() * TAU
		var lean := Vector3(cos(angle), 0, sin(angle))
		var base := lean * rng.randf_range(0.03, 0.21) + Vector3.UP * 0.012
		var width := lean.cross(Vector3.UP) * 0.063
		var tip := base + lean * 0.14 + Vector3.UP * rng.randf_range(0.12, 0.32)
		var green := Color("#6c804f").lightened(rng.randf_range(-0.14, 0.10))
		tuft.face([base - width, base + width, tip], Vector3.UP + lean, green)
		if flowering and i < 3:
			var color: Color = PETALS[i]
			var petals := MeshBatch.ring(5, Vector2.ONE * 0.075, angle, 0.20)
			var bloom: Array[Vector3] = []
			for corner in petals:
				bloom.append(tip + Vector3(corner.x, corner.y * 0.30, corner.y))
			tuft.face(bloom, Vector3.UP, color)
	return tuft


func boulder(batch: MeshBatch, at: Vector3, size: Vector3, color: Color, angle: float) -> void:
	var foot := MeshBatch.ring(5, Vector2(size.x, size.z) * 0.5, angle, 0.23)
	var crown := Transform2D(0.12, Vector2(0.54, 0.70), 0, Vector2(-size.x * 0.12, 0)) * foot
	batch.form(at, Basis.IDENTITY, [foot, crown], [0.0, size.y], [color], color.lightened(0.14))


func placement(at: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(size), at)


func near_structure(point: Vector2, occupied: Array) -> bool:
	for entry: Array in occupied:
		if MeshBatch.rect(entry).grow(0.40).has_point(point):
			return true
	return false
