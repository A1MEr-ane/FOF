extends RefCounted

const MeshBatch := preload("geometry.gd")
const ArtTerrain := preload("terrain.gd")
const Occlusion := preload("../../camera/building_occlusion.gd")

const POSTS := Color("#805b47")
const DARK_WOOD := Color("#483941")
const OAK := Color("#a17a5d")
const IRON := Color("#4c4d68")
const STONE := Color("#77768b")
const IVORY := Color("#b9b1a3")
const FLAME := Color("#ffb657")
const FLAME_CORE := Color("#ffdc93")
const ROOFS := [Color("#9f4e48"), Color("#ad6947")]

var land: ArtTerrain
var parent: Node3D
var opaque := ShaderMaterial.new()
var props := MeshBatch.new()
var flags := MeshBatch.new()
var rng := RandomNumberGenerator.new()
var lamp_material := StandardMaterial3D.new()
var flag_material := StandardMaterial3D.new()
var lamp_position: Vector3
var oil_smoke_origin: Vector3
var gate: MeshInstance3D
var boat: Node3D


func _init(root: Node3D, terrain: ArtTerrain, settings: Dictionary) -> void:
	parent = root
	land = terrain
	rng.seed = 126042
	opaque.shader = MeshBatch.OPAQUE
	for material in [lamp_material, flag_material]:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	lamp_material.albedo_color = Color(settings.lamp_color)
	lamp_material.vertex_color_use_as_albedo = true
	flag_material.albedo_color = Color(settings.banner_defender)


func build(cfg: Dictionary) -> void:
	var footprints: Array = cfg.building_rects
	var lighthouse: Dictionary = cfg.lighthouse
	build_tower(MeshBatch.rect(lighthouse.tower_rect), MeshBatch.rect(lighthouse.gallery_rect),
		float(lighthouse.tower_height))
	build_house(MeshBatch.rect(footprints[1]), "守灯人小屋", ROOFS[0], IVORY, 1.19)
	build_house(MeshBatch.rect(footprints[2]), "油库", ROOFS[1], STONE.lightened(0.12), 1.48)
	var oil := MeshBatch.rect(footprints[2])
	for i in 5:
		var p := oil.position + Vector2(-0.42 - float(i % 2) * 0.44, 1.18 + i / 2 * 0.48)
		barrel(land.foot(p), 0.25, 0.56)
	oil_smoke_origin = land.foot(oil.position + Vector2(-0.64, 1.73)) + Vector3.UP * 0.65
	for i in 4:
		build_house(MeshBatch.rect(footprints[3 + i]), "渔屋 %d" % (i + 1), ROOFS[i % ROOFS.size()], IVORY.darkened(0.16), 1.45)
	build_house(MeshBatch.rect(footprints[7]), "驻屯所", ROOFS[1], STONE, 1.86, true)
	build_house(MeshBatch.rect(footprints[8]), "西滩船屋", ROOFS[0], POSTS, 1.31, false, true)
	for platform: Array in lighthouse.archer_platforms:
		build_platform(MeshBatch.rect(platform))
	build_yard(MeshBatch.rect(cfg.keep_courtyard))
	build_gate(MeshBatch.rect(cfg.gate_rect))
	build_dock(MeshBatch.rect(cfg.dock_rect), cfg.boat)
	build_cave(land.map.cave_start, true)
	build_cave(land.map.cave_end, false)
	dress_village()
	dress_beach()
	for location: Vector2 in [
		Vector2(29.25, 52.36), Vector2(38.6, 49.05), Vector2(38.5, 38.0),
		Vector2(39.55, 31.28), Vector2(43.2, 26.07), Vector2(52.7, 28.7),
		Vector2(56.4, 25.72), Vector2(61.55, 22.82), Vector2(69.7, 45.6)]:
		put_lantern(land.foot(location), 1.14)
	props.install(parent, "灯火、围栏与海岸道具", opaque)
	flags.install(parent, "院墙占领旗", flag_material)


