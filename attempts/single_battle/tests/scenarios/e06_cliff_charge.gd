extends "res://attempts/single_battle/tests/behavior_scenario.gd"

var horse
var ghost

func build() -> void:
	make_world()
	var horse_pos := Vector3(12.5, 0, 28.48)
	var victim_pos := Vector3(12.5, 0, 28.97)
	horse = add("cavalry", 1, horse_pos, "highland")
	ghost = add("ghost", 0, victim_pos, "highland")
	ghost.hp = 10.0
	ghost.speed = 0.0
	horse.charge_target = ghost
	horse.charge_until = 1.0
	horse.tick_cavalry()

func early_done() -> bool:
	return ghost.fall_stun_until > w.time

func evaluate() -> void:
	check(w.events.get("cavalry_charge_hit", 0) == 1, "骑兵要实际打出冲锋命中")
	check(early_done() and ghost.alive and is_equal_approx(ghost.nav_pos.y, w.terrain.height_at(cell(12, 29))), "冲锋击退应把单位扫下崖并眩晕")
