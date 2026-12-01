extends RefCounted
## 灰盒本体适配器：保留剑兵的备战/狩猎/冲锋/招架/拼刀，导航与渲染解耦。

const Brain = preload("res://attempts/single_battle/siege_swordsman.gd")
const Map = preload("res://attempts/single_battle/siege_map.gd")
const State = preload("res://scripts/agent_state.gd")
const ATTACK_POSES := ["attack", "backstab", "slam", "sweep", "cast", "shoot"]

class ClockBeat:
	extends RefCounted
	var offset: float
	func hz(period: float) -> bool:
		return floorf((State.now + offset) / period) != floorf((State.now - State.dt + offset) / period)

var detected := false
var clear_since := -1.0
var bones_until := -1.0
var reassembled := false
var frenzy_until := -1.0
var weakness_until := -1.0
var next_structure_pose := 0.0
var knockback_source = null
var sweep_push := false
var fall_origin := Vector3.ZERO
var landing := Vector3.INF
var fall_stun_until := -1.0
var climb_origin := Vector3.ZERO
var falling_until := -1.0
var fall_started := -1.0
var charge_target = null
var charge_direction := Vector3.ZERO
var charge_until := -1.0
var next_charge := 0.0
var charge_recover_until := -1.0
var hurt_until := -1.0
var death_at := -1.0
var spell_stun_until := -1.0
var focus_archers := true
var structure_attack := false
var next_breach_search := 0.0
var next_melee := 0.0
var next_special := 0.0
var pending_attack := ""
var attack_target = null
var attack_windup := 0.0
var hit_stagger: float
var stagger_until := -1.0
var pike_moved_at := 0.0
var ramp_post := {}
var downhill := Vector3.ZERO
var sliding_downhill := false
var escort_archers: Array = []
var archer_step := Vector3.INF
var turn_rate: float
var turn_at := -1.0
var turn_left := 0.0
var transit_kind := "cave"
var movement_since := -1.0
var movement_origin := Vector3.ZERO
var movement_reported := false
var main
var terrain: Map
var combat: Dictionary
var targeting: Dictionary
var unit_stats: Dictionary
var now := 0.0
var proximity_radius: float
var sight_range: float
var sense_range: float
var preference_range: float
var preferences: Array
var arrival_radius: float
var chase_radius: float
var velocity_decay: float
var threat_decay: float
var ranged := false
var squad: Dictionary
var id: int
var faction: int
var kind: String
var hp: float
var radius: float
var mass: float
var speed: float
var previous_pos := Vector3.ZERO
var spawn_time := 0.0
var entrance_until := -1.0
var initial_route := "main"
var victory_eligible := false
var target_key := ""
var behavior_changes: Array[float] = []
var enemy_lock_until := 0.0
var next_defender_score_step := 0
var melee_slots: Dictionary[int, int] = {}
var melee_target_id := -1
var melee_slot_index := -1
var next_melee_slot := 0.0
var melee_spreading := false
var rally_received := -1
var rally_order := -1
var rallying := false
var breach_passage := false
var breach_target := ""
var breach_approach := Vector3.ZERO
var breach_crossing := Vector3.ZERO
var breach_heading := Vector3.ZERO
var crossing_passage := false
var lateral_offset: float
var route_front := false
var planned_route := ""
var planned_revision := -1
var route_entrance: Vector3
var route_exit: Vector3
var route_destination: Vector3
var passage_wait := Vector3.INF
var passage_wait_until := -1.0
var passage_wait_revision := -1
var cave_queued_at := -1.0
var waiting_for_passage := false
var wants_to_move := false
var queued_behind := false
var queue_blocker := -1
var overtake_candidate := -1
var blocked_seconds := 0.0
var pass_blocker := -1
var pass_until := 0.0
var pass_heading := Vector3.ZERO
var pass_side := Vector3.ZERO
var impact := 0.0
var down_until := -1.0
var rise_until := -1.0
var mission_lock_until := 0.0
var mission_from := ""
var departed_at := -1.0
var expected_arrival := -1.0
var progress_at := 0.0
var progress_pos := Vector3.ZERO
var recovery_until := -1.0
var recovery_pos := Vector3.ZERO
var damage_in_progress := false
var alive := true:
	set(value):
		if alive != value and main != null:
			main.phase_b.peaks_dirty = true
		alive = value
var escaped := false
var reserve := false
var retreating := false
var home: String
var home_post: Vector3
var away_on_mission := false
var reserve_at_home := false
var returning := false
var return_clear_since := -1.0
var outpost := ""
var relief_point := Vector3.INF
var assigned: String
var dispatch_to := ""
var dispatch_at := -1.0
var marching := false
var route := "main"
var stage := 0
var reroute_at := 0.0
var reroutes := 0
var objective := ""
var target_kind := ""
var target_pos := Vector3.ZERO
var nav_pos := Vector3.ZERO
var grounded_position := Vector3.INF
var cell := Vector2i(-1, -1)
var slot := Vector3.ZERO
var anchor := Vector3.ZERO
var slot_look := Vector3.FORWARD
var facing := Vector3.FORWARD
var walk_dir := Vector3.ZERO
var velocity := Vector3.ZERO
var last_contact_step := Vector3.ZERO
var walked := 0.0
var previous_walked := 0.0
var order_dir := Vector3.ZERO
var order_dist := 0.0
var order_position := Vector3.INF
var order_slot := Vector3.INF
var order_way := Vector3.ZERO
var order_revision := -1
var order_mode := -1
var enemy: RefCounted
var enemy_dist := 1.0e6
var enemy_dir := Vector3.ZERO
var enemy_dangerous := false
var enemy_visible := false
var sense_dirty := false
var sense_phase: int
var sight_revision := -1
var can_climb := false
var beam_seen_until := -1.0
var beam_revealed_at := -INF
var beam_glance_at := -INF
var beam_glance_point := Vector3.INF
var bow_pressed_at := -INF
var bow_dropped_at := -INF
var special_unit := false
var dangerous := true
var soft_int := 0.0
var hard_int := 0.0
var anim_name := "idle"
var anim_t := 0.0
var stun_until := 0.0
var next_arrow := 0.0
var next_target := 0.0
var cave_until := -1.0
var cave_exit := Vector3.ZERO
var congestion_count := 0
var root: State
var alive_grounded: State
var dead: State
var hopping: State
var sliding: State
var move_animate: State
var brain: Brain
var beats := ClockBeat.new()

