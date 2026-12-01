extends Node3D
## 单局入口。无头与窗口共用固定步长，展示层只读取模拟。

const Map = preload("res://attempts/single_battle/siege_map.gd")
const Spatial = preload("res://attempts/single_battle/siege_spatial.gd")
const Soldier = preload("res://attempts/single_battle/siege_unit.gd")
const Director = preload("res://attempts/single_battle/siege_director.gd")
const Bot = preload("res://attempts/single_battle/siege_bot.gd")
const View = preload("res://attempts/single_battle/siege_view.gd")
const State = preload("res://scripts/agent_state.gd")
const Hooks = preload("res://attempts/single_battle/siege_events.gd")
const Metrics = preload("res://attempts/single_battle/siege_metrics.gd")
const BattleAssets = preload("res://attempts/single_battle/battle_assets.gd")
const PhaseB = preload("res://attempts/single_battle/siege_phase_b.gd")
signal fence_struck

enum Outcome { ACTIVE, WON, LOST }
enum Presentation { BATTLE, RETREAT, COMPLETE }
const DEFAULT_PARAMS := "res://attempts/single_battle/siege_params.json"
const NO_UNITS: Array = []
const MELEE_DIRECTIONS := [
	Vector3(1, 0, 0), Vector3(0.5, 0, 0.8660254), Vector3(-0.5, 0, 0.8660254),
	Vector3(-1, 0, 0), Vector3(-0.5, 0, -0.8660254), Vector3(0.5, 0, -0.8660254),
]

var phase_b := PhaseB.new()
var melee_spacing: Dictionary
var spell_uses := 0
var spell_casts: Array = []
var bolts: Array = []
var effects: Array = []
var next_effect_id := 0
var selected_kind := "ghost"
var outcome := Outcome.ACTIVE
var presentation := Presentation.BATTLE
var hooks := Hooks.new()
var manual_deploy_held := false
var manual_deploy_pos := Vector3.INF
var next_manual_deploy := 0.0
var pending_inputs: Array = []
var input_events: Array = []
var route_observations := {}
var map_metrics := {}
var structure_work := {"gate": {"started_at": -1.0, "breached_at": -1.0, "active_seconds": 0.0, "attacker_seconds": 0.0}, "weak": {"started_at": -1.0, "breached_at": -1.0, "active_seconds": 0.0, "attacker_seconds": 0.0}}
var recovery_events: Array = []
var retreat_skipped := false
var rally_serial := 0
var rally_members: Array = []
var params: Dictionary:
	set(value):
		params = value
		combat = value.combat
		lighthouse = value.map.get("lighthouse", {})
		if not lighthouse.is_empty():
			var tower: Array = lighthouse.tower_rect
			beam_origin = Vector2(tower[0] + tower[2] * 0.5, tower[1] + tower[3] * 0.5)
			beam_range_sq = float(lighthouse.beam_range) ** 2
			beam_cutoff = cos(deg_to_rad(float(lighthouse.beam_angle_degrees) * 0.5))
			lighthouse_keep = zone_point("keep")
			lighthouse_oil = zone_point("oil")
		melee_spacing = value.melee_spacing
		sense_steps = int(combat.get("sense_steps", ceili(float(combat.sense_seconds) / float(value.simulation.step))))
var args := {}
var terrain := Map.new()
var director := Director.new()
var bot = null
var view = null
var sim_rng := RandomNumberGenerator.new()
var art_rng := RandomNumberGenerator.new()
var units: Array = []
var entrances: Array[Soldier] = []
var sides: Array = [{"units": []}, {"units": []}]
var fine_spatial := Spatial.new()
var spatial_stale := true
var lighthouse_keep := Vector3.ZERO
var lighthouse_oil := Vector3.ZERO
var combat: Dictionary
var sense_steps: int
var sense_phase := 0
var zones := {}
var seed_value := 7
var strategy := "manual"
var time := 0.0
var step_number := 0
var accumulator := 0.0
var simulation_speed := 1.0
var fire := 0.0
var fire_wasted := 0.0
var fire_generated := 0.0
var fire_spent := 0.0
var waves: Array = []
var rally_events: Array = []
var last_deploy := -1000.0
var rally_pos := Vector3.ZERO
var rally_until := -1.0
var gate_hp: float
var weak_hp: float
var gate_close_at := 0.0
var retreat_started := false
var retreat_at := -1.0
var boat_depart_at := -1.0
var escaped := 0
var intercepted := 0
var stranded := 0
var casualties := [0, 0]
var spawned := [0, 0]
var archer_deaths: Array = []
var congestion := 0
var travel_congestion := 0
var reroutes := 0
var cave_transits := 0
var events := {}
var won := false
var victory_method := "none"
var victory_time := -1.0
var finished := false
var ended_at := -1.0
var result_printed := false
var final_result := {}
var headless := false
var capture_mode := false
var has_breach_lane := false
var lighthouse := {}
var beam_origin := Vector2.ZERO
var beam_angle := 0.0
var beam_strength := 1.0
var beam_fade_started := -1.0
var beam_range_sq := 0.0
var beam_cutoff := 0.0
var route_losses := {}
var loss_reason := "dawn"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			continue
		var parts: PackedStringArray = arg.substr(2).split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	headless = DisplayServer.get_name() == "headless"
	capture_mode = args.has("capture")
	if headless and capture_mode:
		fail("--capture 需要窗口渲染，headless 没有可截图视口")
		return
	if args.get("capture") in ["t106", "t112", "t114", "t116"]:
		set_process(false)
		# 复用行为夹具回放，通用展示层无需认识这个截图预设。
		var script: String = {"t106": "crowd_capture", "t112": "pathing_capture", "t114": "siege_fixes_capture", "t116": "t116_capture"}[args.capture]
		var capture = load("res://attempts/single_battle/tests/" + script + ".gd").new()
		add_child(capture)
		capture.call_deferred("start", args)
		return
	var source := FileAccess.get_file_as_string(DEFAULT_PARAMS)
	var loaded = JSON.parse_string(source)
	if not loaded is Dictionary:
		fail("默认参数无法读取")
		return
	var terrain_args := args
	if args.has("graybox") and not args.has("terrain"):
		terrain_args = {}
	var terrain_error := BattleAssets.apply_terrain(loaded, terrain_args)
	if not terrain_error.is_empty():
		fail(terrain_error)
		return
	if args.has("params"):
		var override = JSON.parse_string(FileAccess.get_file_as_string(args.params))
		if not override is Dictionary:
			fail("--params 必须指向有效 JSON 对象")
			return
		merge_params(loaded, override)
	params = loaded
	if not validate_params():
		return
	set_simulation_speed(float(args.get("speed", params.view.capture_speed if capture_mode else params.simulation.simulation_speed)))
	seed_value = int(args.get("seed", "7"))
	var default_strategy := "mixed" if headless or args.get("capture") == "t113" else "main_gate" if args.get("capture") == "t105" else "manual"
	strategy = args.get("strategy", default_strategy)
	if strategy in ["assassin_first", "giant_breach", "prep_control"] and not params.get("phase_b", {}).get("enabled", false):
		fail("准备策略需要开启 phase_b")
		return
	if strategy != "manual" and not params.strategies.names.has(strategy):
		fail("未知策略: " + strategy)
		return
	sim_rng.seed = seed_value
	art_rng.seed = seed_value + 104729
	State.now = 0
	State.dt = float(params.simulation.step)
	terrain.setup(params)
	phase_b.setup(self)
	if strategy == "assassin_first" and not phase_b.available("assassin"):
		fail("刺客先手策略需要开启刺客")
		return
	if strategy == "giant_breach" and (not phase_b.available("giant") or not phase_b.walls.has(phase_b.cfg.breach_target)):
		fail("巨人破墙策略需要开启巨人及指定可破墙")
		return
	hooks.max_depth = int(params.events.max_depth)
	gate_hp = float(params.structures.gate_hp)
	weak_hp = float(params.structures.weak_hp)
	fire = float(params.economy.initial)
	for z in params.map.zones:
		zones[z.id] = {"owner": "defender", "progress": 0.0, "retake": 0.0, "captures": [], "losses": [], "contested_resets": []}
	spawn_garrisons()
	phase_b.sample_peaks()
	map_metrics = describe_map()
	director.setup(self)
	if strategy != "manual":
		bot = Bot.new()
		bot.setup(self, strategy)
	if not headless:
		if args.get("capture") == "t128" and not args.has("out"):
			args.out = ProjectSettings.globalize_path("res://shots/t128")
		view = View.new()
		add_child(view)
		view.setup(self)
		if args.get("capture") == "t128":
			set_process(false)
			var driver = load("res://attempts/single_battle/tests/t128_capture.gd").new()
			view.add_child(driver)
			driver.call_deferred("run", view)

