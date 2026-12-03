extends "behavior_scenario.gd"

const View := preload("../siege_view.gd")
const Death := preload("../units3d/death_timing.gd")
const Occlusion := preload("../camera/building_occlusion.gd")
const Blood := preload("../units3d/battle_blood.gd")
const Units3D := preload("../battle_units3d.gd")
const FRAME := 1.0 / 60.0
const WALL_POINT := Vector3(56.5, 0, 44.68)
const WALL_NAME := "WallSegment_54_45"
const MELEE_POINT := Vector3(68.0, 0, 53.2)

var view: View


func run_headless() -> Array:
	fixture = Assets.NAVIGATION
	make_world()
	view = View.new()
	Engine.get_main_loop().root.add_child(view)
	view.setup(w)
	match label:
		"D01": check_dissolve()
		"D02": check_blood()
		"O01": check_occlusion()
		"O02": check_switch_rate()
		"S01": check_speed()
	return failures


func check_dissolve() -> void:
	view.setup_feedback()
	var undead = add("ghost", 0, MELEE_POINT, "approach")
	check(undead != null, "需要可重组的丧尸夹具")
	var model := view.units3d.model_for(undead)
	var batch := model.body
	batch.sample_custom_data = true
	view.refresh_units(1.0)
	var live_pose := batch.sampled_custom_data.g
	undead.die(null)
	var land := Death.landing_time(undead.id)
	var previous := 0.0
	var max_step := 0.0
	var sparks := 0
	var flame_start := -1.0
	var flame_end := 0.0
	var overlap := false
	var feet: Vector3 = batch.sampled_transform.origin
	var max_slide := 0.0
	var bone_error := 0.0
	for frame in 121:
		w.time = frame * FRAME
		view.refresh_units(1.0)
		if batch.count > 0:
			var sample := batch.sampled_custom_data
			var pose := batch.sampled_transform
			var offset := pose.origin - feet
			max_slide = maxf(max_slide, Vector2(offset.x, offset.z).length())
			check(sample.a + 0.00001 >= previous, "溶解进度须逐帧单调不减")
			max_step = maxf(max_step, sample.a - previous)
			previous = sample.a
			if w.time < float(Death.SETTINGS.freeze_seconds):
				check(is_equal_approx(sample.g, live_pose) and sample.b > 1.0,
					"最后一击应在原姿势短暂闪白")
			if w.time < land:
				check(is_zero_approx(sample.a), "身体须先完成倒地")
			if sample.a > 0.46 and view.units3d.bone_piles.count > 0:
				overlap = true
				var center := pose * model.death_center
				var bone := view.units3d.deaths[undead.id].bone_origin
				bone_error = maxf(bone_error, Vector2(center.x - bone.x, center.z - bone.z).length())
		sparks += view.feedback.sparks_visible
		if view.feedback.flames_visible > 0:
			if flame_start < 0.0:
				flame_start = w.time
			flame_end = w.time
	check(not undead.alive and undead.hp == 0 and undead.death_at == 0.0, "死亡动画期间模拟结果应已生效")
	check(previous > 0.96 and max_step < 0.021 and batch.count == 0 and not view.actors.has(undead.id),
		"溶解须连续完成并释放身体和角色节点")
	check(sparks > 0 and flame_start > land and flame_end < 1.8 and view.feedback.death_particles.is_empty(),
		"少量火星与收尾火苗须及时回收")
	check(overlap and view.units3d.bone_piles.count == 1, "骨堆须随溶解露出，并保留到重组")
	check(max_slide <= 0.3 and bone_error < 0.05, "倒地脚下支点位移不超过 0.3 格，骨堆贴合溶解中的上身")
	undead.reassemble()
	view.refresh_units(1.0)
	check(view.units3d.bone_piles.count == 0, "重组后释放骨堆实例")
	note("倒地完成 %.3fs · 溶解单帧最大增量 %.4f · 火星可见实例累计 %d · 收尾 %.3f–%.3fs" %
		[land, max_step, sparks, flame_start, flame_end])
	note("倒地支点最大平移 %.3f 格 · 骨堆与消溶上身的平面误差 %.3f 格" % [max_slide, bone_error])

	var directions := {}
	var delays := {}
	var source = add("shield", 1, MELEE_POINT + Vector3.FORWARD * 2.0, "approach")
	for i in 30:
		var zombie = add("ghost", 0, MELEE_POINT + Vector3.RIGHT * i * 0.10, "approach")
		zombie.die(source)
		var corpse := view.units3d.deaths[zombie.id]
		directions[snappedf(corpse.direction.x, 0.02)] = true
		delays[snappedf(Death.delay_for(zombie.id), 0.01)] = true
		check(corpse.direction.z > 0.0 and Death.delay_for(zombie.id) < 0.12,
			"倒向须背离攻击者，错开时间须落在 0–0.12 秒内")
	var particles := 30 * (int(Death.SETTINGS.spark_count) + 1)
	check(directions.size() >= 8 and delays.size() >= 8 and view.feedback.death_particles.size() == particles,
		"同帧三十具的倒向、延迟要分散，每具使用四颗火星及一缕火苗")
	w.time += 0.80
	view.refresh_units(1.0)
	check(view.units3d.visible_count == 32 and view.feedback.death_batch.count > 30,
		"同帧死亡须继续使用身体和火星 MultiMesh")
	note("同帧 30 具 · 入池 %d 粒子 · 0.8s 同批 %d 可见粒子" %
		[view.feedback.death_peak, view.feedback.death_batch.count])