func setup(world, unit_id: int, type: String, side: int, pos: Vector3, zone: String) -> void:
	main = world
	terrain = world.terrain
	combat = world.combat
	targeting = world.params.targeting
	id = unit_id
	# Multiplication spreads adjacent IDs across both sides without using the sim RNG.
	lateral_offset = (float((id * 37) % 101) / 50.0 - 1.0) * float(world.params.pathing.lateral_offset)
	kind = type
	faction = side
	ranged = kind == "archer" or kind == "lich"
	can_climb = world.phase_b.can_climb(self)
	special_unit = world.phase_b.enabled and (kind == "assassin" or kind == "giant" or kind == "lich")
	chase_radius = float(combat.chase_radius)
	proximity_radius = float(world.params.brain.proximity_radius)
	arrival_radius = float(world.params.map.path_arrival_radius)
	velocity_decay = float(combat.velocity_decay)
	threat_decay = float(combat.threat_decay)
	home = zone
	assigned = zone
	unit_stats = main.params.units[kind]
	var stats := unit_stats
	hit_stagger = float(stats.get("hit_stagger", stats.get("stun", 0.0)))
	turn_rate = deg_to_rad(float(stats.get("turn_degrees_per_second", 0.0)))
	var rules: Dictionary = stats.get("targeting", {})
	sight_range = float(rules.get("vision", combat.sense_radius))
	preference_range = float(rules.get("preference_range", 0.0))
	preferences = rules.get("preferences", [])
	sense_range = maxf(sight_range, preference_range)
	if terrain.level_height > 0 and ranged:
		sense_range = maxf(sense_range, ranged_reach_at_height(terrain.top_height, terrain.base_height))
	hp = float(stats.hp)
	radius = float(stats.radius)
	mass = maxf(0.001, float(stats.get("mass", 1.0)))
	speed = float(stats.speed)
	if faction == 0 and not terrain.is_land_at(pos) and terrain.can_deploy_at(pos, kind):
		nav_pos = Vector3(pos.x, terrain.water_height, pos.z)
	else:
		nav_pos = terrain.nearest(pos)
		nav_pos.y = terrain.height_at(nav_pos)
	cell = terrain.tile(nav_pos)
	previous_pos = nav_pos
	progress_pos = nav_pos
	spawn_time = main.time
	progress_at = main.time
	slot = nav_pos
	anchor = nav_pos
	home_post = nav_pos
	pike_moved_at = main.time - float(stats.get("brace_seconds", 0.0))
	beats.offset = main.sim_rng.randf() * float(main.params.combat.brain_seed_phase_range)
	next_target = main.time + main.sim_rng.randf() * float(main.params.targeting.think_seconds)
	# 保留种子生成的初始相位；后续用固定步分组，事件刷新不移动相位。
	var first_sense: float = main.time + main.sim_rng.randf() * float(combat.sense_seconds)
	sense_phase = maxi(1, ceili(first_sense / float(main.params.simulation.step))) % int(main.sense_steps)
	var bow: Dictionary = main.params.units.archer
	next_arrow = main.time + main.sim_rng.randf() * (float(bow.windup) + float(bow.recovery))
	squad = main.sides[faction]
	root = State.new("Root", null, true, false)
	alive_grounded = State.new("Alive", root, true, true)
	dead = State.new("Dead", root, false, true)
	var exclusive = State.new("Exclusives", alive_grounded, true, false)
	hopping = State.new("Hop", root, true, false)
	sliding = State.new("Slide", root, false, false)
	move_animate = State.new("Animate", root, true, false)
	brain = Brain.new()
	var melee_stats := stats.duplicate()
	if kind == "archer":
		melee_stats.damage = stats.melee_damage
	brain.setup(self, exclusive, melee_stats)
	brain.idle.set_true()

func can_engage(victim, distance := -1.0) -> bool:
	if victim == null or retreating:
		return false
	if faction == 0:
		return true
	var beam_target: bool = terrain.lighthouse and kind == "archer" and victim.beam_seen_until > main.time
	if not beam_target and not main.phase_b.visible(victim):
		return false
	if not ramp_post.is_empty():
		return (distance if distance >= 0.0 else distance_to(victim.nav_pos)) <= melee_reach(victim)
	if beam_target:
		return (distance if distance >= 0.0 else distance_to(victim.nav_pos)) <= ranged_reach(victim)
	var leash := float(combat.defender_leash)
	var target: Vector3 = victim.nav_pos
	if marching or order_dist_to_anchor(nav_pos) > leash:
		return (distance if distance >= 0.0 else distance_to(target)) <= leash
	if order_dist_to_anchor(target) <= leash:
		return true
	if distance < 0.0:
		distance = distance_to(target)
	return distance <= melee_reach(victim) or (kind == "archer" and distance <= ranged_reach(victim))

func order_dist_to_anchor(p: Vector3) -> float:
	return Vector2(p.x - anchor.x, p.z - anchor.z).length()

func change_behavior() -> bool:
	if behavior_changes.size() == 2:
		if main.time - behavior_changes[0] <= 10.0:
			return false
		behavior_changes.pop_front()
	behavior_changes.append(main.time)
	return true

func sense() -> void:
	sense_enemy()
	sense_order()

func sense_enemy() -> void:
	if not targetable():
		return
	now = State.now
	var sensing: bool = not retreating and (sense_phase == main.sense_phase or sense_dirty or (enemy != null and not enemy.targetable()))
	if sensing:
		refresh_target()
	if enemy != null or enemy_dist < 1.0e6:
		update_enemy_geometry(sensing)
	if away_on_mission and not marching and (enemy_visible or (sensing and main.director.sees_local_enemy(self, false))):
		return_clear_since = main.time

func sense_order() -> void:
	if not targetable():
		return
	var cave := uses_cave()
	var mounted := kind == "cavalry" and not retreating
	var structure_goal: bool = crossing_passage or main.phase_b.structure_rects.has(objective)
	var mode := int(cave) | (int(mounted) << 1) | (int(route_front) << 2) | (int(structure_goal) << 3)
	var revision := terrain.topology_events.size()
	if nav_pos != order_position or slot != order_slot or revision != order_revision or mode != order_mode:
		var starting_order: bool = order_revision < 0 and main.step_number == 1
		order_position = nav_pos
		order_slot = slot
		order_revision = revision
		order_mode = mode
		order_dist = distance_to(slot)
		if crossing_passage or (terrain.lighthouse and objective == "land"):
			order_way = Vector3(slot.x - nav_pos.x, 0.0, slot.z - nav_pos.z).normalized()
		else:
			order_way = terrain.direction(nav_pos, slot, cave, mounted, can_climb, structure_goal)
		if route_front:
			var pathing: Dictionary = main.params.pathing
			var spread := smoothstep(float(pathing.spread_taper_near), float(pathing.spread_taper_far), order_dist)
			order_way = terrain.spread_direction(nav_pos, order_way, lateral_offset * spread)
		if starting_order and turn_rate > 0.0 and not enemy_visible and order_dist > arrival_radius and order_way != Vector3.ZERO:
			# A preassigned route supplies the opening pose before any combat turns.
			facing = order_way.normalized()
	order_dir = order_way
	recover_navigation()
	var decay := State.dt * threat_decay
	soft_int = move_toward(soft_int, 0, decay)
	hard_int = move_toward(hard_int, 0, decay)

