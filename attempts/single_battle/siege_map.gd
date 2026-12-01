extends RefCounted
## 共享反向流场，按地面边缘代价选路并在可通行区域平滑移动。

const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const DEPLOYMENT_EDGE_NEIGHBORS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const DEPLOYMENT_WATER_REGION := -2

class DeploymentArea:
	var allow_city: bool
	var allow_water: bool
	var regions: Array[Array] = []
	var edges := PackedVector2Array()
	var cells := PackedVector3Array()

	func region_at(p: Vector3) -> int:
		if not p.is_finite():
			return -1
		for region_id in regions.size():
			for rect: Rect2 in regions[region_id]:
				if p.x >= rect.position.x and p.z >= rect.position.y and p.x <= rect.end.x and p.z <= rect.end.y:
					return region_id
		return -1

var cfg: Dictionary
var width: int
var depth: int
var land := PackedByteArray()
var blocked := PackedByteArray()
var fields := {}
var mounted_cells := PackedByteArray()
var mounted_fields := {}
var prebuilt := {}
var adjacency: Array[PackedInt32Array] = []
var climb_edges: Array[PackedInt32Array] = []
var levels := PackedByteArray()
var ramp_ids := PackedInt32Array()
var ramps: Array = []
var rock_cells := PackedByteArray()
var level_height := 0.0
var climb_cost := 0.0
var climb_multiplier := 1.0
var lighthouse := false
var water_next := PackedInt32Array()
var cliff_feet := {}
var cave_a: int
var cave_b: int
var cave_cost: float
var cave_start: Vector3
var cave_end: Vector3
var gate_open := false
var gate_broken := false
var weak_broken := false
var flow_repairs := 0
var repaired_cells := 0
var topology_events: Array = []
var battle_cells := {}
var deployment_profiles := {}
var city_cells := PackedByteArray()
var deployment_cache := {}
var deployment_city: Array[Rect2] = []
var deployment_footprints: Array[Rect2] = []
var deployment_buffer: float
var water_height: float
var surfaces: Array[Dictionary] = []
var top_height := 0.0
var flat_height := false
var base_height := 0.0
var direct_path_sq := 0.0
var cell_zones := PackedStringArray()
var cell_capture_zones := PackedStringArray()
var walkable_cells := PackedByteArray()
var elevation_links := PackedByteArray()
var elevation_seams := PackedInt32Array()
var elevation_level_edges := PackedInt32Array()
var blocked_prefix := PackedInt32Array()
var margin_prefix := PackedInt32Array()
var clear_cells := PackedByteArray()
var edge_cost: int
var lookahead_cells: int
var lookahead_path := PackedInt32Array()
var lateral_lookahead: float
var wall_archer_cells := PackedByteArray()
var parapet_cells := PackedByteArray()
var parapet_sight := PackedByteArray()

func setup(params: Dictionary) -> void:
	cfg = params.map
	lighthouse = cfg.has("lighthouse")
	width = int(cfg.width)
	depth = int(cfg.depth)
	base_height = float(cfg.base_height)
	direct_path_sq = float(cfg.direct_path_radius) ** 2
	edge_cost = int(params.pathing.edge_cost)
	lookahead_cells = int(params.pathing.lookahead_cells)
	lookahead_path.resize(lookahead_cells)
	lateral_lookahead = float(params.pathing.lateral_lookahead)
	cache_zones()
	top_height = maxf(float(cfg.highland_height), maxf(float(cfg.keep_height), float(cfg.base_height)))
	for region: Dictionary in cfg.get("surfaces", []):
		var rim := PackedVector2Array()
		for coordinate: Array in region.rim:
			rim.append(Vector2(coordinate[0], coordinate[1]))
		var surface := region.duplicate()
		surface.rim = rim
		surfaces.append(surface)
		if surface.has("grade"):
			top_height = maxf(top_height, maxf(float(surface.grade.from[1]), float(surface.grade.to[1])))
		else:
			top_height = maxf(top_height, float(surface.height))
	land.resize(width * depth)
	blocked.resize(width * depth)
	for r in cfg.land_rects:
		for t in rect_cells(r):
			land[index(t)] = 1
	for r in cfg.wall_rects:
		for t in rect_cells(r):
			blocked[index(t)] = 1
	for r in cfg.get("blocked_rects", []) + cfg.get("scenery_rects", []) + cfg.get("cliff_rects", []):
		for t in rect_cells(r):
			blocked[index(t)] = 1
	if cfg.has("wall_archer_platforms"):
		wall_archer_cells.resize(land.size())
		parapet_cells.resize(land.size())
		for rect in cfg.wall_archer_platforms:
			for t in rect_cells(rect):
				wall_archer_cells[index(t)] = 1
		for t in rect_cells(cfg.outer_wall_rects[1]):
			parapet_cells[index(t)] = 1
	setup_elevation(params)
	refresh_walkability()
	refresh_clearance()
	flat_height = level_height <= 0 and surfaces.is_empty() and cfg.get("height_rects", []).is_empty() and (
		float(cfg.base_height) == float(cfg.highland_height) and float(cfg.base_height) == float(cfg.keep_height))
	cave_a = index(tile(vec(cfg.cave_a)))
	cave_b = index(tile(vec(cfg.cave_b)))
	cave_cost = float(cfg.cave_travel_seconds) * float(params.units.ghost.speed)
	cave_start = point(cave_a)
	cave_end = point(cave_b)
	adjacency.resize(land.size())
	climb_edges.resize(land.size())
	var climb_path: Array = cfg.get("elevation", {}).get("climb_rect", [])
	for i in land.size():
		if land[i] == 0:
			continue
		var edges := PackedInt32Array()
		var cliffs := PackedInt32Array()
		var t := Vector2i(i % width, i / width)
		for delta: Vector2i in DIRS:
			var q := t + delta
			if not in_bounds(q) or land[index(q)] == 0:
				continue
			var j := index(q)
			if joined(t, q):
				edges.append(j)
			elif (ramp_ids[i] < 0 and ramp_ids[j] < 0 and absi(int(levels[i]) - int(levels[j])) == 1
					and (climb_path.is_empty() or (in_rect(point(i), climb_path) and in_rect(point(j), climb_path)))):
				cliffs.append(j)
		adjacency[i] = edges
		climb_edges[i] = cliffs
	if level_height > 0.0:
		build_elevation_links()
	if lighthouse:
		build_cliff_feet(float(cfg.lighthouse.blind_distance))
		build_water_routes()
	refresh_mounted_cells()
	var openings := rect_cells(cfg.gate_rect) + rect_cells(cfg.weak_rect)
	for wall in params.phase_b.get("breakable_walls", []):
		openings.append_array(rect_cells(wall.rect))
	city_cells = setup_deployment(params, openings)
	# 关卡可战斗区域允许经过可破门/薄弱墙；普通墙仍阻断。
	var frontier: Array = []
	for i in land.size():
		if land[i] != 0 and blocked[i] == 0 and city_cells[i] == 0:
			battle_cells[i] = true
			frontier.append(i)
	var cursor := 0
	while cursor < frontier.size():
		var i: int = frontier[cursor]
		cursor += 1
		var adjacent := adjacency[i]
		if cfg.cave_enabled and (i == cave_a or i == cave_b):
			adjacent = adjacent.duplicate()
			adjacent.append(cave_b if i == cave_a else cave_a)
		for j in adjacent:
			var q := Vector2i(j % width, j / width)
			if (blocked[j] == 0 or openings.has(q)) and not battle_cells.has(j):
				battle_cells[j] = true
				frontier.append(j)

