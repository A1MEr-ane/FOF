extends SceneTree
## Builds the real view under the headless driver to verify camera, input and asset hookup.

const Battle := preload("res://attempts/single_battle/main.tscn")
const View := preload("res://attempts/single_battle/siege_view.gd")
const Map := preload("res://attempts/single_battle/siege_map.gd")
const Assets := preload("res://attempts/single_battle/battle_assets.gd")
const Sprites := preload("res://attempts/single_battle/battle_sprites.gd")
const Units := preload("res://attempts/single_battle/battle_units3d.gd")
const Soldier := preload("res://attempts/single_battle/siege_unit.gd")
const Scenario := preload("res://attempts/single_battle/tests/behavior_scenario.gd")
const EntranceScenario := preload("res://attempts/single_battle/tests/scenarios/u05_entrance.gd")
const ELEVATION_FIXTURE := "res://attempts/single_battle/tests/fixtures/elevation_test.json"

var failures := 0

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	root.size = Vector2i(1280, 720)
	var world = Battle.instantiate()
	world.args.map = "greytide"
	root.add_child(world)
	world.set_process(false)
	world.bot = null
	var walkable_before: PackedByteArray = world.terrain.walkable_cells.duplicate()
	var map_before: Dictionary = world.params.map.duplicate(true)
	var view := View.new()
	world.add_child(view)
	view.setup(world)
	await process_frame
	if world.args.has("test-water-deploy"):
		check_water_deployment(view, world)
		print("T98 WATER PROFILE: %d failures" % failures)
		world.free()
		quit(0 if failures == 0 else 1)
		return
	check(view.clock_label.text.ends_with("05:00"), "the HUD starts at five minutes")
	check(view.unit_cards.size() == 4 and view.fire_bar.value == world.fire, "four cards and the fire gauge use the scene state")
	check_camera(view, world)
	check_map_labels(view, world)
	check_deployment(view, world)
	check_unit_deployment(view, world)
	var elevation: bool = world.terrain.level_height > 0
	var full_map: bool = not elevation and not world.args.has("graybox") and world.params.view.get("terrain_scene") == Assets.TERRAIN_SCENE
	check((view.field.grey_tide != null) == full_map, "the navigation layout selects the matching map presentation")
	if full_map:
		check_t111_layout(view, world, walkable_before, map_before)
		check_flat_map(view, world)
		var scenario := Scenario.new()
		scenario.configure("E", "Elevation presentation", 0, {}, ELEVATION_FIXTURE)
		scenario.make_world()
		var elevated_view := View.new()
		root.add_child(elevated_view)
		elevated_view.setup(scenario.w)
		check_elevation(elevated_view, scenario.w)
		elevated_view.free()
		scenario.dispose()
	elif elevation:
		check_elevation(view, world)
	for kind in Sprites.FOLDERS:
		var id: String = Sprites.FOLDERS[kind]
		var path := Sprites.UNITS.path_join(id).path_join(id)
		var exists := FileAccess.file_exists(path + "_uv.json") and FileAccess.file_exists(path + "_ink.png")
		check(view.sprites.atlases.has(kind) == exists, "atlas or sample is selected for " + id)
		check(view.sprites.appearance(kind, "walk", 0.2).texture != null, "a display frame exists for " + id)
	if view.sprites.atlases.has("ghost"):
		var pile := view.sprites.clip_for("ghost", "bone_pile")
		check(pile.tiles.size() >= 2 and pile.loop, "the zombie uses its downed frames")
	check_unit_models(view, world)
	check_entrance_behavior()
	world.time = 300.0
	world.resolve_outcome()
	view.refresh()
	check(view.clock_label.text.ends_with("00:00") and view.end_panel.visible and world.outcome == world.Outcome.LOST,
		"dawn stops deployment and displays the defeat result")
	print("T90 PRESENTATION: %d failures, terrain=%s, atlases=%d/%d" % [failures,
		"T100 Grey Tide" if full_map else ("T97 graybox" if elevation else "graybox"), view.sprites.atlases.size(), Sprites.FOLDERS.size()])
	world.free()
	quit(0 if failures == 0 else 1)

func check_entrance_behavior() -> void:
	var scenario := EntranceScenario.new()
	scenario.configure("U05", "出场保护、守军威胁和出场后激活", EntranceScenario.DURATION, {})
	scenario.run_headless()
	scenario.print_result()
	failures += scenario.failures.size()
	scenario.dispose()