func refresh_target() -> void:
	sense_dirty = false
	sight_revision = terrain.topology_events.size()
	var threat = archer_threat()
	if threat != null:
		set_enemy(threat)
		return
	var retained := can_track_enemy(enemy)
	var wait_for_score_beat: bool = faction == 1 and (sense_phase != main.sense_phase or main.step_number < next_defender_score_step)
	if retained and (now < enemy_lock_until or wait_for_score_beat):
		enemy_visible = true
		return
	if faction == 1:
		# 索敌和失效目标即时重查，已可跟踪的目标隔一个感知节拍再比较评分。
		next_defender_score_step = main.step_number + 2 * int(main.sense_steps)
	var candidate = main.nearest_enemy(self, -1.0, enemy if retained else null)
	if faction == 0 and candidate != enemy and retained and candidate != null:
		var current_distance := distance_to(enemy.nav_pos)
		var new_distance := distance_to(candidate.nav_pos)
		if (target_rank(candidate, new_distance) == target_rank(enemy, current_distance)
				and new_distance + float(targeting.enemy_switch_margin) >= current_distance):
			candidate = enemy
	set_enemy(candidate)


func set_enemy(candidate) -> void:
	if candidate != enemy:
		main.release_melee_slot(self)
		enemy = candidate
		target_key = str(enemy.id) if enemy != null else ""
		enemy_lock_until = now + float(targeting.defender_lock_seconds if faction == 1 else targeting.enemy_lock_seconds)
		if enemy != null:
			main.note("enemy_switch")
			if faction == 1 and terrain.lighthouse and enemy.beam_seen_until > now:
				beam_glance_at = now
				beam_glance_point = enemy.nav_pos
	enemy_visible = enemy != null

func update_enemy_geometry(target_refreshed := false) -> void:
	if retreating or enemy == null:
		enemy_dist = 1.0e6
		enemy_dir = Vector3.ZERO
		enemy_dangerous = false
		return
	var q: Vector3 = enemy.nav_pos
	var delta := Vector3(q.x - nav_pos.x, 0, q.z - nav_pos.z)
	var distance := delta.length()
	var close := distance <= maxf(chase_radius, proximity_radius)
	# 近身交互保留逐步判定；远距离视线沿用本组最近一次感知。
	if not target_refreshed and (close or sight_revision != terrain.topology_events.size() or (faction == 1 and enemy_visible and not main.phase_b.visible(enemy))):
		enemy_visible = can_track_enemy(enemy, distance)
		sight_revision = terrain.topology_events.size()
	if not enemy_visible or (not target_refreshed and not target_in_range(enemy, distance)):
		enemy_dist = 1.0e6
		enemy_dir = Vector3.ZERO
		enemy_dangerous = false
		return
	enemy_dist = distance
	enemy_dir = delta.normalized()
	enemy_dangerous = enemy.dangerous
	if distance <= proximity_radius and not enemy.retreating and (faction == 1 or main.phase_b.visible(self)):
		if terrain.level_height <= 0 or not ranged or terrain.line_clear(nav_pos, q):
			enemy.brain.on_proximity(self)

func uses_cave() -> bool:
	return (rallying or (faction == 1 and main.phase_b.enabled and not retreating)) and main.phase_b.can_cave(self)

func ranged_reach(victim) -> float:
	return ranged_reach_at_height(nav_pos.y, victim.nav_pos.y)

func ranged_reach_at_height(from: float, to: float) -> float:
	var reach := float(unit_stats.range)
	if terrain.level_height > 0:
		var advantage := floori((from - to) / terrain.level_height + 0.00001)
		reach *= 1.0 + maxi(0, advantage) * float(main.params.elevation.range_bonus_per_level)
	return reach

func target_rank(victim, distance: float) -> int:
	if distance <= preference_range:
		for rank in preferences.size():
			var preference: String = preferences[rank]
			if preference == victim.kind or (preference == "structure_attacker" and victim.structure_attack):
				return rank
	return preferences.size()

func target_in_range(victim, distance: float) -> bool:
	if terrain.lighthouse and faction == 1 and kind == "archer":
		return distance <= sight_range or (victim.beam_seen_until > main.time and distance <= ranged_reach(victim))
	return (distance <= sight_range or (ranged and distance <= ranged_reach(victim))
		or target_rank(victim, distance) < preferences.size())

func defender_target_score(victim, distance: float) -> float:
	var rank := target_rank(victim, distance)
	var attacking = victim.current_attack_target()
	var score := (1.0 + (preferences.size() - rank) * 0.2) / (1.0 + distance)
	if kind == "archer":
		var reach := float(unit_stats.bow_min_range)
		# A threat in melee takes priority over the bow's ranged priorities.
		if distance <= reach and terrain.line_clear(nav_pos, victim.nav_pos):
			return score + 16.0
		if attacking != null and attacking.faction == faction:
			score += 6.0
		elif victim.kind == "lich":
			score += 1.5
	elif attacking != null and attacking.faction == faction:
		score *= 1.25
	if not ramp_post.is_empty():
		var offset := Vector3(victim.nav_pos.x - nav_pos.x, 0, victim.nav_pos.z - nav_pos.z)
		if offset.dot(downhill) > 0.0:
			score *= 9.0 if victim.kind == "giant" else 3.0
		if offset.dot(facing) >= distance * 0.5:
			score *= 2.0
	if main.time < maxf(victim.stun_until, victim.stagger_until):
		score *= 1.08
	var anchor_distance := distance if marching else order_dist_to_anchor(victim.nav_pos)
	if not ranged and kind != "pike" and victim.melee_slots.size() >= int(main.melee_spacing.attackers_per_target) and melee_target_id != victim.id:
		score *= 0.55
	return score / (1.0 + 0.08 * anchor_distance)

func current_attack_target():
	if pending_attack != "":
		return attack_target
	return brain.target if brain.attack.active else charge_target

func can_see_enemy(victim, distance := -1.0) -> bool:
	return (victim != null and victim.targetable() and can_engage(victim, distance)
		and target_in_range(victim, distance_to(victim.nav_pos) if distance < 0.0 else distance)
		and (not terrain.lighthouse or kind != "archer" or nav_pos.y - victim.nav_pos.y < terrain.level_height - 0.00001
			or not terrain.at_cliff_foot(victim.nav_pos))
		and terrain.line_clear(nav_pos, victim.nav_pos, false, ranged))

