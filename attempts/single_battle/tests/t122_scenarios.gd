extends "behavior_scenario.gd"

const TEST_FIELD := Vector3(45.5, 0, 55.5)
const TOLERANCE := 0.00001


func run_headless() -> Array:
	fixture = Assets.NAVIGATION
	match label:
		"W06": check_interruption()
		"W07": check_archer()
		"W08": check_pike_march()
		"W09": check_pike_giant()
		"W10": check_shield()
		"W11": check_cavalry()
		"A01": check_target_lock()
		"H01", "H02", "H03": check_return()
	return failures


func prepare(overrides := {}) -> void:
	make_world(overrides)
	w.director.next_think = INF


func advance(until: float) -> void:
	while w.time + TOLERANCE < until and not w.finished:
		w.simulate()


func pin(unit) -> void:
	unit.speed = 0.0
	unit.hp = 100.0
	unit.stun_until = INF


func strike(victim, source, damage := 1.0) -> void:
	var direction: Vector3 = source.nav_pos.direction_to(victim.nav_pos)
	victim.deal_damage({"source": source, "damage": damage, "dir": direction, "stun": 0.0, "knockback": 0.0})


func check_interruption() -> void:
	prepare({"units": {"archer": {"accuracy": 1.0}}})
	var archer = add("archer", 1, TEST_FIELD, "approach")
	var target = add("ghost", 0, TEST_FIELD + Vector3.RIGHT * 3.0, "approach")
	pin(target)
	archer.next_arrow = 0.0
	while archer.pending_attack != "shoot" and w.time < 0.5:
		w.simulate()
	check(archer.pending_attack == "shoot", "弓手应进入拉弓阶段")
	advance(w.time + 0.8)
	var interrupted_at: float = w.time
	var facing: Vector3 = archer.facing
	strike(archer, target, 0.1)
	archer.look(-facing)
	check(archer.pending_attack == "" and is_equal_approx(archer.stagger_until - interrupted_at, 0.5)
		and archer.facing == facing, "拉弓命中应打断并禁止转身 0.5 秒")
	advance(interrupted_at + 1.4)
	check(w.events.get("archer_arrow", 0) == 0, "被打断的一箭没有发出")
	advance(interrupted_at + 1.65)
	check(w.events.get("archer_arrow", 0) == 1 and target.hp < 100.0, "重新拉满弓后应能放箭")
	note("拉弓于 %.3f 秒被打断，硬直 %.3f 秒" % [interrupted_at, archer.stagger_until - interrupted_at])


func check_archer() -> void:
	prepare({"units": {"archer": {"accuracy": 1.0}}})
	var archer = add("archer", 1, TEST_FIELD, "approach")
	var ghost = add("ghost", 0, TEST_FIELD + Vector3.RIGHT * 0.43, "approach")
	archer.speed = 0.0
	archer.next_arrow = 0.0
	pin(ghost)
	advance(0.59)
	check(is_equal_approx(ghost.hp, 100.0), "弓兵近战也应等待 0.6 秒前摇")
	advance(0.8)
	var melee_damage: float = 100.0 - ghost.hp
	advance(10.0)
	check(w.events.get("archer_arrow", 0) == 0 and flat(archer.nav_pos, ghost.nav_pos) <= 1.2,
		"被困在近身距离内十秒不能射箭")
	check(melee_damage > 0 and melee_damage <= float(w.params.units.archer.damage) * 0.5, "近战单击伤害应明显低于远程")
	dispose()

	prepare({"units": {"archer": {"accuracy": 1.0}}})
	archer = add("archer", 1, TEST_FIELD, "approach")
	ghost = add("ghost", 0, TEST_FIELD + Vector3.RIGHT * 0.70, "approach")
	archer.next_arrow = 0.0
	pin(ghost)
	while w.events.get("archer_arrow", 0) == 0 and w.time < 3.0:
		w.simulate()
	check(w.events.get("archer_arrow", 0) == 1 and flat(archer.nav_pos, ghost.nav_pos) > 1.2
		and flat(archer.nav_pos, TEST_FIELD) >= 0.5, "有后撤空间时应先拉开距离，再射箭")
	note("无法撤退时十秒放箭 0 次，近战单击 %.2f；能撤退时首箭 %.3f 秒" % [melee_damage, w.time])