func check_unit_models(view: View, world) -> void:
	var point: Vector3 = world.terrain.vec(world.params.strategies.deploy_points.main)
	for kind in ["ghost", "giant"]:
		world.spawn(kind, 0, world.terrain.nearest_deploy_point(point, kind), "coast")
		point.x += 1.5
	view.refresh()
	var modeled := 0
	var zombie_models := {}
	for unit in world.units:
		var recipe: String = "pikeman" if unit.kind == "pike" else Sprites.FOLDERS[unit.kind]
		var has_model: bool = not world.args.has("sprites") and ResourceLoader.exists("res://assets/models/units/" + recipe + ".scn", "PackedScene")
		if has_model:
			modeled += 1
		var sprite: Sprite3D = view.actors[unit.id].sprite
		check((sprite == null) == has_model, "model or sprite fallback is selected for " + recipe)
		if sprite != null:
			check(sprite.texture != null, "fallback displays a texture for " + recipe)
		if unit.kind == "ghost" and view.units3d != null:
			zombie_models[view.units3d.model_for(unit)] = true
	if view.units3d != null:
		check(view.units3d.visible_count == modeled, "3D batches contain all modeled units")
		check(zombie_models.size() == 3 and not zombie_models.has(null), "zombie IDs distribute across all three loaded meshes")
		check_pike_poses(view.units3d)
		for model in view.units3d.models.values():
			check(model.atlas != null and model.atlas.get_height() > 1
				and model.clips.has("idle") and model.clips.has("walk"), "model has distinct sampled pose rows")
			check_atlas_boundaries(model)
		if view.units3d.models.has("assassin"):
			check_assassin_batches(view, world, world.terrain.nearest_deploy_point(point, "assassin"))

func check_pike_poses(units: Units) -> void:
	var unit := Soldier.new()
	unit.kind = "pike"
	var model := units.model_for(unit)
	check(model != null and model.clips.has("brace") and model.clips.has("attack")
		and model.body.instances.mesh != null, "pike selects the pikeman model and its authored poses")
	var actor := {}
	unit.walk_dir = Vector3.RIGHT
	check(Units.pike_pose(unit, "walk", actor, 1.0) == "walk", "pikeman walks when moving")
	unit.walk_dir = Vector3.ZERO
	check(Units.pike_pose(unit, "idle", actor, 1.1) == "brace"
		and Units.pike_pose(unit, "attack", actor, 1.5) == "brace", "pikeman finishes bracing after stopping")
	check(Units.pike_pose(unit, "idle", actor, 1.8) == "idle"
		and Units.pike_pose(unit, "attack", actor, 1.8) == "attack", "pikeman follows the simulation pose after bracing")

func check_atlas_boundaries(model: Units.Model) -> void:
	var image := model.atlas.get_image()
	check(model.atlas_rows == image.get_height() - 1, "normalized poses address the first and last texel centers")
	var half := PackedByteArray([0, 0])
	for span: Vector2i in model.clips.values():
		var last := span.x + span.y
		# Quantize as Compatibility does, then map back to a linear-filter tap position.
		for phase: float in [0.0, 0.001, 0.5, 0.999, 1.0]:
			half.encode_half(0, (span.x + phase * span.y) / float(model.atlas_rows))
			var sample_row := half.decode_half(0) * model.atlas_rows
			check(floori(sample_row) >= span.x - 1 and ceili(sample_row) <= last + 1,
				"quantized pose taps stay within the padded action")
		var padding_matches := true
		for x in image.get_width():
			padding_matches = padding_matches and image.get_pixel(x, span.x - 1) == image.get_pixel(x, span.x)
			padding_matches = padding_matches and image.get_pixel(x, last + 1) == image.get_pixel(x, last)
		check(padding_matches, "padding duplicates both endpoint poses")

func check_assassin_batches(view: View, world, point: Vector3) -> void:
	var model: Units.Model = view.units3d.models.assassin
	var body_count := model.body.count
	var stealth_count := model.stealth.count
	var assassin = world.spawn("assassin", 0, point, "coast")
	var original_time: float = world.time
	view.refresh_units(1.0)
	check(model.stealth.count == stealth_count + 1 and model.body.count == body_count,
		"a hidden assassin occupies the stealth batch in its first frame")
	assassin.detected = true
	view.refresh_units(1.0)
	check(model.stealth.count == stealth_count and model.body.count == body_count + 1,
		"detection moves the assassin to the body batch in the same frame")

	var duration := float(world.params.combat.animation_lengths.hurt)
	assassin.hurt_until = world.time + duration
	world.time += 0.067
	view.refresh_units(1.0)
	var actor: Dictionary = view.actors[assassin.id]
	check(is_equal_approx(actor.get("hurt_started", -INF), original_time), "the first hit sets the displayed reaction start")
	world.time += 0.033
	assassin.hurt_until = world.time + duration
	view.refresh_units(1.0)
	check(is_equal_approx(actor.get("hurt_started", -INF), original_time),
		"a second hit during the displayed reaction does not rewind the atlas pose")
	world.time = assassin.hurt_until + 0.01
	view.refresh_units(1.0)
	assassin.hurt_until = world.time + duration
	view.refresh_units(1.0)
	check(is_equal_approx(actor.get("hurt_started", -INF), world.time),
		"a new reaction after recovery starts at the first pose")

	assassin.detected = false
	view.refresh_units(1.0)
	assassin.die(null)
	view.refresh_units(1.0)
	check(model.stealth.count == stealth_count and model.body.count == body_count + 1,
		"death moves a hidden assassin directly to the body batch")
	world.time += view.action_seconds(assassin, "death", true) * 0.95
	view.refresh_units(1.0)
	check(model.body.count == body_count + 1, "the death pose stays visible through the sink animation")
	world.time += 0.08
	view.refresh_units(1.0)
	check(model.body.count == body_count, "the body batch drops the finished death pose")

	var capacity := model.stealth.instances.instance_count
	for i in capacity + 1:
		world.spawn("assassin", 0, point + Vector3(i * 0.31, 0, 0), "coast")
	view.refresh_units(1.0)
	check(model.stealth.instances.instance_count > capacity and model.stealth.count == stealth_count + capacity + 1,
		"growth publishes every stealth instance in the frame that reallocates")
	world.time = original_time

