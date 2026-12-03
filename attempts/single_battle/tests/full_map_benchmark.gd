extends SceneTree
## godot --path . --disable-vsync --script res://attempts/single_battle/tests/full_map_benchmark.gd -- --map=greytide
## godot --headless --path . --script res://attempts/single_battle/tests/full_map_benchmark.gd -- --map=greytide --cpu
## godot --path . --disable-vsync --script res://attempts/single_battle/tests/full_map_benchmark.gd -- --map=lighthouse
## --perf-breakdown logs server-wide counts for every sampled frame.
## --hide-render=decorations|beam|units|sea ablates one layer of painted Lighthouse.
## With --headless, --map-art-metrics --perf-breakdown reports submitted geometry estimates.

const Battle := preload("res://attempts/single_battle/main.tscn")
const View := preload("../siege_view.gd")
const Assets := preload("res://attempts/single_battle/battle_assets.gd")
const UNIT_COUNT := 300
const WARMUP_USEC := 3_000_000
const SAMPLE_USEC := 12_000_000
const MAX_SIM_MS := 9.0
const LIGHTHOUSE_MAX_SIM_MS := 18.0
const MIN_FPS := 55.0
const LIGHTHOUSE_MIN_FPS := 30.0
const RENDER_LAYERS := ["decorations", "beam", "units", "sea"]


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var cpu := args.has("--cpu")
	var sprites := args.has("--sprites")
	var stress := args.has("--feedback-stress")
	var art_metrics := args.has("--map-art-metrics")
	var breakdown := args.has("--perf-breakdown")
	var hidden_layer := ""
	for arg in args:
		if arg.begins_with("--hide-render="):
			hidden_layer = arg.get_slice("=", 1)
			if hidden_layer not in RENDER_LAYERS:
				printerr("T129 unknown render layer: " + hidden_layer)
				quit(2)
				return
	if not cpu and not art_metrics and (DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_driver_name() == "dummy"):
		printerr("T105 FPS requires a graphical Godot session")
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	var startup := Time.get_ticks_usec()
	var world = Battle.instantiate()
	world.args.map = "greytide"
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
		if not breakdown:
			print_field_geometry(world.view.field)
			print("T126 STARTUP: %.1f ms battle, %.1f ms through view setup (%s)" % [
				(ready_at - startup) / 1000.0, (Time.get_ticks_usec() - startup) / 1000.0, DisplayServer.get_name()])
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
	if not hidden_layer.is_empty() and world.view.field.lighthouse_art == null:
		printerr("T129 render-layer ablation requires painted Lighthouse")
		quit(2)
		return
	if art_metrics or not hidden_layer.is_empty():
		# Populate actor batches and force a lit sample in headless mode.
		if art_metrics and lighthouse:
			world.time = 4.5
			world.update_lighthouse_beam()
		world.view.refresh()
		hide_render_layer(world.view, hidden_layer)
	if art_metrics:
		if lighthouse:
			print_lighthouse_ground(world.view)
		var counts := geometry_counts(world.view)
		print("T129 GEOMETRY: hidden=%s surfaces=%d objects=%d primitives=%d vertices=%d (active scene estimate, before renderer culling)" % [
			hidden_layer if not hidden_layer.is_empty() else "none", counts.x, counts.y, counts.z, counts.w])
		quit()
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
	var samples: Array[Vector4i] = []
	var started := Time.get_ticks_usec()
	var next_burst := started
	var previous_frame := started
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
		if breakdown:
			samples.append(Vector4i(now - previous_frame,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
			previous_frame = now
		total_calls += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		total_primitives += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		minimum_visible = mini(minimum_visible, world.view.actors.size())
		minimum_modeled = mini(minimum_modeled, world.view.units3d.visible_count if world.view.units3d != null else 0)
		minimum_blood = mini(minimum_blood, blood.batch.visible_instance_count)
	var seconds := float(Time.get_ticks_usec() - started) / 1_000_000.0
	var fps := frames / seconds
	if breakdown:
		# Printing during the sample would add terminal I/O to the frame budget.
		var totals := Vector3.ZERO
		for i in samples.size():
			var sample := samples[i]
			totals += Vector3(sample.y, sample.z, sample.w)
			print("T129 FRAME %d: %.3f ms, %d draws, %d objects, %d primitives" % [
				i + 1, sample.x / 1000.0, sample.y, sample.z, sample.w])
		print("T129 PERF: hidden=%s, %.2f fps, %.3f ms/frame, %.1f draws, %.1f objects, %.0f primitives" % [
			hidden_layer if not hidden_layer.is_empty() else "none", fps, 1000.0 / fps,
			totals.x / frames, totals.y / frames, totals.z / frames])
	print("T105 FPS: %.2f avg, %d frames in %.2fs, %d units, %d minimum actors, %d minimum 3D models, %s, %s, %s" % [
		fps, frames, seconds, UNIT_COUNT, minimum_visible, minimum_modeled, root.size,
		RenderingServer.get_current_rendering_driver_name(), "sprites" if sprites else "3D + fallback"])
	print("T126 RENDER: %.1f visible 3D draw calls/frame, %.0f visible 3D primitives/frame, %.1f ms through view setup" % [
		float(total_calls) / frames, float(total_primitives) / frames, (ready_at - startup) / 1000.0])
	print_field_geometry(world.view.field)
	if feedback != null:
		print("T107 FEEDBACK: enabled, stress=%s, peak=%d/%d, death particles=%d/%d" % [
			stress, feedback.peak_count, int(feedback.config.particle_limit), feedback.death_peak, feedback.DEATH_LIMIT])
	var rendered_expected_mode := minimum_modeled == 0 if sprites else minimum_modeled >= needed
	var blood_full := not stress or minimum_blood == int(blood.config.limit)
	if stress:
		print("T118 BLOOD: %d minimum / %d limit" % [minimum_blood, int(blood.config.limit)])
	var target_fps := LIGHTHOUSE_MIN_FPS if lighthouse else MIN_FPS
	if lighthouse:
		if breakdown:
			print_lighthouse_ground(world.view)
		print("T131 FPS TARGET: %.2f / %.0f fps" % [fps, target_fps])
	var fps_valid := fps >= target_fps or not hidden_layer.is_empty()
	quit(0 if fps_valid and minimum_visible == UNIT_COUNT and rendered_expected_mode and blood_full else 1)


func hide_render_layer(view: View, layer: String) -> void:
	if layer == "units":
		if view.units3d != null:
			view.units3d.hide()
		for actor: Dictionary in view.actors.values():
			actor.root.hide()
	elif layer == "beam":
		view.field.lamp.sweep_visible = false
		view.field.lamp.sync(view.camera.basis)
	elif layer == "sea":
		view.field.water_mesh.hide()
	elif layer == "decorations":
		var art = view.field.lighthouse_art
		for node: Node3D in art.get_children():
			if node not in [art.land.ground, art.land.water, art.land.courtyard.instance, art.settlement.gate]:
				node.hide()


func print_lighthouse_ground(view: View) -> void:
	var terrain = view.field.lighthouse_art.land
	var arrays: Array = terrain.ground.mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var ground := 0
	for i in range(0, indices.size(), 3):
		ground += int(uv[indices[i]].x > 0.5)
	var yard: Mesh = terrain.courtyard.instance.mesh
	var paving_triangles := mesh_counts(yard, 1, null).z
	print("T133 GROUND: %d ground triangles, %d merged terrain triangles, %d slabs / %d paving triangles" % [
		ground, indices.size() / 3, terrain.courtyard.slabs.size(), paving_triangles])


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
		var count := instances.instance_count if instances.visible_instance_count < 0 else instances.visible_instance_count
		for surface in instances.mesh.get_surface_count():
			vertices += instances.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX].size() * count
	print("T126 GEOMETRY: %d visible scenery mesh surfaces, %d scenery vertices with instancing" % [surfaces, vertices])


func geometry_counts(root_node: Node3D) -> Vector4i:
	var counts := Vector4i.ZERO
	for node: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
		if node.is_visible_in_tree() and node.mesh != null:
			counts += mesh_counts(node.mesh, 1, node.material_override)
	for node: MultiMeshInstance3D in root_node.find_children("*", "MultiMeshInstance3D", true, false):
		var batch := node.multimesh
		if node.is_visible_in_tree() and batch != null and batch.mesh != null:
			var instances := batch.instance_count if batch.visible_instance_count < 0 else batch.visible_instance_count
			counts += mesh_counts(batch.mesh, instances, node.material_override)
	# Sprite3D combat markers are single two-triangle surfaces.
	for node: Sprite3D in root_node.find_children("*", "Sprite3D", true, false):
		if node.is_visible_in_tree() and node.texture != null:
			counts += Vector4i(1, 1, 2, 4)
	return counts


func mesh_counts(mesh: Mesh, instances: int, override: Material) -> Vector4i:
	if instances == 0:
		return Vector4i.ZERO
	var counts := Vector4i(0, 1, 0, 0)
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: int = arrays[Mesh.ARRAY_VERTEX].size()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var size := vertices if indices.is_empty() else indices.size()
		if not indices.is_empty():
			var referenced := PackedByteArray()
			referenced.resize(vertices)
			for index in indices:
				referenced[index] = 1
			vertices = referenced.count(1)
		var primitives := size / 3
		if mesh is ArrayMesh:
			match mesh.surface_get_primitive_type(surface):
				Mesh.PRIMITIVE_TRIANGLE_STRIP, Mesh.PRIMITIVE_LINE_STRIP:
					primitives = size - (2 if mesh.surface_get_primitive_type(surface) == Mesh.PRIMITIVE_TRIANGLE_STRIP else 1)
				Mesh.PRIMITIVE_LINES:
					primitives = size / 2
				Mesh.PRIMITIVE_POINTS:
					primitives = size
		var material := override if override != null else mesh.surface_get_material(surface)
		var passes := 1
		while material != null and material.next_pass != null:
			passes += 1
			material = material.next_pass
		counts += Vector4i(passes, 0, primitives * instances * passes, vertices * instances * passes)
	return counts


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
