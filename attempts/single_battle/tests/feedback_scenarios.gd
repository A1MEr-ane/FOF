extends "res://attempts/single_battle/tests/behavior_scenario.gd"

const Battle := preload("../main.tscn")
const Camera := preload("../camera/battle_camera.gd")
const Field := preload("../painted_field.gd")
const Fx := preload("../units3d/feedback_fx.gd")
const Sprites := preload("../battle_sprites.gd")

var field: Field
var fx: Fx
var sprites := Sprites.new()


func run_headless() -> Array:
	sprites.setup()
	match label:
		"F01": check_replay()
		"F02": check_pool()
		"F03": check_structures()
		"F04": check_hits()
	return failures


func attach_feedback() -> void:
	# The production view skips FX on headless. Exercise the same subscribers and
	# pool explicitly here, with dummy rendering and no viewport readback.
	field = Field.new()
	w.add_child(field)
	field.world = w
	field.setup_damage()
	fx = Fx.new()
	w.add_child(fx)
	fx.setup(w, sprites.sample_tiles, field.display_position)
	field.structure_hit.connect(fx.structure_hit)
	field.structure_breached.connect(fx.structure_breached)


func check_replay() -> void:
	for seed_value in [7, 11, 23]:
		var off := replay(seed_value, false)
		var on := replay(seed_value, true)
		check(off == on, "seed %d 的 SINGLE_BATTLE JSON 有差异" % seed_value)
		note("seed %d · 完整 JSON SHA-256 %s" % [seed_value, on.sha256_text()])


func replay(seed_value: int, enabled: bool) -> String:
	w = Battle.instantiate()
	w.args = {"strategy": "mixed", "seed": str(seed_value)}
	Engine.get_main_loop().root.add_child(w)
	w.set_process(false)
	check(w.seed_value == seed_value and w.strategy == "mixed" and w.view == null,
		"回放必须使用指定 seed、默认整图和无头入口")
	if enabled:
		attach_feedback()
	var delta := float(w.params.simulation.step)
	var limit := ceili(float(w.params.simulation.night_seconds) / delta) + 3000
	for step in limit:
		if enabled:
			fx.advance(delta)
		w.simulate()
		if enabled:
			field.update_damage_marks(fx.clock)
		if w.finished:
			break
	check(w.finished, "seed %d 的回放没有结束" % seed_value)
	if enabled:
		check(w.hooks.counts.get("hurt", 0) > 0 and w.hooks.counts.get("death", 0) > 0 and fx.peak_count > 0,
			"开启回放没有覆盖战斗反馈")
	var result := JSON.stringify(w.result())
	w.free()
	w = null
	return result


func check_pool() -> void:
	make_world()
	attach_feedback()
	var limit := int(fx.config.particle_limit)
	var battle_dust := fx.begin_battle_dust(42)
	var dust_priority := battle_dust.sprite.render_priority
	var within_limit := true
	for i in 200:
		var guard = add("shield", 1, Vector3(28.5 + i * 0.01, 0, 30.5), "coast")
		guard.die(null)
		within_limit = within_limit and fx.active.size() <= limit and fx.get_child_count() == limit
	check(within_limit and w.hooks.counts.get("death", 0) == 200 and fx.peak_count == limit,
		"200 次同一步死亡必须触达且始终遵守池上限")
	fx.end_battle_dust(battle_dust, 42)
	check(battle_dust.effect_id == -1 and fx.active.size() == limit,
		"原有战斗尘土应占用同一池，旧尘土的到期不能回收已复用的槽位")
	check(fx.active.front().origin.x >= 28.5 + (200 - limit) * 0.01 - 0.001,
		"池满后必须先替换最旧的粒子")
	var oldest := fx.active.front() as Fx.Particle
	check(oldest.sprite.render_priority > dust_priority, "魂火须绘制在战斗尘土之上")
	for i in 180:
		fx.advance(1.0 / 60.0)
		var visible := 0
		for sprite in fx.get_children():
			visible += int(sprite.visible)
		within_limit = within_limit and visible == fx.active.size() and visible <= limit
	check(within_limit and fx.active.is_empty() and fx.available.size() == limit,
		"可见粒子须遵守上限，且 3 秒后全部归池")
	note("同帧死亡 200，活跃节点峰值 %d/%d，3 秒后剩余 %d" % [fx.peak_count, limit, fx.active.size()])
	var reused_dust := fx.begin_battle_dust(43)
	check(reused_dust == oldest and reused_dust.sprite.render_priority == dust_priority,
		"魂火槽位复用为战斗尘土时须恢复原绘制顺序")
	fx.end_battle_dust(reused_dust, 43)