func check_t111_layout(view: View, world, walkable_before: PackedByteArray, map_before: Dictionary) -> void:
	var terrain: Map = world.terrain
	var cfg: Dictionary = world.params.map
	var art = view.field.grey_tide
	var start: Vector3 = world.zone_point("coast")
	var start_index := terrain.index(terrain.tile(start))
	var reached := {start_index: true}
	var queue := PackedInt32Array([start_index])
	var cursor := 0
	while cursor < queue.size():
		var index := queue[cursor]
		cursor += 1
		for step: Array in terrain.neighbors(index, false):
			var next: int = step[0]
			if not reached.has(next):
				reached[next] = true
				queue.append(next)

	var inside := Rect2i(15, 4, 35, 24)
	var leaks: Array[Vector2i] = []
	var deployable: Array[Vector2i] = []
	var shore_mismatches: Array[Vector2i] = []
	for z in terrain.depth:
		for x in terrain.width:
			var tile := Vector2i(x, z)
			var center := Vector2(tile) + Vector2.ONE * 0.5
			var point := Vector3(center.x, 0, center.y)
			if terrain.is_land_at(point) != art.land.is_dry(center):
				shore_mismatches.append(tile)
			if inside.has_point(tile) and terrain.walkable(tile):
				if reached.has(terrain.index(tile)):
					leaks.append(tile)
				if terrain.can_deploy_at(point, "ghost") or terrain.can_deploy_at(point, "lich") or terrain.can_deploy_at(point, "giant"):
					deployable.append(tile)
	check(terrain.is_walkable_at(start) and reached.size() > 1 and leaks.is_empty(),
		"closed wall blocks every inland route from the landing (no cave edges): %s" % [leaks])
	check(deployable.is_empty(), "every walkable city cell is forbidden to ordinary deployments: %s" % [deployable])
	check(shore_mismatches.is_empty(), "dry land mesh and navigation agree at cell centers: %s" % [shore_mismatches])
	check(inside.has_point(terrain.tile(terrain.vec(cfg.port))) and terrain.is_walkable_at(terrain.vec(cfg.port))
		and inside.has_point(terrain.tile(terrain.vec(cfg.boat))) and not terrain.is_land_at(terrain.vec(cfg.boat)),
		"defenders board on a dry point and both the port and the water mooring are inside the walls")
	check(reached.has(terrain.cave_a) and not reached.has(terrain.cave_b)
		and inside.has_point(terrain.tile(terrain.vec(cfg.cave_b)))
		and terrain.neighbors(terrain.cave_a, true).any(func(edge): return edge[0] == terrain.cave_b),
		"the tunnel is a separate connection from the landing to the sealed city")
	for tile: Vector2i in terrain.rect_cells(cfg.water_gate):
		check(not terrain.is_land_at(terrain.point(terrain.index(tile))), "the water gate has no dry crossing")

	var outside := [Vector2(-1.5, 16.5), Vector2(26.5, -1.5), Vector2(58.5, 8.5)]
	for point: Vector2 in outside:
		var p := Vector3(point.x, 0, point.y)
		check(art.land.is_dry(point) and not terrain.is_land_at(p)
			and not terrain.is_walkable_at(p) and not terrain.can_deploy_at(p, "ghost"),
			"rendered land beyond the grid never becomes navigable or deployable")
	check(terrain.walkable_cells == walkable_before and cfg == map_before,
		"building the render scene never changes navigation or rule data")
	var expected := PackedByteArray()
	expected.resize(terrain.width * terrain.depth)
	for entry: Array in cfg.land_rects:
		for tile: Vector2i in terrain.rect_cells(entry):
			expected[terrain.index(tile)] = 1
	for entry: Array in cfg.wall_rects + cfg.get("blocked_rects", []) + cfg.scenery_rects:
		for tile: Vector2i in terrain.rect_cells(entry):
			expected[terrain.index(tile)] = 0
	check(terrain.walkable_cells == expected, "only map land and predeclared wall/scenery footprints determine walkability")

	var dressing := art.get_node("MapDressing") as Node3D
	var instances := 0
	for child in dressing.get_children():
		check(child is MultiMeshInstance3D, "dressing uses MultiMesh: " + str(child.name))
		if child is MultiMeshInstance3D:
			instances += child.multimesh.instance_count
	check(instances > 0 and instances == dressing.get_meta("instance_count"), "dressing batch instance count is recorded")
	print("T111 MAP: %d decoration instances, %d batches, %d reachable exterior cells, %d interior leaks" % [
		instances, dressing.get_child_count(), reached.size(), leaks.size()])

