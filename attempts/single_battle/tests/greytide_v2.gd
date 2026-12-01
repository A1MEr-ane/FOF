extends SceneTree

const Battle := preload("../main.tscn")
const Assets := preload("../battle_assets.gd")
const Map := preload("../siege_map.gd")
const Metrics := preload("../siege_metrics.gd")
const Scenario := preload("behavior_scenario.gd")
const View := preload("../siege_view.gd")

const UNDEAD := ["ghost", "giant", "assassin", "lich"]
const OUTSIDE_ONLY := ["ghost", "giant", "lich"]
const CITY := [Rect2i(30, 16, 40, 9), Rect2i(30, 25, 38, 3), Rect2i(30, 28, 33, 17)]

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	root.size = Vector2i(1600, 900)
	var world = Battle.instantiate()
	world.args = {"map": "greytide", "strategy": "manual"}
	root.add_child(world)
	world.set_process(false)
	check(world.terrain.width == 88 and world.terrain.depth == 72, "正式入口使用 88 × 72 灰潮港 v2")
	check_layout(world)
	check_view(world)
	check_passages(world)
	world.free()
	check_tunnel()
	measure_travel()
	print("T113 GREY TIDE: %d failures" % failures)
	quit(0 if failures == 0 else 1)


func check_layout(world) -> void:
	var terrain: Map = world.terrain
	var map := terrain.cfg
	var beach := [0, 60, 88, 10]
	var reached := reachable_from_beach(terrain, beach)
	var city_count := 0
	var leaks := 0
	var illegal_deployment := 0
	for rect: Rect2i in CITY:
		for x in range(rect.position.x, rect.end.x):
			for z in range(rect.position.y, rect.end.y):
				var i := terrain.index(Vector2i(x, z))
				var point := terrain.point(i)
				if not terrain.is_walkable_at(point):
					continue
				city_count += 1
				leaks += reached[i]
				if OUTSIDE_ONLY.any(func(kind): return world.can_deploy(point, kind)):
					illegal_deployment += 1
	check(city_count > 0 and leaks == 0 and reached.count(1) > 0,
		"城防闭合，%d 个可走城内格中有 %d 个从海滩可达" % [city_count, leaks])
	check(illegal_deployment == 0, "普通丧尸、巨人和巫妖禁止在墙内投放")
	var near_cave := terrain.vec(map.cave_a) + Vector3.RIGHT * 2.2
	check(world.can_deploy(near_cave, "ghost") and world.can_deploy(near_cave, "assassin")
		and world.can_deploy(near_cave, "lich") and not world.can_deploy(near_cave, "giant"),
		"巨人的建筑禁放带仍宽于其他兵种")
	print("T113 CLOSURE: exterior=%d city=%d leaks=%d illegal_deploy=%d" % [
		reached.count(1), city_count, leaks, illegal_deployment])

	var blocked_nature: Array = map.cliff_rects + [
		[14, 0, 5, 32], [14, 35, 5, 35], [68, 25, 20, 3], [63, 28, 25, 19]]
	var natural_violations := 0
	for rect in blocked_nature:
		for tile in terrain.rect_cells(rect):
			var p := terrain.point(terrain.index(tile))
			if terrain.is_walkable_at(p) or UNDEAD.any(func(kind): return world.can_deploy(p, kind)):
				natural_violations += 1
	check(natural_violations == 0, "断崖、河和港湾不可行走或部署")
	var isolated_deployment := 0
	for point in terrain.deployment_area("ghost").cells:
		isolated_deployment += int(reached[terrain.index(terrain.tile(point))] == 0)
	check(isolated_deployment == 0, "合法陆地部署点均连通登陆区")
	for spec in [
		["approach_rect", 20, 12], ["yard_rect", 12, 8], ["plaza_rect", 14, 10],
		["keep_courtyard", 16, 8], ["dock_rect", 5, 18], ["keep_passage", 3, 1], ["bridge_rect", 5, 3]
	]:
		var rect: Array = map[spec[0]]
		check(rect[2] == spec[1] and rect[3] == spec[2], "%s 尺寸符合规格" % spec[0])
		check(terrain.rect_cells(rect).all(func(tile): return terrain.walkable(tile)), "%s 保持可行走" % spec[0])
	for guard in world.sides[1].units:
		check(terrain.is_walkable_at(guard.nav_pos) and terrain.zone_at(guard.nav_pos) == guard.assigned,
			"驻军 %d 在本战区内的可走格" % guard.id)
	var bank := terrain.vec(map.archer_platform)
	var west := terrain.vec([13, 33])
	check(terrain.line_clear(west, bank), "河桥连通两岸")
	var archer := terrain.vec([38, 43])
	var forefield := terrain.vec([38, 49])
	check(terrain.line_clear(archer, forefield, false, true) and not terrain.line_clear(archer, forefield),
		"南墙弓手能越过胸墙射击，地面移动仍被挡住")
	var dock := terrain.vec(map.port)
	var boat := terrain.vec(map.boat)
	check(terrain.inside_city(dock) and terrain.is_walkable_at(dock) and not terrain.is_land_at(boat),
		"城内码头接通水上撤离船")


