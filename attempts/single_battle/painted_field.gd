extends Node3D
## 灰盒沿用原型的通行格，使用样张的地面与海面材质。
const Ink = preload("res://attempts/single_battle/style_frame/ink_mesh.gd")
const Map = preload("res://attempts/single_battle/siege_map.gd")
const INK_SHADER = preload("res://attempts/single_battle/style_frame/ink.gdshader")
const SEA_SHADER = preload("res://attempts/single_battle/style_frame/sea.gdshader")
const Occlusion := preload("camera/building_occlusion.gd")
const DEPLOYMENT_FLASH = preload("res://attempts/single_battle/camera/deployment_shade.gdshader")
const GreyTideArt = preload("res://attempts/single_battle/map_style/full_map.tscn")
const FullMap = preload("res://attempts/single_battle/map_style/full_map.gd")
const DEPLOYMENT_FLASH_SECONDS := 0.4
const DEPLOYMENT_MASK_SCALE := 16
const DEPLOYMENT_HINT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D allowed_mask : filter_linear_mipmap, repeat_disable;
uniform vec2 mask_size;
uniform float edge_lod;
uniform vec4 tint : source_color;
uniform float fill_alpha;
uniform float edge_alpha;
uniform float strength;
varying vec3 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Grey Tide terrain batches carry baked vertex colors without normals.
	vec3 face = cross(dFdx(ground_position), dFdy(ground_position));
	vec2 uv = (ground_position.xz + vec2(1.0)) / mask_size;
	float coverage = textureLod(allowed_mask, uv, 0.0).r;
	if (coverage <= 0.0 || abs(face.y) < length(face) * 0.1) {
		discard;
	}
	float neighborhood = textureLod(allowed_mask, uv, edge_lod).r;
	float edge = smoothstep(0.0, 0.45, 1.0 - neighborhood);
	float weight = strength * coverage * mix(fill_alpha, edge_alpha, edge);
	ALBEDO = tint.rgb;
	ALPHA = clamp(weight, 0.0, 1.0);
}
"""
const LighthouseMap := preload("map_style/lighthouse_art/lighthouse_map.gd")
const LighthouseLamp := preload("fx/lighthouse_lamp.gd")
const SHORE_REACH := 3.0
# Gate fissures use fractions of the doorway width and height, with a width multiplier at each bend.
const GATE_FISSURES := [
	[Vector3(-0.44, 0.68, 0.10), Vector3(-0.29, 0.53, 0.95), Vector3(-0.32, 0.43, 1.0),
		Vector3(-0.19, 0.33, 0.85), Vector3(-0.14, 0.19, 0.06)],
	[Vector3(0.43, 0.65, 0.10), Vector3(0.28, 0.52, 0.94), Vector3(0.30, 0.42, 1.0),
		Vector3(0.15, 0.30, 0.90), Vector3(0.10, 0.18, 0.06)],
	[Vector3(0.15, 0.71, 0.08), Vector3(0.03, 0.62, 1.02), Vector3(0.08, 0.54, 0.98),
		Vector3(-0.03, 0.43, 0.05)],
]

signal structure_hit(id: String, center: Vector3, tangent: Vector3, normal: Vector3, width: float)
signal structure_breached(id: String, center: Vector3, tangent: Vector3, normal: Vector3, width: float)
enum Damage { INTACT, CRACKED, SHATTERED, BROKEN }

class DamageMarks extends RefCounted:
	var center: Vector3
	var tangent: Vector3
	var normal: Vector3
	var width: float
	var hp: float
	var maximum: float
	var stage: Damage
	var next_chip := 0.0
	var cracks: MeshInstance3D
	var chips: MeshInstance3D

var world
var occluder_material := ShaderMaterial.new()
var ink := ShaderMaterial.new()
var sea := ShaderMaterial.new()
var imported: Node3D
var grey_tide: FullMap
var lighthouse_art: LighthouseMap
var structures := {}
var banners := {}
var ship: Node3D
var ship_origin := Vector3.ZERO
var last_topology := {}
var sprite_light := Color.WHITE
var ground_mesh: MeshInstance3D
var water_mesh: MeshInstance3D
var fallback_roads: MeshInstance3D
var deployment_flash_material := ShaderMaterial.new()
var deployment_flash_area: Map.DeploymentArea
var deployment_flash_region := -1
var deployment_flash_left := 0.0
var deployment_hint_settings: Dictionary
var deployment_hint_material: ShaderMaterial
var deployment_hint_area: Map.DeploymentArea
var deployment_hint_strength := 0.0
var deployment_hint_elapsed := 0.0
var deployment_hint_masks := {}
var deployment_hint_surfaces: Array[GeometryInstance3D] = []
var deployment_hint_water: MeshInstance3D
var damage_marks: Dictionary[String, DamageMarks] = {}
var damage_feedback: Dictionary
var lighthouse_view: Dictionary
var lamp: LighthouseLamp
var beam_ground: Ink
var courtyard_flag: StandardMaterial3D
var fence_offset := 0.0

func setup(main, lighthouse_settings: Dictionary = {}) -> void:
	world = main
	lighthouse_view = lighthouse_settings
	ink.shader = INK_SHADER
	occluder_material.shader = Occlusion.SHADER
	sea.shader = SEA_SHADER
	var scene_path: String = world.params.view.get("terrain_scene", "")
	if world.terrain.lighthouse and not world.args.has("graybox"):
		build_lighthouse_art()
	elif world.terrain.level_height > 0 or world.args.has("graybox") or scene_path.is_empty():
		build_fallback()
	elif scene_path == GreyTideArt.resource_path:
		grey_tide = GreyTideArt.instantiate()
		add_child(grey_tide)
		grey_tide.setup(world.params.map, world.params.phase_b.breakable_walls)
		ground_mesh = grey_tide.land.ground_mesh
		water_mesh = grey_tide.land.water_mesh
	else:
		imported = (load(scene_path) as PackedScene).instantiate() as Node3D
		add_child(imported)
		ground_mesh = imported.get_node("Coast, slopes and roads")
		water_mesh = imported.get_node("Tide and surf")
	build_banners()
	if world.capture_mode and world.args.get("capture") in ["t111", "t113"]:
		world.capture_mode = false
		world.set_process(false)
		var script := "greytide_capture" if world.args.capture == "t113" else "map_capture"
		var capture = load("res://attempts/single_battle/tests/" + script + ".gd").new()
		add_child(capture)
		capture.call_deferred("run", world)

func display_position(point: Vector3) -> Vector3:
	if grey_tide != null:
		point.y += maxf(grey_tide.settlement.deck_lift(point),
			grey_tide.land.paving_lift(Vector2(point.x, point.z)))
	elif world.terrain.lighthouse and world.terrain.in_rect(point, world.lighthouse.gallery_rect):
		point.y += world.terrain.level_height * 0.5
	elif lighthouse_art != null:
		point.y += lighthouse_art.land.surface_lift(point)
	return point

func walking_surface(point: Vector3) -> Vector3:
	point.y = world.terrain.height_at(point)
	return display_position(point)


func blood_surface(point: Vector3) -> Vector3:
	if not world.terrain.is_land_at(point):
		return Vector3.INF
	if grey_tide != null and not grey_tide.land.is_dry(Vector2(point.x, point.z)) \
			and grey_tide.settlement.deck_lift(point) <= 0.0:
		return Vector3.INF
	return walking_surface(point)


func build_fallback() -> void:
	var map = world.terrain
	var cfg: Dictionary = world.params.map
	build_water()
	var land := Ink.new()
	var paths := Ink.new()
	if map.lighthouse:
		beam_ground = Ink.new()
	for z in map.depth:
		for x in map.width:
			var tile := Vector2i(x, z)
			if map.land[map.index(tile)] != 0:
				paint_tile(land, tile)
	if map.lighthouse:
		paint_graybox_mainland(land)
	for route in (cfg.routes if map.level_height <= 0 else {}):
		var points: Array = cfg.routes[route]
		for i in range(1, points.size()):
			var from: Vector3 = map.vec(points[i - 1])
			var to: Vector3 = map.vec(points[i])
			var length := ceili(from.distance_to(to) * 2.0)
			for n in length:
				var p := from.lerp(to, float(n) / maxf(1.0, length))
				if map.is_walkable_at(p):
					p.y = map.height_at(p) + 0.014
					paths.stroke(p, p.move_toward(to + Vector3.UP * p.y, 0.6), 0.72, Color("#938473"))
	ground_mesh = land.instance(self, "海岸与坡地", ink)
	if map.level_height <= 0:
		fallback_roads = paths.instance(self, "道路", ink)
	for id in ["gate", "weak"]:
		var rect: Array = cfg.gate_rect if id == "gate" else cfg.weak_rect
		if map.lighthouse and id == "weak":
			continue
		structures[id] = wall(rect, Color("#665347") if id == "gate" else Color("#776c62"), id)
	for id in world.phase_b.walls:
		if not structures.has(id):
			structures[id] = wall(world.phase_b.walls[id].rect, Color("#75716b"), id)
	var occupied := {}
	for index in cfg.wall_rects.size():
		var rect: Array = cfg.wall_rects[index]
		var along_x: bool = rect[2] >= rect[3]
		var segments := {}
		for t in map.rect_cells(rect):
			var p := Vector3(t.x + 0.5, 0, t.y + 0.5)
			if structures_at(p) or occupied.has(t):
				continue
			occupied[t] = true
			var axis := 0 if along_x else 1
			var part := floori((t[axis] - float(rect[axis])) / 6.0)
			if not segments.has(part):
				segments[part] = Ink.new()
			var body: Ink = segments[part]
			p.y = map.height_at(p) + 0.85
			var foot := p.y - 0.85 if map.is_land_at(p) else -0.24
			var top := p.y + 0.85
			body.block(Vector3(p.x, (top + foot) * 0.5, p.z), Vector3(1, top - foot, 1), Color("#6d6b67"))
			body.block(p + Vector3.UP * 0.87, Vector3(0.9, 0.17, 1.06), Color("#9a9080"))
		for part: int in segments:
			add_occluder(segments[part], "Wall_%d_%d" % [index, part])
	var props := Ink.new()
	for key in ["port", "cave_a", "cave_b"]:
		if key != "port" and not cfg.cave_enabled:
			continue
		var p: Vector3 = map.vec(cfg[key])
		p.y = map.height_at(p)
		if key == "port":
			if map.lighthouse:
				var dock: Array = cfg.dock_rect
				props.block(Vector3(dock[0] + dock[2] * 0.5, p.y, dock[1] + dock[3] * 0.5),
					Vector3(dock[2], 0.18, dock[3]), Color("#776553"))
			else:
				props.block(p + Vector3(1.45, -0.04, 0), Vector3(3.68, 0.19, 2.2), Color("#776553"))
		else:
			props.block(p + Vector3(0.49, 0.31, 0), Vector3(0.35, 0.62, 0.74), Color("#232b31"))
	var scene_path: String = world.params.view.get("terrain_scene", "")
	for rect: Array in world.params.deployment.get("scene_footprints", {}).get(scene_path, []) + cfg.get("building_rects", []):
		if map.lighthouse and rect == world.lighthouse.tower_rect:
			continue
		var p := Vector3(float(rect[0]) + float(rect[2]) * 0.5, 0, float(rect[1]) + float(rect[3]) * 0.5)
		var height := 1.25 if map.lighthouse else 0.64
		p.y = map.height_at(p) + height * 0.5
		var building := Ink.new()
		building.block(p, Vector3(float(rect[2]), height, float(rect[3])), Color("#66615b"))
		add_occluder(building, "Building")
	props.instance(self, "码头与山洞", ink)
	ship = Node3D.new()
	ship_origin = map.vec(cfg.boat)
	ship.position = ship_origin
	add_child(ship)
	var hull := Ink.new()
	hull.block(Vector3(0, 0.12, 0), Vector3(1.24, 0.44, 3.05), Color("#635149"), 0.42)
	hull.block(Vector3(0, 0.97, 0), Vector3(0.095, 1.60, 0.095), Color("#917d63"))
	hull.quad(Vector3(0, 0.66, -0.95), Vector3(0, 0.63, 0.87),
		Vector3(0, 1.57, 0.50), Vector3(0, 1.65, -0.28), Color("#9e9985"))
	hull.instance(ship, "撤离船", ink)
	if map.lighthouse:
		build_lighthouse()

func build_lighthouse_art() -> void:
	lighthouse_art = LighthouseMap.new()
	add_child(lighthouse_art)
	lighthouse_art.setup(world.terrain, lighthouse_view, float(world.params.reinforcements.spawn[0]) + 0.5)
	var land := lighthouse_art.land
	var settlement := lighthouse_art.settlement
	ground_mesh = land.ground
	water_mesh = land.water
	structures.gate = settlement.gate
	ship = settlement.boat
	ship_origin = ship.position
	courtyard_flag = settlement.flag_material
	lamp = LighthouseLamp.new()
	add_child(lamp)
	lamp.setup(world, settlement.lamp_position, settlement.lamp_material, lighthouse_view, null,
		[land.ground_material, land.water_material], settlement.oil_smoke_origin)


func build_lighthouse() -> void:
	var map: Map = world.terrain
	var cfg: Dictionary = world.lighthouse
	var tower := Vector3(world.beam_origin.x, 0, world.beam_origin.y)
	tower.y = map.height_at(tower)
	var height := float(cfg.tower_height)
	var body := Ink.new()
	body.block(tower + Vector3.UP * (height - 1.1) * 0.5, Vector3(4, height - 1.1, 4), Color("#e1ded1"))
	body.block(tower + Vector3.UP * (height + 0.6), Vector3(4.3, 0.6, 4.3), Color("#56616b"))
	add_occluder(body, "灯塔")
	var light := MeshInstance3D.new()
	var glass := BoxMesh.new()
	glass.size = Vector3(3.3, 1.4, 3.3)
	light.mesh = glass
	light.position = tower + Vector3.UP * (height - 0.4)
	var lantern := solid(Color(lighthouse_view.lamp_color))
	light.material_override = lantern
	add_child(light)
	var ground_props := Ink.new()
	var gallery: Array = cfg.gallery_rect
	var deck_height := map.level_height * 0.5
	ground_props.block(Vector3(gallery[0] + gallery[2] * 0.5, tower.y + deck_height * 0.5, gallery[1] + gallery[3] * 0.5),
		Vector3(gallery[2], deck_height, gallery[3]), Color("#a39b89"))
	for rect: Array in cfg.archer_platforms:
		var p := Vector3(rect[0] + rect[2] * 0.5, 0, rect[1] + rect[3] * 0.5)
		p.y = map.height_at(p) + 0.025
		ground_props.block(p, Vector3(rect[2], 0.05, rect[3]), Color("#a39b89"))
	for x in range(2, map.width, 3):
		if absf(x - float(world.params.reinforcements.spawn[0])) < 4.0:
			continue
		var p := Vector3(x, 0, 2.8 + sin(x * 2.3) * 1.4)
		p.y = map.height_at(p)
		ground_props.block(p + Vector3.UP * 0.9, Vector3(0.4, 1.8, 0.4), Color("#594f49"))
		ground_props.block(p + Vector3.UP * 1.9, Vector3(1.7, 1.8, 1.5), Color("#4b625b"), 0.3)
	ground_props.instance(self, "回廊、弓手台与北缘树林", ink)
	lamp = LighthouseLamp.new()
	add_child(lamp)
	var projection := beam_ground.instance(lamp, "光束地面投影", lamp.ground_material)
	lamp.setup(world, light.position, lantern, lighthouse_view, projection)
	beam_ground = null
	build_courtyard_flags()

func paint_graybox_mainland(mesh: Ink) -> void:
	var map: Map = world.terrain
	var y := map.top_height
	mesh.quad(Vector3(-100, y, -105), Vector3(map.width + 100, y, -105),
		Vector3(map.width, y, 0), Vector3(0, y, 0), Color("#333e3b"))
	var road_x := float(world.params.reinforcements.spawn[0]) + 0.5
	var road_y := y + 0.025
	mesh.quad(Vector3(road_x - 2, road_y, -28), Vector3(road_x + 2, road_y, -28),
		Vector3(road_x + 1.3, road_y, 9), Vector3(road_x - 1.3, road_y, 9), Color("#746653"))

func build_courtyard_flags() -> void:
	var rect: Array = world.params.map.keep_courtyard
	var corner := Vector2(rect[0], rect[1]) + Vector2.ONE * 0.35
	var extent := Vector2(rect[2], rect[3]) - Vector2.ONE * 0.70
	var poles := Ink.new()
	var cloth := Ink.new()
	var origin := Vector3(corner.x, 0, corner.y)
	for side in 4:
		var horizontal := side % 2 == 0
		var along := Vector3.RIGHT if horizontal else Vector3.BACK
		var start := origin + (Vector3.BACK * extent.y if side == 2 else Vector3.RIGHT * extent.x if side == 1 else Vector3.ZERO)
		var length := extent.x if horizontal else extent.y
		var count := ceili(length / 3.6)
		for i in count:
			var p := start + along * (float(i) + 0.5) / count * length
			p.y = world.terrain.height_at(p)
			poles.block(p + Vector3.UP * 0.59, Vector3(0.055, 1.18, 0.055), Color("#877962"))
			var flag := p + Vector3.UP * 1.13
			cloth.quad(flag, flag + along * 0.65 - Vector3.UP * 0.095,
				flag + along * 0.58 - Vector3.UP * 0.43, flag - Vector3.UP * 0.43, Color.WHITE)
	poles.instance(self, "院子旗杆", ink)
	courtyard_flag = solid(Color(lighthouse_view.banner_defender))
	cloth.instance(self, "院子占领旗", courtyard_flag)


func paint_tile(mesh, tile: Vector2i) -> void:
	var map = world.terrain
	var p := Vector3(tile.x + 0.5, 0, tile.y + 0.5)
	var y: float = map.height_at(p)
	var variation := 0.025 * sin(tile.x * 1.81 + tile.y * 0.713)
	var color := Color("#636853")
	if map.lighthouse:
		var index: int = map.index(tile)
		color = Color(lighthouse_view.terrace_colors[map.levels[index]])
		if map.ramp_ids[index] >= 0:
			color = Color(lighthouse_view.ramp_color)
		elif tile.y < 6 and map.blocked[index] != 0:
			color = Color("#485550")
		elif not map.rock_cells.is_empty() and map.rock_cells[index] != 0:
			color = Color(lighthouse_view.cliff_color).lightened(0.16)
		elif map.zone_at(p) == "reef":
			color = Color(lighthouse_view.reef_color)
	elif map.level_height > 0:
		var palette := [Color("#8b7f62"), Color("#677e76"), Color("#7d8893"), Color("#8a8390")]
		color = palette[roundi((y - float(map.cfg.base_height)) / map.level_height)]
		if map.on_ramp(p):
			color = Color("#ab9472")
	elif map.in_rect(p, map.cfg.highland_rect):
		color = Color("#555f58")
	elif map.in_rect(p, map.cfg.keep_rect):
		color = Color("#79736a")
	elif tile.y >= 40:
		color = Color("#72695a")
	var corners: Array[Vector3] = [Vector3(tile.x, y, tile.y), Vector3(tile.x + 1, y, tile.y),
		Vector3(tile.x + 1, y, tile.y + 1), Vector3(tile.x, y, tile.y + 1)]
	if map.level_height > 0:
		for i in corners.size():
			corners[i].y = map.height_in_tile(tile, corners[i])
	mesh.quad(corners[0], corners[1], corners[2], corners[3], color.lightened(variation))
	if map.lighthouse:
		var ramp: int = map.ramp_ids[map.index(tile)]
		if ramp >= 0:
			var across := int(map.ramps[ramp].axis == "x")
			var left := corners[0].lerp(corners[3 - 2 * across], 0.32)
			var right := corners[1 + 2 * across].lerp(corners[2], 0.32)
			var forward := (corners[3 - 2 * across] - corners[0]) * 0.16
			mesh.quad(left + Vector3.UP * 0.012, right + Vector3.UP * 0.012,
				right + forward + Vector3.UP * 0.012, left + forward + Vector3.UP * 0.012, Color(lighthouse_view.ramp_stripe_color))
		if corners.any(func(c: Vector3): return c.y <= map.base_height + map.level_height):
			beam_ground.quad(corners[0], corners[1], corners[2], corners[3], Color.WHITE)
	for direction: Vector2i in map.DIRS:
		if map.lighthouse and tile.y == 0 and direction == Vector2i.UP:
			continue
		var q := tile + direction
		var edge := p + Vector3(direction.x, 0, direction.y) * 0.5
		edge.y = y
		var side := Vector3(direction.y, 0, -direction.x) * 0.5
		var left := edge - side
		var right := edge + side
		if map.level_height > 0:
			left.y = map.height_in_tile(tile, left)
			right.y = map.height_in_tile(tile, right)
		var low_left := Vector3(left.x, -0.36, left.z)
		var low_right := Vector3(right.x, -0.36, right.z)
		if map.in_bounds(q) and map.land[map.index(q)] != 0:
			if map.level_height > 0:
				low_left.y = minf(left.y, map.height_in_tile(q, left))
				low_right.y = minf(right.y, map.height_in_tile(q, right))
			else:
				var neighbor: float = map.height_at(p + Vector3(direction.x, 0, direction.y))
				low_left.y = minf(y, neighbor)
				low_right.y = low_left.y
		if low_left.y < left.y - 0.001 or low_right.y < right.y - 0.001:
			var face := Color("#4f5359") if map.level_height > 0 else color.darkened(0.23)
			if map.lighthouse:
				face = Color(lighthouse_view.cliff_color).darkened(0.08 if direction.x != 0 else 0.0)
				if maxf(left.y - low_left.y, right.y - low_right.y) >= map.level_height * 0.5:
					var inset := Vector3(direction.x, 0, direction.y) * float(lighthouse_view.cliff_rim_width)
					var inner_left := left - inset
					var inner_right := right - inset
					inner_left.y = map.height_in_tile(tile, inner_left)
					inner_right.y = map.height_in_tile(tile, inner_right)
					var lift := Vector3.UP * 0.014
					mesh.quad(left + lift, right + lift, inner_right + lift, inner_left + lift, Color(lighthouse_view.cliff_rim_color))
			mesh.quad(left, right, low_right, low_left, face.lightened(variation))

func build_banners() -> void:
	var poles := Ink.new()
	for id in world.zones:
		var p: Vector3 = world.zone_point(id)
		p.y = world.terrain.height_at(p)
		poles.block(p + Vector3.UP * 0.94, Vector3(0.09, 1.88, 0.09), Color("#9b8970"))
		var node := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2(0.96, 0.50)
		node.mesh = mesh
		node.material_override = solid(Color("#bc9873"))
		node.position = p + Vector3(0.46, 1.61, 0)
		banners[id] = node
		add_child(node)
	poles.instance(self, "战区旗杆", ink)

func structures_at(p: Vector3) -> bool:
	var map = world.terrain
	var cfg: Dictionary = world.params.map
	if map.in_rect(p, cfg.gate_rect) or map.in_rect(p, cfg.weak_rect):
		return true
	for info in world.phase_b.walls.values():
		if map.in_rect(p, info.rect):
			return true
	return false

func wall(rect: Array, color: Color, id: String) -> Node3D:
	var map = world.terrain
	var p := Vector3(float(rect[0]) + float(rect[2]) * 0.5, 0, float(rect[1]) + float(rect[3]) * 0.5)
	p.y = map.height_at(p)
	var mesh := Ink.new()
	var width := float(rect[2])
	var depth := float(rect[3])
	if map.lighthouse and id == "gate":
		for i in int(width * 3.0):
			var x := (float(i) + 0.5) / (width * 3.0) * width - width * 0.5
			mesh.block(p + Vector3(x, 0.79, 0), Vector3(0.25, 1.58, 0.30), color.lightened((i % 3) * 0.06))
		mesh.block(p + Vector3(0, 0.53, 0.16), Vector3(width, 0.14, 0.12), color.darkened(0.22))
		mesh.block(p + Vector3(0, 1.20, 0.16), Vector3(width, 0.14, 0.12), color.darkened(0.22))
		var fence := add_occluder(mesh, id)
		fence.set_meta(Occlusion.DAMAGE_ID, id)
		return fence
	mesh.block(p + Vector3.UP * 0.86, Vector3(width, 1.72, depth), color)
	var count := int(maxf(width, depth) * 2.0)
	for i in count:
		var offset := (float(i) + 0.5) / count - 0.5
		var direction := Vector3.RIGHT * width if width >= depth else Vector3.BACK * depth
		mesh.block(p + direction * offset + Vector3.UP * 1.72,
			Vector3(0.22 if width >= depth else width, 0.29, depth if width >= depth else 0.22), color.lightened(0.13))
	var structure := add_occluder(mesh, id)
	structure.set_meta(Occlusion.DAMAGE_ID, id)
	return structure


func add_occluder(ink_mesh: Ink, label: String) -> MeshInstance3D:
	var mesh := ink_mesh.instance(self, label, occluder_material)
	mesh.add_to_group(Occlusion.GROUP)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh


func build_water() -> void:
	var map = world.terrain
	var size := Vector2i(map.width, map.depth)
	var image := Image.create_empty(size.x + 2, size.y + 2, false, Image.FORMAT_R8)
	for z in range(-1, size.y + 1):
		for x in range(-1, size.x + 1):
			var distance := SHORE_REACH
			for dy in range(-3, 4):
				for dx in range(-3, 4):
					var q := Vector2i(x + dx, z + dy)
					if q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y and map.land[map.index(q)] != 0:
						distance = minf(distance, maxf(0.0, Vector2(dx, dy).length() - 0.48))
			image.set_pixel(x + 1, z + 1, Color(distance / SHORE_REACH, 0, 0))
	sea.set_shader_parameter("shore_field", ImageTexture.create_from_image(image))
	sea.set_shader_parameter("shore_origin", -Vector2.ONE)
	sea.set_shader_parameter("shore_size", Vector2(size + Vector2i(2, 2)))
	sea.set_shader_parameter("shore_reach", SHORE_REACH)
	water_mesh = MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(240, 240)
	water_mesh.mesh = mesh
	water_mesh.material_override = sea
	water_mesh.position = Vector3(size.x * 0.5, map.water_height, size.y * 0.5)
	add_child(water_mesh)

func sync(camera_axes := Basis.IDENTITY) -> void:
	var hour := clampf(world.time / float(world.params.simulation.night_seconds), 0.0, 1.0)
	var dawn := smoothstep(0.30, 1.0, hour)
	for id in banners:
		banners[id].material_override.albedo_color = Color("#65b6a0") if world.zones[id].owner == "ghost" else Color("#bd9974")
	if grey_tide != null:
		grey_tide.set_ripple_clock(world.time)
		grey_tide.settlement.sync(world)
		return
	var sail_seconds := float(world.params.retreat.boat_sail_seconds)
	var sailing := clampf(world.time - world.boat_depart_at, 0.0, sail_seconds) if world.retreat_started else 0.0
	if lighthouse_art != null:
		sprite_light = Color("#d9deee").lerp(Color("#fff1d5"), dawn)
		lighthouse_art.set_ripple_clock(world.time)
		structures.gate.visible = not world.terrain.gate_open
		sync_lighthouse(camera_axes)
		ship.position.x = ship_origin.x + sailing * 2.5
		return
	var midnight := smoothstep(0.0, 0.27, hour) * (1.0 - dawn)
	sprite_light = Color("#c6ccdb").lerp(Color("#fff1d5"), dawn)
	var exposure := Vector3(0.74, 0.84, 0.98).lerp(Vector3(0.61, 0.74, 0.90), midnight)
	exposure = exposure.lerp(Vector3(1.17, 1.16, 1.11), dawn)
	ink.set_shader_parameter("exposure", exposure)
	ink.set_shader_parameter("air", Vector3(0.027, 0.046, 0.066).lerp(Vector3(0.071, 0.074, 0.076), dawn))
	if imported != null:
		imported.set_time(hour)
		sync_structure("gate", "broken" if world.terrain.gate_broken else "open" if world.terrain.gate_open else "closed")
		sync_structure("weak_wall", "breached" if world.terrain.weak_broken else "intact")
		for id in world.phase_b.walls:
			sync_structure(id, "breached" if world.phase_b.walls[id].broken else "intact")
		imported.set_boat_progress(sailing / sail_seconds)
		return
	sea.set_shader_parameter("clock", world.time)
	sea.set_shader_parameter("dawn", dawn)
	sea.set_shader_parameter("water", Color("#283e4b").lerp(Color("#203647"), midnight).lerp(Color("#526974"), dawn))
	sea.set_shader_parameter("headland", Color("#465767").lerp(Color("#798b94"), dawn))
	sea.set_shader_parameter("horizon", Color("#637081").lerp(Color("#f9f4e9"), dawn))
	sea.set_shader_parameter("shallows", Color("#455958").lerp(Color("#78887b"), dawn))
	sea.set_shader_parameter("froth", Color("#869f98").lerp(Color("#b7bfa9"), dawn))
	structures.gate.visible = not world.terrain.gate_open
	if structures.has("weak"):
		structures.weak.visible = not world.terrain.weak_broken
	if lamp != null:
		sync_lighthouse(camera_axes)
	for id in world.phase_b.walls:
		structures[id].visible = not world.phase_b.walls[id].broken
	ship.position.x = ship_origin.x + sailing * 2.5

func sync_lighthouse(camera_axes: Basis) -> void:
	lamp.sync(camera_axes)
	var state: Dictionary = world.zones.keep
	var progress := 1.0 - float(state.retake) / float(world.params.capture.defender_seconds) if state.owner == "ghost" \
		else float(state.progress) / float(world.params.capture.seconds)
	var tint := Color(lighthouse_view.banner_defender).lerp(Color(lighthouse_view.banner_undead), clampf(progress, 0.0, 1.0))
	if courtyard_flag.albedo_color != tint:
		courtyard_flag.albedo_color = tint


func sync_structure(id: String, state: String) -> void:
	if last_topology.get(id) != state:
		imported.set_structure_state(id, state)
		last_topology[id] = state

func shake_fence(age: float) -> void:
	var offset := 0.0
	if age < 0.14 and not world.terrain.gate_broken:
		offset = sin(0.85 + age * 85.0) * 0.10 * (1.0 - age / 0.14)
	if offset == fence_offset:
		return
	fence_offset = offset
	structures.gate.position.z = offset
	if damage_marks.has("gate"):
		damage_marks.gate.cracks.position.z = offset
		damage_marks.gate.chips.position.z = offset

func setup_damage(feedback: Dictionary) -> void:
	damage_feedback = feedback
	occluder_material.shader = Occlusion.SHADER
	for id: String in world.phase_b.structure_rects:
		var rect: Array = world.phase_b.structure_rects[id]
		if float(rect[2]) <= 0.0 or float(rect[3]) <= 0.0:
			continue
		var marks := DamageMarks.new()
		marks.center = Vector3(float(rect[0]) + float(rect[2]) * 0.5, 0, float(rect[1]) + float(rect[3]) * 0.5)
		marks.center.y = world.terrain.height_at(marks.center)
		if grey_tide != null:
			marks.center.y = grey_tide.land.height_at(Vector2(marks.center.x, marks.center.z))
		var along_x := float(rect[2]) >= float(rect[3])
		marks.tangent = Vector3.RIGHT if along_x else Vector3.BACK
		marks.normal = Vector3.BACK if along_x else Vector3.LEFT
		marks.width = maxf(float(rect[2]), float(rect[3]))
		marks.maximum = float(world.params.structures[id + "_hp"]) if id in ["gate", "weak"] else float(world.phase_b.walls[id].max_hp)
		marks.hp = structure_hp(id)
		marks.stage = damage_stage(id, marks.hp, marks.maximum)
		build_damage_marks(id, marks, minf(float(rect[2]), float(rect[3])), occluder_material)
		damage_marks[id] = marks
	update_damage_marks(0.0)

func structure_hp(id: String) -> float:
	match id:
		"gate": return world.gate_hp
		"weak": return world.weak_hp
		_: return world.phase_b.walls[id].hp

func damage_stage(id: String, hp: float, maximum: float) -> Damage:
	var broken: bool
	match id:
		"gate": broken = world.terrain.gate_broken
		"weak": broken = world.terrain.weak_broken
		_: broken = world.phase_b.walls[id].broken
	if broken or hp <= 0.000001:
		return Damage.BROKEN
	if world.terrain.lighthouse and id == "gate":
		return Damage.SHATTERED if hp < maximum / 3.0 else Damage.INTACT
	if hp <= maximum * float(damage_feedback.shattered_fraction):
		return Damage.SHATTERED
	if hp <= maximum * float(damage_feedback.cracked_fraction):
		return Damage.CRACKED
	return Damage.INTACT

func update_damage_marks(clock: float) -> void:
	for id: String in damage_marks:
		var marks := damage_marks[id]
		var hp := structure_hp(id)
		var stage := damage_stage(id, hp, marks.maximum)
		var closed: bool = stage != Damage.BROKEN and (id != "gate" or not world.terrain.gate_open)
		marks.cracks.visible = closed and stage >= Damage.CRACKED
		marks.chips.visible = closed and stage == Damage.SHATTERED
		if stage == Damage.BROKEN and marks.stage != Damage.BROKEN:
			structure_breached.emit(id, marks.center, marks.tangent, marks.normal, marks.width)
		elif closed and hp < marks.hp and clock >= marks.next_chip and (not world.terrain.lighthouse or id != "gate"):
			marks.next_chip = clock + float(damage_feedback.chip_interval)
			structure_hit.emit(id, marks.center, marks.tangent, marks.normal, marks.width)
		marks.stage = stage
		marks.hp = hp

func build_damage_marks(id: String, marks: DamageMarks, thickness: float, material: ShaderMaterial) -> void:
	var is_gate := id == "gate"
	var cracks := Ink.new()
	var chips := Ink.new()
	var height := 1.64 if grey_tide == null else 2.47 if is_gate else 1.20
	var dark := Color("#2b202c") if is_gate else Color("#252738")
	var edge := Color("#dfaa73") if is_gate else Color("#c1c5de")
	for side: float in [-1.0, 1.0]:
		var normal := marks.normal * side
		var offset := thickness * 0.5 + 0.012
		if world.terrain.lighthouse and is_gate:
			offset = 0.226 if side > 0.0 else 0.156
		elif grey_tide != null:
			offset = thickness * 0.5 + 0.01 if not is_gate else 0.337 if side > 0.0 else -0.023
		var face := marks.center + normal * offset
		var x := marks.tangent * marks.width
		var y := Vector3.UP * height
		if is_gate:
			paint_gate_damage(cracks, chips, face, x, y, normal, dark, edge)
			continue
		var a := face - x * 0.30 + y * 0.78
		var b := face - x * 0.17 + y * 0.64
		var c := face - x * 0.21 + y * 0.50
		var d := face - x * 0.05 + y * 0.39
		cracks.stroke(a, b, 0.078, dark, normal)
		cracks.stroke(b, c, 0.098, dark, normal)
		cracks.stroke(c, d, 0.069, dark, normal)
		cracks.stroke(c, face - x * 0.33 + y * 0.42, 0.056, dark, normal)
		cracks.stroke(face + x * 0.25 + y * 0.58, face + x * 0.14 + y * 0.44, 0.064, dark, normal)
		cracks.stroke(face + x * 0.14 + y * 0.44, face + x * 0.21 + y * 0.32, 0.066, dark, normal)
		face += normal * 0.006
		var upper := face + x * 0.16 + y * 0.87
		var middle := face + x * 0.05 + y * 0.58
		var lower := face + x * 0.21 + y * 0.18
		chips.quad(upper - x * 0.10, upper + x * 0.05 + y * 0.02,
			middle + x * 0.07, middle - x * 0.06 - y * 0.07, dark)
		chips.triangle(upper + x * 0.05 + y * 0.02, middle + x * 0.085 - y * 0.02, middle + x * 0.07, edge)
		chips.quad(lower - x * 0.17, lower - x * 0.04 + y * 0.19,
			lower, lower - y * 0.10, dark)
		chips.triangle(lower - x * 0.17, lower - y * 0.10, lower - x * 0.07 - y * 0.095, edge)
		chips.stroke(face - x * 0.30 + y * 0.20, middle - x * 0.09, 0.11, dark, normal)
	marks.cracks = cracks.instance(self, id + "Cracks", material)
	marks.chips = chips.instance(self, id + "ChippedFaces", material)
	for mesh in [marks.cracks, marks.chips]:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func paint_gate_damage(cracks: Ink, chips: Ink, face: Vector3, x: Vector3, y: Vector3,
		normal: Vector3, dark: Color, wood: Color) -> void:
	var width := float(damage_feedback.gate_crack_width)
	var wood_width := float(damage_feedback.gate_crack_wood_width)
	var face_axis := x.normalized().cross(Vector3.UP)
	for path: Array in GATE_FISSURES:
		var upper := PackedVector3Array()
		var lower := PackedVector3Array()
		var splinter := PackedVector3Array()
		for i in path.size():
			var point: Vector3 = path[i]
			var direction: Vector3 = path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
			var up := face_axis.cross(x * direction.x + y * direction.y).normalized() * signf(direction.x)
			var center := face + x * point.x + y * point.y
			upper.append(center + up * width * point.z * 0.5)
			lower.append(center - up * width * point.z * 0.5)
			splinter.append(lower[i] - up * wood_width * point.z)
		for i in range(1, path.size()):
			cracks.quad(upper[i - 1], lower[i - 1], lower[i], upper[i], dark)
			cracks.quad(lower[i - 1], splinter[i - 1], splinter[i], lower[i], wood)

	face += normal * 0.008
	for side: float in [-1.0, 1.0]:
		var foot := face + x * side * 0.37 + y * 0.03
		var inward := -x * side
		var outer := foot - inward * 0.07 + y * 0.25
		var split := foot + inward * 0.05 + y * 0.16
		var tip := foot + inward * 0.12 + y * 0.35
		var toe := foot + inward * 0.19
		chips.quad(outer, split, foot, foot - inward * 0.07, dark)
		chips.quad(split, tip, toe, foot, dark)
		chips.triangle(tip, tip + inward * 0.04 - y * 0.07, toe, wood)
		var base := toe + normal * 0.02 + inward * 0.02
		var loose_end := tip + normal * 0.22 + inward * 0.08
		chips.quad(base, loose_end, loose_end - inward * 0.08 + y * 0.03, base - inward * 0.07,
			Color("#945734"))
		chips.triangle(loose_end, loose_end - inward * 0.08 + y * 0.03, loose_end - y * 0.06, wood)

func deployment_flash(area: Map.DeploymentArea, region: int, pos: Vector3) -> void:
	if region == -1:
		return
	if area != deployment_flash_area or region != deployment_flash_region or region == Map.DEPLOYMENT_WATER_REGION:
		var rects: Array
		if region == Map.DEPLOYMENT_WATER_REGION:
			rects = [Rect2(Vector2(pos.x - 1, pos.z - 1), Vector2(2, 2))]
		else:
			rects = area.regions[region]
		var data := Image.create_empty(rects.size(), 1, false, Image.FORMAT_RGBAF)
		for i in rects.size():
			var rect: Rect2 = rects[i]
			data.set_pixel(i, 0, Color(rect.position.x, rect.position.y, rect.end.x, rect.end.y))
		deployment_flash_material.shader = DEPLOYMENT_FLASH
		deployment_flash_material.set_shader_parameter("region_rects", ImageTexture.create_from_image(data))
		deployment_flash_area = area
		deployment_flash_region = region
	clear_deployment_flash()
	deployment_flash_left = DEPLOYMENT_FLASH_SECONDS
	deployment_flash_material.set_shader_parameter("strength", 1.0)
	if region != Map.DEPLOYMENT_WATER_REGION:
		ground_mesh.material_overlay = deployment_flash_material
		if grey_tide != null:
			grey_tide.land.paving_mesh.material_overlay = deployment_flash_material
		elif lighthouse_art != null:
			lighthouse_art.land.courtyard.instance.material_overlay = deployment_flash_material
	if not world.terrain.is_land_at(pos) or (area.allow_water and region >= 0):
		water_mesh.material_overlay = deployment_flash_material

func clear_deployment_flash() -> void:
	deployment_flash_left = 0.0
	ground_mesh.material_overlay = null
	water_mesh.material_overlay = null
	if grey_tide != null:
		grey_tide.land.paving_mesh.material_overlay = null
	elif lighthouse_art != null:
		lighthouse_art.land.courtyard.instance.material_overlay = null

func deployment_advance_flash(delta: float) -> void:
	if deployment_flash_left <= 0.0:
		return
	deployment_flash_left = maxf(0.0, deployment_flash_left - delta)
	if deployment_flash_left <= 0.0:
		clear_deployment_flash()
	else:
		deployment_flash_material.set_shader_parameter("strength", deployment_flash_left / DEPLOYMENT_FLASH_SECONDS)

func show_deployment_hint(area: Map.DeploymentArea) -> void:
	if deployment_hint_material == null:
		setup_deployment_hint()
	if area != deployment_hint_area:
		if not deployment_hint_masks.has(area):
			deployment_hint_masks[area] = build_deployment_hint_mask(area)
		deployment_hint_material.set_shader_parameter("allowed_mask", deployment_hint_masks[area])
	deployment_hint_area = area
	deployment_hint_elapsed = 0.0
	set_deployment_hint_strength(0.0)
	for surface in deployment_hint_surfaces:
		surface.show()
	deployment_hint_water.visible = area.allow_water

func clear_deployment_hint() -> void:
	if deployment_hint_area == null:
		return
	deployment_hint_area = null
	set_deployment_hint_strength(0.0)
	for surface in deployment_hint_surfaces:
		surface.hide()
	deployment_hint_water.hide()

func deployment_advance_hint(delta: float) -> void:
	if deployment_hint_area == null:
		return
	deployment_hint_elapsed += delta
	var fade_in := float(deployment_hint_settings.fade_in_seconds)
	var fade_out := float(deployment_hint_settings.fade_out_seconds)
	var hold_end := fade_in + float(deployment_hint_settings.hold_seconds)
	if deployment_hint_elapsed + 0.000000001 >= hold_end + fade_out:
		clear_deployment_hint()
	else:
		set_deployment_hint_strength(minf(deployment_hint_elapsed / fade_in,
			clampf(1.0 - (deployment_hint_elapsed - hold_end) / fade_out, 0.0, 1.0)))

func set_deployment_hint_strength(value: float) -> void:
	if value != deployment_hint_strength:
		deployment_hint_strength = value
		deployment_hint_material.set_shader_parameter("strength", value)

func setup_deployment_hint() -> void:
	var shader := Shader.new()
	shader.code = DEPLOYMENT_HINT_SHADER
	deployment_hint_material = ShaderMaterial.new()
	deployment_hint_material.shader = shader
	deployment_hint_material.render_priority = -1
	var map = world.terrain
	var settings := deployment_hint_settings
	deployment_hint_material.set_shader_parameter("mask_size", Vector2(map.width + 2, map.depth + 2))
	deployment_hint_material.set_shader_parameter("tint", Color(settings.color))
	deployment_hint_material.set_shader_parameter("fill_alpha", float(settings.fill_alpha))
	deployment_hint_material.set_shader_parameter("edge_alpha", float(settings.edge_alpha))
	deployment_hint_material.set_shader_parameter("edge_lod", log(float(settings.edge_width) * DEPLOYMENT_MASK_SCALE) / log(2.0))
	deployment_hint_surfaces.append(deployment_hint_surface(ground_mesh))
	if grey_tide != null:
		deployment_hint_surfaces.append(deployment_hint_surface(grey_tide.land.paving_mesh))
	elif lighthouse_art != null:
		deployment_hint_surfaces.append(deployment_hint_surface(lighthouse_art.land.courtyard.instance))
	elif fallback_roads != null:
		deployment_hint_surfaces.append(deployment_hint_surface(fallback_roads))
	deployment_hint_water = deployment_hint_surface(water_mesh) as MeshInstance3D

func deployment_hint_surface(source: GeometryInstance3D) -> GeometryInstance3D:
	# Share the source geometry and depth test independently of the red flash overlay.
	var surface: GeometryInstance3D
	if source is MultiMeshInstance3D:
		var tiled := MultiMeshInstance3D.new()
		tiled.multimesh = source.multimesh
		surface = tiled
	else:
		var ground := MeshInstance3D.new()
		ground.mesh = source.mesh
		surface = ground
	surface.name = "DeploymentHint"
	surface.material_override = deployment_hint_material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.hide()
	source.add_child(surface)
	return surface

func build_deployment_hint_mask(area: Map.DeploymentArea) -> ImageTexture:
	var map = world.terrain
	var scale := DEPLOYMENT_MASK_SCALE
	# The padded border extends the water profile beyond the navigation grid.
	var mask := Image.create_empty((map.width + 2) * scale, (map.depth + 2) * scale, false, Image.FORMAT_R8)
	mask.fill(Color.WHITE if area.allow_water else Color.BLACK)
	for z in map.depth:
		for x in map.width:
			var cell: int = z * map.width + x
			var allowed: bool = map.walkable_cells[cell] != 0 or (area.allow_water and map.land[cell] == 0)
			if allowed != area.allow_water:
				mask.fill_rect(Rect2i((x + 1) * scale, (z + 1) * scale, scale, scale), Color.WHITE if allowed else Color.BLACK)
	for region in area.regions:
		for rect: Rect2 in region:
			var from := Vector2i(((rect.position + Vector2.ONE) * scale).round())
			var to := Vector2i(((rect.end + Vector2.ONE) * scale).round())
			mask.fill_rect(Rect2i(from, to - from), Color.BLACK)
	mask.generate_mipmaps()
	return ImageTexture.create_from_image(mask)

static func solid(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
