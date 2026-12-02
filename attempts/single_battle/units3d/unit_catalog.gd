extends RefCounted
## Kind-based assets for the unit batch.

const Art := preload("unit_art.gd")
const KINDS: Array[StringName] = [
	&"zombie", &"stitched_giant", &"shadow_assassin", &"lich", &"shieldman", &"archer", &"cavalry", &"pikeman",
]
const ZOMBIE_VARIANTS: Array[StringName] = [&"zombie", &"zombie_stocky", &"zombie_hunched"]
const ASSET_DIR := "res://attempts/single_battle/units3d/models/"
const GUARD_RIM := Color("#e7bb76")
const UNDEAD_RIM := Color("#55dac1")


static func scene(kind: StringName) -> PackedScene:
	if kind == &"zombie" or kind == &"stitched_giant":
		return Art.scene(kind == &"stitched_giant")
	return load(ASSET_DIR + String(kind) + ".scn") as PackedScene if kind in KINDS or kind in ZOMBIE_VARIANTS else null


static func spec(kind: StringName) -> Dictionary:
	if kind == &"zombie" or kind == &"stitched_giant":
		return Art.spec(kind == &"stitched_giant")
	if kind not in KINDS and kind not in ZOMBIE_VARIANTS:
		return {}
	var data := load(ASSET_DIR + String(kind) + ".json") as JSON
	return data.data


static func action(kind: StringName) -> StringName:
	match kind:
		&"archer": return &"shoot"
		&"lich": return &"cast"
	return Art.ATTACK


static func rim_color(kind: StringName) -> Color:
	return GUARD_RIM if kind in [&"shieldman", &"archer", &"cavalry", &"pikeman"] else UNDEAD_RIM


static func shadow_size(kind: StringName) -> Vector2:
	match kind:
		&"stitched_giant": return Vector2(2.10, 1.58)
		&"cavalry": return Vector2(1.57, 2.37)
		&"lich": return Vector2(1.13, 0.86)
		&"shadow_assassin": return Vector2(1.08, 0.93)
	return Vector2(1.26, 0.96)


static func spawn_clip(kind: StringName, variant: int = 0) -> StringName:
	if kind == &"zombie" and variant in [1, 2]:
		return &"spawn_1" if variant == 1 else &"spawn_2"
	return &"spawn"
