extends RefCounted
## Bake the demonstration crowd's complete blended cycle once per species.

const Art := preload("unit_art.gd")
const Catalog := preload("unit_catalog.gd")
const CLIPS := [Art.IDLE, Art.WALK, Art.ATTACK]

var mesh: ArrayMesh
var texture: ImageTexture


func bake(giant: bool, parent: Node) -> void:
	var source := Art.scene(giant).instantiate() as Node3D
	source.hide()
	parent.add_child(source)
	var player := source.get_node("AnimationPlayer") as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var rig := Art.skeleton(source)
	var figure := Art.figure(source)
	var skin := figure.skin
	var bind_bones := PackedInt32Array()
	for bind in range(skin.get_bind_count()):
		var name := skin.get_bind_name(bind)
		bind_bones.append(rig.find_bone(name) if not name.is_empty() else skin.get_bind_bone(bind))
	assert(not bind_bones.has(-1))

	var fps: int = Art.spec(giant).fps
	var clips := {}
	for clip: StringName in CLIPS:
		var count: int = Art.spec(giant).clips[clip].frames
		var frames: Array[Array] = []
		player.play(clip)
		for frame in range(count + 1):
			player.seek(frame / float(fps), true)
			rig.force_update_all_bone_transforms()
			var bones: Array[Transform3D] = []
			for bind in range(bind_bones.size()):
				bones.append(rig.get_bone_global_pose(bind_bones[bind]) * skin.get_bind_pose(bind))
			frames.append(bones)
		clips[clip] = frames

	var duration := 2.0 * Art.LEG_TIME
	var intervals := ceili(duration * fps)
	var image := Image.create_empty(bind_bones.size() * 3, intervals + 1, false, Image.FORMAT_RGBAH)
	for frame in range(intervals + 1):
		var time := frame * duration / intervals
		_write_pose(image, frame, fposmod(time, duration), clips, fps, bind_bones.size())
	texture = ImageTexture.create_from_image(image)
	mesh = _instanced_mesh(figure.mesh as ArrayMesh)
	source.free()


func _write_pose(image: Image, row: int, time: float, clips: Dictionary, fps: int, bone_count: int) -> void:
	var phase := fmod(time, Art.LEG_TIME)
	var yaw := PI if time >= Art.LEG_TIME else 0.0
	var current: Array
	var previous: Array
	var at: float
	var from: float
	var walking := phase < Art.WALK_TIME
	if walking:
		current = clips[Art.WALK]
		previous = clips[Art.IDLE]
		at = fmod(phase, 1.0)
		from = Art.TURN_TIME + phase
	elif phase < Art.WALK_TIME + Art.ATTACK_TIME:
		current = clips[Art.ATTACK]
		previous = clips[Art.WALK]
		at = phase - Art.WALK_TIME
		from = fmod(phase, 1.0)
	else:
		current = clips[Art.IDLE]
		previous = clips[Art.ATTACK]
		at = phase - Art.WALK_TIME - Art.ATTACK_TIME
		from = 1.0
		yaw += PI * smoothstep(0.0, Art.TURN_TIME, at)
	var blend_time := phase if walking else at
	var blend := smoothstep(0.0, Art.BLEND, blend_time)
	var rotation := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	for bone in range(bone_count):
		var pose := _sample(current, at, fps, bone)
		if blend < 1.0:
			pose = _lerp_pose(_sample(previous, from, fps, bone), pose, blend)
		pose = rotation * pose
		for axis in range(3):
			image.set_pixel(bone * 3 + axis, row, Color(
				pose.basis.x[axis], pose.basis.y[axis], pose.basis.z[axis], pose.origin[axis]))


func _sample(frames: Array, seconds: float, fps: int, bone: int) -> Transform3D:
	var frame := clampf(seconds * fps, 0.0, frames.size() - 1)
	var low := floori(frame)
	var high := mini(low + 1, frames.size() - 1)
	return _lerp_pose(frames[low][bone], frames[high][bone], frame - low)


func _lerp_pose(a: Transform3D, b: Transform3D, weight: float) -> Transform3D:
	return Transform3D(
		a.basis.x.lerp(b.basis.x, weight),
		a.basis.y.lerp(b.basis.y, weight),
		a.basis.z.lerp(b.basis.z, weight),
		a.origin.lerp(b.origin, weight))


func _instanced_mesh(source: ArrayMesh) -> ArrayMesh:
	assert(source.get_surface_count() == 1)
	var arrays := source.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var joints := PackedFloat32Array()
	var second_weights := PackedFloat32Array()
	assert(bones.size() == (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 4)
	for i in range(0, bones.size(), 4):
		assert(is_zero_approx(weights[i + 3]))
		joints.append_array(PackedFloat32Array([bones[i], bones[i+1], bones[i+2], weights[i]]))
		second_weights.append(weights[i+1])
	arrays[Mesh.ARRAY_BONES] = null
	arrays[Mesh.ARRAY_WEIGHTS] = null
	arrays[Mesh.ARRAY_CUSTOM0] = joints
	arrays[Mesh.ARRAY_CUSTOM1] = second_weights
	var output := ArrayMesh.new()
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (
		Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	assert(output.get_surface_count() == 1)
	return output


## Build the same demonstration cycle with the recipe's attack, cast or shot.
func bake_kind(kind: StringName, parent: Node) -> void:
	if kind == &"zombie" or kind == &"stitched_giant":
		bake(kind == &"stitched_giant", parent)
		return
	var source := Catalog.scene(kind).instantiate() as Node3D
	source.hide()
	parent.add_child(source)
	var player := source.get_node("AnimationPlayer") as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var rig := Art.skeleton(source)
	var figure := Art.figure(source)
	var skin := figure.skin
	var bind_bones := PackedInt32Array()
	for bind in range(skin.get_bind_count()):
		var bone_name := skin.get_bind_name(bind)
		bind_bones.append(rig.find_bone(bone_name) if not bone_name.is_empty() else skin.get_bind_bone(bind))
	assert(not bind_bones.has(-1))

	var spec := Catalog.spec(kind)
	var fps: int = spec.fps
	var clips := {}
	for slot: StringName in CLIPS:
		var clip := Catalog.action(kind) if slot == Art.ATTACK else slot
		var frames: Array[Array] = []
		player.play(clip)
		for frame in range(int(spec.clips[clip].frames) + 1):
			player.seek(frame / float(fps), true)
			rig.force_update_all_bone_transforms()
			var bones: Array[Transform3D] = []
			for bind in range(bind_bones.size()):
				bones.append(rig.get_bone_global_pose(bind_bones[bind]) * skin.get_bind_pose(bind))
			frames.append(bones)
		clips[slot] = frames

	var duration := 2.0 * Art.LEG_TIME
	var intervals := ceili(duration * fps)
	var image := Image.create_empty(bind_bones.size() * 3, intervals + 1, false, Image.FORMAT_RGBAH)
	for frame in range(intervals + 1):
		_write_pose(image, frame, fposmod(frame * duration / intervals, duration), clips, fps, bind_bones.size())
	texture = ImageTexture.create_from_image(image)
	mesh = _instanced_mesh(figure.mesh as ArrayMesh)
	source.free()

