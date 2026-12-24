extends Node3D

const Data := preload("../data/catalog.gd")
const Fighter := preload("../sim/fighter.gd")
const BakeMesh := preload("../../single_battle/battle_units3d.gd")
const BODY := preload("soldier.gdshader")
const OUTLINE := preload("../../single_battle/units3d/outline.gdshader")
const DeathTiming := preload("../../single_battle/units3d/death_timing.gd")
const MODEL_DIR := "res://attempts/single_battle/units3d/models/"
const ATLAS_FPS := 24
const DISSOLVE_TIME := 0.65
const ATTACK_SECONDS := 0.55
const ALLY_RIM := Color("#246e62")
const ENEMY_RIM := Color("#8b592b")
const UNDEAD_TRIM := Color("#66daba")
# Baked linear RGB swatches shared by the shieldman and archer models.
const UNDEAD_PALETTE := {
	"100a10": "#34303d", # Boots.
	"101830": "#51455f", "222f54": "#61536c", # Cloth and stitching.
	"412110": "#524649", "492113": "#687f8d", # Leather and exposed skin.
	"834b26": "#8c9fa9", "895d39": "#a0b2bd", "a2663d": "#859ba7",
	"583013": "#637783", "08060a": "#72eccb", # Face shading and eyes.
	"3b4051": "#59616a", "171a29": "#454c59", "656771": "#838b90", # Iron and blade.
	"cb7e2e": "#656979", "101d43": "#414754", "1a2a54": "#55c7a8", # Shield and inlay.
}



class Model extends RefCounted:
	var mesh: ArrayMesh
	var undead_mesh: ArrayMesh
	var atlas: ImageTexture
	var clips := {}
	var rows: int
	var height: float

	func pose(action: String, phase: float) -> float:
		var span: Vector2i = clips.get(action, clips.idle)
		return (span.x + clampf(phase, 0.0, 1.0) * span.y) / (rows - 1)


class Batch extends RefCounted:
	var mesh := MultiMesh.new()
	var used := 0

	func _init(parent: Node3D, model: Model, material: ShaderMaterial, bounds: AABB, kind: String) -> void:
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_custom_data = true
		mesh.use_colors = RenderingServer.get_current_rendering_method() == "gl_compatibility"
		mesh.mesh = model.undead_mesh if kind in ["shield", "archer"] else model.mesh
		mesh.custom_aabb = bounds
		var node := MultiMeshInstance3D.new()
		node.multimesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)

	func allocate(needed: int) -> void:
		if needed <= mesh.instance_count:
			return
		mesh.instance_count = maxi(needed, maxi(mesh.instance_count * 2, 8))
		if mesh.use_colors:
			for index in mesh.instance_count:
				mesh.set_instance_color(index, Color.WHITE)

	func push(transform: Transform3D, data: Color) -> void:
		mesh.set_instance_transform(used, transform)
		mesh.set_instance_custom_data(used, data)
		used += 1

	func flush() -> void:
		mesh.visible_instance_count = used
		used = 0


var models := {}
var batches := {}
var portraits := {}
var thumbnail_models: Array[Dictionary] = []
var render_ok := true
var shadow: MultiMesh


func setup() -> void:
	for kind: String in Data.UNITS:
		var spec: Dictionary = Data.UNITS[kind]
		for path: String in spec.models:
			if not models.has(path):
				var model := bake(path, kind)
				if model == null:
					render_ok = false
					push_error("Autobattler model failed: " + path)
					continue
				models[path] = model
			var key := batch_key(kind, path)
			batches[key] = Batch.new(self, models[path], make_material(models[path], kind),
				AABB(Vector3(-64, -3, -64), Vector3(128, 20, 128)), kind)
		if spec.cost > 0 and models.has(spec.models[0]):
			make_portrait(kind, models[spec.models[0]])
	if DisplayServer.get_name() != "headless":
		make_shadows()


func batch_key(kind: String, path: String) -> String:
	return kind + "/" + path


func bake(path: String, kind: String) -> Model:
	var source := (load(MODEL_DIR + path + ".scn") as PackedScene).instantiate() as Node3D
	source.hide()
	add_child(source)
	var result := sample(source, kind, path)
	source.free()
	return result


