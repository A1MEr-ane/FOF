extends "res://attempts/single_battle/tests/behavior_scenario.gd"

const LINE_Z := 31.0
const MAX_CROSS_TIME := 5.5

var giant
var center_shield
var shields: Array = []
var first_cross := -1.0
var center_push := 0.0


func build() -> void:
	# 保留近战与接敌，隔离攻击击退、眩晕和横扫。
	make_world({
		"structures": {"gate_auto_open": false},
		"phase_b": {"breakable_walls": []},
		"map": {"routes": {"main": [[29, 29]]}},
		"combat": {"knockback_scale": 0, "defender_leash": 0.05},
		"units": {"giant": {"sweep_min_enemies": 99, "stun": 0}, "ghost": {"stun": 0}, "shield": {"stun": 0}},
	})
	w.terrain.gate_open = true
	w.terrain.gate_broken = true
	w.terrain.weak_broken = true
	w.terrain.change(w.params.map.gate_rect, true, 0, "w05_open_gate")
	for i in 5:
		var guard = add("shield", 1, Vector3(29.5 + (i - 2) * 0.43, 0, LINE_Z), "coast")
		guard.hp = 100
		shields.append(guard)
		if i == 2:
			center_shield = guard
	giant = add("giant", 0, Vector3(29.5, 0, 34.2), "coast")
	giant.hp = 100
	for i in 6:
		var ghost = add("ghost", 0, Vector3(29.5 + (-1 if i % 2 == 0 else 1) * (0.58 + (i / 2) * 0.24), 0, 34.4 + (i / 2) * 0.35), "coast")
		ghost.hp = 100


func observe() -> void:
	center_push = maxf(center_push, LINE_Z - center_shield.nav_pos.z)
	if first_cross < 0 and giant.nav_pos.z < LINE_Z - giant.radius:
		first_cross = w.time


func early_done() -> bool:
	return first_cross >= 0


func evaluate() -> void:
	check(first_cross >= 0 and first_cross <= MAX_CROSS_TIME, "巨人未在 %.1f 秒内完全越过盾兵初始阵线" % MAX_CROSS_TIME)
	check(center_push >= 0.45 and shields.all(func(guard): return guard.alive) and w.phase_b.stats("giant").sweeps == 0,
		"需要靠身体推挤顶开中央盾兵，不能靠击杀或横扫")
	note("巨人过线 %.3f s，盾兵向后位移 %.3f，横扫 %d，丧尸 %d" % [first_cross, center_push, w.phase_b.stats("giant").sweeps, w.sides[0].units.size() - 1])
