extends RefCounted
## 固定周期感知 → 预留兵员 → 延迟出发 → 实际行军；不补伤亡、不修墙。

const Map = preload("res://attempts/single_battle/siege_map.gd")
const Soldier := preload("siege_unit.gd")
var travel_map = Map.new()
var history: Array = []
var main
var next_think := 0.0
var cooldown := {}
var threats := {}
var decisions: Array = []
var dispatches := 0
var reinforcements_arrived := false
var city_response := false
var outpost_last_contact := {}

func setup(world) -> void:
	main = world
	city_response = main.params.map.has("keep_passage")
	travel_map.setup(main.params)
	if main.params.structures.gate_auto_open:
		travel_map.change(main.params.map.gate_rect, true, 0, "estimate_gate_access")
	for zone in main.params.map.zones:
		cooldown[zone.id] = 0.0
		threats[zone.id] = 0.0
		# 初始化阶段完成常用目标场；正式缓存仍按首次使用顺序插入。
		main.terrain.prewarm(main.zone_point(zone.id))
		travel_map.field(main.zone_point(zone.id), false)

func record(event: Dictionary) -> void:
	event.time = snappedf(main.time, 0.001)
	decisions.append(event)

func tick() -> void:
	if main.retreat_started:
		return
	var cfg: Dictionary = main.params.director
	for u in main.sides[1].units:
		if not u.alive or u.dispatch_at < 0 or main.time < u.dispatch_at:
			continue
		var from: String = u.assigned
		var retained := 0
		var minimum := 0
		for zone in main.params.map.zones:
			if zone.id == from:
				minimum = int(zone.min_garrison)
		for friend in main.sides[1].units:
			if friend.alive and friend.assigned == from and not friend.marching and main.terrain.zone_at(friend.nav_pos) == from:
				retained += 1
		if retained <= minimum:
			record({"event": "cancelled", "unit": u.id, "from": from, "to": u.dispatch_to, "reason": "garrison_min_after_losses"})
			u.dispatch_to = ""
			u.dispatch_at = -1
			continue
		u.mission_from = from
		u.departed_at = main.time
		u.expected_arrival = main.time + travel_seconds(u.nav_pos, main.zone_point(u.dispatch_to), u.speed, u.kind == "cavalry")
		u.assigned = u.dispatch_to
		u.dispatch_to = ""
		u.dispatch_at = -1
		begin_mission(u)
		u.anchor = main.zone_point(u.assigned)
		u.slot = u.anchor
		dispatches += 1
		record({"event": "depart", "unit": u.id, "kind": u.kind, "from": from, "to": u.assigned, "reason": "perceived_threat", "estimated_arrival_at": snappedf(u.expected_arrival, 0.001), "estimated_travel_seconds": snappedf(u.expected_arrival - main.time, 0.001)})
	var rein: Dictionary = main.params.reinforcements
	if rein.enabled and not reinforcements_arrived and main.time >= float(main.params.simulation.night_seconds) - float(rein.seconds_before_dawn):
		reinforcements_arrived = true
		var total := 0
		for group in rein.units:
			for n in int(group.count):
				var p: Vector3 = main.terrain.vec(rein.spawn) + main.formation_offset(total)
				var u = main.spawn(group.kind, 1, p, "keep")
				u.reserve = true
				total += 1
		record({"event": "kingdom_reinforcements", "count": total})
	if main.time < next_think:
		return
	next_think = main.time + float(cfg.think_seconds)
	var visible: Array = []
	for ghost in main.sides[0].units:
		if ghost.alive and ghost.cave_until < 0 and perceived(ghost):
			visible.append(ghost)
	if city_response:
		respond_to_city(visible)
	var responding := {}
	for z in main.params.map.zones:
		var threat := 0.0
		var center: Vector3 = main.zone_point(z.id)
		for u in visible:
			var distance: float = Vector2(u.nav_pos.x - center.x, u.nav_pos.z - center.z).length()
			if main.terrain.zone_at(u.nav_pos) == z.id:
				threat += float(cfg.threat_per_ghost)
			threat += maxf(0, 1 - distance / float(cfg.threat_radius)) * float(cfg.proximity_weight)
		if main.zones[z.id].owner == "ghost" and threat > 0:
			threat += float(cfg.retake_bias)
		if main.terrain.lighthouse and z.id == "oil" and main.zones[z.id].owner == "ghost":
			threat = maxf(threat, float(cfg.threat_threshold))
		threats[z.id] = threat
		var stationed := 0
		var assigned := 0
		responding[z.id] = 0
		for guard in main.sides[1].units:
			if main.effective_defender(guard):
				if guard.assigned == z.id: assigned += 1
				if main.terrain.zone_at(guard.nav_pos) == z.id: stationed += 1
				if guard.dispatch_to == z.id or (not guard.returning and guard.assigned == z.id and guard.home != z.id and guard.dispatch_to.is_empty()):
					responding[z.id] += 1
		history.append({"time": snappedf(main.time, 0.001), "zone": z.id, "threat": snappedf(threat, 0.01), "stationed": stationed, "assigned": assigned})
	for u: Soldier in main.sides[1].units:
		if u.away_on_mission and u.targetable() and not u.marching and u.dispatch_to.is_empty():
			if sees_local_enemy(u, false):
				u.return_clear_since = main.time
			elif main.time + 0.000001 >= u.return_clear_since + float(cfg.return_clear_seconds) and threats[u.assigned] < float(cfg.threat_threshold):
				return_home(u)
		elif u.returning and u.targetable() and main.zones[u.assigned].owner != "defender":
			return_home(u)
	var targets: Array = main.params.map.zones.duplicate()
	targets.sort_custom(func(a, b):
		if threats[a.id] == threats[b.id]:
			return a.id < b.id
		return threats[a.id] > threats[b.id])
	for z in targets:
		if threats[z.id] < float(cfg.threat_threshold) or main.time < cooldown[z.id]:
			continue
		var response := maxi(1, floori(threats[z.id] / maxf(0.001, float(cfg.threat_threshold))))
		var batch := mini(int(cfg.support_batch), response - int(responding[z.id]))
		if batch <= 0:
			continue
		var donors: Array = []
		var available := {}
		for source in main.params.map.zones:
			var count := 0
			for u in main.sides[1].units:
				if u.alive and u.assigned == source.id and u.dispatch_to.is_empty() and not u.marching and main.terrain.zone_at(u.nav_pos) == source.id:
					count += 1
			available[source.id] = maxi(0, count - int(source.min_garrison))
		for u in main.sides[1].units:
			if not main.effective_defender(u) or u.kind == "archer" or not u.outpost.is_empty() or u.cave_until >= 0 or u.assigned == z.id or not u.dispatch_to.is_empty() or u.marching or main.time < u.mission_lock_until:
				continue
			if u.keeps_post():
				continue
			if main.terrain.zone_at(u.nav_pos) != u.assigned:
				continue
			if u.enemy != null and u.enemy_dist < float(cfg.busy_enemy_radius):
				continue
			if available[u.assigned] <= 0:
				continue
			var source_threat: float = threats[u.assigned]
			if source_threat >= float(cfg.threat_threshold):
				continue
			donors.append(u)
		var distances := {}
		var destination: Vector3 = main.zone_point(z.id)
		donors.sort_custom(func(a, b):
			if a.reserve != b.reserve:
				return a.reserve
			if not distances.has(a.id):
				distances[a.id] = main.terrain.distance(a.nav_pos, destination, false, a.kind == "cavalry", a.can_climb and main.terrain.lighthouse)
			if not distances.has(b.id):
				distances[b.id] = main.terrain.distance(b.nav_pos, destination, false, b.kind == "cavalry", b.can_climb and main.terrain.lighthouse)
			var da: float = distances[a.id]
			var db: float = distances[b.id]
			return a.id < b.id if da == db else da < db)
		var selected: Array = []
		var members: Array = []
		for u in donors:
			if selected.size() >= batch:
				break
			if available[u.assigned] <= 0:
				continue
			var travel := travel_seconds(u.nav_pos, destination, u.speed, u.kind == "cavalry")
			if travel < 0 or not u.change_behavior():
				continue
			available[u.assigned] -= 1
			u.mission_lock_until = main.time + float(cfg.dispatch_delay) + float(cfg.mission_lock_seconds)
			u.dispatch_to = z.id
			u.dispatch_at = main.time + float(cfg.dispatch_delay)
			selected.append(u.id)
			members.append({"unit": u.id, "kind": u.kind, "from": u.assigned, "estimated_arrival_at": snappedf(u.dispatch_at + travel, 0.001)})
		if not selected.is_empty():
			cooldown[z.id] = main.time + float(cfg.dispatch_cooldown)
			record({"event": "ordered", "to": z.id, "units": selected, "members": members, "reason": "retake_perceived_zone" if main.zones[z.id].owner == "ghost" else "perceived_threat", "threat": snappedf(threats[z.id], 0.01), "depart_at": snappedf(main.time + float(cfg.dispatch_delay), 0.001)})


