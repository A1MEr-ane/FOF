extends "res://attempts/single_battle/tests/behavior_scenario.gd"
## Units deploy through the public entry point, with a guard able to shoot the landing point.

const ENTRANCE_SECONDS := {"ghost": 0.4, "giant": 1.0, "assassin": 0.3, "lich": 0.6}
# 展示与行为测试共用观察窗，覆盖丧尸出场结束后的完整拉弓。
const DURATION := 2.0

var guard
var zombie
var units_by_kind := {}
var origins := {}
var blocked := {}
var active_at := {}
var moved := false
var shot := false
var first_assassin_action_hidden := false
var zero_threat := true
var visible_threat := false


func build() -> void:
	make_world({"economy": {"initial": 105, "capacity": 105}, "director": {"global_perception": true, "think_seconds": 0.0},
		"units": {"archer": {"accuracy": 1.0}}})
	guard = add("archer", 1, cell(29, 32), "coast")
	guard.next_arrow = 0.0
	guard.speed = 0.0
	for kind in ENTRANCE_SECONDS:
		var origin := cell(29, 37) if kind == "ghost" else cell(40 + units_by_kind.size(), 41)
		var accepted: bool = w.deploy(origin, kind, "main")
		check(accepted, "可部署 %s" % kind)
		if not accepted:
			continue
		var unit = w.sides[0].units.back()
		units_by_kind[kind] = unit
		origins[kind] = unit.nav_pos
		blocked[kind] = not unit.targetable()
		check(is_equal_approx(unit.entrance_until, ENTRANCE_SECONDS[kind]), "%s 出场使用指定时长" % kind)
	zombie = units_by_kind.get("ghost")
	if zombie != null:
		zombie.deal_damage({"damage": 1.0, "knockback": 4.0, "stun": 1.0, "dir": Vector3.BACK, "source": guard})
		w.fire_arrow(guard, zombie)
		check(zombie.hp == float(w.params.units.ghost.hp) and zombie.velocity == Vector3.ZERO
			and guard.anim_name != "shoot", "直接命中和发射入口也保护出场单位")


func observe() -> void:
	for kind in units_by_kind:
		var unit = units_by_kind[kind]
		if w.time < ENTRANCE_SECONDS[kind] - 0.000001:
			blocked[kind] = blocked[kind] and not unit.targetable() and unit.nav_pos == origins[kind] and unit.anim_t == 0.0
			if kind == "ghost":
				blocked[kind] = blocked[kind] and guard.enemy != zombie and guard.anim_name != "shoot" and zombie.hp == float(w.params.units.ghost.hp)
		elif not active_at.has(kind) and unit.targetable():
			active_at[kind] = w.time
			if kind == "assassin":
				first_assassin_action_hidden = not unit.detected and not w.phase_b.visible(unit)
	if w.time < ENTRANCE_SECONDS.ghost - 0.000001:
		zero_threat = zero_threat and not w.director.threats.values().any(func(threat): return float(threat) > 0.0)
	else:
		visible_threat = visible_threat or float(w.director.threats.get("coast", 0.0)) > 0.0
		if zombie != null:
			moved = moved or zombie.nav_pos != origins.ghost
			shot = shot or (guard.anim_name == "shoot" and guard.enemy == zombie and zombie.hp < float(w.params.units.ghost.hp))


func evaluate() -> void:
	for kind in units_by_kind:
		check(blocked[kind], "%s 在完整出场窗内静止且不可锁定或攻击" % kind)
		check(is_equal_approx(float(active_at.get(kind, -1.0)), ENTRANCE_SECONDS[kind]), "%s 在指定模拟步激活" % kind)
	check(zero_threat and visible_threat, "守军从出场结束才计入可见威胁")
	check(first_assassin_action_hidden, "刺客激活的第一步已经潜行")
	check(moved and shot, "丧尸出场后移动，守军能锁定并射伤")
