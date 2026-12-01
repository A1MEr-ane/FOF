extends SceneTree

const Battle := preload("../main.tscn")
const View := preload("../siege_view.gd")
const Capture := preload("lighthouse_t131_capture.gd")
const Settlement := preload("../map_style/lighthouse_art/settlement.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	root.size = Vector2i(1600, 900)
	var world = Battle.instantiate()
	root.add_child(world)
	world.set_process(false)
	var view := View.new()
	world.add_child(view)
	world.view = view
	view.setup(world)
	if view.field.lighthouse_art == null:
		printerr("T133 geometry requires --map=lighthouse")
		quit(2)
		return
	var land = view.field.lighthouse_art.land
	check_shore(land)
	check_paving(land.courtyard)
	check_house_occlusion(view)
	print("T133 GEOMETRY: %d sandy waterlines, %d slabs, %d failures" % [
		land.shoreline.waterlines.size(), land.courtyard.slabs.size(), failures])
	quit(0 if failures == 0 else 1)


func check_shore(land) -> void:
	var sides_of_dock := [0, 0]
	var worst_inset := 0.0
	var widest_step := 0.0
	var coast_samples := 0
	for shore: PackedVector2Array in land.shoreline.waterlines:
		for i in range(1, shore.size()):
			widest_step = maxf(widest_step, shore[i - 1].distance_to(shore[i]))
			for j in 3:
				var at := shore[i - 1].lerp(shore[i], j / 3.0)
				var tile := Vector2i(at.floor())
				coast_samples += 1
				if land.map.walkable(tile):
					var nearest_water := INF
					for y in range(tile.y - 2, tile.y + 3):
						for x in range(tile.x - 2, tile.x + 3):
							if land.is_land(Vector2i(x, y)):
								continue
							var corner := Vector2(x, y)
							nearest_water = minf(nearest_water, at.distance_to(at.clamp(corner, corner + Vector2.ONE)))
					worst_inset = maxf(worst_inset, nearest_water)
				if absf(at.y - 60.0) < 2.0:
					sides_of_dock[0] += int(at.x > land.dock.position.x - 4.0 and at.x < land.dock.position.x)
					sides_of_dock[1] += int(at.x < land.dock.end.x + 4.0 and at.x > land.dock.end.x)
	check(coast_samples > 400 and widest_step < 0.65, "连续采样需要覆盖海滩和码头两侧")
	check(sides_of_dock[0] > 12 and sides_of_dock[1] > 12, "码头两侧使用曲线水线")
	check(worst_inset <= 0.30, "可走格的最大水线内缩为 %.3f 格" % worst_inset)
	print("T133 SHORE: %d samples, max walkable inset %.3f, longest step %.3f" % [
		coast_samples, worst_inset, widest_step])


func check_paving(paving) -> void:
	var smallest := INF
	var largest := 0.0
	var shapes := {}
	for slab in paving.slabs:
		var face: PackedVector2Array = slab.face
		shapes[face.size()] = true
		var center := Vector2.ZERO
		var area := 0.0
		for i in face.size():
			center += face[i]
			area += face[i].cross(face[(i + 1) % face.size()])
		area = absf(area * 0.5)
		smallest = minf(smallest, area)
		largest = maxf(largest, area)
		check(is_equal_approx(paving.lift_at(center / face.size()), slab.lift), "脚底高度跟随石板多边形")
	check(shapes.size() >= 4 and largest >= smallest * 3.0, "石板应有不同边数与面积")
	check(paving.lift_at(Vector2(63.3, 9.2)) == 0.0, "院墙内侧保留草地")


func check_house_occlusion(view: View) -> void:
	var camera := view.camera
	camera.rotation = Vector3(-deg_to_rad(Capture.VILLAGE_PITCH), deg_to_rad(Capture.VILLAGE_YAW), 0)
	camera.position = Capture.VILLAGE_FOCUS + camera.basis.z * camera.distance
	camera.size = Capture.VILLAGE_SIZE
	view.refresh()
	var registry = view.field.lighthouse_art.dressing_batches
	for name: String in [Settlement.BARREL, Settlement.FENCE]:
		check(registry.models[name].instance.visible_instance_count > 0, name + "进入近景 MultiMesh")

	var occlusion := view.occlusion
	var house = null
	for blocker in occlusion.blockers:
		if blocker.mesh.name == "渔屋 1":
			house = blocker
			break
	check(house != null, "渔屋要注册为建筑遮挡器")
	if house == null:
		return
	var footprint := Rect2(30, 40, 3, 3)
	var roof: AABB = house.boxes[1]
	check(roof.position.x < footprint.position.x - 0.19 and roof.end.z > footprint.end.y + 0.19,
		"遮挡范围覆盖外挑檐口")
	occlusion.start_frame(camera)
	occlusion.clock = 2.0
	occlusion.sample(Vector3(31.5, 3.3, 39.35), 1.2)
	occlusion.finish_frame()
	check(house.faded, "屋后单位触发建筑透视")
	occlusion.clock += float(occlusion.config.fade_seconds) + 0.01
	occlusion.sample(Vector3(31.5, 3.3, 39.35), 1.2)
	occlusion.finish_frame()
	check(is_equal_approx(house.opacity, float(occlusion.config.opacity)), "建筑由着色器淡出")
	occlusion.clock += float(occlusion.config.hold_seconds) + 1.0
	occlusion.sample(Vector3(31.5, 3.3, 44.0), 1.2)
	occlusion.finish_frame()
	occlusion.clock += float(occlusion.config.restore_seconds) + 0.01
	occlusion.finish_frame()
	check(not house.faded and is_equal_approx(house.opacity, 1.0), "单位离开屋后时建筑恢复")


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("T133 FAIL: " + description)
