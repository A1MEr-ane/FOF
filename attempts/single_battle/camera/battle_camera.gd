extends Camera3D
## 正交镜头的焦点保存在地图平面上。平移和缩放使用同一缓动。
var map_size: Vector2
var top_height: float
var distance: float
var closest_size: float
var full_size: float
var target_size: float
var focus: Vector3
var target_focus: Vector3
var feedback_camera: Camera3D

func setup(map, config: Dictionary) -> void:
	map_size = Vector2(map.width, map.depth)
	top_height = maxf(map.top_height + 3.2, float(map.cfg.get("cliff_height", 0.0)))
	if map.lighthouse:
		top_height = map.top_height + float(map.cfg.lighthouse.tower_height) + 1.0
	distance = float(config.camera_distance)
	closest_size = 1080.0 * float(config.sprite_heights.ghost) / float(config.closest_unit_pixels_at_1080p)
	projection = PROJECTION_ORTHOGONAL
	keep_aspect = KEEP_HEIGHT
	far = 260
	rotation = Vector3(-deg_to_rad(float(config.camera_pitch)), deg_to_rad(float(config.camera_yaw)), 0)
	focus = Vector3(map_size.x * 0.5, float(map.cfg.base_height), map_size.y * 0.5)
	target_focus = focus
	update_bounds()
	set_pose(focus, full_size)
	get_viewport().size_changed.connect(update_bounds)
	make_current()

func update_bounds() -> void:
	var was_full := is_equal_approx(target_size, full_size)
	var viewport_size := get_viewport().get_visible_rect().size
	var half_width := absf(basis.x.x) * map_size.x * 0.5 + absf(basis.x.z) * map_size.y * 0.5
	var half_height := absf(basis.y.x) * map_size.x * 0.5 + absf(basis.y.z) * map_size.y * 0.5 + basis.y.y * top_height
	full_size = maxf(closest_size, 2.0 * maxf(half_height + 1.5, (half_width + 1.5) * viewport_size.y / maxf(viewport_size.x, 1.0)))
	target_size = full_size if was_full else minf(target_size, full_size)
	target_focus = clamp_focus(target_focus, target_size)

func clamp_focus(value: Vector3, zoom_size: float) -> Vector3:
	var half_map := map_size * 0.5
	var framing := ground_extent_at_closest()
	var progress := clampf(inverse_lerp(full_size, closest_size, zoom_size), 0.0, 1.0) if full_size > closest_size else 0.0
	var room := (half_map - framing * (zoom_size / closest_size)).max(Vector2.ZERO)
	# Allow some motion inside the full-map framing while that axis still has margins.
	room = room.max((half_map - framing).max(Vector2.ZERO) * progress)
	return Vector3(clampf(value.x, half_map.x - room.x, half_map.x + room.x), focus.y,
		clampf(value.z, half_map.y - room.y, half_map.y + room.y))

func ground_extent_at_closest() -> Vector2:
	var viewport_size := get_viewport().get_visible_rect().size
	var right := ground_offset(Vector2(viewport_size.x * 0.5, 0), closest_size).abs()
	var down := ground_offset(Vector2(0, viewport_size.y * 0.5), closest_size).abs()
	return Vector2(right.x + down.x, right.z + down.z)

func ground_offset(pixels: Vector2, zoom_size: float) -> Vector3:
	var ground_up := basis.y - basis.z * (basis.y.y / basis.z.y)
	var units_per_pixel := zoom_size / maxf(get_viewport().get_visible_rect().size.y, 1.0)
	return (basis.x * pixels.x - ground_up * pixels.y) * units_per_pixel

func zoom_at(screen: Vector2, factor: float) -> void:
	var next_size := clampf(target_size * factor, closest_size, full_size)
	if is_equal_approx(next_size, target_size):
		return
	var from_center := screen - get_viewport().get_visible_rect().get_center()
	target_focus = clamp_focus(focus + ground_offset(from_center, size - next_size), next_size)
	target_size = next_size

func pan(pixels: Vector2) -> void:
	target_focus = clamp_focus(target_focus - ground_offset(pixels, size), target_size)

func advance(delta: float) -> void:
	var weight := 1.0 - exp(-14.0 * delta)
	size = lerpf(size, target_size, weight)
	focus = focus.lerp(target_focus, weight)
	position = focus + basis.z * distance

func set_pose(point: Vector3, zoom_size: float) -> void:
	target_size = clampf(zoom_size, closest_size, full_size)
	target_focus = clamp_focus(point, target_size)
	size = target_size
	focus = target_focus
	position = focus + basis.z * distance

func set_feedback_offset(offset: Vector2) -> void:
	if offset == Vector2.ZERO:
		if feedback_camera != null and feedback_camera.is_current():
			make_current()
		return
	if feedback_camera == null:
		# A child camera renders the offset. Input continues to project through this camera.
		feedback_camera = Camera3D.new()
		feedback_camera.projection = projection
		feedback_camera.keep_aspect = keep_aspect
		feedback_camera.near = near
		feedback_camera.far = far
		add_child(feedback_camera)
	feedback_camera.size = size
	feedback_camera.position = Vector3(offset.x, offset.y, 0.0)
	if not feedback_camera.is_current():
		feedback_camera.make_current()
