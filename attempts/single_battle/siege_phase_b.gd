extends RefCounted
## 四种亡灵的专属行为、冥火弹和攻城。

const Soldier := preload("siege_unit.gd")
const Map := preload("siege_map.gd")
const NO_RECT: Array = []

var main
var terrain: Map
var cfg := {}
var enabled := false
var analysis := false
var walls := {}
var kind_stats := {}
var assassinations: Array = []
var detections: Array = []
var route_choices := {}
var phase_peaks := {}
var peaks_dirty := true
var sampled_phase := ""
var structure_rects := {}
var attack_range: float
var climb_transits := 0

func setup(world) -> void:
	main = world
	terrain = world.terrain
	attack_range = float(world.params.structures.attack_range)
	structure_rects = {"gate": world.params.map.gate_rect, "weak": world.params.map.weak_rect}
	cfg = main.params.get("phase_b", {})
	enabled = cfg.get("enabled", false)
	analysis = enabled or main.params.get("analysis", {}).get("enabled", false)
	if enabled and cfg.get("walls", true):
		if cfg.breach_target == "weak":
			# 巨人策略也可选择通用薄弱墙；攻击与拓扑仍共用同一墙体状态。
			var hp := float(world.params.structures.weak_hp)
			walls.weak = {"rect": world.params.map.weak_rect, "hp": hp, "max_hp": hp, "broken": false}
		for wall in cfg.breakable_walls:
			walls[wall.id] = {"rect": wall.rect, "hp": float(wall.hp), "max_hp": float(wall.hp), "broken": false}
			structure_rects[wall.id] = wall.rect
			main.structure_work[wall.id] = {"started_at": -1.0, "breached_at": -1.0, "active_seconds": 0.0, "attacker_seconds": 0.0}
	if analysis:
		for kind in ["ghost", "assassin", "giant", "lich"]:
			if available(kind): stats(kind)
		for phase in ["early", "middle", "late", "retreat"]:
			phase_peaks[phase] = {"ghost": 0, "defender": 0, "total": 0, "by_kind": {}}

func available(kind: String) -> bool:
	return kind == "ghost" or (enabled and kind in ["assassin", "giant", "lich"] and cfg.get(kind, true))

func cost(kind: String) -> float:
	return float(main.params.units[kind].cost)

func stats(kind: String) -> Dictionary:
	if not kind_stats.has(kind):
		kind_stats[kind] = {"deployed": 0, "fire": 0.0, "kills": 0, "archer_kills": 0, "damage": 0.0, "structure_damage": 0.0, "deaths": 0, "sweeps": 0}
	return kind_stats[kind]

func deployed(u, spent: float) -> void:
	var record := stats(u.kind)
	record.deployed += 1
	record.fire += spent
	choice(u, "deploy")

func choice(u, reason: String) -> void:
	if not route_choices.has(u.route):
		route_choices[u.route] = {"deployed": 0, "rerouted_in": 0, "by_kind": {}}
	var record: Dictionary = route_choices[u.route]
	if reason == "deploy":
		record.deployed += 1
		record.by_kind[u.kind] = record.by_kind.get(u.kind, 0) + 1
	else:
		record.rerouted_in += 1

func can_cave(u) -> bool:
	if not main.params.map.cave_enabled or u.kind == "cavalry" or (u.kind == "giant" and main.terrain.level_height > 0):
		return false
	if not enabled:
		return true
	match cfg.get("cave_permission", "all"):
		"undead": return u.faction == 0
		"assassin": return u.faction == 0 and u.kind == "assassin"
	return true

func start_transit(u, exit: Vector3, seconds: float, kind: String) -> void:
	u.cave_until = main.time + seconds
	u.cave_exit = exit
	u.transit_kind = kind
	u.enemy = null
	if kind == "cliff": climb_transits += 1
	else: main.cave_transits += 1

func reveal(u, reason: String) -> void:
	if u.kind != "assassin" or u.detected:
		return
	u.detected = true
	u.clear_since = -1.0
	detections.append({"time": snappedf(main.time, 0.001), "unit": u.id, "reason": reason})

