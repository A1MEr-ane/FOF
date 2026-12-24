extends RefCounted

const Data := preload("../data/catalog.gd")
const Fighter := preload("fighter.gd")

const HOOKS := {
	"on_battle_start": {"shield_wall": &"shield_wall", "vanguard": &"vanguard"},
	"on_hit": {"grave_arrow": &"grave_arrow"},
	"on_kill": {"big_blast": &"big_blast", "beheading": &"beheading", "soul_eater": &"soul_eater"},
	"on_death": {"corpse_blast": &"corpse_blast", "chain_blast": &"chain_blast", "seam_burst": &"seam_burst",
		"raise": &"raise_dead", "rise_again": &"rise_again", "dirge": &"dirge", "wildfire": &"wildfire"}
}

var active := {}
var handlers := {}


func _init(levels: Dictionary) -> void:
	for key: String in levels:
		active[key] = Data.value(key, levels[key])
	for event: String in HOOKS:
		for key: String in HOOKS[event]:
			if active.has(key):
				if not handlers.has(event):
					handlers[event] = []
				handlers[event].append([HOOKS[event][key], active[key]])


func dispatch(sim, event: String, payload: Dictionary) -> void:
	for handler: Array in handlers.get(event, []):
		call(handler[0], sim, payload, handler[1])


func shield_wall(sim, event: Dictionary, strength: float) -> void:
	var cells := {}
	for squad: Dictionary in event.squads:
		if squad.kind == "shield":
			cells[squad.cell] = squad.id
	var reduction := {}
	for cell: Vector2i in cells:
		var neighbors := 0
		for direction: int in [-1, 1]:
			var next := cell + Vector2i(direction, 0)
			while cells.has(next):
				neighbors += 1
				next.x += direction
		reduction[cells[cell]] = minf(neighbors * strength, Data.BOONS.shield_wall.cap)
	for unit: Fighter in sim.units:
		if unit.side == 0:
			unit.damage_reduction = reduction.get(unit.squad, 0.0)


func vanguard(sim, event: Dictionary, strength: float) -> void:
	var rows := int(Data.BOONS.vanguard.rows)
	var by_squad := {}
	for squad: Dictionary in event.squads:
		by_squad[squad.id] = squad.cell.y
	for unit: Fighter in sim.units:
		if unit.side != 0:
			continue
		var row: int = by_squad[unit.squad]
		if row < rows:
			unit.max_hp *= 1.0 + strength
			unit.hp = unit.max_hp
		if row >= int(Data.BOARD.rows) - rows:
			unit.attack *= 1.0 + strength


func grave_arrow(sim, event: Dictionary, strength: float) -> void:
	var source: Fighter = event.source
	var target: Fighter = event.target
	if event.cause == "attack" and source.side == 0 and source.kind in ["archer", "lich"]:
		sim.add_burn(target, int(strength), source.id)


func big_blast(sim, event: Dictionary, strength: float) -> void:
	if event.target.side == 1 and event.source != null and event.source.side == 0 and event.chain >= 0:
		sim.blast_bonus += strength


func beheading(sim, event: Dictionary, strength: float) -> void:
	var source: Fighter = event.source
	if event.cause == "attack" and source.side == 0 and source.kind == "assassin" and source.hp > 0:
		sim.leap(source, false, strength)


func soul_eater(sim, event: Dictionary, strength: float) -> void:
	if event.target.side == 1 and event.source.side == 0:
		sim.attack_bonus += strength


func corpse_blast(sim, event: Dictionary, strength: float) -> void:
	var unit: Fighter = event.target
	if unit.side == 0:
		sim.queue_corpse(unit, unit.id, unit.max_hp * strength, event.chain)


func chain_blast(sim, event: Dictionary, strength: float) -> void:
	var unit: Fighter = event.target
	if unit.side == 1 and event.chain >= 0 and event.source.side == 0:
		sim.queue_corpse(unit, event.source.id, unit.max_hp * strength, event.chain)


func seam_burst(sim, event: Dictionary, strength: float) -> void:
	var unit: Fighter = event.target
	if unit.side != 0 or unit.kind != "giant":
		return
	for index in int(strength):
		sim.raise_zombie(unit, unit.pos + Data.formation(index, int(strength)), unit.squad)


func raise_dead(sim, event: Dictionary, strength: float) -> void:
	var unit: Fighter = event.target
	if unit.side == 1 and sim.rng.randf() < strength:
		# Dawn deaths still raise. Give their damage to the casualty pool.
		var squad: int = event.source.squad if event.source != null else sim.RAISED_SQUAD
		sim.raise_zombie(unit, unit.pos, squad)


func rise_again(sim, event: Dictionary, strength: float) -> void:
	var unit: Fighter = event.target
	if unit.side == 0 and unit.kind == "zombie" and not unit.revived and sim.rng.randf() < strength:
		unit.revived = true
		unit.hp = unit.max_hp * float(Data.BOONS.rise_again.health)
		unit.death_tick = -1
		unit.cooldown = unit.interval
		unit.impulse = Vector2.ZERO
		sim.emit_visual("revive", {"id": unit.id, "pos": unit.pos})


func dirge(sim, event: Dictionary, strength: float) -> void:
	if event.target.side == 0:
		sim.haste += strength


func wildfire(sim, event: Dictionary, strength: float) -> void:
	var unit: Fighter = event.target
	if unit.side != 1 or unit.burn <= 0:
		return
	var candidates: Array = []
	for target: Fighter in sim.armies[1]:
		if target.hp > 0:
			candidates.append([unit.pos.distance_squared_to(target.pos), target.id])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for index in mini(int(strength), candidates.size()):
		sim.add_burn(sim.units[candidates[index][1]], unit.burn, unit.burn_owner)