func can_track_enemy(victim, distance := -1.0) -> bool:
	if can_see_enemy(victim, distance):
		return kind != "archer" or ((distance if distance >= 0.0 else distance_to(victim.nav_pos)) <= ranged_reach(victim) and not bow_blocked(victim))
	# 刺客可以沿可通行的崖道接近偏好目标，命中仍需近战视线。
	return (can_climb and victim != null and victim.targetable() and can_engage(victim, distance)
		and target_rank(victim, distance_to(victim.nav_pos) if distance < 0.0 else distance) < preferences.size()
		and terrain.distance(nav_pos, victim.nav_pos, false, false, true) < float(main.params.map.flow_infinity))

func tick(dt: float) -> void:
	if not alive or entrance_until >= 0.0:
		return
	now = State.now
	if falling_until >= 0.0:
		tick_fall(dt)
		return
	if cave_until >= 0:
		if main.time + 0.000001 >= cave_until and main.finish_transit(self):
			cave_until = -1
			cell = terrain.tile(nav_pos)
			if transit_kind == "cave" and faction == 0 and route == "cave" and not rallying:
				stage = maxi(stage, 2)
		elif transit_kind == "cliff":
			tick_climb()
		return
	# 前面行动的单位可能已造成伤害或杀死了当前目标。
	if not retreating and (sense_dirty or (enemy != null and not enemy.targetable())):
		refresh_target()
		update_enemy_geometry(true)
	if can_climb and now >= maxf(stun_until, rise_until):
		var exit: Vector3 = terrain.climb_destination(nav_pos, slot, uses_cave())
		if exit.is_finite():
			cancel_windup()
			main.phase_b.start_transit(self, exit, float(main.params.elevation.climb_seconds_per_level) * terrain.climb_multiplier, "cliff")
			climb_origin = nav_pos
			velocity = Vector3.ZERO
			knockback_source = null
			brain.idle.set_true()
			look(exit - nav_pos)
			return
	if active_attack_pose():
		var swing = brain.target if brain.attack.active else attack_target
		var melee_target: Vector3 = swing.nav_pos if swing != null and anim_name not in ["cast", "shoot"] else Vector3.INF
		anim_t += dt * attack_scale(melee_target)
	else:
		anim_t += dt
	impact = move_toward(impact, 0, dt * 0.25)
	walk_dir = Vector3.ZERO
	if now < fall_stun_until:
		pass
	elif retreating:
		walk_dir = main.retreat_direction(self, order_dir).normalized()
		look(walk_dir)
	elif now < rise_until:
		update_knockdown()
	elif now < maxf(maxf(stun_until, stagger_until), charge_recover_until):
		pass
	elif sliding_downhill:
		pass
	elif rallying:
		apply_order()
	elif special_unit:
		main.phase_b.special_tick(self)
	elif kind == "archer":
		tick_archer()
	elif kind == "pike":
		tick_pike()
	elif kind != "cavalry" or not tick_cavalry():
		tick_melee()
	if not alive:
		return
	if faction == 1 and not marching and not retreating and walk_dir != Vector3.ZERO:
		var leash := float(combat.defender_leash)
		if order_dist_to_anchor(nav_pos + walk_dir * speed * dt) > maxf(leash, order_dist_to_anchor(nav_pos)):
			if charge_target != null:
				finish_charge()
			apply_order()
	if sliding.active and not brain.clash.active and now >= maxf(stun_until, rise_until):
		sliding.set_false()
	var yielding := false
	if faction == 0 and main.has_breach_lane and not waiting_for_passage and not retreating and now >= maxf(maxf(stun_until, rise_until), fall_stun_until):
		var direction: Vector3 = main.breach_yield(self, walk_dir, dt)
		yielding = direction != walk_dir
		walk_dir = direction
	wants_to_move = walk_dir.length_squared() > 0.0025 or waiting_for_passage
	var free_to_march := wants_to_move and not waiting_for_passage and not yielding and not melee_spreading and not in_combat()
	queued_behind = free_to_march and main.should_queue(self)
	var detour := Vector3.ZERO
	if free_to_march and (queued_behind or pass_blocker >= 0 or blocked_seconds > 0):
		detour = main.overtake(self, dt)
	else:
		blocked_seconds = 0
		pass_blocker = -1
	if waiting_for_passage or queued_behind:
		walk_dir = Vector3.ZERO
	if detour != Vector3.ZERO:
		walk_dir = detour
		queued_behind = false
	var separation := Vector3.ZERO
	var holding_ramp := not ramp_post.is_empty() and not retreating
	if not holding_ramp and (walk_dir != Vector3.ZERO or not (waiting_for_passage or wants_to_move)):
		separation = main.separation(self)
	if walk_dir == Vector3.ZERO and separation == Vector3.ZERO and velocity == Vector3.ZERO and knockback_source == null and nav_pos == grounded_position:
		last_contact_step = Vector3.ZERO
		movement_congestion()
		return
	var movement_speed := speed * move_scale()
	if faction == 0 and terrain.lighthouse and walk_dir != Vector3.ZERO and terrain.on_ramp(nav_pos):
		var ramp: Dictionary = terrain.ramps[terrain.ramp_ids[terrain.index(cell)]]
		if ramp.has("uphill_speed_scale") and terrain.height_in_tile(cell, nav_pos + walk_dir) > nav_pos.y + 0.00001:
			movement_speed *= float(ramp.uphill_speed_scale)
	if charge_target != null:
		movement_speed *= float(main.params.units.cavalry.charge_speed_scale)
	var delta := walk_dir.limit_length(minf(1.0, 1.0 / maxf(movement_speed * dt, 0.001))) * movement_speed * dt
	var before := nav_pos
	if knockback_source != null:
		var min_speed := float(main.params.units.giant.sweep_fall_min_speed) if sweep_push else 0.0
		if velocity.length() <= min_speed:
			knockback_source = null
		else:
			var edge: Vector3 = terrain.knockback_edge(nav_pos, nav_pos + velocity * dt)
			if edge.is_finite():
				begin_fall(edge)
				return
	var destination := move_safe(nav_pos, delta + separation * dt + velocity * dt)
	if holding_ramp and not terrain.in_rect(destination, ramp_post.rect):
		destination = nav_pos
	if (yielding or detour != Vector3.ZERO) and not main.fine_spatial.enemy_path_clear(self, destination):
		destination = move_safe(nav_pos, velocity * dt)
	var step := destination - nav_pos
	var contact := separation.length_squared() > 0.00000001
	# A contact correction can cancel this stride. A sharp reversal is
	# allowed on the following step if the new direction persists.
	if velocity == Vector3.ZERO and last_contact_step != Vector3.ZERO and step.dot(last_contact_step) \
			< -0.8660254 * sqrt(step.length_squared() * last_contact_step.length_squared()):
		destination = nav_pos
		step = Vector3.ZERO
	last_contact_step = step if contact and enemy_dist <= float(main.melee_spacing.engage_distance) and velocity == Vector3.ZERO else Vector3.ZERO
	nav_pos = destination
	cell = terrain.tile(nav_pos)
	if terrain.in_bounds(cell) and terrain.land[cell.y * terrain.width + cell.x] != 0:
		if terrain.level_height > 0:
			nav_pos.y = terrain.height_in_tile(cell, nav_pos)
		else:
			nav_pos.y = terrain.base_height if terrain.flat_height else terrain.height_at(nav_pos)
	grounded_position = nav_pos
	if kind == "pike" and Vector2(step.x, step.z).length_squared() > 0.000025:
		pike_moved_at = now
		if brain.attack.active and not brain._hit_done:
			cancel_windup()
	walked += Vector2(nav_pos.x - before.x, nav_pos.z - before.z).length()
	velocity = velocity.move_toward(Vector3.ZERO, dt * velocity_decay * (0.35 if sliding_downhill else 1.0))
	if velocity == Vector3.ZERO:
		sliding_downhill = false
	movement_congestion()

