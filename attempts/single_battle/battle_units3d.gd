extends Node3D
## Each model shares a pose atlas. Simulation supplies the transforms and atlas clocks.
const Sprites := preload("battle_sprites.gd")
const Soldier := preload("siege_unit.gd")
const TOON := preload("units3d/toon.gdshader")
const LIGHTHOUSE_OUTLINE := preload("fx/lighthouse_outline.gdshader")
const OUTLINE := preload("units3d/outline.gdshader")
const GROUND_MARK := preload("units3d/ground_mark.gdshader")
const MODEL_DIR := "res://assets/models/units/"
const UNDEAD_RIM := Color("#55dac1")
const DEFENDER_RIM := Color("#e7bb76")
const SHADOW_LIFT := 0.075
const INSTANCE_ARRAY_FORMAT := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (
	Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
const ZOMBIE_MODELS := ["ghost", "zombie_stocky", "zombie_hunched"]
const ZOMBIE_RUN_CYCLES := 3
const ZOMBIE_RUN_VARIANTS := 3
const ASSASSIN_COLORS := {
	"#665580": "#75698a",
	"#24212c": "#393449",
	"#a7b4b5": "#6a798e",
	"#ced7d4": "#7bd0bb",
	"#59e1c1": "#b0f7de",
}

# Prefer the live simulation name, then the 3D and sprite recipe names.
const CLIPS := {
	"hurt": ["hit", "hit_light"],
	"cast": ["gravefire_cast", "attack"],
	"slam": ["wall_slam", "attack"],
	"sweep": ["attack"],
	"backstab": ["attack"],
	"parry": ["block", "hit"],
	"clash": ["parry", "block", "hit"],
	"shoot": ["attack"],
	"stealth": ["stealth_walk", "sneak", "walk"],
	"retreat": ["retreat_run", "walk"],
	"charge": ["walk"],
	"charge_impact": ["attack", "hit"],
	"down": ["sit", "downed"],
	"reassemble": ["rise_again", "rise"],
}
const ACTION_LENGTHS := {
	"shoot": 0.65, "cast": 0.75, "sweep": 0.7, "slam": 0.8, "backstab": 0.5, "brace": 0.6,
}

class Batch extends RefCounted:
	var instances := MultiMesh.new()
	var count := 0
	var sample_custom_data := false
	var sampled_custom_data := Color()

	func _init(parent: Node3D, mesh: Mesh, material: Material, poses: bool, transparency := 0.0) -> void:
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_custom_data = poses
		instances.mesh = mesh
		var node := MultiMeshInstance3D.new()
		node.multimesh = instances
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.transparency = transparency
		parent.add_child(node)

	func allocate(needed: int) -> void:
		if needed > instances.instance_count:
			instances.instance_count = maxi(needed, maxi(16, instances.instance_count * 2))

	func push(transform: Transform3D, pose := -1.0, flash := 0.0, death := 0.0, frenzy := 0.0) -> void:
		instances.set_instance_transform(count, transform)
		if pose >= 0.0:
			var custom := Color(frenzy, pose, flash, death)
			instances.set_instance_custom_data(count, custom)
			if sample_custom_data:
				sampled_custom_data = custom
		count += 1

	func flush() -> void:
		instances.visible_instance_count = count

class Model extends RefCounted:
	var clips := {}
	var actions := {}
	var atlas: ImageTexture
	var mesh: ArrayMesh
	var body: Batch
	var stealth: Batch
	var shadow: Batch
	var airborne_shadow: Batch
	var shadow_quad_scale := Vector3.ONE
	var scale_factor := 1.0
	var atlas_rows := 0
	var root_up := PackedVector3Array()

	func pose_row(name: String, phase: float) -> float:
		var span: Vector2i = clips.get(name, clips.idle)
		return (span.x + clampf(phase, 0.0, 1.0) * span.y) / float(atlas_rows)

var models: Dictionary[String, Model] = {}
var shared_shadows: Array[Batch] = []
var shadow_batches: Array[Batch] = []
var visible_count := 0
var unit_count := -1
var sample_tilt := false
var frame_max_tilt := 0.0


func setup(heights: Dictionary, hurt_color: Color, frenzy_color: Color, lighthouse := false) -> void:
	if lighthouse:
		shared_shadows = make_shadows(Vector2.ONE)
	var folders := Sprites.FOLDERS.merged({
		"pike": "pikeman", "zombie_stocky": "zombie_stocky", "zombie_hunched": "zombie_hunched",
	})
	for kind: String in folders:
		var path := MODEL_DIR.path_join(folders[kind])
		if not ResourceLoader.exists(path + ".scn", "PackedScene"):
			continue
		var spec = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
		var source := (load(path + ".scn") as PackedScene).instantiate() as Node3D
		source.hide()
		add_child(source)
		var model := bake(source, int(spec.get("fps", 60)) if spec is Dictionary else 60, kind)
		source.free()
		if model == null:
			push_warning("单局退回精灵，无法读取 " + path + ".scn 的骨骼、网格或基础动作")
			continue
		var height_key := "ghost" if kind in ZOMBIE_MODELS else kind
		if spec is Dictionary:
			var stock_height := float(heights.get(height_key, spec.get("height", 1.5)))
			model.scale_factor = stock_height / maxf(0.01, float(spec.get("height", stock_height)))
		var defender := kind in ["shield", "archer", "cavalry", "pike"]
		var body_material := ShaderMaterial.new()
		body_material.shader = TOON
		body_material.set_shader_parameter("rim_color", DEFENDER_RIM if defender else UNDEAD_RIM)
		body_material.set_shader_parameter("hurt_color", hurt_color)
		body_material.set_shader_parameter("frenzy_color", frenzy_color)
		body_material.set_shader_parameter("battle_playback", true)
		var outline := ShaderMaterial.new()
		outline.shader = LIGHTHOUSE_OUTLINE if lighthouse else OUTLINE
		outline.set_shader_parameter("ink_color", Color("#24191e"))
		if kind == "assassin":
			body_material.set_shader_parameter("rim_color", Color("#79ada5"))
			body_material.set_shader_parameter("rim_wrap", 0.62)
			outline.set_shader_parameter("ink_color", Color("#262e3c"))
			outline.set_shader_parameter("width_px", 1.5)
		for material: ShaderMaterial in [body_material, outline]:
			# The showcase shader accepts a per-instance phase. Without travel or a
			# running clock, use that phase to address any row in the pose atlas.
			material.set_shader_parameter("crowd", true)
			material.set_shader_parameter("leg_time", 0.5)
			material.set_shader_parameter("walk_distance", 0.0)
			material.set_shader_parameter("bone_atlas", model.atlas)
			var bounds := model.mesh.get_aabb()
			material.set_shader_parameter("dissolve_origin", bounds.get_center())
			material.set_shader_parameter("dissolve_extent", bounds.size * 0.5)
		var render_mesh := split_outline_surface(model.mesh, body_material, outline) if lighthouse and kind != "assassin" else null
		if render_mesh != null:
			model.body = Batch.new(self, render_mesh, null, true)
		else:
			body_material.next_pass = outline
			model.body = Batch.new(self, model.mesh, body_material, true)
		if kind == "assassin":
			model.stealth = Batch.new(self, model.mesh, body_material, true, 0.47)
		var size := Vector2(2.10, 1.58) if kind == "giant" else Vector2(1.9, 1.2) if kind == "cavalry" else Vector2(1.26, 0.96)
		var shadows := shared_shadows if lighthouse else make_shadows(size)
		model.shadow = shadows[0]
		model.airborne_shadow = shadows[1]
		if lighthouse:
			model.shadow_quad_scale = Vector3(size.x, 1.0, size.y)
		models[kind] = model


func make_shadows(size: Vector2) -> Array[Batch]:
	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	quad.size = size
	var mark := ShaderMaterial.new()
	mark.shader = GROUND_MARK
	mark.set_shader_parameter("ink", Color("#22243e"))
	var air_mark := mark.duplicate() as ShaderMaterial
	air_mark.set_shader_parameter("clearance", 0.85)
	var batches: Array[Batch] = [Batch.new(self, quad, mark, false), Batch.new(self, quad, air_mark, false)]
	shadow_batches.append_array(batches)
	return batches


static func split_outline_surface(source: ArrayMesh, body: ShaderMaterial, outline: ShaderMaterial) -> ArrayMesh:
	# Fully masked triangles previously reached the GPU twice and were collapsed
	# by the ink vertex shader. Give only the remaining triangles the ink pass.
	var arrays := source.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_INDEX] == null:
		return null
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		return null
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var hull := PackedInt32Array()
	var detail := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var target := detail if minf(uv[a].x, minf(uv[b].x, uv[c].x)) > 0.5 else hull
		target.append(a)
		target.append(b)
		target.append(c)
	if hull.is_empty() or detail.is_empty():
		return null
	var mesh := ArrayMesh.new()
	var ink_body := body.duplicate() as ShaderMaterial
	ink_body.next_pass = outline
	arrays[Mesh.ARRAY_INDEX] = hull
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, INSTANCE_ARRAY_FORMAT)
	mesh.surface_set_material(0, ink_body)
	arrays[Mesh.ARRAY_INDEX] = detail
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, INSTANCE_ARRAY_FORMAT)
	mesh.surface_set_material(1, body)
	return mesh