func check_blood() -> void:
	var dock := Vector3(60.5, 0, 33.5)
	var guard = add("shield", 1, dock, "harbor")
	guard.die(null)
	var batch := view.units3d.model_for(guard).body
	batch.sample_custom_data = true
	var land := Death.landing_time(guard.id)
	w.time = land + 0.53
	view.refresh_units(1.0)
	var settled := batch.sampled_transform.origin
	check(batch.count > 0 and is_zero_approx(batch.sampled_custom_data.r), "守军倒地后停留半秒")
	w.time = land + 0.74
	view.refresh_units(1.0)
	var sinking := batch.sampled_transform.origin
	check(batch.count > 0 and is_zero_approx(batch.sampled_custom_data.a)
		and batch.sampled_custom_data.r < -0.4 and settled.y - sinking.y > 0.25, "守军压暗、整体下沉")
	w.time = land + 0.90
	view.refresh_units(1.0)
	check(batch.count > 0 and is_zero_approx(batch.sampled_custom_data.a)
		and settled.y - batch.sampled_transform.origin.y > 0.60, "守军在 0.4 秒内沉过地面")
	w.time = 0.0
	var drowned = add("shield", 1, dock, "harbor")
	# Spawn snaps to dry ground. Reproduce the position carried by a drowning death.
	drowned.nav_pos = Vector3(65.5, w.terrain.water_height, 33.5)
	drowned.previous_pos = drowned.nav_pos
	check(not w.terrain.is_land_at(drowned.nav_pos), "涉水夹具实际位于水面")
	drowned.die(null)
	w.time = 1.57
	view.refresh_units(1.0)
	var blood := view.blood
	check(view.units3d.visible_count == 0 and view.actors.is_empty() and blood.batch.visible_instance_count == 1,
		"守军 1.57 秒后无身体，码头有且仅有一个血迹")
	if blood.visible_stains.is_empty():
		return
	var stamp := blood.visible_stains.front() as Blood.Stain
	var surface: Vector3 = view.field.walking_surface(dock)
	check(is_equal_approx(stamp.pose.origin.y - surface.y, Blood.LIFT)
		and Blood.LIFT >= 0.03 and Units3D.SHADOW_LIFT - Blood.LIFT >= 0.03,
		"血迹与码头及单位阴影至少留出 0.03 格")
	blood.update(stamp.ready_at + 59.99)
	check(is_equal_approx(stamp.opacity, 1.0), "60 秒前保持完整")
	blood.update(stamp.ready_at + 61.5)
	var middle := stamp.opacity
	check(middle > 0.0 and middle < 1.0, "60 秒时开始三秒淡出")
	blood.update(stamp.ready_at + 63.01)
	check(blood.batch.visible_instance_count == 0, "淡出结束后回收")

	var styles := {}
	var limit := int(blood.config.limit)
	w.time = stamp.ready_at + 63.01
	var ready_at: float = w.time + float(view.view_params.death.fall_seconds)
	for i in 200:
		var unit = add("shield", 1, MELEE_POINT + Vector3.RIGHT * i * 0.01, "approach")
		unit.die(null)
	for stain in blood.waiting:
		styles[stain.style] = true
	w.time = ready_at + 0.1
	view.refresh_units(1.0)
	check(batch.count == 200, "200 具守军身体共用盾兵批次")
	check(styles.size() >= 3 and blood.get_child_count() == 1 and blood.batch.visible_instance_count == limit
		and blood.waiting.size() == 50, "200 次死亡须覆盖三种变体、一个批次和 150 上限")
	if blood.visible_stains.size() < 51 or blood.waiting.is_empty():
		return
	var oldest := blood.visible_stains.front() as Blood.Stain
	var replacement := blood.waiting.back() as Blood.Stain
	check(oldest.fade_at == w.time and blood.visible_stains[49].fade_at == w.time
		and blood.visible_stains[50].fade_at > w.time, "仅最旧的 50 个槽先淡出")
	w.time += 3.01
	view.refresh_units(1.0)
	check(blood.batch.visible_instance_count == limit and blood.waiting.is_empty()
		and oldest not in blood.visible_stains and blood.visible_stains.back() == replacement,
		"回收旧槽后补齐新血迹，维持上限")
	note("血迹三种变体 · 淡出中点 alpha %.3f · 同屏峰值 %d/%d" % [middle, blood.peak_count, limit])