func tick_climb() -> void:
	var seconds := float(main.params.elevation.climb_seconds_per_level) * terrain.climb_multiplier
	var progress := clampf(1.0 - (cave_until - main.time) / seconds, 0.0, 1.0)
	var wall: Vector3 = (terrain.point(terrain.index(terrain.tile(climb_origin))) + cave_exit) * 0.5
	var direction := (cave_exit - wall).normalized()
	var ascending: bool = terrain.height_at(cave_exit) > climb_origin.y
	var approach := wall - direction * 0.04
	var departure := wall + direction * 0.04
	var ledge := approach if ascending else departure
	ledge.y = lerpf(climb_origin.y, terrain.height_at(cave_exit), smoothstep(0.15, 0.85, progress))
	if progress < 0.15:
		approach.y = climb_origin.y
		var end := approach if ascending else Vector3(ledge.x, climb_origin.y, ledge.z)
		nav_pos = climb_origin.lerp(end, progress / 0.15)
	elif progress > 0.85:
		var end: Vector3 = cave_exit
		end.y = terrain.height_at(end)
		ledge.y = end.y
		nav_pos = ledge.lerp(end, (progress - 0.85) / 0.15)
	else:
		nav_pos = ledge

func begin_fall(edge: Vector3) -> void:
	cancel_windup()
	fall_origin = nav_pos
	fall_started = main.time
	landing = edge if terrain.is_land_at(edge) else Vector3.INF
	if landing.is_finite():
		landing.y = terrain.height_at(landing)
		falling_until = main.time + sqrt(2.0 * maxf(0.01, nav_pos.y - landing.y) / 11.0)
		main.note("cliff_falls")
	else:
		falling_until = main.time + float(main.params.combat.animation_lengths.launch)
		main.note("swept_off_edge" if sweep_push else "charged_off_edge")
	alive_grounded.set_false()
	charge_target = null
	brain.idle.set_true()
	play("launch")

func tick_fall(dt: float) -> void:
	anim_t += dt
	if not landing.is_finite():
		nav_pos += velocity * dt
		nav_pos.y -= 11.0 * (main.time - fall_started) * dt
		if main.time >= falling_until:
			die(knockback_source)
			knockback_source = null
		return
	var progress := clampf((main.time - fall_started) / (falling_until - fall_started), 0.0, 1.0)
	nav_pos = fall_origin.lerp(landing, progress)
	nav_pos.y = lerpf(fall_origin.y, landing.y, progress * progress)
	if progress >= 1.0:
		cell = terrain.tile(nav_pos)
		falling_until = -1.0
		velocity = Vector3.ZERO
		alive_grounded.set_true()
		fall_stun_until = main.time + float(main.params.elevation.fall_stun_seconds)
		deal_damage({"damage": float(main.params.elevation.fall_damage), "knockback": 0.0,
			"stun": float(main.params.elevation.fall_stun_seconds), "dir": Vector3.ZERO,
			"source": knockback_source, "landing": true})
		knockback_source = null

func targetable() -> bool:
	return alive and entrance_until < 0.0 and cave_until < 0.0 and falling_until < 0.0

func finish_entrance() -> void:
	entrance_until = -1.0
	sense_dirty = true
	progress_at = main.time
	if kind == "assassin":
		detected = false
		clear_since = -1.0

func move_scale() -> float:
	var scale := float(main.params.spell.frenzy.speed_scale) if main.time < frenzy_until else 1.0
	if terrain.lighthouse and terrain.zone_at(nav_pos) == "reef":
		scale *= float(main.lighthouse.reef_speed_scale)
	return scale

func attack_scale(target := Vector3.INF) -> float:
	var scale := float(main.params.spell.frenzy.attack_scale) if main.time < frenzy_until else 1.0
	if target.is_finite() and terrain.on_ramp(nav_pos) and terrain.height_at(target) > nav_pos.y + 0.00001:
		scale *= float(main.params.elevation.uphill_attack_speed)
	return scale

func active_attack_pose() -> bool:
	return anim_name in ATTACK_POSES

func start_windup(pose: String, victim, seconds: float) -> void:
	pending_attack = pose
	attack_target = victim
	attack_windup = seconds
	play(pose)

func cancel_windup() -> void:
	pending_attack = ""
	attack_target = null
	if brain.attack.active and not brain._hit_done:
		brain.idle.set_true()

func finish_charge() -> void:
	charge_target = null
	charge_direction = Vector3.ZERO
	charge_recover_until = main.time + float(unit_stats.charge_recovery)

func tick_cavalry() -> bool:
	var cfg := unit_stats
	if charge_target == null:
		if brain.attack.active or brain.parry.active or brain.clash.active or main.time < next_charge or not can_see_enemy(enemy) or enemy_dist < float(cfg.charge_min_range) or enemy_dist > float(cfg.charge_range) or not terrain.mounted_line_clear(nav_pos, enemy.nav_pos):
			return false
		charge_target = enemy
		charge_direction = enemy_dir
		next_charge = main.time + float(cfg.charge_cooldown)
		charge_until = main.time + float(cfg.charge_max_seconds)
		brain.idle.set_true()
		play("charge")
		main.note("cavalry_charge")
	if main.time >= charge_until or not can_see_enemy(charge_target) or not terrain.mounted_line_clear(nav_pos, charge_target.nav_pos):
		finish_charge()
		return true
	var delta: Vector3 = charge_target.nav_pos - nav_pos
	delta.y = 0.0
	if delta.length() <= radius + charge_target.radius + brain.range_():
		var victim = charge_target
		if victim.kind == "pike" and victim.counter_charge(self):
			return true
		look(delta)
		finish_charge()
		victim.deal_damage({"damage": float(cfg.damage) * float(cfg.charge_damage_scale),
			"knockback": float(cfg.charge_knockback), "stun": float(cfg.charge_stun), "dir": facing, "source": self, "charge": true})
		play("charge_impact")
		main.note("cavalry_charge_hit")
	elif charge_direction.dot(delta) <= 0.0 or not terrain.mounted_line_clear(nav_pos, nav_pos + charge_direction * speed * State.dt * float(cfg.charge_speed_scale)):
		finish_charge()
	else:
		look(charge_direction)
		walk_dir = charge_direction
	return true