func describe_map() -> Dictionary:
	var intents: Dictionary = params.map.routes
	if not params.map.has("keep_passage"):
		return Metrics.describe(self)
	# 统计探针补齐缺口两侧和最终目的地，战斗只保留缺口意图。
	var probes := {}
	var keep: Vector3 = zone_point("keep")
	var destination := [floori(keep.x), floori(keep.z)]
	for route in intents:
		probes[route] = []
		for p in passage(route):
			probes[route].append([floori(p.x), floori(p.z)])
		probes[route].append(destination)
	params.map.routes = probes
	var metrics := Metrics.describe(self)
	params.map.routes = intents
	return metrics

func merge_params(base: Dictionary, override: Dictionary) -> void:
	for key in override:
		if base.has(key) and base[key] is Dictionary and override[key] is Dictionary:
			merge_params(base[key], override[key])
		else:
			base[key] = override[key]

func validate_params() -> bool:
	var buffer = params.deployment.building_buffer
	if not (buffer is float or buffer is int) or not is_finite(float(buffer)) or float(buffer) < 0.0:
		fail("deployment.building_buffer 必须为有限的非负数")
		return false
	for kind in params.units:
		var seconds = params.units[kind].get("entrance_seconds", 0.0)
		if not (seconds is float or seconds is int) or not is_finite(float(seconds)) or float(seconds) < 0.0:
			fail("units.%s.entrance_seconds 必须为有限的非负数" % kind)
			return false
		var profile = params.units[kind].get("deploy_profile", {})
		if not profile is Dictionary:
			fail("units.%s.deploy_profile 必须为对象" % kind)
			return false
		var scale = profile.get("buffer_scale", 1.0)
		if (not profile.get("allow_city", false) is bool or not profile.get("allow_water", false) is bool
				or not (scale is float or scale is int) or not is_finite(float(scale) * float(buffer)) or float(scale) < 0.0):
			fail("units.%s.deploy_profile 的开关必须为布尔值，禁放带倍率必须为有限的非负数" % kind)
			return false
	if float(params.simulation.step) <= 0 or float(params.simulation.night_seconds) <= 0 or float(params.economy.unit_cost) <= 0 or float(params.economy.capacity) < float(params.economy.unit_cost):
		fail("时间、费用必须为正，冥火上限必须足够部署一个单位")
		return false
	if float(params.economy.initial) < 0 or float(params.economy.initial) > float(params.economy.capacity):
		fail("initial 必须位于 [0, capacity]")
		return false
	if params.economy.regen_curve.size() < 2 or float(params.capture.seconds) <= 0:
		fail("回复曲线至少两个点；攻占秒数必须为正")
		return false
	if float(params.combat.get("near_cell_size", 1.0)) <= 0 or float(params.combat.spatial_cell_size) <= 0 or int(params.combat.get("sense_steps", 4)) < 1 or int(params.map.flow_cache_limit) < 1:
		fail("空间网格、索敌步数与流场缓存上限必须为正")
		return false
	var height_rules: Dictionary = params.elevation
	if (not (float(height_rules.level_height) > 0.0 and float(height_rules.climb_seconds_per_level) > 0.0)
			or not (float(height_rules.uphill_attack_speed) > 0.0 and float(height_rules.uphill_attack_speed) <= 1.0)
			or not (float(height_rules.range_bonus_per_level) >= 0.0 and float(height_rules.fall_stun_seconds) >= 0.0 and float(height_rules.fall_damage) >= 0.0)):
		fail("高低差参数无效")
		return false
	var b: Dictionary = params.get("phase_b", {})
	if b.get("enabled", false):
		if b.get("cave_permission", "all") not in ["all", "undead", "assassin"]:
			fail("phase_b.cave_permission 必须为 all/undead/assassin")
			return false
		for key in ["cliff_entry", "total_budget", "main_wave_fire", "breakable_walls"]:
			if not b.has(key):
				fail("阶段 B 缺参数: " + key + "；请使用 params/phase_b.json")
				return false
		for kind in ["ghost", "assassin", "giant", "lich"]:
			if not params.units.has(kind) or float(params.units[kind].get("cost", 0)) <= 0 or float(params.units[kind].cost) > float(params.economy.capacity):
				fail("阶段 B 兵种费用必须为正且不超过冥火上限")
				return false
		if float(b.main_wave_fire) < float(params.economy.unit_cost) or float(b.main_wave_fire) > float(params.economy.capacity):
			fail("阶段 B 波次预算无效")
			return false
		var ids := ["gate", "weak"]
		for wall in b.breakable_walls:
			if ids.has(wall.id) or float(wall.hp) <= 0:
				fail("可破墙 ID 重复或血量非正")
				return false
			ids.append(wall.id)
	if params.spell.active not in ["frenzy", "weakness"] or not int(params.spell.charges) in [1, 2]:
		fail("spell.active 必须为 frenzy/weakness，每局最多两次")
		return false
	for name in ["frenzy", "weakness"]:
		var preset: Dictionary = params.spell[name]
		if float(preset.cost) <= 0 or float(preset.cost) > float(params.economy.capacity) or float(preset.radius) <= 0 or float(preset.seconds) <= 0:
			fail("法术费用、半径和持续时间无效")
			return false
	var previous := -1.0
	for knot in params.economy.regen_curve:
		if float(knot[0]) <= previous or float(knot[1]) < 0:
			fail("回复曲线时间必须递增，速率不能为负")
			return false
		previous = float(knot[0])
	return true

func fail(message: String) -> void:
	push_error("SIEGE CONFIG: " + message)
	get_tree().quit(2)

func set_simulation_speed(multiplier: float) -> void:
	if is_finite(multiplier) and multiplier > 0.0:
		simulation_speed = multiplier

func advance_simulation(delta: float, unpaced := false) -> void:
	var step := float(params.simulation.step)
	accumulator += (delta if unpaced else minf(delta, float(params.simulation.max_frame_delta))) * simulation_speed
	var count := mini(int(params.simulation.max_frame_steps), floori((accumulator + 0.000000001) / step))
	for n in count:
		if finished and not capture_mode:
			break
		if capture_mode and view != null and (view.shot_pending or (view.capture_preset in ["t98", "t100", "t102", "t105"] and view.next_shot_due())):
			if view.capture_preset == "t105":
				accumulator = 0.0
			break
		accumulator = maxf(0.0, accumulator - step)
		simulate()
		if capture_mode and view != null and view.next_shot_due():
			break

func _process(delta: float) -> void:
	if params.is_empty() or result_printed and headless:
		return
	if view != null:
		view.update_camera_and_pointer(delta)
	if headless:
		advance_simulation(float(params.simulation.step) * int(params.simulation.headless_steps_per_frame), true)
	else:
		advance_simulation(delta)
	if view != null:
		view.refresh(clampf(accumulator / float(params.simulation.step), 0, 1))
	if finished and not result_printed:
		final_result = result()
		print("SINGLE_BATTLE " + JSON.stringify(final_result))
		result_printed = true
		if headless or (bot != null and not capture_mode):
			get_tree().quit()
	if capture_mode and view != null:
		view.capture_if_due()

func simulate() -> void:
	step_number += 1
	var dt := float(params.simulation.step)
	time = step_number * dt
	State.now = time
	State.dt = dt
	if finished:
		return
	sense_phase = step_number % sense_steps
	if outcome == Outcome.ACTIVE:
		regenerate(dt)
		if manual_deploy_held and time >= next_manual_deploy:
			if can_deploy(manual_deploy_pos, selected_kind):
				queue_input("deploy", manual_deploy_pos)
				next_manual_deploy = time + float(params.economy.deploy_interval)
		apply_inputs()
		if bot != null:
			bot.tick()
	elif presentation == Presentation.RETREAT:
		apply_inputs()
	if finished:
		return
	for i in range(entrances.size() - 1, -1, -1):
		var unit := entrances[i]
		if time + 0.000001 >= unit.entrance_until:
			unit.finish_entrance()
			entrances.remove_at(i)
	phase_b.sample_peaks()
	rebuild_spatial()
	if phase_b.update_abilities():
		rebuild_spatial()
	if terrain.lighthouse:
		update_lighthouse_beam()
	refresh_rally_members()
	director.tick()
	update_gate()
	has_breach_lane = false
	fine_spatial.breach_cells.clear()
	for u: Soldier in units:
		if not u.alive or u.falling_until >= 0.0 or u.entrance_until >= 0.0:
			continue
		u.waiting_for_passage = false
		u.crossing_passage = false
		u.sense_enemy()
		if u.faction == 0:
			ghost_order(u)
		elif u.cave_until < 0:
			director.unit_order(u)
			stage_defender_at_gate(u)
			if phase_b.enabled and not u.retreating: try_cave(u)
		u.sense_order()
		if u.kind == "giant":
			u.breach_heading = phase_b.breach_direction(u)
			if u.breach_heading != Vector3.ZERO:
				has_breach_lane = true
				fine_spatial.track_breach_cell(u)
	for u: Soldier in units:
		update_melee_slot(u)
	for u: Soldier in units:
		u.previous_pos = u.nav_pos
		u.previous_walked = u.walked
		u.tick(dt)
		fine_spatial.moved(u)
		if u.faction == 0 and u.alive:
			observe_route(u)
	spatial_stale = true
	phase_b.sample_peaks()
	if outcome == Outcome.ACTIVE:
		attack_structures(dt)
		update_captures(dt)
		resolve_outcome()
	if presentation == Presentation.RETREAT:
		update_retreat()