func sample(source: Node3D, kind: String, path: String) -> Model:
	var player := source.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var rig := source.find_child("Skeleton3D", true, false) as Skeleton3D
	var figure := source.find_child("Figure", true, false) as MeshInstance3D
	if player == null or rig == null or figure == null or figure.skin == null or not player.has_animation("idle"):
		return null
	var model := Model.new()
	model.mesh = BakeMesh.instanced_mesh(figure.mesh as ArrayMesh, kind)
	if model.mesh == null:
		return null
	model.height = model.mesh.get_aabb().size.y
	if path in ["shieldman", "archer"]:
		model.undead_mesh = repaint(model.mesh, figure.skin, rig)
	var skin := figure.skin
	var bones := PackedInt32Array()
	var bind_poses: Array[Transform3D] = []
	for bind in skin.get_bind_count():
		var bone := rig.find_bone(BakeMesh.bind_name(skin, rig, bind))
		if bone < 0:
			return null
		bones.append(bone)
		bind_poses.append(skin.get_bind_pose(bind))
	for action: String in ["idle", "walk", "attack", "death"]:
		if player.has_animation(action):
			var intervals := maxi(1, roundi(player.get_animation(action).length * ATLAS_FPS))
			model.clips[action] = Vector2i(model.rows + 1, intervals)
			model.rows += intervals + 3
	var image := Image.create_empty(bones.size() * 3, model.rows, false, Image.FORMAT_RGBAH)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for action: String in model.clips:
		var span: Vector2i = model.clips[action]
		var length := player.get_animation(action).length
		player.stop()
		rig.reset_bone_poses()
		player.play(action)
		player.advance(0.0)
		for frame in range(span.y + 1):
			player.seek(length * frame / span.y, true)
			rig.force_update_all_bone_transforms()
			for bind in bones.size():
				var pose := rig.get_bone_global_pose(bones[bind]) * bind_poses[bind]
				for axis in 3:
					image.set_pixel(bind * 3 + axis, span.x + frame, Color(
						pose.basis.x[axis], pose.basis.y[axis], pose.basis.z[axis], pose.origin[axis]))
		var row_size := Vector2i(image.get_width(), 1)
		var last := span.x + span.y
		image.blit_rect(image, Rect2i(Vector2i(0, span.x), row_size), Vector2i(0, span.x - 1))
		image.blit_rect(image, Rect2i(Vector2i(0, last), row_size), Vector2i(0, last + 1))
	model.atlas = ImageTexture.create_from_image(image)
	return model


func repaint(source: ArrayMesh, skin: Skin, rig: Skeleton3D) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var joints: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var string_binds := {}
	for bind in skin.get_bind_count():
		if BakeMesh.bind_name(skin, rig, bind).begins_with("bow_string_"):
			string_binds[bind] = true
	for index in colors.size():
		var swatch := colors[index].to_html(false)
		if string_binds.has(int(joints[index * 4])):
			colors[index] = UNDEAD_TRIM.srgb_to_linear()
		elif UNDEAD_PALETTE.has(swatch):
			colors[index] = Color(UNDEAD_PALETTE[swatch]).srgb_to_linear()
	var mesh := ArrayMesh.new()
	arrays[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, BakeMesh.INSTANCE_ARRAY_FORMAT)
	return mesh


func make_material(model: Model, kind: String) -> ShaderMaterial:
	var ally := not kind.begins_with("k_")
	var edge := Color("#3d605e") if kind in ["shield", "archer"] else (ALLY_RIM if ally else ENEMY_RIM)
	var body := ShaderMaterial.new()
	body.shader = BODY
	body.set_shader_parameter("rim", edge.lightened(0.24))
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE
	outline.set_shader_parameter("ink_color", edge)
	outline.set_shader_parameter("width_px", 1.5)
	var bounds := model.mesh.get_aabb()
	for material: ShaderMaterial in [body, outline]:
		material.set_shader_parameter("crowd", true)
		material.set_shader_parameter("leg_time", 0.5)
		material.set_shader_parameter("walk_distance", 0.0)
		material.set_shader_parameter("bone_atlas", model.atlas)
		material.set_shader_parameter("dissolve_origin", bounds.get_center())
		material.set_shader_parameter("dissolve_extent", bounds.size * 0.5)
	body.next_pass = outline
	return body


func make_portrait(kind: String, model: Model) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(128, 112)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var root := Node3D.new()
	viewport.add_child(root)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = model.height * 1.26
	var focus := Vector3(0, model.height * 0.46, 0)
	camera.position = focus + Vector3(1.6, 0.9, 3.0)
	camera.look_at(focus)
	camera.current = true
	var batch := Batch.new(root, model, make_material(model, kind), model.mesh.get_aabb().grow(2.0), kind)
	batch.allocate(1)
	batch.push(Transform3D.IDENTITY, Color(0, model.pose("idle", 0), 0, 0))
	batch.flush()
	portraits[kind] = viewport.get_texture()
	thumbnail_models.append({"model": model, "batch": batch})


