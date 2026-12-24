extends RefCounted

const Data := preload("../data/catalog.gd")
const Battle := preload("../sim/battle.gd")

const PICK := "pick"
const PREP := "prep"
const FIGHT := "fight"
const AFTER := "after"
const END := "end"

var seed_value: int
var round_index := 0
var lives := int(Data.RUN.lives)
var fire := int(Data.RUN.fire)
var phase := PICK
var roster: Array[Dictionary] = []
var shop: Array[String] = []
var offers: Array[String] = []
var levels := {}
var enemy: Array[Dictionary] = []
var attack_bonus := 0.0
var blast_bonus := 0.0
var longest_chain := 0
var max_hit := 0.0
var history: Array[Dictionary] = []
var records := {}
var used_units := {}
var battle: Battle
var battle_seed: int
var filter := ""
var won := false
var next_id := 1
var offer_rng := RandomNumberGenerator.new()
var shop_rng := RandomNumberGenerator.new()
var layout_rng := RandomNumberGenerator.new()
var fight_rng := RandomNumberGenerator.new()


func _init(initial_seed: int, unit_filter := "") -> void:
	seed_value = initial_seed
	filter = unit_filter
	layout_rng.seed = seed_value
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.seed = seed_value
	offer_rng.seed = seed_rng.randi()
	shop_rng.seed = seed_rng.randi()
	fight_rng.seed = seed_rng.randi()
	new_round()
	make_offers()


func new_round() -> void:
	var stage: Dictionary = Data.ENEMIES[round_index]
	var versions: Array = stage.versions
	var version: Array = versions[layout_rng.randi_range(0, versions.size() - 1)]
	var flip := layout_rng.randi_range(0, 1) == 1
	enemy.clear()
	for index in version.size():
		var spec: Array = version[index]
		var x := int(spec[1])
		if flip:
			x = int(Data.BOARD.columns) - 1 - x
		var squad := Data.squad(-index - 1, spec[0], int(spec[3]), Vector2i(x, int(spec[2])))
		squad["hp_scale"] = stage.get("hp_scale", 1.0)
		squad["attack_scale"] = stage.get("attack_scale", 1.0)
		enemy.append(squad)
	fill_shop()


func available_units() -> Array[String]:
	var kinds: Array[String] = []
	for kind: String in Data.UNITS:
		if int(Data.UNITS[kind].cost) > 0 and (filter.is_empty() or filter == kind):
			kinds.append(kind)
	return kinds


func fill_shop() -> void:
	var kinds := available_units()
	var odds := PackedFloat32Array()
	var owned := {}
	for squad: Dictionary in roster:
		owned[squad.kind] = true
	for kind: String in kinds:
		odds.append(Data.RUN.owned_weight if owned.has(kind) else 1.0)
	shop.clear()
	for _slot in int(Data.RUN.shop_size):
		shop.append(kinds[shop_rng.rand_weighted(odds)])


func make_offers() -> void:
	offers.clear()
	var choices: Array = Data.BOONS.keys()
	var related: Array[String] = []
	for key: String in choices:
		for owned: String in levels:
			var paths: Array = Data.BOONS[key].paths
			if paths.any(func(path: String) -> bool: return path in Data.BOONS[owned].paths):
				related.append(key)
				break
	var pool: Array = related if not related.is_empty() else choices
	var anchor: String = pool[offer_rng.randi_range(0, pool.size() - 1)]
	choices.erase(anchor)
	for _slot in int(Data.RUN.boon_options) - 1:
		offers.append(choices.pop_at(offer_rng.randi_range(0, choices.size() - 1)))
	offers.insert(offer_rng.randi_range(0, offers.size()), anchor)


func reroll() -> bool:
	if phase != PICK or fire < int(Data.RUN.boon_cost):
		return false
	fire -= int(Data.RUN.boon_cost)
	make_offers()
	return true


func choose(key: String) -> bool:
	if phase != PICK or key not in offers:
		return false
	levels[key] = mini(int(levels.get(key, 0)) + 1, int(Data.RUN.boon_cap))
	offers.clear()
	phase = PREP
	return true


func refresh() -> bool:
	if phase != PREP or fire < int(Data.RUN.shop_cost):
		return false
	fire -= int(Data.RUN.shop_cost)
	fill_shop()
	return true


func cap() -> int:
	return int(Data.BOARD.caps[round_index])


func deployed() -> Array[Dictionary]:
	return roster.filter(func(squad: Dictionary) -> bool: return squad.cell.y >= 0)


func unit_at(cell: Vector2i) -> Dictionary:
	for squad: Dictionary in roster:
		if squad.cell == cell:
			return squad
	return {}


func by_id(id: int) -> Dictionary:
	for squad: Dictionary in roster:
		if squad.id == id:
			return squad
	return {}