func reachable_from_beach(terrain: Map, beach: Array, cave := false) -> PackedByteArray:
	var reached := PackedByteArray()
	reached.resize(terrain.land.size())
	var queue := PackedInt32Array()
	for tile in terrain.rect_cells(beach):
		if terrain.walkable(tile):
			var i := terrain.index(tile)
			reached[i] = 1
			queue.append(i)
	var cursor := 0
	while cursor < queue.size():
		for edge in terrain.neighbors(queue[cursor], cave):
			var next: int = edge[0]
			if reached[next] == 0:
				reached[next] = 1
				queue.append(next)
		cursor += 1
	return reached


func check_passages(world) -> void:
	var terrain: Map = world.terrain
	var map := terrain.cfg
	var beach := [0, 60, 88, 10]
	var keep := terrain.index(terrain.tile(world.zone_point("keep")))
	for opening in ["gate_rect", "weak_rect"]:
		terrain.change(map[opening], true, 0.0, "test_open")
		check(reachable_from_beach(terrain, beach)[keep] == 1, opening + " 独立打通海滩到主堡")
		check(world.can_deploy(world.zone_point("plaza"), "assassin")
			and OUTSIDE_ONLY.all(func(kind): return not world.can_deploy(world.zone_point("plaza"), kind)),
			"破口打开后，仍只有刺客能在城内空地部署")
		terrain.change(map[opening], false, 0.0, "test_close")
	check(reachable_from_beach(terrain, beach, true)[keep] == 1, "仅启用地道时可绕过外墙")
	var inner: Array = map.keep_passage
	terrain.change(map.gate_rect, true, 0.0, "test_open")
	terrain.change(inner, false, 0.0, "test_inner_closed")
	check(reachable_from_beach(terrain, beach, true)[keep] == 0, "主堡矮墙只有三格门洞可通行")


func check_view(world) -> void:
	var view := View.new()
	world.add_child(view)
	view.setup(world)
	var terrain: Map = world.terrain
	var art = view.field.grey_tide
	check(art != null, "v2 使用 T111 渲染管线")
	if art == null:
		return
	var mismatches := 0
	for i in terrain.land.size():
		var p := terrain.point(i)
		if art.land.is_dry(Vector2(p.x, p.z)) != (terrain.land[i] != 0):
			mismatches += 1
	check(mismatches == 0, "地面渲染与通行数据在格心一致，偏差 %d 格" % mismatches)
	for x in [0.0, float(terrain.width)]:
		for z in [0.0, float(terrain.depth)]:
			check(root.get_visible_rect().has_point(view.camera.unproject_position(Vector3(x, 0, z))),
				"最远镜头框住整图")
	var outside := Vector2(terrain.width + 3.0, -3.0)
	check(art.land.is_dry(outside) and art.land.height_at(outside) == float(terrain.cfg.cliff_height),
		"格网外延伸至崖顶陆地")
	check(art.get_node("MoonlitSea").mesh.size.x > terrain.width + 30.0, "海面覆盖最远镜头留白")
	check(art.get_node("GarrisonQuay").visible and art.get_node("GarrisonSkiff").visible, "码头与撤离船进入正式画面")
	view.free()