func update_abilities() -> bool:
	for i in range(main.effects.size() - 1, -1, -1):
		if main.effects[i].end <= main.time:
			main.effects.remove_at(i)
	var spatial_dirty := resolve_bolts()
	for u: Soldier in main.sides[0].units:
		if not u.alive and u.bones_until >= 0.0 and main.time >= u.bones_until:
			u.bones_until = -1.0
			if (main.outcome == main.Outcome.ACTIVE and main.terrain.is_walkable_at(u.nav_pos)
					and main.nearby(u.nav_pos, float(main.params.units.ghost.reassemble_clear_radius), 1).is_empty()):
				u.reassemble()
				spatial_dirty = true
		elif enabled and u.kind == "assassin" and u.targetable() and u.detected and not main.retreat_started:
			if main.nearby(u.nav_pos, float(main.params.units.assassin.disengage_radius), 1).is_empty():
				if u.clear_since < 0.0:
					u.clear_since = main.time
				elif main.time >= u.clear_since + float(main.params.units.assassin.restealth_seconds) - 0.000001:
					u.detected = false
					u.clear_since = -1.0
					main.note("restealth")
			else:
				u.clear_since = -1.0
	return spatial_dirty

func resolve_bolts() -> bool:
	if main.bolts.is_empty():
		return false
	var pending: Array = []
	var hit := false
	var cfg: Dictionary = main.params.units.lich
	for bolt in main.bolts:
		if main.time < bolt.end - 0.000001:
			pending.append(bolt)
			continue
		if not main.terrain.line_clear(bolt.from, bolt.to, false, true):
			continue
		main.effect("fire_impact", bolt.to, bolt.to, 0.42)
		for guard in main.nearby(bolt.to, float(cfg.blast_radius), 1):
			if main.terrain.line_clear(bolt.to, guard.nav_pos, false, true):
				guard.deal_damage({"damage": float(cfg.damage), "knockback": 0.0, "stun": float(cfg.stun),
					"dir": flat_direction(bolt.to, guard.nav_pos), "source": bolt.source, "spell": true})
				main.note("lich_stun")
				hit = true
	main.bolts = pending
	return hit

func visible(u) -> bool:
	return not enabled or u.kind != "assassin" or (u.detected and (u.cave_until < 0.0 or u.transit_kind != "cliff"))

func can_climb(u) -> bool:
	return (enabled and main.terrain.level_height > 0 and cfg.get("cliff_enabled", true)
		and (u.kind == "assassin" or (main.terrain.lighthouse and u.faction == 1 and u.kind in ["shield", "pike"])))

func cliff_approach() -> Vector3:
	return main.terrain.vec(main.params.map.get("elevation", {}).get("assassin_deploy", cfg.cliff_entry))

func cliff_shortcut(u) -> bool:
	if not can_climb(u):
		return false
	var goal: Vector3 = main.zone_point("highland")
	var ground: float = main.terrain.distance(u.nav_pos, goal)
	return main.terrain.distance(u.nav_pos, goal, false, false, true) < ground

func special_order(u) -> bool:
	if not enabled or u.retreating or main.retreat_started:
		return false
	if u.kind == "assassin":
		return assassin_order(u)
	if u.kind == "giant" or u.route.begins_with("breach:"):
		return breach_order(u)
	return false

func assassin_order(u) -> bool:
	if u.route == "cliff":
		u.route = "side"
	if u.enemy == null or u.enemy_dist >= 1.0e6:
		return false
	u.slot = u.enemy.nav_pos
	u.objective = u.enemy.kind
	return true

func structure_closed(id: String) -> bool:
	match id:
		"gate": return not terrain.gate_open
		"weak": return not terrain.weak_broken
		_: return not walls[id].broken

func structure_distance(pos: Vector3, rect: Array) -> float:
	var closest := Vector2(clampf(pos.x, rect[0], rect[0] + rect[2]), clampf(pos.z, rect[1], rect[1] + rect[3]))
	return Vector2(pos.x, pos.z).distance_to(closest)