func check_flat_map(view: View, world) -> void:
	var field = view.field
	var art = field.grey_tide
	var terrain = world.terrain
	var base: float = world.params.map.base_height
	for point: Vector3 in [Vector3(29.5, 0, 40.5), Vector3(9.5, 0, 24.5),
			Vector3(29.5, 0, 32.5), world.zone_point("keep")]:
		check(is_equal_approx(terrain.height_at(point), base) and is_equal_approx(art.land.height_at(Vector2(point.x, point.z)), base),
			"flat navigation and mesh share the same land height")
	check(is_equal_approx(field.water_mesh.position.y, terrain.water_height), "the sea surface matches picking height")
	check(terrain.capture_zone_at(world.zone_point("keep")) == "keep"
		and terrain.zone_at(Vector3(26.5, 0, 12.5)) == "keep"
		and terrain.capture_zone_at(Vector3(26.5, 0, 12.5)).is_empty(), "only the open courtyard contributes to keep capture")
	for guard in world.sides[1].units:
		check(terrain.is_walkable_at(guard.nav_pos), "a starting guard stands on walkable ground")
		if guard.kind == "archer":
			check(view.actors[guard.id].root.position.y > base + 0.5
				and not terrain.can_deploy_at(guard.nav_pos, "assassin"), "the archer stands visibly on the deck inside its deployment buffer")
	var gate := art.get_node("GateLeaves") as Node3D
	var debris := art.get_node("GateDebris") as Node3D
	check(gate.visible and not debris.visible, "the gate starts with leaves across the arch")
	world.terrain.gate_open = true
	world.terrain.change(world.params.map.gate_rect, true, world.time, "defender_opened_gate")
	field.sync()
	check(not gate.visible and not debris.visible, "gate leaves follow the open navigation state")
	world.terrain.gate_broken = true
	world.terrain.weak_broken = true
	world.terrain.change(world.params.map.weak_rect, true, world.time, "weak_wall_breached")
	field.sync()
	check(debris.visible and not art.get_node("weak_wall").visible, "the broken gate and weak-wall breach follow simulation state")

func check_elevation(view: View, world) -> void:
	var terrain = world.terrain
	var base := Vector3(29.5, 0, 40.5)
	var terrace := Vector3(12.5, 0, 31.5)
	var highland := Vector3(12.5, 0, 24.5)
	var ramp := Vector3(29.5, 0, 32.5)
	var height: float = terrain.level_height
	check(is_equal_approx(terrain.height_at(terrace) - terrain.height_at(base), height)
		and is_equal_approx(terrain.height_at(highland) - terrain.height_at(terrace), height), "three terraces use an even step")
	check(terrain.on_ramp(ramp) and terrain.height_at(ramp) > terrain.height_at(base)
		and terrain.height_at(ramp) < terrain.height_at(terrace), "the gate approach has a continuous slope")
	for pos in [base, terrace, highland, ramp]:
		var ground_pos := view.ground(pos)
		check(view.mouse_world(view.camera.unproject_position(ground_pos)).distance_to(ground_pos) < 0.02,
			"all three levels and the gate ramp are pickable")
	check(world.can_deploy(base) and world.can_deploy(terrace) and world.can_deploy(highland),
		"each elevation offers legal deployment")
	check(not world.can_deploy(world.zone_point("keep")), "elevation leaves the keep inside the forbidden zone")
	world.terrain.gate_open = true
	world.terrain.change(world.params.map.gate_rect, true, world.time, "defender_opened_gate")
	view.field.sync()
	check(not view.field.structures.gate.visible, "the graybox gate follows navigation state")
	world.terrain.weak_broken = true
	world.terrain.change(world.params.map.weak_rect, true, world.time, "weak_wall_breached")
	view.field.sync()
	check(not view.field.structures.weak.visible, "the graybox weak wall follows the simulation breach")