func setup_elevation(params: Dictionary) -> void:
	if not cfg.has("elevation") or not params.has("elevation"):
		return
	level_height = float(params.elevation.level_height)
	climb_multiplier = float(cfg.elevation.get("climb_multiplier", 1.0))
	climb_cost = float(params.elevation.climb_seconds_per_level) * float(params.units.assassin.speed) * climb_multiplier
	top_height = float(cfg.base_height) + level_height * 2.0
	for rect in cfg.elevation.get("land_rects", []):
		for t in rect_cells(rect):
			land[index(t)] = 1
	levels.resize(land.size())
	ramp_ids.resize(land.size())
	ramp_ids.fill(-1)
	for terrace: Dictionary in cfg.elevation.terraces:
		for t in rect_cells(terrace.rect):
			levels[index(t)] = int(terrace.level)
			top_height = maxf(top_height, base_height + levels[index(t)] * level_height)
	ramps = cfg.elevation.ramps
	for id in ramps.size():
		for t in rect_cells(ramps[id].rect):
			ramp_ids[index(t)] = id
	var rock_terraces: Array = cfg.elevation.get("rock_terraces", [])
	if not rock_terraces.is_empty():
		# Complete the silhouette after marking the authored ground and ramps.
		rock_cells.resize(land.size())
		for rock: Dictionary in rock_terraces:
			var rim := PackedVector2Array()
			for coordinate: Array in rock.rim:
				rim.append(Vector2(coordinate[0], coordinate[1]))
			for i in land.size():
				if land[i] == 0 and Geometry2D.is_point_in_polygon(Vector2(i % width + 0.5, i / width + 0.5), rim):
					land[i] = 1
					blocked[i] = 1
					levels[i] = int(rock.level)
					rock_cells[i] = 1

func height_in_tile(t: Vector2i, p: Vector3) -> float:
	var i := index(t)
	var ramp_id := ramp_ids[i]
	var level := float(levels[i])
	if ramp_id >= 0:
		var ramp: Dictionary = ramps[ramp_id]
		var axis := 0 if ramp.axis == "x" else 1
		var coordinate := p.x if axis == 0 else p.z
		var progress := (coordinate - float(ramp.rect[axis])) / float(ramp.rect[axis + 2])
		level = lerpf(float(ramp.levels[0]), float(ramp.levels[1]), progress)
	return base_height + level_height * level

func on_ramp(p: Vector3) -> bool:
	return level_height > 0 and in_bounds(tile(p)) and ramp_ids[index(tile(p))] >= 0

func joined(a: Vector2i, b: Vector2i) -> bool:
	if level_height <= 0:
		return true
	var mid := Vector3((a.x + b.x + 1) * 0.5, 0, (a.y + b.y + 1) * 0.5)
	var half_edge := Vector3(b.y - a.y, 0, a.x - b.x) * 0.5
	return (is_equal_approx(height_in_tile(a, mid - half_edge), height_in_tile(b, mid - half_edge))
		and is_equal_approx(height_in_tile(a, mid + half_edge), height_in_tile(b, mid + half_edge)))

func build_cliff_feet(radius: float) -> void:
	var reach := ceili(radius)
	for i in land.size():
		if land[i] == 0:
			continue
		var t := Vector2i(i % width, i / width)
		for delta: Vector2i in DIRS:
			var other := t + delta
			if not in_bounds(other):
				continue
			var middle := point(i) + Vector3(delta.x, 0, delta.y) * 0.5
			var higher := height_in_tile(t, middle)
			var lower := height_in_tile(other, middle) if land[index(other)] != 0 else base_height
			if higher - lower < level_height * 0.5:
				continue
			var side := Vector2(delta.y, -delta.x) * 0.5
			var center := Vector2(middle.x, middle.z)
			var edge := [center - side, center + side, higher]
			for z in range(maxi(0, other.y - reach), mini(depth, other.y + reach + 1)):
				for x in range(maxi(0, other.x - reach), mini(width, other.x + reach + 1)):
					var cell := z * width + x
					if height_at(point(cell)) + 0.01 < higher:
						if not cliff_feet.has(cell):
							cliff_feet[cell] = []
						cliff_feet[cell].append(edge)

func at_cliff_foot(p: Vector3) -> bool:
	var t := tile(p)
	if not in_bounds(t):
		return false
	var xy := Vector2(p.x, p.z)
	var radius_sq := float(cfg.lighthouse.blind_distance) ** 2
	for edge: Array in cliff_feet.get(index(t), []):
		if height_at(p) + 0.01 < float(edge[2]) and xy.distance_squared_to(
				Geometry2D.get_closest_point_to_segment(xy, edge[0], edge[1])) <= radius_sq:
			return true
	return false

func build_water_routes() -> void:
	water_next.resize(land.size())
	water_next.fill(-1)
	var frontier := PackedInt32Array()
	for i in land.size():
		if walkable_cells[i] != 0 and levels[i] == 0 and ramp_ids[i] < 0:
			frontier.append(i)
	var cursor := 0
	while cursor < frontier.size():
		var i := frontier[cursor]
		cursor += 1
		var t := Vector2i(i % width, i / width)
		for delta: Vector2i in DIRS:
			var q := t + delta
			if not in_bounds(q):
				continue
			var j := index(q)
			if land[j] == 0 and water_next[j] < 0:
				water_next[j] = i
				frontier.append(j)

func water_landing_step(p: Vector3) -> Vector3:
	var t := tile(p)
	if in_bounds(t) and water_next[index(t)] >= 0:
		return point(water_next[index(t)])
	return p

func battle_reachable(p: Vector3) -> bool:
	return is_walkable_at(p) and battle_cells.has(index(tile(p)))

func inside_city(p: Vector3) -> bool:
	if not lighthouse and not cfg.has("cliff_rects"):
		return zone_at(p) in ["plaza", "keep"]
	var t := tile(p)
	return in_bounds(t) and city_cells[index(t)] == 2

# 路线时间探针仍使用这个入口，起点与机器人遵循同一判定。
func edge_deploy_point(hint: Vector3) -> Vector3:
	return nearest_deploy_point(hint)

func nearest_deploy_point(hint: Vector3, kind := "ghost") -> Vector3:
	var area := deployment_area(kind)
	if permits_deployment(hint, area):
		return hint
	var best := Vector3.INF
	var distance := INF
	for cell in area.cells:
		var score := Vector2(cell.x - hint.x, cell.z - hint.z).length_squared()
		if score < distance and deployment_surface_allowed(cell, area):
			best = cell
			distance = score
	return best

