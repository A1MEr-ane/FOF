extends "behavior_scenario.gd"

const View := preload("../siege_view.gd")
const COSTS := {"ghost": 5, "assassin": 15, "giant": 60, "lich": 25}
const OLD_CURVE := [[0.0, 1.1], [0.5, 1.55], [0.8, 2.4], [1.0, 3.3]]
const FOCUS := Vector3(46.0, 0.0, 51.5)

var view: View


func run_headless() -> Array:
	match label:
		"N01": check_deployment()
		"N02": check_regeneration()
		"R01": check_frenzy()
	return failures


func attach_view() -> void:
	view = View.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.setup(w)


func check_deployment() -> void:
	make_world({"economy": {"initial": 105, "capacity": 105}})
	attach_view()
	var n := 0
	for kind: String in COSTS:
		var before: float = w.fire
		var expected: int = COSTS[kind]
		check(w.deploy(cell(40 + n, 41), kind, "main"), "%s 应能在海滩部署" % kind)
		check(is_equal_approx(before - w.fire, expected), "%s 应扣除 %d 冥火" % [kind, expected])
		check(view.unit_cards[kind].cost == str(expected), "%s 卡面的消耗必须与扣费一致" % kind)
		n += 1
	check(is_zero_approx(w.fire), "四种兵消耗合计 105 冥火")
	note("丧尸 5 · 刺客 15 · 巨人 60 · 巫妖 25")


func check_regeneration() -> void:
	make_world()
	check(w.params.economy.initial == 70 and w.params.economy.capacity == 100, "生产开局冥火与上限沿用 70/100")
	check(w.params.economy.regen_curve.size() == OLD_CURVE.size(), "恢复曲线须保留原四档")
	var night := float(w.params.simulation.night_seconds)
	var dt := float(w.params.simulation.step)
	var current: Array = w.params.economy.regen_curve
	# Compare actual gains at 30-second windows through all ramp segments.
	# Raise the fixture cap so that a late-night interval can be measured.
	w.params.economy.capacity = 1000
	for start: float in [0.0, night * 0.5 - 15.0, night * 0.8 - 15.0, night - 30.0]:
		var gains: Array[float] = []
		for curve: Array in [OLD_CURVE, current]:
			w.params.economy.regen_curve = curve
			w.fire = 0.0
			for i in roundi(30.0 / dt):
				w.time = start + (i + 1) * dt
				w.regenerate(dt)
			gains.append(w.fire)
		check(absf(gains[1] / gains[0] - 2.0) <= 0.04, "%.0f 秒开始的 30 秒恢复量应为两倍 ±2%%" % start)
		note("%.0f 秒起 · %.3f → %.3f 冥火" % [start, gains[0], gains[1]])


func check_frenzy() -> void:
	fixture = Assets.NAVIGATION
	make_world()
	var inside = add("ghost", 0, FOCUS, "approach")
	var leaving = add("assassin", 0, FOCUS + Vector3.RIGHT, "approach")
	var outside = add("giant", 0, FOCUS + Vector3.RIGHT * 6.0, "approach")
	attach_view()
	if view.feedback == null:
		view.setup_feedback()
	var body = view.units3d.models.ghost.body
	var stealth = view.units3d.models.assassin.stealth
	var outsider = view.units3d.models.giant.body
	for batch in [body, stealth, outsider]:
		batch.sample_custom_data = true
	check(w.cast_spell(FOCUS), "应能通过正式入口施放狂化")
	w.time = 0.10
	view.refresh()
	check(view.frenzy_fields.size() == 1, "施放后 0.2 秒内须创建地面光圈")
	if view.frenzy_fields.has(0):
		var ring: MeshInstance3D = view.frenzy_fields[0].mesh
		var material := ring.material_override as ShaderMaterial
		check(ring.visible and ring.mesh != null and ring.mesh.get_surface_count() == 1
			and float(material.get_shader_parameter("cast_progress")) > 0.0, "地环须绘制网格并向外扩张")
	check(body.sampled_custom_data.r > 0.0 and stealth.sampled_custom_data.r > 0.0
		and outsider.sampled_custom_data.r == 0.0, "模型 MultiMesh 只为范围内的狂化单位传入叠色")
	check(is_equal_approx(inside.move_scale(), float(w.params.spell.frenzy.speed_scale))
		and is_equal_approx(inside.attack_scale(), float(w.params.spell.frenzy.attack_scale))
		and outside.move_scale() == 1.0, "用于位移与攻击计时的模拟加速倍率应与配置一致")
	w.time = 0.5
	view.refresh()
	check(view.feedback.active.any(func(p): return p.kind == view.feedback.ParticleKind.FRENZY),
		"狂化怒气须从战斗反馈粒子池发出")
	leaving.nav_pos = outside.nav_pos
	leaving.previous_pos = leaving.nav_pos
	w.time = 0.79
	view.refresh()
	check(stealth.sampled_custom_data.r == 0.0 and body.sampled_custom_data.r > 0.0,
		"离圈 0.3 秒内须清除叠色，圈内单位继续脉动")
	var until := float(w.params.spell.frenzy.seconds)
	w.time = until - 0.1
	view.refresh()
	w.time = until + 0.25
	view.refresh()
	check(view.frenzy_fields.is_empty() and body.sampled_custom_data.r == 0.0
		and stealth.sampled_custom_data.r == 0.0 and outsider.sampled_custom_data.r == 0.0,
		"效果结束后 0.3 秒内地环与叠色全部回收")
	note("另外运行 --render-k01 --frenzy 检测施法期间的逐帧亮度")


func dispose() -> void:
	if view != null:
		view.free()
		view = null
	super.dispose()
