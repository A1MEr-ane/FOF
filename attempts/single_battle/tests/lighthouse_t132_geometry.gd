extends SceneTree

const Battle := preload("../main.tscn")
const View := preload("../siege_view.gd")
const Capture := preload("lighthouse_t131_capture.gd")
const ArtTerrain := preload("../map_style/lighthouse_art/terrain.gd")
const Batches := preload("../map_style/lighthouse_art/placement_batches.gd")
const Roads := preload("../map_style/lighthouse_art/roads.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	root.size = Vector2i(1600, 900)
	var world = Battle.instantiate()
	root.add_child(world)
	world.set_process(false)
	var view := View.new()
	world.view = view
	world.add_child(view)
	view.setup(world)
	var art = view.field.lighthouse_art
	if art == null:
		printerr("T132 geometry requires --map=lighthouse")
		quit(2)
		return

	var camera := view.camera
	# Start on the other side of the map, as in the capture sequence.
	set_pose(view, Vector3(78.8, 1.7, 52.5), 23.5, 45.0, 0.0)
	var west := check_pose(view, "10-eagle-cliff", Capture.EAGLE_FOCUS, Capture.EAGLE_SIZE, Capture.EAGLE_PITCH, 0)
	var near := camera.closest_size
	var angles := [
		check_pose(view, "鹰岩近景", Vector3(11, 4.2, 47.9), near, 43.0, -32.0),
		check_pose(view, "东湾近景", Vector3(66.2, 2.3, 46.8), near, 43.0, 27.0),
		check_pose(view, "岬顶近景", Vector3(85.8, 7.8, 22.2), near, 43.0, 64.0),
		check_pose(view, "之字坡近景", Vector3(61.9, 5.4, 29.3), near, 43.0, 142.0),
	]
	check_pose(view, "鹰岩往返", Capture.EAGLE_FOCUS, Capture.EAGLE_SIZE, Capture.EAGLE_PITCH, 0)
	check_ground(art.land)
	check_overlays(view)
	print("T132 GEOMETRY: 10号机位 %d 段崖线，最大缩放 %s，%d failures" % [west, angles, failures])
	quit(0 if failures == 0 else 1)


func check_pose(view: View, label: String, focus: Vector3, size: float, pitch: float, yaw: float) -> int:
	set_pose(view, focus, size, pitch, yaw)
	var camera := view.camera
	var art = view.field.lighthouse_art
	var screen := root.get_visible_rect()
	var outline := PackedVector2Array([screen.position, Vector2(screen.end.x, screen.position.y),
		screen.end, Vector2(screen.position.x, screen.end.y)])
	var checked := 0
	for edge: ArtTerrain.CliffEdge in art.land.cliffs:
		if edge.drop() <= 0.64:
			continue
		var projected := PackedVector2Array()
		for point: Vector3 in [edge.top_a, edge.top_b, edge.foot_b, edge.foot_a]:
			projected.append(camera.unproject_position(point))
		if Geometry2D.intersect_polygons(outline, projected).is_empty():
			continue
		checked += 1
		var covered := false
		for piece: Batches.Piece in edge.columns:
			var model: Batches.Model = art.dressing_batches.models[piece.label]
			if piece.slot >= 0 and piece.slot < model.instance.visible_instance_count:
				covered = model.active[piece.slot] == piece and model.instance.custom_aabb.encloses(piece.bounds)
				if covered and DisplayServer.get_name() != "headless":
					var origin := Vector3(piece.data[3], piece.data[7], piece.data[11])
					covered = model.instance.get_instance_transform(piece.slot).origin.distance_to(origin) < 0.001
			if covered:
				break
		check(covered, label + " 缺少活动岩柱 " + str(edge.top_a))
	check(checked > 0, label + " 需看到至少一段崖线")
	return checked


func set_pose(view: View, focus: Vector3, size: float, pitch: float, yaw: float) -> void:
	var camera := view.camera
	camera.rotation = Vector3(-deg_to_rad(pitch), deg_to_rad(yaw), 0)
	camera.position = focus + camera.basis.z * camera.distance
	camera.size = size
	view.refresh()


func check_ground(land: ArtTerrain) -> void:
	var road := land.roads
	var sample := Vector2(34, 50)
	var sections: Array = road.bins[Vector2i(sample)]
	var depth := road.depth_at(sample, sections)
	check(depth >= 0.02 and depth <= 0.04, "主路床低于周边地表 0.02–0.04 格")
	var station: Roads.Section = sections[0]
	var shoulder := station.a[0].lerp(station.b[0], 0.5)
	check(absf(road.depth_at(shoulder, [station])) < 0.0001, "斜边外沿与地面同高")
	var checked := {}
	for candidates: Array in road.bins.values():
		for section: Roads.Section in candidates:
			if checked.has(section):
				continue
			checked[section] = true
			for i in 4:
				var edge := section.outline[(i + 1) % 4] - section.outline[i]
				var next := section.outline[(i + 2) % 4] - section.outline[(i + 1) % 4]
				check(edge.cross(next) > 0.0, "道路条带在弯道处不可折返 " + str(section.start))
	var arrays: Array = land.ground.mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var pigments: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in range(0, indices.size(), 3):
		var color := pigments[indices[i]]
		if color != pigments[indices[i + 1]] or color != pigments[indices[i + 2]]:
			check(false, "合并地表每个三角面需保持单一顶点色")
			break
	var paving := land.courtyard
	check(paving.instance.multimesh.instance_count > 50 and paving.instance.multimesh.mesh.get_surface_count() == 1,
		"院面由单批低模石板铺成")
	check(paving.rows[0][0].position.x > paving.rows[-1][0].position.x + 1.0,
		"院面外沿随排变化")


func check_overlays(view: View) -> void:
	var field := view.field
	var area = view.main.terrain.deployment_area("assassin")
	var paving: MultiMeshInstance3D = field.lighthouse_art.land.courtyard.instance
	var blocked: Rect2 = area.regions[0][0]
	var center := blocked.get_center()
	var point := Vector3(center.x, 0.0, center.y)
	point.y = view.main.terrain.height_at(point)
	var region: int = area.region_at(point)
	check(region >= 0, "刺客陆地部署区域")
	field.show_deployment_hint(area)
	field.deployment_advance_hint(0.5)
	check(field.deployment_hint_surfaces.size() == 2
		and field.deployment_hint_surfaces[0].mesh == field.ground_mesh.mesh
		and field.deployment_hint_surfaces[1].multimesh == paving.multimesh
		and field.deployment_hint_surfaces[1].visible, "提示覆盖几何地表与石板")
	field.deployment_flash(area, region, point)
	check(field.ground_mesh.material_overlay == field.deployment_flash_material
		and paving.material_overlay == field.deployment_flash_material, "闪烁覆盖几何地表与石板")
	field.clear_deployment_flash()
	field.clear_deployment_hint()
	check(paving.material_overlay == null and not field.deployment_hint_surfaces[1].visible,
		"清理闪烁与提示")


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("T132 FAIL: " + description)