func resolve_outcome() -> void:
	if outcome != Outcome.ACTIVE:
		return
	if terrain.lighthouse:
		if time + 0.000001 >= float(params.simulation.night_seconds):
			outcome = Outcome.LOST
			finish()
		elif fire < phase_b.cost("ghost") and sides[0].units.all(func(u): return not u.alive and u.bones_until < 0.0):
			loss_reason = "fire_exhausted"
			outcome = Outcome.LOST
			finish()
		return
	if sides[1].units.filter(func(u): return effective_defender(u)).is_empty():
		win("annihilation")
		finish()
	elif time + 0.000001 >= float(params.simulation.night_seconds):
		outcome = Outcome.LOST
		finish()

func effective_defender(u) -> bool:
	return u.faction == 1 and u.victory_eligible and u.alive and (u.falling_until >= 0.0 or (not u.escaped and not u.retreating and terrain.battle_reachable(u.nav_pos)))

func queue_input(command: String, pos := Vector3.ZERO) -> void:
	pending_inputs.append({"command": command, "pos": pos, "kind": selected_kind})

func apply_inputs() -> void:
	if pending_inputs.is_empty():
		return
	var commands := pending_inputs.duplicate()
	pending_inputs.clear()
	for input in commands:
		var accepted := false
		match input.command:
			"deploy": accepted = deploy(input.pos, input.kind)
			"spell": accepted = cast_spell(input.pos)
			"rally": accepted = rally(input.pos)
			"skip_retreat":
				if presentation == Presentation.RETREAT:
					retreat_skipped = true
					finish()
					accepted = true
		var record := {"step": step_number, "command": input.command, "point": [input.pos.x, input.pos.z], "accepted": accepted}
		if phase_b.enabled and input.command == "deploy": record.kind = input.kind
		input_events.append(record)

func resource_event(before: float, reason: String) -> void:
	if not is_equal_approx(before, fire):
		hooks.publish("resource_changed", {"before": before, "after": fire, "delta": fire - before, "reason": reason, "step": step_number})

func record_contact(ghost, defender) -> void:
	if ghost.faction != 0 or defender.faction != 1:
		return
	if not route_observations.has(ghost.initial_route):
		route_observations[ghost.initial_route] = {"first_contact": null, "first_keep_arrival": null}
	var record: Dictionary = route_observations[ghost.initial_route]
	if record.first_contact == null:
		record.first_contact = {"at": snappedf(time, 0.001), "travel_seconds": snappedf(time - ghost.spawn_time, 0.001), "unit": ghost.id}

func observe_route(u: Soldier) -> void:
	var record = route_observations.get(u.initial_route)
	if record == null:
		record = {"first_contact": null, "first_keep_arrival": null}
		route_observations[u.initial_route] = record
	if record.first_contact == null and u.enemy != null:
		var archer: bool = u.enemy.kind == "archer"
		var reach: float = u.enemy.ranged_reach(u) if archer else float(combat.chase_radius)
		if u.enemy_dist <= reach and (archer or terrain.line_clear(u.nav_pos, u.enemy.nav_pos)):
			record_contact(u, u.enemy)
	var arrival_zone := terrain.capture_zone_at(u.nav_pos) if terrain.lighthouse else terrain.zone_at(u.nav_pos)
	if record.first_keep_arrival == null and arrival_zone == "keep" and (not terrain.lighthouse or u.targetable()):
		record.first_keep_arrival = {"at": snappedf(time, 0.001), "travel_seconds": snappedf(time - u.spawn_time, 0.001), "unit": u.id}

func update_lighthouse_beam() -> void:
	beam_angle = TAU * fposmod(time / float(lighthouse.beam_period), 1.0)
	if beam_fade_started >= 0.0:
		beam_strength = clampf(1.0 - (time - beam_fade_started) / float(lighthouse.beam_fade_seconds), 0.0, 1.0)
	if beam_strength <= 0.0:
		return
	var axis := Vector2.from_angle(beam_angle)
	var ceiling := terrain.base_height + terrain.level_height
	var exposure_ends := time + float(lighthouse.beam_memory)
	for u: Soldier in sides[0].units:
		if not u.targetable() or u.nav_pos.y > ceiling + 0.00001:
			continue
		var offset := Vector2(u.nav_pos.x, u.nav_pos.z) - beam_origin
		if offset.length_squared() <= beam_range_sq and axis.dot(offset) >= beam_cutoff * offset.length():
			if u.beam_seen_until <= time:
				u.beam_revealed_at = time
			u.beam_seen_until = exposure_ends

func regenerate(dt: float) -> void:
	var before := fire
	var progress := time / float(params.simulation.night_seconds)
	var curve: Array = params.economy.regen_curve
	var rate := float(curve[-1][1])
	for n in range(1, curve.size()):
		if progress <= float(curve[n][0]):
			rate = lerpf(float(curve[n - 1][1]), float(curve[n][1]), clampf(inverse_lerp(float(curve[n - 1][0]), float(curve[n][0]), progress), 0, 1))
			break
	var amount := rate * dt
	fire_generated += amount
	fire_wasted += maxf(0, fire + amount - float(params.economy.capacity))
	fire = minf(float(params.economy.capacity), fire + amount)
	resource_event(before, "regeneration")

func spawn(kind: String, faction: int, pos: Vector3, zone: String, victory_eligible: bool = true, entrance_seconds := 0.0):
	var u = Soldier.new()
	u.setup(self, units.size(), kind, faction, pos, zone)
	u.victory_eligible = faction == 1 and victory_eligible
	if entrance_seconds > 0.0:
		u.entrance_until = time + entrance_seconds
		entrances.append(u)
	units.append(u)
	sides[faction].units.append(u)
	spawned[faction] += 1
	phase_b.peaks_dirty = true
	spatial_stale = true
	hooks.publish("spawn", {"unit": u, "step": step_number})
	return u

func formation_offset(n: int, count: int = -1) -> Vector3:
	var columns := maxi(1, int(params.director.formation_columns))
	var row := floori(float(n) / columns)
	var in_row := columns if count < 0 else mini(columns, count - row * columns)
	var column := n % columns
	if row % 2 == 1:
		column = in_row - 1 - column
	var spacing := float(params.director.garrison_spacing)
	return Vector3((column - (in_row - 1) * 0.5) * spacing, 0, row * spacing)

func spawn_garrisons(centered := true) -> void:
	var posts := {}
	for group in params.garrisons:
		var post: String = group.get("post", "")
		var escort_for: String = group.get("escort_for", "")
		if not post.is_empty() and not posts.has(post):
			posts[post] = []
		if not escort_for.is_empty() and not posts.has(escort_for):
			posts[escort_for] = []
		for n in int(group.count):
			var columns := int(group.count) if centered or group.has("outpost") else -1
			var position := terrain.vec(group.anchor) + formation_offset(n, columns)
			var guard: Soldier = spawn(group.kind, 1, position, group.zone, group.get("victory_eligible", true))
			guard.reserve = group.get("reserve", false)
			guard.outpost = group.get("outpost", "")
			if not post.is_empty():
				posts[post].append(guard)
			if not escort_for.is_empty():
				guard.escort_archers = posts[escort_for]
			if group.get("hold_ramp", false):
				guard.hold_ramp()

func zone_point(id: String) -> Vector3:
	for z in params.map.zones:
		if z.id == id:
			return terrain.vec(z.center)
	return Vector3.ZERO

func can_deploy(pos: Vector3, kind: String = "ghost") -> bool:
	return outcome == Outcome.ACTIVE and not finished and terrain.can_deploy_at(pos, kind)

func deploy(pos: Vector3, kind: String = "ghost", route_hint: String = "", focus: bool = true) -> bool:
	if not phase_b.available(kind):
		return false
	var cost := phase_b.cost(kind)
	if not can_deploy(pos, kind) or fire < cost:
		return false
	var before := fire
	fire -= cost
	fire_spent += cost
	resource_event(before, "deployment")
	var u = spawn(kind, 0, pos, terrain.zone_at(pos), false, float(params.units[kind].entrance_seconds))
	effect("entrance", u.nav_pos, u.nav_pos, 0.24, kind)
	u.focus_archers = focus
	u.route = route_hint if valid_route(u, route_hint) else choose_route(u, false)
	if not terrain.lighthouse and phase_b.cliff_shortcut(u):
		u.route = "cliff"
	u.initial_route = u.route
	if phase_b.analysis: phase_b.deployed(u, cost)
	if waves.is_empty() or time - last_deploy > float(params.economy.wave_gap_seconds):
		waves.append({"start": snappedf(time, 0.001), "end": 0.0, "count": 0, "fire": 0.0, "routes": {"main": 0, "side": 0, "cave": 0}})
	waves[-1].count += 1
	waves[-1].fire += cost
	waves[-1].routes[u.route] = waves[-1].routes.get(u.route, 0) + 1
	waves[-1].end = snappedf(time, 0.001)
	last_deploy = time
	return true