func bake(source: Node3D, fps: int, kind: String) -> Model:
	var player := source.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var rig := source.find_child("Skeleton3D", true, false) as Skeleton3D
	var figure := source.find_child("Figure", true, false) as MeshInstance3D
	if player == null or rig == null or figure == null or figure.skin == null or not player.has_animation("idle"):
		return null
	var model := Model.new()
	var skin := figure.skin
	model.mesh = instanced_mesh(figure.mesh as ArrayMesh, kind)
	if model.mesh == null:
		return null
	var bind_bones := PackedInt32Array()
	for bind in skin.get_bind_count():
		var name := skin.get_bind_name(bind)
		var bone := rig.find_bone(name) if not name.is_empty() else skin.get_bind_bone(bind)
		if bone < 0 or bone >= rig.get_bone_count():
			return null
		bind_bones.append(bone)
	if bind_bones.is_empty():
		return null
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var rows := 0
	for name in player.get_animation_list():
		if name == "RESET":
			continue
		var animation := player.get_animation(name)
		var intervals := maxi(1, roundi(animation.length * fps))
		model.clips[name] = Vector2i(rows + 1, intervals)
		rows += intervals + 3
	var run_bones: Array[int] = []
	if kind in ZOMBIE_MODELS and model.clips.has("walk"):
		for bone_name in ["spine", "head", "arm_l", "arm_r"]:
			run_bones.append(rig.find_bone(bone_name))
		if not run_bones.has(-1):
			var intervals: int = model.clips.walk.y * ZOMBIE_RUN_CYCLES
			for variant in ZOMBIE_RUN_VARIANTS:
				model.clips["run_%d" % variant] = Vector2i(rows + 1, intervals)
				rows += intervals + 3
	var image := Image.create_empty(bind_bones.size() * 3, rows, false, Image.FORMAT_RGBAH)
	var root := rig.find_bone("root")
	var spine := rig.find_bone("spine")
	model.root_up.resize(rows)
	for name: String in model.clips:
		var span: Vector2i = model.clips[name]
		var run := name.begins_with("run_")
		var clip := "walk" if run else name
		var length := player.get_animation(clip).length
		player.stop()
		# A clip may omit tracks authored by the previous action (for example
		# root translation in downed poses). Start with the skeleton rest pose.
		rig.reset_bone_poses()
		player.play(clip)
		# Commit the selected clip before sampling, including tracks it omits.
		# Otherwise the preceding death clip can leave its root tilt on live poses.
		player.advance(0.0)
		for frame in range(span.y + 1):
			var phase := float(frame) / span.y
			var clip_phase := fposmod(phase * ZOMBIE_RUN_CYCLES, 1.0) if run else phase
			player.seek(clip_phase * length, true)
			if run:
				shape_zombie_run(rig, run_bones, phase * TAU, int(name.trim_prefix("run_")))
			if name in ["hit", "hit_light", "hurt"] and spine >= 0:
				# Keep stagger limb motion and the recoil step, with the torso upright.
				var rest := rig.get_bone_rest(spine).basis.get_rotation_quaternion()
				rig.set_bone_pose_rotation(spine, rest)
			rig.force_update_all_bone_transforms()
			model.root_up[span.x + frame] = (rig.get_bone_global_pose(root).basis
				* rig.get_bone_global_rest(root).basis.inverse()).y.normalized() if root >= 0 else Vector3.UP
			for bind in bind_bones.size():
				var pose := rig.get_bone_global_pose(bind_bones[bind]) * skin.get_bind_pose(bind)
				for axis in 3:
					image.set_pixel(bind * 3 + axis, span.x + frame, Color(
						pose.basis.x[axis], pose.basis.y[axis], pose.basis.z[axis], pose.origin[axis]))
		# Compatibility rounds MultiMesh custom data to half precision. Duplicate
		# each endpoint so linear filtering there only sees poses from this clip.
		var size := Vector2i(image.get_width(), 1)
		var last := span.x + span.y
		image.blit_rect(image, Rect2i(Vector2i(0, span.x), size), Vector2i(0, span.x - 1))
		image.blit_rect(image, Rect2i(Vector2i(0, last), size), Vector2i(0, last + 1))
		model.root_up[span.x - 1] = model.root_up[span.x]
		model.root_up[last + 1] = model.root_up[last]
	model.atlas = ImageTexture.create_from_image(image)
	# The shader maps phase zero and one to the centers of the first and last rows.
	model.atlas_rows = rows - 1
	for action: String in CLIPS:
		model.actions[action] = resolve_clip(model.clips, action, CLIPS[action])
	return model