func breach_order(u: Soldier) -> bool:
	if u.breach_passage:
		u.slot = main.zone_point("keep")
		u.objective = "flag"
		return true
	if u.breach_target.is_empty() and main.time >= u.next_breach_search:
		u.next_breach_search = main.time + float(main.params.targeting.think_seconds)
		var hint := u.route.trim_prefix("breach:") if u.route.begins_with("breach:") else ""
		var best := INF
		for id: String in structure_rects:
			var rect: Array = structure_rects[id]
			if not structure_closed(id) or (not hint.is_empty() and hint != id):
				continue
			var range_limit := u.preference_range if u.kind == "giant" and u.preferences.has("structure") else 0.0
			if hint.is_empty() and structure_distance(u.nav_pos, rect) > range_limit:
				continue
			var approach: Dictionary = main.approach_structure(u, rect)
			if not approach.is_empty() and approach.distance < best:
				best = approach.distance
				u.breach_target = id
				u.breach_approach = approach.pos
				u.breach_crossing = approach.through
	if u.breach_target.is_empty():
		return false

	var id := u.breach_target
	var rect: Array = structure_rects[id]
	if structure_closed(id):
		u.objective = id
		u.slot = main.structure_stand(u.breach_approach, u.breach_crossing)
		if u.kind == "giant" and u.enemy_dist <= u.sight_range and surrounded(u):
			u.objective = "defend"
			u.slot = u.enemy.nav_pos
		return true

	var inward := (u.breach_crossing - u.breach_approach).normalized()
	if terrain.is_walkable_at(u.breach_crossing) and (u.nav_pos - u.breach_crossing).dot(inward) >= -0.49:
		u.breach_passage = true
		u.breach_target = ""
		u.slot = main.zone_point("keep")
	elif terrain.is_walkable_at(u.breach_crossing):
		if not main.cross_opening(u, rect, u.breach_approach, u.breach_crossing):
			u.slot = u.breach_approach
	else:
		u.breach_target = ""
		u.route = main.choose_route(u, false)
		u.stage = 0
		return false
	u.objective = "flag"
	return true

func surrounded(u: Soldier) -> bool:
	var count := 0
	var radius := float(main.params.units.giant.sweep_radius)
	for enemy: Soldier in main.nearby(u.nav_pos, radius, 1):
		if not enemy.retreating and terrain.line_clear(u.nav_pos, enemy.nav_pos):
			count += 1
			if count == 3:
				return true
	return false

func breach_direction(u: Soldier) -> Vector3:
	if u.rallying or u.cave_until >= 0 or u.objective != u.breach_target or u.breach_target.is_empty():
		return Vector3.ZERO
	if at_structure(u):
		return flat_direction(u.breach_approach, u.breach_crossing)
	return u.order_way