func rally(pos: Vector3) -> bool:
	var cost := float(params.economy.rally_cost)
	if outcome != Outcome.ACTIVE or finished or fire < cost or not terrain.is_walkable_at(pos):
		return false
	var before := fire
	fire -= cost
	fire_spent += cost
	resource_event(before, "rally")
	rally_pos = pos
	rally_serial += 1
	rally_until = time + float(params.economy.rally_seconds)
	refresh_rally_members()
	rally_events.append({"time": snappedf(time, 0.001), "point": [snappedf(pos.x, 0.01), snappedf(pos.z, 0.01)], "cost": cost, "radius": params.economy.rally_radius, "until": rally_until, "units": rally_members.duplicate()})
	return true

func cast_spell(pos: Vector3) -> bool:
	var name: String = params.spell.active
	var cfg: Dictionary = params.spell[name]
	var cost := float(cfg.cost)
	if outcome != Outcome.ACTIVE or finished or spell_uses >= int(params.spell.charges) or fire < cost or not terrain.is_walkable_at(pos):
		return false
	var before := fire
	fire -= cost
	fire_spent += cost
	spell_uses += 1
	resource_event(before, name)
	var faction := 0 if name == "frenzy" else 1
	var affected: Array = []
	var until := time + float(cfg.seconds)
	for u in sides[faction].units:
		if u.targetable() and u.distance_to(pos) <= float(cfg.radius):
			if faction == 0:
				u.frenzy_until = until
			else:
				u.weakness_until = until
			affected.append(u.id)
	spell_casts.append({"spell": name, "time": time, "until": until, "point": [pos.x, pos.z], "units": affected, "cost": cost})
	effect(name, pos, pos, 0.65)
	return true

func effect(kind: String, from: Vector3, to: Vector3, seconds: float, unit_kind := "") -> void:
	next_effect_id += 1
	effects.append({"id": next_effect_id, "kind": kind, "from": from, "to": to, "start": time, "end": time + seconds, "unit_kind": unit_kind})

func refresh_rally_members() -> void:
	rally_members.clear()
	if rally_until <= time or outcome != Outcome.ACTIVE:
		return
	for u in sides[0].units:
		if u.alive and u.cave_until < 0 and u.entrance_until < 0 and u.rally_received != rally_serial and ((u.rallying and u.rally_order == rally_serial) or u.distance_to(rally_pos) <= float(params.economy.rally_radius)):
			rally_members.append(u.id)

func valid_route(u, route: String) -> bool:
	if route == "cliff":
		return phase_b.can_climb(u)
	if route.begins_with("breach:"):
		return phase_b.enabled and phase_b.structure_rects.has(route.trim_prefix("breach:"))
	return params.map.routes.has(route) and (route != "cave" or phase_b.can_cave(u))

func try_cave(u) -> bool:
	if not phase_b.can_cave(u) or not u.alive or u.cave_until >= 0 or not terrain.is_walkable_at(u.nav_pos):
		return false
	var here: int = terrain.index(terrain.tile(u.nav_pos))
	if here not in [terrain.cave_a, terrain.cave_b]:
		u.cave_queued_at = -1.0
		return false
	var other: int = terrain.cave_b if here == terrain.cave_a else terrain.cave_a
	if terrain.field(u.slot, true, false, phase_b.can_climb(u)).next[here] != other:
		u.cave_queued_at = -1.0
		return false
	return queue_cave(u, terrain.point(here), terrain.point(other))

func queue_cave(u, entry: Vector3, exit: Vector3) -> bool:
	if u.distance_to(entry) > float(params.map.cave_entry_radius):
		u.cave_queued_at = -1.0
		return false
	if u.cave_queued_at < 0:
		u.cave_queued_at = time
	u.waiting_for_passage = true
	var count := 0
	for other in units:
		if not other.alive or other == u:
			continue
		if other.cave_until >= 0 and other.transit_kind == "cave":
			count += 1
		elif other.cave_queued_at >= 0 and (other.cave_queued_at < u.cave_queued_at or (other.cave_queued_at == u.cave_queued_at and other.id < u.id)):
			return false
	if count >= int(params.map.cave_capacity):
		return false
	u.cave_queued_at = -1.0
	u.waiting_for_passage = false
	phase_b.start_transit(u, exit, float(params.map.cave_travel_seconds), "cave")
	return true

func finish_transit(u) -> bool:
	var exit: Vector3 = u.cave_exit
	if not terrain.is_walkable_at(exit):
		return false
	var positions: Array[Vector3] = [exit]
	for direction in Map.DIRS:
		positions.append(exit + Vector3(direction.x, 0, direction.y) * 0.45)
	for p in positions:
		if not terrain.line_clear(exit, p):
			continue
		var clear := true
		for side in 2:
			for other in fine_spatial.query(p, 1, side, false):
				if other != u and other.cave_until < 0 and other.distance_to(p) < u.radius + other.radius:
					clear = false
					break
		if clear:
			u.nav_pos = p
			u.nav_pos.y = terrain.height_at(p)
			u.previous_pos = u.nav_pos
			return true
	return false

func passage(route: String, offset := 0.0, origin := Vector3.INF) -> Array[Vector3]:
	if route == "cave":
		return [terrain.vec(params.map.cave_a), terrain.vec(params.map.cave_b)]
	var rect: Array = params.map.gate_rect if route == "main" else params.map.weak_rect
	var across_x := int(rect[3]) > int(rect[2])
	var middle := Vector3(float(rect[0]) + float(rect[2]) * 0.5, 0, float(rect[1]) + float(rect[3]) * 0.5)
	var lane := Vector3.FORWARD if across_x else Vector3.RIGHT
	var max_offset := (float(rect[3] if across_x else rect[2]) - 1.0) * 0.5
	var inside := Vector3.RIGHT if across_x else Vector3.FORWARD
	if (zone_point("keep") - middle).dot(inside) < 0.0:
		inside = -inside
	var half_depth := (float(rect[2] if across_x else rect[3]) + 1.0) * 0.5
	if origin.is_finite():
		var along := (origin - middle).dot(lane)
		offset = snappedf(along + max_offset, 1.0) - max_offset
	middle += lane * clampf(offset, -max_offset, max_offset)
	return [terrain.nearest(middle - inside * half_depth), terrain.nearest(middle + inside * half_depth)]

func choose_route(u, congestion_change: bool) -> String:
	if terrain.lighthouse:
		var area := terrain.zone_at(u.nav_pos)
		if (area == "reef" or area in ["eastpost", "oil"]) and phase_b.can_cave(u):
			return "cave"
		return "cove" if area in ["reef", "cove"] else "main"
	var best: String = u.route if valid_route(u, u.route) else ""
	var best_distance := float(params.map.flow_infinity)
	for route in params.map.routes:
		if not valid_route(u, route) or (congestion_change and route == u.route):
			continue
		var entrance: Vector3 = passage(route)[0]
		var distance: float = terrain.distance(u.nav_pos, entrance, false, false, u.can_climb)
		if distance >= best_distance:
			continue
		if congestion_change and nearby_count(entrance, 1.0, u.faction) > 1:
			continue
		best_distance = distance
		best = route
	return best