func can_deploy_at(p: Vector3, kind := "ghost") -> bool:
	return permits_deployment(p, deployment_area(kind))

func permits_deployment(p: Vector3, area: DeploymentArea) -> bool:
	return p.is_finite() and deployment_surface_allowed(p, area) and area.region_at(p) < 0

func deployment_surface_allowed(p: Vector3, area: DeploymentArea) -> bool:
	if lighthouse and not is_land_at(p):
		var t := tile(p)
		return area.allow_water and in_bounds(t) and water_next[index(t)] >= 0
	return is_walkable_at(p) if is_land_at(p) else area.allow_water

func deployment_region_at(p: Vector3, kind := "ghost") -> int:
	return deployment_area(kind).region_at(p)

func deployment_area(kind: String) -> DeploymentArea:
	var profile: Dictionary = deployment_profiles.get(kind, {})
	var allow_city: bool = cfg.get("city_deployment", true) and profile.get("allow_city", false)
	var allow_water: bool = profile.get("allow_water", false)
	var scale := float(profile.get("buffer_scale", 1.0))
	var key := [allow_city, allow_water, scale]
	if not deployment_cache.has(key):
		var area := DeploymentArea.new()
		area.allow_city = allow_city
		area.allow_water = allow_water
		var footprints: Array[Rect2] = []
		if not allow_city:
			footprints.append_array(deployment_city)
		var buffer := deployment_buffer * scale
		for rect in deployment_footprints:
			var footprint := rect.grow(buffer)
			if footprint.has_area():
				footprints.append(footprint)
		build_deployment_geometry(area, footprints)
		for i in land.size():
			var p := point(i)
			if permits_deployment(p, area):
				area.cells.append(p)
		deployment_cache[key] = area
	return deployment_cache[key]

func setup_deployment(params: Dictionary, openings: Array) -> PackedByteArray:
	for kind in params.units:
		deployment_profiles[kind] = params.units[kind].get("deploy_profile", {})
	var buildings: Array = cfg.wall_rects + cfg.get("blocked_rects", []) + [cfg.gate_rect, cfg.weak_rect]
	for wall: Dictionary in params.phase_b.get("breakable_walls", []):
		buildings.append(wall.rect)
	# 与门、薄弱墙及可破墙相连的占地构成外墙。海岸封住灰潮外岛的其余边。
	var walls := PackedByteArray()
	walls.resize(land.size())
	for t: Vector2i in openings:
		walls[index(t)] = 1
	var remaining: Array = cfg.wall_rects.duplicate()
	if cfg.has("cliff_rects"):
		# 天然边界与独立的东北短墙同样参与封城。
		for rect in cfg.outer_wall_rects + cfg.cliff_rects:
			for t in rect_cells(rect):
				walls[index(t)] = 1
		remaining.clear()
	var added_wall := true
	while added_wall:
		added_wall = false
		for n in range(remaining.size() - 1, -1, -1):
			var cells := rect_cells(remaining[n])
			if not cells.any(func(t): return touches_deployment_wall(t, walls)):
				continue
			for t: Vector2i in cells:
				walls[index(t)] = 1
			remaining.remove_at(n)
			added_wall = true

	var city := walls.duplicate()
	var frontier := PackedInt32Array()
	for zone: Dictionary in cfg.zones:
		if lighthouse:
			break
		if zone.id not in ["plaza", "keep"]:
			continue
		var start := tile(vec(zone.center))
		if in_bounds(start) and land[index(start)] != 0 and city[index(start)] == 0:
			city[index(start)] = 2
			frontier.append(index(start))
	var cursor := 0
	while cursor < frontier.size():
		# 禁放区由墙和建筑占地决定，悬崖不改变城墙内外。
		var i := frontier[cursor]
		var t := Vector2i(i % width, i / width)
		for delta: Vector2i in DIRS:
			var q := t + delta
			if in_bounds(q) and land[index(q)] != 0 and city[index(q)] == 0:
				city[index(q)] = 2
				frontier.append(index(q))
		cursor += 1

	if lighthouse:
		for i in land.size():
			if land[i] != 0 and height_at(point(i)) > base_height:
				city[i] = 2
	for z in depth:
		var x := 0
		while x < width:
			if city[z * width + x] == 0:
				x += 1
				continue
			var start := x
			while x < width and city[z * width + x] != 0:
				x += 1
			deployment_city.append(Rect2(start, z, x - start, 1))

	var deployment: Dictionary = params.get("deployment", {})
	deployment_buffer = float(deployment.get("building_buffer", 0.54))
	var scene: String = params.get("view", {}).get("terrain_scene", "")
	water_height = float(cfg.get("water_height", 0.0 if level_height <= 0 and not scene.is_empty() else -0.034))
	for bounds: Array in buildings:
		deployment_footprints.append(footprint_rect(bounds))
	# 场景合批的栈桥和塔楼有独立占地，其他地图可提供自己的建筑占地。
	for bounds: Array in deployment.get("scene_footprints", {}).get(scene, []) + cfg.get("building_rects", []):
		deployment_footprints.append(footprint_rect(bounds))
	if cfg.cave_enabled:
		for anchor: Array in [cfg.cave_a, cfg.cave_b]:
			var entrance := vec(anchor)
			deployment_footprints.append(Rect2(entrance.x - 1.3, entrance.z - 1.65, 2.6, 1.7))
	var port := vec(cfg.port)
	deployment_footprints.append(footprint_rect(cfg.dock_rect) if cfg.has("dock_rect") else Rect2(port.x - 0.39, port.z - 1.1, 3.68, 2.2))
	for group: Dictionary in params.get("garrisons", []):
		if int(group.count) <= 0:
			continue
		var p := vec(group.anchor)
		if inside_deployment_city(Vector2(p.x, p.z), city):
			continue
		var columns := maxi(1, int(params.director.formation_columns))
		var spacing := float(params.director.garrison_spacing)
		var half_width := (mini(int(group.count), columns) - 1) * spacing * 0.5
		var row_span := floorf((float(group.count) - 1.0) / columns) * spacing
		var radius := float(params.units[group.kind].radius)
		deployment_footprints.append(Rect2(p.x - half_width, p.z, half_width * 2, row_span).grow(radius))
	return city

