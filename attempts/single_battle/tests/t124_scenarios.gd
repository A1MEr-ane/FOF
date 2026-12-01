extends "behavior_scenario.gd"

const Metrics := preload("../siege_metrics.gd")
const Bot := preload("../siege_bot.gd")
const MODES := ["main", "cove", "cave_oil", "mixed"]
const ROUTES := ["main", "cove", "cave"]
const SEEDS := 10
const EPS := 0.000001

var first_ramp_spell_hit := -1.0


func run_headless() -> Array:
	fixture = Assets.LIGHTHOUSE
	match label:
		"L01": check_topology()
		"L02": check_blind_spot()
		"L03": check_beam()
		"L04": check_oil()
		"L05": check_fence()
		"L06": check_return()
		"L07": check_replays()
	return failures


func advance(until: float) -> void:
	while w.time + EPS < until and not w.finished:
		w.simulate()


func pin(unit) -> void:
	unit.stun_until = INF
	unit.hp = 1000.0


func check_topology() -> void:
	make_world({}, false, true)
	var map = w.terrain
	var beach := cell(32, 57)
	var courtyard := zone_center("keep")
	check(map.width == 96 and map.depth == 80 and map.top_height == map.base_height + 3 * map.level_height,
		"地图尺寸必须为 96×80，保留四个高度层")
	check(range(map.width).all(func(x): return map.land[x] != 0) and open_sea_only(map),
		"北缘连着大陆，海面不在陆地内部形成水坑")
	var long_ramp: Array = map.ramps[5].rect
	var gate: Array = map.cfg.gate_rect
	var entry: Vector3 = map.vec(w.params.reinforcements.spawn)
	check(long_ramp[2] == 3 and long_ramp[3] >= 10 and long_ramp[3] <= 12
		and gate[0] == long_ramp[0] and gate[1] + gate[3] == long_ramp[1]
		and entry.z < 3.0 and map.is_walkable_at(entry),
		"三格宽长坡直抵木栅，北缘森林路可出增援")
	check(w.units.size() >= 50 and w.units.size() <= 60 and w.units.filter(func(u): return not u.ramp_post.is_empty()).size() == 6,
		"部署 50–60 名守军，含六名长坡枪兵")
	check(w.units.all(func(u): return map.zone_at(u.nav_pos) == u.home), "守军开始时都在各自战区")
	map.change(w.params.map.gate_rect, true, 0.0, "test_open")
	var path := Metrics.path_points(map, beach, courtyard)
	var ramps := {}
	for point: Vector3 in path:
		var ramp_id: int = map.ramp_ids[map.index(map.tile(point))]
		if ramp_id >= 0:
			ramps[ramp_id] = true
	check(not path.is_empty() and (ramps.has(0) or ramps.has(1)) and ramps.has(4) and ramps.has(5)
		and not ramps.has(2) and not ramps.has(3), "西滩到岬顶须经过西滩坡和两段之字坡")
	for from in map.land.size():
		for to in map.adjacency[from]:
			if map.levels[from] != map.levels[to] and map.ramp_ids[from] < 0 and map.ramp_ids[to] < 0:
				check(false, "只有坡道能连通普通跨层边")
				return
	check(Metrics.path_points(map, beach, zone_center("eagle")).size() > 0, "封路前鹰岩可达")
	map.change([22, 40, 2, 4], false, 0.0, "test_eagle_sealed")
	check(Metrics.path_points(map, beach, zone_center("eagle")).is_empty()
		and map.distance(beach, zone_center("eagle"), true, false, true) >= float(map.cfg.flow_infinity),
		"封住窄坡后，步兵和能走洞或攀崖的刺客都不能进鹰岩")
	var sea := cell(31, 68)
	check(w.can_deploy(sea, "ghost") and not w.can_deploy(courtyard, "ghost")
		and w.can_deploy(courtyard, "assassin"), "海面允许部署丧尸，岬顶仅允许刺客部署")
	check(w.deploy(sea, "ghost"), "海面部署被接受")
	advance(3.0)
	check(map.is_walkable_at(w.sides[0].units[0].nav_pos), "从西滩外海部署后可自行登陆")

func open_sea_only(map) -> bool:
	var seen := PackedByteArray()
	seen.resize(map.land.size())
	var shore: Array[int] = []
	for i in map.land.size():
		var edge: bool = i % map.width in [0, map.width - 1] or i / map.width == map.depth - 1
		if edge and map.land[i] == 0:
			shore.append(i)
			seen[i] = 1
	var next := 0
	while next < shore.size():
		var i := shore[next]
		next += 1
		var tile := Vector2i(i % map.width, i / map.width)
		for step: Vector2i in map.DIRS:
			var other := tile + step
			if not map.in_bounds(other):
				continue
			var index: int = map.index(other)
			if map.land[index] == 0 and seen[index] == 0:
				shore.append(index)
				seen[index] = 1
	return shore.size() + map.land.count(1) == map.land.size()