func close_archer_enemy(reach: float):
	if enemy_visible and enemy_dist <= reach and terrain.line_clear(nav_pos, enemy.nav_pos):
		return enemy
	for victim in main.nearby(nav_pos, reach, 0):
		if main.phase_b.visible(victim) and terrain.line_clear(nav_pos, victim.nav_pos):
			return victim
	return null

func archer_threat():
	var best = null
	var reach := float(main.params.units.archer.bow_min_range)
	var closest := INF
	for archer in escort_archers:
		if not archer.targetable():
			continue
		var victim = archer.close_archer_enemy(reach)
		if victim == null:
			continue
		var distance := distance_to(victim.nav_pos)
		if distance < closest and can_see_enemy(victim, distance):
			best = victim
			closest = distance
	return best

func keeps_post() -> bool:
	if not ramp_post.is_empty():
		return true
	for archer in escort_archers:
		if archer.alive:
			return true
	return false

func bow_blocked(victim) -> bool:
	if victim.ranged:
		return false
	var engaged = victim.current_attack_target()
	if engaged == null:
		engaged = victim.enemy
	if engaged == null or engaged.faction != faction or victim.distance_to(engaged.nav_pos) > victim.melee_reach(engaged):
		return false
	var target: Vector3 = victim.nav_pos
	if distance_to(target) <= float(unit_stats.bow_min_range) and terrain.line_clear(nav_pos, target):
		return false
	var offset := Vector2(nav_pos.x - target.x, nav_pos.z - target.z)
	var distance := offset.length()
	var axis := offset.normalized()
	for guard in main.nearby(target, victim.melee_reach(engaged) + engaged.radius, faction):
		var relative := Vector2(guard.nav_pos.x - target.x, guard.nav_pos.z - target.z)
		var along := relative.dot(axis)
		if guard != self and along > 0.0 and along < distance and absf(relative.cross(axis)) < guard.radius:
			var height := lerpf(target.y, nav_pos.y, along / distance)
			if absf(height - guard.nav_pos.y) < 0.5:
				return true
	return false

func tick_archer() -> void:
	var cfg := unit_stats
	var close = close_archer_enemy(float(cfg.bow_min_range))
	if close != null:
		bow_pressed_at = now
		if pending_attack == "shoot":
			bow_dropped_at = now
			cancel_windup()
			play("idle")
		look(close.nav_pos - nav_pos)
		if not brain.attack.active and speed > 0.0:
			var away := Vector3(nav_pos.x - close.nav_pos.x, 0, nav_pos.z - close.nav_pos.z).normalized()
			if not archer_step.is_finite():
				for angle in [0.0, PI / 4.0, -PI / 4.0]:
					var step := nav_pos + away.rotated(Vector3.UP, angle) * float(cfg.backstep)
					if order_dist_to_anchor(step) <= float(combat.defender_leash) and terrain.line_clear(nav_pos, step) and main.fine_spatial.enemy_path_clear(self, step):
						archer_step = step
						break
			if archer_step.is_finite() and distance_to(archer_step) > 0.08 and terrain.line_clear(nav_pos, archer_step):
				walk_dir = Vector3(archer_step.x - nav_pos.x, 0, archer_step.z - nav_pos.z).normalized()
				return
		brain.tick()
		if not brain.attack.active:
			walk_dir = Vector3.ZERO
			if now >= next_melee and not brain.try_attack(close) and distance_to(close.nav_pos) > melee_reach(close):
				walk_dir = terrain.direction(nav_pos, close.nav_pos)
		return
	archer_step = Vector3.INF
	if brain.attack.active:
		brain.tick()
		return
	brain.stamina = 1.0
	if pending_attack == "shoot":
		var releasing := anim_t + 0.000001 >= attack_windup
		# 盟军遮挡在感知节拍和出箭的当步检查。
		if not can_see_enemy(attack_target) or distance_to(attack_target.nav_pos) > ranged_reach(attack_target) \
				or ((releasing or sense_phase == main.sense_phase) and bow_blocked(attack_target)):
			cancel_windup()
			play("idle")
		else:
			look(attack_target.nav_pos - nav_pos)
			if releasing:
				var victim = attack_target
				cancel_windup()
				next_arrow = now + float(cfg.recovery) / attack_scale()
				next_melee = next_arrow
				main.fire_arrow(self, victim)
		return
	if enemy_visible and enemy_dist <= ranged_reach(enemy):
		look(enemy_dir)
		if now >= next_arrow and now >= next_melee:
			start_windup("shoot", enemy, float(cfg.windup))
	else:
		apply_order()

func pike_braced() -> bool:
	return main.time + 0.000001 >= pike_moved_at + float(unit_stats.brace_seconds)

func hold_ramp() -> void:
	var ramp_id := terrain.ramp_ids[terrain.index(cell)]
	if ramp_id < 0:
		return
	ramp_post = terrain.ramps[ramp_id]
	downhill = Vector3.RIGHT if ramp_post.axis == "x" else Vector3.BACK
	if ramp_post.levels[0] < ramp_post.levels[1]:
		downhill = -downhill
	facing = downhill
	can_climb = false
	brain.recovery = minf(brain.recovery, 0.22)

func receive_ramp_push(direction: Vector3, impulse: float) -> void:
	if not targetable():
		return
	if pending_attack != "" or (brain.attack.active and not brain._hit_done):
		cancel_windup()
		play("hurt")
	sliding_downhill = true
	velocity += direction * maxf(0.0, impulse - velocity.dot(direction))

func tick_pike() -> void:
	if brain.attack.active:
		brain.tick()
		return
	var close := enemy_visible and enemy_dist <= float(unit_stats.melee_range)
	if (not marching or returning) and close:
		look(enemy_dir)
		brain.try_attack(enemy)
	else:
		apply_order()
		if walk_dir == Vector3.ZERO and not ramp_post.is_empty():
			look(downhill)

func counter_charge(attacker) -> bool:
	if not pike_braced() or retreating or marching and not returning or not brain.can_start_attack(attacker):
		return false
	brain.strike_back(attacker)
	return true

func melee_reach(victim) -> float:
	if kind == "pike":
		return float(unit_stats.melee_range)
	var extra: float = float(unit_stats.melee_range) if kind == "giant" or kind == "assassin" else brain.range_()
	return radius + victim.radius + extra