func in_bounds(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < width and t.y < depth

func touches_deployment_wall(t: Vector2i, walls: PackedByteArray) -> bool:
	if walls[index(t)] != 0:
		return true
	for delta: Vector2i in DIRS:
		var q := t + delta
		if in_bounds(q) and walls[index(q)] != 0:
			return true
	return false

func inside_deployment_city(p: Vector2, city: PackedByteArray) -> bool:
	var t := Vector2i(p.floor())
	return in_bounds(t) and city[index(t)] != 0

static func footprint_rect(bounds: Array) -> Rect2:
	return Rect2(bounds[0], bounds[1], bounds[2], bounds[3])

func build_deployment_geometry(area: DeploymentArea, footprints: Array[Rect2]) -> void:
	# 在占地边缘及地表格线分格，保留精确宽度，同时沿地表切分白线。
	var xs := {}
	var zs := {}
	for x in range(width + 1):
		xs[float(x)] = true
	for z in range(depth + 1):
		zs[float(z)] = true
	for rect in footprints:
		xs[rect.position.x] = true
		xs[rect.end.x] = true
		zs[rect.position.y] = true
		zs[rect.end.y] = true
	var x_edges := xs.keys()
	var z_edges := zs.keys()
	x_edges.sort()
	z_edges.sort()
	var columns := x_edges.size() - 1
	var rows := z_edges.size() - 1
	if columns <= 0 or rows <= 0:
		return
	var regions := PackedInt32Array()
	regions.resize(columns * rows)
	for rect in footprints:
		for z in range(z_edges.bsearch(rect.position.y), z_edges.bsearch(rect.end.y)):
			for x in range(x_edges.bsearch(rect.position.x), x_edges.bsearch(rect.end.x)):
				regions[z * columns + x] = -1
	for cell in regions.size():
		if regions[cell] != -1:
			continue
		area.regions.append([])
		var id := area.regions.size()
		var queue := PackedInt32Array([cell])
		regions[cell] = id
		var cursor := 0
		while cursor < queue.size():
			var i := queue[cursor]
			cursor += 1
			var x := i % columns
			var z := i / columns
			for side in DEPLOYMENT_EDGE_NEIGHBORS.size():
				var q: Vector2i = Vector2i(x, z) + DEPLOYMENT_EDGE_NEIGHBORS[side]
				var next := q.y * columns + q.x
				if q.x >= 0 and q.y >= 0 and q.x < columns and q.y < rows and regions[next] == -1:
					regions[next] = id
					queue.append(next)
	for rect in footprints:
		var x := x_edges.bsearch(rect.position.x)
		var z := z_edges.bsearch(rect.position.y)
		var id := regions[z * columns + x]
		if id > 0:
			area.regions[id - 1].append(rect)

	var allowed := PackedByteArray()
	allowed.resize(regions.size())
	for i in allowed.size():
		if regions[i] != 0:
			continue
		var x := i % columns
		var z := i / columns
		var p := Vector3((x_edges[x] + x_edges[x + 1]) * 0.5, 0, (z_edges[z] + z_edges[z + 1]) * 0.5)
		allowed[i] = int(area.allow_water or is_land_at(p))
	for i in allowed.size():
		var x := i % columns
		var z := i / columns
		var a := Vector2(x_edges[x], z_edges[z])
		var b := Vector2(x_edges[x + 1], z_edges[z + 1])
		var corners := [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]
		for side in DEPLOYMENT_EDGE_NEIGHBORS.size():
			var q: Vector2i = Vector2i(x, z) + DEPLOYMENT_EDGE_NEIGHBORS[side]
			var outside := q.x < 0 or q.y < 0 or q.x >= columns or q.y >= rows
			var neighbor_allowed := area.allow_water if outside else allowed[q.y * columns + q.x] != 0
			if allowed[i] != 0 and not neighbor_allowed:
				area.edges.append(corners[side])
				area.edges.append(corners[(side + 1) % corners.size()])
			elif outside and neighbor_allowed and allowed[i] == 0:
				area.edges.append(corners[(side + 1) % corners.size()])
				area.edges.append(corners[side])

static func vec(a: Array) -> Vector3:
	return Vector3(float(a[0]) + 0.5, 0, float(a[1]) + 0.5)

static func in_rect(p: Vector3, r: Array) -> bool:
	return p.x >= r[0] and p.z >= r[1] and p.x < r[0] + r[2] and p.z < r[1] + r[3]

func rect_cells(r: Array) -> Array:
	var out: Array = []
	for z in range(int(r[1]), int(r[1] + r[3])):
		for x in range(int(r[0]), int(r[0] + r[2])):
			if x >= 0 and z >= 0 and x < width and z < depth:
				out.append(Vector2i(x, z))
	return out

func index(t: Vector2i) -> int:
	return t.y * width + t.x

func tile(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.z))

func point(i: int) -> Vector3:
	return Vector3(i % width + 0.5, 0, i / width + 0.5)

func walkable(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < width and t.y < depth and walkable_cells[t.y * width + t.x] != 0

func is_land_at(p: Vector3) -> bool:
	var t := tile(p)
	return t.x >= 0 and t.y >= 0 and t.x < width and t.y < depth and land[index(t)] != 0

func is_walkable_at(p: Vector3) -> bool:
	return walkable(tile(p))

func refresh_mounted_cells() -> void:
	mounted_fields.clear()
	mounted_cells.resize(width * depth)
	mounted_cells.fill(0)
	# 至少有相连的两格宽空间，骑兵才能穿过。
	for z in range(depth - 1):
		for x in range(width - 1):
			var a := Vector2i(x, z)
			var square := [a, a + Vector2i.RIGHT, a + Vector2i.DOWN, a + Vector2i.ONE]
			if (square.all(walkable) and joined(square[0], square[1]) and joined(square[0], square[2])
					and joined(square[1], square[3]) and joined(square[2], square[3])):
				for cell in square:
					mounted_cells[index(cell)] = 1
	for r in cfg.get("cavalry_block_rects", []):
		for t in rect_cells(r):
			mounted_cells[index(t)] = 0

func mounted_line_clear(a: Vector3, b: Vector3) -> bool:
	return line_clear(a, b, true)

# 沿击退方向找第一个阻断点。墙和向上的崖壁会挡住推力。
func knockback_edge(a: Vector3, b: Vector3) -> Vector3:
	if tile(a) == tile(b) or line_clear(a, b):
		return Vector3.INF
	var steps := maxi(1, ceili(a.distance_to(b) / 0.08))
	var from := a
	for step in range(1, steps + 1):
		var to := a.lerp(b, float(step) / steps)
		if is_land_at(to):
			if line_clear(from, to):
				from = to
				continue
			if level_height > 0 and line_clear(from, to, false, true):
				var drop := height_in_tile(tile(from), to) - height_at(to)
				if drop > 0.01:
					return to
		else:
			return to
		return Vector3.INF
	return Vector3.INF

func height_at(p: Vector3) -> float:
	if flat_height:
		return base_height
	if level_height > 0:
		var cell := tile(p)
		return height_in_tile(cell, p) if in_bounds(cell) else base_height
	if not surfaces.is_empty():
		for surface in surfaces:
			if not Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), surface.rim):
				continue
			if not surface.has("grade"):
				return float(surface.height)
			var grade: Dictionary = surface.grade
			var coordinate := p.x if grade.axis == "x" else p.z
			var t := clampf(inverse_lerp(float(grade.from[0]), float(grade.to[0]), coordinate), 0.0, 1.0)
			return lerpf(float(grade.from[1]), float(grade.to[1]), t)
		return float(cfg.base_height)
	for section in cfg.get("height_rects", []):
		if in_rect(p, section.rect):
			return float(section.height)
	if in_rect(p, cfg.highland_rect):
		return float(cfg.highland_height)
	if in_rect(p, cfg.keep_rect):
		return float(cfg.keep_height)
	return float(cfg.base_height)

