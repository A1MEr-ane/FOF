extends RefCounted

const Data := preload("../data/catalog.gd")
const Campaign := preload("../run/campaign.gd")

const PATHS := {"build_blast": ["爆", "招"], "build_fire": ["火"], "build_blade": ["刃"]}
const PRIORITIES := {
	"build_blast": {"corpse_blast": 12, "chain_blast": 11, "raise": 9, "big_blast": 8, "horde": 7,
		"seam_burst": 6, "rise_again": 5, "dirge": 4},
	"build_fire": {"grave_arrow": 12, "wildfire": 10, "flashpoint": 9, "soul_eater": 3},
	"build_blade": {"beheading": 12, "soul_eater": 10, "reaper": 9, "dirge": 3}
}
const AFFINITY := {
	"build_blast": {"zombie": 5.0, "giant": 2.4, "shield": 1.3},
	"build_fire": {"archer": 5.0, "lich": 4.4, "shield": 2.6, "giant": 2.1},
	"build_blade": {"assassin": 5.0, "shield": 2.3, "zombie": 1.6}
}

var style: String
var rng := RandomNumberGenerator.new()


func _init(bot_name: String, seed_value: int) -> void:
	style = bot_name
	rng.seed = seed_value ^ 0x6B82C92D


func pick(game: Campaign) -> String:
	if not PATHS.has(style):
		return game.offers[rng.randi_range(0, game.offers.size() - 1)]
	var choice := best_offer(game)
	# Leave enough to field an army before spending on the build.
	if style in PRIORITIES and not PRIORITIES[style].has(choice) and game.fire >= 10:
		game.reroll()
		choice = best_offer(game)
	return choice


func best_offer(game: Campaign) -> String:
	var best := ""
	var score := -INF
	var priorities: Dictionary = PRIORITIES[style]
	for key: String in game.offers:
		var level := int(game.levels.get(key, 0))
		var value := float(priorities.get(key, 0))
		if level >= int(Data.RUN.boon_cap):
			value -= 20.0
		if key in ["chain_blast", "big_blast"] and not game.levels.has("corpse_blast"):
			value *= 0.55
		if key in ["wildfire", "flashpoint"] and not game.levels.has("grave_arrow"):
			value *= 0.55
		value += rng.randf()
		if value > score:
			score = value
			best = key
	return best


func affinity(kind: String) -> float:
	var values: Dictionary = AFFINITY.get(style, {})
	return values.get(kind, 0.0)


func buy_score(game: Campaign, kind: String) -> float:
	var copies := 0
	for squad: Dictionary in game.roster:
		if squad.kind == kind and squad.stars == 1:
			copies += 1
	return float(copies) * 2.4 + affinity(kind) + rng.randf()


func formation_score(squad: Dictionary) -> float:
	return float(squad.stars - 1) * 8.0 + affinity(squad.kind) + 0.2 * float(Data.UNITS[squad.kind].cost)


func prepare(game: Campaign) -> void:
	var refreshes := 0
	while game.fire >= int(Data.RUN.shop_cost):
		arrange(game)
		if game.vacant_bench().x < 0 and not release_bench(game):
			break
		var best_slot := -1
		var best_score := -INF
		for slot in game.shop.size():
			if game.can_buy(slot):
				var score := rng.randf() if style == "random" else buy_score(game, game.shop[slot])
				if score > best_score:
					best_score = score
					best_slot = slot
		if best_slot >= 0:
			game.buy(best_slot)
		elif refreshes < 3 and game.fire > int(Data.RUN.shop_cost):
			game.refresh()
			refreshes += 1
		else:
			break
	arrange(game)


func release_bench(game: Campaign) -> bool:
	if style == "random":
		return false
	var weakest: Dictionary = {}
	var lowest := INF
	for squad: Dictionary in game.roster:
		if squad.cell.y >= 0:
			continue
		var importance := formation_score(squad)
		for other: Dictionary in game.roster:
			if other.id != squad.id and other.kind == squad.kind and other.stars == squad.stars:
				importance += 3.5
		if importance < lowest:
			lowest = importance
			weakest = squad
	# Only liquidate a card when it immediately unlocks a useful offer.
	for kind: String in game.shop:
		if kind == "" or kind == weakest.kind or game.fire + game.sell_value(weakest) < int(Data.UNITS[kind].cost):
			continue
		if game.merges_on_buy(kind) or affinity(kind) > lowest:
			return game.sell(weakest.id)
	return false


func arrange(game: Campaign) -> void:
	var ranked := game.roster.duplicate()
	if style == "random":
		for index in range(ranked.size() - 1, 0, -1):
			var other := rng.randi_range(0, index)
			var swapped: Dictionary = ranked[other]
			ranked[other] = ranked[index]
			ranked[index] = swapped
	else:
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var a_score := formation_score(a)
			var b_score := formation_score(b)
			return a_score > b_score if a_score != b_score else a.id < b.id)
	ranked.resize(mini(game.cap(), ranked.size()))
	var used := {}
	var columns := centered_columns(game)
	for squad: Dictionary in ranked:
		var cell: Vector2i
		if style == "random":
			cell = Vector2i(rng.randi_range(0, int(Data.BOARD.columns) - 1), rng.randi_range(0, int(Data.BOARD.rows) - 1))
			while used.has(cell):
				cell = Vector2i(rng.randi_range(0, int(Data.BOARD.columns) - 1), rng.randi_range(0, int(Data.BOARD.rows) - 1))
		else:
			var ranged: bool = Data.UNITS[squad.kind].get("ranged", false)
			var row := int(Data.BOARD.rows) - 1 if ranged else 0
			for column: int in columns:
				cell = Vector2i(column, row)
				if not used.has(cell):
					break
		used[cell] = true
		var occupant := game.unit_at(cell)
		if not game.can_move(squad.id, cell) and occupant.is_empty():
			# Move an unwanted field squad to the wanted squad's bench slot first.
			for deployed: Dictionary in game.deployed():
				if deployed not in ranked:
					game.move(squad.id, deployed.cell)
					break
		game.move(squad.id, cell)


func centered_columns(game: Campaign) -> Array[int]:
	var sum := 0.0
	for squad: Dictionary in game.enemy:
		sum += squad.cell.x
	var center := sum / game.enemy.size()
	var columns: Array[int] = []
	for column in int(Data.BOARD.columns):
		columns.append(column)
	columns.sort_custom(func(a: int, b: int) -> bool: return absf(a - center) < absf(b - center))
	return columns


func play(game: Campaign) -> Dictionary:
	while game.phase != Campaign.END:
		if game.phase == Campaign.PICK:
			game.choose(pick(game))
		prepare(game)
		if not game.start():
			return {"error": "bot could not deploy", "seed": game.seed_value}
		while game.phase == Campaign.FIGHT:
			game.advance(90)
		game.settle()
	return {"seed": game.seed_value, "won": game.won, "lives": game.lives,
		"history": game.history, "longest_chain": game.longest_chain, "max_hit": game.max_hit,
		"units": game.used_units.keys(), "boons": game.levels, "damage": game.ranking()}