static func shape_zombie_run(rig: Skeleton3D, bones: Array[int], phase: float, variant: int) -> void:
	var offset := 2.1 * variant
	var amplitude := 0.85 + 0.15 * variant
	var stride := phase * ZOMBIE_RUN_CYCLES
	var stumble := pow(0.5 + 0.5 * cos(phase + offset), 24)
	var shake := sin(phase * 11.0 + offset) * sin(phase * 4.0 - offset)
	# The spine, head and arms add motion above the hips. The legs keep their
	# authored ground contact and the model keeps its simulation position.
	var angles := [
		Vector3(17.0 + 5.0 * sin(stride) + 16.0 * stumble, 0.0, 6.0 * cos(stride) + 9.0 * stumble),
		Vector3(-7.0 + 12.0 * shake, 8.0 * cos(phase * 7.0 + offset), 7.0 * shake),
		Vector3(-19.0 + 33.0 * sin(stride) - 20.0 * stumble, 0.0, 11.0 * sin(phase * 5.0 + offset)),
		Vector3(-13.0 - 26.0 * sin(stride + 0.65) - 12.0 * stumble, 0.0, -12.0 * cos(phase * 7.0 + offset)),
	]
	for i in bones.size():
		var bone := bones[i]
		var rest := rig.get_bone_global_rest(bone).basis.get_rotation_quaternion()
		var gesture := Quaternion.from_euler(angles[i] * (PI / 180.0 * amplitude))
		rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * rest.inverse() * gesture * rest)


