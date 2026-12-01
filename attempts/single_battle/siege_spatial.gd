extends RefCounted
## 细网格随单位移动更新；保留粗网格快照的候选边界与遍历次序。
## 队友协同查询按 id 返回，等价于原来的 squad.units 顺序。

const Soldier := preload("siege_unit.gd")
const Map := preload("siege_map.gd")
const NO_UNITS: Array = []
const NO_CELL := Vector2i(2147483647, 2147483647)
const NO_KEY := Vector3i(0, -1, 0)

var bins: Dictionary[Vector3i, Array] = {}
var giant_bins: Dictionary[Vector3i, Array] = {}
var coarse_bins: Dictionary[Vector3i, Array] = {}
var coarse_min: Array[Vector2i] = [NO_CELL, NO_CELL]
var coarse_max: Array[Vector2i] = [-NO_CELL, -NO_CELL]
# 只查询本步有破阵巨人的格子。跨格时登记新格，逐格检查仍以实时细网格为准。
var breach_cells: Array[Vector3i] = []
var counts := [0, 0]
var max_radius := [0.0, 0.0]
var members: Array = []
var keys: Array[Vector3i] = []
var snapshot: Array[Vector2i] = []
var contacts: Array[int] = []
var contact_forces := PackedVector3Array()
var candidate_ids: Array[int] = []
var neighbor_distances: Array[Vector2] = []
var cell_size := 1.0
var coarse_size := 3.0
var rank_stride := 1

func key(p: Vector3, faction: int) -> Vector3i:
	return Vector3i(floori(p.x / cell_size), faction, floori(p.z / cell_size))

func rebuild(units: Array, fine_size: float, legacy_size: float) -> void:
	cell_size = fine_size
	coarse_size = legacy_size
	bins.clear()
	giant_bins.clear()
	coarse_bins.clear()
	coarse_min.fill(NO_CELL)
	coarse_max.fill(-NO_CELL)
	counts[0] = 0
	counts[1] = 0
	max_radius[0] = 0.0
	max_radius[1] = 0.0
	members = units
	keys.resize(units.size())
	snapshot.resize(units.size())
	contact_forces.resize(units.size())
	rank_stride = units.size() + 1
	for u: Soldier in units:
		var id := u.id
		keys[id] = NO_KEY
		snapshot[id] = NO_CELL
		if not u.targetable():
			continue
		var p := u.nav_pos
		var faction := u.faction
		var k := key(p, faction)
		keys[id] = k
		if not bins.has(k):
			bins[k] = []
		bins[k].append(u)
		if u.kind == "giant":
			if not giant_bins.has(k):
				giant_bins[k] = []
			giant_bins[k].append(u)
		var coarse := Vector2i(floori(p.x / coarse_size), floori(p.z / coarse_size))
		var coarse_key := Vector3i(coarse.x, faction, coarse.y)
		snapshot[id] = coarse
		if not coarse_bins.has(coarse_key):
			coarse_bins[coarse_key] = []
			coarse_min[faction] = coarse_min[faction].min(coarse)
			coarse_max[faction] = coarse_max[faction].max(coarse)
		coarse_bins[coarse_key].append(u)
		counts[faction] += 1
		max_radius[faction] = maxf(max_radius[faction], absf(u.radius))

func moved(u: Soldier) -> void:
	# 伤害和洞内状态仍在查询时检查；这里仅维护位置。
	var id := u.id
	if id >= keys.size():
		return
	var old := keys[id]
	if (old != NO_KEY and u.nav_pos == u.previous_pos) or not u.targetable():
		return
	var k := key(u.nav_pos, u.faction)
	if old == k:
		return
	if old != NO_KEY:
		bins[old].erase(u)
		if bins[old].is_empty():
			bins.erase(old)
	if not bins.has(k):
		bins[k] = []
	bins[k].append(u)
	if u.kind == "giant":
		if old != NO_KEY:
			giant_bins[old].erase(u)
			if giant_bins[old].is_empty():
				giant_bins.erase(old)
		if not giant_bins.has(k):
			giant_bins[k] = []
		giant_bins[k].append(u)
	keys[id] = k
	if u.breach_heading != Vector3.ZERO:
		track_breach_cell(u)