func respond_to_city(visible: Array) -> void:
	var terrain: Map = main.terrain
	var interior_threats := {}
	var attacked := {}
	for ghost in visible:
		if terrain.inside_city(ghost.nav_pos):
			var zone := terrain.zone_at(ghost.nav_pos)
			if not interior_threats.has(zone):
				interior_threats[zone] = ghost.nav_pos
		if ghost.structure_attack and main.phase_b.structure_rects.has(ghost.objective):
			attacked[ghost.objective] = true

	var gate_occupied := false
	var gate_entry: Array = main.passage("main")
	for ghost in main.nearby(gate_entry[0], float(main.params.structures.gate_safe_radius), 0):
		if main.phase_b.visible(ghost):
			gate_occupied = true
			break
	# A position just outside the gate provides a path for approaching from the flank.
	var flank: Vector3 = gate_entry[0] + (gate_entry[0] - gate_entry[1]).normalized() * 0.65
	var inside_alive := false
	var guards: Array = main.sides[1].units
	for u in guards:
		if not main.effective_defender(u) or not u.targetable():
			continue
		inside_alive = inside_alive or terrain.inside_city(u.nav_pos)
		if not u.outpost.is_empty() and sees_local_enemy(u):
			outpost_last_contact[u.outpost] = main.time

	var interior_positions: Array = interior_threats.values()
	var support_positions := interior_positions.duplicate()
	for id in attacked:
		var rect: Array = main.phase_b.structure_rects[id]
		if id == "gate" or id == "weak":
			support_positions.append(main.passage("main" if id == "gate" else "side")[1])
		else:
			var center := Map.vec([int(rect[0]) + int(rect[2]) / 2, int(rect[1]) + int(rect[3]) / 2])
			support_positions.append(terrain.nearest(center.move_toward(main.zone_point("keep"), 2.0)))

	for u in guards:
		if not main.effective_defender(u) or not u.targetable() or u.speed <= 0.0 or u.marching or not u.dispatch_to.is_empty() or main.time < u.mission_lock_until:
			continue
		var inside := terrain.inside_city(u.nav_pos)
		var outpost: bool = not inside and not u.outpost.is_empty()
		if not outpost and (not inside or support_positions.is_empty()):
			continue
		var points := support_positions
		var reason := "reinforce_city"
		if outpost:
			var clear_for: float = main.time - float(outpost_last_contact.get(u.outpost, 0.0))
			if inside_alive and (interior_positions.is_empty() or clear_for < float(main.params.director.outpost_clear_seconds)):
				continue
			if gate_occupied:
				points = [flank]
				reason = "flank_gate"
			else:
				points = interior_positions if not interior_positions.is_empty() else [gate_entry[1]]
				reason = "outpost_relief"
		elif sees_local_enemy(u):
			continue
		var point := Vector3.INF
		var best := float(main.params.map.flow_infinity)
		for candidate: Vector3 in points:
			var distance := terrain.distance(u.nav_pos, candidate, false, u.kind == "cavalry")
			if outpost and reason == "outpost_relief":
				# The travel estimate includes a closed but safe gate that the relief can open.
				distance = minf(distance, travel_map.distance(u.nav_pos, candidate, false, u.kind == "cavalry"))
			if distance < best:
				best = distance
				point = candidate
		if not point.is_finite() or u.distance_to(point) <= float(main.params.director.arrival_radius) or not u.change_behavior():
			continue
		begin_mission(u)
		u.relief_point = point
		u.anchor = point
		u.slot = point
		u.mission_from = u.assigned
		u.assigned = terrain.zone_at(point)
		u.departed_at = main.time
		u.expected_arrival = main.time + best / u.speed
		dispatches += 1
		record({"event": "depart", "reason": reason, "unit": u.id, "kind": u.kind,
			"from": u.mission_from, "to": u.assigned, "estimated_arrival_at": snappedf(u.expected_arrival, 0.001)})