static func resolve_clip(clips: Dictionary, action: String, alternatives: Array) -> String:
	if clips.has(action):
		return action
	for name: String in alternatives:
		if clips.has(name):
			return name
	return "idle"


static func instanced_mesh(source: ArrayMesh, kind: String) -> ArrayMesh:
	if source == null or source.get_surface_count() != 1:
		return null
	var arrays := source.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var vertex_count: int = arrays[Mesh.ARRAY_VERTEX].size()
	if bones.size() != vertex_count * 4 or weights.size() != bones.size():
		return null
	# Same CUSTOM0/CUSTOM1 layout as units3d/bone_atlas.gdshaderinc.
	var joints := PackedFloat32Array()
	var second_weights := PackedFloat32Array()
	joints.resize(bones.size())
	second_weights.resize(vertex_count)
	for vertex in vertex_count:
		var offset := vertex * 4
		if not is_zero_approx(weights[offset + 3]):
			return null
		joints[offset] = bones[offset]
		joints[offset + 1] = bones[offset + 1]
		joints[offset + 2] = bones[offset + 2]
		joints[offset + 3] = weights[offset]
		second_weights[vertex] = weights[offset + 1]
	arrays[Mesh.ARRAY_BONES] = null
	arrays[Mesh.ARRAY_WEIGHTS] = null
	arrays[Mesh.ARRAY_CUSTOM0] = joints
	arrays[Mesh.ARRAY_CUSTOM1] = second_weights
	if kind == "assassin":
		recolor_assassin(arrays, source.get_aabb())
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, INSTANCE_ARRAY_FORMAT)
	return mesh


