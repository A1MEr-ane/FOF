extends "behavior_scenario.gd"

const View := preload("../siege_view.gd")
const Field := preload("../painted_field.gd")

var view: View


func run_headless() -> Array:
	fixture = Assets.NAVIGATION
	make_world()
	w.args = w.args.merged({"sprites": true})
	view = View.new()
	Engine.get_main_loop().root.add_child(view)
	view.setup(w)
	match label:
		"P01": check_idle()
		"P02": check_selection()
		"P03": check_rejected_click()
	view.free()
	return failures


func check_idle() -> void:
	check(not view.card_selected and strength() == 0.0 and view.field.deployment_hint_material == null,
		"开局没有选卡，也没有部署底色渲染资源")
	view.unit_cards.ghost.pressed.emit()
	view.update_camera_and_pointer(0.2)
	check(strength() == 1.0, "已选普通丧尸时底色达到峰值")
	view.update_camera_and_pointer(1.8)
	view.refresh()
	check(view.unit_cards.ghost.button_pressed and strength() == 0.0 and view.field.deployment_hint_area == null,
		"选中状态保留，2 秒后底色消失")
	for surface in view.field.deployment_hint_surfaces:
		check(not surface.visible, "淡出后停止绘制地表层")


func check_selection() -> void:
	var field: Field = view.field
	var zombie = w.terrain.deployment_area("ghost")
	var assassin = w.terrain.deployment_area("assassin")
	var plaza: Vector3 = w.zone_point("plaza")
	view.select_kind("ghost")
	view.update_camera_and_pointer(0.075)
	check(is_equal_approx(strength(), 0.5), "淡入至半强度")
	view.update_camera_and_pointer(0.125)
	check(strength() == 1.0 and field.deployment_hint_area == zombie, "0.2 秒内丧尸可部署区域达到峰值")
	var zombie_mask: ImageTexture = field.deployment_hint_material.get_shader_parameter("allowed_mask")
	check(mask_value(zombie_mask, plaza) == 0.0, "丧尸底色不覆盖城内广场")
	view.update_camera_and_pointer(0.2)
	view.select_kind("assassin")
	var assassin_mask: ImageTexture = field.deployment_hint_material.get_shader_parameter("allowed_mask")
	check(field.deployment_hint_area == assassin and assassin_mask != zombie_mask and strength() == 0.0,
		"0.4 秒时切卡，旧区立即替换，新区从头淡入")
	check(w.can_deploy(plaza, "assassin") and mask_value(assassin_mask, plaza) == 1.0,
		"刺客底色覆盖城内可放置广场")
	view.update_camera_and_pointer(0.15)
	check(strength() == 1.0, "刺客在 0.15 秒完成淡入")
	view.update_camera_and_pointer(1.0)
	check(strength() == 1.0, "1.15 秒时仍处于峰值")
	view.update_camera_and_pointer(0.25)
	check(is_equal_approx(strength(), 0.5), "1.4 秒时淡出至一半")
	view.update_camera_and_pointer(0.3)
	check(strength() == 0.0 and field.deployment_hint_area == null, "1.7 秒时区域完全消失")


func check_rejected_click() -> void:
	var field: Field = view.field
	view.select_kind("ghost")
	view.update_camera_and_pointer(2.0)
	var point := view.ground(w.zone_point("plaza"))
	var screen := view.camera.unproject_position(point)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = screen
	view._unhandled_input(click)
	check(not w.can_deploy(point, "ghost") and w.pending_inputs.is_empty(), "禁区点击不排入部署指令")
	click.pressed = false
	view._input(click)
	view.update_camera_and_pointer(0.2)
	check(strength() == 1.0 and field.deployment_hint_area == w.terrain.deployment_area("ghost"),
		"禁区点击后 0.2 秒内重新显示可部署区")
	check(field.ground_mesh.material_overlay == field.deployment_flash_material
		and is_equal_approx(field.deployment_flash_left, 0.2), "红色禁区闪烁与底色同时显示")
	view.update_camera_and_pointer(0.25)
	check(field.ground_mesh.material_overlay == null and strength() == 1.0, "红闪单独结束，底色仍在停留")


func strength() -> float:
	return view.field.deployment_hint_strength


func mask_value(mask: ImageTexture, point: Vector3) -> float:
	var pixel := Vector2i((Vector2(point.x, point.z) + Vector2.ONE) * Field.DEPLOYMENT_MASK_SCALE)
	return mask.get_image().get_pixelv(pixel).r