func ghost_order(u: Soldier) -> void:
	if u.cave_until >= 0:
		return
	u.rallying = false
	u.route_front = false
	if retreat_started:
		u.objective = ""
		u.cave_queued_at = -1.0
		u.slot = u.enemy.nav_pos if u.can_see_enemy(u.enemy) else terrain.vec(params.map.port)
		return
	if rally_until > time and u.rally_received != rally_serial and rally_members.has(u.id):
		if u.distance_to(rally_pos) <= maxf(float(params.map.path_arrival_radius), u.radius * 2.0) and terrain.line_clear(u.nav_pos, rally_pos):
			u.rally_received = rally_serial
		elif terrain.distance(u.nav_pos, rally_pos, phase_b.can_cave(u), false, phase_b.can_climb(u)) < float(params.map.flow_infinity):
			u.rallying = true
			u.cancel_windup()
			u.rally_order = rally_serial
			u.slot = rally_pos
			u.objective = "rally"
			u.brain.ready.set_true()
			try_cave(u)
			return
	if terrain.lighthouse:
		lighthouse_order(u)
		return
	if not valid_route(u, u.route):
		u.route = choose_route(u, false)
		u.stage = 0
	var inside := terrain.inside_city(u.nav_pos)
	var approaching_tunnel: bool = params.map.has("keep_passage") and u.route == "cave" and not inside
	if not approaching_tunnel and phase_b.special_order(u):
		u.cave_queued_at = -1.0
		return
	if not params.map.routes.has(u.route):
		u.route = choose_route(u, false)
		u.stage = 0
		if not params.map.routes.has(u.route):
			u.slot = zone_point("keep")
			return
	var route: Array = params.map.routes[u.route]
	if route.size() == 1 and u.route != "cave":
		# Explicit point orders have no intermediate passage.
		u.slot = terrain.vec(route[0])
		u.objective = "flag"
		u.cave_queued_at = -1.0
		return
	var revision := terrain.topology_events.size()
	update_route_plan(u, revision)
	if u.stage >= 2 or (inside and (u.route == "cave" or not terrain.in_rect(u.nav_pos,
			params.map.gate_rect if u.route == "main" else params.map.weak_rect))):
		u.stage = 2
		u.cave_queued_at = -1.0
		u.objective = "flag"
		u.slot = u.route_destination
		u.route_front = true
		return
	if reroute_congestion(u):
		# Compute the new entrance in the same simulation step.
		u.stage = 0
		update_route_plan(u, revision)
	var gate := u.route == "main"
	if u.passage_wait_until > time and u.passage_wait_revision == revision:
		u.objective = "waiting"
		u.slot = u.passage_wait
		return
	if u.route == "cave":
		u.slot = u.route_entrance
		u.objective = "cave"
		u.route_front = true
		queue_cave(u, u.route_entrance, u.route_exit)
		return
	u.cave_queued_at = -1.0
	var open := terrain.gate_open if gate else terrain.weak_broken
	u.objective = "flag" if open else ("gate" if gate else "weak")
	var rect: Array = params.map.gate_rect if gate else params.map.weak_rect
	if open and not director.city_response and (u.stage == 1 or u.distance_to(u.route_entrance) <= u.arrival_radius or terrain.in_rect(u.nav_pos, rect)):
		u.stage = 1
		u.slot = u.route_exit
	elif open and director.city_response and cross_opening(u, rect, u.route_entrance, u.route_exit):
		u.stage = 1
	else:
		u.stage = 0
		u.slot = u.route_entrance if open else structure_stand(u.route_entrance, u.route_exit)
		u.route_front = true

func lighthouse_order(u: Soldier) -> void:
	if not terrain.is_land_at(u.nav_pos):
		u.slot = terrain.water_landing_step(u.nav_pos)
		u.objective = "land"
		return
	if u.objective == "land":
		u.route = choose_route(u, false)
		u.initial_route = u.route
	u.objective = "flag"
	u.slot = lighthouse_keep
	if u.route == "cave":
		if u.stage < 2 and terrain.height_at(u.nav_pos) < terrain.base_height + terrain.level_height * 2.0:
			u.slot = terrain.cave_start
			u.objective = "cave"
			queue_cave(u, terrain.cave_start, terrain.cave_end)
			return
		u.cave_queued_at = -1.0
		if u.stage < 3 and terrain.zone_at(u.nav_pos) != "keep":
			if beam_fade_started < 0.0:
				u.slot = lighthouse_oil
				return
		u.stage = 3
		u.slot = terrain.vec(params.map.routes.cave[-1])
		return
	u.cave_queued_at = -1.0
	if terrain.gate_broken or terrain.zone_at(u.nav_pos) == "keep":
		u.route_front = true
		return
	if u.planned_route != u.route:
		var opening := passage("main", u.lateral_offset, u.nav_pos)
		u.route_entrance = structure_stand(opening[0], opening[1])
		u.planned_route = u.route
	u.slot = u.route_entrance
	u.objective = "gate"
	u.route_front = true

func structure_stand(entry: Vector3, exit: Vector3) -> Vector3:
	return entry.move_toward(exit, 0.46)

func cross_opening(u: Soldier, rect: Array, entry: Vector3, exit: Vector3) -> bool:
	var inward := Vector3(exit.x - entry.x, 0.0, exit.z - entry.z).normalized()
	if inward == Vector3.ZERO:
		return false
	var across_x := absf(inward.x) > absf(inward.z)
	var margin := u.radius + 0.025
	var lane := clampf(u.nav_pos.z, rect[1] + margin, rect[1] + rect[3] - margin) if across_x else (
		clampf(u.nav_pos.x, rect[0] + margin, rect[0] + rect[2] - margin))
	var aim := exit - inward * 0.34
	if across_x:
		aim.z = lane
	else:
		aim.x = lane
	if (u.nav_pos - entry).dot(inward) >= -1.0 and terrain.line_clear(u.nav_pos, aim):
		u.crossing_passage = true
		u.slot = aim
		return true
	return false

func update_route_plan(u: Soldier, revision: int) -> void:
	if u.planned_route == u.route and u.planned_revision == revision:
		return
	var open := terrain.gate_open if u.route == "main" else terrain.weak_broken
	# Keep the approach lane across a topology change. Nearby units then use
	# their current lateral position, rather than converging on new offsets.
	var prior := u.nav_pos
	if open:
		if u.planned_revision >= 0 and u.planned_route == u.route:
			prior = u.route_entrance
		elif not director.city_response:
			prior = Vector3.INF
	var entry := passage(u.route, u.lateral_offset, prior)
	u.planned_route = u.route
	u.planned_revision = revision
	u.route_entrance = entry[0]
	u.route_exit = entry[1]
	var route: Array = params.map.routes[u.route]
	var destination: Vector3 = zone_point("keep") if params.map.has("keep_passage") or route.is_empty() else terrain.nearest(terrain.vec(route[-1]))
	var forward := destination - entry[0]
	forward.y = 0.0
	forward = forward.normalized()
	var frontage := destination + Vector3(-forward.z, 0, forward.x) * u.lateral_offset
	u.route_destination = frontage if terrain.line_clear(destination, frontage) else destination

func reroute_congestion(u: Soldier) -> bool:
	var cfg: Dictionary = params.targeting
	if time < u.next_target:
		return false
	u.next_target = time + float(cfg.think_seconds)
	if u.movement_since < 0.0 or time - u.movement_since < float(cfg.reroute_after_seconds) or time < u.reroute_at:
		return false
	var pathing: Dictionary = params.pathing
	if u.distance_to(u.route_entrance) > float(pathing.spread_taper_far):
		return false
	if u.reroutes < int(cfg.max_reroutes):
		var alternative := choose_route(u, true)
		if alternative != u.route:
			# A diversion must be able to peel away from the queue. Reversing into
			# a follower in a one-file lane can leave both units waiting forever.
			var passage_direction := (u.route_exit - u.route_entrance).slide(Vector3.UP).normalized()
			if u.route != "cave" and (u.route_entrance - u.nav_pos).dot(passage_direction) <= float(pathing.spread_taper_near):
				return false
			var previous_direction := u.walk_dir
			var previous_blocker := u.queue_blocker
			var previous_slot := u.slot
			u.slot = passage(alternative)[0]
			u.walk_dir = terrain.direction(u.nav_pos, u.slot, false, false, u.can_climb)
			var blocked := fine_spatial.blocks_movement(u, terrain, float(combat.contact_slack) + u.radius)
			u.walk_dir = previous_direction
			u.queue_blocker = previous_blocker
			u.slot = previous_slot
			if blocked:
				return false
		if alternative != u.route and u.change_behavior():
			u.route = alternative
			if phase_b.analysis: phase_b.choice(u, "reroute")
			u.reroutes += 1
			reroutes += 1
			u.reroute_at = time + float(cfg.reroute_cooldown_seconds)
			u.cave_queued_at = -1.0
			u.recovery_until = -1.0
			u.movement_since = -1.0
			u.passage_wait_until = -1.0
			return true
	var enter := passage(u.route)
	var approach := enter[0]
	var heading := enter[1] - approach
	if u.route == "cave" and u.distance_to(approach) > u.arrival_radius:
		heading = approach - u.nav_pos
	heading.y = 0.0
	heading = heading.normalized()
	var flank := Vector3(-heading.z, 0, heading.x) * (1.0 if u.lateral_offset >= 0.0 else -1.0)
	var spread := float(pathing.waiting_offset) + absf(u.lateral_offset)
	for side in [flank, -flank]:
		var wait: Vector3 = approach - heading * float(pathing.waiting_backoff) + side * spread
		if terrain.line_clear(u.nav_pos, wait) and fine_spatial.enemy_path_clear(u, wait):
			u.passage_wait = wait
			u.passage_wait_until = time + float(cfg.reroute_cooldown_seconds)
			u.passage_wait_revision = terrain.topology_events.size()
			u.reroute_at = u.passage_wait_until
			u.cave_queued_at = -1.0
			u.movement_since = -1.0
			break
	return false

func approach_structure(u, rect: Array) -> Dictionary:
	var best := float(params.map.flow_infinity)
	var approach := {}
	var position: Vector3 = u.nav_pos
	for cell in terrain.rect_cells(rect):
		for dir in Map.DIRS:
			var p: Vector3 = terrain.vec([cell.x + dir.x, cell.y + dir.y])
			if not terrain.is_walkable_at(p) or terrain.in_rect(p, rect):
				continue
			var lower_bound: float = u.distance_to(p)
			if lower_bound >= best:
				continue
			var distance: float = terrain.distance(position, p, false, u.kind == "cavalry")
			if distance < best:
				best = distance
				var depth := int(rect[2] if dir.x != 0 else rect[3])
				var through: Vector2i = cell - dir * depth
				approach = {"pos": p, "through": terrain.vec([through.x, through.y]), "distance": distance}
	return approach

