extends SceneTree
## godot --path . --disable-vsync --script res://attempts/single_battle/tests/full_map_benchmark.gd
## godot --headless --path . --script res://attempts/single_battle/tests/full_map_benchmark.gd -- --cpu
## godot --path . --disable-vsync --script res://attempts/single_battle/tests/full_map_benchmark.gd -- --map=lighthouse

const Battle := preload("res://attempts/single_battle/main.tscn")
const View := preload("../siege_view.gd")
const Assets := preload("res://attempts/single_battle/battle_assets.gd")
const UNIT_COUNT := 300
const WARMUP_USEC := 3_000_000
const SAMPLE_USEC := 12_000_000
const MAX_SIM_MS := 9.0
const LIGHTHOUSE_MAX_SIM_MS := 18.0
const MIN_FPS := 55.0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var cpu := args.has("--cpu")
	var sprites := args.has("--sprites")
	var stress := args.has("--feedback-stress")
	var art_metrics := args.has("--map-art-metrics")
	if not cpu and not art_metrics and (DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_driver_name() == "dummy"):
		printerr("T105 FPS requires a graphical Godot session")
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	var startup := Time.get_ticks_usec()
	var world = Battle.instantiate()
	root.add_child(world)
	var ready_at := Time.get_ticks_usec()
	var lighthouse := args.has("--map=lighthouse")
	if world.params.is_empty() or (not world.terrain.lighthouse if lighthouse else world.params.view.get("terrain_scene") != Assets.TERRAIN_SCENE):
		printerr("T100 FPS requires a full map (Grey Tide or --map=lighthouse)")
		quit(2)
		return
	if art_metrics:
		world.set_process(false)
		if world.view == null:
			var view := View.new()
			world.view = view
			world.add_child(view)
			view.setup(world)
		var presentation_at := Time.get_ticks_usec()
		print_field_geometry(world.view.field)
		print("T126 STARTUP: %.1f ms battle, %.1f ms through view setup (%s)" % [
			(ready_at - startup) / 1000.0, (presentation_at - startup) / 1000.0, DisplayServer.get_name()])
		quit()
		return
	if not cpu and (world.view == null or (world.view.field.ground_mesh == null if lighthouse else world.view.field.grey_tide == null)):
		printerr("T100 FPS requires the rendered full map")
		quit(2)
		return
	var points: PackedVector3Array = world.terrain.deployment_area("ghost").cells.duplicate()
	if lighthouse:
		var land := PackedVector3Array()
		for point in points:
			if world.terrain.is_walkable_at(point):
				land.append(point)
		points = land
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
		var kind := "giant" if index % 14 == 0 else "ghost"
		world.spawn(kind, 0, point, world.terrain.zone_at(point))
	world.params.capture.seconds = INF
	world.bot = null
	for unit in world.units:
		unit.hp = 1_000_000.0
	if cpu:
		world.set_process(false)
		measure_simulation(world)
		return
	var feedback = world.view.feedback
	if stress and feedback == null:
		printerr("T107 feedback stress requires feedback to be enabled")
		quit(2)
		return
	var blood = world.view.blood
	if stress:
		# Fill the ground batch without removing any of the 300 combatants.
		for point: Vector3 in points:
			blood.record(point, world.time)
			if blood.waiting.size() == int(blood.config.limit):
				break
	await process_frame
	var warmup := Time.get_ticks_usec()
	while Time.get_ticks_usec() - warmup < WARMUP_USEC:
		await RenderingServer.frame_post_draw
	var frames := 0
	var minimum_visible := UNIT_COUNT
	var minimum_modeled := UNIT_COUNT
	var minimum_blood := int(blood.config.limit)
	var total_calls := 0
	var total_primitives := 0
	var started := Time.get_ticks_usec()
	var next_burst := started
	var unit_index := 0
	while Time.get_ticks_usec() - started < SAMPLE_USEC:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if stress and now >= next_burst:
			# Synthetic visual events keep all 300 combatants alive and the pool busy.
			for i in int(feedback.config.particle_limit):
				var unit = world.units[unit_index % UNIT_COUNT]
				feedback.on_death({"unit": unit})
				feedback.on_hurt({"unit": unit, "damage": float(world.params.units[unit.kind].hp)})
				unit_index += 1
			next_burst = now + 250_000
		frames += 1
		total_calls += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		total_primitives += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		minimum_visible = mini(minimum_visible, world.view.actors.size())
		minimum_modeled = mini(minimum_modeled, world.view.units3d.visible_count if world.view.units3d != null else 0)
		minimum_blood = mini(minimum_blood, blood.batch.visible_instance_count)
	var seconds := float(Time.get_ticks_usec() - started) / 1_000_000.0
	var fps := frames / seconds
	print("T105 FPS: %.2f avg, %d frames in %.2fs, %d units, %d minimum actors, %d minimum 3D models, %s, %s, %s" % [
		fps, frames, seconds, UNIT_COUNT, minimum_visible, minimum_modeled, root.size,
		RenderingServer.get_current_rendering_driver_name(), "sprites" if sprites else "3D + fallback"])
	print("T126 RENDER: %.1f visible 3D draw calls/frame, %.0f visible 3D primitives/frame, %.1f ms through view setup" % [
		float(total_calls) / frames, float(total_primitives) / frames, (ready_at - startup) / 1000.0])
	print_field_geometry(world.view.field)
	if feedback != null:
		print("T107 FEEDBACK: enabled, stress=%s, peak=%d/%d" % [stress, feedback.peak_count, int(feedback.config.particle_limit)])
	var rendered_expected_mode := minimum_modeled == 0 if sprites else minimum_modeled >= needed
	var blood_full := not stress or minimum_blood == int(blood.config.limit)
	if stress:
		print("T118 BLOOD: %d minimum / %d limit" % [minimum_blood, int(blood.config.limit)])
	quit(0 if fps >= MIN_FPS and minimum_visible == UNIT_COUNT and rendered_expected_mode and blood_full else 1)


func print_field_geometry(field: Node3D) -> void:
	var surfaces := 0
	var vertices := 0
	for node: MeshInstance3D in field.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or not node.is_visible_in_tree():
			continue
		surfaces += node.mesh.get_surface_count()
		for surface in node.mesh.get_surface_count():
			vertices += node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX].size()
	for node: MultiMeshInstance3D in field.find_children("*", "MultiMeshInstance3D", true, false):
		var instances := node.multimesh
		if instances == null or instances.mesh == null or not node.is_visible_in_tree():
			continue
		surfaces += instances.mesh.get_surface_count()
		for surface in instances.mesh.get_surface_count():
			vertices += instances.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX].size() * instances.instance_count
	print("T126 GEOMETRY: %d visible scenery mesh surfaces, %d scenery vertices with instancing" % [surfaces, vertices])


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
	var limit := LIGHTHOUSE_MAX_SIM_MS if world.terrain.lighthouse else MAX_SIM_MS
	quit(0 if average <= limit else 1)
