extends "res://attempts/single_battle/tests/scenarios/w03_overtake.gd"

var gate_giant
var gate_ghost
var gate_ghost_start_x := 29.5
var max_yield := 0.0
var invalid_steps := 0
var guard


func build() -> void:
	make_world({"structures": {"gate_auto_open": false, "gate_hp": 500}})
	guard = sentinel()
	start_march(Vector3(29.0, 0, 45.65), Vector3(29.78, 0, 45.72), Vector3(24.8, 0, 45.72))
	check(not w.terrain.is_land_at(Vector3(29.0, 0, 46.1)), "绕行测试必须紧靠水面")
	gate_giant = add("giant", 0, Vector3(29.5, 0, 32.1), "coast")
	gate_giant.route = "breach:gate"
	gate_ghost = add("ghost", 0, Vector3(gate_ghost_start_x, 0, 29.6), "coast")
	gate_ghost.stage = 1
	gate_giant.rally_received = w.rally_serial
	gate_ghost.rally_received = w.rally_serial


func observe() -> void:
	super.observe()
	max_yield = maxf(max_yield, absf(gate_ghost.nav_pos.x - gate_ghost_start_x))
	for u in w.units:
		if not w.terrain.is_land_at(u.nav_pos) or not w.terrain.is_walkable_at(u.nav_pos) or not w.terrain.line_clear(u.previous_pos, u.nav_pos):
			invalid_steps += 1


func evaluate() -> void:
	super.evaluate()
	check(max_yield >= gate_ghost.radius + gate_giant.radius and w.phase_b.stats("giant").structure_damage > 0, "关门夹具未观察到侧向让位和巨人攻击")
	check(invalid_steps == 0 and not w.terrain.gate_open, "绕行或让位进入水面、封闭墙格或不可走格")
	var center: Vector3 = guard.nav_pos
	var start := center + Vector3.LEFT
	check(not w.fine_spatial.enemy_path_clear(assassin, center + Vector3.RIGHT, start)
		and w.fine_spatial.enemy_path_clear(assassin, center + Vector3.LEFT * 2, start), "绕行路径应拒绝穿过敌人并允许远离敌人")
	note("非法移动步 %d，关门让位最大横距 %.3f" % [invalid_steps, max_yield])