func should_queue(u: Soldier) -> bool:
	return fine_spatial.blocks_movement(u, terrain, float(combat.contact_slack))

func breach_yield(u: Soldier, direction: Vector3, dt: float) -> Vector3:
	if u.breach_heading != Vector3.ZERO or u.speed <= 0:
		return direction
	return fine_spatial.yield_to_breach(u, terrain, direction, u.speed * u.move_scale() * dt,
		float(combat.breach_lane_length), float(combat.breach_lane_margin))

func overtake(u: Soldier, dt: float) -> Vector3:
	var stride := u.speed * u.move_scale() * dt
	var mounted := u.kind == "cavalry" and not u.retreating
	if stride <= 0 or u.retreating or u.charge_target != null:
		u.pass_blocker = -1
		u.blocked_seconds = 0
		return Vector3.ZERO
	if u.pass_blocker >= 0:
		var friend: Soldier = units[u.pass_blocker]
		var offset := friend.nav_pos - u.nav_pos
		offset.y = 0
		var clearance := u.radius + friend.radius + float(combat.overtake_clearance)
		if time < u.pass_until and u.walk_dir.dot(u.pass_heading) > 0 and friend.targetable() and offset.dot(u.pass_heading) > -clearance:
			var side_remaining := clearance + offset.dot(u.pass_side)
			var direction := u.pass_side if side_remaining > float(combat.contact_slack) else u.pass_heading
			if direction == u.pass_side:
				direction *= minf(1.0, side_remaining / stride)
			if terrain.line_clear(u.nav_pos, u.nav_pos + direction * stride, mounted):
				return direction
		u.pass_blocker = -1
		u.blocked_seconds = 0
		return Vector3.ZERO
	var candidate := u.queue_blocker if u.queued_behind else u.overtake_candidate
	var friend: Soldier = units[candidate]
	var ahead := u.walk_dir.normalized()
	if not friend.targetable() or friend.speed <= 0 or friend.order_dir.dot(ahead) <= 0 or u.speed * u.move_scale() - friend.speed * friend.move_scale() < float(combat.overtake_min_speed_gap):
		u.blocked_seconds = 0
		return Vector3.ZERO
	var offset := friend.nav_pos - u.nav_pos
	offset.y = 0
	var along := offset.dot(ahead)
	var side := Vector3(-ahead.z, 0, ahead.x)
	var reach := u.radius + friend.radius
	# 慢兵每前进一步会暂时松开排队判定；仍在同一人身后时保留计时。
	if not u.queued_behind and (along <= 0 or along > reach + float(combat.overtake_follow_margin)
			or absf(offset.dot(side)) >= reach or not terrain.line_clear(u.nav_pos, friend.nav_pos)):
		u.blocked_seconds = 0
		return Vector3.ZERO
	u.blocked_seconds = u.blocked_seconds + dt if u.overtake_candidate == candidate else dt
	u.overtake_candidate = candidate
	if not (u.crossing_passage and friend.crossing_passage) and u.blocked_seconds + 0.000001 < float(combat.overtake_wait_seconds):
		return Vector3.ZERO
	if offset.dot(side) > 0:
		side = -side
	var clearance := reach + float(combat.overtake_clearance)
	for sign in [1.0, -1.0]:
		var lateral := side * float(sign)
		var around := u.nav_pos + lateral * (clearance + offset.dot(lateral))
		var past := around + ahead * (along + clearance)
		if terrain.line_clear(u.nav_pos, around, mounted) and terrain.line_clear(around, past, mounted) and fine_spatial.enemy_path_clear(u, around) and fine_spatial.enemy_path_clear(u, past, around):
			u.pass_blocker = friend.id
			u.pass_until = time + float(combat.overtake_timeout_seconds)
			u.pass_heading = ahead
			u.pass_side = lateral
			return lateral * minf(1.0, (clearance + offset.dot(lateral)) / stride)
	# 下一次重新评估通道，避免每个模拟步都重复探测。
	u.blocked_seconds = 0
	return Vector3.ZERO

func retreat_direction(u, shortest: Vector3) -> Vector3:
	var attackers: Array = nearby(u.nav_pos, float(params.combat.chase_radius), 0)
	if attackers.is_empty():
		return shortest
	var f: Dictionary = terrain.field(u.slot, phase_b.enabled and phase_b.can_cave(u))
	var here: int = terrain.index(terrain.tile(u.nav_pos))
	var next: int = f.next[here]
	if next < 0 or next not in terrain.adjacency[here]:
		return shortest
	var best := next
	var clearance := -1.0
	for edge in terrain.neighbors(here, false):
		var cell: int = edge[0]
		if f.dist[cell] != f.dist[next]:
			continue
		var p: Vector3 = terrain.point(cell)
		var gap := INF
		for enemy in attackers:
			gap = minf(gap, enemy.distance_to(p))
		if gap > clearance or (gap == clearance and cell == next):
			best = cell
			clearance = gap
	var direction: Vector3 = terrain.point(best) - u.nav_pos
	direction.y = 0
	return direction.limit_length(1.0) if best != next else shortest

func rebuild_spatial() -> void:
	fine_spatial.rebuild(units, float(combat.get("near_cell_size", 1.0)), float(combat.spatial_cell_size))
	spatial_stale = false

func nearby(p: Vector3, radius: float, faction: int) -> Array:
	if spatial_stale:
		rebuild_spatial()
	if fine_spatial.counts[faction] == 0:
		return []
	var size := fine_spatial.coarse_size
	if radius < size:
		return fine_spatial.query(p, radius, faction)
	var out: Array = []
	var bins := fine_spatial.coarse_bins
	var radius_sq := radius * radius
	for z in range(floori((p.z - radius) / size), floori((p.z + radius) / size) + 1):
		for x in range(floori((p.x - radius) / size), floori((p.x + radius) / size) + 1):
			for u: Soldier in bins.get(Vector3i(x, faction, z), NO_UNITS):
				var q := u.nav_pos
				if u.targetable() and Vector2(q.x - p.x, q.z - p.z).length_squared() <= radius_sq:
					out.append(u)
	return out

func nearby_count(p: Vector3, radius: float, faction: int) -> int:
	if spatial_stale:
		rebuild_spatial()
	if fine_spatial.counts[faction] == 0:
		return 0
	if radius < fine_spatial.coarse_size:
		return fine_spatial.count(p, radius, faction)
	return nearby(p, radius, faction).size()

func nearest_enemy(u: Soldier, radius: float = -1, incumbent: Soldier = null, needs_slot := false) -> Soldier:
	if spatial_stale:
		rebuild_spatial()
	var faction := 1 - u.faction
	if fine_spatial.counts[faction] == 0:
		return null
	var best := incumbent
	var best_distance := u.distance_to(best.nav_pos) if best != null else INF
	var best_rank := u.preferences.size()
	var defender := u.faction == 1
	var best_score := u.defender_target_score(best, best_distance) if defender and best != null else -INF
	var switch_score := best_score * float(params.targeting.defender_switch_ratio) if best_score > -INF else -INF
	if best != null and not defender:
		best_rank = u.target_rank(best, best_distance)
	var p := u.nav_pos
	var size := fine_spatial.coarse_size
	var search := u.sense_range if radius < 0.0 else minf(radius, u.sense_range)
	if defender and (u.marching or u.order_dist_to_anchor(p) > float(combat.defender_leash)):
		search = minf(search, float(combat.defender_leash))
	var radius_sq := search * search
	var low := Vector2i(floori((p.x - search) / size), floori((p.z - search) / size)).max(fine_spatial.coarse_min[faction])
	var high := Vector2i(floori((p.x + search) / size), floori((p.z + search) / size)).min(fine_spatial.coarse_max[faction])
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for enemy: Soldier in fine_spatial.coarse_bins.get(Vector3i(x, faction, z), NO_UNITS):
				var q := enemy.nav_pos
				var distance_sq := Vector2(q.x - p.x, q.z - p.z).length_squared()
				if distance_sq > radius_sq:
					continue
				var distance := sqrt(distance_sq)
				if defender:
					if enemy == incumbent or not enemy.targetable() or not u.can_engage(enemy, distance):
						continue
					var score := u.defender_target_score(enemy, distance)
					if score < switch_score or score < best_score or (score == best_score and best != null and enemy.id >= best.id):
						continue
					if u.can_track_enemy(enemy, distance):
						best_score = score
						best = enemy
					continue
				var rank := u.target_rank(enemy, distance)
				if rank > best_rank or (rank == best_rank and (distance > best_distance
						or (distance == best_distance and best != null and enemy.id >= best.id))):
					continue
				if needs_slot and (enemy.melee_slots.size() >= int(melee_spacing.attackers_per_target)
						or find_melee_slot(u, enemy) < 0):
					continue
				if u.can_track_enemy(enemy, distance):
					best = enemy
					best_rank = rank
					best_distance = distance
					if rank == 0:
						radius_sq = distance_sq
	return best

