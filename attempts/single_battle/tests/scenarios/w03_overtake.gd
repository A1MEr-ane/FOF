extends "res://attempts/single_battle/tests/behavior_scenario.gd"

const MAX_PASS_TIME := 3.0

var giant
var assassin
var pass_start := -1.0
var pass_time := -1.0
var peak_side := 0.0
var march_direction := Vector3.FORWARD


func build() -> void:
	make_world()
	sentinel()
	start_march(Vector3(29.5, 0, 36.0), Vector3(29.5, 0, 36.78), Vector3(29.5, 0, 30.2))


func start_march(leader: Vector3, follower: Vector3, goal: Vector3) -> void:
	march_direction = (goal - leader).normalized()
	giant = add("giant", 0, leader, "coast")
	assassin = add("assassin", 0, follower, "coast")
	check(w.rally(goal), "夹具的行军集结点应可达")


func observe() -> void:
	if pass_start < 0 and assassin.pass_blocker == giant.id:
		pass_start = w.time
	var separation: Vector3 = assassin.nav_pos - giant.nav_pos
	peak_side = maxf(peak_side, absf(separation.dot(march_direction.cross(Vector3.UP))))
	if pass_time < 0 and separation.dot(march_direction) > assassin.radius + giant.radius:
		pass_time = w.time


func evaluate() -> void:
	check(pass_start >= float(w.combat.overtake_wait_seconds), "未观察到持续排队后发起绕行")
	check(pass_start > 0 and pass_time >= pass_start and pass_time <= MAX_PASS_TIME, "刺客未在 %.1f 秒内侧移超过巨人一个合计半径" % MAX_PASS_TIME)
	note("开始绕行 %.3f s，完全超过 %.3f s，最大横距 %.3f" % [pass_start, pass_time, peak_side])
