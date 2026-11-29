extends SceneTree
## godot --path . --script res://attempts/single_battle/tests/full_map_benchmark.gd

const Battle := preload("res://attempts/single_battle/main.tscn")
const UNIT_COUNT := 300
const WARMUP_USEC := 3_000_000
const SAMPLE_USEC := 12_000_000


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_driver_name() == "dummy":
		printerr("T100 FPS requires a graphical Godot session")
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	var world = Battle.instantiate()
	root.add_child(world)
	if world.view == null or world.view.field.grey_tide == null:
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
	for unit in world.units:
		unit.hp = 1_000_000.0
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
	quit(0 if fps >= 55.0 else 1)