func release_melee_slot(u: Soldier) -> void:
	if u.melee_target_id >= 0:
		var target: Soldier = units[u.melee_target_id]
		target.melee_slots.erase(u.melee_slot_index)
		u.melee_target_id = -1
		u.melee_slot_index = -1


func update_melee_slot(u: Soldier) -> void:
	u.melee_spreading = false
	var target: Soldier = u.enemy
	var distance := float(melee_spacing.engage_distance)
	if not u.targetable() or u.retreating or u.ranged or u.kind == "pike" or u.rallying or u.waiting_for_passage \
			or u.crossing_passage or u.structure_attack or u.enemy_dist > distance or target == null \
			or (u.kind == "giant" and u.objective == u.breach_target and not u.breach_target.is_empty()) \
			or (u.faction == 1 and not director.city_response and not u.marching and u.enemy_dist > u.chase_radius):
		release_melee_slot(u)
		return
	u.melee_spreading = true
	if u.melee_target_id == target.id:
		var aim := melee_slot_position(u, target, u.melee_slot_index)
		if terrain.is_walkable_at(aim) and terrain.line_clear(target.nav_pos, aim):
			return
	release_melee_slot(u)
	if time + 0.000001 < u.next_melee_slot:
		return
	u.next_melee_slot = time + float(melee_spacing.slot_retry_seconds)
	var slot_index := find_melee_slot(u, target)
	if slot_index < 0 and u.faction == 0 and not (u.brain.attack.active or u.brain.parry.active or u.brain.clash.active):
		var other := nearest_enemy(u, distance, null, true)
		if other != null and other != target:
			target = other
			slot_index = find_melee_slot(u, target)
			u.set_enemy(target)
			u.update_enemy_geometry()
	if slot_index >= 0:
		target.melee_slots[slot_index] = u.id
		u.melee_target_id = target.id
		u.melee_slot_index = slot_index


func melee_slot_position(u: Soldier, opponent: Soldier, index: int) -> Vector3:
	return opponent.nav_pos + MELEE_DIRECTIONS[index] * (u.melee_reach(opponent) * float(melee_spacing.slot_reach_fraction))


func find_melee_slot(u: Soldier, opponent: Soldier) -> int:
	if opponent.melee_slots.size() >= int(melee_spacing.attackers_per_target):
		return -1
	var incoming := Vector3(u.nav_pos.x - opponent.nav_pos.x, 0, u.nav_pos.z - opponent.nav_pos.z).normalized()
	var best := -1
	var best_score := -INF
	# Try the open side nearest the incoming unit first. Break exact ties
	# alternately so a centered column fills both sides in stable ID order.
	for offset in MELEE_DIRECTIONS.size():
		var i := offset if u.lateral_offset >= 0.0 else posmod(-offset, MELEE_DIRECTIONS.size())
		if opponent.melee_slots.has(i):
			continue
		var score := incoming.dot(MELEE_DIRECTIONS[i])
		if score <= best_score:
			continue
		var aim := melee_slot_position(u, opponent, i)
		if not terrain.is_walkable_at(aim) or not terrain.line_clear(opponent.nav_pos, aim):
			continue
		if u.faction == 1 and not director.city_response and not u.marching \
				and u.order_dist_to_anchor(aim) > float(combat.defender_leash):
			continue
		best = i
		best_score = score
	return best


func melee_slot_direction(u: Soldier) -> Vector3:
	if u.melee_target_id != u.enemy.id:
		# A temporarily full target can be bypassed from either side while
		# the next assignment searches for a free opponent.
		var side := Vector3(-u.enemy_dir.z, 0, u.enemy_dir.x) * signf(u.lateral_offset)
		return terrain.direction(u.nav_pos, u.nav_pos + (u.enemy_dir + side) * 1.2)
	var heading: Vector3 = MELEE_DIRECTIONS[u.melee_slot_index]
	var aim := melee_slot_position(u, u.enemy, u.melee_slot_index)
	var spread := smoothstep(0.85, float(melee_spacing.engage_distance), u.enemy_dist)
	var mounted := u.kind == "cavalry"
	# Widen the arrival lanes across the approach, keeping their forward
	# component pointed at the enemy rather than stopping outside reach.
	var across := heading - u.enemy_dir * heading.dot(u.enemy_dir)
	var ahead := aim + across * (float(melee_spacing.approach_width) * spread)
	if u.enemy_dist < u.melee_reach(u.enemy) * 1.7:
		# A nearby target can be hit before the flank is fully reached.
		# Retain the slot direction but avoid orbiting just outside weapon range.
		ahead = aim.lerp(u.enemy.nav_pos, 0.45)
	if not terrain.line_clear(u.nav_pos, ahead, mounted):
		ahead = aim
	var direction := Vector3(ahead.x - u.nav_pos.x, 0, ahead.z - u.nav_pos.z)
	if direction.length_squared() < 0.03 * 0.03:
		return Vector3.ZERO
	var stride := maxf(0.001, u.speed * float(params.simulation.step) * u.move_scale())
	if terrain.line_clear(u.nav_pos, ahead, mounted):
		return direction.limit_length(stride) / stride
	return terrain.direction(u.nav_pos, aim, false, mounted, u.can_climb).normalized()


func separation(u: Soldier) -> Vector3:
	var radius := float(combat.separation_radius)
	var slack := float(combat.contact_slack)
	var strength := float(combat.separation_strength)
	var max_speed := float(combat.max_separation_speed)
	if radius < fine_spatial.coarse_size:
		return fine_spatial.separate(u, terrain, radius, slack, strength).limit_length(max_speed)
	var v := Vector3.ZERO
	var p := u.nav_pos
	for faction in 2:
		for other: Soldier in nearby(p, radius, faction):
			if other == u:
				continue
			var q := other.nav_pos
			var delta := p - q
			delta.y = 0
			var d := delta.length()
			var desired := u.radius + other.radius + slack
			if d < desired and (terrain.level_height <= 0 or terrain.line_clear(p, q)):
				v += Spatial.contact_force(u, other, delta, d, desired, strength)
	return v.limit_length(max_speed)

func attack_structures(dt: float) -> void:
	if phase_b.enabled:
		phase_b.attack_structures(dt)
		return
	var attackers := {"gate": 0, "weak": 0}
	for u in sides[0].units:
		if not u.targetable() or time < maxf(maxf(u.stun_until, u.stagger_until), u.rise_until) or u.enemy_dist < float(params.combat.chase_radius):
			continue
		if attackers.has(u.objective) and phase_b.at_structure(u):
			attackers[u.objective] += 1
	for kind in attackers:
		var count: int = attackers[kind]
		if count < (int(params.structures.weak_min_attackers) if kind == "weak" else 1):
			continue
		var work: Dictionary = structure_work[kind]
		if work.started_at < 0:
			work.started_at = maxf(0, time - dt)
		work.active_seconds += dt
		work.attacker_seconds += count * dt
		if phase_b.analysis:
			var actual := minf(maxf(0, gate_hp if kind == "gate" else weak_hp), count * float(params.structures.damage_per_second) * dt)
			phase_b.stats("ghost").structure_damage += actual
		if kind == "gate": gate_hp -= count * float(params.structures.damage_per_second) * dt
		else: weak_hp -= count * float(params.structures.damage_per_second) * dt
	if gate_hp <= 0.000001 and not terrain.gate_broken:
		structure_work.gate.breached_at = time
		terrain.gate_broken = true
		terrain.gate_open = true
		terrain.change(params.map.gate_rect, true, time, "gate_breached")
	if weak_hp <= 0.000001 and not terrain.weak_broken:
		structure_work.weak.breached_at = time
		terrain.weak_broken = true
		terrain.change(params.map.weak_rect, true, time, "weak_wall_breached")

func stage_defender_at_gate(u) -> void:
	if not u.marching or terrain.gate_open or not params.structures.gate_auto_open or retreat_started:
		return
	if terrain.distance(u.nav_pos, u.slot, phase_b.enabled and phase_b.can_cave(u), u.kind == "cavalry") >= float(params.map.flow_infinity):
		if u.relief_point.is_finite():
			var opening := passage("main", 0.0, u.nav_pos)
			u.slot = opening[1] if terrain.inside_city(u.nav_pos) else opening[0]
		else:
			u.slot = approach_structure(u, params.map.gate_rect).get("pos", u.slot)

