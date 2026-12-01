extends RefCounted

const SiegeMap := preload("../../siege_map.gd")
const ArtTerrain := preload("terrain.gd")
const MeshBatch := preload("geometry.gd")
const ROCK := Color("#636481")
const BOUGHS := [Color("#293e3d"), Color("#314643"), Color("#354a43")]
const PETALS := [Color("#a293bc"), Color("#c2b9ce"), Color("#8774a6")]

var land: ArtTerrain
var map: SiegeMap
var batch := MeshBatch.new()
var rng := RandomNumberGenerator.new()
var reef := PackedVector2Array()


func _init(terrain: ArtTerrain) -> void:
	land = terrain
	map = terrain.map
	rng.seed = 126113
	for i in 47:
		var x := rng.randf_range(89.5, 96.5)
		var z := rng.randf_range(22.0, 64.0)
		var p := Vector2(x, z)
		if x < 92.0 and z < 40.0 and map.is_land_at(Vector3(x, 0, z)):
			continue
		reef.append(p)
		if not map.is_land_at(Vector3(x, 0, z)):
			land.surf_rocks.append(p)


func install(parent: Node3D, opaque: Material) -> void:
	for row in 2:
		for x in range(1, 92, 3 if row == 0 else 2):
			var p := Vector2(x + rng.randf_range(-0.42, 0.46), 1.08 + row * 2.70 + rng.randf_range(-0.47, 0.49))
			tree(land.foot(p), rng.randf_range(0.78, 1.25), (x + row) % 4 != 0)
	for p: Vector2 in [Vector2(12, 36.2), Vector2(8.7, 45.7), Vector2(18.5, 35.92),
			Vector2(28.4, 23.7), Vector2(34.7, 27.7), Vector2(53.6, 23.6), Vector2(68.8, 36.4),
			Vector2(86.9, 28.7), Vector2(89.1, 17.75), Vector2(61.85, 10.2), Vector2(86.6, 9.3)]:
		tree(land.foot(p), rng.randf_range(0.58, 0.83), false)

	for p in reef:
		var foot := land.foot(p)
		var dry := map.is_land_at(foot)
		foot.y -= 0.07 if dry else 0.35
		var size := rng.randf_range(0.27, 1.01) if dry else rng.randf_range(0.48, 1.48)
		batch.stone(foot, Vector3(size * 1.23, size * (0.46 if dry else 0.70), size),
			ROCK.darkened(rng.randf_range(-0.09, 0.26)), rng.randf() * TAU)

	for point in land.cliff_feet:
		var wet := not map.is_land_at(point)
		var size := rng.randf_range(0.31, 0.84)
		var base := point - Vector3.UP * (0.15 if wet else 0.07)
		batch.stone(base, Vector3(size * 1.40, size * 0.58, size), ROCK, rng.randf() * TAU)

	var occupied: Array = map.cfg.building_rects + map.cfg.lighthouse.archer_platforms + [
		map.cfg.keep_courtyard, map.cfg.dock_rect]
	for i in 1200:
		var p := Vector2(rng.randf_range(0.2, map.width - 0.2), rng.randf_range(4.9, 66.0))
		var foot := land.foot(p)
		if not map.is_land_at(foot) or map.on_ramp(foot) or land.on_road(p) or near_structure(p, occupied):
			continue
		var cell := map.index(map.tile(foot))
		var near_edge := land.rim_cells[cell] != 0
		if foot.y < map.base_height + 0.05:
			if i % 3 == 0:
				var size := rng.randf_range(0.09, 0.30 if near_edge else 0.19)
				var tint := Color("#a69ba7") if i % 4 == 0 else ROCK
				batch.stone(foot - Vector3.UP * 0.018, Vector3(size, size * 0.38, size * 1.18), tint, rng.randf() * TAU)
			continue
		if near_edge and i % 4 == 0:
			var size := rng.randf_range(0.29, 0.56)
			batch.stone(foot - Vector3.UP * 0.04, Vector3(size * 1.15, size * 0.47, size), ROCK, rng.randf() * TAU)
		var tuft := rng.randf_range(0.49, 0.76) if near_edge else rng.randf_range(0.72, 1.06)
		grass(foot, tuft, i % (5 if near_edge else 8) == 0)
	batch.install(parent, "北缘森林、野花与礁石", opaque)


func tree(at: Vector3, scale: float, conifer: bool) -> void:
	var trunk := Color("#51414a")
	var shade: Color = BOUGHS[rng.randi_range(0, BOUGHS.size() - 1)]
	var seed := rng.randf() * TAU
	batch.cylinder(at, 0.18 * scale, 0.071 * scale, 1.74 * scale, trunk, 5)
	if conifer:
		for i in 3:
			var radius := (0.94 - i * 0.22) * scale
			var y := (0.65 + i * 0.55) * scale
			var color := shade.lightened(i * 0.06)
			var full := MeshBatch.ring(7, Vector2(radius, radius * 0.86), seed + i * 0.29, 0.15)
			var lower := Transform2D(0.0, Vector2.ONE * 0.79, 0, Vector2.ZERO) * full
			var crown := Transform2D(0.0, Vector2.ONE * (0.28 if i < 2 else 0.019), 0, Vector2.ZERO) * full
			batch.form(at + Vector3.UP * y, Basis.IDENTITY, [lower, full, crown],
				[0.0, 0.15 * scale, (0.83 - i * 0.05) * scale],
				[color.darkened(0.22), color], color.lightened(0.13))
		return
	for i in 3:
		var angle := seed + i * TAU / 3.0
		var side := Vector3(cos(angle), 0, sin(angle))
		var start := at + Vector3.UP * (0.39 * scale)
		var end := at + (side * 0.67 + Vector3.UP * (1.16 + i * 0.18)) * scale
		batch.timber(start, end, 0.11 * scale, trunk)
		batch.stone(end - Vector3.UP * 0.15 * scale,
			Vector3(1.49, 0.87 + i * 0.16, 1.30) * scale, shade.lightened(0.04 * i), angle)
	batch.stone(at + Vector3.UP * (1.42 * scale),
		Vector3(1.43, 1.06, 1.29) * scale, shade.lightened(0.19), seed + 2.2)


func grass(at: Vector3, size: float, flowering: bool) -> void:
	for i in 5:
		var angle := rng.randf() * TAU
		var lean := Vector3(cos(angle), 0, sin(angle))
		var base := at + lean * rng.randf_range(0.03, 0.27) * size + Vector3.UP * 0.012
		var width := lean.cross(Vector3.UP) * 0.049 * size
		var tip := base + (lean * 0.13 + Vector3.UP * rng.randf_range(0.10, 0.25)) * size
		var green := Color("#6c704a").lightened(rng.randf_range(-0.08, 0.09))
		batch.face([base - width, base + width, tip], Vector3.UP + lean, green)
		if flowering and i < 4:
			var edge := width * 0.80
			var petals: Color = PETALS[i % PETALS.size()]
			batch.face([tip - edge, tip + lean * 0.051 * size, tip + edge, tip - lean * 0.051 * size],
				Vector3.UP + Vector3.BACK * 0.23, petals)
			batch.face([tip + Vector3.UP * 0.011, tip + edge * 0.54 + Vector3.UP * 0.010, tip + lean * 0.031 * size],
				Vector3.UP, Color("#dec4a1"))


func near_structure(point: Vector2, occupied: Array) -> bool:
	for entry: Array in occupied:
		if MeshBatch.rect(entry).grow(0.44).has_point(point):
			return true
	return false
