extends RefCounted

const ZOMBIE := preload("res://assets/models/units/zombie.scn")
const GIANT := preload("res://assets/models/units/stitched_giant.scn")
const ZOMBIE_SPEC := preload("res://assets/models/units/zombie.json")
const GIANT_SPEC := preload("res://assets/models/units/stitched_giant.json")
const TOON := preload("toon.gdshader")
const OUTLINE := preload("outline.gdshader")
const BLEND := 0.12
const WALK := &"walk"
const ATTACK := &"attack"
const IDLE := &"idle"


static func scene(giant: bool) -> PackedScene:
	return GIANT if giant else ZOMBIE


static func spec(giant: bool) -> Dictionary:
	return GIANT_SPEC.data if giant else ZOMBIE_SPEC.data


static func material(atlas: Texture2D = null) -> ShaderMaterial:
	var body := ShaderMaterial.new()
	body.shader = TOON
	var ink := ShaderMaterial.new()
	ink.shader = OUTLINE
	body.next_pass = ink
	if atlas != null:
		for pass_material: ShaderMaterial in [body, ink]:
			pass_material.set_shader_parameter("crowd", true)
			pass_material.set_shader_parameter("bone_atlas", atlas)
	return body


static func figure(node: Node) -> MeshInstance3D:
	return node.find_child("Figure", true, false) as MeshInstance3D


static func skeleton(node: Node) -> Skeleton3D:
	return node.find_child("Skeleton3D", true, false) as Skeleton3D


static func configure_loops(player: AnimationPlayer, unit_spec: Dictionary) -> void:
	for name: String in unit_spec.clips:
		var clip := player.get_animation(name)
		clip.loop_mode = Animation.LOOP_LINEAR if unit_spec.clips[name].loop else Animation.LOOP_NONE
