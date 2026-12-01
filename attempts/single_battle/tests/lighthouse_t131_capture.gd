extends "t127_capture.gd"

const Kit := preload("../map_style/lighthouse_art/kit/rock_kit.gd")
const MeshBatch := preload("../map_style/lighthouse_art/geometry.gd")
const GROUP_LABELS := {
	Kit.COLUMNS: "COLUMNS", Kit.BOULDERS: "BOULDERS", Kit.LEDGES: "LEDGES",
	Kit.RUBBLE: "RUBBLE", Kit.SOD: "MOSS CAPS",
}
const EAGLE_FOCUS := Vector3(15.8, 4.2, 48.1)
const EAGLE_SIZE := 12.6
const EAGLE_PITCH := 39.0
const VILLAGE_FOCUS := Vector3(35.8, 4.4, 44.7)
const VILLAGE_SIZE := 10.4
const VILLAGE_PITCH := 32.0
const VILLAGE_YAW := -20.0


func run(battle_view: View) -> void:
	if battle_view.field.lighthouse_art == null:
		push_error("截图需要正式灯塔地图")
		get_tree().quit(3)
		return
	await super.run(battle_view)


func shot(filename: String, target: Vector3, size: float, pitch: float) -> bool:
	if filename == "01-overview.png" and not await kit_shot():
		return false
	if filename == "09-long-ramp.png":
		aim_beam(Vector2(16, 50))
		if not await super.shot("10-eagle-cliff.png", EAGLE_FOCUS, EAGLE_SIZE, EAGLE_PITCH):
			return false
		aim_beam(Vector2(76.0, 59.0))
	if filename == "04-fishing-village.png" and str(world.args.capture) == "t133":
		if not await village_closeup():
			return false
	return await super.shot(filename, target, size, pitch)


func village_closeup() -> bool:
	var camera := view.camera
	camera.rotation = Vector3(-deg_to_rad(VILLAGE_PITCH), deg_to_rad(VILLAGE_YAW), 0)
	camera.position = VILLAGE_FOCUS + camera.basis.z * camera.distance
	camera.size = VILLAGE_SIZE
	view.refresh()
	await RenderingServer.frame_post_draw
	var path := view.screenshot_dir.path_join("11-fishing-houses.png")
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		push_error("无法写入 " + path)
		get_tree().quit(3)
		return false
	print("SHOT " + path)
	return true


func kit_shot() -> bool:
	var kit := Kit.load_models()
	var stage := Node3D.new()
	stage.position = Vector3(254, 4, 32)
	add_child(stage)
	var podium := MeshBatch.new()
	var back := 0.0
	for kind: StringName in GROUP_LABELS:
		var start := back
		for i in kit[kind].size():
			var form: Array = Kit.FORMS[kind][i]
			var width := maxf(0.61, float(form[1]))
			var node := MeshInstance3D.new()
			node.position = Vector3(back + width * 0.5, 0, 0)
			node.rotation.y = -0.20 + 0.13 * (i % 4)
			node.mesh = kit[kind][i]
			stage.add_child(node)
			podium.box(node.position - Vector3.UP * 0.08, Vector3(width + 0.18, 0.16, 1.22),
				Color("#354055"), Basis.IDENTITY, true)
			back += width + 0.25
		var label := Label3D.new()
		label.text = GROUP_LABELS[kind]
		label.font_size = 35
		label.pixel_size = 0.0057
		label.outline_size = 0
		label.modulate = Color("#bac9da")
		label.position = Vector3((start + back - 0.25) * 0.5, -0.09, 1.05)
		label.rotation.x = -deg_to_rad(43)
		stage.add_child(label)
		back += 0.45
	var board_width := back + 0.75
	podium.box(Vector3((back - 0.70) * 0.5, -0.26, 0), Vector3(board_width, 0.18, 3.0),
		Color("#222b41"), Basis.IDENTITY, true)
	var ink := ShaderMaterial.new()
	ink.shader = MeshBatch.OPAQUE
	podium.install(stage, "套件展台", ink)
	view.field.hide()
	if view.units3d != null:
		view.units3d.hide()
	var ok := await super.shot("00-kit.png", stage.position + Vector3((back - 0.70) * 0.5, 1.15, 0),
		board_width * 0.60, 43.0)
	view.field.show()
	if view.units3d != null:
		view.units3d.show()
	stage.queue_free()
	if not ok:
		return false
	var path := view.screenshot_dir.path_join("00-kit.png")
	var image := Image.load_from_file(path)
	var height := roundi(image.get_height() * 0.46)
	var region := Rect2i(0, (image.get_height() - height) / 2, image.get_width(), height)
	if image.get_region(region).save_png(path) != OK:
		push_error("无法裁切 " + path)
		get_tree().quit(3)
		return false
	return true