func check_camera(view: View, world) -> void:
	var camera = view.camera
	var full_pose: Transform3D = camera.transform
	var full_size: float = camera.size
	var viewport: Rect2 = root.get_visible_rect()
	for x in [0.0, float(world.terrain.width)]:
		for z in [0.0, float(world.terrain.depth)]:
			check(viewport.has_point(camera.unproject_position(Vector3(x, 0, z))), "default camera frames every map corner")
	check(view.zone_markers.size() == world.zones.size(), "every zone has a world marker")
	var land: Vector3 = view.ground(Vector3(29, 0, 40))
	check(view.mouse_world(camera.unproject_position(land)).distance_to(land) < 0.02, "the shore is pickable")
	var cursor: Vector2 = viewport.get_center() + Vector2(54, 40)
	var anchor: Vector3 = Plane(Vector3.UP, 0.3).intersects_ray(camera.project_ray_origin(cursor), camera.project_ray_normal(cursor))
	var scroll := InputEventMouseButton.new()
	scroll.button_index = MOUSE_BUTTON_WHEEL_UP
	scroll.pressed = true
	scroll.position = cursor
	scroll.factor = 1.0
	view._unhandled_input(scroll)
	check(is_equal_approx(camera.size, full_size) and camera.target_size < full_size, "zoom targets a new size without a jump")
	camera.advance(0.016)
	check(camera.size < full_size and camera.size > camera.target_size, "zoom advances smoothly")
	check(camera.unproject_position(anchor).distance_to(cursor) < 0.05, "the cursor's map point stays anchored during zoom")
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = viewport.get_center()
	pinch.factor = 5.0
	view._unhandled_input(pinch)
	camera.advance(1.0)
	check(is_equal_approx(camera.size, camera.closest_size), "pinch reaches the minimum camera size")
	check(is_equal_approx(1080.0 * float(world.params.view.sprite_heights.ghost) / camera.size, 90.0),
		"the closest sprite height is 90 pixels at 1080p")
	var before: Vector3 = camera.focus
	var drag := InputEventMouseButton.new()
	drag.button_index = MOUSE_BUTTON_RIGHT
	drag.position = cursor
	drag.pressed = true
	view._unhandled_input(drag)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(4200, -2000)
	motion.position = cursor + motion.relative
	view._input(motion)
	check(camera.focus == before and camera.target_focus != before, "drag pans toward a new focus with easing")
	camera.advance(0.016)
	check(camera.focus != before and camera.focus != camera.target_focus, "pan advances smoothly")
	camera.advance(1.0)
	check(camera.basis.is_equal_approx(full_pose.basis), "zoom and drag retain the fixed camera angle")
	for x in [0.0, viewport.size.x]:
		for y in [0.0, viewport.size.y]:
			var pos: Vector3 = Plane(Vector3.UP, 0.3).intersects_ray(camera.project_ray_origin(Vector2(x, y)), camera.project_ray_normal(Vector2(x, y)))
			check(Rect2(0, 0, world.terrain.width, world.terrain.depth).grow(0.02).has_point(Vector2(pos.x, pos.z)),
				"the closest camera cannot be dragged beyond the map")
	drag.pressed = false
	view._input(drag)
	var trackpad_scroll := InputEventPanGesture.new()
	trackpad_scroll.position = cursor
	trackpad_scroll.delta = Vector2(0, 24.0)
	view._unhandled_input(trackpad_scroll)
	camera.advance(1.0)
	check(is_equal_approx(camera.size, full_size) and camera.transform.is_equal_approx(full_pose),
		"two-finger scrolling zooms out to the centered full map")

func check_map_labels(view: View, world) -> void:
	var camera := view.camera
	var focus := camera.focus
	view.refresh_world_markers()
	check(view.gate_marker.visible and view.zone_markers.keep.visible and view.zone_markers.plaza.visible,
		"the overview retains the gate and main zones")
	check(not view.zone_markers.highland.visible and not view.zone_markers.keep.text.contains("\n"),
		"the overview hides the secondary zone and troop counts")
	camera.set_pose(focus, lerpf(camera.full_size, camera.closest_size, 0.48))
	view.refresh_world_markers()
	check(view.zone_markers.highland.visible and view.zone_markers.keep.text.contains("\n"),
		"the middle zoom reveals the secondary zone and troop counts")
	for zone in world.params.map.zones:
		if zone.id == "plaza":
			var original: Array = zone.center
			zone.center = world.params.map.zones[-1].center
			# 主堡标签放到画面中央，避开 HUD 占用区，只检验区域标签之间的优先级。
			camera.set_pose(world.zone_point("keep"), camera.size)
			view.refresh_world_markers()
			check(view.zone_markers.keep.visible and not view.zone_markers.plaza.visible,
				"the main keep label wins when projected zones overlap")
			zone.center = original
			break
	camera.set_pose(focus, camera.full_size)
	view.refresh_world_markers()