func update_gate() -> void:
	if retreat_started or terrain.gate_broken or not params.structures.gate_auto_open:
		return
	var gate: Array = params.map.gate_rect
	var center := Vector3(float(gate[0]) + float(gate[2]) * 0.5, 0, float(gate[1]) + float(gate[3]) * 0.5)
	var want := false
	for u in nearby(center, float(params.director.gate_trigger_radius), 1):
		if u.marching:
			want = true
	var safe := nearby(center, float(params.structures.gate_safe_radius), 0).all(func(u): return not phase_b.visible(u))
	if want and safe:
		gate_close_at = time + float(params.structures.gate_open_seconds)
		if not terrain.gate_open:
			terrain.gate_open = true
			terrain.change(params.map.gate_rect, true, time, "defender_opened_gate")
	if terrain.gate_open and time >= gate_close_at:
		var in_gate := false
		for u in units:
			if u.alive and u.entrance_until < 0.0 and terrain.in_rect(u.nav_pos, params.map.gate_rect):
				in_gate = true
		if not in_gate:
			terrain.gate_open = false
			terrain.change(params.map.gate_rect, false, time, "defender_closed_gate")

func update_captures(dt: float) -> void:
	if outcome != Outcome.ACTIVE:
		return
	var counts := {}
	for z in params.map.zones:
		counts[z.id] = [0, 0]
	for u in units:
		if not u.targetable():
			continue
		var zone: String = terrain.capture_zone_at(u.nav_pos)
		if counts.has(zone) and u.falling_until < 0.0:
			if u.faction == 0:
				counts[zone][0] += 1
			elif effective_defender(u):
				counts[zone][1] += 1
	for z in params.map.zones:
		var ghosts: int = counts[z.id][0]
		# 占堡可能在本循环中触发全军撤退；后续区域沿用原有效守军语义。
		var guards: int = 0 if retreat_started else counts[z.id][1]
		var state: Dictionary = zones[z.id]
		if state.owner == "defender":
			if ghosts > 0 and guards == 0:
				state.progress += dt
				if state.progress + 0.000001 >= float(params.capture.seconds):
					state.owner = "ghost"
					state.progress = 0.0
					state.captures.append(snappedf(time, 0.001))
					if terrain.lighthouse and z.id == "oil" and beam_fade_started < 0.0:
						beam_fade_started = time
					if z.id == "keep" and terrain.lighthouse:
						win("summit_capture")
						finish()
						return
					if z.id == "keep":
						win("keep_retreat")
						start_retreat()
			else:
				if state.progress > 0 and guards > 0:
					state.contested_resets.append(snappedf(time, 0.001))
				state.progress = 0.0
		else:
			if guards > 0 and ghosts == 0:
				state.retake += dt
				if state.retake + 0.000001 >= float(params.capture.defender_seconds):
					state.owner = "defender"
					state.retake = 0.0
					state.losses.append(snappedf(time, 0.001))
			else:
				state.retake = 0.0

func win(method: String) -> void:
	if outcome != Outcome.ACTIVE:
		return
	outcome = Outcome.WON
	won = true
	victory_method = method
	victory_time = time

func start_retreat() -> void:
	presentation = Presentation.RETREAT
	retreat_started = true
	retreat_at = time
	boat_depart_at = time + float(params.retreat.boat_depart_seconds)
	# 剩余守军解除战斗；打开现有城门，保证所有驻地都能跑到港口。
	if not terrain.gate_open:
		terrain.gate_open = true
		terrain.change(params.map.gate_rect, true, time, "retreat_gate_open")
	for u in sides[1].units:
		if u.alive:
			u.retreating = true
			u.dangerous = false
			u.dispatch_to = ""
			u.dispatch_at = -1
			u.marching = false
			u.enemy = null
			u.charge_target = null
			u.cancel_windup()
			u.brain.idle.set_true()
			u.dangerous = false

func update_retreat() -> void:
	var port: Vector3 = terrain.vec(params.map.port)
	for u in sides[1].units:
		if time < boat_depart_at and u.targetable() and Vector2(u.nav_pos.x - port.x, u.nav_pos.z - port.z).length() <= float(params.retreat.boarding_radius):
			u.leave_ship()
			escaped += 1
	if time >= boat_depart_at + float(params.retreat.boat_sail_seconds):
		finish()
	elif params.retreat.skip_by_default or args.has("skip_retreat"):
		retreat_skipped = true
		finish()

func on_death(u) -> void:
	if u.kind == "ghost" and not u.reassembled and terrain.is_walkable_at(u.nav_pos):
		u.bones_until = time + float(params.units.ghost.reassemble_seconds)
	casualties[u.faction] += 1
	if terrain.lighthouse and u.faction == 0:
		route_losses[u.initial_route] = route_losses.get(u.initial_route, 0) + 1
	if u.faction == 1:
		if u.kind == "archer":
			archer_deaths.append(snappedf(time, 0.001))
		if retreat_started:
			intercepted += 1
		if params.economy.kill_reward_enabled:
			var reward := float(params.economy.kill_reward)
			var before := fire
			fire_generated += reward
			fire_wasted += maxf(0, fire + reward - float(params.economy.capacity))
			fire = minf(float(params.economy.capacity), fire + reward)
			resource_event(before, "kill_reward")

func fire_arrow(archer, target) -> void:
	if retreat_started or not target.targetable():
		return
	record_contact(target, archer)
	note("archer_arrow")
	if sim_rng.randf() <= float(params.units.archer.accuracy):
		var delta: Vector3 = target.nav_pos - archer.nav_pos
		var cfg: Dictionary = params.units.archer
		target.deal_damage({"damage": float(cfg.damage), "knockback": float(cfg.knockback), "stun": float(cfg.stun), "dir": Vector3(delta.x, 0, delta.z).normalized(), "arrow": true, "source": archer})
	archer.play("shoot")
	effect("arrow", archer.nav_pos, target.nav_pos, 0.18)

func finish() -> void:
	if finished:
		return
	presentation = Presentation.COMPLETE
	finished = true
	ended_at = time
	if retreat_started:
		stranded = sides[1].units.filter(func(u): return u.alive).size()

func result() -> Dictionary:
	var captures := {}
	var losses := {}
	var resets := {}
	for id in zones:
		captures[id] = zones[id].captures
		losses[id] = zones[id].losses
		resets[id] = zones[id].contested_resets
	var early := archer_deaths.filter(func(t): return t <= float(params.strategies.early_archer_seconds)).size()
	var configs := JSON.stringify(params, "", true, true)
	var output := {"schema_version": 2, "seed": seed_value, "strategy": strategy, "params_sha256": configs.sha256_text(),
		"outcome": Outcome.keys()[outcome], "presentation": Presentation.keys()[presentation], "won": won, "victory_method": victory_method, "victory_time": snappedf(victory_time, 0.001), "ended_at": snappedf(ended_at, 0.001),
		"zone_captures": captures, "zone_losses": losses, "capture_resets": resets,
		"retreat": {"skipped": retreat_skipped, "started_at": snappedf(retreat_at, 0.001), "boat_depart_at": snappedf(boat_depart_at, 0.001), "escaped": escaped, "intercepted": intercepted, "stranded": stranded},
		"casualties": {"ghost": casualties[0], "defender": casualties[1]}, "spawned": {"ghost": spawned[0], "defender": spawned[1]},
		"waves": waves, "rallies": rally_events, "spell_casts": spell_casts, "fire_wasted": snappedf(fire_wasted, 0.001), "fire_generated": snappedf(fire_generated, 0.001), "fire_spent": snappedf(fire_spent, 0.001), "fire_remaining": snappedf(fire, 0.001),
		"structure_work": structure_work, "map_scale": map_metrics, "route_observations": route_observations, "recovery_events": recovery_events,
		"input_events": input_events, "hook_counts": hooks.counts, "hook_suppressed": hooks.suppressed,
		"zone_history": director.history, "defender_dispatches": director.dispatches, "dispatch_decisions": director.decisions, "kingdom_reinforcements_arrived": director.reinforcements_arrived,
		"congestion_events": congestion, "travel_congestion_events": travel_congestion, "congestion_per_deployed": snappedf(float(congestion) / maxf(1, spawned[0] + spawned[1]), 0.0001),
		"reroutes": reroutes, "cave_transits": cave_transits, "archer_kill_times": archer_deaths, "early_archer_kills": early,
		"topology_events": terrain.topology_events, "flow_repairs": terrain.flow_repairs, "flow_relaxed_cells": terrain.repaired_cells, "combat_events": events,
		"simulation_steps": ceili(ended_at / float(params.simulation.step))}
	if phase_b.analysis:
		output.schema_version = 3
		output.merge(phase_b.result())
	if terrain.lighthouse:
		output.lighthouse = {"beam_fade_started": beam_fade_started, "route_losses": route_losses,
			"loss_reason": loss_reason if outcome == Outcome.LOST else ""}
	return output

func note(event: String) -> void:
	events[event] = events.get(event, 0) + 1

func shake(_amount: float) -> void:
	pass

func spawn_spark(pos: Vector3) -> void:
	effect("clash", pos, pos, 0.22)

func _exit_tree() -> void:
	bolts.clear()
	entrances.clear()
	hooks.clear()
	for u in units:
		u.dispose()
	for side in sides:
		side.units.clear()
	fine_spatial.clear()
	units.clear()
	director.main = null
	phase_b.main = null
	if bot != null:
		bot.main = null
