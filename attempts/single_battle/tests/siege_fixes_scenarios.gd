extends "behavior_scenario.gd"

const Battle := preload("../main.tscn")
const GATE_HP := 250
const ASSAULT_COUNT := 12
const REPLAY_BASELINE := {
	7: "07b8ca00036eaa78fc5cd0015d90fa8348f68e9dc92eb7954ee3865791dd8525",
	11: "fc03cd705f26087419cf31987acd3d8c998e6900afa20ae74965df7d77b9325a",
	23: "d58feb29d92268f1e0b504d4121f490b8ee56d0b2e89f8e7ba8d9f3853414030",
}

var gate_arrival := {}
var first_attack := {}
var still_since := {}
var last_progress := {}
var stalled := {}
var crossed := {}
var passed_in_two := 0
var outposts: Array = []
var outpost_starts := {}


func build() -> void:
	match label:
		"G01": setup_assault()
		"G02": check_preferences()
		"G03": check_nearest()
		"G04": check_relief()
		"G05": check_deployment()
		"G06": check_speed()


func setup_assault() -> void:
	make_world({"structures": {"gate_auto_open": false, "gate_hp": GATE_HP}})
	var guard = add("shield", 1, zone_center("keep"), "keep")
	guard.speed = 0.0
	w.fire = 10 * w.phase_b.cost("ghost") + 2 * w.phase_b.cost("giant")
	for i in 10:
		check(w.deploy(cell(43 + i % 5, 62 + i / 5), "ghost", "main"), "丧尸必须从海滩合法部署")
	for i in 2:
		check(w.deploy(cell(44 + i * 2, 64), "giant", "main"), "巨人必须从海滩合法部署")


func observe() -> void:
	if label != "G01":
		return
	var rect: Array = w.params.map.gate_rect
	var breach: float = w.structure_work.gate.breached_at
	for u in w.sides[0].units:
		if u.nav_pos.z < float(rect[1]):
			if not crossed.has(u.id):
				crossed[u.id] = w.time
				if breach >= 0.0 and w.time - breach <= 2.0:
					passed_in_two += 1
			continue
		var distance: float = w.phase_b.structure_distance(u.nav_pos, rect)
		if distance > 2.0:
			still_since.erase(u.id)
			continue
		if u.nav_pos.x >= float(rect[0]) and u.nav_pos.x < float(rect[0] + rect[2]) and not gate_arrival.has(u.id):
			gate_arrival[u.id] = w.time
		if u.structure_attack:
			if not first_attack.has(u.id):
				first_attack[u.id] = w.time
		if not still_since.has(u.id) or u.structure_attack or flat(u.nav_pos, last_progress[u.id]) >= 0.15:
			still_since[u.id] = w.time
			last_progress[u.id] = u.nav_pos
		elif w.time - still_since[u.id] > 3.0:
			stalled[u.id] = true


func early_done() -> bool:
	if label != "G01":
		return true
	var breach: float = w.structure_work.gate.breached_at
	return breach >= 0.0 and w.time >= breach + 5.0


func evaluate() -> void:
	if label != "G01":
		return
	var breach: float = w.structure_work.gate.breached_at
	check(breach >= 0.0, "未在时限内打开城门")
	check(stalled.is_empty(), "门边 2 格内连续 3 秒没有攻击和推进的单位 %s" % str(stalled.keys()))
	check(crossed.size() >= ceili(0.8 * ASSAULT_COUNT), "开门 5 秒内只通过 %d/%d 个单位" % [crossed.size(), ASSAULT_COUNT])
	check(w.sides[0].units.slice(10).all(func(u): return first_attack.has(u.id)), "两名巨人都应开始砸门")
	var worst := 0.0
	for id in first_attack:
		if gate_arrival.has(id):
			worst = maxf(worst, first_attack[id] - gate_arrival[id])
	check(worst <= 1.0, "已到门前正面的攻击者中，首击最长延迟 %.3f 秒" % worst)
	var last_cross := 0.0
	for id in crossed:
		last_cross = maxf(last_cross, float(crossed[id]) - breach)
	note("破门 %.3f s，正面到门 %d，实打城门 %d，首击最长延迟 %.3f s，2 秒内通过 %d，5 秒内通过 %d，最后通过延迟 %.3f s，卡住 %d" % [
		breach, gate_arrival.size(), first_attack.size(), worst, passed_in_two, crossed.size(), last_cross, stalled.size()])