func check_tunnel() -> void:
	var scenario := make_probe()
	var world = scenario.w
	var entrance: Vector3 = world.terrain.vec(world.params.strategies.deploy_points.cave)
	check(world.deploy(entrance, "assassin"), "允许在地道外侧岸上投放刺客")
	scenario.add("shield", 1, Map.vec([5, 52]), "coast")
	var assassin = world.sides[0].units.front()
	check(assassin.route == "cave" and world.phase_b.can_cave(assassin), "默认路线选择能使用地道")
	for kind in ["ghost", "giant", "lich"]:
		check(not world.phase_b.can_cave(scenario.add(kind, 0, entrance, "coast", false)),
			kind + " 无法走刺客地道")
	for step in 300:
		world.simulate()
		if world.terrain.inside_city(assassin.nav_pos):
			break
	check(world.cave_transits == 1 and world.terrain.inside_city(assassin.nav_pos), "刺客从海滩进洞、到达港区仓库院")
	scenario.dispose()


func make_probe(overrides := {}) -> Scenario:
	var scenario := Scenario.new()
	scenario.configure("T113", "灰潮港 v2", 60.0, {}, Assets.NAVIGATION)
	scenario.make_world(overrides)
	return scenario


func measure_travel() -> void:
	var scenario := make_probe()
	var world = scenario.w
	var map: Dictionary = world.params.map
	var starts: Dictionary = world.params.strategies.deploy_points
	var gate: Array = world.passage("main", -0.5)
	var west: Array = world.passage("side")
	var barracks := Map.vec(map.barracks_anchor)
	var gap := Map.vec([map.keep_passage[0] + 1, map.keep_passage[1]])
	var keep: Vector3 = world.zone_point("keep")
	var dock := Map.vec(map.port)
	scenario.dispose()
	measure("beach_gate_ghost", "ghost", Map.vec(starts.main), gate[0], 8.0)
	measure("beach_gate_giant", "giant", Map.vec(starts.main), gate[0], 15.0)
	measure("beach_west_ghost", "ghost", Map.vec(starts.side), west[0], 15.0)
	measure("barracks_gate_shield", "shield", barracks, gate[1], 5.0)
	measure("barracks_west_shield", "shield", barracks, west[1], 14.0)
	measure("gate_keep_gap_ghost", "ghost", gate[1], gap, 10.0)
	measure("keep_dock_shield", "shield", keep, dock, 12.0, true)


func measure(id: String, kind: String, start: Vector3, goal: Vector3, target: float, retreat := false) -> void:
	var scenario := make_probe({"phase_b": {"enabled": false}, "structures": {"gate_auto_open": false}})
	var world = scenario.w
	var terrain: Map = world.terrain
	var faction := 1 if kind == "shield" else 0
	if faction == 0:
		scenario.add("shield", 1, Map.vec([5, 52]), "coast")
	var traveler = scenario.add(kind, faction, start, terrain.zone_at(start), faction == 1)
	var plan := Metrics.path_points(terrain, start, goal)
	check(not plan.is_empty(), id + " 有可执行的寻路结果")
	var distance := 0.0
	if terrain.line_clear(start, goal):
		distance = scenario.flat(start, goal)
	else:
		for i in range(1, plan.size()):
			distance += scenario.flat(plan[i - 1], plan[i])
	if retreat:
		world.win("keep_retreat")
		world.start_retreat()
	elif faction == 0:
		traveler.route = "probe"
		world.params.map.routes.probe = [[floori(goal.x), floori(goal.z)]]
	else:
		traveler.anchor = goal
	var walked := 0.0
	var arrived := false
	for step in 1800:
		var previous: Vector3 = traveler.nav_pos
		world.simulate()
		walked += scenario.flat(previous, traveler.nav_pos)
		arrived = world.escaped == 1 if retreat else scenario.flat(traveler.nav_pos, goal) <= traveler.arrival_radius
		if arrived:
			break
	check(arrived, id + " 固定步模拟按时抵达")
	print("T113 TIME %s %s start=(%.1f,%.1f) goal=(%.1f,%.1f) %.3f cells / %.2f = %.3f s; sim %.3f s, %.3f cells; target %.1f s" % [
		id, kind, start.x, start.z, goal.x, goal.z, distance, traveler.speed, distance / traveler.speed, world.time, walked, target])
	scenario.dispose()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
