extends SceneTree
## Builds the real view under the headless driver to verify camera, input and asset hookup.

const Battle := preload("res://attempts/single_battle/main.tscn")
const View := preload("res://attempts/single_battle/siege_view.gd")
const Assets := preload("res://attempts/single_battle/battle_assets.gd")
const Sprites := preload("res://attempts/single_battle/battle_sprites.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	root.size = Vector2i(1280, 720)
	var world = Battle.instantiate()
	root.add_child(world)
	world.set_process(false)
	world.bot = null
	var view := View.new()
	world.add_child(view)
	view.setup(world)
	await process_frame
	check(view.clock_label.text.ends_with("05:00"), "the HUD starts at five minutes")
	check(view.unit_cards.size() == 4 and view.fire_bar.value == world.fire, "four cards and the fire gauge use the scene state")
	check_camera(view, world)
	check_map_labels(view, world)
	check_deployment(view, world)
	var has_terrain: bool = not world.args.has("graybox") and FileAccess.file_exists(Assets.NAVIGATION)
	check((view.field.imported != null) == has_terrain, "asset presence selects the matching terrain presentation")
	if has_terrain:
		var hill := Vector3(9.5, 0, 32.5)
		hill.y = world.terrain.height_at(hill)
		check(is_equal_approx(hill.y, view.field.imported.height_at(hill)) and hill.y > float(world.params.map.base_height),
			"simulation and T85 use the same ramp height")
		world.terrain.gate_open = true
		world.terrain.change(world.params.map.gate_rect, true, world.time, "defender_opened_gate")
		view.field.sync()
		check(view.field.imported.get_node("gate/open").visible, "T85 gate follows navigation state")
		var giant = world.spawn("giant", 0, Vector3(13.5, 0, 24.5), "highland")
		giant.objective = "weak"
		world.weak_hp = 0.01
		world.attack_structures(float(world.params.simulation.step))
		view.field.sync()
		check(view.field.imported.get_node("weak_wall/breached").visible, "T85 weak wall follows the simulation breach")
	for kind in Sprites.FOLDERS:
		var id: String = Sprites.FOLDERS[kind]
		var path := Sprites.UNITS.path_join(id).path_join(id)
		var exists := FileAccess.file_exists(path + "_uv.json") and FileAccess.file_exists(path + "_ink.png")
		check(view.sprites.atlases.has(kind) == exists, "atlas or sample is selected for " + id)
		check(view.sprites.appearance(kind, "walk", 0.2).texture != null, "a display frame exists for " + id)
	if view.sprites.atlases.has("ghost"):
		var pile := view.sprites.clip_for("ghost", "bone_pile")
		check(pile.tiles.size() >= 2 and pile.loop, "the zombie uses its downed frames")
	world.time = 300.0
	world.resolve_outcome()
	view.refresh()
	check(view.clock_label.text.ends_with("00:00") and view.end_panel.visible and world.outcome == world.Outcome.LOST,
		"dawn stops deployment and displays the defeat result")
	print("T90 PRESENTATION: %d failures, terrain=%s, atlases=%d/%d" % [failures,
		"T85" if has_terrain else "graybox", view.sprites.atlases.size(), Sprites.FOLDERS.size()])
	world.free()
	quit(0 if failures == 0 else 1)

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
			view.refresh_world_markers()
			check(view.zone_markers.keep.visible and not view.zone_markers.plaza.visible,
				"the main keep label wins when projected zones overlap")
			zone.center = original
			break
	camera.set_pose(focus, camera.full_size)
	view.refresh_world_markers()

func check_deployment(view: View, world) -> void:
	var interior := Vector3(28.5, 0, 33.5)
	var boundary := Vector3(28.5, 0, 35.2)
	var land := Vector3(28.5, 0, 40.5)
	var dock := Vector3(48.5, 0, 19.5)
	var blocked := Vector3(7.5, 0, 40.5) if view.field.imported != null else Vector3(14.5, 0, 24.5)
	var fire_before: float = world.fire
	check(world.terrain.is_walkable_at(interior), "the rejected test point is walkable inside the line")
	check(not world.deploy(interior) and world.fire == fire_before and world.spawned[0] == 0,
		"interior deployment is rejected without spending fire or spawning")
	check(not world.can_deploy(boundary), "the line itself is not deployable")
	check(not world.can_deploy(Vector3(2.5, 0, 45.5)), "water outside the line is not deployable")
	check(not world.can_deploy(blocked), "obstacles are not deployable")
	check(world.can_deploy(land) and world.can_deploy(dock), "walkable shore and dock points outside the line are both deployable")
	world.zones.coast.owner = "ghost"
	check(not world.can_deploy(interior), "capture expansion is off by default")
	world.params.capture.expanded_deployment = true
	check(world.can_deploy(interior), "capture expansion admits walkable ground in friendly territory")
	world.params.capture.expanded_deployment = false
	world.zones.coast.owner = "defender"
	check(not view.unit_cards.ghost.button_pressed and view.field.ground_mesh.material_overlay == null
		and view.deployment_line.material_override.albedo_color.a < 0.07, "deployment starts with a faint line and no tint")
	view.unit_cards.ghost.pressed.emit()
	view.refresh()
	var inside_screen: Vector2 = view.camera.unproject_position(view.ground(interior))
	var shore_screen: Vector2 = view.camera.unproject_position(view.ground(land))
	check(view.deployment_line.visible and view.deployment_line.material_override.albedo_color.a > 0.5
		and view.field.ground_mesh.material_overlay == view.field.deployment_shade and view.unit_cards.ghost.button_pressed,
		"selecting a card highlights the line and shades forbidden ground")
	world.params.capture.expanded_deployment = true
	world.zones.coast.owner = "ghost"
	view.refresh()
	check(view.field.expanded_zones == ["coast"], "the tint tracks deployment expansion into captured ground")
	world.params.capture.expanded_deployment = false
	world.zones.coast.owner = "defender"
	var cancel := InputEventKey.new()
	cancel.physical_keycode = KEY_ESCAPE
	cancel.pressed = true
	view._unhandled_input(cancel)
	view.refresh()
	check(not view.unit_cards.ghost.button_pressed and view.field.ground_mesh.material_overlay == null,
		"cancelling selection hides the tint")
	view.update_pointer(inside_screen, true)
	check(view.rejected_cursor.visible and not view.preview.visible, "the cursor is red on an interior point")
	view.update_pointer(shore_screen, true)
	check(not view.rejected_cursor.visible and view.preview.visible, "a legal point shows the placement ring")

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = shore_screen
	view._unhandled_input(click)
	view.refresh()
	check(view.field.ground_mesh.material_overlay == view.field.deployment_shade,
		"holding deploy without an explicit card selection highlights the overlay")
	world.simulate()
	check(world.spawned[0] == 1, "press deploys at the first fixed step")
	var dragged: Vector3 = view.ground(land + Vector3.RIGHT * 5.0)
	view.update_pointer(view.camera.unproject_position(dragged), true)
	for step in 6:
		world.simulate()
	check(world.spawned[0] == 2 and absf(float(world.input_events[-1].point[0]) - dragged.x) < 0.02,
		"holding the card keeps its cadence and places at the dragged point")
	view.update_pointer(inside_screen, true)
	for step in 6:
		world.simulate()
	check(world.spawned[0] == 2, "dragging across the interior pauses deployment")
	view.update_pointer(shore_screen, true)
	world.simulate()
	check(world.spawned[0] == 3, "dragging back to the shore resumes while still held")
	click.pressed = false
	view._input(click)
	view.refresh()
	check(view.field.ground_mesh.material_overlay == null, "release hides the held deployment overlay")
	for step in 12:
		world.simulate()
	check(world.spawned[0] == 3, "release stops repeated deployment")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