static func recolor_assassin(arrays: Array, bounds: AABB) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var ink_and_glow: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var hood_floor := bounds.position.y + bounds.size.y * 0.60
	for hex: String in ASSASSIN_COLORS:
		var original := Color(hex).srgb_to_linear()
		var paint := Color(ASSASSIN_COLORS[hex]).srgb_to_linear()
		for i in colors.size():
			var color := colors[i]
			# The imported mesh stores vertex colors as eight-bit linear RGB.
			if absf(color.r - original.r) + absf(color.g - original.g) + absf(color.b - original.b) > 0.012:
				continue
			# Preserve the recess under the hood while lifting the dark boots and gloves.
			if hex != "#24212c" or vertices[i].y < hood_floor:
				colors[i] = paint
			if hex == "#ced7d4":
				ink_and_glow[i].y = 0.75
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = ink_and_glow


func begin_frame(units: Array) -> void:
	visible_count = 0
	frame_max_tilt = 0.0
	if unit_count != units.size():
		allocate_for(units)
		unit_count = units.size()
	for model: Model in models.values():
		model.body.count = 0
		if model.stealth != null:
			model.stealth.count = 0
	for batch in shadow_batches:
		batch.count = 0


func allocate_for(units: Array) -> void:
	var by_model := {}
	for unit: Soldier in units:
		var model := model_for(unit)
		if model != null:
			by_model[model] = int(by_model.get(model, 0)) + 1
	for model: Model in models.values():
		var count: int = by_model.get(model, 0)
		model.body.allocate(count)
		if shared_shadows.is_empty():
			model.shadow.allocate(count)
			model.airborne_shadow.allocate(count)
		if model.stealth != null:
			model.stealth.allocate(count)
	for batch in shared_shadows:
		batch.allocate(units.size())


func model_for(unit: Soldier) -> Model:
	if unit.kind == "ghost":
		return models.get(ZOMBIE_MODELS[unit.id % ZOMBIE_MODELS.size()], models.get("ghost"))
	return models.get(unit.kind)


static func pike_pose(unit: Soldier, action: String, actor: Dictionary, now: float) -> String:
	if unit.walk_dir.length_squared() > 0.03:
		actor.pike_moving = true
		return "walk" if action in ["idle", "walk", "attack", "retreat"] else action
	if actor.get("pike_moving", false):
		actor.pike_moving = false
		actor.brace_started = now
	if action in ["idle", "attack"] and now < float(actor.get("brace_started", -INF)) + float(ACTION_LENGTHS.brace):
		return "brace"
	return action