func build_tower(rect: Rect2, gallery: Rect2, height: float) -> void:
	var batch := MeshBatch.new()
	var foot := land.foot(rect.get_center())
	var radius := rect.size.x * 0.525
	var stone := Color("#8e8a9d")
	var red := Color("#a44b50")
	var white := Color("#d3c9b7")
	var shaft := height - 1.08
	var levels := [0.0, 0.38, 0.69, shaft * 0.34, shaft * 0.64, shaft]
	var radii := [radius, radius, radius * 0.90, radius * 0.81, radius * 0.72, radius * 0.61]
	var shades := [stone.darkened(0.15), stone, white, red, white]
	var rings := []
	for i in radii.size():
		rings.append(MeshBatch.ring(16, Vector2.ONE * float(radii[i])))
	batch.form(foot, Basis.IDENTITY, rings, levels, shades, white)
	for row in 2:
		var y := 0.07 + row * 0.243
		for i in 16:
			var angle := (i + (0.5 if row % 2 else 0.0)) * TAU / 16.0
			var out := Vector3(cos(angle), 0, sin(angle))
			var axes := Basis(Vector3.UP, PI * 0.5 - angle)
			var p := foot + out * (radius - 0.026 - maxf(0.0, y - 0.37) * 0.25) + Vector3.UP * y
			batch.box(p, Vector3(0.76, 0.215, 0.14), stone.lightened(rng.randf_range(-0.10, 0.13)), axes)
	var balcony := foot + Vector3.UP * (height - 1.16)
	batch.cylinder(balcony - Vector3.UP * 0.24, radius * 0.66, radius * 0.94, 0.23, stone, 16)
	batch.cylinder(balcony - Vector3.UP * 0.02, radius * 0.96, radius * 0.96, 0.13, IRON.lightened(0.16), 16)
	circular_rail(batch, balcony + Vector3.UP * 0.11, radius * 0.93, 0.54, 16, IRON.lightened(0.24))
	lamp_position = foot + Vector3.UP * (height - 0.40)
	var chamber := foot + Vector3.UP * (height - 1.04)
	var glass_radius := radius * 0.61
	var glass := MeshBatch.new()
	var panes := MeshBatch.ring(12, Vector2.ONE * glass_radius * 0.98)
	var glass_heights := [0.12, 0.56, 0.78, 1.15]
	var glass_tints := [Color("#9a765c"), Color("#eed5b1"), Color("#f3dfc2"), Color("#9a765c")]
	for i in panes.size():
		var next := (i + 1) % panes.size()
		var a := chamber + Vector3(panes[i].x, 0.0, panes[i].y)
		var b := chamber + Vector3(panes[next].x, 0.0, panes[next].y)
		for row in range(glass_heights.size() - 1):
			var low := Vector3.UP * float(glass_heights[row])
			var high := Vector3.UP * float(glass_heights[row + 1])
			glass.face([a + low, b + low, b + high, a + high], (a + b) * 0.5 - chamber,
				Color.WHITE, false, true, PackedColorArray([
					glass_tints[row], glass_tints[row], glass_tints[row + 1], glass_tints[row + 1]]))
	glass.install(parent, "灯室玻璃与灯芯", lamp_material)
	batch.cylinder(chamber + Vector3.UP * 0.04, glass_radius * 1.055, glass_radius * 1.055,
		0.12, OAK, 12)
	for i in 12:
		var angle := i * TAU / 12.0
		var end := chamber + Vector3(cos(angle) * glass_radius, 0, sin(angle) * glass_radius)
		batch.timber(end + Vector3.UP * 0.12, end + Vector3.UP * 1.20, 0.056, IRON)
	batch.cylinder(chamber + Vector3.UP * 0.44, glass_radius * 1.012, glass_radius * 1.012, 0.045, IRON, 12)
	batch.cylinder(chamber + Vector3.UP * 1.14, glass_radius * 1.15, glass_radius * 1.13, 0.13, IRON, 12)
	batch.form(chamber + Vector3.UP * 1.27, Basis.IDENTITY,
		[MeshBatch.ring(12, Vector2.ONE * glass_radius * 1.13), MeshBatch.ring(12, Vector2.ONE * glass_radius * 0.79),
			MeshBatch.ring(12, Vector2.ONE * 0.16)], [0.0, 0.42, 0.69], [IRON, IRON.lightened(0.10)], IRON)
	batch.cylinder(chamber + Vector3.UP * 1.94, 0.148, 0.095, 0.19, OAK, 8)
	batch.cylinder(chamber + Vector3.UP * 2.12, 0.042, 0.012, 0.16, IRON, 6)

	var gallery_base := land.foot(gallery.get_center())
	var lift := land.map.level_height * 0.5
	planks(batch, gallery, gallery_base.y + lift, 0.22, 0.38)
	for x in [gallery.position.x + 0.16, gallery.end.x - 0.16]:
		for z in [gallery.position.y + 0.15, gallery.end.y - 0.15]:
			var p := Vector3(x, gallery_base.y, z)
			batch.timber(p, p + Vector3.UP * lift, 0.20, DARK_WOOD)
	var south := gallery_base.y + lift
	rail(batch, Vector3(gallery.position.x, south, gallery.end.y - 0.11),
		Vector3(gallery.end.x, south, gallery.end.y - 0.11), 0.56, 0.96)
	for edge: float in [gallery.position.x + 0.08, gallery.end.x - 0.08]:
		rail(batch, Vector3(edge, south, gallery.position.y + 0.05), Vector3(edge, south, gallery.end.y - 0.10), 0.57)
	build_gallery_steps(batch, lift)
	var doorway := foot + Vector3(0, 0, radius * 0.87)
	door(batch, doorway, 0.61, 1.07)
	pane(batch, foot + Vector3(0, shaft * 0.79, radius * 0.68), Vector3.BACK, 0.23, 0.41)
	pane(batch, foot + Vector3(-radius * 0.83, shaft * 0.32, 0.04), Vector3.LEFT, 0.22, 0.40)
	attach_occluder(batch, "条纹灯塔与弓手回廊", [
		AABB(foot - Vector3(radius * 0.76, 0, radius * 0.76), Vector3(radius * 1.52, height + 1.2, radius * 1.52)),
		AABB(Vector3(gallery.position.x, south - 0.25, gallery.position.y), Vector3(gallery.size.x, 0.25, gallery.size.y))])
	land.stamp_light(doorway + Vector3.BACK * 0.5, 2.35, 0.37)


func build_gallery_steps(batch: MeshBatch, lift: float) -> void:
	var stairs := land.gallery_stairs
	var at := land.foot(stairs.get_center())
	var stride := stairs.size.x / ArtTerrain.GALLERY_STEPS
	for i in ArtTerrain.GALLERY_STEPS:
		var top := lift * float(i + 1) / ArtTerrain.GALLERY_STEPS
		var x := stairs.position.x + (i + 0.5) * stride
		batch.box(Vector3(x, at.y + top * 0.5, at.z),
			Vector3(stride + 0.005, top, stairs.size.y), OAK.lightened(0.055 * sin(i * 1.27)))
	for z: float in [stairs.position.y + 0.05, stairs.end.y - 0.05]:
		var low := Vector3(stairs.position.x, at.y + 0.46, z)
		var high := Vector3(stairs.end.x, at.y + lift + 0.46, z)
		batch.timber(low, high, 0.085, OAK)
		for i in 3:
			var grip := low.lerp(high, i * 0.5)
			batch.timber(grip - Vector3.UP * 0.45, grip, 0.10, DARK_WOOD)


