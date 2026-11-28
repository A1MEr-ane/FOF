extends RefCounted
## Bake Godot's imported skin poses once, then reuse them for the entire crowd.

const Art := preload("unit_art.gd")
const CLIPS := [Art.IDLE, Art.WALK, Art.ATTACK]

var mesh: ArrayMesh
var texture: ImageTexture
var frames: Dictionary = {}
var image: Image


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
	for index in range(skin.get_bind_count()):
		var name := skin.get_bind_name(index)
		bind_bones.append(rig.find_bone(name) if not name.is_empty() else skin.get_bind_bone(index))
	assert(not bind_bones.has(-1))

	var spec := Art.spec(giant)
	var fps: int = spec.fps
	var row_count := 0
	for clip: StringName in CLIPS:
		var count: int = spec.clips[clip].frames
		frames[clip] = Vector2i(row_count, count)
		row_count += count + 1
	image = Image.create_empty(bind_bones.size() * 3, row_count, false, Image.FORMAT_RGBAH)
	for clip: StringName in CLIPS:
		var range_in_atlas: Vector2i = frames[clip]
		player.play(clip)
		for frame in range(range_in_atlas.y + 1):
			player.seek(frame / float(fps), true)
			rig.force_update_all_bone_transforms()
			for bind in range(bind_bones.size()):
				var pose := rig.get_bone_global_pose(bind_bones[bind]) * skin.get_bind_pose(bind)
				for row in range(3):
					image.set_pixel(bind * 3 + row, range_in_atlas.x + frame, Color(
						pose.basis.x[row], pose.basis.y[row], pose.basis.z[row], pose.origin[row]))
	texture = ImageTexture.create_from_image(image)
	mesh = _instanced_mesh(figure.mesh as ArrayMesh)
	mesh.surface_set_material(0, Art.material(texture))
	source.free()


func coordinate(clip: StringName, seconds: float) -> float:
	var row: Vector2i = frames[clip]
	return (row.x + clampf(seconds, 0.0, 1.0) * row.y + 0.5) / image.get_height()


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
