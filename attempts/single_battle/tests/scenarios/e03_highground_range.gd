extends "res://attempts/single_battle/tests/behavior_scenario.gd"

var high_archer
var coast_archer
var high_target
var coast_target
var lich
var lich_target

func build() -> void:
	make_world({"units": {"archer": {"accuracy": 1.0}}})
	high_archer = place("archer", 1, cell(12, 24), "highland")
	high_target = place("ghost", 0, cell(12, 36), "coast")
	coast_archer = place("archer", 1, cell(47, 43), "coast")
	coast_target = place("ghost", 0, cell(35, 43), "coast")
	high_archer.next_arrow = 0.0
	coast_archer.next_arrow = 0.0
	var base := float(w.params.units.archer.range)
	check(is_equal_approx(high_archer.distance_to(high_target.nav_pos), coast_archer.distance_to(coast_target.nav_pos)), "两组弓兵必须使用相同的目标距离")
	check(is_equal_approx(high_archer.ranged_reach(high_target), base * 1.5)
		and is_equal_approx(coast_archer.ranged_reach(coast_target), base), "高两层的弓兵应得到 50% 射程加成")
	check(not w.terrain.line_clear(high_archer.nav_pos, high_target.nav_pos), "高地目标的直线路径应跨过悬崖")

func place(kind: String, faction: int, pos: Vector3, zone: String):
	var unit = add(kind, faction, pos, zone)
	unit.hp = 20.0
	unit.speed = 0.0
	return unit

func evaluate() -> void:
	check(high_target.hp < 20.0 and is_equal_approx(coast_target.hp, 20.0), "12 米处应只有高地弓兵实际命中")
	note("同距 12 米目标剩余血量，高地 %.2f，平地 %.2f" % [high_target.hp, coast_target.hp])
	dispose()
	make_world()
	lich = place("lich", 0, cell(12, 30), "highland")
	lich_target = place("shield", 1, cell(12, 37), "coast")
	check(is_equal_approx(lich.ranged_reach(lich_target), float(w.params.units.lich.range) * 1.25), "高一层的巫妖应得到 25% 射程加成")
	for step in 60:
		w.simulate()
	check(lich_target.hp < 20.0 and w.events.get("lich_stun", 0) > 0, "巫妖应能向基础射程外的低地目标发射并命中")
	note("巫妖 7 米冥火命中，目标剩余血量 %.2f" % lich_target.hp)
