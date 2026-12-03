extends RefCounted

const SETTINGS := preload("../view_params.json").data.death


static func delay_for(id: int) -> float:
	return fposmod(float(id) * 0.61803398875, 1.0) * float(SETTINGS.stagger_seconds)


static func landing_time(id: int) -> float:
	return float(SETTINGS.freeze_seconds) + delay_for(id) + float(SETTINGS.collapse_seconds)


static func fall_direction(unit, source = null) -> Vector3:
	var direction: Vector3 = unit.nav_pos - source.nav_pos if source != null else -unit.facing
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		direction = -unit.facing
		direction.y = 0.0
	if direction.length_squared() < 0.0001:
		direction = Vector3.BACK
	var turn := fposmod(float(unit.id) * 0.754877666, 1.0) - 0.5
	return direction.normalized().rotated(Vector3.UP, turn * (0.62 if source != null else 1.38))
