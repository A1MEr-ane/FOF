extends "res://attempts/single_battle/tests/behavior_scenario.gd"

const MAX_TRAVEL_RATIO := 0.30

var giant
var ghost
var giant_start: Vector3
var ghost_start: Vector3


func build() -> void:
	make_world()
	sentinel()
	giant = add("giant", 0, Vector3(29.5, 0, 38.0), "coast")
	ghost = add("ghost", 0, Vector3(29.5, 0, 38.3), "coast")
	giant.stun_until = INF
	ghost.stun_until = INF
	giant_start = giant.nav_pos
	ghost_start = ghost.nav_pos
	w.rebuild_spatial()
	var fine: Vector3 = w.separation(giant)
	var radius: float = w.combat.separation_radius
	w.combat.separation_radius = w.combat.spatial_cell_size
	var coarse: Vector3 = w.separation(giant)
	w.combat.separation_radius = radius
	check(fine.is_equal_approx(coarse), "粗网格和细网格分离的体重分摊不一致")
	check(ghost.mass == 1 and ghost.mass < w.units[0].mass and w.units[0].mass < giant.mass, "应为丧尸缺省 1 < 盾兵 < 巨人")


func evaluate() -> void:
	var heavy := giant_start.z - float(giant.nav_pos.z)
	var light := float(ghost.nav_pos.z) - ghost_start.z
	var ratio := heavy / light if light > 0 else INF
	check(heavy > 0 and light > 0.15 and ratio <= MAX_TRAVEL_RATIO, "正面重叠时巨人位移应至多为丧尸的 %.0f%%" % (MAX_TRAVEL_RATIO * 100))
	note("巨人位移 %.4f，丧尸位移 %.4f，比值 %.3f" % [heavy, light, ratio])
