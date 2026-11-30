extends Node

const Gate := preload("scenarios/w01_gate_priority.gd")
const Melee := preload("feedback_scenarios.gd")
const View := preload("../siege_view.gd")
const Field := preload("../painted_field.gd")
const MELEE_FRAMES := 12

var scenario
var view: View
var directory: String
var preset: String


func start(args: Dictionary) -> void:
	preset = str(args.get("capture", "t107"))
	directory = ProjectSettings.globalize_path(str(args.get("out", "res://shots/" + preset)))
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		fail_capture("无法建立截图目录 " + directory)
		return
	var replay_args := args.duplicate()
	replay_args["watch"] = true
	get_window().size = Vector2i(1440, 900)
	if preset == "t109":
		await capture_melee(replay_args)
		return
	scenario = Gate.new()
	scenario.configure(preset.to_upper(), "巨人攻门", 17.0, replay_args)
	scenario.build()
	var world = scenario.w
	view = View.new()
	add_child(view)
	view.setup(world)
	if view.feedback == null:
		fail_capture("截图预设需要打开反馈")
		return
	view.camera.set_pose(view.ground(Vector3(29.15, 0, 29.6)), view.camera.closest_size)

	var cracked := false
	var shattered := false
	var delta := float(world.params.simulation.step)
	while world.time < scenario.max_time and not world.terrain.gate_broken:
		tick(delta)
		var stage: Field.Damage = view.field.damage_marks.gate.stage
		var giant = scenario.giant
		if not cracked and stage == Field.Damage.CRACKED and giant != null and giant.anim_name == "slam" and giant.anim_t >= 0.18 and giant.anim_t < 0.55:
			if not await save_shot("01-gate-cracked.png"):
				return
			cracked = true
		elif cracked and not shattered and stage == Field.Damage.SHATTERED:
			if not await save_shot("02-gate-shattered.png"):
				return
			shattered = true

	if not cracked or not shattered or not world.terrain.gate_broken:
		fail_capture("攻门回放未覆盖裂、碎、破三档")
		return
	view.refresh()
	await RenderingServer.frame_post_draw
	var breached_at: int = world.step_number
	if not view.frozen_frame.visible:
		fail_capture("破门帧未锁定")
		return
	tick(delta)
	if world.step_number <= breached_at or not view.frozen_frame.visible:
		fail_capture("顿帧期间须继续推进固定步")
		return
	for i in 6:
		tick(delta)
	if not await save_shot("03-gate-breach.png"):
		return

	for i in 8:
		var point := Vector3(27.0 + (i % 4) * 1.22, 0, 30.7 + (i / 4) * 1.12)
		var guard = world.spawn("cavalry" if i == 5 else "shield", 1, point, "coast")
		guard.deal_damage({"damage": guard.hp * 8.0, "knockback": 0.0, "stun": 0.0,
			"dir": Vector3.BACK, "source": scenario.giant})
	for i in 7:
		tick(delta)
	if await save_shot("04-souls.png"):
		get_tree().quit()


func capture_melee(args: Dictionary) -> void:
	scenario = Melee.new()
	scenario.configure("T109", "城门外混战", Melee.MELEE_SECONDS, args)
	scenario.build_melee()
	var world = scenario.w
	if args.has("no-hurt-flash"):
		world.params.feedback.hurt_seconds = 0.0
	view = View.new()
	add_child(view)
	view.setup(world)
	if view.feedback == null or view.units3d == null:
		fail_capture("混战取景需要反馈和 3D 模型")
		return
	view.camera.set_pose(view.ground(Melee.MELEE_FOCUS), view.camera.closest_size)
	var delta := float(world.params.simulation.step)
	var recent: Array[int] = []
	while world.time < scenario.max_time and not world.finished:
		var before: int = world.hooks.counts.get("hurt", 0)
		tick(delta)
		var hits: int = world.hooks.counts.get("hurt", 0) - before
		recent.append(hits)
		if recent.size() > 6:
			recent.pop_front()
		if hits > 0 and recent.reduce(func(sum, count): return sum + count, 0) >= 4:
			break
	if world.time >= scenario.max_time or world.finished:
		fail_capture("回放未达到混战取景条件")
		return
	for i in MELEE_FRAMES:
		if i > 0:
			tick(delta)
		if not await save_shot("%02d-melee.png" % (i + 1)):
			return
	get_tree().quit()


func tick(delta: float) -> void:
	view.advance_feedback(delta)
	scenario.w.simulate()
	scenario.observe()
	view.field.update_damage_marks(view.feedback.clock)


func save_shot(name: String) -> bool:
	view.refresh()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := directory.path_join(name)
	if image == null or image.is_empty() or image.save_png(path) != OK:
		fail_capture("无法保存 " + path)
		return false
	print("SHOT %s · %.3f s" % [path, scenario.w.time])
	return true


func fail_capture(message: String) -> void:
	push_error(preset.to_upper() + " " + message)
	get_tree().quit(3)


func _exit_tree() -> void:
	if scenario != null:
		scenario.dispose()