func track_breach_cell(u: Soldier) -> void:
	var k := keys[u.id] if u.id < keys.size() else key(u.nav_pos, u.faction)
	if k != NO_KEY:
		# Vector3i 按 (z, x, 阵营) 排序，保持原格子遍历次序。
		var cell := Vector3i(k.z, k.x, k.y)
		var i := breach_cells.bsearch(cell)
		if i == breach_cells.size() or breach_cells[i] != cell:
			breach_cells.insert(i, cell)

func blocks_movement(u: Soldier, terrain: Map, slack: float) -> bool:
	var faction := u.faction
	if counts[faction] == 0:
		return false
	var ahead := u.walk_dir.normalized()
	if ahead == Vector3.ZERO:
		return false
	var p := u.nav_pos
	var low := Vector2i(floori((p.x - 1.0) / coarse_size), floori((p.z - 1.0) / coarse_size))
	var high := Vector2i(floori((p.x + 1.0) / coarse_size), floori((p.z + 1.0) / coarse_size))
	var blocker := u.queue_blocker
	if blocker >= 0 and blocks(u, members[blocker], terrain, ahead, slack, low, high):
		return true
	u.queue_blocker = -1
	# 阻挡者位于一个前向矩形内，以对角线限定细格搜索。
	var widest := absf(u.radius) + float(max_radius[faction])
	var search := minf(1.0, Vector2(widest + maxf(0.0, slack), widest).length() + 0.00001)
	for z in range(floori((p.z - search) / cell_size), floori((p.z + search) / cell_size) + 1):
		for x in range(floori((p.x - search) / cell_size), floori((p.x + search) / cell_size) + 1):
			for friend: Soldier in bins.get(Vector3i(x, faction, z), NO_UNITS):
				if friend != u and friend.id != blocker and blocks(u, friend, terrain, ahead, slack, low, high):
					u.queue_blocker = friend.id
					return true
	return false

func blocks(u: Soldier, friend: Soldier, terrain: Map, ahead: Vector3, slack: float, low: Vector2i, high: Vector2i) -> bool:
	if u.kind == "giant" and u.mass > friend.mass and (u.breach_heading != Vector3.ZERO or u.crossing_passage or (u.enemy_visible and u.enemy_dist <= u.chase_radius)):
		return false
	var p := u.nav_pos
	var q := friend.nav_pos
	var offset := Vector3(q.x - p.x, 0, q.z - p.z)
	var along := offset.dot(ahead)
	var reach := u.radius + friend.radius
	if along <= 0 or along > reach + slack or offset.length_squared() > 1.0:
		return false
	if (offset - ahead * along).length_squared() >= reach ** 2 or not friend.targetable():
		return false
	var coarse := snapshot[friend.id]
	if coarse.x < low.x or coarse.x > high.x or coarse.y < low.y or coarse.y > high.y:
		return false
	var slot := u.slot
	if slot == friend.slot or terrain.tile(slot) == terrain.tile(friend.slot):
		var remaining := Vector2(p.x - slot.x, p.z - slot.z).length()
		var friend_remaining := Vector2(q.x - slot.x, q.z - slot.z).length()
		if friend_remaining > remaining or (is_equal_approx(friend_remaining, remaining) and friend.id > u.id):
			return false
	return terrain.line_clear(p, q)

