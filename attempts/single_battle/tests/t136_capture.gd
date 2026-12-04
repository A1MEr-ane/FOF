extends SceneTree
## Render the old and new rigs in a fixed studio, then sample the production battle view.

const Art := preload("../units3d/unit_art.gd")
const Catalog := preload("../units3d/unit_catalog.gd")
const Battle := preload("../main.tscn")
const View := preload("../siege_view.gd")
const OUT := "res://shots/t136/"
const YAW := [-22.0, -16.0, -29.0, 18.0, 16.0, -38.0, -48.0, -26.0]
const TIMES := [0.0, 0.1, 0.4, 0.8, 1.2, 1.5]
const TILE := Vector2i(300, 278)

var smoke := false
var world
var view: View
var caption: Label
var failed := false
var output_dir := OUT


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	smoke = "--smoke" in args
	for arg in args:
		if arg.begins_with("--out="):
			output_dir = arg.trim_prefix("--out=")
	if not smoke and DisplayServer.get_name() == "headless":
		printerr("T136 capture requires graphical Godot.")
		quit(2)
		return
	root.size = Vector2i(1440, 900)
	if not smoke:
		DirAccess.make_dir_recursive_absolute(output_dir)
		await studio()
	world = Battle.instantiate()
	world.args = {"map": "lighthouse", "strategy": "manual", "seed": "7"}
	root.add_child(world)
	world.set_process(false)
	if world.view == null:
		world.view = View.new()
		world.add_child(world.view)
		world.view.setup(world)
	view = world.view
	view.set_process(false)
	if view.feedback == null:
		view.setup_feedback()
	audit_lod()
	caption = make_caption(root)
	await sequence("ghost", 0, Vector3(35.2, 0, 51.4), "03-undead-sequence.png")
	await sequence("shield", 1, Vector3(38.8, 0, 51.2), "04-defender-sequence.png")
	await slope()
	world.free()
	quit(1 if failed else 0)


func studio() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#394d60")
	stage.add_child(env)
	var floor_material := StandardMaterial3D.new()
	floor_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	floor_material.albedo_color = Color("#48605f")
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 100.0
	plane.material = floor_material
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = plane
	stage.add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	camera.make_current()
	caption = make_caption(stage)
	var lineup := Image.create_empty(1440, 740, false, Image.FORMAT_RGBA8)
	var small := Image.create_empty(386, 30, false, Image.FORMAT_RGBA8)
	small.fill(Color("#394d60"))
	aim(camera, Vector3.UP, 13.6)
	for row in 2:
		var group := Node3D.new()
		stage.add_child(group)
		for i in Catalog.KINDS.size():
			place_model(group, Catalog.KINDS[i], (i - 3.5) * 2.55, YAW[i], row == 0)
		caption.text = "Before" if row == 0 else "T137"
		caption.position = Vector2(26, 283)
		var image := await grab(Vector2i(1440, 370))
		lineup.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(0, row * 370))
		var miniature := image.get_region(Rect2i(48, 58, 1344, 216))
		miniature.resize(187, 30, Image.INTERPOLATE_LANCZOS)
		small.blit_rect(miniature, Rect2i(Vector2i.ZERO, miniature.get_size()), Vector2i(row * 199, 0))
		group.free()
	save(lineup, "01-lineup-before-after.png")
	save(small, "06-silhouette-small.png")
	var heads := Image.create_empty(1080, 360, false, Image.FORMAT_RGBA8)
	var kinds: Array[StringName] = [&"zombie", &"stitched_giant", &"shieldman"]
	for i in kinds.size():
		var actor := place_model(stage, kinds[i], 0.0, [-23.0, 24.0, 21.0][i], false)
		var height := float(Catalog.spec(kinds[i]).height)
		aim(camera, Vector3(0, height * 0.85, 0.10), height * 0.55 * 900.0 / 360.0)
		caption.text = ["Zombie", "Stitched giant", "Shieldman"][i]
		caption.position = Vector2(557, 281)
		var image := await grab(Vector2i(360, 360))
		heads.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(i * 360, 0))
		actor.free()
	save(heads, "02-heads.png")
	stage.free()