func special_tick(u) -> void:
	var config: Dictionary = u.unit_stats
	u.apply_order()
	if u.kind == "lich":
		lich_tick(u, config)
		return
	var breaching: bool = u.kind == "giant" and u.objective == u.breach_target and not u.breach_target.is_empty()
	if u.pending_attack == "sweep":
		if u.anim_t + 0.000001 >= u.attack_windup:
			u.cancel_windup()
			sweep(u, config, true)
		return
	if u.pending_attack in ["attack", "backstab"]:
		var victim = u.attack_target
		if u.can_see_enemy(victim) and u.distance_to(victim.nav_pos) <= u.melee_reach(victim):
			u.look(victim.nav_pos - u.nav_pos)
			if u.kind != "giant":
				u.walk_dir = Vector3.ZERO
			if u.anim_t + 0.000001 >= u.attack_windup:
				var backstab: bool = u.pending_attack == "backstab"
				u.cancel_windup()
				u.next_melee = main.time + float(config.recovery) / u.attack_scale(victim.nav_pos)
				reveal(u, "attack")
				if backstab:
					main.effect("backstab", victim.nav_pos, victim.nav_pos, 0.32)
					main.note("backstab")
				hit(u, victim, victim.hp if backstab else float(config.damage), float(config.knockback), float(config.stun), backstab)
			return
		u.cancel_windup()
		u.play("idle")
	if u.kind == "giant" and main.time >= maxf(u.next_special, u.next_melee) and sweep(u, config, false):
		return
	if not u.can_see_enemy(u.enemy) or breaching:
		return
	if u.waiting_for_melee_slot():
		u.walk_dir = main.melee_slot_direction(u)
		u.look(u.enemy_dir)
		return
	var reach: float = u.melee_reach(u.enemy)
	var pushing: bool = u.kind == "giant" and u.mass > u.enemy.mass and u.walk_dir != Vector3.ZERO
	if u.enemy_dist <= reach:
		# 仍在推进的重兵可以边打边顶，不为贴身攻击清空行军方向。
		if not breaching and not pushing:
			u.walk_dir = Vector3.ZERO
		u.look(u.enemy_dir)
		if main.time >= u.next_melee:
			var backstab: bool = u.kind == "assassin" and not u.detected and u.enemy.kind == "archer"
			u.start_windup("backstab" if backstab else "attack", u.enemy, float(config.windup))
	elif not u.crossing_passage and (not pushing or u.walk_dir.dot(u.enemy_dir) < 0.9):
		# Maintain the push through a line when the target already lies ahead.
		# Closing along a new heading would steer the giant between shieldmen.
		# Preserve the direct preferred-target approach when the assassin has
		# no competition, including the initial stealth strike.
		var slot_approach: bool = u.melee_spreading and (u.kind != "assassin" or u.enemy.melee_slots.size() > 1)
		u.walk_dir = main.melee_slot_direction(u) if slot_approach else u.enemy_dir

func sweep(u, cfg: Dictionary, release: bool) -> bool:
	var victims: Array = []
	for enemy in main.nearby(u.nav_pos, float(cfg.sweep_radius), 1):
		if main.terrain.line_clear(u.nav_pos, enemy.nav_pos) and not enemy.retreating:
			victims.append(enemy)
	if not release:
		if victims.size() < int(cfg.sweep_min_enemies):
			return false
		u.start_windup("sweep", null, float(cfg.sweep_windup))
		return true
	if victims.is_empty():
		return false
	var threshold := cos(deg_to_rad(float(cfg.sweep_angle) * 0.5))
	var direction: Vector3 = u.facing
	var best := -1
	var axes: Array[Vector3] = [direction]
	for i in victims.size():
		var a := flat_direction(u.nav_pos, victims[i].nav_pos)
		axes.append(a)
		for j in range(i + 1, victims.size()):
			var b := flat_direction(u.nav_pos, victims[j].nav_pos)
			var middle := (a + b).normalized()
			if middle != Vector3.ZERO:
				axes.append(middle)
	for axis in axes:
		var count := 0
		for enemy in victims:
			count += int(axis.dot(flat_direction(u.nav_pos, enemy.nav_pos)) >= threshold)
		if count > best:
			best = count
			direction = axis
	var aim: Vector3 = u.nav_pos + direction * float(cfg.sweep_radius)
	u.next_special = main.time + float(cfg.sweep_recovery) / u.attack_scale(aim)
	u.next_melee = main.time + float(cfg.recovery) / u.attack_scale(aim)
	stats(u.kind).sweeps += 1
	u.look(direction)
	main.effect("sweep", u.nav_pos, u.nav_pos + direction, 0.32)
	for enemy in victims:
		if direction.dot(flat_direction(u.nav_pos, enemy.nav_pos)) >= threshold:
			hit(u, enemy, float(cfg.sweep_damage), float(cfg.sweep_knockback), float(cfg.sweep_stun), false, true)
	return true