func build_house(rect: Rect2, label: String, tiles: Color, wall: Color, height: float,
		barracks := false, boathouse := false) -> void:
	var batch := MeshBatch.new()
	var at := land.foot(rect.get_center())
	var span := rect.size
	var front := at.z + span.y * 0.5 - 0.065
	var back := at.z - span.y * 0.5 + 0.074
	var left := at.x - span.x * 0.5 + 0.069
	var right := at.x + span.x * 0.5 - 0.069
	var front_ground := Vector3(at.x, at.y, front)
	if boathouse:
		for x in [left + 0.11, right - 0.11]:
			batch.box(Vector3(x, at.y + height * 0.5, at.z), Vector3(0.24, height, span.y - 0.18), wall)
		batch.box(Vector3(at.x, at.y + height * 0.5, back), Vector3(span.x - 0.18, height, 0.16), DARK_WOOD)
		batch.box(front_ground + Vector3.UP * (height - 0.09), Vector3(span.x - 0.04, 0.23, 0.22), POSTS)
		hull(batch, at + Vector3.UP * 0.06, 1.48, 0.84, false, 0.0)
	else:
		batch.box(at + Vector3.UP * 0.11, Vector3(span.x - 0.064, 0.22, span.y - 0.064), STONE.darkened(0.25))
		batch.box(at + Vector3.UP * ((height + 0.18) * 0.5), Vector3(span.x - 0.16, height - 0.18, span.y - 0.13), wall)
		for row in range(2 if wall == STONE or label == "油库" else 1):
			for i in ceili(span.x * 2.4):
				var f := (i + (0.50 if row % 2 else 0.25)) / ceili(span.x * 2.4)
				var p := Vector3(lerpf(left + 0.11, right - 0.11, f), at.y + 0.14 + row * 0.24, front + 0.025)
				batch.box(p, Vector3(0.24, 0.12, 0.055), STONE.lightened(rng.randf_range(-0.14, 0.15)))
		var door_x := 0.0 if barracks else span.x * 0.17
		door(batch, front_ground + Vector3.RIGHT * door_x, 0.90 if barracks else 0.57, height * 0.77)
		var front_window := front_ground + Vector3(-span.x * 0.25, height * 0.60, 0)
		pane(batch, front_window, Vector3.BACK, 0.64 if barracks else 0.51, 0.39)
		if barracks:
			pane(batch, front_ground + Vector3(span.x * 0.28, height * 0.60, 0), Vector3.BACK, 0.64, 0.39)
			pennant(batch, front_ground + Vector3(0, height * 0.97, 0.17), 0.61, 0.94)
		pane(batch, Vector3(left - 0.019, at.y + height * 0.59, at.z + span.y * 0.11),
			Vector3.LEFT, 0.42, 0.36)
	for x in [left, right]:
		for z in [front, back]:
			var post := Vector3(x, at.y, z)
			batch.timber(post + Vector3.UP * 0.12, post + Vector3.UP * (height + 0.04), 0.15, POSTS)
	if not boathouse:
		batch.timber(Vector3(left, at.y + 0.28, front + 0.036), Vector3(right, at.y + 0.28, front + 0.036), 0.082, POSTS)
		batch.timber(Vector3(left, at.y + height - 0.07, front + 0.04),
			Vector3(right, at.y + height - 0.07, front + 0.04), 0.14, POSTS)
	var rise := 1.06 if barracks else 0.68
	roof(batch, at + Vector3.UP * height, span + Vector2(0.16, 0.18), rise, tiles, wall)
	if not boathouse:
		var chimney := at + Vector3(span.x * 0.32, height + rise - 0.39, -span.y * 0.19)
		batch.box(chimney + Vector3.UP * 0.31, Vector3(0.35, 0.62, 0.35), STONE)
		batch.box(chimney + Vector3.UP * 0.62, Vector3(0.44, 0.15, 0.44), STONE.lightened(0.19))
		batch.box(chimney + Vector3.UP * 0.701, Vector3(0.23, 0.018, 0.23), DARK_WOOD)
	if label == "油库":
		put_lantern(front_ground + Vector3(1.15, 0, 0.41), 1.29)
	if boathouse:
		for x in [-1.16, 1.16]:
			put_lantern(front_ground + Vector3(float(x), 0, 0.22), 1.17, false)
	land.stamp_light(front_ground + Vector3.BACK * 0.48, 2.85 if barracks else 1.95, 0.52 if boathouse else 0.39)
	attach_occluder(batch, label, [AABB(Vector3(left, at.y, back), Vector3(right - left, height + rise, front - back))])