func run_until(seconds: float) -> void:
	while w.time < seconds and not w.finished:
		w.simulate()


func pin(u) -> void:
	u.speed = 0.0
	u.hp = 1000.0
	u.brain.damage = 0.0


func check_preferences() -> void:
	make_world()
	var assassin = add("assassin", 0, cell(44, 56), "approach")
	var shield = add("shield", 1, cell(44.5, 56), "approach")
	var archer = add("archer", 1, cell(45.4, 56), "approach")
	pin(shield)
	pin(archer)
	run_until(1.0)
	check(not archer.alive and shield.hp == 1000.0, "刺客应绕过更近的盾兵，先刺杀弓兵")
	dispose()

	make_world()
	assassin = add("assassin", 0, cell(44, 56), "approach")
	shield = add("shield", 1, cell(44.5, 56), "approach")
	archer = add("archer", 1, cell(46.5, 56), "approach")
	pin(shield)
	pin(archer)
	run_until(0.17)
	check(assassin.enemy == archer, "视野内有更近盾兵时先锁定偏好弓兵")
	archer.nav_pos = cell(44, 69)
	run_until(0.67)
	check(assassin.enemy == shield and shield.hp < 1000.0 and archer.hp == 1000.0, "弓兵在 12 格外时刺客应攻击视野内的盾兵")
	dispose()

	make_world({"structures": {"gate_auto_open": false}})
	var giant = add("giant", 0, cell(45, 56), "approach")
	var sentinel_guard = add("shield", 1, zone_center("keep"), "keep")
	pin(sentinel_guard)
	run_until(0.2)
	check(giant.objective == "gate" and giant.walk_dir.z < 0, "巨人应主动接近 12 格内的门")
	var around := [Vector3(0.7, 0, 0), Vector3(-0.7, 0, 0), Vector3(0, 0, 0.7)]
	var nearby_guards: Array = []
	for offset in around:
		var guard = add("shield", 1, giant.nav_pos + offset, "approach")
		pin(guard)
		nearby_guards.append(guard)
	var defended := false
	while w.time < 0.7:
		w.simulate()
		defended = defended or giant.objective == "defend"
	check(defended and w.phase_b.stats("giant").sweeps > 0, "三名贴身盾兵应让巨人转身横扫")
	for guard in nearby_guards:
		guard.die(null)
	run_until(1.0)
	check(giant.objective == "gate", "解围后应恢复攻门")


func check_nearest() -> void:
	make_world()
	var shield = add("shield", 1, cell(45, 61), "coast")
	var nearest = add("ghost", 0, shield.nav_pos + Vector3.RIGHT * 0.45, "coast")
	var farther = add("ghost", 0, shield.nav_pos + Vector3.LEFT * 0.65, "coast")
	var preferred = add("ghost", 0, cell(45, 52), "approach")
	pin(nearest)
	pin(farther)
	pin(preferred)
	preferred.objective = "gate"
	preferred.structure_attack = true
	nearest.stun_until = 1.0
	farther.stun_until = 1.0
	var start: Vector3 = shield.nav_pos
	run_until(0.5)
	check(shield.enemy == nearest and shield.brain.target == nearest and nearest.hp < 1000.0,
		"盾兵应在 0.5 秒内攻击最近的丧尸")
	check(flat(shield.nav_pos, start) < 0.2 and farther.hp == 1000.0, "接战时应停在近战距离内，避免绕过最近敌人")


func setup_relief() -> void:
	make_world({}, false, true)
	outposts = w.sides[1].units.filter(func(u): return not u.outpost.is_empty())
	outpost_starts.clear()
	for u in outposts:
		outpost_starts[u.id] = u.nav_pos
	var ghost = add("ghost", 0, cell(45, 41), "yard")
	pin(ghost)


