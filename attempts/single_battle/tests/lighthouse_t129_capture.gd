extends "t127_capture.gd"

const EDGE_CROP := Vector2i(320, 220)
const EDGE_FILENAME := "10-beam-edge-2x.png"


func shot(filename: String, target: Vector3, size: float, pitch: float) -> bool:
	if not await super.shot(filename, target, size, pitch):
		return false
	if filename != "05-beam-on-village.png":
		return true
	var image := get_viewport().get_texture().get_image()
	var air = view.field.lamp.air
	# Sample the outside of the ray about two thirds along its length.
	var point: Vector3 = air.to_global(Vector3(0.32, -0.64, 0.0))
	var screen := view.camera.unproject_position(point)
	var pixel := screen * Vector2(image.get_size()) / get_viewport().get_visible_rect().size
	var origin := (Vector2i(pixel) - EDGE_CROP / 2).clamp(Vector2i.ZERO, image.get_size() - EDGE_CROP)
	var crop := image.get_region(Rect2i(origin, EDGE_CROP))
	crop.resize(EDGE_CROP.x * 2, EDGE_CROP.y * 2, Image.INTERPOLATE_NEAREST)
	var path := view.screenshot_dir.path_join(EDGE_FILENAME)
	if crop.save_png(path) != OK:
		push_error("T129 无法写入 " + path)
		get_tree().quit(3)
		return false
	print("SHOT " + path)
	return true