func check_deployment(view: View, world) -> void:
	var interior := Vector3(28.5, 0, 25.5)
	var boundary := Vector3(28.5, 0, 29.0)
	var gate := Vector3(28.5, 0, 28.5)
	var land := Vector3(28.5, 0, 40.5)
	var highland := Vector3(12.5, 0, 24.5)
	var approach := Vector3(28.5, 0, 31.5)
	var water := Vector3(2.5, 0, 45.5)
	var cave := Vector3(45.5, 0, 37.5)
	var city_region: int = world.terrain.deployment_region_at(interior)
	var cave_region: int = world.terrain.deployment_region_at(cave)
	var fire_before: float = world.fire
	var buffer := float(world.params.deployment.building_buffer)
	check(world.terrain.is_walkable_at(interior) and city_region >= 0, "the closed walls enclose even walkable city ground")
	check(not world.deploy(interior) and world.fire == fire_before and world.spawned[0] == 0,
		"interior deployment is rejected without spending fire or spawning")
	check(not world.can_deploy(boundary), "the boundary itself rejects deployment")
	check(not world.can_deploy(water) and world.terrain.deployment_region_at(water) < 0, "water cannot be deployed on")
	check(world.can_deploy(land) and world.can_deploy(highland) and world.can_deploy(approach),
		"all legal land is deployable, including the highland and ground formerly inside the line")
	check(cave_region >= 0 and cave_region != city_region and not world.can_deploy(cave),
		"the exterior cave has its own forbidden region")
	check(not world.can_deploy(Vector3(46.8 + buffer - 0.01, 0, 37.5))
		and world.can_deploy(Vector3(46.8 + buffer + 0.01, 0, 37.5)), "the cave buffer uses the configured continuous width")
	var coast_guard: Vector3 = world.terrain.vec(world.params.garrisons[0].anchor)
	check(world.terrain.deployment_region_at(coast_guard) >= 0, "the coast garrison has a deployment buffer")
	if world.terrain.level_height > 0 or view.field.imported != null or view.field.grey_tide != null:
		check(not world.can_deploy(Vector3(7.5, 0, 40.5)) and not world.can_deploy(Vector3(9.2, 0, 40.5)),
			"the exterior house and its adjacent walkable band both reject deployment")
		check(not world.can_deploy(Vector3(6.5, 0, 22.25)), "the highland tower has an exterior buffer")
		if view.field.grey_tide != null:
			check(world.can_deploy(Vector3(24.5, 0, 45.5)), "the landing beach has no dock footprint")
			var grove := Vector3(17.5, 0, 41.5)
			var beside := Vector3(18.24, 0, 41.5)
			check(world.terrain.deployment_region_at(grove) < 0 and world.can_deploy(beside)
				and world.can_deploy(beside, "giant"), "scenery adds no forbidden rectangle or deployment buffer")
			check(not world.terrain.is_walkable_at(grove) and not world.can_deploy(grove)
				and not world.terrain.line_clear(Vector3(16.5, 0, 41.5), beside),
				"the occupied grove cell still blocks movement and placement")
	for hint in [land, approach, highland]:
		check(world.terrain.nearest_deploy_point(hint) == hint, "the bot keeps a legal hint in each approach")
	var fallback: Vector3 = world.terrain.nearest_deploy_point(cave)
	check(world.can_deploy(fallback) and fallback.distance_to(cave) < 3.0, "the bot corrects a forbidden hint to nearby legal land")

	world.terrain.change(world.params.map.gate_rect, true, world.time, "deployment_test_open")
	world.zones.plaza.owner = "ghost"
	check(world.terrain.is_walkable_at(gate) and not world.can_deploy(gate) and not world.can_deploy(interior),
		"breaches and capture do not permit spawning past the wall")
	world.terrain.change(world.params.map.gate_rect, false, world.time, "deployment_test_close")
	world.zones.plaza.owner = "defender"

	check(not view.unit_cards.ghost.button_pressed and view.field.deployment_hint_strength == 0.0
		and view.field.ground_mesh.material_overlay == null, "deployment starts without a line or tint")
	view.unit_cards.ghost.pressed.emit()
	view.refresh()
	view.field.deployment_advance_hint(0.15)
	check(view.field.deployment_hint_strength == 1.0 and view.unit_cards.ghost.button_pressed
		and view.field.ground_mesh.material_overlay == null, "selecting a card displays its tint without triggering a forbidden flash")
	var endpoint_counts := {}
	var edges: PackedVector2Array = world.terrain.deployment_area("ghost").edges
	for vertex in edges:
		endpoint_counts[vertex] = int(endpoint_counts.get(vertex, 0)) + 1
	check(not endpoint_counts.is_empty() and endpoint_counts.values().all(func(count): return int(count) % 2 == 0),
		"the union boundary consists of closed outlines")

	var inside_screen: Vector2 = view.camera.unproject_position(view.ground(interior))
	var shore_screen: Vector2 = view.camera.unproject_position(view.ground(land))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = view.camera.unproject_position(view.ground(gate))
	view._unhandled_input(click)
	world.simulate()
	check(view.field.deployment_flash_region == city_region and view.field.ground_mesh.material_overlay == view.field.deployment_flash_material
		and world.spawned[0] == 0 and world.fire_spent == 0.0, "clicking the wall flashes the city without deploying")
	view.field.deployment_advance_flash(0.2)
	check(is_equal_approx(view.field.deployment_flash_material.get_shader_parameter("strength"), 0.5),
		"the region flash fades over real time")
	view.update_pointer(inside_screen, true)
	check(is_equal_approx(view.field.deployment_flash_left, 0.2), "holding in the same region does not restart the flash")
	view.update_pointer(view.camera.unproject_position(view.ground(cave)), true)
	check(view.field.deployment_flash_region == cave_region and is_equal_approx(view.field.deployment_flash_left, 0.4),
		"dragging into another forbidden region flashes only that region")
	view.field.deployment_advance_flash(0.4)
	view.field.deployment_advance_hint(0.6)
	check(view.field.ground_mesh.material_overlay == null and view.field.deployment_hint_strength == 1.0,
		"the flash expires independently while the hint is still at full strength")
	click.pressed = false
	view._input(click)

	var cancel := InputEventKey.new()
	cancel.physical_keycode = KEY_ESCAPE
	cancel.pressed = true
	view._unhandled_input(cancel)
	view.refresh()
	check(not view.unit_cards.ghost.button_pressed and view.field.deployment_hint_strength == 0.0,
		"cancelling the card clears a visible hint immediately")
	view.update_pointer(inside_screen, true)
	check(view.rejected_cursor.visible and not view.preview.visible, "the cursor rejects a city point")
	view.update_pointer(shore_screen, true)
	check(not view.rejected_cursor.visible and view.preview.visible, "a legal point shows the placement ring")

	click.pressed = true
	click.position = shore_screen
	view._unhandled_input(click)
	world.simulate()
	check(world.spawned[0] == 1, "press deploys at the first fixed step")
	var dragged: Vector3 = view.ground(land + Vector3.RIGHT * 5.0)
	view.update_pointer(view.camera.unproject_position(dragged), true)
	for step in 6:
		world.simulate()
	check(world.spawned[0] == 2 and absf(float(world.input_events[-1].point[0]) - dragged.x) < 0.02,
		"holding keeps its cadence and places at the dragged point")
	view.update_pointer(inside_screen, true)
	for step in 6:
		world.simulate()
	check(world.spawned[0] == 2 and view.field.deployment_flash_region == city_region, "dragging through the city pauses deployment and flashes the city")
	view.update_pointer(shore_screen, true)
	world.simulate()
	check(world.spawned[0] == 3, "dragging back to the shore resumes while still held")
	click.pressed = false
	view._input(click)
	for step in 12:
		world.simulate()
	check(world.spawned[0] == 3, "release stops repeated deployment")

