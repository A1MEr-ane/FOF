extends "behavior_scenario.gd"

const View := preload("../siege_view.gd")
const FOCUS := Vector3(46.0, 0.0, 51.5)
const UNITS := 200
const SECONDS := 10
const FPS := 60
const FRAME_TIME := 1.0 / FPS
const JUMP := 0.04
const MAX_JUMPS_PER_SECOND := 0.5
const CROWD_SHOT_FRAME := 87
const FRENZY_CAST_FRAME := 90
const CROWD_SHOTS := ["01-crowd-a.png", "01-crowd-b.png", "01-crowd-c.png", "01-crowd-d.png"]

var view: View
var drawn_units_match := true
var first_count := 0
var peak_blood := 0
var frenzy_cast := false


func run_headless() -> Array:
	var parent := (Engine.get_main_loop() as SceneTree).root
	match label:
		"K01":
			begin_crowd(parent)
			for frame in SECONDS * FPS:
				sample_crowd(frame)
			check_crowd()
			note("无头已核对夹具与批次；屏幕亮度用 tools/verify/single_battle.sh --render-k01 验证")
		"K02":
			check_hit_tints(parent)
		"K03", "K04":
			fixture = Assets.NAVIGATION
			# Retain coverage of fractional prices and affordability thresholds.
			make_world({"units": {"assassin": {"cost": 17.5}, "giant": {"cost": 30.0},
				"lich": {"cost": 22.5}}}, false, true)
			attach_view(parent)
			if label == "K03":
				check_hud_opacity(parent.get_tree())
			else:
				check_prices()
	return failures


func begin_crowd(parent: Node) -> void:
	build_crowd()
	attach_view(parent)
	if view.feedback == null:
		view.setup_feedback()
	view.camera.set_pose(FOCUS, view.camera.closest_size)


func build_crowd() -> void:
	fixture = Assets.NAVIGATION
	make_world({"structures": {"gate_auto_open": false}, "units": {
		"ghost": {"hp": 2.4}, "shield": {"hp": 2.4},
	}})
	w.director.next_think = INF
	for i in UNITS / 2:
		var x := (i % 20 - 9.5) * 0.56
		var row := floorf(i / 20.0) * 0.57
		var undead := "lich" if i % 19 == 0 else "giant" if i % 17 == 0 else "ghost"
		add(undead, 0, FOCUS + Vector3(x, 0, 0.55 + row), "approach")
		var guard = add("archer" if i % 11 == 0 else "shield", 1,
			FOCUS + Vector3(x, 0, -0.55 - row), "approach")
		guard.anchor = FOCUS + Vector3(x, 0, 2.0)


func attach_view(parent: Node) -> void:
	view = View.new()
	parent.add_child(view)
	view.setup(w)


func step_frame(index: int) -> void:
	view.hud.advance(FRAME_TIME)
	if index == FRENZY_CAST_FRAME and args.has("frenzy"):
		frenzy_cast = w.cast_spell(FOCUS + Vector3.BACK)
	if view.feedback != null:
		view.advance_feedback(FRAME_TIME)
	if index % 2 == 0:
		w.simulate()
	view.refresh(0.5 if index % 2 == 0 else 1.0)


func sample_crowd(frame: int) -> void:
	step_frame(frame)
	var count := view.units3d.visible_count
	if frame == 0:
		first_count = count
	drawn_units_match = drawn_units_match and count == view.actors.size()
	for model in view.units3d.models.values():
		drawn_units_match = drawn_units_match and model.body.instances.visible_instance_count == model.body.count
	peak_blood = maxi(peak_blood, view.blood.visible_stains.size())


func check_crowd() -> void:
	var hurt: int = w.hooks.counts.get("hurt", 0)
	check(first_count == UNITS and drawn_units_match, "首帧必须绘制 200 个模型，逐帧批次须与可见角色一致")
	check(is_equal_approx(w.time, float(SECONDS)) and hurt >= 200 and peak_blood > 0
		and view.feedback.peak_count > 0, "混战须跑满十秒并覆盖成群受击、血迹与粒子")
	note("%d 帧 · 首帧 %d 个模型 · %d 次受击 · 血迹峰值 %d · 粒子峰值 %d" % [
		SECONDS * FPS, first_count, hurt, peak_blood, view.feedback.peak_count])
	if args.has("frenzy"):
		check(frenzy_cast and not w.spell_casts[0].units.is_empty(), "亮度采样须覆盖一次影响亡灵的狂化施放")


func run_rendered(window: Window, directory := "") -> Array:
	window.size = Vector2i(1280, 720)
	if not directory.is_empty() and DirAccess.make_dir_recursive_absolute(directory) != OK:
		check(false, "无法建立截图目录 " + directory)
		return failures
	begin_crowd(window)
	var jumps := 0
	var maximum := 0.0
	var previous := -1.0
	for frame in SECONDS * FPS:
		await window.get_tree().process_frame
		sample_crowd(frame)
		await RenderingServer.frame_post_draw
		var image := window.get_texture().get_image()
		if image == null or image.is_empty():
			check(false, "没有渲染到 K01 视口")
			return failures
		var elapsed := frame - CROWD_SHOT_FRAME
		if not directory.is_empty() and elapsed >= 0 and elapsed < 2 * CROWD_SHOTS.size() and elapsed % 2 == 0:
			save_shot(image, directory.path_join(CROWD_SHOTS[elapsed / 2]))
		var luma := average_luma(image)
		if previous > 0.0:
			var delta := absf(luma - previous) / previous
			jumps += int(delta > JUMP)
			maximum = maxf(maximum, delta)
		previous = luma
	check_crowd()
	check(float(jumps) / SECONDS <= MAX_JUMPS_PER_SECOND, "相邻帧平均亮度变化 >4% 每秒最多 0.5 次")
	note("屏幕平均亮度 · 变化 >4%% 共 %d 次，%.2f 次/秒 · 最大变化 %.3f%%" % [
		jumps, float(jumps) / SECONDS, 100.0 * maximum])
	if not directory.is_empty():
		dispose()
		make_world({}, false, true)
		attach_view(window)
		for frame in FPS:
			step_frame(frame)
		await window.get_tree().process_frame
		await RenderingServer.frame_post_draw
		save_shot(window.get_texture().get_image(), directory.path_join("02-hud.png"))
	return failures