func animate_portraits(time: float) -> void:
	for thumbnail: Dictionary in thumbnail_models:
		var pose: float = thumbnail.model.pose("idle", fposmod(time * 0.6, 1.0))
		thumbnail.batch.mesh.set_instance_custom_data(0, Color(0, pose, 0, 0))


func make_shadows() -> void:
	shadow = MultiMesh.new()
	shadow.transform_format = MultiMesh.TRANSFORM_3D
	var disk := CylinderMesh.new()
	disk.radial_segments = 16
	disk.height = 0.008
	disk.top_radius = 0.45
	disk.bottom_radius = 0.45
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#74847b")
	disk.material = material
	shadow.mesh = disk
	shadow.custom_aabb = AABB(Vector3(-64, -1, -64), Vector3(128, 4, 128))
	var node := MultiMeshInstance3D.new()
	node.multimesh = shadow
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func draw_armies(units: Array, tick: int, clock: float, leaps: Dictionary, live: bool) -> void:
	var render: Array[Fighter] = []
	var counts := {}
	for unit: Fighter in units:
		var dead_for := float(tick - unit.death_tick) * Data.STEP
		if unit.death_tick >= 0 and dead_for > DeathTiming.landing_time(unit.id) + DISSOLVE_TIME:
			continue
		var path: String = unit.spec.models[unit.id % unit.spec.models.size()]
		var key := batch_key(unit.kind, path)
		if batches.has(key):
			counts[key] = int(counts.get(key, 0)) + 1
			render.append(unit)
	for key: String in counts:
		batches[key].allocate(counts[key])
	if shadow != null and shadow.instance_count < render.size():
		shadow.instance_count = maxi(render.size(), shadow.instance_count * 2)
	var shadow_index := 0
	for unit: Fighter in render:
		var path: String = unit.spec.models[unit.id % unit.spec.models.size()]
		var model: Model = models[path]
		var batch: Batch = batches[batch_key(unit.kind, path)]
		var position := Vector3(unit.pos.x, 0.045, unit.pos.y)
		var scale_factor: float = Data.BATTLE.model_scale[unit.stars - 1]
		var heading := atan2(unit.facing.x, unit.facing.y)
		var basis := Basis(Vector3.UP, heading).scaled(Vector3.ONE * scale_factor)
		var action := "idle"
		var phase := fposmod(clock * 0.65 + unit.id * 0.173, 1.0)
		var flash := 0.0
		var dissolve := 0.0
		if unit.death_tick >= 0:
			var elapsed := float(tick - unit.death_tick) * Data.STEP
			var lands := DeathTiming.landing_time(unit.id)
			action = "death"
			phase = clampf(elapsed / lands, 0.0, 1.0)
			dissolve = clampf((elapsed - lands) / DISSOLVE_TIME, 0.0, 1.0)
		elif live:
			var attacking := (tick - unit.last_attack) * Data.STEP
			if attacking < ATTACK_SECONDS:
				action = "attack"
				phase = clampf(0.38 + attacking / ATTACK_SECONDS, 0.0, 1.0)
			elif unit.moving:
				action = "walk"
				phase = fposmod(clock * unit.speed * 0.72 + unit.id * 0.17, 1.0)
			flash = clampf(1.0 - (tick - unit.last_hurt) * Data.STEP / 0.16, 0.0, 1.0)
			if leaps.has(unit.id):
				var leap: Dictionary = leaps[unit.id]
				var progress := clampf((clock - float(leap.time)) / 0.28, 0.0, 1.0)
				var start: Vector2 = leap.from
				position = Vector3(start.x, position.y, start.y).lerp(position, progress)
				position.y += sin(progress * PI) * 2.6
		var data := Color(clampf(float(unit.burn) / float(Data.BOONS.flashpoint.base), 0.0, 1.0), model.pose(action, phase), flash, dissolve)
		batch.push(Transform3D(basis, position), data)
		if shadow != null and unit.death_tick < 0:
			var radii := Vector3.ONE * sqrt(unit.mass) * scale_factor
			shadow.set_instance_transform(shadow_index,
				Transform3D(Basis.from_scale(radii), Vector3(position.x, 0.029, position.z)))
			shadow_index += 1
	for batch: Batch in batches.values():
		batch.flush()
	if shadow != null:
		shadow.visible_instance_count = shadow_index