func check_structures() -> void:
	make_world()
	attach_feedback()
	var max_hp := float(w.params.structures.gate_hp)
	var marks := field.damage_marks.gate as Field.DamageMarks
	var stages := [Field.Damage.INTACT, Field.Damage.CRACKED, Field.Damage.SHATTERED, Field.Damage.BROKEN]
	var ratios := [1.0, 0.60, 0.20, 0.0]
	for i in ratios.size():
		w.gate_hp = max_hp * ratios[i]
		fx.advance(0.05)
		field.update_damage_marks(fx.clock)
		check(marks.stage == stages[i] and marks.cracks.visible == (i in [1, 2]) and marks.chips.visible == (i == 2),
			"城门 HP %d%% 的状态或贴片可见性错误" % roundi(ratios[i] * 100))
	check(is_equal_approx(fx.camera_offset().length(), float(fx.config.breach_shake_amplitude)),
		"城门破口必须触发一次震动")
	var active_at_breach := fx.active.size()
	field.update_damage_marks(fx.clock)
	check(fx.active.size() == active_at_breach, "重复读取同一破口不能生成第二轮碎片")
	fx.advance(1.0)
	var wall_id: String = w.phase_b.walls.keys()[0]
	var wall: Dictionary = w.phase_b.walls[wall_id]
	wall.hp = float(wall.max_hp) * float(fx.config.shattered_fraction)
	field.update_damage_marks(fx.clock)
	check(field.damage_marks[wall_id].stage == Field.Damage.SHATTERED, "可破墙段应使用同一碎裂阈值")
	wall.hp = 0.0
	field.update_damage_marks(fx.clock)
	check(field.damage_marks[wall_id].stage == Field.Damage.BROKEN
		and is_equal_approx(fx.camera_offset().length(), float(fx.config.breach_shake_amplitude) * float(fx.config.wall_breach_scale)),
		"可破墙段应进入破口并按比例震动")

	var camera := Camera.new()
	Engine.get_main_loop().root.add_child(camera)
	camera.setup(w.terrain, w.params.view)
	var screen := Vector2(96, 95)
	var ray := camera.project_ray_origin(screen)
	var world_pose := camera.global_transform
	camera.set_feedback_offset(Vector2(0.09, -0.12))
	check(camera.project_ray_origin(screen).is_equal_approx(ray) and camera.global_transform.is_equal_approx(world_pose)
		and camera.feedback_camera.is_current(), "显示镜头震动不得改变逻辑镜头的投影或位置")
	camera.set_feedback_offset(Vector2.ZERO)
	check(camera.is_current(), "震动结束后应回到逻辑镜头")
	camera.free()


func check_hits() -> void:
	make_world()
	attach_feedback()
	var guard = add("shield", 1, Vector3(28.5, 0, 30.5), "coast")
	var hit := {"damage": 0.01, "dir": Vector3.BACK, "knockback": 0.0, "stun": 0.0}
	guard.deal_damage(hit)
	var first: float = fx.hits.get(guard.id, -INF)
	check(first == 0.0 and fx.flash_strength(guard.id) > 0.0, "首次命中必须立即闪白")
	fx.advance(0.05)
	guard.deal_damage(hit)
	fx.advance(0.05)
	guard.deal_damage(hit)
	check(w.hooks.counts.get("hurt", 0) == 3 and fx.hits.get(guard.id) == first and fx.flash_strength(guard.id) == 0.0,
		"0.1 秒内三次命中只允许首次闪白")
	fx.advance(0.051)
	guard.deal_damage(hit)
	check(fx.hits.get(guard.id) == fx.clock and fx.flash_strength(guard.id) > 0.0, "节流时间结束后必须允许下一次闪白")