func end_frame() -> void:
	for model: Model in models.values():
		visible_count += model.body.count
		model.body.flush()
		if model.stealth != null:
			visible_count += model.stealth.count
			model.stealth.flush()
	for batch in shadow_batches:
		batch.flush()


func push(model: Model, unit: Soldier, action: String, phase: float, position: Vector3, ground: Vector3,
		height: float, stealth: bool, flash: float, squash: float, lean: float, yaw: float,
		death := 0.0, frenzy := 0.0, shadow_scale := 1.0) -> void:
	var name: String = model.actions.get(action, action)
	if unit.kind == "ghost" and action == "walk":
		name = "run_%d" % (unit.id % ZOMBIE_RUN_VARIANTS)
		if not model.clips.has(name):
			name = "walk"
			phase = fposmod(phase * ZOMBIE_RUN_CYCLES, 1.0)
	var scale := Vector3.ONE * model.scale_factor
	var basis := Basis(Vector3.UP, yaw)
	if action == "spawn" and not model.clips.has("spawn"):
		var deformation := emergence(phase, height)
		position.y += deformation.w
		scale *= Vector3(deformation.x, deformation.y, deformation.z)
		if unit.kind == "ghost":
			basis *= Basis(Vector3.BACK, (unit.id % 3 - 1) * sin(PI * phase) * 0.13)
		name = "idle"
		phase = 0.0
	elif action == "launch" or action == "land":
		name = "idle"
		phase = 0.0
		basis *= Basis(Vector3.RIGHT, -lean)
	if action in ["fall", "down", "rise", "reassemble"] and not model.clips.has(name):
		name = "idle"
	if action in ["fall", "down", "rise", "reassemble"] and name == "idle":
		phase = 0.0
	if not model.clips.has(name):
		name = "idle"
	# Use authored down/rise frames when available, otherwise compress the model.
	if not action in ["fall", "down", "rise", "reassemble"] or name == "idle":
		var width := 1.0 + (1.0 - squash) * 0.36
		scale *= Vector3(width, squash, width)
	var pose := model.pose_row(name, phase)
	if sample_tilt and unit.alive:
		var row := pose * model.atlas_rows
		var root_up := model.root_up[floori(row)].lerp(model.root_up[ceili(row)], fposmod(row, 1.0))
		frame_max_tilt = maxf(frame_max_tilt, rad_to_deg((basis * root_up).angle_to(Vector3.UP)))
	var batch := model.stealth if stealth and model.stealth != null else model.body
	batch.push(Transform3D(basis.scaled_local(scale), position), pose, flash, death, frenzy)
	if ground.is_finite():
		var mark := model.airborne_shadow if position.y - ground.y > 0.25 else model.shadow
		var shrink := smoothstep(-height * 0.75, -0.02, position.y - ground.y) * (1.0 - absf(death))
		if shrink > 0.001:
			var size := model.scale_factor * shrink * shadow_scale
			mark.push(Transform3D(Basis(Vector3.UP, yaw).scaled_local(model.shadow_quad_scale * Vector3(size, 1.0, size)),
				ground + Vector3.UP * SHADOW_LIFT))


static func emergence(progress: float, height: float) -> Vector4:
	var rise := smoothstep(0.0, 0.78, progress)
	var squash := (1.0 - rise) * 0.44
	var bounce := sin(smoothstep(0.50, 1.0, progress) * PI) * 0.12
	var stretch := 1.0 - squash + bounce
	return Vector4(1.0 + squash * 0.33 - bounce * 0.38, stretch,
		1.0 + squash * 0.33 - bounce * 0.38, -height * 0.78 * (1.0 - rise))
