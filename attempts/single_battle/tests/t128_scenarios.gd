extends "behavior_scenario.gd"

var pikes: Array = []
var ramp: Array = []
var left_ramp := false
var saw_slide := false
var first_spell_hit := -1.0
var first_spell_range := 0.0
var first_spell_at_foot := false
var sent_infantry := false
var pikes_before_infantry := 0


func build() -> void:
	fixture = Assets.LIGHTHOUSE
	make_world({}, false, label == "L23")
	if label == "L23":
		return
	w.params.garrisons = w.params.garrisons.filter(func(group):
		return group.zone == "switchback" or group.get("post", "") == "switchback")
	w.spawn_garrisons()
	pikes = w.units.filter(func(unit): return unit.kind == "pike")
	assert(pikes.size() == 6 and not pikes[0].ramp_post.is_empty())
	var archers: Array = w.units.filter(func(unit): return unit.kind == "archer")
	var shields: Array = w.units.filter(func(unit): return unit.kind == "shield")
	check(archers.size() == 2 and shields.size() == 3 and shields.all(func(guard): return guard.escort_archers == archers)
		and not w.terrain.gate_open and not w.terrain.gate_broken, "完整长坡阵地含两排枪兵、闭合木栅、两名弓兵和三名盾兵护卫")
	ramp = pikes[0].ramp_post.rect
	var distant_guard = add("shield", 1, zone_center("oil"), "oil")
	distant_guard.speed = 0.0
	distant_guard.outpost = "scenario"
	check(pikes.all(func(pike): return pike.pike_braced() and pike.facing == Vector3.BACK),
		"六名枪兵开场已经架枪朝下坡")
	if label == "L22":
		w.hooks.subscribe("hurt", record_spell_hit)
		spawn_lich_line(w, ramp)
	else:
		spawn_infantry(w, ramp, 10 if label == "L21" else 30, label == "L21")


static func spawn_lich_line(world, slope: Array) -> void:
	var foot := float(slope[1] + slope[3])
	for n in 3:
		world.spawn("lich", 0, Vector3(float(slope[0]) + 0.7 + n * 0.8, 0, foot + 0.5), "terrace")


static func spawn_infantry(world, slope: Array, ghosts: int, giants := false) -> void:
	var foot := float(slope[1] + slope[3])
	var x := float(slope[0])
	if giants:
		for n in 2:
			world.spawn("giant", 0, Vector3(x + 1.0 + n, 0, foot - 1.8), "switchback")
	for n in ghosts:
		var p := Vector3(x + 0.5 + (n % 5) * 0.5, 0, foot - 0.8 + floorf(n / 5.0) * 0.44)
		world.spawn("ghost", 0, p, world.terrain.zone_at(p))


func record_spell_hit(event: Dictionary) -> void:
	if first_spell_hit >= 0.0 or event.source == null or event.source.kind != "lich" or event.unit not in pikes:
		return
	first_spell_hit = w.time


func observe() -> void:
	if label == "L23":
		return
	for pike in pikes:
		left_ramp = left_ramp or not w.terrain.in_rect(pike.nav_pos, ramp)
	for unit in w.sides[0].units:
		saw_slide = saw_slide or (unit.kind == "ghost" and unit.sliding_downhill and unit.nav_pos.z > unit.previous_pos.z)
	if label == "L22" and not sent_infantry:
		if first_spell_range == 0.0 and not w.bolts.is_empty():
			var bolt: Dictionary = w.bolts[0]
			first_spell_range = flat(bolt.from, bolt.to)
			first_spell_at_foot = bolt.from.z >= float(ramp[1] + ramp[3])
		pikes_before_infantry = pikes.filter(func(pike): return pike.alive).size()
		if pikes_before_infantry < pikes.size():
			spawn_infantry(w, ramp, 10)
			sent_infantry = true


func early_done() -> bool:
	return label == "L22" and w.structure_work.gate.started_at >= 0.0


func evaluate() -> void:
	if label == "L23":
		check_escorts()
		return
	check(not left_ramp and pikes.all(func(pike): return not pike.away_on_mission), "枪兵始终留在实际长坡内")
	var survivors := pikes.filter(func(pike): return pike.alive).size()
	var arrows := int(w.events.get("archer_arrow", 0))
	note("t=%.3fs，枪兵存活 %d/6，木栅耐久 %.2f，后排击退 %d 次，坡顶放箭 %d 次" % [
		w.time, survivors, w.gate_hp, w.events.get("pike_crowd_push", 0), arrows])
	if label == "L22":
		check(first_spell_hit >= 0.0 and first_spell_at_foot and first_spell_range > float(w.params.units.pike.melee_range)
			and first_spell_range <= float(w.params.units.lich.range),
			"巫妖从坡脚的枪兵射程外首次打中枪兵")
		check(sent_infantry and pikes_before_infantry <= 5 and w.structure_work.gate.started_at >= 0.0 and w.time <= max_time,
			"巫妖先击倒枪兵，丧尸在 60 秒内抵达并攻击木栅")
		note("首次巫妖命中 %.3fs、首发射程 %.2f 格；首击木栅 %.3fs" % [first_spell_hit, first_spell_range, w.structure_work.gate.started_at])
	else:
		check(arrows >= 2, "坡顶弓兵在木栅未破期间持续放箭")
		check(w.events.get("pike_crowd_push", 0) > 0 and saw_slide, "丧尸拥挤时后排被击退且确实下滑")
		check(not w.terrain.gate_broken and survivors >= 4, "木栅未破，枪兵至少存活 4 名")
		if label == "L21":
			check(w.sides[0].units.filter(func(unit): return unit.kind == "giant" and not unit.alive).size() == 2,
				"两名缝合巨人都被枪阵击倒")


func check_escorts() -> void:
	var incoming := {"eagle": cell(22, 42), "eastpost": cell(84, 34), "switchback": cell(59, 19), "keep": cell(60, 18)}
	var paired := 0
	for group in w.params.garrisons:
		if group.kind != "archer":
			continue
		var post: String = group.post
		var matching: Array = w.params.garrisons.filter(func(guards): return guards.get("escort_for", "") == post)
		check(matching.size() == 1 and matching[0].kind in ["shield", "pike"] and matching[0].count >= group.count,
			"%s 有等量或更多的步兵护卫" % post)
		if matching.size() != 1:
			continue
		var archers := vec(group.anchor)
		var infantry := vec(matching[0].anchor)
		check(flat(archers, infantry) >= 1.5 and flat(archers, infantry) <= 3.0
			and (infantry - archers).dot(incoming[post] - archers) > 0,
			"%s 步兵在来敌方向 1.5–3 格内" % post)
		var escorts: Array = w.units.filter(func(unit):
			return not unit.escort_archers.is_empty() and flat(unit.escort_archers[0].home_post, archers) < 1.1)
		check(escorts.size() == int(matching[0].count), "%s 的护卫引用对应弓兵小队" % post)
		if not escorts.is_empty():
			check(escorts[0].escort_archers.size() == int(group.count), "%s 弓兵实际部署人数正确" % post)
			for archer in escorts[0].escort_archers:
				check(escorts.any(func(guard): return flat(guard.nav_pos, archer.nav_pos) <= 3.0),
					"%s 弓兵 %d 的 3 格内有实际部署的护卫" % [post, archer.id])
		paired += 1
	check(paired == 4, "四处弓兵阵地都有护卫，包括坡顶木栅")
