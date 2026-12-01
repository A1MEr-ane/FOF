extends Node
## Uses real battle steps for the showcase and the same assertions in headless mode.

const View := preload("../siege_view.gd")
const Feedback := preload("../units3d/feedback_fx.gd")

var view: View
var world
var checks := 0
var failures := 0
var rendered := false


func run(battle_view: View) -> void:
	view = battle_view
	world = view.main
	rendered = DisplayServer.get_name() != "headless"
	if not world.terrain.lighthouse:
		push_error("T125 requires --map=lighthouse")
		get_tree().quit(3)
		return
	if rendered:
		get_window().size = Vector2i(1280, 720)
	elif view.feedback == null:
		view.setup_feedback()
		view.lighthouse_fx.feedback = view.feedback
	world.bot = null
	world.director.next_think = INF
	for guard in world.sides[1].units:
		pin(guard)
	await shot("01-overview.png")
	await show_beam()
	await show_oil()
	await show_fence()
	await show_archer()
	await show_pike()
	await show_return()
	print("T125 PRESENTATION: %d checks, %d failures" % [checks, failures])
	get_tree().quit(int(failures > 0))


func show_beam() -> void:
	var beach := Vector3(47.5, 0, 56.5)
	var lamp = view.field.lamp
	view.refresh()
	check(is_zero_approx(lamp.warning_strength), "无亡灵将被扫到时隐藏预告弧")
	var unit = world.spawn("ghost", 0, beach, "coast")
	pin(unit)
	view.camera.set_pose(Vector3(55.5, 0, 35.0), 55)
	var period := float(world.lighthouse.beam_period)
	var offset := Vector2(beach.x, beach.z) - Vector2(world.beam_origin)
	var entry := fposmod(offset.angle() - float(lamp.half_angle), TAU) / TAU * period
	advance_to(entry - 0.8)
	view.refresh()
	check(lamp.warning_strength > 0.0 and is_equal_approx(lamp.warning_radius, offset.length())
		and Vector2.from_angle(lamp.warning_angle).is_equal_approx(offset.normalized()),
		"预告弧位于 1.5 秒内将被光束扫到的亡灵处")
	while unit.beam_seen_until < 0.0 and world.time < period:
		world.simulate()
	view.refresh()
	check(is_zero_approx(lamp.warning_strength), "已扫到的唯一亡灵不再触发预告弧")
	check(view.actors[unit.id].get("lighthouse_cue") == "eye" and view.actors[unit.id].lighthouse_glyph.visible,
		"光束实际照中亡灵时显示眼睛")
	await shot("02-beam-warning-eye.png")
	while world.time < unit.beam_seen_until and world.time < period:
		world.simulate()
	view.refresh()
	check(not view.actors[unit.id].lighthouse_glyph.visible, "暴露到期时眼睛消失")


func show_oil() -> void:
	var point: Vector3 = world.terrain.nearest(world.zone_point("oil"))
	var thief = world.spawn("assassin", 0, point, "oil")
	pin(thief)
	var deadline: float = world.time + float(world.params.capture.seconds) + 0.1
	while world.beam_fade_started < 0.0 and world.time < deadline:
		world.simulate()
	check(world.zones.oil.owner == "ghost" and world.beam_fade_started >= 0.0, "占领油库开始熄灯")
	var fade_end: float = world.beam_fade_started + float(world.lighthouse.beam_fade_seconds)
	advance_to(fade_end - 1.35)
	var lamp = view.field.lamp
	var dips := 0
	var dark := false
	while world.time < fade_end - 0.20:
		world.simulate()
		lamp.sync(view.camera.basis)
		var low: bool = lamp.opacity < 0.12
		if low and not dark:
			dips += 1
		dark = low
	check(dips == 2, "熄灭前出现两次闪烁")
	advance_to(fade_end + 1.20)
	view.camera.set_pose(Vector3(77.8, 0, 11.5), 22.0)
	view.refresh()
	check(not lamp.air.visible and not lamp.halo.visible and is_zero_approx(lamp.warning_strength)
		and lamp.ground_surfaces.all(func(node): return not node.visible), "油库灭灯隐藏空中光楔、地面光斑、光晕和预告弧")
	check(lamp.smoke.any(func(node): return node.visible) and lamp.lantern.albedo_color.is_equal_approx(Color(lamp.config.ember_color)),
		"熄灯显示黑烟与红色余烬")
	await shot("03-lantern-out.png")


