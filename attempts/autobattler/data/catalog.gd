extends RefCounted

const UNITS := preload("units.json").data
const BOONS := preload("boons.json").data
const RULES := preload("rules.json").data
const ENEMIES := preload("enemies.json").data
const BOARD := RULES.board
const RUN := RULES.run
const BATTLE := RULES.battle
const STEP := 1.0 / float(BATTLE.hz)


static func value(key: String, level: int) -> float:
	var spec: Dictionary = BOONS[key]
	return float(spec.base) + (level - 1) * float(spec.growth) if level > 0 else 0.0


static func center(cell: Vector2i, side: int) -> Vector2:
	var x := (cell.x - (float(BOARD.columns) - 1.0) * 0.5) * float(BOARD.cell)
	var z := (cell.y + (float(BOARD.gap) + 1.0) * 0.5) * float(BOARD.cell)
	return Vector2(x, z if side == 0 else -z)


static func formation(index: int, count: int) -> Vector2:
	var columns := ceili(sqrt(count))
	var rows := ceili(float(count) / columns)
	var row := index / columns
	var row_size := mini(columns, count - row * columns)
	return Vector2(index % columns - (row_size - 1) * 0.5,
		row - (rows - 1) * 0.5) * float(BOARD.formation_spacing)


static func squad(id: int, kind: String, stars: int, cell: Vector2i) -> Dictionary:
	return {"id": id, "kind": kind, "stars": stars, "cell": cell}