func begin_mission(u: Soldier) -> void:
	if not u.away_on_mission:
		u.reserve_at_home = u.reserve
	u.reserve = false
	u.marching = true
	u.away_on_mission = true
	u.return_clear_since = -1.0

func sees_local_enemy(u: Soldier, respect_leash := true) -> bool:
	for enemy in main.nearby(u.nav_pos, u.sight_range, 0):
		if respect_leash and u.can_see_enemy(enemy):
			return true
		if not respect_leash and main.phase_b.visible(enemy) and main.terrain.line_clear(u.nav_pos, enemy.nav_pos, false, u.ranged):
			return true
	return false

func return_home(u: Soldier) -> void:
	var destination := u.home
	var post := u.home_post
	var mounted := u.kind == "cavalry"
	var travel := travel_seconds(u.nav_pos, post, u.speed, mounted)
	if main.zones[destination].owner != "defender" or travel < 0.0:
		destination = ""
		for zone in main.params.map.zones:
			if main.zones[zone.id].owner != "defender":
				continue
			var point: Vector3 = main.zone_point(zone.id)
			var seconds := travel_seconds(u.nav_pos, point, u.speed, mounted)
			if seconds >= 0.0 and (destination.is_empty() or seconds < travel):
				destination = zone.id
				post = point
				travel = seconds
	if destination.is_empty():
		if u.returning:
			u.returning = false
			u.marching = false
			u.anchor = u.nav_pos
			u.relief_point = Vector3.INF
			u.return_clear_since = main.time
		return
	u.mission_from = u.assigned
	u.assigned = destination
	u.anchor = post
	u.relief_point = post
	u.slot = post
	u.returning = true
	u.marching = true
	u.departed_at = main.time
	u.expected_arrival = main.time + travel
	record({"event": "return_home", "unit": u.id, "kind": u.kind, "from": u.mission_from, "to": destination,
		"home": u.home, "reason": "clear_post" if destination == u.home else "fallback_post",
		"estimated_arrival_at": snappedf(u.expected_arrival, 0.001)})

