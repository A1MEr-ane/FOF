extends "behavior_scenario.gd"

const View := preload("../siege_view.gd")
const FullMap := preload("../map_style/full_map.tscn")
const FootSamples := preload("foot_samples.gd")
const ELEVATION := "res://attempts/single_battle/tests/fixtures/elevation_test.json"
const HARBOR_FOCUS := Vector3(62.0, 0, 34.0)
const GATE_FOCUS := Vector3(46, 0, 48.5)
const SLOPE_FOCUS := Vector3(29.5, 0, 33.5)
const BRIDGE_FOCUS := Vector3(17, 0, 33.5)
const MELEE_FOCUS := Vector3(70.0, 0, 53.2)
const MELEE_LANE_SPACING := 0.43
const STEP := 1.0 / 30.0
const POSITION_NOISE_SQ := 1.0e-10
const DEPTH_GAP := 0.03
const BASELINE_MELEE_WIDTH := 0.15219

var view: View
var contact := -1.0
var combatants := 0
var participants := 0
var width := 0.0
var previous_steps: Array[Vector2] = []
var reversals: PackedInt32Array
var facing_history: Array[Array] = []
var turnbacks := 0
var height_samples := 0
var lowest := INF
var min_dock_gap := INF
var min_skiff_gap := INF
var min_ground_gap := INF
var max_slots := 0


func build() -> void:
	match label:
		"J01": make_v2()
		"J02", "J03": build_gate()
		"J04": build_walk(false)
		"J05": build_melee()


func make_v2(overrides: Dictionary = {}) -> void:
	fixture = Assets.NAVIGATION
	make_world(overrides)


func build_gate() -> void:
	make_v2({"structures": {"gate_auto_open": false}})
	w.director.next_think = INF
	for i in 20:
		var x := (i % 4 - 1.5) * 0.42
		var row := floorf(i / 4.0) * 0.44
		add("ghost", 0, GATE_FOCUS + Vector3(x, 0, 2.75 + row), "approach")
		add("shield", 1, GATE_FOCUS + Vector3(x, 0, 0.0 - row * 0.12), "approach")
	prepare_samples()


func build_walk(bridge: bool) -> void:
	fixture = Assets.NAVIGATION if bridge else ELEVATION
	make_world()
	w.director.next_think = INF
	if not bridge:
		w.terrain.gate_open = true
		w.terrain.gate_broken = true
		w.terrain.change(w.params.map.gate_rect, true, 0, "j04_open_gate")
	for i in 50:
		var lane := (i % 5 - 2) * (0.48 if bridge else 0.54)
		var row := floorf((i % 25 if bridge else i) / 5.0) * 0.44
		var start: Vector3
		var goal: Vector3
		if not bridge:
			start = Vector3(29.2 + lane, 0, 36.25 + row)
			goal = Vector3(start.x, 0, 25.2)
		elif i < 25:
			start = Vector3(11.5 - row, 0, BRIDGE_FOCUS.z + lane)
			goal = Vector3(19.4, 0, start.z)
		else:
			start = Vector3(20.5 + lane, 0, 36.9 + row)
			goal = Vector3(start.x, 0, 34.05)
		var soldier = add("shield", 1, start, "highland" if bridge else "coast")
		soldier.anchor = goal


func build_melee() -> void:
	# Point orders converge along the same axis on open terrain. Dispatch is
	# paused so the controlled meeting measures local combat rather than relief.
	make_v2({"map": {"routes": {"main": [[60, 53]]}}})
	w.director.next_think = INF
	for i in 20:
		var offset := i * MELEE_LANE_SPACING
		add("ghost", 0, MELEE_FOCUS + Vector3(2.15 + offset, 0, 0), "approach")
		var shield = add("shield", 1, MELEE_FOCUS - Vector3(2.15 + offset, 0, 0), "approach")
		shield.anchor = MELEE_FOCUS + Vector3(5.6, 0, 0)
		# Prevent an early wipe so the 5-second sample measures where
		# both columns fight, even when one side wins the first exchanges.
		shield.hp = 8.0
		w.sides[0].units.back().hp = 8.0


func prepare_samples() -> void:
	previous_steps.resize(w.units.size())
	reversals.resize(w.units.size())
	for u in w.units:
		facing_history.append([])


func attach_view(parent: Node) -> void:
	view = View.new()
	parent.add_child(view)
	w.view = view
	view.setup(w)


func run_headless() -> Array:
	if label == "J01":
		build()
		check_harbor()
		return failures
	if label in ["J02", "J03", "J04"]:
		build()
		if label == "J04":
			walk_sample(false)
			dispose()
			build_walk(true)
			walk_sample(true)
			check(height_samples >= 5000 and lowest >= -0.03, "行走足底低于表面 0.03 格或没有充分采样")
		else:
			if label == "J03":
				attach_view(Engine.get_main_loop().root)
			for tick in 300:
				w.simulate()
				observe()
			evaluate_gate()
		return failures
	return super.run_headless()