func roof(batch: MeshBatch, at: Vector3, span: Vector2, rise: float, tiles: Color, wall: Color) -> void:
	var half := span * 0.5
	for end: float in [-1.0, 1.0]:
		var eave := at + Vector3(end * (half.x - 0.09), 0, 0)
		batch.face([eave + Vector3.FORWARD * (half.y - 0.09), eave + Vector3.BACK * (half.y - 0.09),
			eave + Vector3.UP * rise], Vector3.RIGHT * end, wall.darkened(0.19))
	for side: float in [-1.0, 1.0]:
		var edge := at + Vector3(0, -0.02, side * half.y)
		var peak := at + Vector3.UP * rise
		var slope_normal := Vector3(0, half.y, side * rise).normalized()
		batch.face([edge - Vector3.RIGHT * half.x, edge + Vector3.RIGHT * half.x, peak + Vector3.RIGHT * half.x,
			peak - Vector3.RIGHT * half.x], slope_normal, tiles.darkened(0.35))
		var courses := ceili(half.y * 3.6)
		for row in courses:
			var near := edge.lerp(peak, float(row) / courses) + slope_normal * 0.050
			var far := edge.lerp(peak, float(row + 1) / courses) + slope_normal * 0.023
			var color := tiles.lightened(0.057 * cos(row * 2.44))
			var a := near - Vector3.RIGHT * half.x
			var b := near + Vector3.RIGHT * half.x
			var setback := far - near
			batch.roof_course([a, b, b + setback, a + setback], slope_normal, color, row)
			batch.face([a - slope_normal * 0.035, b - slope_normal * 0.035, b, a],
				Vector3(0, -0.8, side), color.darkened(0.19))
		batch.timber(edge - Vector3.RIGHT * (half.x + 0.025), edge + Vector3.RIGHT * (half.x + 0.025), 0.093, tiles.darkened(0.18))
	batch.timber(at + Vector3(-half.x - 0.08, rise + 0.023, 0), at + Vector3(half.x + 0.08, rise + 0.023, 0),
		0.15, tiles.lightened(0.14))


func door(batch: MeshBatch, p: Vector3, width: float, height: float) -> void:
	var radius := width * 0.5
	var outline: Array[Vector3] = [p + Vector3(-radius, 0.06, 0.048), p + Vector3(radius, 0.06, 0.048)]
	for i in 7:
		var angle := i * PI / 6.0
		outline.append(p + Vector3(cos(angle) * radius, height - radius * 0.62 + sin(angle) * radius * 0.62, 0.048))
	batch.face(outline, Vector3.BACK, DARK_WOOD)
	for i in 5:
		var x := -radius + width * (i + 0.5) / 5.0
		var tall := height - radius * 0.60 + sqrt(maxf(0.0, 1.0 - (x / radius) ** 2.0)) * radius * 0.57 - 0.039
		batch.box(p + Vector3(x, 0.06 + tall * 0.5, 0.062), Vector3(width / 5.0 - 0.016, tall, 0.025),
			POSTS.lightened(i * 0.033))
	for i in range(2, outline.size()):
		batch.timber(outline[i], outline[i + 1] if i < outline.size() - 1 else outline[0],
			0.072, STONE.darkened(0.17))
	batch.timber(outline[1], outline[2], 0.072, STONE.darkened(0.17))
	batch.box(p + Vector3(width * 0.28, height * 0.48, 0.086), Vector3(0.066, 0.071, 0.035), IRON.lightened(0.26))
	batch.box(p + Vector3(0, 0.052, 0.15), Vector3(width * 1.18, 0.10, 0.30), STONE)


func pane(batch: MeshBatch, p: Vector3, normal: Vector3, width: float, height: float) -> void:
	var tangent := Vector3.UP.cross(normal)
	var axes := Basis(tangent, Vector3.UP, normal)
	batch.box(p + normal * 0.026, Vector3(width + 0.14, height + 0.14, 0.10), DARK_WOOD, axes)
	var glow := p + normal * 0.083
	var half := tangent * width * 0.5
	var high := Vector3.UP * height * 0.5
	batch.face([glow - half - high, glow + half - high, glow + half + high, glow - half + high],
		normal, FLAME, false, true, PackedColorArray([FLAME_CORE, FLAME_CORE, FLAME, FLAME]))
	batch.box(glow, Vector3(width, 0.034, 0.036), POSTS, axes)
	batch.box(glow, Vector3(0.035, height, 0.036), POSTS, axes)
	batch.box(p - high - Vector3.UP * 0.042 + normal * 0.080,
		Vector3(width + 0.20, 0.067, 0.21), STONE.lightened(0.20), axes)


func build_platform(rect: Rect2) -> void:
	var at := land.foot(rect.get_center())
	var level := at.y + ArtTerrain.PLATFORM_LIFT
	planks(props, rect, level, 0.14, 0.27)
	for x: float in [rect.position.x + 0.13, rect.end.x - 0.15]:
		rail(props, Vector3(x, level, rect.position.y), Vector3(x, level, rect.end.y), 0.50)
		for z: float in [rect.position.y + 0.20, rect.end.y - 0.19]:
			var p := Vector3(x, level, z)
			props.timber(p - Vector3.UP * 0.35, p + Vector3.UP * 0.43, 0.13, POSTS)
	rail(props, Vector3(rect.position.x + 0.10, level, rect.end.y - 0.11),
		Vector3(rect.end.x - 0.11, level, rect.end.y - 0.11), 0.43)
	var flag_post := Vector3(rect.end.x - 0.19, level, rect.end.y - 0.14)
	props.timber(flag_post, flag_post + Vector3.UP * 1.18, 0.077, POSTS)
	pennant(props, flag_post + Vector3(-0.17, 1.06, 0.064), 0.34, 0.58)
	brazier(Vector3(rect.position.x + 0.39, level, rect.position.y + 0.41))