func check_pike_march() -> void:
	prepare({"director": {"arrival_radius": 0.38}})
	var pike = add("pike", 1, TEST_FIELD, "approach")
	var ghost = add("ghost", 0, TEST_FIELD + Vector3(1.3, 0, 0.95), "approach")
	pin(ghost)
	pike.anchor = TEST_FIELD + Vector3.RIGHT * 2.0
	pike.marching = true
	while pike.marching and w.time < 2.0:
		w.simulate()
	var stopped: float = pike.pike_moved_at
	check(stopped > 0.5 and ghost.hp == 100.0 and not pike.brain.attack.active, "枪兵从目标身边走过时不可出手")
	var windup_at := -1.0
	while ghost.hp == 100.0 and w.time < stopped + 1.5:
		w.simulate()
		if pike.brain.attack.active and windup_at < 0.0:
			windup_at = w.time
	check(windup_at >= stopped + 0.6 - TOLERANCE and ghost.hp < 100.0, "停步至少 0.6 秒后才可起手并命中")
	note("停步 %.3f 秒，起手 %.3f 秒，命中 %.3f 秒" % [stopped, windup_at, w.time])


func check_pike_giant() -> void:
	prepare()
	var duel := Vector3(66.5, 0, 55.5)
	var pike = add("pike", 1, duel, "approach")
	pike.hp = 100.0
	pike.facing = Vector3.RIGHT
	var giant = add("giant", 0, duel + Vector3.RIGHT, "approach")
	giant.facing = Vector3.LEFT
	giant.speed = 0.0
	var hp: float = giant.hp
	while giant.hp == hp and w.time < 2.0:
		w.simulate()
	check(pike.hp == 100.0 and is_equal_approx(hp - giant.hp, 3.2), "正面对巨人应先命中并造成 2 × 1.6 = 3.2 伤害")
	check(not giant.pending_attack.is_empty() or w.events.get("attack_interrupted", 0) > 0, "巨人应参加对打")
	note("枪兵先手 %.3f 秒，巨人首击受伤 %.2f" % [w.time, hp - giant.hp])
	dispose()

	prepare()
	pike = add("pike", 1, TEST_FIELD, "approach")
	pike.pike_moved_at = 0.0
	var horse = add("cavalry", 0, TEST_FIELD + Vector3.RIGHT * 1.5, "approach")
	horse.next_charge = INF
	horse.speed = 0.0
	advance(0.56)
	horse.hp = 10.0
	horse.charge_target = pike
	w.simulate()
	check(is_equal_approx(horse.hp, 6.8) and horse.charge_target == null and pike.brain.attack_hit_t == 0.0,
		"架枪后的反刺应立即命中并打断冲锋")
	dispose()

	prepare()
	pike = add("pike", 1, TEST_FIELD, "approach")
	var ghost = add("ghost", 0, TEST_FIELD + Vector3.RIGHT * 0.65, "approach")
	pin(ghost)
	advance(0.2)
	check(pike.brain.attack.active and is_equal_approx(pike.brain.attack_hit_t, float(w.params.units.pike.windup) * 2.0),
		"敌人贴到 0.7 格以内时架枪普攻前摇翻倍")


func shield_damage(back: bool) -> float:
	prepare()
	var shield = add("shield", 1, TEST_FIELD, "approach")
	shield.hp = 10.0
	var side := 1.0 if back else -1.0
	for offset in [-0.2, 0.0, 0.2]:
		var ghost = add("ghost", 0, TEST_FIELD + Vector3(offset, 0, side * 0.4), "approach")
		strike(shield, ghost)
	var lost: float = 10.0 - shield.hp
	if not back:
		var facing: Vector3 = shield.facing
		shield.look(Vector3.BACK)
		shield.look(Vector3.BACK)
		check(absf(facing.angle_to(shield.facing) - deg_to_rad(6.0)) < 0.001, "同一固定步多次转向也不得超过 180°/秒")
	dispose()
	return lost


func check_shield() -> void:
	var front := shield_damage(false)
	var rear := shield_damage(true)
	check(is_equal_approx(rear, 3.0) and rear >= front * 1.6, "同样三击时背面应吃全伤，且至少是正面的 1.6 倍")
	note("正面掉血 %.2f，背面 %.2f，倍率 %.2f" % [front, rear, rear / front])