func waiting_for_melee_slot() -> bool:
	return melee_spreading and enemy != null and melee_target_id != enemy.id \
		and enemy.melee_slots.size() >= int(main.melee_spacing.attackers_per_target)


func tick_melee() -> void:
	if waiting_for_melee_slot() and not (brain.attack.active or brain.parry.active or brain.clash.active):
		walk_dir = main.melee_slot_direction(self)
		look(enemy_dir)
		return
	brain.tick()
	if brain.attack.active:
		if melee_spreading and brain.target == enemy and enemy_dist > melee_reach(enemy):
			walk_dir = main.melee_slot_direction(self)
		return
	if brain.parry.active or brain.clash.active:
		return
	var engage := enemy_dist < 1.0e6
	if faction == 1 and not marching and not main.director.city_response:
		engage = engage and enemy_dist <= chase_radius
	if engage and can_see_enemy(enemy):
		look(enemy_dir)
		var reach: float = radius + enemy.radius + brain.range_()
		if brain.stamina >= 0.0 and brain.try_attack(enemy):
			walk_dir = Vector3.ZERO
		elif melee_spreading and enemy_dist > reach:
			walk_dir = main.melee_slot_direction(self)
		elif brain.stamina >= 0.0 and not melee_spreading:
			walk_dir = enemy_dir
		elif enemy_dist <= reach:
			walk_dir = Vector3.ZERO
	elif order_dist > arrival_radius and walk_dir.dot(order_dir) <= 0.01:
		apply_order()
func in_combat() -> bool:
	return brain.attack.active or brain.parry.active or brain.clash.active or pending_attack != "" or (enemy != null and enemy_dist <= melee_reach(enemy)) or main.phase_b.at_structure(self)

func movement_congestion() -> void:
	var intent := waiting_for_passage or ((wants_to_move or walk_dir.length_squared() > 0.0025) and (order_dist > arrival_radius or enemy_dist < chase_radius))
	if not intent or retreating or now < maxf(stun_until, rise_until) or cave_until >= 0 or in_combat():
		movement_since = -1
		movement_reported = false
		return
	if movement_since < 0 or Vector2(nav_pos.x - movement_origin.x, nav_pos.z - movement_origin.z).length() >= float(targeting.progress_epsilon):
		movement_origin = nav_pos
		movement_since = now
		movement_reported = false
	elif not movement_reported and now - movement_since >= float(targeting.congestion_seconds):
		movement_reported = true
		congestion_count += 1
		main.congestion += 1
		main.travel_congestion += 1

func recover_navigation() -> void:
	var cfg := targeting
	if order_dist <= arrival_radius or waiting_for_passage or retreating or order_dir == Vector3.ZERO or in_combat():
		progress_pos = nav_pos
		progress_at = now
		recovery_until = -1
		return
	if faction == 0 and queued_behind:
		return
	if now < recovery_until and distance_to(recovery_pos) > arrival_radius:
		order_dir = terrain.direction(nav_pos, recovery_pos)
		return
	if nav_pos.distance_to(progress_pos) >= float(cfg.progress_epsilon):
		progress_pos = nav_pos
		progress_at = now
		return
	if now - progress_at < float(cfg.stuck_seconds):
		return
	var field: Dictionary = terrain.field(slot, false)
	var here: int = terrain.index(terrain.tile(nav_pos))
	var best := INF
	var chosen := Vector3.ZERO
	for edge in terrain.neighbors(here, false):
		var p: Vector3 = terrain.point(edge[0])
		if edge[0] == field.next[here] or field.dist[edge[0]] >= float(main.params.map.flow_infinity) or field.dist[edge[0]] > field.dist[here] + 1:
			continue
		if main.nearby_count(p, 0.45, faction) > 0:
			continue
		var score: float = field.dist[edge[0]] + main.nearby_count(p, float(cfg.crowd_radius), faction) * float(cfg.congestion_weight)
		if score < best:
			best = score
			chosen = p
	if best < INF and change_behavior():
		recovery_pos = chosen
		recovery_until = main.time + float(cfg.stuck_seconds)
		order_dir = terrain.direction(nav_pos, chosen)
		main.recovery_events.append({"time": snappedf(main.time, 0.001), "unit": id, "from": [nav_pos.x, nav_pos.z], "to": [chosen.x, chosen.z]})
	progress_at = main.time

func update_knockdown() -> void:
	if main.time >= down_until:
		if anim_name not in ["rise", "reassemble"]:
			play("rise")
	elif anim_name == "fall" and anim_done():
		play("down")

func move_safe(pos: Vector3, delta: Vector3) -> Vector3:
	if delta == Vector3.ZERO:
		return pos
	var mounted := kind == "cavalry" and not retreating
	var q := pos + delta
	if terrain.lighthouse and objective == "land" and not terrain.is_land_at(pos):
		var next := terrain.tile(terrain.water_landing_step(pos))
		var dest := terrain.tile(q)
		return q if dest == terrain.tile(pos) or dest == next else pos
	if terrain.line_clear(pos, q, mounted):
		return q
	q = pos + Vector3(delta.x, 0, 0)
	if terrain.line_clear(pos, q, mounted):
		return q
	q = pos + Vector3(0, 0, delta.z)
	if terrain.line_clear(pos, q, mounted):
		return q
	return pos