func check_occlusion() -> void:
	var unit = add("ghost", 0, WALL_POINT, "barracks")
	view.camera.set_pose(WALL_POINT, view.camera.full_size)
	sample_blocker(WALL_NAME, 0.0, 0.2)
	var wall := find_blocker(WALL_NAME)
	if wall == null:
		return
	view.occlusion.clock = 1.2
	view.refresh_units(1.0)
	move(unit, WALL_POINT + Vector3.BACK * 4.0)
	view.occlusion.clock = 1.69
	view.refresh_units(1.0)
	check(wall.opacity <= 0.4, "最后一个单位离开后 0.5 秒内仍保持透明")
	view.occlusion.clock = 1.71
	view.refresh_units(1.0)
	view.occlusion.clock = 1.85
	view.refresh_units(1.0)
	check(wall.opacity > 0.35 and wall.opacity < 1.0, "离开后逐渐恢复")
	view.occlusion.clock = 2.16
	view.refresh_units(1.0)
	check(is_equal_approx(wall.opacity, 1.0), "0.3 秒恢复到不透明")

	# View the keep lengthwise to position the unit on the inner courtyard side.
	var keep_point := Vector3(39.60, 0, 16.55)
	move(unit, keep_point)
	view.camera.rotation.y = PI * 0.5
	view.camera.update_bounds()
	view.camera.set_pose(keep_point, view.camera.closest_size)
	sample_blocker("Keep", 2.5, 2.7)


func sample_blocker(name: String, start: float, finished: float) -> void:
	var target := find_blocker(name)
	check(target != null, "地图须把 %s 单独注册" % name)
	if target == null:
		return
	view.occlusion.clock = start
	view.refresh_units(1.0)
	view.occlusion.clock = finished
	view.refresh_units(1.0)
	var opaque := 0
	for blocker in view.occlusion.blockers:
		opaque += int(is_equal_approx(blocker.opacity, 1.0))
	check(target.opacity <= 0.4 and opaque == view.occlusion.blockers.size() - 1,
		"%s 须在 0.2 秒内单独变透明" % name)
	if target.opacity <= 0.4:
		check(is_equal_approx(float(target.mesh.get_instance_shader_parameter("occlusion_opacity")), target.opacity),
			"材质实例必须收到遮挡透明度")
	note("%s · 透明度 %.3f · %d/%d 个其他物体不透明" %
		[name, target.opacity, opaque, view.occlusion.blockers.size() - 1])


func check_switch_rate() -> void:
	var line: Array = []
	for i in 12:
		line.append(add("shield" if i % 2 == 0 else "ghost", i % 2, WALL_POINT, "barracks"))
	var switches := 0
	var restores := 0
	var shortest := INF
	var previous := {}
	for frame in 601:
		var now := frame * FRAME
		view.occlusion.clock = now
		for i in line.size():
			var x := 50.4 + fposmod(now * 2.8, 13.2) - i * 0.36
			var z := WALL_POINT.z - (0.5 + 0.5 * sin(now * TAU / 1.25)) * 1.7
			move(line[i], Vector3(x, 0, z))
		view.refresh_units(1.0)
		for blocker in view.occlusion.blockers:
			if blocker.last_switch != now:
				continue
			if previous.has(blocker):
				shortest = minf(shortest, now - float(previous[blocker]))
			previous[blocker] = now
			switches += 1
			restores += int(not blocker.faded)
	check(switches > 4 and restores > 1 and shortest >= 1.0 - 0.000001,
		"10 秒沿城墙移动须覆盖显隐且同一物体任意两次切换至少相隔一秒")
	note("%d 次切换 · %d 次恢复 · 同物体最短间隔 %.3fs" % [switches, restores, shortest])


func find_blocker(name: String) -> Occlusion.Blocker:
	for blocker in view.occlusion.blockers:
		if blocker.mesh.name == name:
			return blocker
	return null


func move(unit, where: Vector3) -> void:
	where.y = w.terrain.height_at(where)
	unit.nav_pos = where
	unit.previous_pos = where


func check_speed() -> void:
	add("shield", 1, Vector3(45, 0, 22), "keep")
	w.headless = false
	w.result_printed = true
	w.set_simulation_speed(1.0)
	var normal := measure_speed()
	view.hud.speed_button.pressed.emit()
	var button_fast := measure_speed()
	view.hud.speed_button.pressed.emit()
	var button_normal := measure_speed()

	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	view._unhandled_input(tab)
	var tab_fast := measure_speed()
	view._unhandled_input(tab)
	var tab_normal := measure_speed()
	check(absf(normal - 2.0) <= 0.2 and not w.finished, "交互固定步基线须在 2 秒里增加约 2 秒")
	for seconds in [button_fast, tab_fast]:
		check(absf(seconds / normal - 2.0) <= 0.2, "每种输入都须将模拟时间提高到 2× ±10%")
	for seconds in [button_normal, tab_normal]:
		check(absf(seconds / normal - 1.0) <= 0.1, "使用相同输入再次切换后恢复 1× ±10%")
	note("同样 2s 输入 · 基线 %.3fs · 按钮 %.3fs / %.3fs · Tab %.3fs / %.3fs" %
		[normal, button_fast, button_normal, tab_fast, tab_normal])


func measure_speed() -> float:
	var before: float = w.time
	for i in 120:
		w._process(FRAME)
	return w.time - before


func dispose() -> void:
	view.free()
	super.dispose()