func observe() -> void:
	if label == "J05":
		sample_melee()
		return
	if label not in ["J02", "J03"]:
		return
	if label == "J03":
		view.refresh_units(1.0)
	for u in w.units:
		if not u.alive:
			previous_steps[u.id] = Vector2.ZERO
			facing_history[u.id].clear()
			continue
		var step := Vector2(u.nav_pos.x - u.previous_pos.x, u.nav_pos.z - u.previous_pos.z)
		var previous := previous_steps[u.id]
		if step.length_squared() > POSITION_NOISE_SQ and previous.length_squared() > POSITION_NOISE_SQ 				and step.normalized().dot(previous.normalized()) < cos(deg_to_rad(150.0)):
			reversals[u.id] += 1
		previous_steps[u.id] = step
		if label == "J03":
			sample_turn(u)


func sample_turn(u) -> void:
	var history := facing_history[u.id]
	var target = u.brain.target if u.brain.attack.active else u.enemy
	var target_id: int = -1 if target == null else target.id
	var yaw := float(view.actors[u.id].get("yaw", atan2(u.facing.x, u.facing.z)))
	if not history.is_empty() and history.back().y != target_id:
		history.clear()
	# Both opposing swings must fit within this 0.5 s window.
	for middle in range(1, history.size()):
		var second := angle_difference(history[middle].x, yaw)
		if absf(second) <= PI * 0.5:
			continue
		for start in middle:
			var first := angle_difference(history[start].x, history[middle].x)
			if absf(first) > PI * 0.5 and first * second < 0:
				turnbacks += 1
				history.clear()
				break
		if history.is_empty():
			break
	history.append(Vector2(yaw, target_id))
	if history.size() > 15:
		history.pop_front()


func evaluate_gate() -> void:
	if label == "J02":
		var total := 0
		var worst := 0
		for count in reversals:
			total += count
			worst = maxi(worst, count)
		var mean_rate: float = float(total) / (w.units.size() * w.time)
		var worst_rate: float = float(worst) / w.time
		note("seed %d，%.3fs，反转 %d 次，平均 %.4f 次/兵/s，最高 %.4f 次/s" % [w.seed_value, w.time, total, mean_rate, worst_rate])
		check(mean_rate <= 0.5 and worst_rate <= 2.0, "相邻步位移反转超标")
	else:
		note("seed %d，%.3fs，半秒内朝向往返 %d 次" % [w.seed_value, w.time, turnbacks])
		check(turnbacks == 0, "同一攻击目标下模型朝向半秒内往返超过 90°")


func walk_sample(bridge: bool) -> void:
	attach_view(Engine.get_main_loop().root)
	var model = view.units3d.models.shield
	var clip: Vector2i = model.clips.walk
	if not bridge:
		var minimum_baked := INF
		for kind in view.units3d.models:
			var candidate = view.units3d.models[kind]
			var atlas: Image = candidate.atlas.get_image()
			for name: String in candidate.clips:
				if name != "walk" and not name.begins_with("run_"):
					continue
				var feet := FootSamples.lowest_rows(candidate.mesh, atlas, candidate.clips[name])
				var min_foot := float(Array(feet).min()) * float(candidate.scale_factor)
				minimum_baked = minf(minimum_baked, min_foot)
				note("%s %s 步态局部最低高度 %.5f" % [kind, name, min_foot])
		check(minimum_baked >= -0.03, "全部兵种的步态最低高度须在容差内")
	var foot_rows := FootSamples.lowest_rows(model.mesh, model.atlas.get_image(), clip)
	var terrain_faces: Array[PackedVector3Array] = []
	if bridge:
		var mesh: MeshInstance3D = view.field.grey_tide.get_node("OpenBattlePositions")
		for triangle in horizontal_faces(mesh, Vector3.UP):
			if triangle[0].x >= 13.5 and triangle[0].x <= 23.0 and triangle[0].y <= 1.065:
				terrain_faces.append(triangle)
	var minima := [INF, INF]
	var samples := [0, 0]
	for frame in 600:
		if frame % 2 == 0:
			w.simulate()
		var alpha := 0.5 if frame % 2 == 0 else 1.0
		view.refresh_units(alpha)
		for u in w.units:
			if view.pose_for(u, true) != "walk":
				continue
			var point: Vector3 = u.previous_pos.lerp(u.nav_pos, alpha)
			var surface_y: float = w.terrain.height_at(point)
			var surface := 0
			if bridge:
				surface = int(u.id >= 25)
				if (surface == 0 and (point.x < 14 or point.x >= 19)) \
						or (surface == 1 and (point.z < 35 or point.z >= 35.75 or absf(point.x - 20.5) > 1.25)):
					continue
				surface_y = height_at(terrain_faces, point, surface_y)
			elif not w.terrain.on_ramp(point):
				continue
			var phase := view.model_phase(u, "walk", w.time, float(w.params.view.sprite_heights.shield), alpha)
			var row := phase * clip.y
			var foot_y := lerpf(foot_rows[floori(row)], foot_rows[ceili(row)], fposmod(row, 1.0)) * float(model.scale_factor)
			var actor: Node3D = view.actors[u.id].root
			var clearance := actor.position.y + foot_y - surface_y
			minima[surface] = minf(minima[surface], clearance)
			samples[surface] += 1
	for surface in (2 if bridge else 1):
		var name: String = ["桥面", "台阶"][surface] if bridge else "坡地"
		check(samples[surface] > 0, "%s必须有真实行走采样" % name)
		height_samples += samples[surface]
		lowest = minf(lowest, minima[surface])
		note("seed %d，10s，%s足底最小差 %.5f 格，%d 单位帧" %
			[w.seed_value, name, minima[surface], samples[surface]])