func lich_tick(u, cfg: Dictionary) -> void:
	var victim = u.attack_target if u.pending_attack == "cast" else u.enemy
	if u.pending_attack == "cast":
		if not u.can_see_enemy(victim) or u.distance_to(victim.nav_pos) > u.ranged_reach(victim) or main.retreat_started:
			u.cancel_windup()
			u.play("idle")
		elif u.anim_t + 0.000001 >= u.attack_windup:
			u.cancel_windup()
			u.next_special = main.time + float(cfg.recovery) / u.attack_scale()
			var flight: float = u.distance_to(victim.nav_pos) / float(cfg.bolt_speed)
			main.bolts.append({"source": u, "from": u.nav_pos, "to": victim.nav_pos, "end": main.time + flight})
			main.effect("fire_bolt", u.nav_pos, victim.nav_pos, flight)
			main.note("lich_bolt")
	if u.can_see_enemy(u.enemy):
		u.look(u.enemy_dir)
		var reach: float = u.ranged_reach(u.enemy)
		if u.enemy_dist < float(cfg.backoff_range) and main.terrain.line_clear(u.nav_pos, u.enemy.nav_pos):
			u.walk_dir = -u.enemy_dir
		elif u.enemy_dist <= reach:
			u.walk_dir = Vector3.ZERO
		else:
			u.walk_dir = u.enemy_dir
		if u.pending_attack == "" and u.enemy_dist <= reach and main.time >= u.next_special and not main.retreat_started:
			u.start_windup("cast", u.enemy, float(cfg.windup))
		return
	var ahead: Vector3 = u.order_dir.normalized()
	if ahead == Vector3.ZERO or main.retreat_started:
		return
	var closest := INF
	var screen = null
	for friend in main.nearby(u.nav_pos, float(cfg.range), 0):
		if friend.kind not in ["ghost", "giant"] or not main.terrain.line_clear(u.nav_pos, friend.nav_pos):
			continue
		var offset: Vector3 = friend.nav_pos - u.nav_pos
		offset.y = 0
		if offset.dot(ahead) > 0 and offset.length_squared() < closest:
			closest = offset.length_squared()
			screen = friend
	if screen != null:
		var gap: float = (screen.nav_pos - u.nav_pos).dot(ahead)
		u.walk_dir = ahead * clampf(gap - float(cfg.screen_distance), 0.0, 1.0)

func hit(u, victim, damage: float, knockback: float, stun: float, backstab := false, sweep_hit := false) -> void:
	victim.deal_damage({"damage": damage, "knockback": knockback, "stun": stun,
		"dir": flat_direction(u.nav_pos, victim.nav_pos), "source": u, "backstab": backstab, "sweep": sweep_hit})

static func flat_direction(from: Vector3, to: Vector3) -> Vector3:
	var delta := to - from
	delta.y = 0
	return delta.normalized()

func damage(victim, source, amount: float) -> void:
	if analysis and source != null and source.faction == 0:
		stats(source.kind).damage += minf(maxf(0, victim.hp), amount)

func killed(victim, source) -> void:
	if not analysis:
		return
	if victim.faction == 0:
		stats(victim.kind).deaths += 1
	if source != null and source.faction == 0:
		var record := stats(source.kind)
		record.kills += 1
		if victim.kind == "archer": record.archer_kills += 1
		if source.kind == "assassin" and victim.kind in ["archer", "priest"]:
			assassinations.append({"time": snappedf(main.time, 0.001), "unit": source.id, "victim": victim.id, "kind": victim.kind})

func at_structure(u: Soldier) -> bool:
	var objective := u.objective
	var rect: Array = structure_rects.get(objective, NO_RECT)
	if rect.is_empty():
		return false
	if not structure_closed(objective):
		return false
	var pos := u.nav_pos
	var p := Vector2(clampf(pos.x, rect[0], rect[0] + rect[2]), clampf(pos.z, rect[1], rect[1] + rect[3]))
	return Vector2(pos.x, pos.z).distance_to(p) <= attack_range and terrain.line_clear(pos, Vector3(p.x, 0, p.y).move_toward(pos, 0.001))