func yield_to_breach(u: Soldier, terrain: Map, direction: Vector3, stride: float, length: float, margin: float) -> Vector3:
	var p := u.nav_pos
	var nearest := length * length
	var heading := Vector3.ZERO
	var lateral := 0.0
	var width := 0.0
	var low := Vector2i(floori((p.x - length) / cell_size), floori((p.z - length) / cell_size))
	var high := Vector2i(floori((p.x + length) / cell_size), floori((p.z + length) / cell_size))
	var faction := u.faction
	var start := breach_cells.bsearch(Vector3i(low.y, -NO_CELL.x, 0))
	for i in range(start, breach_cells.size()):
		var cell := breach_cells[i]
		if cell.x > high.y:
			break
		if cell.y < low.x or cell.y > high.x or cell.z != faction:
			continue
		for giant: Soldier in giant_bins.get(Vector3i(cell.y, faction, cell.x), NO_UNITS):
			if giant.breach_heading == Vector3.ZERO or giant.mass <= u.mass or not giant.targetable():
				continue
			var q := giant.nav_pos
			var offset := Vector3(p.x - q.x, 0, p.z - q.z)
			var along := offset.dot(giant.breach_heading)
			var dist_sq := offset.length_squared()
			if along <= 0 or dist_sq >= nearest:
				continue
			var side := Vector3(-giant.breach_heading.z, 0, giant.breach_heading.x)
			var across := offset.dot(side)
			var lane := u.radius + giant.radius + margin
			if absf(across) > lane + stride or not terrain.line_clear(p, q):
				continue
			nearest = dist_sq
			heading = side
			lateral = across
			width = lane
	if heading == Vector3.ZERO:
		return direction
	var sign := signf(lateral) if absf(lateral) > 0.000001 else (1.0 if u.id % 2 == 0 else -1.0)
	var remaining := width - absf(lateral)
	if remaining <= 0:
		var inward := direction.dot(heading) * sign
		return direction + heading * sign * maxf(0, remaining / stride - inward)
	var mounted := u.kind == "cavalry"
	if terrain.line_clear(p, p + heading * sign * remaining, mounted):
		return heading * sign * minf(1.0, remaining / stride)
	remaining = width + absf(lateral)
	if terrain.line_clear(p, p - heading * sign * remaining, mounted):
		return -heading * sign * minf(1.0, remaining / stride)
	# 两侧都封闭时留在通道中，避免向巨人继续挤压。
	return Vector3.ZERO

func enemy_path_clear(u: Soldier, destination: Vector3, start := Vector3.INF) -> bool:
	if not start.is_finite():
		start = u.nav_pos
	var faction := 1 - u.faction
	var step := Vector2(destination.x - start.x, destination.z - start.z)
	var travel_sq := step.length_squared()
	if travel_sq == 0 or counts[faction] == 0:
		return true
	var radius := u.radius + float(max_radius[faction])
	for z in range(floori((minf(start.z, destination.z) - radius) / cell_size), floori((maxf(start.z, destination.z) + radius) / cell_size) + 1):
		for x in range(floori((minf(start.x, destination.x) - radius) / cell_size), floori((maxf(start.x, destination.x) + radius) / cell_size) + 1):
			for enemy: Soldier in bins.get(Vector3i(x, faction, z), NO_UNITS):
				if not enemy.targetable():
					continue
				var offset := Vector2(enemy.nav_pos.x - start.x, enemy.nav_pos.z - start.z)
				var fraction := clampf(offset.dot(step) / travel_sq, 0, 1)
				if fraction > 0 and offset.distance_squared_to(step * fraction) < (u.radius + enemy.radius) ** 2:
					return false
	return true

static func contact_force(u: Soldier, other: Soldier, delta: Vector3, distance: float, desired: float, strength: float) -> Vector3:
	var direction := delta / distance if distance > 0.000001 else Vector3.RIGHT * (1 if u.id > other.id else -1)
	var share := 2.0 * other.mass / (u.mass + other.mass)
	return direction * (desired - distance) * strength * share

func separate(u: Soldier, terrain: Map, radius: float, slack: float, strength: float) -> Vector3:
	var p := u.nav_pos
	var id := u.id
	var body_radius := u.radius
	radius = minf(radius, body_radius + maxf(max_radius[0], max_radius[1]) + slack)
	var radius_sq := radius * radius
	var low := Vector2i(floori((p.x - radius) / coarse_size), floori((p.z - radius) / coarse_size))
	var high := Vector2i(floori((p.x + radius) / coarse_size), floori((p.z + radius) / coarse_size))
	var columns := high.x - low.x + 1
	var first_x := floori((p.x - radius) / cell_size)
	var last_x := floori((p.x + radius) / cell_size)
	var first_z := floori((p.z - radius) / cell_size)
	var last_z := floori((p.z + radius) / cell_size)
	var flat := terrain.level_height <= 0
	var force := Vector3.ZERO
	for faction in 2:
		if counts[faction] == 0:
			continue
		contacts.clear()
		for z in range(first_z, last_z + 1):
			for x in range(first_x, last_x + 1):
				for other: Soldier in bins.get(Vector3i(x, faction, z), NO_UNITS):
					var other_id := other.id
					if other_id == id:
						continue
					var q := other.nav_pos
					var delta := Vector3(p.x - q.x, 0, p.z - q.z)
					var d_sq := delta.length_squared()
					if d_sq > radius_sq or not other.targetable():
						continue
					var coarse := snapshot[other_id]
					if coarse.x < low.x or coarse.x > high.x or coarse.y < low.y or coarse.y > high.y:
						continue
					var d := delta.length()
					var desired := body_radius + other.radius + slack
					if d >= desired or (not flat and not terrain.line_clear(p, q)):
						continue
					var rank: int = (coarse.y - low.y) * columns + coarse.x - low.x
					contacts.append(rank * rank_stride + other_id)
					contact_forces[other_id] = contact_force(u, other, delta, d, desired, strength)
		# 按粗格快照及单位 ID 累加，保留原浮点运算顺序。
		if contacts.size() > 1:
			contacts.sort()
		for rank in contacts:
			force += contact_forces[rank % rank_stride]
	return force

