extends RefCounted

const ZOMBIE := preload("res://assets/models/units/zombie.scn")
const GIANT := preload("res://assets/models/units/stitched_giant.scn")
const ZOMBIE_SPEC := preload("res://assets/models/units/zombie.json")
const GIANT_SPEC := preload("res://assets/models/units/stitched_giant.json")
const TOON := preload("toon.gdshader")
const OUTLINE := preload("outline.gdshader")
const GROUND_MARK := preload("ground_mark.gdshader")
const BLEND := 0.12
const WALK := &"walk"
const ATTACK := &"attack"
const IDLE := &"idle"
const WALK_TIME := 1.40
const ATTACK_TIME := 1.00
const TURN_TIME := 0.62
const LEG_TIME := WALK_TIME + ATTACK_TIME + TURN_TIME
const WALK_DISTANCE := 0.64
const SHADOW_LIFT := 0.075


static func scene(giant: bool) -> PackedScene:
	return GIANT if giant else ZOMBIE


static func spec(giant: bool) -> Dictionary:
	return GIANT_SPEC.data if giant else ZOMBIE_SPEC.data


static func material(atlas: Texture2D = null, rim_color := Color("#55dac1"),
		with_outline := true) -> ShaderMaterial:
	var body := ShaderMaterial.new()
	body.shader = TOON
	body.set_shader_parameter("rim_color", rim_color)
	if atlas != null:
		set_crowd_motion(body)
		body.set_shader_parameter("bone_atlas", atlas)
	if with_outline:
		var ink := ShaderMaterial.new()
		ink.shader = OUTLINE
		ink.set_shader_parameter("ink_color", Color("#2a1d23"))
		body.next_pass = ink
		if atlas != null:
			set_crowd_motion(ink)
			ink.set_shader_parameter("bone_atlas", atlas)
	return body


static func shadow_mesh(giant: bool, crowd := false) -> QuadMesh:
	var mark := QuadMesh.new()
	mark.orientation = PlaneMesh.FACE_Y
	mark.size = Vector2(2.10, 1.58) if giant else Vector2(1.26, 0.96)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = GROUND_MARK
	shader_material.set_shader_parameter("ink", Color("#0d0b10"))
	if crowd:
		set_crowd_motion(shader_material)
	mark.material = shader_material
	return mark


static func set_crowd_motion(shader_material: ShaderMaterial) -> void:
	shader_material.set_shader_parameter("crowd", true)
	shader_material.set_shader_parameter("walk_time", WALK_TIME)
	shader_material.set_shader_parameter("leg_time", LEG_TIME)
	shader_material.set_shader_parameter("walk_distance", WALK_DISTANCE)


static func figure(node: Node) -> MeshInstance3D:
	return node.find_child("Figure", true, false) as MeshInstance3D


static func skeleton(node: Node) -> Skeleton3D:
	return node.find_child("Skeleton3D", true, false) as Skeleton3D


static func configure_loops(player: AnimationPlayer, unit_spec: Dictionary) -> void:
	for name: String in unit_spec.clips:
		var clip := player.get_animation(name)
		clip.loop_mode = Animation.LOOP_LINEAR if unit_spec.clips[name].loop else Animation.LOOP_NONE