func build_yard(rect: Rect2) -> void:
	var y := land.foot(rect.get_center()).y
	for side in 4:
		var across := side % 2 == 0
		var trace := Vector3.RIGHT if across else Vector3.BACK
		var start := Vector3(rect.position.x, y, rect.position.y)
		if side == 1:
			start.x = rect.end.x
		if side == 2:
			start.z = rect.end.y
		var count := ceili((rect.size.x if across else rect.size.y) / 1.44)
		var stride := (rect.size.x if across else rect.size.y) / float(count)
		for i in count + 1:
			var p := start + trace * i * stride
			# The switchback connects through an opening on the west fence.
			if side == 3 and p.z > 17.2 and p.z < 19.9:
				continue
			var flagged := i % 3 == 1
			var height := 1.15 if flagged else 0.57
			props.box(p + Vector3.UP * (height * 0.5), Vector3(0.105, height, 0.105), OAK)
			props.box(p + Vector3.UP * height, Vector3(0.135, 0.054, 0.135), POSTS)
			if i < count and not (side == 3 and p.z + stride > 17.2 and p.z < 19.9):
				for rail_y in [0.20, 0.43]:
					var line := p + Vector3.UP * float(rail_y)
					props.timber(line, line + trace * stride, 0.083, POSTS)
			if flagged:
				var a := p + Vector3.UP * 1.11
				var b := a + trace * 0.65 - Vector3.UP * 0.045
				flags.face([a, b, b - Vector3.UP * 0.43 + trace * 0.04, a - Vector3.UP * 0.37],
					trace.cross(Vector3.UP), Color.WHITE)
	for at: Vector2 in [Vector2(rect.position.x, 16.74), Vector2(rect.position.x, 19.92),
			rect.end - Vector2(1.2, 0)]:
		put_lantern(land.foot(at), 1.13, false)
	net_rack(Vector2(64.45, 13.6), 2.1)
	for i in 3:
		barrel(land.foot(Vector2(69.7 + i * 0.47, 14.1)), 0.22, 0.52)


func build_gate(rect: Rect2) -> void:
	var batch := MeshBatch.new()
	var at := land.foot(rect.get_center())
	var width := rect.size.x
	for i in 11:
		var p := at + Vector3.RIGHT * (((i + 0.5) / 11.0 - 0.5) * width)
		var tall := 1.40 + cos((float(i) - 5.0) * 0.21) * 0.29 + rng.randf_range(-0.065, 0.051)
		var shade := POSTS.lightened(rng.randf_range(-0.09, 0.24))
		batch.box(p + Vector3.UP * (tall * 0.5 - 0.02), Vector3(0.267, tall, 0.296), shade)
		var rim := PackedVector2Array([Vector2(-0.133, -0.147), Vector2(0.133, -0.147),
			Vector2(0.133, 0.147), Vector2(-0.133, 0.147)])
		batch.form(p + Vector3.UP * (tall - 0.02), Basis.IDENTITY,
			[rim, MeshBatch.ring(4, Vector2.ONE * 0.016)], [0.0, 0.34 + rng.randf_range(0, 0.09)],
			[shade.lightened(0.12)], shade)
	for y in [0.51, 1.21]:
		batch.box(at + Vector3(0, y, 0.155), Vector3(width, 0.14, 0.135), DARK_WOOD)
	for x: float in [rect.position.x - 0.07, rect.end.x + 0.07]:
		var p := Vector3(x, at.y, at.z + 0.23)
		put_lantern(p, 1.62)
	gate = attach_occluder(batch, "之字坡削尖木栅")
	gate.set_meta(Occlusion.DAMAGE_ID, "gate")


func build_dock(rect: Rect2, boat_point: Array) -> void:
	var y := land.map.base_height + ArtTerrain.DOCK_LIFT
	planks(props, rect, y, 0.16, 0.27, true)
	for x: float in [rect.position.x + 0.12, rect.end.x - 0.12]:
		for i in 5:
			var p := Vector3(x, y, rect.position.y + 0.19 + i * 1.89)
			props.cylinder(p - Vector3.UP * 0.75, 0.12, 0.11, 1.14, DARK_WOOD.lightened(0.19), 6)
			if i in [2, 4]:
				put_lantern(p, 0.95, false)
	for i in 3:
		barrel(land.foot(Vector2(rect.end.x + 0.54 + i * 0.47, rect.position.y + 0.68)), 0.24, 0.49)
	var market := land.foot(Vector2(78.5, 56.8))
	build_stall(market)
	var small := Vector3(rect.position.x - 0.90, land.map.water_height + 0.055, rect.end.y - 1.5)
	hull(props, small, 1.75, 0.72, false, 0.38)
	boat = Node3D.new()
	boat.name = "东湾撤离帆船"
	boat.position = land.map.vec(boat_point)
	parent.add_child(boat)
	var craft := MeshBatch.new()
	hull(craft, Vector3(0, 0.05, 0), 3.37, 1.24, false, -0.23)
	var mast := Vector3(0, 0.33, 0.03)
	craft.timber(mast, mast + Vector3.UP * 1.92, 0.069, OAK)
	craft.timber(mast + Vector3(0, 1.66, -0.78), mast + Vector3(0, 1.50, 0.80), 0.062, POSTS)
	craft.timber(mast + Vector3(0, 0.54, -0.54), mast + Vector3(0, 0.42, 0.70), 0.052, POSTS)
	for i in 5:
		var f := i / 5.0
		var g := (i + 1.0) / 5.0
		var a := sail_point(mast, f, 0.0)
		var b := sail_point(mast, g, 0.0)
		var c := sail_point(mast, g, 1.0)
		var d := sail_point(mast, f, 1.0)
		var cloth := Color("#bdb29e").darkened(0.035 * (i % 2))
		craft.face([a, b, c, d], Vector3.LEFT, cloth)
		craft.face([a, d, c, b], Vector3.RIGHT, cloth.darkened(0.12))
	for z in [-1.40, 1.39]:
		craft.timber(mast + Vector3.UP * 1.82, Vector3(0, 0.37, z), 0.019, OAK)
	craft.install(boat, "帆、索具与船身", opaque)


