extends "res://attempts/single_battle/tests/behavior_scenario.gd"

var giant
var goal := Vector3.ZERO
var used_ramp := false
var walked_continuously := true

func build() -> void:
	make_world()
	sentinel()
	var start: Vector3 = w.phase_b.cliff_approach()
	goal = zone_center("highland")
	giant = add("giant", 0, start, "highland")
	check(not w.terrain.line_clear(start, cell(12, 28)), "巨人正前方应是封闭的崖边")
	check(not w.phase_b.can_climb(giant) and not w.phase_b.can_cave(giant), "巨人只能沿坡道在高度层之间通行")
	check(w.rally(goal), "巨人应能接到跨层集结令")

func observe() -> void:
	used_ramp = used_ramp or w.terrain.on_ramp(giant.nav_pos)
	walked_continuously = walked_continuously and giant.cave_until < 0 and w.terrain.line_clear(giant.previous_pos, giant.nav_pos)

func early_done() -> bool:
	return giant.distance_to(goal) <= giant.radius * 2.0

func evaluate() -> void:
	check(early_done(), "巨人没有绕到高地目标")
	check(used_ramp and walked_continuously and w.phase_b.climb_transits == 0, "巨人的跨层路径必须连续经过坡道")
	note("巨人 %.2f 秒到达高地，经过坡道=%s" % [w.time, used_ramp])
