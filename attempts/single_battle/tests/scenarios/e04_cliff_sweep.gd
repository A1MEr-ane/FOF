extends "res://attempts/single_battle/tests/behavior_scenario.gd"

var first
var second
var behind
var airborne_at := -1.0
var airborne_hp := 0.0
var landed := false

func build() -> void:
	make_world()
	sentinel()
	var giant = add("giant", 0, Vector3(12.75, 0, 27.7), "highland")
	giant.speed = 0.0
	first = guard(12.6, 28.65)
	second = guard(13.10, 28.55)
	behind = guard(12.75, 26.4)

func guard(x: float, z: float):
	var unit = add("shield", 1, Vector3(x, 0, z), "highland")
	unit.hp = 10.0
	unit.speed = 0.0
	return unit

func observe() -> void:
	if first.falling_until >= 0.0 and airborne_at < 0.0:
		airborne_at = w.time
		airborne_hp = first.hp
	elif airborne_at >= 0.0 and first.falling_until < 0.0 and not landed:
		landed = true
		check(first.alive and is_equal_approx(first.nav_pos.y, w.terrain.height_at(cell(12, 29))), "守军应存活并落在下一级台地上")
		check(is_equal_approx(airborne_hp - first.hp, float(w.params.elevation.fall_damage)), "落地应单独结算少量伤害")
		check(is_equal_approx(first.stun_until - w.time, float(w.params.elevation.fall_stun_seconds)), "落地应开始完整的 1.5 秒眩晕")

func early_done() -> bool:
	return landed

func evaluate() -> void:
	check(landed and w.events.get("cliff_falls", 0) >= 1, "横扫必须越过陆地崖边并成功落地")
	check(w.phase_b.stats("giant").sweeps == 1 and is_equal_approx(behind.hp, 10.0), "应只触发一次横扫，扇形外守军没有受伤")
	note("横扫坠崖 %d 人，落水 %d 人" % [w.events.get("cliff_falls", 0), w.events.get("swept_off_edge", 0)])
