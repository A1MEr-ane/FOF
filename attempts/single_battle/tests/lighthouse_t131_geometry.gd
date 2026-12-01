extends SceneTree

const Battle := preload("../main.tscn")
const View := preload("../siege_view.gd")
const Kit := preload("../map_style/lighthouse_art/kit/rock_kit.gd")
const Batches := preload("../map_style/lighthouse_art/placement_batches.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var world = Battle.instantiate()
	root.add_child(world)
	world.set_process(false)
	var view := View.new()
	world.view = view
	world.add_child(view)
	view.setup(world)
	if view.field.lighthouse_art == null:
		printerr("T131 geometry test requires --map=lighthouse")
		quit(2)
		return

	var art = view.field.lighthouse_art
	var kit := Kit.load_models()
	var repeat := Kit.new()
	var counts := Vector3i(0, 150, 0)
	for family: StringName in kit:
		for variant in kit[family].size():
			var mesh: ArrayMesh = kit[family][variant]
			var size := mesh.surface_get_array_len(0)
			counts = Vector3i(counts.x + 1, mini(size, counts.y), maxi(size, counts.z))
			check(mesh.surface_get_arrays(0) == repeat.models[family][variant].surface_get_arrays(0),
				"mesh skeleton, normals and pigments repeat for " + String(family))
	check(counts.x == 17 and counts.y >= 30 and counts.z <= 150, "17 variants within the vertex budget")

	var batches: Batches = art.dressing_batches
	var overview := active_pieces(batches)
	var camera := view.camera
	check(is_equal_approx(rad_to_deg(-camera.rotation.x), 43.0), "Lighthouse starts at 43 degrees")
	var beach := Vector3(26.5, 0, 60.5)
	var ramp := Vector3(33.5, 0, 51.5)
	var water := Vector3(26.5, world.terrain.water_height, 70.5)
	var top := Vector3(44.5, 0, 25.5)
	for point in [beach, ramp, top]:
		point.y = world.terrain.height_at(point)
		var hit := view.mouse_world(camera.unproject_position(point), true, true)
		check(hit.distance_to(point) < 0.01, "43 degree ray selects " + str(point))
	check(view.mouse_world(camera.unproject_position(water), true, true).distance_to(water) < 0.01,
		"43 degree ray selects the real water plane")
	check(world.can_deploy(water, "ghost") and world.can_deploy(beach, "ghost"),
		"same beach and water deployment")
	camera.set_pose(Vector3(22, 0, 52), camera.closest_size)
	camera.rotation.y = deg_to_rad(-16.0)
	camera.update_bounds()
	camera.zoom_at(root.get_visible_rect().get_center(), 1.14)
	camera.advance(1.0)
	view.refresh()
	var close := active_pieces(batches)
	check(close > 0 and close < overview, "zoom and yaw stream a subset of the same batches")
	check(view.mouse_world(camera.unproject_position(Vector3(33.5, world.terrain.height_at(ramp), 51.5)), true, true)
		.distance_to(Vector3(33.5, world.terrain.height_at(ramp), 51.5)) < 0.01, "zoom and yaw preserve the ramp ray")

	camera.rotation.y = 0.0
	camera.update_bounds()
	camera.set_pose(Vector3(48, 0, 40), camera.full_size)
	view.refresh()
	var behind := find_hidden_cell(view)
	check(behind.is_finite(), "cliff hides at least one walkable floor cell")
	if behind.is_finite():
		world.spawn("ghost", 0, behind, world.terrain.zone_at(behind))
		view.refresh()
		var live_contours := 0
		for batch in view.cliff_silhouettes.batches.values():
			live_contours += batch.count
		check(live_contours > 0, "a hidden unit submits its own contour")
	print("T131 GEOMETRY: %d variants, %d–%d vertices/model, %d → %d active pieces at zoom, %d failures" % [
		counts.x, counts.y, counts.z, overview, close, failures])
	quit(1 if failures > 0 else 0)


func find_hidden_cell(view: View) -> Vector3:
	var map = view.main.terrain
	for index in map.land.size():
		if map.walkable_cells[index] == 0:
			continue
		var at: Vector3 = map.point(index)
		at.y = map.height_at(at)
		if view.cliff_silhouettes.hidden(at, float(view.main.params.view.sprite_heights.ghost), view.occlusion):
			return at
	return Vector3.INF


func active_pieces(batches: Batches) -> int:
	var count := 0
	for model: Batches.Model in batches.models.values():
		count += maxi(0, model.instance.visible_instance_count)
	return count


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("T131 FAIL: " + description)