func check_unit_deployment(view: View, world) -> void:
	var terrain = world.terrain
	var buffer := float(world.params.deployment.building_buffer)
	var giant_buffer := buffer * float(world.params.units.giant.deploy_profile.buffer_scale)
	var near_cave := Vector3(46.8 + giant_buffer - 0.01, 0, 37.5)
	var beyond_cave := near_cave + Vector3.RIGHT * 0.02
	var interior := Vector3(28.5, 0, 25.5)
	var near_inner_cave := Vector3(23.1, 0, 20.3)
	var water := Vector3(2.5, 0, 45.5)
	var count: int = world.spawned[0]
	var fire_before: float = world.fire
	check(giant_buffer > buffer and world.can_deploy(near_cave, "ghost") and world.can_deploy(near_cave, "lich")
		and not world.can_deploy(near_cave, "giant") and world.can_deploy(beyond_cave, "giant"),
		"the giant uses its configured extra clearance on continuous ground")
	check(not world.deploy(near_cave, "giant") and not world.deploy(interior, "ghost")
		and not world.deploy(interior, "lich") and not world.deploy(interior, "giant"), "restricted deployments are rejected")
	check(terrain.is_walkable_at(near_inner_cave) and not world.deploy(near_inner_cave, "assassin")
		and world.spawned[0] == count and world.fire == fire_before, "interior building clearance applies to assassins without a cost on rejection")
	check(world.can_deploy(interior, "assassin") and terrain.nearest_deploy_point(interior, "assassin") == interior,
		"the assassin and bot may use an empty city point")
	var fallback: Vector3 = terrain.nearest_deploy_point(near_cave, "giant")
	check(fallback != near_cave and world.can_deploy(fallback, "giant"), "the bot moves a giant hint beyond the larger boundary")
	check(["ghost", "lich", "giant", "assassin"].all(func(kind): return not world.can_deploy(water, kind)),
		"all current cards reject water")

	var zombie: Map.DeploymentArea = terrain.deployment_area("ghost")
	var giant: Map.DeploymentArea = terrain.deployment_area("giant")
	var assassin: Map.DeploymentArea = terrain.deployment_area("assassin")
	check(zombie == terrain.deployment_area("lich") and giant == terrain.deployment_area("giant")
		and zombie.edges != giant.edges and zombie.edges != assassin.edges,
		"all four cards share exactly three distinct deployment profiles")
	view.select_kind("ghost")
	view.field.deployment_advance_hint(0.15)
	view.select_kind("giant")
	view.field.deployment_advance_hint(0.075)
	check(view.field.deployment_hint_area == giant and is_equal_approx(view.field.deployment_hint_strength, 0.5)
		and view.field.deployment_hint_material.get_shader_parameter("allowed_mask") == view.field.deployment_hint_masks[giant],
		"the giant tint is the only active mask halfway through the switch")
	view.select_kind("assassin")
	view.field.deployment_advance_hint(0.15)
	check(view.field.deployment_hint_area == assassin and view.field.deployment_hint_strength == 1.0
		and view.field.deployment_hint_masks.size() == 3
		and view.field.deployment_hint_material.get_shader_parameter("allowed_mask") == view.field.deployment_hint_masks[assassin],
		"rapid switching renders only the final profile at 0.15 seconds and caches each used profile once")
	var interior_screen := view.camera.unproject_position(view.ground(interior))
	view.update_pointer(interior_screen, true)
	check(view.preview.visible and not view.rejected_cursor.visible, "the selected assassin has a placement ring inside the wall")
	view.target_at(view.camera.unproject_position(view.ground(near_inner_cave)))
	world.apply_inputs()
	check(view.field.deployment_flash_area == assassin and view.field.deployment_flash_region == assassin.region_at(near_inner_cave)
		and view.field.ground_mesh.material_overlay != null and world.spawned[0] == count, "clicking the assassin's building band flashes its profile")
	view.update_pointer(interior_screen, true)
	world.simulate()
	check(world.spawned[0] == count + 1 and world.input_events[-1].accepted and world.input_events[-1].kind == "assassin",
		"dragging into city open ground deploys the selected assassin")
	var unit = world.sides[0].units[-1]
	check(unit.kind == "assassin" and unit.focus_archers and not unit.detected, "city deployment preserves assassin targeting and stealth")
	view.cancel_deploy()
	view.target_at(view.camera.unproject_position(Vector3(water.x, terrain.water_height, water.z)))
	check(view.field.deployment_flash_region == Map.DEPLOYMENT_WATER_REGION and view.field.water_mesh.material_overlay != null
		and view.field.ground_mesh.material_overlay == null and world.spawned[0] == count + 1, "blocked sea flashes at the click")
	view.cancel_deploy()

