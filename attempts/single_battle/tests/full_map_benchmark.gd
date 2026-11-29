extends SceneTree
## godot --path . --script res://attempts/single_battle/tests/full_map_benchmark.gd
## godot --headless --path . --script res://attempts/single_battle/tests/full_map_benchmark.gd -- --cpu

const Battle := preload("res://attempts/single_battle/main.tscn")
const Assets := preload("res://attempts/single_battle/battle_assets.gd")
const UNIT_COUNT := 300
const WARMUP_USEC := 3_000_000
const SAMPLE_USEC := 12_000_000
const MAX_SIM_MS := 9.0
const MIN_FPS := 55.0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var cpu := OS.get_cmdline_user_args().has("--cpu")
	if not cpu and (DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_driver_name() == "dummy"):
		printerr("T100 FPS requires a graphical Godot session")
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	var world = Battle.instantiate()
	root.add_child(world)
	if world.params.is_empty() or world.params.view.get("terrain_scene") != Assets.TERRAIN_SCENE:
		printerr("T100 FPS requires the default full map")
		quit(2)
		return
	if not cpu and (world.view == null or world.view.field.grey_tide == null):
		printerr("T100 FPS requires the default full map")
		quit(2)
		return
	var points: PackedVector3Array = world.terrain.deployment_area("ghost").cells.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var needed: int = UNIT_COUNT - world.units.size()
	if points.size() < needed:
		printerr("T100 FPS requires enough legal land for the full crowd")
		quit(2)
		return
	for index in needed:
		var choice := rng.randi_range(index, points.size() - 1)
		var point: Vector3 = points[choice]
		points[choice] = points[index]
		points[index] = point
		world.spawn("ghost", 0, point, world.terrain.zone_at(point))
	world.params.capture.seconds = INF
	world.bot = null
	for unit in world.units:
		unit.hp = 1_000_000.0
	if cpu:
		world.set_process(false)
		measure_simulation(world)
		return
	await process_frame
	var warmup := Time.get_ticks_usec()
	while Time.get_ticks_usec() - warmup < WARMUP_USEC:
		await RenderingServer.frame_post_draw
	var frames := 0
	var minimum_visible := UNIT_COUNT
	var started := Time.get_ticks_usec()
	while Time.get_ticks_usec() - started < SAMPLE_USEC:
		await RenderingServer.frame_post_draw
		frames += 1
		minimum_visible = mini(minimum_visible, world.view.actors.size())
	var seconds := float(Time.get_ticks_usec() - started) / 1_000_000.0
	var fps := frames / seconds
	print("T100 FPS: %.2f avg, %d frames in %.2fs, %d units, %d minimum actors, %s, %s" % [
		fps, frames, seconds, UNIT_COUNT, minimum_visible, root.size, RenderingServer.get_current_rendering_driver_name()])
	quit(0 if fps >= MIN_FPS else 1)


func measure_simulation(world) -> void:
	var dt := float(world.params.simulation.step)
	var warmup_steps := roundi(float(WARMUP_USEC) / 1_000_000.0 / dt)
	var sample_steps := roundi(float(SAMPLE_USEC) / 1_000_000.0 / dt)
	for i in warmup_steps:
		world.simulate()
	var samples := PackedInt64Array()
	samples.resize(sample_steps)
	var total := 0
	for i in sample_steps:
		var started := Time.get_ticks_usec()
		world.simulate()
		var elapsed := Time.get_ticks_usec() - started
		samples[i] = elapsed
		total += elapsed
	samples.sort()
	var average := float(total) / sample_steps / 1000.0
	var p95 := float(samples[ceili(sample_steps * 0.95) - 1]) / 1000.0
	print("T103 SIM: %.3f ms avg, %.3f ms p95, %d steps, %d units, %s" % [
		average, p95, sample_steps, world.units.size(), DisplayServer.get_name()])
	quit(0 if average <= MAX_SIM_MS else 1)
