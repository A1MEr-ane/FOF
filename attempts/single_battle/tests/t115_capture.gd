extends Node
## Deterministic five-shot capture driven by the actual battle view and hooks.
const Bot := preload("../siege_bot.gd")
const FILES := ["01-hud.png", "02-hud-poor.png", "03-corpses.png", "04-knockback.png", "05-cards.png"]

var view
var world
var dt: float


func run(battle_view) -> void:
	view = battle_view
	world = view.main
	dt = float(world.params.simulation.step)
	world.args["speed"] = 1
	world.strategy = "mixed"
	world.bot = Bot.new()
	world.bot.setup(world, world.strategy)
	advance_until(20.0)
	var fire: float = world.fire
	world.bot = null
	world.fire = float(world.params.economy.capacity)
	view.select_kind("assassin")
	view.camera.set_pose(world.zone_point("plaza"), lerpf(view.camera.closest_size, view.camera.full_size, 0.63))
	view.refresh()
	await get_tree().create_timer(0.4).timeout
	if not await save_shot(0):
		return

	world.fire = float(world.phase_b.cost("ghost"))
	view.refresh()
	if not await save_shot(1):
		return

	world.fire = fire
	world.bot = Bot.new()
	world.bot.setup(world, world.strategy)
	var cluster := mixed_corpses()
	while cluster == Vector3.INF and world.time < 120.0 and not world.finished:
		advance_until(world.time + 0.5)
		cluster = mixed_corpses()
	if cluster == Vector3.INF:
		fail_capture("120 秒内找不到双方尸体同框的战区")
		return
	view.card_selected = false
	view.camera.set_pose(cluster, view.camera.closest_size)
	view.refresh()
	if not await save_shot(2):
		return

	world.bot = null
	var start: Vector3 = world.terrain.nearest_deploy_point(world.terrain.vec(world.params.strategies.deploy_points.main), "giant")
	var giant = world.spawn("giant", 0, start, world.terrain.zone_at(start))
	giant.look(Vector3.FORWARD)
	var targets: Array = []
	for i in 4:
		var point := start + Vector3((i - 1.5) * 0.53, 0, -0.91)
		point.y = world.terrain.height_at(point)
		var guard = world.spawn("shield", 1, point, world.terrain.zone_at(point))
		guard.hp = 20.0
		targets.append(guard)
	world.rebuild_spatial()
	if not world.phase_b.sweep(giant, world.params.units.giant):
		fail_capture("巨人横扫夹具没有触发")
		return
	advance_until(world.time + 0.14)
	var lifted := 0
	for guard in targets:
		lifted += int(view.sweep_started.has(guard.id) or guard.falling_until >= 0.0)
	if lifted < 3:
		fail_capture("横扫未覆盖至少三名腾空守军")
		return
	view.camera.set_pose(start - Vector3.BACK * 0.9, view.camera.closest_size)
	view.refresh()
	if not await save_shot(3):
		return

	world.fire = float(world.params.economy.capacity)
	view.refresh_hud()
	var row: Control = view.hud.card_row
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var close_scale := minf(screen.x / (row.size.x + 64), screen.y / (row.size.y + 90))
	row.scale = Vector2.ONE * close_scale
	row.position = (screen - row.size * close_scale) * 0.5
	var crop := Rect2i(row.position.floor() - Vector2(12, 12), (row.size * close_scale).ceil() + Vector2(24, 24))
	if await save_shot(4, crop):
		get_tree().quit(0)


func advance_until(target: float) -> void:
	while world.time + 0.000001 < target and not world.finished:
		if view.feedback != null:
			view.feedback.advance(dt)
		world.simulate()
		view.refresh_units(1.0)
	view.hud.advance(dt)


func mixed_corpses() -> Vector3:
	var bodies: Array = view.corpses.visible_bodies
	var best := Vector3.INF
	var best_count := 0
	for candidate in bodies:
		var counts: Array[int] = [0, 0]
		for corpse in bodies:
			if corpse.at.distance_squared_to(candidate.at) < 16.0:
				counts[corpse.faction] += 1
		var score := mini(counts[0], counts[1]) * 3 + counts[0] + counts[1]
		if counts[0] > 0 and counts[1] > 0 and score > best_count:
			best = candidate.at
			best_count = score
	return best


func save_shot(index: int, crop := Rect2i()) -> bool:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path: String = view.screenshot_dir.path_join(FILES[index])
	if image != null and not image.is_empty() and crop.has_area():
		var ratio := Vector2(image.get_size()) / get_viewport().get_visible_rect().size
		image = image.get_region(Rect2i(Vector2(crop.position) * ratio, Vector2(crop.size) * ratio))
	if image == null or image.is_empty() or image.save_png(path) != OK:
		fail_capture("无法写入 " + path)
		return false
	print("SHOT " + path)
	return true


func fail_capture(message: String) -> void:
	push_error("T115: " + message)
	get_tree().quit(3)