func unit_order(u) -> void:
	if main.retreat_started:
		u.retreating = true
		u.dangerous = false
		u.dispatch_at = -1
		u.slot = main.terrain.vec(main.params.map.port)
		return
	var radius: float = float(main.params.director.arrival_radius)
	if u.returning or (u.relief_point.is_finite() and main.terrain.inside_city(u.relief_point) != main.terrain.inside_city(u.nav_pos)):
		radius = u.arrival_radius
	if u.marching and u.distance_to(u.anchor) <= radius and (not u.returning or main.zones[u.assigned].owner == "defender"):
		u.relief_point = Vector3.INF
		u.marching = false
		u.mission_lock_until = main.time + float(main.params.director.mission_lock_seconds)
		var reason := "return_arrival" if u.returning else "mission_arrival"
		if u.returning:
			u.returning = false
			u.away_on_mission = false
			u.return_clear_since = -1.0
			u.reserve = u.assigned == u.home and u.reserve_at_home
		else:
			u.return_clear_since = main.time
			u.anchor = main.terrain.nearest(u.anchor + main.formation_offset(u.id % int(main.params.director.formation_columns)))
		record({"event": "arrive", "unit": u.id, "from": u.mission_from, "to": u.assigned, "reason": reason, "estimated_arrival_at": snappedf(u.expected_arrival, 0.001), "actual_arrival_at": snappedf(main.time, 0.001), "actual_travel_seconds": snappedf(main.time - u.departed_at, 0.001), "arrival_error_seconds": snappedf(main.time - u.expected_arrival, 0.001), "locked_until": snappedf(u.mission_lock_until, 0.001)})
	u.slot = u.anchor
func perceived(ghost) -> bool:
	if ghost.entrance_until >= 0.0:
		return false
	if main.terrain.lighthouse and ghost.beam_seen_until > main.time and ghost.targetable():
		return true
	if not main.phase_b.visible(ghost):
		return false
	if main.params.director.global_perception:
		return true
	for guard in main.sides[1].units:
		if main.effective_defender(guard) and guard.cave_until < 0 and Vector2(ghost.nav_pos.x - guard.nav_pos.x, ghost.nav_pos.z - guard.nav_pos.z).length() <= float(main.params.director.perception_radius):
			return true
	return false

func travel_seconds(a: Vector3, b: Vector3, speed: float, mounted := false) -> float:
	var distance: float = travel_map.distance(a, b, false, mounted, travel_map.lighthouse and not mounted)
	return -1.0 if distance >= float(main.params.map.flow_infinity) or speed <= 0.0 else distance / speed