func vacant_bench() -> Vector2i:
	for index in int(Data.BOARD.bench):
		var cell := Vector2i(index, -1)
		if unit_at(cell).is_empty():
			return cell
	return Vector2i(-1, -1)


func merges_on_buy(kind: String) -> bool:
	var matching := 0
	for squad: Dictionary in roster:
		if squad.kind == kind and squad.stars == 1:
			matching += 1
	return matching + 1 >= int(Data.RUN.merge)


func can_buy(slot: int) -> bool:
	if phase != PREP or slot < 0 or slot >= shop.size() or shop[slot].is_empty():
		return false
	return fire >= int(Data.UNITS[shop[slot]].cost) and vacant_bench().x >= 0


func buy(slot: int) -> bool:
	if not can_buy(slot):
		return false
	var kind := shop[slot]
	fire -= int(Data.UNITS[kind].cost)
	roster.append(Data.squad(next_id, kind, 1, vacant_bench()))
	next_id += 1
	shop[slot] = ""
	merge(kind)
	return true


func merge(kind: String) -> void:
	var needed := int(Data.RUN.merge)
	for star in range(1, int(Data.RUN.max_stars)):
		while true:
			var matches: Array[Dictionary] = []
			for squad: Dictionary in roster:
				if squad.kind == kind and squad.stars == star:
					matches.append(squad)
			if matches.size() < needed:
				break
			matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var a_board: bool = a.cell.y >= 0
				var b_board: bool = b.cell.y >= 0
				return a_board if a_board != b_board else a.id < b.id)
			var survivor := matches[0]
			survivor.stars = star + 1
			for index in range(1, needed):
				roster.erase(matches[index])


func valid_cell(cell: Vector2i) -> bool:
	if cell.y == -1:
		return cell.x >= 0 and cell.x < int(Data.BOARD.bench)
	return cell.x >= 0 and cell.x < int(Data.BOARD.columns) and cell.y >= 0 and cell.y < int(Data.BOARD.rows)


func can_move(id: int, cell: Vector2i) -> bool:
	if phase != PREP or not valid_cell(cell):
		return false
	var source := by_id(id)
	if source.is_empty():
		return false
	return source.cell.y >= 0 or cell.y < 0 or not unit_at(cell).is_empty() or deployed().size() < cap()


func move(id: int, cell: Vector2i) -> bool:
	if not can_move(id, cell):
		return false
	var source := by_id(id)
	var destination := unit_at(cell)
	if not destination.is_empty():
		destination.cell = source.cell
	source.cell = cell
	return true


func sell_value(squad: Dictionary) -> int:
	return int(Data.UNITS[squad.kind].cost) * int(Data.RUN.sell[squad.stars - 1])


func sell(id: int) -> bool:
	if phase != PREP:
		return false
	var squad := by_id(id)
	if squad.is_empty():
		return false
	fire += sell_value(squad)
	roster.erase(squad)
	return true


func start(watch := false) -> bool:
	var player := deployed()
	if phase != PREP or player.is_empty():
		return false
	for squad: Dictionary in player:
		remember(squad)
		used_units[squad.kind] = true
	battle_seed = fight_rng.randi()
	battle = Battle.new(player, enemy, levels, battle_seed, attack_bonus, blast_bonus, watch)
	phase = FIGHT
	return true


func remember(squad: Dictionary) -> void:
	var id: int = squad.id
	if not records.has(id):
		records[id] = {"id": id, "kind": squad.kind, "stars": squad.stars, "damage": 0.0}
	else:
		records[id].stars = maxi(records[id].stars, squad.stars)


func advance(steps := 1) -> void:
	if phase == FIGHT:
		battle.advance(steps)
		if battle.outcome != "":
			phase = AFTER


func settle() -> bool:
	if phase != AFTER:
		return false
	var result := battle.result()
	result["round"] = round_index + 1
	history.append(result)
	attack_bonus = battle.attack_bonus
	blast_bonus = battle.blast_bonus
	longest_chain = maxi(longest_chain, battle.longest_chain)
	max_hit = maxf(max_hit, battle.max_hit)
	for id: int in battle.damage_by_squad:
		if not records.has(id):
			remember(Data.squad(id, "zombie", 1, Vector2i.ZERO))
		records[id].damage += battle.damage_by_squad[id]
	battle = null
	if result.outcome == "win":
		fire += int(Data.RUN.win_base) + round_index + 1
		if round_index == Data.ENEMIES.size() - 1:
			won = true
			phase = END
		else:
			round_index += 1
			new_round()
			make_offers()
			phase = PICK
	else:
		lives -= 1
		fire += int(Data.RUN.loss_fire)
		phase = END if lives <= 0 else PREP
	return true


func ranking() -> Array:
	var result := records.values()
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.damage > b.damage if a.damage != b.damage else a.id < b.id)
	return result