func check_blind_spot() -> void:
	make_world()
	var archer = add("archer", 1, cell(12, 42), "eagle")
	var near = add("ghost", 0, Vector3(12.5, 0, 49.0), "coast")
	var far = add("ghost", 0, Vector3(12.5, 0, 51.0), "coast")
	check(not archer.can_track_enemy(near), "离鹰岩南崖脚 1 格不能瞄准")
	check(archer.can_track_enemy(far), "离鹰岩南崖脚 3 格可以瞄准")
	near.beam_seen_until = 1.0
	check(not archer.can_track_enemy(near), "灯塔照亮仍不能打到崖脚死角")


func beam_sequence(verify_vision: bool) -> PackedFloat64Array:
	make_world()
	w.director.next_think = INF
	var target = add("assassin", 0, cell(74, 46), "cove")
	var upper = add("assassin", 0, cell(75, 29), "eastpost")
	var archer = add("archer", 1, cell(74, 34), "eastpost")
	pin(target)
	pin(upper)
	pin(archer)
	var sequence := PackedFloat64Array()
	var first := -1.0
	var last := -1.0
	var expiry := -1.0
	if verify_vision:
		check(not w.director.perceived(target) and not archer.can_track_enemy(target),
			"未照到时，潜行刺客不计威胁，且超出普通视野")
	while w.time < 12.0 - EPS:
		w.simulate()
		sequence.append(w.beam_angle)
		if target.beam_seen_until > last:
			last = target.beam_seen_until
			if first < 0 and last >= 0.0:
				first = w.time
				if verify_vision:
					check(w.director.perceived(target) and archer.can_track_enemy(target), "照到后计威胁，超出视野的弓手也能在射程内瞄准")
		if first >= 0 and expiry < 0 and w.time + EPS >= last:
			expiry = w.time
			if verify_vision:
				check(not w.director.perceived(target) and not archer.can_track_enemy(target), "离开光束一秒后目标恢复潜行")
	if verify_vision:
		check(first > 0.0 and expiry >= last and absf(expiry - last) <= float(w.params.simulation.step),
			"光束扫过后，察觉在一秒计时到期时失效")
		check(upper.beam_seen_until < 0.0, "光束不照亮 L2")
		check(sequence[0] > 0.0 and sequence[0] < sequence[1] and is_zero_approx(sequence[-1]),
			"x 向东、z 向南时转角递增，12 秒回到 0")
	dispose()
	return sequence


func check_beam() -> void:
	var first := beam_sequence(true)
	check(first == beam_sequence(false), "同种子 360 个固定步的光束角度逐项一致")


func check_oil() -> void:
	make_world()
	w.director.next_think = INF
	var thief = add("assassin", 0, zone_center("oil"), "oil")
	pin(thief)
	var capture_time := float(w.params.capture.seconds)
	advance(capture_time - float(w.params.simulation.step))
	check(w.zones.oil.owner == "defender" and is_equal_approx(w.beam_strength, 1.0), "占领计时结束前灯塔满亮")
	advance(capture_time)
	check(w.zones.oil.owner == "ghost" and is_equal_approx(w.beam_fade_started, capture_time), "实际占领油库后开始熄灯")
	thief.die(null)
	var guard = add("shield", 1, zone_center("oil"), "oil")
	pin(guard)
	advance(capture_time + 10.0)
	check(w.zones.oil.owner == "defender" and is_equal_approx(w.beam_strength, 0.5), "守军夺回后仍按原计时衰减")
	advance(capture_time + 20.0)
	check(w.beam_strength == 0.0, "占领后 20 秒强度归零")
	advance(capture_time + 35.0)
	check(w.beam_strength == 0.0, "熄灭后不会重新点亮")
	check(not w.won, "夺取油库不会结束战斗")
	var winner = add("assassin", 0, zone_center("keep"), "keep")
	pin(winner)
	advance(w.time + capture_time)
	check(w.finished and w.won and not w.retreat_started, "占领岬顶即胜利并结束战斗")


func check_fence() -> void:
	make_world()
	w.director.next_think = INF
	var map = w.terrain
	var uphill := cell(59, 21)
	var courtyard := zone_center("keep")
	check(Metrics.path_points(map, uphill, courtyard).is_empty(), "木栅关闭时，坡顶与院子断开")
	check(w.deploy(uphill, "assassin", "main"), "刺客可在木栅外的坡面部署")
	advance(24.0)
	check(map.gate_broken and w.gate_hp <= 0.0 and w.structure_work.gate.breached_at > 0.0, "持续攻击实际破坏木栅")
	check(not Metrics.path_points(map, uphill, courtyard).is_empty(), "木栅破坏后流场连通院子")