func pick_surface(origin: Vector3, direction: Vector3, include_blocked := false, include_water := false) -> Vector3:
	# Sample only the slice that contains the ground. Refine the first intersection on slopes.
	var above = Plane(Vector3.UP, top_height + 0.01).intersects_ray(origin, direction)
	var below = Plane(Vector3.UP, float(cfg.base_height) - 0.01).intersects_ray(origin, direction)
	if above == null or below == null:
		return Vector3.INF
	var steps := maxi(1, ceili(above.distance_to(below) / 0.12))
	var left: Vector3 = above
	for i in range(1, steps + 1):
		var right: Vector3 = above.lerp(below, float(i) / steps)
		if is_land_at(right) and right.y <= height_at(right):
			for refinement in 8:
				var middle := left.lerp(right, 0.5)
				if is_land_at(middle) and middle.y <= height_at(middle):
					right = middle
				else:
					left = middle
			var y := height_at(right)
			if level_height > 0 and y - right.y > 0.01:
				return Vector3.INF
			right.y = y
			return right if include_blocked or is_walkable_at(right) else Vector3.INF
		left = right
	return pick_water(origin, direction) if include_water else Vector3.INF

func pick_water(origin: Vector3, direction: Vector3) -> Vector3:
	var p = Plane(Vector3.UP, water_height).intersects_ray(origin, direction)
	return p if p != null and not is_land_at(p) else Vector3.INF

func cache_zones() -> void:
	cell_zones.clear()
	cell_capture_zones.clear()
	var rects: Array = []
	for z in cfg.zones:
		rects.append_array(z.rects)
	if cfg.has("keep_courtyard"):
		rects.append(cfg.keep_courtyard)
	for r in rects:
		if (floorf(r[0]) != r[0] or floorf(r[1]) != r[1]
				or floorf(r[0] + r[2]) != r[0] + r[2] or floorf(r[1] + r[3]) != r[1] + r[3]):
			return # 分数格边界仍按实际坐标判断。
	cell_zones.resize(width * depth)
	cell_zones.fill("coast")
	for zi in range(cfg.zones.size() - 1, -1, -1):
		var zone: Dictionary = cfg.zones[zi]
		for r in zone.rects:
			for t in rect_cells(r):
				cell_zones[index(t)] = zone.id
	cell_capture_zones = cell_zones.duplicate()
	if cfg.has("keep_courtyard"):
		var courtyard: Array = cfg.keep_courtyard
		for i in cell_zones.size():
			if cell_zones[i] == "keep" and not in_rect(point(i), courtyard):
				cell_capture_zones[i] = ""

func zone_at(p: Vector3) -> String:
	var t := tile(p)
	if not cell_zones.is_empty() and in_bounds(t):
		return cell_zones[t.y * width + t.x]
	for z in cfg.zones:
		for r in z.rects:
			if in_rect(p, r):
				return z.id
	return "coast"

func capture_zone_at(p: Vector3) -> String:
	var t := tile(p)
	if not cell_capture_zones.is_empty() and in_bounds(t):
		return cell_capture_zones[t.y * width + t.x]
	var zone := zone_at(p)
	if zone == "keep" and cfg.has("keep_courtyard") and not in_rect(p, cfg.keep_courtyard):
		return ""
	return zone

func refresh_walkability() -> void:
	walkable_cells.resize(land.size())
	var stride := width + 1
	blocked_prefix.resize(stride * (depth + 1))
	for z in depth:
		var row := z * stride
		var blocked_in_row := 0
		for x in width:
			var i := z * width + x
			var open := land[i] != 0 and blocked[i] == 0
			walkable_cells[i] = int(open)
			blocked_in_row += int(not open)
			blocked_prefix[row + stride + x + 1] = blocked_prefix[row + x + 1] + blocked_in_row
	if not parapet_cells.is_empty():
		parapet_sight = walkable_cells.duplicate()
		for i in parapet_cells.size():
			parapet_sight[i] |= parapet_cells[i]

func refresh_clearance() -> void:
	clear_cells.resize(land.size())
	var stride := width + 1
	margin_prefix.resize(stride * (depth + 1))
	for z in depth:
		var margins_in_row := 0
		for x in width:
			var i := z * width + x
			var clear := walkable_cells[i] != 0 and (edge_cost == 0 or (
				x > 0 and x < width - 1 and z > 0 and z < depth - 1
				and walkable_cells[i - 1] != 0 and walkable_cells[i + 1] != 0
				and walkable_cells[i - width] != 0 and walkable_cells[i + width] != 0))
			clear_cells[i] = int(clear)
			margins_in_row += int(not clear)
			var prefix_index := z * stride + x + 1
			margin_prefix[prefix_index + stride] = margin_prefix[prefix_index] + margins_in_row

func build_elevation_links() -> void:
	elevation_links.resize(land.size())
	var stride := width + 1
	elevation_seams.resize(stride * (depth + 1))
	elevation_level_edges.resize(stride * (depth + 1))
	for z in depth:
		var seams := 0
		var level_edges := 0
		for x in width:
			var i := z * width + x
			var links := 0
			if land[i] != 0:
				links = int(x > 0 and adjacency[i].has(i - 1))
				links |= int(x < width - 1 and adjacency[i].has(i + 1)) << 1
				links |= int(z > 0 and adjacency[i].has(i - width)) << 2
				links |= int(z < depth - 1 and adjacency[i].has(i + width)) << 3
			elevation_links[i] = links
			seams += int(links != 15)
			# Count actual links that cross a level label, including small
			# custom steps whose surfaces join within the height tolerance.
			for neighbor in adjacency[i]:
				if levels[neighbor] != levels[i]:
					level_edges += 1
					break
			var above := z * stride + x + 1
			elevation_seams[above + stride] = elevation_seams[above] + seams
			elevation_level_edges[above + stride] = elevation_level_edges[above] + level_edges