func build_stall(at: Vector3) -> void:
	for x in [-0.91, 0.91]:
		for z in [-0.53, 0.53]:
			var p := at + Vector3(x, 0, z)
			props.timber(p, p + Vector3.UP * (1.41 if z < 0 else 1.10), 0.089, POSTS)
	props.box(at + Vector3.UP * 0.48, Vector3(1.85, 0.13, 0.77), OAK)
	for i in 7:
		var x := -0.98 + 0.28 * i
		var a := at + Vector3(x, 1.44, -0.59)
		var b := at + Vector3(x, 1.18, 0.58)
		var e := Vector3.RIGHT * 0.28
		var cloth := ROOFS[1] if i % 2 == 0 else IVORY.darkened(0.13)
		props.face([a, a + e, b + e, b], Vector3.UP, cloth)
		props.face([b, b + e, b + e - Vector3.UP * 0.18, b - Vector3.UP * 0.18],
			Vector3.BACK, cloth)
	for i in 4:
		props.box(at + Vector3(-0.68 + i * 0.44, 0.59, 0.12), Vector3(0.25, 0.17, 0.24),
			POSTS.lightened(rng.randf_range(0, 0.3)))
	put_lantern(at + Vector3(-1.22, 0, 0.43), 0.91, false)


func build_cave(point: Vector3, entrance: bool) -> void:
	var batch := MeshBatch.new()
	var at := land.foot(Vector2(point.x, point.z)) + Vector3(0.48, 0.0, -0.17)
	var scale := 1.0 if entrance else 0.76
	var black := Color("#141626")
	var stone := Color("#676782")
	var arch: Array[Vector3] = [at + Vector3(-0.66, -0.015, 0) * scale, at + Vector3(0.66, -0.015, 0) * scale]
	for i in 7:
		var a := i * PI / 6.0
		arch.append(at + Vector3(cos(a) * 0.66, 0.68 + sin(a) * 0.78, 0) * scale)
	batch.face(arch, Vector3.BACK, black, false, true)
	for i in range(1, arch.size()):
		var from := arch[i]
		var to := arch[i + 1] if i + 1 < arch.size() else arch[0]
		var center := at + Vector3.UP * 0.53 * scale
		var a := from.lerp(to, 0.021)
		var b := from.lerp(to, 0.98)
		var edge_a := a + (a - center).normalized() * 0.37 * scale
		var edge_b := b + (b - center).normalized() * 0.39 * scale
		var tone := stone.lightened(rng.randf_range(-0.13, 0.14))
		batch.face([a, b, edge_b + Vector3.FORWARD * 0.15, edge_a + Vector3.FORWARD * 0.15], Vector3.BACK, tone)
		batch.face([edge_a + Vector3.FORWARD * 0.15, edge_b + Vector3.FORWARD * 0.15,
			edge_b + Vector3.FORWARD * 0.56, edge_a + Vector3.FORWARD * 0.56], (edge_a + edge_b) * 0.5 - center, tone.darkened(0.10))
	for i in 3:
		var p := at + Vector3(0.75 + i * 0.32, -0.02, -0.61 - i * 0.42) * scale
		batch.stone(p, Vector3(1.32, 1.67 + i * 0.27, 1.09) * scale, stone, float(i) * 0.67)
	attach_occluder(batch, "礁石滩海蚀洞入口" if entrance else "东崖海蚀洞出口")


func dress_village() -> void:
	for at: Vector2 in [Vector2(29.1, 44.3), Vector2(52.3, 47.5), Vector2(54.4, 36.65)]:
		net_rack(at, 1.83)
		barrel(land.foot(at + Vector2(1.21, 0.16)), 0.26, 0.58)
	for at: Vector2 in [Vector2(30.6, 43.4), Vector2(39.3, 47.5), Vector2(51.35, 44.9),
		Vector2(59.2, 40.3), Vector2(51.3, 34.8), Vector2(44.6, 35.26)]:
		barrel(land.foot(at), 0.22, 0.54)
	for start: Vector2 in [Vector2(29.4, 45.3), Vector2(35.6, 49.34), Vector2(56.3, 41.53)]:
		for i in 7:
			var p := land.foot(start + Vector2(i * 0.44, sin(i * 0.66) * 0.14))
			props.stone(p, Vector3(0.48, 0.24 + (i % 2) * 0.06, 0.36), STONE, float(i))
	var garden := land.foot(Vector2(55.5, 48.0))
	props.box(garden + Vector3.UP * 0.03, Vector3(2.9, 0.061, 1.9), Color("#4e3e38"))
	for side in [-1.0, 1.0]:
		props.box(garden + Vector3(0, 0.1, side * 0.96), Vector3(3.04, 0.20, 0.17), STONE)
		props.box(garden + Vector3(side * 1.47, 0.1, 0), Vector3(0.15, 0.19, 1.91), STONE)
	for row in 3:
		for column in 6:
			var center := garden + Vector3(-1.08 + column * 0.42, 0.057, -0.59 + row * 0.54)
			props.stone(center, Vector3(0.28, 0.18, 0.23), Color("#68714b"), float(column + row * 3))