func check_cavalry() -> void:
	var ramp := {"id": "w11_narrow", "rect": [45, 54, 1.5, 4], "axis": "z", "levels": [0, 0.5]}
	var start := Vector3(45.5, 0, 54.5)
	var goal := Vector3(45.5, 0, 57.5)
	prepare({"map": {"elevation": {"ramps": [ramp], "terraces": []}}})
	var horse = add("cavalry", 1, start, "approach")
	var ghost = add("ghost", 0, goal, "approach")
	pin(ghost)
	horse.speed = 0.0
	check(w.terrain.on_ramp(horse.nav_pos) and w.terrain.line_clear(horse.nav_pos, ghost.nav_pos)
		and not w.terrain.mounted_line_clear(horse.nav_pos, ghost.nav_pos), "测试坡道宽 1.5 格，可步行但不可冲锋")
	advance(1.2)
	check(w.events.get("cavalry_charge", 0) == 0, "窄坡不得发起冲锋")
	dispose()

	prepare({"units": {"cavalry": {"charge_knockback": 0.0, "charge_stun": 0.0}}})
	horse = add("cavalry", 1, start, "approach")
	horse.hp = 100.0
	ghost = add("ghost", 0, goal, "approach")
	pin(ghost)
	while w.events.get("cavalry_charge_hit", 0) == 0 and w.time < 2.0:
		w.simulate()
	var impact: float = w.time
	check(w.events.get("cavalry_charge", 0) == 1 and w.events.get("cavalry_charge_hit", 0) == 1, "开阔地应完成冲锋和命中")
	check(is_equal_approx(horse.charge_recover_until - impact, 1.2), "冲锋收势应为 1.2 秒")
	ghost.nav_pos = horse.nav_pos + Vector3.BACK * 0.43
	strike(horse, ghost)
	check(is_equal_approx(100.0 - horse.hp, 1.3), "冲锋硬直内承受 1.3 倍伤害")
	advance(impact + 1.16)
	check(not horse.brain.attack.active, "冲锋结束后 1.2 秒内不应起手")
	advance(impact + 1.35)
	check(horse.brain.attack.active, "硬直结束后应恢复攻击")
	note("开阔地 %.3f 秒撞击，%.3f 秒结束硬直" % [impact, horse.charge_recover_until])


func check_target_lock() -> void:
	prepare({"units": {"archer": {"accuracy": 0.0}}})
	var archer = add("archer", 1, TEST_FIELD, "approach")
	var first = add("ghost", 0, TEST_FIELD + Vector3(-3.0, 0, 0), "approach")
	var second = add("ghost", 0, TEST_FIELD + Vector3(2.95, 0, 0), "approach")
	pin(first)
	pin(second)
	var previous = null
	var switches := 0
	while w.time < 10.0:
		var offset := sin(w.time * TAU * 3.0) * 0.28
		first.nav_pos.x = TEST_FIELD.x - 3.0 + offset
		second.nav_pos.x = TEST_FIELD.x + 2.95 + offset
		w.simulate()
		if archer.enemy != null and archer.enemy != previous:
			switches += int(previous != null)
			previous = archer.enemy
	check(previous != null and switches <= 4, "两名相近目标来回移动十秒时，弓兵最多切换四次")

	# A clearly better target can still take over after the lock ends.
	var alternate = first if previous == second else second
	alternate.nav_pos.x = TEST_FIELD.x + 1.5
	previous.nav_pos.x = TEST_FIELD.x - 6.0
	archer.enemy_lock_until = w.time + 0.8
	advance(w.time + 0.7)
	check(archer.enemy == previous, "新目标明显更近时也要保持 0.8 秒锁定")
	advance(w.time + 0.3)
	check(archer.enemy == alternate, "锁定结束后应改锁显著更优的目标")
	note("摇摆目标十秒切换 %d 次" % switches)
	dispose()

	prepare()
	archer = add("archer", 1, TEST_FIELD, "approach")
	var guard = add("shield", 1, TEST_FIELD + Vector3.RIGHT * 3.7, "approach")
	var threat = add("ghost", 0, TEST_FIELD + Vector3.RIGHT * 4.1, "approach")
	var lich = add("lich", 0, TEST_FIELD + Vector3.BACK * 5.5, "approach")
	var passive = add("ghost", 0, TEST_FIELD + Vector3.LEFT * 2.0, "approach")
	for unit in [guard, threat, lich, passive]:
		pin(unit)
	threat.brain.begin_attack(guard, 0.333)
	advance(0.3)
	check(archer.bow_blocked(threat) and archer.enemy == lich, "友军挡住近战敌人时，优先选巫妖而非更近的丧尸")
	guard.nav_pos.z += 0.3
	advance(1.2)
	check(not archer.bow_blocked(threat) and archer.enemy == threat, "射线清空后优先保护正在被攻击的友军")

	# Put the guard into the firing line just before release, between sensing beats.
	var windup := float(w.params.units.archer.windup)
	archer.start_windup("shoot", threat, windup)
	archer.anim_t = windup - State.dt * 0.5
	archer.sense_phase = (w.step_number + 2) % w.sense_steps
	guard.nav_pos.z = TEST_FIELD.z
	threat.enemy = guard
	var arrows: int = w.events.get("archer_arrow", 0)
	w.simulate()
	check(w.events.get("archer_arrow", 0) == arrows and archer.pending_attack.is_empty(), "友军在出箭前挡住射线时应取消这一箭")


