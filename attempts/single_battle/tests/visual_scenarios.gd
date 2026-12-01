extends "behavior_scenario.gd"

const Battle := preload("../main.tscn")
const View := preload("../siege_view.gd")
const CENTER := Vector3(29.5, 0, 35.5)
const BASELINE := preload("siege_fixes_scenarios.gd").REPLAY_BASELINE

var view: View


func run_headless() -> Array:
	match label:
		"V01": check_reaction_tilt()
		"V02": check_death_lifecycle()
		"V03": check_seed_results()
	return failures


func attach_view() -> void:
	view = View.new()
	Engine.get_main_loop().root.add_child(view)
	view.setup(w)
	view.setup_feedback()


func check_reaction_tilt() -> void:
	make_world({"structures": {"gate_auto_open": false}, "units": {
		"shield": {"hp": 2.4}, "ghost": {"hp": 2.4}, "giant": {"sweep_stun": 12.0},
	}})
	for i in 100:
		var x := (i % 20 - 9.5) * 0.59
		var row := floorf(float(i) / 20.0) * 0.58
		add("giant" if i % 17 == 0 else "ghost", 0, CENTER + Vector3(x, 0, 0.6 + row), "coast")
		add("archer" if i % 11 == 0 else "shield", 1, CENTER + Vector3(x, 0, -0.6 - row), "coast")
	attach_view()
	var required_models := ["ghost", "assassin", "giant", "lich", "shield", "archer", "cavalry",
		"pike", "zombie_stocky", "zombie_hunched"]
	check(view.units3d != null and view.units3d.models.size() == required_models.size()
		and view.units3d.models.has_all(required_models), "混战须加载两方全部模型，含枪兵和两个丧尸变体")
	if view.units3d == null:
		return
	view.units3d.sample_tilt = true
	var maximum := 0.0
	var lifted_frames := 0
	var landed := false
	var first_count := 0
	const FRAMES := 600
	for frame in FRAMES:
		if frame % 2 == 0:
			w.simulate()
		var alpha := 1.0 if frame % 2 == 0 else 0.5
		view.feedback.advance(1.0 / 60.0)
		view.refresh_units(alpha)
		var instant := view.units3d.frame_max_tilt
		maximum = maxf(maximum, instant)
		if instant > 0.5:
			lifted_frames += 1
		landed = landed or not view.landings.is_empty()
		if frame == 0:
			first_count = view.units3d.visible_count
	check(first_count == 200, "首帧必须实际绘制 200 个参战模型")
	check(maximum <= 20.0, "逐帧全部活体的实例变换与骨骼根合成倾角须 ≤20°")
	check(lifted_frames > 0 and w.events.get("knockdown", 0) > 0 and landed,
		"混战必须覆盖击飞、着地和倒地")
	note("200 单位 · %d 帧 · 最大倾角 %.3f° · %d 帧出现击飞倾斜 · %d 次倒地 · %d 次受击" % [
		FRAMES, maximum, lifted_frames, w.events.get("knockdown", 0), w.hooks.counts.get("hurt", 0)])


func check_death_lifecycle() -> void:
	make_world()
	attach_view()
	var undead = add("ghost", 0, CENTER, "coast")
	var guard = add("shield", 1, CENTER + Vector3.RIGHT, "coast")
	undead.die(null)
	guard.die(null)
	view.refresh_units(1.0)
	check(view.actors.size() == 2 and view.blood.visible_stains.is_empty(), "死后先绘制双方倒地")
	w.time = 2.0
	view.refresh_units(1.0)
	check(view.actors.is_empty() and view.units3d.visible_count == 0
		and view.blood.visible_stains.size() == 1, "双方的死亡模型清除，守军留一个血迹")
	undead.reassemble()
	view.refresh_units(1.0)
	check(view.actors.size() == 1 and view.units3d.visible_count == 1
		and view.blood.visible_stains.size() == 1, "亡灵重组时仅绘制复活模型")
	w.time = 64.0
	view.refresh_units(1.0)
	check(view.blood.visible_stains.is_empty(), "守军的血迹淡出后归还批次槽位")


func check_seed_results() -> void:
	for seed_value in BASELINE:
		var normal := replay(seed_value, false)
		var fast := replay(seed_value, true)
		check(normal == fast, "seed %d 1× 与 2× 的完整 JSON 不同" % seed_value)
		check(normal.sha256_text() == BASELINE[seed_value], "seed %d 的完整 JSON 与 T122 基准不同" % seed_value)
		note("seed %d · 1× / 2× · JSON SHA-256 %s" % [seed_value, normal.sha256_text()])


func replay(seed_value: int, fast: bool) -> String:
	w = Battle.instantiate()
	w.args = {"map": "greytide", "strategy": "mixed", "seed": str(seed_value), "speed": 1}
	Engine.get_main_loop().root.add_child(w)
	w.set_process(false)
	attach_view()
	if fast:
		var input := InputEventKey.new()
		input.physical_keycode = KEY_TAB
		input.pressed = true
		view._unhandled_input(input)
	check(is_equal_approx(view.effective_speed(), 2.0 if fast else 1.0), "生产倍速入口必须切换固定步进速率")
	# Drive the interactive accumulator while leaving the rendering driver detached.
	# Real presentation subscribers are still attached and receive each fixed step.
	w.headless = false
	w.result_printed = true
	var frames := 0
	while not w.finished and frames < 24000:
		w._process(1.0 / 60.0)
		view.feedback.advance(1.0 / 60.0)
		if frames % 30 == 0:
			view.refresh_units(1.0)
		frames += 1
	check(w.finished and w.hooks.counts.get("death", 0) > 0 and view.blood.peak_count > 0,
		"灰潮港整图回放须覆盖死亡钩子与血迹批次")
	var record := JSON.stringify(w.result())
	dispose()
	return record


func dispose() -> void:
	if is_instance_valid(view):
		view.free()
		view = null
	super.dispose()