func dress_beach() -> void:
	var keel := land.foot(Vector2(17.95, 60.65))
	hull(props, keel + Vector3.UP * 0.14, 2.24, 0.94, true, 0.54)
	for z: float in [-0.57, 0.57]:
		props.timber(keel + Vector3(-0.62, 0, z), keel + Vector3(0.56, 0.26, z), 0.085, DARK_WOOD)
	net_rack(Vector2(17.0, 57.9), 2.5)
	barrel(land.foot(Vector2(23.73, 58.74)), 0.21, 0.48)
	barrel(land.foot(Vector2(23.94, 59.16)), 0.24, 0.55)
	var anchor := land.foot(Vector2(16.1, 61.8))
	var head := anchor + Vector3(0.14, 0.53, -0.42)
	props.timber(anchor + Vector3.UP * 0.065, head, 0.069, IRON)
	props.timber(head + Vector3.LEFT * 0.26, head + Vector3.RIGHT * 0.27, 0.047, IRON)
	for side in [-1.0, 1.0]:
		var a := anchor + Vector3(side * 0.33, 0.061, -0.09)
		props.timber(anchor + Vector3.UP * 0.067, a, 0.051, IRON)
		props.timber(a, anchor + Vector3(side * 0.41, 0.22, -0.21), 0.062, IRON)


func hull(batch: MeshBatch, at: Vector3, length: float, width: float, overturned: bool, yaw: float) -> void:
	var half := width * 0.5
	var bow := length * 0.5
	var rim := PackedVector2Array([Vector2(0, -bow), Vector2(half * 0.77, -bow * 0.65), Vector2(half, -bow * 0.14),
		Vector2(half * 0.92, bow * 0.48), Vector2(half * 0.43, bow * 0.87), Vector2(0, bow),
		Vector2(-half * 0.43, bow * 0.87), Vector2(-half * 0.92, bow * 0.48),
		Vector2(-half, -bow * 0.14), Vector2(-half * 0.77, -bow * 0.65)])
	var axes := Basis(Vector3.UP, yaw)
	if overturned:
		batch.form(at, axes, [rim, scaled_ring(rim, 0.84), scaled_ring(rim, 0.42)],
			[0.0, 0.21, 0.40], [POSTS, OAK], POSTS.lightened(0.20))
		batch.timber(at + axes * Vector3(0, 0.37, -bow * 0.48), at + axes * Vector3(0, 0.37, bow * 0.46), 0.067, DARK_WOOD)
		return
	var inset := scaled_ring(rim, 0.86)
	var bottom := scaled_ring(rim, 0.60)
	for i in rim.size():
		var j := (i + 1) % rim.size()
		var a := at + axes * Vector3(rim[i].x, 0.32 + absf(rim[i].y / bow) * 0.12, rim[i].y)
		var b := at + axes * Vector3(rim[j].x, 0.32 + absf(rim[j].y / bow) * 0.12, rim[j].y)
		var c := at + axes * Vector3(bottom[j].x, 0.036, bottom[j].y)
		var d := at + axes * Vector3(bottom[i].x, 0.036, bottom[i].y)
		var e := at + axes * Vector3(inset[i].x, 0.30, inset[i].y)
		var f := at + axes * Vector3(inset[j].x, 0.30, inset[j].y)
		var outward := axes * Vector3(rim[i].x + rim[j].x, 0, rim[i].y + rim[j].y).normalized()
		batch.face([a, b, c, d], outward, POSTS)
		batch.face([a, b, f, e], Vector3.UP, OAK.lightened(0.12))
		batch.face([e, f, c, d], -outward, DARK_WOOD)
	for z: float in [-bow * 0.41, 0.0, bow * 0.46]:
		batch.box(at + axes * Vector3(0, 0.21, z), Vector3(width * 0.77, 0.087, 0.14), OAK, axes)
	batch.box(at + Vector3.UP * 0.10, Vector3(width * 0.56, 0.061, length * 0.76), POSTS, axes)


func planks(batch: MeshBatch, rect: Rect2, y: float, thickness: float, pitch: float, wide := false) -> void:
	var count := ceili((rect.size.y if wide else rect.size.x) / pitch)
	for i in count:
		var at := rect.get_center()
		var size := rect.size
		var axis := int(wide)
		at[axis] = rect.position[axis] + (i + 0.5) * size[axis] / count
		size[axis] = size[axis] / count - 0.027
		batch.box(Vector3(at.x, y - thickness * 0.5, at.y), Vector3(size.x, thickness, size.y),
			OAK.lightened(rng.randf_range(-0.14, 0.11)))


func circular_rail(batch: MeshBatch, at: Vector3, radius: float, height: float, count: int, color: Color) -> void:
	var circle := MeshBatch.ring(count, Vector2.ONE * radius)
	for i in count:
		var item := circle[i]
		var next := circle[(i + 1) % count]
		var a := at + Vector3(item.x, 0, item.y)
		var b := at + Vector3(next.x, 0, next.y)
		batch.timber(a, a + Vector3.UP * height, 0.060, color)
		for y in [0.25, height]:
			batch.timber(a + Vector3.UP * y, b + Vector3.UP * y, 0.064, color)


func rail(batch: MeshBatch, a: Vector3, b: Vector3, height: float, pitch := 1.05) -> void:
	var count := maxi(1, ceili(a.distance_to(b) / pitch))
	for i in count + 1:
		var post := a.lerp(b, i / float(count))
		batch.timber(post - Vector3.UP * 0.12, post + Vector3.UP * (height + 0.04), 0.107, OAK)
	for y in [height * 0.41, height]:
		batch.timber(a + Vector3.UP * y, b + Vector3.UP * y, 0.081, POSTS)


