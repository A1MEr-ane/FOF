extends "res://attempts/single_battle/tests/behavior_scenario.gd"

const Battle := preload("../main.tscn")
const Camera := preload("../camera/battle_camera.gd")
const Field := preload("../painted_field.gd")
const Fx := preload("../units3d/feedback_fx.gd")
const Sprites := preload("../battle_sprites.gd")
const View := preload("../siege_view.gd")
const MELEE_SEED := 7
const MELEE_SECONDS := 10.0
const MELEE_FOCUS := Vector3(29.5, 0.0, 31.8)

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
		"F05": check_melee_flash_rate()
	return failures


func attach_feedback() -> void:
	# The production view skips FX on headless. Exercise the same subscribers and
	# pool explicitly here, with dummy rendering and no viewport readback.
	var view_params := View.load_view_params(w.params)
	field = Field.new()
	w.add_child(field)
	field.world = w
	field.setup_damage(view_params.feedback)
	fx = Fx.new()
	w.add_child(fx)
	fx.setup(w, sprites.sample_tiles, field.display_position, view_params)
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
	w.args = {"map": "greytide", "strategy": "mixed", "seed": str(seed_value)}
	Engine.get_main_loop().root.add_child(w)
	w.set_process(false)
	check(w.seed_value == seed_value and w.strategy == "mixed" and w.view == null and not w.terrain.lighthouse,
		"回放必须使用指定 seed、灰潮港整图和无头入口")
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
		within_limit = within_limit and fx.active.size() <= limit and fx.get_child_count() == limit + 1
	check(within_limit and w.hooks.counts.get("death", 0) == 200 and fx.peak_count == limit,
		"200 次同一步死亡必须触达且始终遵守池上限")
	fx.end_battle_dust(battle_dust, 42)
	check(battle_dust.effect_id == -1 and fx.active.size() == limit,
		"原有战斗尘土应占用同一池，旧尘土的到期不能回收已复用的槽位")
	check(fx.active.front().origin.x >= 28.5 + (200 - limit) * 0.01 - 0.001,
		"池满后必须先替换最旧的粒子")
	var death_slots := fx.active.duplicate()
	check(fx.active.front().sprite.render_priority > dust_priority, "死亡尘土须绘制在战斗尘土之上")
	for i in 180:
		fx.advance(1.0 / 60.0)
		var visible := 0
		for sprite in fx.get_children():
			visible += int(sprite is Sprite3D and sprite.visible)
		var scheduled := 0
		for particle in fx.active:
			scheduled += int(particle.elapsed < 0.0)
		within_limit = within_limit and visible + scheduled == fx.active.size() and visible <= limit
	check(within_limit and fx.active.is_empty() and fx.available.size() == limit,
		"可见粒子须遵守上限，且 3 秒后全部归池")
	note("同帧死亡 200，活跃节点峰值 %d/%d，3 秒后剩余 %d" % [fx.peak_count, limit, fx.active.size()])
	var reused_dust := fx.begin_battle_dust(43)
	check(reused_dust in death_slots and reused_dust.sprite.render_priority == dust_priority,
		"死亡粒子的槽位复用为战斗尘土时须恢复原绘制顺序")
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
	var giant = add("giant", 0, Vector3(28.5, 0, 30.5), "coast")
	var max_hp := float(w.params.units.giant.hp)
	var chip := {"damage": 0.01, "dir": Vector3.BACK, "knockback": 0.0, "stun": 0.0, "arrow": true}
	var heavy := chip.duplicate()
	heavy.damage = 0.15 * max_hp
	giant.deal_damage(chip)
	check(w.hooks.counts.get("hurt", 0) == 1 and not fx.hits.has(giant.id) and fx.unit_flash(giant) == 0.0,
		"普通小伤触发受击事件，但不变色也不开始节流")
	giant.deal_damage(heavy)
	var peak := fx.unit_flash(giant)
	check(is_equal_approx(peak, 0.25), "15% 最大血量的命中必须立即达到 0.25 强度")
	fx.advance(0.02)
	var first_decay := fx.unit_flash(giant)
	fx.advance(0.02)
	check(peak > first_decay and first_decay > fx.unit_flash(giant) and fx.unit_flash(giant) > 0.0,
		"变色从命中瞬间开始连续衰减")
	giant.deal_damage(heavy)
	fx.advance(0.45)
	giant.deal_damage(heavy)
	check(w.hooks.counts.get("hurt", 0) == 4 and fx.hits.get(giant.id) == 0.0 and fx.unit_flash(giant) == 0.0,
		"0.5 秒内三次重击只允许首次变色")
	fx.advance(0.01)
	giant.deal_damage(heavy)
	check(is_equal_approx(fx.unit_flash(giant), peak), "满 0.5 秒后重击可再次变色")

	var wounded = add("giant", 0, Vector3(30.5, 0, 30.5), "coast")
	wounded.hp = max_hp * 0.30 + 0.005
	wounded.deal_damage(chip)
	check(is_equal_approx(fx.unit_flash(wounded), peak), "小伤使剩余血量低于 30% 时也变色")
	var toppled = add("giant", 0, Vector3(32.5, 0, 30.5), "coast")
	var knockdown := chip.duplicate()
	knockdown.stun = 20.0
	toppled.deal_damage(knockdown)
	check(toppled.down_until > w.time and is_equal_approx(fx.unit_flash(toppled), peak), "小伤造成倒地时也变色")
	var launched = add("giant", 0, Vector3(34.5, 0, 30.5), "coast")
	launched.deal_damage(chip)
	launched.begin_fall(Vector3.ZERO)
	check(is_equal_approx(fx.unit_flash(launched), peak), "没有新受击事件的击飞也会变色")
	fx.advance(0.6)
	check(fx.unit_flash(launched) == 0.0, "同一次击飞只变色一次")
	fx.config.hurt_seconds = 0.0
	giant.deal_damage(heavy)
	check(fx.unit_flash(giant) == 0.0 and fx.hits.is_empty(), "时长为零时关闭变色")