func elevated_line_clear(a: Vector3, b: Vector3, mounted: bool, ranged: bool, avoid_edges: bool) -> bool:
	var x := floori(a.x)
	var z := floori(a.z)
	var gx := floori(b.x)
	var gz := floori(b.z)
	if gx < 0 or gx >= width or gz < 0 or gz >= depth or x < 0 or x >= width or z < 0 or z >= depth:
		return false
	var from := z * width + x
	var goal := gz * width + gx
	var projectile := ranged and lighthouse
	if (walkable_cells[goal] == 0 and not (projectile and land[goal] == 0)
			or (from != goal and walkable_cells[from] == 0)
			or (avoid_edges and clear_cells[goal] == 0)
			or (mounted and mounted_cells[goal] == 0)):
		return false
	if from == goal:
		return true

	var sx := 1 if gx > x else -1
	var sz := width if gz > z else -width
	var x_link := 2 if sx > 0 else 1
	var z_link := 8 if sz > 0 else 4
	if absi(gx - x) + absi(gz - z) == 1:
		return blocked[goal] == 0 if ranged else (elevation_links[from] & (x_link if z == gz else z_link)) != 0

	# The prefix tables only prove shortcuts. A partially covered rectangle
	# still follows the continuous ray through the same cells and corners.
	if not mounted and not ranged:
		var stride := width + 1
		var upper := mini(z, gz) * stride
		var lower := (maxi(z, gz) + 1) * stride
		var left := mini(x, gx)
		var right := maxi(x, gx) + 1
		if (levels[from] != levels[goal] and elevation_level_edges[lower + right] - elevation_level_edges[lower + left]
				== elevation_level_edges[upper + right] - elevation_level_edges[upper + left]):
			return false
		var obstacles := margin_prefix if avoid_edges else blocked_prefix
		if (elevation_seams[lower + right] - elevation_seams[lower + left] == elevation_seams[upper + right] - elevation_seams[upper + left]
				and obstacles[lower + right] - obstacles[lower + left] == obstacles[upper + right] - obstacles[upper + left]):
			return true

	var steps := mounted_cells if mounted else walkable_cells
	var dx := float(b.x - a.x)
	var dz := float(b.z - a.z)
	var tx := (x + int(sx > 0) - a.x) / dx if x != gx else INF
	var tz := (z + int(sz > 0) - a.z) / dz if z != gz else INF
	var dtx := absf(1.0 / dx) if x != gx else INF
	var dtz := absf(1.0 / dz) if z != gz else INF
	while from != goal:
		var next := from
		var crossed := 0
		if absf(tx - tz) < 0.000001:
			var across_x := from + sx
			var across_z := from + sz
			next = across_x + sz
			crossed = x_link | z_link
			if avoid_edges and (clear_cells[across_x] == 0 or clear_cells[across_z] == 0):
				return false
			if ranged:
				if (blocked[across_x] != 0 and not is_low_rock(across_x)
						or blocked[across_z] != 0 and not is_low_rock(across_z)):
					return false
			elif (steps[across_x] == 0 or steps[across_z] == 0
					or elevation_links[across_x] & z_link == 0 or elevation_links[across_z] & x_link == 0):
				return false
			x += sx
			z += 1 if sz > 0 else -1
			tx = tx + dtx if x != gx else INF
			tz = tz + dtz if z != gz else INF
		elif tx < tz:
			next += sx
			crossed = x_link
			x += sx
			tx = tx + dtx if x != gx else INF
		else:
			next += sz
			crossed = z_link
			z += 1 if sz > 0 else -1
			tz = tz + dtz if z != gz else INF
		if ranged:
			if blocked[next] != 0 and not is_low_rock(next):
				return false
		elif steps[next] == 0 or elevation_links[from] & crossed != crossed:
			return false
		if avoid_edges and clear_cells[next] == 0:
			return false
		from = next
	return true

func is_low_rock(cell: int) -> bool:
	# Low coastal skerries sit below a projectile's path across the old shoreline.
	return not rock_cells.is_empty() and rock_cells[cell] != 0 and levels[cell] == 0

func line_clear(a: Vector3, b: Vector3, mounted := false, ranged := false, avoid_edges := false) -> bool:
	if level_height > 0.0:
		return elevated_line_clear(a, b, mounted, ranged, avoid_edges)
	var here := tile(a)
	var goal := tile(b)
	if not walkable(goal) and not (lighthouse and ranged and in_bounds(goal) and land[index(goal)] == 0):
		return false
	if here != goal and not walkable(here):
		return false
	if avoid_edges and clear_cells[index(goal)] == 0:
		return false
	if mounted and mounted_cells[index(goal)] == 0:
		return false
	var flat := level_height <= 0 and not mounted
	var over_parapet := ranged and not wall_archer_cells.is_empty() and wall_archer_cells[index(here)] != 0
	var cells := clear_cells if avoid_edges else parapet_sight if over_parapet else walkable_cells
	# On flat terrain, two walkable orthogonal neighbors always share an edge.
	if here == goal or (level_height <= 0 and absi(here.x - goal.x) + absi(here.y - goal.y) == 1):
		return true
	if flat:
		# 边界矩形全可通行时，线段一定可通行。
		var stride := width + 1
		var upper := mini(here.y, goal.y) * stride
		var lower := (maxi(here.y, goal.y) + 1) * stride
		var left := mini(here.x, goal.x)
		var right := maxi(here.x, goal.x) + 1
		var prefix := margin_prefix if avoid_edges else blocked_prefix
		if prefix[lower + right] - prefix[lower + left] == prefix[upper + right] - prefix[upper + left]:
			return true
		if avoid_edges and (here.x == goal.x or here.y == goal.y):
			# The starting cell may be at the edge when stepping away from a wall.
			var obstacles := prefix[lower + right] - prefix[lower + left] - prefix[upper + right] + prefix[upper + left]
			return obstacles == 1 and clear_cells[index(here)] == 0
		if not over_parapet and (here.x == goal.x or here.y == goal.y):
			return false
	var delta := Vector2(b.x - a.x, b.z - a.z)
	var step := Vector2i(signf(delta.x), signf(delta.y))
	var tx := (here.x + (1 if step.x > 0 else 0) - a.x) / delta.x if step.x != 0 else INF
	var tz := (here.y + (1 if step.y > 0 else 0) - a.z) / delta.y if step.y != 0 else INF
	var dx := absf(1.0 / delta.x) if step.x != 0 else INF
	var dz := absf(1.0 / delta.y) if step.y != 0 else INF
	while here != goal:
		if here.x == goal.x:
			tx = INF
		if here.y == goal.y:
			tz = INF
		var next := here
		if absf(tx - tz) < 0.000001:
			var x := here + Vector2i(step.x, 0)
			var z := here + Vector2i(0, step.y)
			next += step
			if avoid_edges and (cells[index(x)] == 0 or cells[index(z)] == 0):
				return false
			if flat:
				if cells[x.y * width + x.x] == 0 or cells[z.y * width + z.x] == 0 or cells[next.y * width + next.x] == 0:
					return false
			else:
				if not can_cross(here, x, mounted, ranged) or not can_cross(here, z, mounted, ranged):
					return false
				if not can_cross(x, next, mounted, ranged) or not can_cross(z, next, mounted, ranged):
					return false
			tx += dx
			tz += dz
		elif tx < tz:
			next.x += step.x
			tx += dx
			if not (cells[next.y * width + next.x] != 0 if flat else can_cross(here, next, mounted, ranged)):
				return false
		else:
			next.y += step.y
			tz += dz
			if not (cells[next.y * width + next.x] != 0 if flat else can_cross(here, next, mounted, ranged)):
				return false
		if avoid_edges and not flat and cells[index(next)] == 0:
			return false
		here = next
	return true

