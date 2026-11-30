extends "res://attempts/single_battle/tests/behavior_scenario.gd"

const MAP_FIXTURE := Assets.NAVIGATION
const BEACH_COLUMNS := 5
const BEACH_UNITS := 20
const BEACH_SPACING := 0.52
const BEACH_START := Vector3(46.0, 0, 61.1)
const MIDFIELD_Z := 54.5
const SOUTH_WALL_EDGE := 47.0
const WALL_DISTANCE := 0.5
const WALL_START := Vector3(32.5, 0, 47.25)
const WALL_GOAL := Vector3(41.5, 0, 47.75)
const OPEN_START := Vector3(49.0, 0, 60.5)
const OPEN_GOAL := Vector3(39.0, 0, 56.5)
const MIN_SPREAD := 6.0
const MAX_WALL_SHARE := 0.10
# Degrees/second from the same fixture on the parent revision.
const BASELINE_TURN_RATE := 21.962

var travelers: Array = []
var width := -1.0
var near_wall := 0
var samples := 0
var angle_sum := 0.0
var last_heading := Vector3.ZERO


func build() -> void:
	make_world({"structures": {"gate_auto_open": false, "gate_hp": 500}})
	if label == "P01":
		var guard = add("shield", 1, zone_center("keep"), "keep")
		guard.speed = 0.0
		guard.hp = 1000.0
		for i in BEACH_UNITS:
			var p := beach_position(i)
			check(w.can_deploy(p, "ghost"), "海滩夹具的出发点必须允许部署")
			travelers.append(add("ghost", 0, p, "coast"))
	else:
		var start := WALL_START if label == "P02" else OPEN_START
		var goal := WALL_GOAL if label == "P02" else OPEN_GOAL
		var guard = add("shield", 1, start, "coast")
		guard.anchor = goal
		guard.slot = goal
		travelers.append(guard)


static func beach_position(index: int) -> Vector3:
	var offset := Vector3(index % BEACH_COLUMNS - (BEACH_COLUMNS - 1) * 0.5, 0, index / BEACH_COLUMNS)
	return BEACH_START + offset * BEACH_SPACING


func observe() -> void:
	if label == "P01":
		var center_z := 0.0
		var left := INF
		var right := -INF
		for unit in travelers:
			center_z += unit.nav_pos.z
			left = minf(left, unit.nav_pos.x)
			right = maxf(right, unit.nav_pos.x)
		if center_z / travelers.size() <= MIDFIELD_Z:
			width = right - left
		return
	var unit = travelers.front()
	if label == "P02":
		if not w.phase_b.at_structure(unit):
			samples += 1
			if unit.nav_pos.z - SOUTH_WALL_EDGE < WALL_DISTANCE:
				near_wall += 1
		return
	var heading: Vector3 = unit.facing
	if samples > 0:
		angle_sum += absf(atan2(last_heading.cross(heading).y, last_heading.dot(heading)))
	samples += 1
	last_heading = heading


func early_done() -> bool:
	return label == "P01" and width >= 0.0


func evaluate() -> void:
	match label:
		"P01":
			check(width >= MIN_SPREAD, "开阔地中段横向分布未达到 %.1f 格" % MIN_SPREAD)
			note("z=%.1f 横向分布 %.3f 格，t=%.3f s" % [MIDFIELD_Z, width, w.time])
		"P02":
			var share := float(near_wall) / maxi(samples, 1)
			check(samples > 0 and travelers.front().nav_pos.x - WALL_START.x > 4.0, "沿墙行军采样不足或未向目标推进")
			check(share <= MAX_WALL_SHARE, "离墙不到 %.1f 格的帧数超过 %.0f%%" % [WALL_DISTANCE, MAX_WALL_SHARE * 100])
			note("贴墙 %d/%d 单位帧，占 %.2f%%" % [near_wall, samples, share * 100])
		"P03":
			var rate := rad_to_deg(angle_sum) / (maxi(1, samples - 1) * float(w.params.simulation.step))
			check(flat(travelers.front().nav_pos, OPEN_START) > 4.0, "开阔地行军采样期间未充分移动")
			check(rate < BASELINE_TURN_RATE * 0.5, "平均每秒转角未低于基线的一半")
			note("朝向累计 %.3f°，平均 %.6f°/s（%d 次采样）" % [rad_to_deg(angle_sum), rate, samples])