func build_melee() -> void:
	args = args.duplicate()
	args["seed"] = str(MELEE_SEED)
	# Give the front lines time to take repeated hits before dying.
	make_world({"structures": {"gate_auto_open": false}, "units": {"shield": {"hp": 2.0}, "ghost": {"hp": 2.0}}})
	for i in 10:
		add("shield", 1, MELEE_FOCUS + Vector3((i % 5 - 2) * 0.83, 0, -1.4 + (i / 5) * 0.62), "coast")
	for i in 12:
		add("ghost", 0, MELEE_FOCUS + Vector3((i % 6 - 2.5) * 0.72, 0, 1.1 + (i / 6) * 0.6), "coast")
	add("giant", 0, MELEE_FOCUS + Vector3(0, 0, 2.45), "coast")
	for side in [-1, 1]:
		add("assassin", 0, MELEE_FOCUS + Vector3(side * 2.05, 0, 1.0), "coast")


func check_melee_flash_rate() -> void:
	build_melee()
	attach_feedback()
	var sample_rate := 60
	var flash_frames := {}
	var previous := {}
	var excessive := {}
	var flashing_factions := {}
	var total_flashes := 0
	for frame in roundi(MELEE_SECONDS * sample_rate):
		fx.advance(1.0 / sample_rate)
		if frame % 2 == 0:
			w.simulate()
		for unit in w.units:
			var flash := fx.unit_flash(unit)
			var rose: bool = flash > float(previous.get(unit.id, 0.0))
			previous[unit.id] = flash
			if not rose:
				continue
			total_flashes += 1
			flashing_factions[unit.faction] = true
			if not flash_frames.has(unit.id):
				flash_frames[unit.id] = []
			var starts: Array = flash_frames[unit.id]
			starts.append(frame)
			if starts.size() == 3:
				# Both ends of an exactly one-second span cannot occupy the same half-open window.
				if frame - int(starts.front()) < sample_rate:
					excessive[unit.id] = true
				starts.pop_front()
	var hurt_count: int = w.hooks.counts.get("hurt", 0)
	var fraction: float = float(excessive.size()) / w.units.size()
	check(hurt_count >= 20 and flashing_factions.size() == 2, "混战必须覆盖至少 20 次真实受击和双方变色")
	check(fraction <= 0.05, "任意一秒内变色 ≥ 3 次的单位占比须 ≤ 5%")
	note("seed %d · %d 单位，%d 次受击，%d 次变色；一秒内 ≥ 3 次 %d/%d (%.2f%%)" % [
		MELEE_SEED, w.units.size(), hurt_count, total_flashes, excessive.size(), w.units.size(), fraction * 100.0])