func attack_structures(dt: float) -> void:
	var targets := {"gate": {"rect": main.params.map.gate_rect, "hp": main.gate_hp, "broken": main.terrain.gate_open}, "weak": {"rect": main.params.map.weak_rect, "hp": main.weak_hp, "broken": main.terrain.weak_broken}}
	targets.merge(walls)
	var now: float = main.time
	var chase := float(main.params.combat.chase_radius)
	var candidates := {}
	for u: Soldier in main.sides[0].units:
		u.structure_attack = false
		if not targets.has(u.objective) or not u.targetable() or u.kind == "lich" or now < maxf(maxf(u.stun_until, u.stagger_until), u.rise_until):
			continue
		if u.kind != "giant" and u.enemy_dist < chase:
			continue
		if not candidates.has(u.objective):
			candidates[u.objective] = []
		candidates[u.objective].append(u)
	for id in targets:
		var wall: Dictionary = targets[id]
		if wall.broken:
			continue
		var attackers: Array = []
		# A wall processed earlier in this step can open the line to this one.
		for u: Soldier in candidates.get(id, []):
			if at_structure(u):
				attackers.append(u)
		if attackers.size() < (int(main.params.structures.weak_min_attackers) if id == "weak" else 1):
			continue
		var work: Dictionary = main.structure_work[id]
		if work.started_at < 0: work.started_at = maxf(0, main.time - dt)
		work.active_seconds += dt
		work.attacker_seconds += attackers.size() * dt
		for u in attackers:
			u.structure_attack = true
			var dps := float(main.params.structures.damage_per_second)
			if u.kind == "giant":
				dps *= float(main.params.units.giant.structure_multiplier)
			dps *= u.attack_scale()
			if main.time >= u.next_structure_pose:
				var giant: Dictionary = main.params.units.giant
				u.next_structure_pose = main.time + (float(giant.windup) + float(giant.recovery) if u.kind == "giant" else 0.85) / u.attack_scale()
				if not u.brain.attack.active and u.pending_attack == "":
					u.play("slam" if u.kind == "giant" else "attack")
				main.effect("dust", u.nav_pos, u.nav_pos, 0.39)
				if terrain.lighthouse and id == "gate":
					main.fence_struck.emit()
				reveal(u, "structure")
			var amount := minf(maxf(0, wall.hp), dps * dt)
			wall.hp -= amount
			stats(u.kind).structure_damage += amount
		if id == "gate": main.gate_hp = wall.hp
		elif id == "weak":
			main.weak_hp = wall.hp
			if walls.has("weak"):
				walls.weak.hp = wall.hp
		if wall.hp <= 0.000001:
			wall.broken = true
			work.breached_at = main.time
			if id == "gate":
				main.terrain.gate_broken = true
				main.terrain.gate_open = true
			elif id == "weak":
				main.terrain.weak_broken = true
				if walls.has("weak"):
					walls.weak.broken = true
			main.terrain.change(wall.rect, true, main.time, id + "_breached")
			main.director.travel_map.change(wall.rect, true, main.time, id + "_breached")
			var center := Vector3(float(wall.rect[0]) + float(wall.rect[2]) * 0.5, 0, float(wall.rect[1]) + float(wall.rect[3]) * 0.5)
			main.effect("dust", center, center, 0.85)

func sample_peaks() -> void:
	if not analysis:
		return
	var progress: float = main.time / float(main.params.simulation.night_seconds)
	var phase := "retreat" if main.retreat_started else "early" if progress < 0.4 else "middle" if progress < 0.8 else "late"
	if not peaks_dirty and phase == sampled_phase:
		return
	peaks_dirty = false
	sampled_phase = phase
	var record: Dictionary = phase_peaks[phase]
	var attackers := 0
	var defenders := 0
	var kinds := {}
	for u: Soldier in main.units:
		if u.alive:
			if u.faction == 0:
				attackers += 1
			else:
				defenders += 1
			kinds[u.kind] = kinds.get(u.kind, 0) + 1
	record.ghost = maxi(record.ghost, attackers)
	record.defender = maxi(record.defender, defenders)
	record.total = maxi(record.total, attackers + defenders)
	for kind in kinds: record.by_kind[kind] = maxi(record.by_kind.get(kind, 0), kinds[kind])

func result() -> Dictionary:
	return {"metrics_version": "single-battle-v1", "phase_live_peaks": phase_peaks, "route_choice_distribution": route_choices, "unit_results": kind_stats, "assassination_events": assassinations, "detection_events": detections, "cliff_transits": climb_transits, "breakable_walls": walls}