func sample_melee() -> void:
	var positions := PackedFloat32Array()
	var living := 0
	for u in w.units:
		max_slots = maxi(max_slots, u.melee_slots.size())
		if not u.alive:
			continue
		living += 1
		if u.can_see_enemy(u.enemy) and u.distance_to(u.enemy.nav_pos) <= u.radius + u.enemy.radius + u.brain.range_():
			positions.append(u.nav_pos.z - MELEE_FOCUS.z)
	if contact < 0.0 and not positions.is_empty():
		contact = w.time
	combatants = living
	participants = positions.size()
	var center := 0.0
	for x in positions:
		center += x
	center /= maxi(1, participants)
	var variance := 0.0
	for x in positions:
		variance += (x - center) ** 2
	width = sqrt(variance / maxi(1, participants))


func early_done() -> bool:
	return label == "J05" and contact >= 0.0 and w.time + 0.000001 >= contact + 5.0


func evaluate() -> void:
	var share := float(participants) / maxi(1, combatants)
	note("seed %d，接触 %.3fs，采样 %.3fs，参战 %d/%d（%.2f%%），横向标准差 %.5f 格" %
		[w.seed_value, contact, w.time, participants, combatants, share * 100.0, width])
	check(early_done() and share >= 0.60, "接触后 5 秒至少 60%% 的存活单位应有射程内目标")
	check(width >= BASELINE_MELEE_WIDTH * 2.0, "近战横向标准差必须达到修前的两倍")
	check(max_slots == 3, "夹具必须触发近战槽位上限，任何目标最多开放三个槽")
	note("最大单目标占槽 %d" % max_slots)


func check_harbor() -> void:
	var art = FullMap.instantiate()
	Engine.get_main_loop().root.add_child(art)
	art.setup(w.params.map, w.params.phase_b.breakable_walls)
	var quay_faces := horizontal_faces(art.get_node("GarrisonQuay"), Vector3.UP)
	var skiff_faces := horizontal_faces(art.get_node("GarrisonSkiff"), Vector3.UP)
	var water: float = art.land.water_mesh.position.y
	var ground: float = w.params.map.base_height
	for z in range(28, 45):
		var point := Vector3(60.5, 0, z + 0.44)
		var heights := sample_heights(quay_faces, point)
		if heights.size() != 2:
			note("断面 %s 的向上三角面 %s，码头向上三角面总数 %d" % [point, heights, quay_faces.size()])
			check(false, "码头断面必须覆盖基础和铺面")
			break
		min_dock_gap = minf(min_dock_gap, absf(heights[1] - heights[0]))
		min_ground_gap = min(min_ground_gap, absf(heights[0] - ground), absf(heights[1] - ground),
			absf(heights[0] - water), absf(heights[1] - water), absf(ground - water))
	for triangle in skiff_faces:
		min_skiff_gap = minf(min_skiff_gap, absf(triangle[0].y - water))
	note("seed %d，t=0，码头基础/铺面最小差 %.5f，码头/地面/水面 %.5f，船/水面 %.5f；阴影为材质贴图" %
		[w.seed_value, min_dock_gap, min_ground_gap, min_skiff_gap])
	check(min_dock_gap >= DEPTH_GAP and min_ground_gap >= DEPTH_GAP and min_skiff_gap >= DEPTH_GAP,
		"港区的重叠向上表面至少间隔 %.2f 格" % DEPTH_GAP)
	art.free()


static func horizontal_faces(node: MeshInstance3D, normal: Vector3) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var vertices := node.mesh.get_faces()
	for i in range(0, vertices.size(), 3):
		var a := node.transform * vertices[i]
		var b := node.transform * vertices[i + 1]
		var c := node.transform * vertices[i + 2]
		if (c - a).cross(b - a).normalized().dot(normal) > 0.9999:
			out.append(PackedVector3Array([a, b, c]))
	return out


static func sample_heights(faces: Array[PackedVector3Array], p: Vector3) -> PackedFloat32Array:
	var heights := PackedFloat32Array()
	for face in faces:
		if Geometry2D.point_is_inside_triangle(Vector2(p.x, p.z), Vector2(face[0].x, face[0].z),
				Vector2(face[1].x, face[1].z), Vector2(face[2].x, face[2].z)):
			heights.append(face[0].y)
	return heights


static func height_at(faces: Array[PackedVector3Array], p: Vector3, ground: float) -> float:
	for height in sample_heights(faces, p):
		ground = maxf(ground, height)
	return ground


func dispose() -> void:
	if view != null:
		view.free()
		view = null
		w.view = null
	super.dispose()
