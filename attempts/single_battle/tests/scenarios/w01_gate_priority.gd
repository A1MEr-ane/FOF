extends "res://attempts/single_battle/tests/behavior_scenario.gd"

const GIANT_DELAY := 1.5
const MAX_ATTACK_DELAY := 3.5
const MAX_BREACH_RATIO := 1.2
const GIANT_START := Vector3(29.5, 0, 32.4)

var giant
var ghosts: Array = []
var first_hit := -1.0
var alone_breach := -1.0
var crowd_before_giant := 0
var lane_occupants := 0
var flank_attackers := 0


func setup_gate(with_crowd: bool) -> void:
	# 保留足够的门血，让先到的丧尸不能在巨人入场前打破门。
	make_world({"structures": {"gate_hp": 85, "gate_auto_open": false}})
	sentinel()
	if with_crowd:
		for i in 10:
			var p := Vector3(29.5 + (i % 3 - 1) * 0.26, 0, 30.0 + (i / 3) * 0.34)
			var ghost = add("ghost", 0, p, "coast")
			ghost.stage = 1
			ghosts.append(ghost)


func build() -> void:
	if not watch:
		setup_gate(false)
		while w.time < max_time and w.structure_work.gate.breached_at < 0:
			w.simulate()
			observe()
		alone_breach = w.structure_work.gate.breached_at
		dispose()
		giant = null
		first_hit = -1
	setup_gate(true)


func observe() -> void:
	if giant == null and w.time >= GIANT_DELAY:
		for ghost in ghosts:
			if w.phase_b.at_structure(ghost):
				crowd_before_giant += 1
		giant = add("giant", 0, GIANT_START, "coast")
		giant.route = "breach:gate"
	if first_hit < 0 and w.phase_b.stats("giant").structure_damage > 0:
		first_hit = w.time
		var heading: Vector3 = giant.breach_heading
		for ghost in ghosts:
			var offset: Vector3 = ghost.nav_pos - giant.nav_pos
			offset.y = 0
			var along := offset.dot(heading)
			var side := (offset - heading * along).length()
			if along > 0.10 and side < giant.radius + ghost.radius:
				lane_occupants += 1
			if side >= giant.radius + ghost.radius and w.phase_b.at_structure(ghost):
				flank_attackers += 1


func early_done() -> bool:
	return w.structure_work.gate.breached_at >= 0


func evaluate() -> void:
	var breach: float = w.structure_work.gate.breached_at
	var ratio := (breach - GIANT_DELAY) / (alone_breach - GIANT_DELAY) if alone_breach > GIANT_DELAY else INF
	check(crowd_before_giant >= 5, "巨人出现前少于 5 名丧尸已挤到门口")
	check(first_hit >= GIANT_DELAY and first_hit - GIANT_DELAY <= MAX_ATTACK_DELAY, "巨人未在入场后 %.1f 秒内开始砸门" % MAX_ATTACK_DELAY)
	check(alone_breach > GIANT_DELAY and breach >= first_hit and first_hit >= 0 and ratio <= MAX_BREACH_RATIO, "有丧尸时破门用时超过单独破门的 %.2f 倍" % MAX_BREACH_RATIO)
	check(lane_occupants == 0 and flank_attackers >= 2, "开砸时通道仍有人或两侧没有足够丧尸")
	note("入场前门口丧尸 %d/10，巨人首击 %.3f s（入场后 %.3f s），破门 %.3f s，单独 %.3f s，入场后用时比 %.3f" % [crowd_before_giant, first_hit, first_hit - GIANT_DELAY, breach, alone_breach, ratio])
	note("首击时通道占位 %d，两侧砸门 %d" % [lane_occupants, flank_attackers])
