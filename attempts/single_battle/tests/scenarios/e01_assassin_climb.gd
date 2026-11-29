extends "res://attempts/single_battle/tests/behavior_scenario.gd"

var assassin
var archer
var wall: Array = []
var started := -1.0
var crested := -1.0
var hidden_and_peaceful := true
var bypassed := false
var descending := false
var shield_intact_at_kill := false

func build() -> void:
	make_world()
	sentinel()
	for x in range(8, 12):
		var guard = add("shield", 1, cell(x, 28), "highland")
		guard.hp = 10.0
		guard.speed = 0.0
		wall.append(guard)
	archer = add("archer", 1, cell(12, 26), "highland")
	archer.speed = 0.0
	var foot: Vector3 = w.phase_b.cliff_approach()
	check(w.deploy(foot, "assassin"), "崖脚的一级台地应允许部署")
	assassin = w.sides[0].units.back()
	check(not w.terrain.line_clear(foot, cell(12, 28)), "崖脚和崖顶之间有不可步行的悬崖")

func observe() -> void:
	if assassin.cave_until >= 0.0:
		if started < 0.0:
			started = w.time
		if crested < 0.0:
			hidden_and_peaceful = hidden_and_peaceful and not assassin.targetable() and not assassin.detected and is_equal_approx(archer.hp, 0.6) and assassin.next_melee == 0.0
	elif started >= 0.0 and crested < 0.0:
		crested = w.time
		bypassed = assassin.nav_pos.x >= 12.0 and assassin.nav_pos.z < 29.0 and is_equal_approx(assassin.nav_pos.y, w.terrain.height_at(cell(12, 28)))
	elif not archer.alive and not descending:
		shield_intact_at_kill = wall.all(func(guard): return is_equal_approx(guard.hp, 10.0))
		descending = w.rally(w.phase_b.cliff_approach())

func early_done() -> bool:
	return descending and assassin.cave_until < 0.0 and is_equal_approx(assassin.nav_pos.y, w.terrain.height_at(w.phase_b.cliff_approach()))

func evaluate() -> void:
	check(started >= 0.0 and is_equal_approx(crested - started, float(w.params.elevation.climb_seconds_per_level)), "攀一层应耗时两个游戏秒")
	check(hidden_and_peaceful, "上攀过程泄露位置或出手")
	check(bypassed and not archer.alive and shield_intact_at_kill, "刺客应从盾墙外侧攀上高地并刺杀弓兵")
	check(early_done() and w.phase_b.climb_transits == 2, "刺客应能沿同一段悬崖攀到下层")
	note("登顶绕行 %s，弓兵剩余血量 %.2f，刺客位置 %s" % [bypassed, archer.hp, assassin.nav_pos])
	note("上攀 %.2f 秒，累计攀崖 %d 次" % [crested - started, w.phase_b.climb_transits])