func check_water_deployment(view: View, world) -> void:
	var terrain = world.terrain
	var water := Vector3(2.5, terrain.water_height, 45.5)
	var shore := Vector2(4, 44.5)
	var area: Map.DeploymentArea = terrain.deployment_area("ghost")
	var dry: Map.DeploymentArea = terrain.deployment_area("lich")
	check(not terrain.is_land_at(water) and world.can_deploy(water, "ghost") and not world.can_deploy(water, "lich")
		and terrain.nearest_deploy_point(water, "ghost") == water, "only the test water profile accepts a sea point")
	check(outline_contains(dry.edges, shore) and not outline_contains(area.edges, shore), "a permitted shoreline is absent from the water profile's contour")
	var wall_buffer := float(world.params.deployment.building_buffer)
	var water_gate: Array = world.params.map.water_gate
	var wall_edge := Vector2(float(water_gate[0]) + 0.5, float(water_gate[1]) + wall_buffer)
	var in_band := Vector3(wall_edge.x, terrain.water_height, wall_edge.y - 0.01)
	check(not world.can_deploy(Vector3(28.5, 0, 25.5), "ghost") and not terrain.is_land_at(in_band)
		and not world.can_deploy(in_band, "ghost") and outline_contains(area.edges, wall_edge),
		"independent city and wall restrictions still apply over water")
	view.select_kind("ghost")
	view.refresh()
	view.field.deployment_advance_hint(0.15)
	var screen := view.camera.unproject_position(water)
	view.update_pointer(screen, true)
	check(view.field.deployment_hint_area == area and view.field.deployment_hint_water.visible
		and view.field.deployment_hint_strength == 1.0 and view.preview.visible
		and not view.rejected_cursor.visible and view.preview.position.is_equal_approx(water + Vector3.UP * 0.07),
		"the test card tints its allowed water and previews at sea level")
	view.target_at(screen)
	world.simulate()
	check(world.spawned[0] == 1 and world.sides[0].units[0].nav_pos.distance_to(water) < 0.02
		and view.field.water_mesh.material_overlay == null, "the test card deploys at the water click without a red flash")

func outline_contains(edges: PackedVector2Array, point: Vector2) -> bool:
	for i in range(0, edges.size(), 2):
		if Geometry2D.get_closest_point_to_segment(point, edges[i], edges[i + 1]).distance_to(point) < 0.001:
			return true
	return false

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