func place_model(parent: Node3D, kind: StringName, x: float, yaw: float, legacy: bool) -> Node3D:
	var recipe := Catalog.scene(kind) if not legacy else load(
		"res://assets/models/units/" + String(kind) + ".scn") as PackedScene
	var source := recipe.instantiate() as Node3D
	parent.add_child(source)
	source.position.x = x
	source.rotation_degrees.y = yaw
	var figure := Art.figure(source)
	figure.material_override = Art.material(null, Catalog.rim_color(kind))
	var bounds := figure.mesh.get_aabb()
	figure.material_override.set_shader_parameter("dissolve_origin", bounds.get_center())
	figure.material_override.set_shader_parameter("dissolve_extent", bounds.size * 0.5)
	var player := source.get_node("AnimationPlayer") as AnimationPlayer
	player.play("idle")
	player.advance(0.0)
	player.pause()
	return source


func make_caption(parent: Node) -> Label:
	var canvas := CanvasLayer.new()
	parent.add_child(canvas)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color("#f5e7ca"))
	label.add_theme_color_override("font_outline_color", Color("#272b3d"))
	label.add_theme_constant_override("outline_size", 5)
	canvas.add_child(label)
	return label


func aim(camera: Camera3D, focus: Vector3, size: float) -> void:
	camera.size = size
	camera.position = focus + Vector3(0, 0.52, 0.85).normalized() * 12.0
	camera.look_at(focus)


func sequence(kind: String, faction: int, point: Vector3, filename: String) -> void:
	var unit = add_unit(kind, faction, point)
	unit.facing = Vector3(-0.8, 0, 0.6)
	var zone: String = world.terrain.zone_at(unit.nav_pos)
	var model = view.units3d.model_for(unit)
	model.body.sample_custom_data = true
	view.refresh_units(1.0)
	var start: float = world.time
	var sheet := Image.create_empty(TILE.x * TIMES.size(), TILE.y, false, Image.FORMAT_RGBA8)
	focus_at(unit.nav_pos - unit.facing * 0.42, 9.5, 0.67)
	caption.position = Vector2((1440 - TILE.x) * 0.5 + 10.0, (900 - TILE.y) * 0.5 + 9.0)
	if not smoke and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		await check_unit_pixels(kind, model.body.instances)
	hit(unit, null, Vector3.FORWARD)
	for i in TIMES.size():
		world.time = start + TIMES[i]
		view.refresh_units(1.0)
		caption.text = "%.1f s" % TIMES[i]
		if not smoke:
			var frame := await grab(TILE)
			sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, TILE), Vector2i(TILE.x * i, 0))
		var data: Color = model.body.sampled_custom_data if model.body.count > 0 else Color(0, 0, 0, 0)
		print("T137 %s t=%.1f zone=%s flash=%.2f burn=%.3f sink=%.3f" %
			[kind, TIMES[i], zone, data.b, data.a, maxf(0.0, -data.r)])
	if not smoke:
		save(sheet, filename)
	world.time = start + 2.0


func check_unit_pixels(kind: String, batch: MultiMesh) -> void:
	# Subtract the same scene with the batch hidden so sea, terrain and HUD cannot pass.
	var count := batch.visible_instance_count
	batch.visible_instance_count = 0
	var background := await grab(TILE)
	batch.visible_instance_count = count
	var frame := await grab(TILE)
	var changed := 0
	var lit := 0
	for y in TILE.y:
		for x in TILE.x:
			var pixel := frame.get_pixel(x, y)
			var behind := background.get_pixel(x, y)
			if maxf(absf(pixel.r - behind.r), maxf(absf(pixel.g - behind.g), absf(pixel.b - behind.b))) < 0.07:
				continue
			changed += 1
			if pixel.v > 0.18:
				lit += 1
	print("T138 PIXELS %s: %d / %d lit unit pixels" % [kind, lit, changed])
	if changed < 80 or lit * 2 < changed:
		printerr("T138 expected a visible, colored body for " + kind)
		failed = true