func _collect(p: Vector3, radius: float, faction: int, legacy: bool, ordered: bool) -> void:
	candidate_ids.clear()
	var low := Vector2i(floori((p.x - radius) / coarse_size), floori((p.z - radius) / coarse_size))
	var high := Vector2i(floori((p.x + radius) / coarse_size), floori((p.z + radius) / coarse_size))
	var columns := high.x - low.x + 1
	var radius_sq := radius * radius
	for z in range(floori((p.z - radius) / cell_size), floori((p.z + radius) / cell_size) + 1):
		for x in range(floori((p.x - radius) / cell_size), floori((p.x + radius) / cell_size) + 1):
			for u: Soldier in bins.get(Vector3i(x, faction, z), NO_UNITS):
				if Vector2(u.nav_pos.x - p.x, u.nav_pos.z - p.z).length_squared() > radius_sq:
					continue
				var rank := u.id
				if legacy:
					var cell := snapshot[u.id]
					if not u.targetable():
						continue
					if cell.x < low.x or cell.x > high.x or cell.y < low.y or cell.y > high.y:
						continue
					if ordered:
						rank += ((cell.y - low.y) * columns + cell.x - low.x) * rank_stride
				elif not u.alive_grounded.active:
					continue
				candidate_ids.append(rank)

func count(p: Vector3, radius: float, faction: int) -> int:
	_collect(p, radius, faction, true, false)
	return candidate_ids.size()

func query(p: Vector3, radius: float, faction: int, legacy: bool = true) -> Array:
	_collect(p, radius, faction, legacy, true)
	# 整数原生排序避免每次比较回调 GDScript；解码后仍是原粗格次序。
	candidate_ids.sort()
	var out: Array = []
	for id in candidate_ids:
		out.append(members[id % rank_stride if legacy else id])
	return out

func fill_adjacent(u: Soldier, radius: float, radius_sq: float, count: int, out: Array) -> void:
	out.clear()
	if count == 0:
		return
	neighbor_distances.clear()
	var p := u.nav_pos
	var faction := u.faction
	var id := u.id
	if id >= keys.size() or keys.size() != members.size():
		var squad: Array = u.squad.units
		for other: Soldier in squad:
			if other == u or not other.alive_grounded.active or not other.targetable():
				continue
			var d := (other.nav_pos - p).length_squared()
			if d < radius_sq:
				neighbor_distances.append(Vector2(d, other.id))
	else:
		for z in range(floori((p.z - radius) / cell_size), floori((p.z + radius) / cell_size) + 1):
			for x in range(floori((p.x - radius) / cell_size), floori((p.x + radius) / cell_size) + 1):
				for other: Soldier in bins.get(Vector3i(x, faction, z), NO_UNITS):
					if other == u:
						continue
					var d := (other.nav_pos - p).length_squared()
					if d < radius_sq and other.alive_grounded.active and other.targetable():
						neighbor_distances.append(Vector2(d, other.id))
	if neighbor_distances.size() > 1:
		neighbor_distances.sort()
		# 等距时按原 ID 输入顺序重放 Godot 的距离排序。
		for i in range(1, mini(count + 1, neighbor_distances.size())):
			if neighbor_distances[i - 1].x == neighbor_distances[i].x:
				neighbor_distances.sort_custom(func(a: Vector2, b: Vector2): return a.y < b.y)
				neighbor_distances.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
				break
	for i in mini(count, neighbor_distances.size()):
		var other_id := int(neighbor_distances[i].y)
		out.append(members[other_id] if not members.is_empty() else u.main.units[other_id])

func clear() -> void:
	bins.clear()
	coarse_bins.clear()
	members = []
	keys.clear()
	snapshot.clear()