func can_cross(from: Vector2i, to: Vector2i, mounted: bool, ranged: bool) -> bool:
	if ranged and level_height > 0:
		return in_bounds(to) and blocked[index(to)] == 0
	if not walkable(to):
		return false
	var i := index(to)
	return (not mounted or mounted_cells[i] != 0) and (level_height <= 0 or adjacency[index(from)].has(i))

func nearest(p: Vector3) -> Vector3:
	if is_walkable_at(p):
		return p
	var best := Vector3.ZERO
	var distance := INF
	for i in land.size():
		if land[i] == 0 or blocked[i] != 0:
			continue
		var q := point(i)
		var d := Vector2(q.x - p.x, q.z - p.z).length_squared()
		if d < distance:
			distance = d
			best = q
	return best

func neighbors(i: int, cave: bool, climb := false) -> Array:
	var out: Array = []
	for j in adjacency[i]:
		if blocked[j] == 0:
			out.append([j, 1.0])
	if climb:
		for j in climb_edges[i]:
			if blocked[j] == 0:
				out.append([j, climb_cost])
	if cave and cfg.cave_enabled:
		if i == cave_a:
			out.append([cave_b, cave_cost])
		elif i == cave_b:
			out.append([cave_a, cave_cost])
	return out

func _push(heap: Array, entry: Array) -> void:
	heap.append(entry)
	var child := heap.size() - 1
	while child > 0:
		var parent := (child - 1) / 2
		if heap[parent][0] < entry[0] or (heap[parent][0] == entry[0] and heap[parent][1] <= entry[1]):
			break
		heap[child] = heap[parent]
		child = parent
	heap[child] = entry

func _pop(heap: Array) -> Array:
	var first: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return first
	var parent := 0
	while parent * 2 + 1 < heap.size():
		var child := parent * 2 + 1
		if child + 1 < heap.size() and (heap[child + 1][0] < heap[child][0] or (heap[child + 1][0] == heap[child][0] and heap[child + 1][1] < heap[child][1])):
			child += 1
		if last[0] < heap[child][0] or (last[0] == heap[child][0] and last[1] <= heap[child][1]):
			break
		heap[parent] = heap[child]
		parent = child
	heap[parent] = last
	return first

func _propagate(f: Dictionary, heap: Array) -> int:
	if not f.climb and not (f.cave and cfg.cave_enabled):
		var integer_seeds := true
		for item in heap:
			if item[0] < float(cfg.flow_infinity) and item[0] != floorf(item[0]):
				integer_seeds = false
				break
		if integer_seeds:
			return _propagate_ground_edges(f, heap)
	return _propagate_heap(f, heap)

func _propagate_ground_edges(f: Dictionary, seeds: Array) -> int:
	# 地面边权是整数。按距离分层、层内按格号排序，与堆的 (距离, 格号) 次序一致。
	var buckets := {}
	var first := -1
	var last := 0
	for item in seeds:
		if item[0] >= float(cfg.flow_infinity):
			continue
		var distance := int(item[0])
		if not buckets.has(distance):
			buckets[distance] = []
		buckets[distance].append(item[1])
		first = distance if first < 0 else mini(first, distance)
		last = maxi(last, distance)
	if first < 0:
		return 0
	var dist: PackedFloat64Array = f.dist
	var next: PackedInt32Array = f.next
	var count := 0
	var mounted: bool = f.mounted
	var cursor := first
	var goal: int = f.goal
	while cursor <= last:
		if not buckets.has(cursor):
			cursor += 1
			continue
		var layer: Array = buckets[cursor]
		buckets.erase(cursor)
		layer.sort()
		for i in layer:
			if dist[i] != cursor:
				continue
			count += 1
			var d := cursor + 1 + (edge_cost if clear_cells[i] == 0 and i != goal else 0)
			for j in adjacency[i]:
				if blocked[j] == 0 and d < dist[j] and (not mounted or mounted_cells[j] != 0):
					dist[j] = d
					next[j] = i
					if not buckets.has(d):
						buckets[d] = []
					buckets[d].append(j)
					last = maxi(last, d)
		cursor += 1
	f.dist = dist
	f.next = next
	return count

func _propagate_heap(f: Dictionary, heap: Array) -> int:
	# PackedArray 放在局部变量中更新，避免每条边反复经 Dictionary 取写。
	var dist: PackedFloat64Array = f.dist
	var next: PackedInt32Array = f.next
	var cave: bool = f.cave and cfg.cave_enabled
	var goal: int = f.goal
	var count := 0
	while not heap.is_empty():
		var item := _pop(heap)
		var i: int = item[1]
		if item[0] != dist[i]:
			continue
		count += 1
		var d: float = item[0] + 1.0 + (edge_cost if clear_cells[i] == 0 and i != goal else 0)
		for j in adjacency[i]:
			if blocked[j] == 0 and d < dist[j]:
				dist[j] = d
				next[j] = i
				_push(heap, [d, j])
		if f.climb:
			var cost: float = item[0] + climb_cost
			for j in climb_edges[i]:
				if blocked[j] == 0 and cost < dist[j]:
					dist[j] = cost
					next[j] = i
					_push(heap, [cost, j])
		if cave and (i == cave_a or i == cave_b):
			var j := cave_b if i == cave_a else cave_a
			var cd: float = item[0] + cave_cost
			if cd < dist[j]:
				dist[j] = cd
				next[j] = i
				_push(heap, [cd, j])
	f.dist = dist
	f.next = next
	return count

func _build_field(g: int, cave: bool, mounted := false, climb := false) -> Dictionary:
	var dist := PackedFloat64Array()
	dist.resize(land.size())
	dist.fill(float(cfg.flow_infinity))
	var next := PackedInt32Array()
	next.resize(land.size())
	next.fill(-1)
	var f := {"goal": g, "cave": cave, "mounted": mounted, "climb": climb, "dist": dist, "next": next}
	if not mounted or mounted_cells[g] != 0:
		dist[g] = 0
		f.dist = dist
		_propagate(f, [[0.0, g]])
	return f

func prewarm(goal: Vector3, cave: bool = false) -> void:
	var g := index(tile(nearest(goal)))
	var key := Vector3i(g, int(cave), 0)
	if fields.has(key) or prebuilt.has(key) or fields.size() + prebuilt.size() >= int(cfg.flow_cache_limit):
		return
	prebuilt[key] = _build_field(g, cave)

func field(goal: Vector3, cave: bool, mounted := false, climb := false) -> Dictionary:
	return field_at(index(tile(nearest(goal))), cave, mounted, climb)