func save_shot(image: Image, path: String) -> void:
	var saved := image != null and not image.is_empty() and image.save_png(path) == OK
	check(saved, "无法保存 " + path)
	if saved:
		print("SHOT %s · seed %d · %.3fs" % [path, w.seed_value, w.time])


func check_hit_tints(parent: Node) -> void:
	args = args.duplicate()
	args["sprites"] = true
	begin_crowd(parent)
	var fx := view.feedback
	var base: Dictionary[int, Color] = {}
	for unit in w.units:
		base[unit.id] = view.actors[unit.id].sprite.modulate
		fx.on_hurt({"unit": unit, "damage": float(w.params.units[unit.kind].hp)})
	view.refresh_units(1.0)
	var peak := 0
	var brighter := 0
	var warm := 0
	var max_strength := 0.0
	for unit in w.units:
		var strength := fx.unit_flash(unit)
		if strength <= 0.0:
			continue
		var color: Color = view.actors[unit.id].sprite.modulate
		var original := base[unit.id]
		peak += 1
		max_strength = maxf(max_strength, strength)
		brighter += int(color.r > original.r or color.g > original.g or color.b > original.b)
		warm += int(color.r / original.r > color.b / original.b and color.a == original.a)
	check(peak == 24 and max_strength <= 0.25, "200 次同帧重击只能给 24 个单位变色，强度至多 0.25")
	check(brighter == 0 and warm == peak, "变色必须压暗并向暖色偏移，保留原透明度")
	var first = w.units[0]
	var overflow = w.units[24]
	fx.advance(0.09)
	fx.on_hurt({"unit": overflow, "damage": 100.0})
	check(fx.unit_flash(overflow) > 0.0, "第一批变色结束后应释放名额")
	fx.config.hurt_interval = 0.05
	fx.advance(0.20)
	fx.on_hurt({"unit": first, "damage": 100.0})
	check(fx.unit_flash(first) == 0.0, "配置低于 0.30 秒时仍须按最短间隔节流")
	fx.advance(0.011)
	fx.on_hurt({"unit": first, "damage": 100.0})
	check(fx.unit_flash(first) > 0.0, "最短间隔结束后应允许再次变色")
	note("%d 次同帧重击 · 峰值 %d · 提亮 %d · 强度 %.2f" % [UNITS, peak, brighter, max_strength])


func check_hud_opacity(tree: SceneTree) -> void:
	var tick := float(w.params.simulation.step)
	for second in [0, 1, 5, 20]:
		while w.time + 0.000001 < second:
			w.simulate()
			for tween in tree.get_processed_tweens():
				tween.custom_step(tick / float(w.params.view.capture_speed))
			view.refresh_hud()
		var opacity: Array[float] = []
		check(view.unit_cards.size() == 4, "部署栏必须有四张卡")
		for card in view.unit_cards.values():
			var alpha: float = card.self_modulate.a
			var item: CanvasItem = card
			while item != null:
				alpha *= item.modulate.a
				item = item.get_parent() as CanvasItem
			opacity.append(alpha)
			check(card.is_visible_in_tree() and card.affordable and is_equal_approx(alpha, 1.0),
				"%d 秒时冥火足够，四张卡都须完整显示" % second)
		note("%ds · 冥火 %.2f · 不透明度 %s" % [second, w.fire, opacity])
	w.fire = 17.49
	view.refresh_hud()
	check(view.unit_cards.ghost.affordable and not view.unit_cards.assassin.affordable,
		"冥火略低于实际价格时只压暗买不起的卡")
	w.fire = 17.5
	view.refresh_hud()
	check(view.unit_cards.assassin.affordable, "冥火正好等于真实的小数价格时恢复卡面")


func check_prices() -> void:
	const PRICES := {"ghost": 5.0, "assassin": 17.5, "giant": 30.0, "lich": 22.5}
	for kind in PRICES:
		var actual: float = w.phase_b.cost(kind)
		var displayed: String = view.unit_cards[kind].cost
		check(actual == PRICES[kind] and displayed.is_valid_int() and int(displayed) == roundi(actual),
			"%s 的卡面须四舍五入为整数，实际消耗保留原值" % kind)
		note("%s · 实际 %s · 显示 %s" % [kind, actual, displayed])


static func average_luma(image: Image) -> float:
	image.convert(Image.FORMAT_RGB8)
	# Power-of-two box reduction averages every part of the viewport.
	for i in 3:
		image.shrink_x2()
	var data := image.get_data()
	var sum := Vector3.ZERO
	for i in range(0, data.size(), 3):
		sum += Vector3(data[i], data[i + 1], data[i + 2])
	return sum.dot(Vector3(0.2126, 0.7152, 0.0722)) / (255.0 * (data.size() / 3))


func dispose() -> void:
	if is_instance_valid(view):
		view.free()
		view = null
	super.dispose()