func deal_damage(atk: Dictionary) -> void:
	if not targetable() or damage_in_progress:
		return
	damage_in_progress = true
	var before := hp
	var source = atk.get("source")
	if source != null:
		main.record_contact(self if faction == 0 else source, source if faction == 0 else self)
	var spell: bool = atk.get("spell", false)
	var landing_hit: bool = atk.get("landing", false)
	var backstab: bool = atk.get("backstab", false)
	var sweep: bool = atk.get("sweep", false)
	if not retreating and not rallying and kind != "archer" and main.time >= rise_until and not atk.get("arrow", false) and not spell and not backstab and not landing_hit:
		brain.modify_attack(atk)
	var damage: float = atk.damage
	if source != null and not landing_hit and main.time < source.weakness_until:
		damage *= float(main.params.spell.weakness.damage_scale)
	if not retreating and kind == "shield" and not spell and not backstab and not landing_hit and (-atk.dir as Vector3).dot(facing) >= float(main.params.brain.shield_front_dot):
		damage *= float(main.params.units.shield.front_damage_scale)
	elif ramp_post.has("braced_melee_damage_scale") and not retreating and pike_braced() and source != null \
			and not (spell or backstab or landing_hit or atk.get("arrow", false)) \
			and (-atk.dir as Vector3).dot(downhill) >= float(main.params.brain.shield_front_dot):
		damage *= float(ramp_post.braced_melee_damage_scale)
	if kind == "cavalry" and main.time < charge_recover_until:
		damage *= float(main.params.units.cavalry.charge_recovery_damage_scale)
	main.phase_b.damage(self, source, damage)
	hp -= damage
	if sweep or atk.get("charge", false):
		knockback_source = source
		sweep_push = sweep
	velocity += atk.dir * float(atk.knockback) * float(main.params.combat.knockback_scale)
	if damage > 0:
		sense_dirty = true
		if pending_attack != "" or (brain.attack.active and not brain._hit_done):
			if pending_attack == "shoot":
				bow_dropped_at = main.time
			cancel_windup()
			stagger_until = main.time + hit_stagger
			play("hurt")
			main.note("attack_interrupted")
		if charge_target != null and (spell or atk.get("counter", false)):
			finish_charge()
			main.note("cavalry_charge_interrupted")
		hurt_until = main.time + float(main.params.combat.animation_lengths.hurt)
		stun_until = maxf(stun_until, main.time + float(atk.stun))
		if spell and not retreating:
			spell_stun_until = stun_until
			brain.idle.set_true()
		if hp > 0 and not retreating and not spell and not landing_hit:
			impact += float(atk.stun) / mass
			if main.time >= rise_until and impact > main.sim_rng.randf_range(1.0, 3.0):
				down_until = main.time + maxf(sqrt(impact), 2.0) * main.sim_rng.randf_range(0.5, 1.0)
				rise_until = down_until + float(main.params.combat.animation_lengths.rise)
				impact = 0
				brain.recover.set_true()
				sliding.set_true()
				play("fall")
				main.note("knockdown")
			elif impact > main.sim_rng.randf_range(0.7, 1.2):
				sliding.set_true()
		var flank := (terrain.lighthouse and kind == "shield" and source != null and not spell and not landing_hit
			and (-atk.dir as Vector3).dot(facing) < float(main.params.brain.shield_front_dot))
		main.hooks.publish("hurt", {"unit": self, "source": source, "damage": damage, "step": main.step_number,
			"flank": flank, "landing": landing_hit})
		var threshold := float(main.params.units[kind].hp) * float(main.params.events.near_death_fraction)
		if before > threshold and hp <= threshold:
			main.hooks.publish("near_death", {"unit": self, "source": atk.get("source"), "step": main.step_number})
	if hp <= 0:
		die(source)
	damage_in_progress = false

func die(source) -> void:
	alive = false
	cancel_windup()
	death_at = main.time
	falling_until = -1.0
	hp = 0.0
	charge_target = null
	dead.set_true()
	play("death")
	main.on_death(self)
	main.phase_b.killed(self, source)
	main.hooks.publish("death", {"unit": self, "source": source, "step": main.step_number})
	if source != null:
		main.hooks.publish("kill", {"unit": source, "victim": self, "step": main.step_number})

func reassemble() -> void:
	reassembled = true
	alive = true
	hp = float(main.params.units.ghost.hp) * float(main.params.units.ghost.reassemble_hp_fraction)
	velocity = Vector3.ZERO
	sliding_downhill = false
	walk_dir = Vector3.ZERO
	enemy = null
	structure_attack = false
	brain.stamina = 1.0
	soft_int = 0.0
	hard_int = 0.0
	impact = 0.0
	stun_until = -1.0
	stagger_until = -1.0
	sense_dirty = true
	progress_at = main.time
	movement_since = -1.0
	down_until = -1.0
	rise_until = main.time + float(main.params.combat.animation_lengths.rise)
	sliding.set_false()
	alive_grounded.set_true()
	brain.idle.set_true()
	play("reassemble")
	main.note("reassembled")
	main.effect("reassemble", nav_pos, nav_pos, 0.60)

func leave_ship() -> void:
	alive = false
	escaped = true
	alive_grounded.set_false()

func play(clip: String) -> void:
	anim_name = clip
	anim_t = 0

func anim_done() -> bool:
	return anim_t >= float(main.params.combat.animation_lengths.get(anim_name, main.params.combat.animation_lengths.idle))

func anim_norm() -> float:
	return anim_t / float(main.params.combat.animation_lengths.get(anim_name, main.params.combat.animation_lengths.idle))

func apply_order() -> void:
	walk_dir = order_dir if crossing_passage or order_dist > arrival_radius else Vector3.ZERO
	if main.director.city_response and order_dist <= arrival_radius and main.phase_b.structure_rects.has(objective):
		# Reach the attack position at the face so the wall's full depth can
		# be crossed promptly at the unit's base speed after the breach.
		var stride := maxf(0.001, speed * move_scale() * State.dt)
		walk_dir = order_dir.normalized() * minf(1.0, order_dist / stride)
	look(order_dir if walk_dir != Vector3.ZERO else slot_look)

func distance_to(p: Vector3) -> float:
	return Vector2(nav_pos.x - p.x, nav_pos.z - p.z).length()

func order_dist_to(p: Vector3) -> float:
	return Vector2(slot.x - p.x, slot.z - p.z).length()

func order_dir_at(p: Vector3) -> Vector3:
	return Vector3(slot.x - p.x, 0, slot.z - p.z).limit_length(1)

func look(dir: Vector3, _speed: float = 0, _threshold: float = 0) -> void:
	set_dir(dir)

func set_dir(dir: Vector3) -> void:
	if main.time < maxf(maxf(stagger_until, stun_until), charge_recover_until) or dir.length_squared() <= 0.000001:
		return
	var aim := Vector3(dir.x, 0, dir.z).normalized()
	if turn_rate <= 0.0 or aim == facing:
		facing = aim
		return
	if turn_at != main.time:
		turn_at = main.time
		turn_left = turn_rate * State.dt
	if turn_left > 0.0:
		var angle := atan2(facing.cross(aim).y, facing.dot(aim))
		var step := clampf(angle, -turn_left, turn_left)
		facing = facing.rotated(Vector3.UP, step)
		turn_left -= absf(step)

func intimidate(soft: float, hard: float) -> void:
	soft_int = maxf(soft_int, soft)
	hard_int = maxf(hard_int, hard)

func intimidated() -> bool:
	return soft_int + hard_int > 0

func friend_ratio() -> float:
	var friends: int = main.nearby_count(nav_pos, 1.0, faction)
	var foes: int = main.nearby_count(nav_pos, 1.0, 1 - faction)
	return float(friends) / maxf(1, friends + foes)

func dispose() -> void:
	knockback_source = null
	charge_target = null
	attack_target = null
	escort_archers.clear()
	_clear_state(root)
	brain.target = null
	brain.parry_attacker = null
	brain.adjacent.clear()
	brain.u = null
	enemy = null
	squad = {}
	main = null

func _clear_state(state) -> void:
	for child in state.children:
		_clear_state(child)
	state.on_activate.clear()
	state.on_deactivate.clear()
	state.on_change.clear()
	state.on_empty.clear()
	state.on_update.clear()
	state.parent = null
	state.children.clear()