func barrel(at: Vector3, radius: float, height: float) -> void:
	var rim := MeshBatch.ring(8, Vector2.ONE * radius)
	var end := scaled_ring(rim, 0.81)
	props.form(at, Basis.IDENTITY, [end, rim, rim, end], [0.0, height * 0.22, height * 0.79, height],
		[DARK_WOOD.lightened(0.17), OAK, POSTS.lightened(0.13)], DARK_WOOD)
	for y in [height * 0.23, height * 0.76]:
		var ring := scaled_ring(rim, 1.019)
		for j in ring.size():
			var a := ring[j]
			var b := ring[(j + 1) % ring.size()]
			var p := at + Vector3(a.x, y, a.y)
			var q := at + Vector3(b.x, y, b.y)
			props.face([p, q, q + Vector3.UP * 0.028, p + Vector3.UP * 0.028],
				Vector3(a.x + b.x, 0, a.y + b.y), IRON.lightened(0.38))


func net_rack(location: Vector2, width: float) -> void:
	var at := land.foot(location)
	var a := at + Vector3.LEFT * width * 0.5
	var b := at + Vector3.RIGHT * width * 0.5
	for p in [a, b]:
		props.timber(p, p + Vector3.UP * 1.29, 0.080, POSTS)
	props.timber(a + Vector3.UP * 1.25, b + Vector3.UP * 1.25, 0.045, OAK)
	var rope := Color("#8e7c72")
	for i in 9:
		var f := (i + 0.5) / 9.0
		var start := a.lerp(b, f) + Vector3.UP * (1.02 + absf(f - 0.5) * 0.28)
		props.timber(start, start + Vector3((0.5 - f) * width * 0.51, -0.58, 0.24), 0.018, rope)
	for i in 4:
		var y := (i + 1.0) / 5.0
		for j in 6:
			var p := net_point(a, b, j / 6.0, y)
			var q := net_point(a, b, (j + 1.0) / 6.0, y)
			var width_axis := Vector3.UP * 0.019
			props.face([p, q, q + width_axis, p + width_axis], Vector3.BACK, rope)
			props.face([p, p + width_axis, q + width_axis, q], Vector3.FORWARD, rope)


func put_lantern(at: Vector3, height: float, post := true) -> void:
	var p := at + Vector3.UP * height
	if post:
		props.timber(at, p + Vector3.UP * 0.13, 0.088, DARK_WOOD)
		props.box(at + Vector3.UP * 0.07, Vector3(0.24, 0.14, 0.24), STONE)
	props.box(p, Vector3(0.19, 0.26, 0.19), FLAME, Basis.IDENTITY, true)
	for x in [-0.100, 0.10]:
		for z in [-0.100, 0.10]:
			props.box(p + Vector3(x, 0, z), Vector3(0.028, 0.29, 0.028), IRON)
	props.box(p - Vector3.UP * 0.15, Vector3(0.25, 0.052, 0.25), DARK_WOOD)
	props.cylinder(p + Vector3.UP * 0.13, 0.173, 0.039, 0.14, POSTS, 4)
	props.box(p + Vector3(0, -0.02, 0.097), Vector3(0.095, 0.145, 0.009), FLAME_CORE, Basis.IDENTITY, true)
	land.stamp_light(at + Vector3.BACK * 0.15, 2.45, 0.56)


func brazier(at: Vector3) -> void:
	props.cylinder(at - Vector3.UP * 0.05, 0.32, 0.35, 0.21, STONE, 8)
	props.cylinder(at + Vector3.UP * 0.16, 0.29, 0.35, 0.13, IRON, 8)
	for i in 4:
		var f := Vector2.from_angle(i * TAU / 4.0)
		props.cylinder(at + Vector3(f.x * 0.16, 0.23, f.y * 0.16), 0.113, 0.021, 0.29 + i * 0.044,
			FLAME if i % 2 else FLAME_CORE, 4, true)
	land.stamp_light(at, 2.7, 0.55)


func pennant(batch: MeshBatch, p: Vector3, width: float, height: float) -> void:
	var horizontal := Vector3.RIGHT * width * 0.5
	var low := p - Vector3.UP * height
	var red := Color("#932c45")
	batch.face([p - horizontal, p + horizontal, low + horizontal, low + Vector3.UP * (height * 0.16), low - horizontal],
		Vector3.BACK, red)
	batch.face([p - horizontal, low - horizontal, low + Vector3.UP * (height * 0.16), low + horizontal, p + horizontal],
		Vector3.FORWARD, red.darkened(0.14))
	var badge := p + Vector3(0, -height * 0.36, 0.007)
	batch.face([badge + Vector3.UP * height * 0.14, badge + horizontal * 0.38, badge - Vector3.UP * height * 0.14,
		badge - horizontal * 0.38], Vector3.BACK, Color("#e0ac78"))


func attach_occluder(batch: MeshBatch, label: String, boxes: Array = []) -> MeshInstance3D:
	var node := batch.install(parent, label, opaque)
	node.add_to_group(Occlusion.GROUP)
	if not boxes.is_empty():
		node.set_meta(Occlusion.BOXES, boxes)
	return node


static func scaled_ring(rim: PackedVector2Array, factor: float) -> PackedVector2Array:
	return Transform2D(0, Vector2.ONE * factor, 0, Vector2.ZERO) * rim


static func sail_point(at: Vector3, u: float, v: float) -> Vector3:
	return at + Vector3(sin(u * PI) * 0.43 * sin(0.4 + v * 2.34), lerpf(0.50, 1.57, v) + 0.15 * (0.5 - u),
		lerpf(-0.74, 0.76, u) * lerpf(0.78, 1.0, v))


static func net_point(a: Vector3, b: Vector3, f: float, y: float) -> Vector3:
	var start := a.lerp(b, f)
	return start + Vector3((0.5 - f) * a.distance_to(b) * 0.51 * y, 1.02 + absf(f - 0.5) * 0.28 - y * 0.58, y * 0.24)
