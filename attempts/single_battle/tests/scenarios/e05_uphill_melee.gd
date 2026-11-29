extends "res://attempts/single_battle/tests/behavior_scenario.gd"

func build() -> void:
	make_world()
	var downhill := cell(29, 31)
	var uphill := downhill + Vector3.FORWARD * 0.4
	var a = add("ghost", 0, downhill, "coast")
	var b = add("shield", 1, uphill, "coast")
	check(w.terrain.on_ramp(a.nav_pos) and w.terrain.on_ramp(b.nav_pos), "两名近战必须在主坡道上")
	check(a.brain.try_attack(b) and b.brain.try_attack(a), "两边必须开始真实近战攻击")
	var dt := float(w.params.simulation.step)
	a.tick(dt)
	b.tick(dt)
	check(is_equal_approx(a.anim_t, dt * float(w.params.elevation.uphill_attack_speed)), "仰攻攻击进度应慢 15%")
	check(is_equal_approx(b.anim_t, dt), "俯攻攻击进度应维持原速")
	note("单步攻击进度，仰攻 %.5f，俯攻 %.5f" % [a.anim_t, b.anim_t])