func check_relief() -> void:
	setup_relief()
	run_until(7.95)
	check(outpost_movers() == 0, "据点须守满 8 秒无接触期")
	run_until(10.0)
	check(outpost_movers() == outposts.size() and outposts.size() == 8, "城内开战后全部据点应向城内增援")
	check(w.director.decisions.filter(func(d): return d.reason == "outpost_relief" and d.event == "depart").size() == outposts.size(),
		"每名外岗守军须接到城内回援任务")
	note("城内开战后 %.1f 秒，移动 %d/%d" % [w.time, outpost_movers(), outposts.size()])
	dispose()

	setup_relief()
	for u in w.sides[1].units:
		if u.outpost.is_empty():
			u.die(null)
	run_until(10.0)
	check(outpost_movers() == outposts.size(), "城内守军全灭后 10 秒内所有外岗守军均须移动")
	note("城内守军全灭后 %.1f 秒，移动 %d/%d" % [w.time, outpost_movers(), outposts.size()])
	dispose()

	setup_relief()
	var attacker = add("ghost", 0, cell(45, 48), "approach")
	pin(attacker)
	for u in w.sides[1].units:
		if u.outpost.is_empty():
			u.die(null)
	run_until(2.0)
	check(w.director.decisions.filter(func(d): return d.reason == "flank_gate").size() == outposts.size(),
		"门被亡灵占住时，外岗守军改从门外侧夹击")
	check(not w.terrain.gate_open, "占门时守军不能替亡灵打开城门")


func outpost_movers() -> int:
	return outposts.filter(func(u): return flat(u.nav_pos, outpost_starts[u.id]) > 0.3).size()


func check_deployment() -> void:
	make_world()
	var courtyard := zone_center("plaza")
	check(w.terrain.inside_city(courtyard), "测试坐标须位于城内")
	for kind in ["ghost", "giant", "lich"]:
		check(not w.deploy(courtyard, kind), "%s 不能放进城内" % kind)
	check(w.deploy(courtyard, "assassin"), "刺客能放在城内空地")
	var assassin = w.sides[0].units.back()
	check(not assassin.detected and assassin.entrance_until > 0.0, "城内刺客仍须按出场和潜行规则行动")
	for pos in [vec(w.params.map.gate_rect), vec(w.params.map.barracks_rect), vec(w.params.map.boat)]:
		check(not w.can_deploy(pos, "assassin"), "刺客不能放在城门、建筑或水面")


func check_speed() -> void:
	for seed_value in REPLAY_BASELINE:
		var normal := speed_replay(seed_value, 1.0)
		var fast := speed_replay(seed_value, 2.0)
		check(not normal.is_empty() and normal == fast, "seed %d 的完整结果在 1× 与 2× 必须一致" % seed_value)
		var digest := normal.sha256_text()
		check(digest == REPLAY_BASELINE[seed_value], "seed %d 的完整结果与 T128 基准不同" % seed_value)
		note("seed %d · 完整 JSON SHA-256 %s" % [seed_value, digest])


func speed_replay(seed_value: int, multiplier: float) -> String:
	var world = Battle.instantiate()
	world.args = {"map": "greytide", "strategy": "mixed", "seed": str(seed_value)}
	Engine.get_main_loop().root.add_child(world)
	world.set_process(false)
	world.set_simulation_speed(multiplier)
	var frame_delta := float(world.params.simulation.step)
	var frame_count := 0
	for frame in 12000:
		world.advance_simulation(frame_delta)
		frame_count += 1
		if world.finished:
			break
	var expected_steps := roundi(frame_count * multiplier)
	check(world.finished and world.seed_value == seed_value and world.step_number <= expected_steps
		and world.step_number > expected_steps - roundi(multiplier),
		"回放应按指定倍速推进固定步直至结束")
	var result := JSON.stringify(world.result()) if world.finished else ""
	world.free()
	return result


func run_headless() -> Array:
	if label != "G06":
		return super.run_headless()
	check_speed()
	return failures