func show_fence() -> void:
	for guard in world.sides[1].units:
		if not guard.ramp_post.is_empty():
			guard.die(null)
	var point := Vector3(59.5, 0, 21.5)
	check(world.deploy(point, "assassin", "main"), "刺客部署在木栅下坡")
	view.camera.set_pose(Vector3(59.5, 0, 20.0), 14.0)
	var deadline: float = world.time + 26.0
	var hit := false
	var cracked := false
	while world.time < deadline and not world.terrain.gate_broken:
		world.simulate()
		if world.finished:
			break
		if not hit and is_finite(view.fence_hit_at):
			hit = view.field.fence_offset != 0.0 and view.feedback.active.any(func(particle): return particle.kind == Feedback.ParticleKind.CHIP)
		if not cracked and not world.terrain.gate_broken and world.gate_hp < float(world.params.structures.gate_hp) / 3.0:
			view.refresh()
			cracked = view.field.damage_marks.gate.cracks.visible
		view.update_camera_and_pointer(float(world.params.simulation.step))
	view.refresh()
	check(hit and cracked, "木栅命中抖动并飞木屑，低于三分之一时出现裂纹")
	check(world.terrain.gate_broken and not view.field.structures.gate.visible, "木栅攻破后本体隐藏")
	check(view.feedback.active.any(func(particle): return particle.kind == Feedback.ParticleKind.FRAGMENT),
		"木栅攻破时出现碎片")
	view.update_camera_and_pointer(0.19)
	await shot("04-fence-break.png")


func show_archer() -> void:
	var archer = world.sides[1].units.filter(func(u): return u.kind == "archer" and u.home == "eastpost")[0]
	var point: Vector3 = archer.nav_pos + Vector3.BACK * 0.82
	var attacker = world.spawn("ghost", 0, point, "eastpost")
	pin(attacker)
	archer.stun_until = -1.0
	archer.start_windup("shoot", attacker, float(archer.unit_stats.windup))
	world.simulate()
	view.camera.set_pose(archer.nav_pos, 13.0)
	view.refresh()
	check(view.actors[archer.id].get("lighthouse_cue") == "panic" and view.actors[archer.id].lighthouse_glyph.visible,
		"弓兵被近身时显示慌乱标记")
	check(archer.pending_attack != "shoot" and view.lighthouse_fx.effects.any(func(effect): return effect.node.texture == view.lighthouse_fx.drop_texture),
		"近身打断拉弓时绘制掉箭")
	view.update_camera_and_pointer(0.09)
	await shot("05-archer-panic.png")


func show_pike() -> void:
	var pike = world.sides[1].units.filter(func(u): return u.kind == "pike" and u.home == "keep")[0]
	view.camera.set_pose(pike.nav_pos, 14.0)
	view.refresh()
	check(not view.actors[pike.id].has("pike_fan"), "无亡灵接近且未选卡时隐藏架枪扇形")
	var enemy = world.spawn("ghost", 0, pike.nav_pos + Vector3.BACK * 2.8, "keep")
	pin(enemy)
	pike.facing = Vector3.BACK
	pike.pike_moved_at = world.time
	view.refresh()
	advance_to(world.time + float(pike.unit_stats.brace_seconds))
	view.refresh()
	check(view.actors[pike.id].has("pike_fan") and view.actors[pike.id].pike_fan.visible,
		"附近有亡灵时显示完成架枪后的正面扇形")
	await shot("06-pike-braced.png")


func show_return() -> void:
	var guard = world.spawn("shield", 1, Vector3(74.5, 0, 50.5), "cove")
	guard.home = "barracks"
	guard.home_post = world.zone_point("barracks")
	guard.away_on_mission = true
	world.director.return_home(guard)
	world.simulate()
	view.camera.set_pose(guard.nav_pos, 15.0)
	view.refresh()
	check(guard.returning and view.actors[guard.id].get("lighthouse_cue") == "return" and view.actors[guard.id].lighthouse_glyph.visible,
		"调度器开始回防时显示朝向岗位的箭头")
	await shot("07-return.png")
	advance_to(world.time + float(view.view_params.lighthouse.return_marker_seconds))
	view.refresh()
	check(not view.actors[guard.id].lighthouse_glyph.visible, "回防箭头到期后隐藏")


func advance_to(deadline: float) -> void:
	while world.time + 0.000001 < deadline and not world.finished:
		world.simulate()


func pin(unit) -> void:
	unit.stun_until = INF
	unit.hp = 1000.0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("T125 FAIL ", message)


func shot(filename: String) -> void:
	if not rendered:
		return
	view.refresh()
	await RenderingServer.frame_post_draw
	var path := view.screenshot_dir.path_join(filename)
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		push_error("T125 无法写入 " + path)
		get_tree().quit(3)
		return
	print("SHOT " + path)