func check_return() -> void:
	make_world({}, false, true)
	var feint: Array = []
	for n in 10:
		var point := cell(72 + n % 4, 53 + n / 4)
		var ghost = add("ghost", 0, point, "cove")
		pin(ghost)
		feint.append(ghost)
	var arrived: Dictionary = {}
	while w.time < 40.0 and arrived.is_empty():
		w.simulate()
		for event: Dictionary in w.director.decisions:
			if event.event == "arrive" and event.reason == "mission_arrival" and event.from == "barracks" and event.to == "cove":
				arrived = event
				break
	check(not arrived.is_empty(), "东湾佯攻调动驻屯所预备队，预备队实际行军到达")
	if arrived.is_empty():
		return
	advance(w.time + 1.0)
	for ghost in feint:
		ghost.reassembled = true
		ghost.die(null)
	var cleared: float = w.time
	advance(cleared + 8.0)
	var returned: Dictionary = {}
	for event: Dictionary in w.director.decisions:
		if event.event == "return_home" and event.unit == arrived.unit and event.to == "barracks":
			returned = event
			break
	var elapsed: float = float(returned.get("time", -1.0)) - cleared
	check(elapsed >= 6.0 - EPS and elapsed <= 8.0 + EPS, "东湾清场 6–8 秒内向驻屯所回防")
	note("东湾清场 %.3fs，回防起步间隔 %.3fs" % [cleared, elapsed])


func check_replays() -> void:
	var mixed_breakthroughs := 0
	for mode in MODES:
		var wins := 0
		var ended := 0.0
		var fire := 0.0
		var losses := {"main": 0, "cove": 0, "cave": 0}
		var arrivals := {"main": 0, "cove": 0, "cave": 0}
		var oil := 0
		for replay_seed in range(1, SEEDS + 1):
			args.seed = replay_seed
			make_world({}, false, true)
			w.strategy = mode
			w.bot = Bot.new()
			w.bot.setup(w, mode)
			first_ramp_spell_hit = -1.0
			if mode == "mixed":
				w.hooks.subscribe("hurt", record_ramp_spell)
			advance(float(w.params.simulation.night_seconds))
			check(w.finished, "%s seed %d 必须结束" % [mode, replay_seed])
			wins += int(w.won)
			ended += w.ended_at
			fire += w.fire
			oil += int(w.beam_fade_started >= 0.0)
			for route in ROUTES:
				losses[route] += int(w.route_losses.get(route, 0))
				var arrival = w.route_observations.get(route, {}).get("first_keep_arrival")
				var arrived: bool = arrival != null
				if route == "cave":
					arrived = arrived and w.cave_transits > 0 and w.beam_fade_started >= 0.0
				arrivals[route] += int(arrived)
			var breach: float = w.structure_work.gate.breached_at
			if mode in ["main", "cove"]:
				var ground_arrival = w.route_observations.get(mode, {}).get("first_keep_arrival")
				check(w.events.get("pike_crowd_push", 0) > 0 and breach < 0.0 and ground_arrival == null,
					"%s seed %d 的纯丧尸在长坡受阻，木栅未破且未进岬顶" % [mode, replay_seed])
			if replay_seed <= 3 and mode == "cave_oil":
				var cave_arrival = w.route_observations.get("cave", {}).get("first_keep_arrival")
				check(cave_arrival != null and w.cave_transits > 0 and w.beam_fade_started >= 0.0,
					"cave_oil seed %d 穿洞并夺油后抵达岬顶" % replay_seed)
				note("cave_oil seed=%d keep=%s cave=%d oil=%.3f" % [
					replay_seed, str(cave_arrival.at) if cave_arrival != null else "-", w.cave_transits, w.beam_fade_started])
			if replay_seed <= 3 and mode == "mixed":
				var ground_arrival = w.route_observations.get("main", {}).get("first_keep_arrival")
				var cove_arrival = w.route_observations.get("cove", {}).get("first_keep_arrival")
				if ground_arrival == null or (cove_arrival != null and cove_arrival.at < ground_arrival.at):
					ground_arrival = cove_arrival
				mixed_breakthroughs += int(first_ramp_spell_hit >= 0.0 and first_ramp_spell_hit < breach
					and ground_arrival != null and breach <= float(ground_arrival.at) + 0.001)
				note("mixed seed=%d lich_hit=%.3f breach=%.3f ground_keep=%s" % [
					replay_seed, first_ramp_spell_hit, breach, str(ground_arrival.at) if ground_arrival != null else "-"])
			dispose()
		note("%s wins=%d/%d avg_seconds=%.3f avg_fire=%.3f losses(main/cove/cave)=%d/%d/%d courtyard=%d/%d/%d oil=%d" % [
			mode, wins, SEEDS, ended / SEEDS, fire / SEEDS, losses.main, losses.cove, losses.cave,
			arrivals.main, arrivals.cove, arrivals.cave, oil])
	check(mixed_breakthroughs >= 2, "mixed 种子 1–3 至少两局先由巫妖命中长坡枪兵，再破栅从地面进岬顶")


func record_ramp_spell(event: Dictionary) -> void:
	if first_ramp_spell_hit < 0.0 and event.source != null and event.source.kind == "lich" and not event.unit.ramp_post.is_empty():
		first_ramp_spell_hit = w.time