func event_for(unit, event: String, reason := "") -> Dictionary:
	for entry in w.director.decisions:
		if entry.event == event and entry.get("unit") == unit.id and (reason.is_empty() or reason == entry.reason):
			return entry
	return {}


func wait_event(unit, event: String, until: float, reason := "") -> Dictionary:
	while w.time < until and not w.finished:
		var entry := event_for(unit, event, reason)
		if not entry.is_empty():
			return entry
		w.simulate()
	return {}


func check_return() -> void:
	make_world()
	var home := cell(44, 32)
	var guard = add("shield", 1, home, "plaza")
	guard.hp = 100.0
	var invader = add("ghost", 0, cell(47, 42), "yard")
	pin(invader)
	var arrival := wait_event(guard, "arrive", 15.0, "mission_arrival")
	check(not arrival.is_empty() and arrival.get("to") == "yard", "校场威胁应将广场守军调来支援")
	if arrival.is_empty():
		return
	invader.die(null)
	var cleared: float = w.time
	if label == "H03":
		w.zones.plaza.owner = "ghost"
		w.zones.yard.owner = "ghost"
	var departure := wait_event(guard, "return_home", cleared + 8.1)
	check(not departure.is_empty(), "清场后应收到回防命令")
	if departure.is_empty():
		return
	var delay: float = departure.time - cleared
	check(delay >= 6.0 - TOLERANCE and delay <= 8.0, "清场后 6–8 秒出发回防（%.3f 秒）" % delay)
	if label == "H03":
		check(departure.home == "plaza" and departure.to == "barracks" and departure.reason == "fallback_post",
			"广场与校场均失守时应改往最近的己方战区营房")
	else:
		check(departure.to == "plaza", "原岗仍由守军控制时应回原岗")
	if label == "H02":
		var waypoint: Vector3 = guard.nav_pos.move_toward(home, 1.5)
		var ambusher = add("ghost", 0, waypoint, "yard")
		pin(ambusher)
		ambusher.hp = 0.3
		advance(w.time + 4.0)
		check(not ambusher.alive and flat(guard.nav_pos, waypoint) < flat(home, waypoint),
			"回防途中应先攻击可见亡灵")
	var returned := wait_event(guard, "arrive", w.time + 14.0, "return_arrival")
	check(not returned.is_empty() and returned.to == departure.to and not guard.returning,
		"交战结束后仍应到达回防目的地")
	if not returned.is_empty():
		var post := zone_center("barracks") if label == "H03" else home
		check(flat(guard.nav_pos, post) <= guard.arrival_radius + 0.1, "守军到达时应靠近实际岗位")
		note("支援到达 %.3f 秒，无接触 %.3f 秒后回防 %s，%.3f 秒抵达" % [arrival.time, delay, returned.to, returned.time])
