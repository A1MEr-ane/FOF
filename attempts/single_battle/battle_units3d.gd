extends Node3D
## Each model shares a pose atlas. Simulation supplies the transforms and atlas clocks.
const Sprites := preload("battle_sprites.gd")
const Soldier := preload("siege_unit.gd")
const TOON := preload("units3d/toon.gdshader")
const OUTLINE := preload("units3d/outline.gdshader")
const GROUND_MARK := preload("units3d/ground_mark.gdshader")
const MODEL_DIR := "res://assets/models/units/"
const UNDEAD_RIM := Color("#55dac1")
const DEFENDER_RIM := Color("#e7bb76")
const SHADOW_LIFT := 0.075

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
	"shoot": 0.65, "cast": 0.75, "sweep": 0.7, "slam": 0.8, "backstab": 0.5,
}

class Batch extends RefCounted:
	var instances := MultiMesh.new()
	var count := 0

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

	func push(transform: Transform3D, pose := -1.0, flash := 0.0) -> void:
		instances.set_instance_transform(count, transform)
		if pose >= 0.0:
			instances.set_instance_custom_data(count, Color(0.0, pose, flash, 0.0))
		count += 1

	func flush() -> void:
		instances.visible_instance_count = count

class Model extends RefCounted:
	var clips := {}
	var actions := {}
	var atlas: ImageTexture
	var mesh: ArrayMesh
	var corpse_mesh: ArrayMesh
	var corpse_material: ShaderMaterial
	var body: Batch
	var stealth: Batch
	var shadow: Batch
	var airborne_shadow: Batch
	var scale_factor := 1.0
	var atlas_rows := 0
	var root_up := PackedVector3Array()

	func pose_row(name: String, phase: float) -> float:
		var span: Vector2i = clips.get(name, clips.idle)
		return (span.x + clampf(phase, 0.0, 1.0) * span.y) / float(atlas_rows)

var models: Dictionary[String, Model] = {}
var visible_count := 0
var unit_count := -1
var sample_tilt := false
var frame_max_tilt := 0.0


func setup(heights: Dictionary, hurt_color: Color) -> void:
	for kind: String in Sprites.FOLDERS:
		var path := MODEL_DIR.path_join(Sprites.FOLDERS[kind])
		if not ResourceLoader.exists(path + ".scn", "PackedScene"):
			continue
		var spec = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
		var source := (load(path + ".scn") as PackedScene).instantiate() as Node3D
		source.hide()
		add_child(source)
		var model := bake(source, int(spec.get("fps", 60)) if spec is Dictionary else 60)
		source.free()
		if model == null:
			push_warning("单局退回精灵，无法读取 " + path + ".scn 的骨骼、网格或基础动作")
			continue
		var stock_height: float = float(heights[kind])
		if spec is Dictionary:
			model.scale_factor = stock_height / maxf(0.01, float(spec.get("height", stock_height)))
		var defender := kind in ["shield", "archer", "cavalry"]
		var body_material := ShaderMaterial.new()
		body_material.shader = TOON
		body_material.set_shader_parameter("rim_color", DEFENDER_RIM if defender else UNDEAD_RIM)
		body_material.set_shader_parameter("hurt_color", hurt_color)
		var outline := ShaderMaterial.new()
		outline.shader = OUTLINE
		outline.set_shader_parameter("ink_color", Color("#24191e"))
		body_material.next_pass = outline
		# The corpse mesh already contains its final pose, so neither pass
		# needs to skin these stationary instances on the GPU.
		model.corpse_material = body_material.duplicate()
		for material: ShaderMaterial in [body_material, outline]:
			# The showcase shader accepts a per-instance phase. Without travel or a
			# running clock, use that phase to address any row in the pose atlas.
			material.set_shader_parameter("crowd", true)
			material.set_shader_parameter("leg_time", 0.5)
			material.set_shader_parameter("walk_distance", 0.0)
			material.set_shader_parameter("bone_atlas", model.atlas)
		model.corpse_material.next_pass = outline.duplicate()
		model.corpse_material.next_pass.set_shader_parameter("crowd", false)
		model.body = Batch.new(self, model.mesh, body_material, true)
		if kind == "assassin":
			model.stealth = Batch.new(self, model.mesh, body_material, true, 0.47)
		var quad := QuadMesh.new()
		quad.orientation = PlaneMesh.FACE_Y
		quad.size = Vector2(2.10, 1.58) if kind == "giant" else Vector2(1.9, 1.2) if kind == "cavalry" else Vector2(1.26, 0.96)
		var mark := ShaderMaterial.new()
		mark.shader = GROUND_MARK
		mark.set_shader_parameter("ink", Color("#22243e"))
		model.shadow = Batch.new(self, quad, mark, false)
		var air_mark := mark.duplicate() as ShaderMaterial
		air_mark.set_shader_parameter("clearance", 0.85)
		model.airborne_shadow = Batch.new(self, quad, air_mark, false)
		models[kind] = model