func slope() -> void:
	caption.hide()
	var deaths := []
	var source = add_unit("shield", 1, Vector3(59.5, 0, 26.0))
	for i in 14:
		var z := 20.4 + floorf(i / 2.0) * 1.10
		var point := Vector3(58.65 + (i % 2) * 1.65, 0, z)
		var faction := int(i % 3 == 0)
		var kind := "shield" if faction == 1 else "giant" if i == 8 else "ghost"
		deaths.append(add_unit(kind, faction, point))
	add_unit("pike", 1, Vector3(59.4, 0, 27.0))
	add_unit("giant", 0, Vector3(57.8, 0, 25.0))
	add_unit("ghost", 0, Vector3(57.8, 0, 26.4))
	focus_at(Vector3(59.45, 0, 24.0), 13.4, 0.25)
	view.refresh()
	var start: float = world.time
	for unit in deaths:
		hit(unit, source if unit.faction == 0 else deaths[1], Vector3.FORWARD)
	world.time = start + 0.82
	view.refresh_units(1.0)
	var on_slope := 0
	for unit in deaths:
		if not unit.alive and Rect2(58.0, 19.0, 3.0, 11.0).has_point(Vector2(unit.nav_pos.x, unit.nav_pos.z)):
			var screen := view.camera.unproject_position(view.ground(unit.nav_pos))
			on_slope += int(root.get_visible_rect().has_point(screen))
	if on_slope < 10:
		printerr("T136 expected ten or more fatalities in view on the Lighthouse slope.")
		failed = true
	print("T136 Lighthouse slope: %d deaths on camera, %d sparks" % [on_slope, view.feedback.sparks_visible])
	if not smoke:
		save(await grab(Vector2i(1440, 900)), "05-lighthouse-slope.png")


func add_unit(kind: String, faction: int, point: Vector3):
	var unit = world.spawn(kind, faction, point, world.terrain.zone_at(point))
	unit.facing = Vector3.FORWARD
	return unit


func audit_lod() -> void:
	var cutoff := root.get_visible_rect().size.y * 1.5 / view.units3d.LOD_FULL_MAP_PX
	view.camera.size = cutoff * 1.01
	view.refresh_units(1.0)
	var models := view.units3d.models
	for kind: String in models:
		var model = models[kind]
		var body_ok: bool = model.distance_mesh != null and model.body.instances.mesh == model.distance_mesh
		var stealth_ok: bool = model.stealth == null or model.stealth.instances.mesh == model.distance_mesh
		if not body_ok or not stealth_ok:
			printerr("T137 missing or inactive far mesh for " + kind)
			failed = true
	view.camera.size = cutoff * 0.99
	view.refresh_units(1.0)
	for kind: String in models:
		if models[kind].body.instances.mesh != models[kind].near_mesh:
			printerr("T137 did not restore the near mesh for " + kind)
			failed = true
	print("T137 LOD: %d models, ortho size cutoff %.2f at %.0f px viewport height" %
		[models.size(), cutoff, root.get_visible_rect().size.y])


func hit(unit, source, direction: Vector3) -> void:
	unit.deal_damage({"damage": unit.hp * 25.0, "stun": 0.0, "source": source, "dir": direction, "knockback": 0.3})


func focus_at(point: Vector3, size: float, lift: float) -> void:
	view.camera.set_pose(view.ground(point), view.camera.closest_size)
	view.camera.size = size
	view.camera.position = view.ground(point) + Vector3.UP * lift + view.camera.basis.z * view.camera.distance


func grab(size: Vector2i) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(1440, 900, Image.INTERPOLATE_LANCZOS)
	return image.get_region(Rect2i((image.get_size() - size) / 2, size))


func save(image: Image, filename: String) -> void:
	var path := output_dir.path_join(filename)
	var error := image.save_png(path)
	if error != OK:
		printerr("T136 unable to save " + filename + ": " + error_string(error))
		failed = true
	else:
		print("T136 CAPTURE " + path)