func field_at(g: int, cave: bool, mounted: bool, climb: bool) -> Dictionary:
	if mounted:
		if not mounted_fields.has(g):
			if mounted_fields.size() >= int(cfg.flow_cache_limit):
				mounted_fields.erase(mounted_fields.keys()[0])
			mounted_fields[g] = _build_field(g, false, true)
		return mounted_fields[g]
	var key := Vector3i(g, int(cave), int(climb))
	if fields.has(key):
		return fields[key]
	if fields.size() >= int(cfg.flow_cache_limit):
		fields.erase(fields.keys()[0])
	var f: Dictionary
	if prebuilt.has(key):
		f = prebuilt[key]
		prebuilt.erase(key)
	else:
		# 预热项不占用正式 FIFO 插入位置，也不能挤掉已经使用的流场。
		if fields.size() + prebuilt.size() >= int(cfg.flow_cache_limit):
			prebuilt.erase(prebuilt.keys()[0])
		f = _build_field(g, cave, false, climb)
	fields[key] = f
	return f

func distance(a: Vector3, b: Vector3, cave: bool = false, mounted := false, climb := false) -> float:
	if not cave and line_clear(a, b, mounted):
		return Vector2(b.x - a.x, b.z - a.z).length()
	return field(b, cave, mounted, climb).dist[index(tile(a))] if is_walkable_at(a) else float(cfg.flow_infinity)

func cave_can_shorten(a: Vector3, b: Vector3, direct_length: float) -> bool:
	# Even a straight line to and from each mouth must pay the transit time.
	if direct_length <= cave_cost:
		return false
	a.y = 0.0
	b.y = 0.0
	var limit := direct_length - cave_cost
	return (a.distance_to(cave_start) + b.distance_to(cave_end) < limit
		or a.distance_to(cave_end) + b.distance_to(cave_start) < limit)

func direction(a: Vector3, b: Vector3, cave := false, mounted := false, climb := false, structure_goal := false) -> Vector3:
	var from := tile(a)
	var to := tile(b)
	if not walkable(from) or not walkable(to):
		return Vector3.ZERO
	var direct := Vector3(b.x - a.x, 0, b.z - a.z)
	var close := direct.length_squared() <= direct_path_sq
	if (close or (not climb and (not cave or not cave_can_shorten(a, b, direct.length())))) and line_clear(a, b, mounted, false, not (close and structure_goal)):
		return direct.limit_length(1.0)
	var i := index(from)
	var goal := index(to)
	var f := field_at(goal, cave, mounted, climb)
	var next: PackedInt32Array = f.next
	var j := next[i]
	if j < 0:
		return direct.limit_length(1.0) if i == goal else Vector3.ZERO
	if (cave or climb) and not adjacency[i].has(j):
		return (point(i) - Vector3(a.x, 0, a.z)).limit_length(1.0)
	var aim := b if j == goal else point(j)
	# Only shortcut while keeping the field's preferred clearance. The next
	# edge always remains available through a tight approach or doorway.
	if clear_cells[j] != 0 and lookahead_cells > 1:
		lookahead_path[0] = j
		var length := 1
		while length < lookahead_cells:
			var ahead := next[j]
			if ahead < 0 or clear_cells[ahead] == 0 or ((cave or climb) and not adjacency[j].has(ahead)):
				break
			lookahead_path[length] = ahead
			length += 1
			j = ahead
		for step in range(length - 1, 0, -1):
			var candidate := lookahead_path[step]
			var p := b if candidate == goal else point(candidate)
			if line_clear(a, p, mounted, false, true):
				aim = p
				break
	return (aim - Vector3(a.x, aim.y, a.z)).limit_length(1.0)

func spread_direction(a: Vector3, direction: Vector3, offset: float) -> Vector3:
	if is_zero_approx(offset) or direction == Vector3.ZERO or clear_cells[index(tile(a))] == 0:
		return direction
	var forward := direction.normalized()
	var lateral := Vector3(-forward.z, 0, forward.x) * offset
	var target := a + forward * lateral_lookahead + lateral
	if line_clear(a, target, false, false, true):
		return (target - a).normalized() * direction.length()
	return direction

func climb_destination(a: Vector3, goal: Vector3, cave: bool) -> Vector3:
	if not is_walkable_at(a) or not is_walkable_at(goal):
		return Vector3.INF
	var i := index(tile(a))
	var center := point(i)
	if climb_edges[i].is_empty() or Vector2(a.x - center.x, a.z - center.z).length_squared() > float(cfg.path_arrival_radius) ** 2:
		return Vector3.INF
	var j: int = field(goal, cave, false, true).next[i]
	return point(j) if climb_edges[i].has(j) else Vector3.INF

func change(rect: Array, open: bool, at: float, reason: String) -> void:
	var changed: Array = []
	for t in rect_cells(rect):
		var i := index(t)
		if blocked[i] != int(not open):
			blocked[i] = int(not open)
			changed.append(i)
	if changed.is_empty():
		return
	var previous_clearance := clear_cells.duplicate()
	refresh_walkability()
	refresh_clearance()
	refresh_mounted_cells()
	var cost_changes: Array = []
	for i in clear_cells.size():
		if clear_cells[i] != previous_clearance[i] and walkable_cells[i] != 0 and i not in changed:
			cost_changes.append(i)
	# 拓扑改变后丢弃未使用的预热场，首次使用仍等价于当时完整构建。
	prebuilt.clear()
	var visits := 0
	for f in fields.values():
		var heap: Array = []
		var affected := false
		for i in changed + cost_changes:
			if f.dist[i] < float(cfg.flow_infinity):
				affected = true
			if open:
				for edge in neighbors(i, f.cave, f.climb):
					if f.dist[edge[0]] < float(cfg.flow_infinity):
						affected = true
		if not affected:
			continue
		if not open:
			# 关口及邻格涨价，只失效依赖这些格子的子树。
			var invalid := {}
			var queue: Array = changed + cost_changes
			var cursor := 0
			while cursor < queue.size():
				var i: int = queue[cursor]
				cursor += 1
				if invalid.has(i):
					continue
				invalid[i] = true
				for edge in neighbors(i, f.cave, f.climb):
					var j: int = edge[0]
					if f.next[j] == i:
						queue.append(j)
			for i in invalid:
				f.dist[i] = float(cfg.flow_infinity)
				f.next[i] = -1
			for i in invalid:
				if blocked[i] != 0:
					continue
				if i == f.goal:
					f.dist[i] = 0.0
					_push(heap, [0.0, i])
				for edge in neighbors(i, f.cave, f.climb):
					if not invalid.has(edge[0]) and f.dist[edge[0]] < float(cfg.flow_infinity):
						_push(heap, [f.dist[edge[0]], edge[0]])
		else:
			for i in cost_changes:
				_push(heap, [f.dist[i], i])
			for i in changed:
				if i == f.goal:
					f.dist[i] = 0.0
					_push(heap, [0.0, i])
				for edge in neighbors(i, f.cave, f.climb):
					_push(heap, [f.dist[edge[0]], edge[0]])
		visits += _propagate(f, heap)
	flow_repairs += 1
	repaired_cells += visits
	topology_events.append({"time": snappedf(at, 0.001), "reason": reason, "changed_cells": changed.size(), "relaxed_cells": visits})
