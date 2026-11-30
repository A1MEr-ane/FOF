extends "behavior_scenario.gd"

const Battle := preload("../main.tscn")
const View := preload("../siege_view.gd")
const Corpses := preload("../units3d/battle_corpses.gd")
const CENTER := Vector3(29.5, 0, 35.5)
const BASELINE := {
	7: "58ca9a8c85890db8266022ed943c51e18a8302255c1fdf14e98c4f6d24f3d33b",
	11: "afa923bf1f2811a1ea760d5825c1d389551e36c54514685628bab64644940d88",
	23: "ad9b6a9b1c31a56190cf42a84fa46fa0daca1ab06ade5a4ec50eac48e6a3a88b",
}

var view: View


func run_headless() -> Array:
	match label:
		"V01": check_reaction_tilt()
		"V02": check_corpse_lifecycle()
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
	check(view.units3d != null and view.units3d.models.size() == 7, "混战要读到两方七个兵种模型")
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


func check_corpse_lifecycle() -> void:
	make_world()
	attach_view()
	var undead = add("ghost", 0, CENTER, "coast")
	var guard = add("shield", 1, CENTER + Vector3.RIGHT, "coast")
	for unit in [undead, guard]:
		unit.die(null)
	check(view.corpses.waiting.size() == 2 and view.corpses.visible_bodies.is_empty(), "死亡先排队播放动作")
	w.time = 5.0
	view.refresh_units(1.0)
	var bodies := view.corpses
	check(bodies.visible_bodies.size() == 2 and bodies.batches.size() == 2 and view.actors.is_empty(),
		"双方死亡五秒后仍在批次中，且死亡动作节点已回收")
	if bodies.visible_bodies.size() != 2:
		return
	var first := bodies.visible_bodies.front() as Corpses.Corpse
	w.time = 39.99
	view.refresh_units(1.0)
	check(first.at.is_equal_approx(bodies.position_at(first, w.time)), "40 秒前留在死亡地点")
	w.time = 41.0
	view.refresh_units(1.0)
	check(bodies.visible_bodies.size() == 2 and bodies.position_at(first, w.time).y < first.at.y,
		"40 秒后在地面下沉，1 秒时仍占批次")
	w.time = 42.0
	view.refresh_units(1.0)
	check(bodies.visible_bodies.is_empty(), "下沉两秒后回收")

	var revived = add("ghost", 0, CENTER, "coast")
	revived.die(null)
	w.time = 43.0
	view.refresh_units(1.0)
	check(bodies.visible_bodies.size() == 1, "重组前留下尸体")
	revived.reassemble()
	view.refresh_units(1.0)
	check(bodies.visible_bodies.is_empty(), "重组后原尸体实例回收，避免重影")

	var ids: Array[int] = []
	for i in 200:
		var unit = add("shield", 1, CENTER + Vector3.RIGHT * i * 0.01, "coast")
		unit.die(null)
		ids.append(unit.id)
	w.time = 44.0
	view.refresh_units(1.0)
	check(bodies.visible_bodies.size() == 150 and bodies.waiting.size() == 50, "同帧 200 次死亡时可见上限 150")
	check(bodies.visible_bodies[0].sink_at == w.time and bodies.visible_bodies[49].sink_at == w.time
		and bodies.visible_bodies[50].sink_at > w.time, "满额时最旧的 50 具首先下沉")
	w.time = 46.0
	view.refresh_units(1.0)
	check(bodies.visible_bodies.size() == 150 and bodies.waiting.is_empty()
		and bodies.visible_bodies[0].id == ids[50] and bodies.visible_bodies.back().id == ids.back(),
		"完成下沉后接纳新尸体且仍守住上限")
	check(bodies.get_child_count() == bodies.batches.size() and bodies.batches.shield.count == 150,
		"150 具守军尸体使用一个兵种批次，无每具节点")
	note("双方 5 秒可见 · 40 秒启动下沉 · 2 秒回收 · 200 次同帧死亡峰值 %d/150" % bodies.peak_count)


func check_seed_results() -> void:
	for seed_value in BASELINE:
		var normal := replay(seed_value, false)
		var fast := replay(seed_value, true)
		check(normal == fast, "seed %d 1× 与 2× 的完整 JSON 不同" % seed_value)
		check(normal.sha256_text() == BASELINE[seed_value], "seed %d 和 main (affb90d, T114) 的完整 JSON 不同" % seed_value)
		note("seed %d · 1× / 2× · JSON SHA-256 %s" % [seed_value, normal.sha256_text()])


func replay(seed_value: int, fast: bool) -> String:
	w = Battle.instantiate()
	w.args = {"strategy": "mixed", "seed": str(seed_value), "speed": 1}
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
	check(w.finished and w.hooks.counts.get("death", 0) > 0 and view.corpses.peak_count > 0,
		"完整默认整图回放须覆盖死亡钩子与尸体批次")
	var record := JSON.stringify(w.result())
	dispose()
	return record


func dispose() -> void:
	if is_instance_valid(view):
		view.free()
		view = null
	super.dispose()