func bake(source: Node3D, fps: int) -> Model:
	var player := source.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var rig := source.find_child("Skeleton3D", true, false) as Skeleton3D
	var figure := source.find_child("Figure", true, false) as MeshInstance3D
	if player == null or rig == null or figure == null or figure.skin == null or not player.has_animation("idle"):
		return null
	var model := Model.new()
	var skin := figure.skin
	model.mesh = instanced_mesh(figure.mesh as ArrayMesh)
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
	var image := Image.create_empty(bind_bones.size() * 3, rows, false, Image.FORMAT_RGBAH)
	var root := rig.find_bone("root")
	var spine := rig.find_bone("spine")
	model.root_up.resize(rows)
	for name: String in model.clips:
		var span: Vector2i = model.clips[name]
		var length := player.get_animation(name).length
		player.stop()
		# A clip may omit tracks authored by the previous action (for example
		# root translation in downed poses). Start with the skeleton rest pose.
		rig.reset_bone_poses()
		player.play(name)
		# Commit the selected clip before sampling, including tracks it omits.
		# Otherwise the preceding death clip can leave its root tilt on live poses.
		player.advance(0.0)
		for frame in range(span.y + 1):
			player.seek(frame * length / span.y, true)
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
	var corpse_span: Vector2i = model.clips.get("death", model.clips.idle)
	model.corpse_mesh = bake_corpse_mesh(figure.mesh, image, corpse_span.x + corpse_span.y)
	return model


static func bake_corpse_mesh(source: ArrayMesh, atlas: Image, row: int) -> ArrayMesh:
	var poses: Array[Transform3D] = []
	for i in atlas.get_width() / 3:
		var x := atlas.get_pixel(i * 3, row)
		var y := atlas.get_pixel(i * 3 + 1, row)
		var z := atlas.get_pixel(i * 3 + 2, row)
		poses.append(Transform3D(Basis(Vector3(x.r, y.r, z.r), Vector3(x.g, y.g, z.g),
			Vector3(x.b, y.b, z.b)), Vector3(x.a, y.a, z.a)))
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	for i in vertices.size():
		var offset := i * 4
		var point := Vector3.ZERO
		var normal := Vector3.ZERO
		for j in 3:
			var weight := weights[offset + j]
			if weight <= 0.0001:
				continue
			var pose := poses[bones[offset + j]]
			point += (pose * vertices[i]) * weight
			normal += (pose.basis * normals[i]) * weight
		vertices[i] = point
		normals[i] = normal.normalized()
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = null
	arrays[Mesh.ARRAY_WEIGHTS] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func resolve_clip(clips: Dictionary, action: String, alternatives: Array) -> String:
	if clips.has(action):
		return action
	for name: String in alternatives:
		if clips.has(name):
			return name
	return "idle"


static func instanced_mesh(source: ArrayMesh) -> ArrayMesh:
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
	var mesh := ArrayMesh.new()
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (
		Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	return mesh


func begin_frame(units: Array) -> void:
	visible_count = 0
	frame_max_tilt = 0.0
	if unit_count != units.size():
		allocate_for(units)
		unit_count = units.size()
	for model: Model in models.values():
		model.body.count = 0
		model.shadow.count = 0
		model.airborne_shadow.count = 0
		if model.stealth != null:
			model.stealth.count = 0


func allocate_for(units: Array) -> void:
	var by_kind := {}
	for unit: Soldier in units:
		by_kind[unit.kind] = int(by_kind.get(unit.kind, 0)) + 1
	for kind: String in models:
		var model := models[kind]
		var count: int = by_kind.get(kind, 0)
		model.body.allocate(count)
		model.shadow.allocate(count)
		model.airborne_shadow.allocate(count)
		if model.stealth != null:
			model.stealth.allocate(count)


func end_frame() -> void:
	for model: Model in models.values():
		visible_count += model.body.count
		model.body.flush()
		model.shadow.flush()
		model.airborne_shadow.flush()
		if model.stealth != null:
			visible_count += model.stealth.count
			model.stealth.flush()


func push(unit: Soldier, action: String, phase: float, position: Vector3, ground: Vector3,
		height: float, stealth: bool, flash: float, squash: float, lean: float, yaw: float) -> void:
	var model := models[unit.kind]
	var name: String = model.actions.get(action, action)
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
	batch.push(Transform3D(basis.scaled_local(scale), position), pose, flash)
	if ground.is_finite():
		var mark := model.airborne_shadow if position.y - ground.y > 0.25 else model.shadow
		var shrink := smoothstep(-height * 0.75, -0.02, position.y - ground.y)
		if shrink > 0.001:
			var size := model.scale_factor * shrink
			mark.push(Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(size, 1.0, size)),
				ground + Vector3.UP * SHADOW_LIFT))


static func emergence(progress: float, height: float) -> Vector4:
	var rise := smoothstep(0.0, 0.78, progress)
	var squash := (1.0 - rise) * 0.44
	var bounce := sin(smoothstep(0.50, 1.0, progress) * PI) * 0.12
	var stretch := 1.0 - squash + bounce
	return Vector4(1.0 + squash * 0.33 - bounce * 0.38, stretch,
		1.0 + squash * 0.33 - bounce * 0.38, -height * 0.78 * (1.0 - rise))
