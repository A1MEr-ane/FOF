extends SceneTree

const Data := preload("../data/catalog.gd")
const Campaign := preload("../run/campaign.gd")
const Bot := preload("player.gd")


func _initialize() -> void:
	var options := {}
	for arg: String in OS.get_cmdline_user_args():
		var pair := arg.split("=", true, 1)
		if pair.size() == 2:
			options[pair[0].trim_prefix("--")] = pair[1]
	var style: String = options.get("bot", "greedy")
	var filter: String = options.get("unit", "")
	if style.begins_with("solo_"):
		filter = style.trim_prefix("solo_")
		style = "greedy"
	if style not in ["random", "greedy"] and not Bot.PATHS.has(style):
		fail("unknown bot")
		return
	if not filter.is_empty() and (not Data.UNITS.has(filter) or Data.UNITS[filter].cost <= 0):
		fail("unknown player unit")
		return
	if not options.has("seeds"):
		var seed_value := int(options.get("seed", 1))
		var result := play(style, seed_value, filter)
		if result.has("error"):
			fail(result.error)
			return
		print("AUTOBATTLER " + JSON.stringify(result))
		quit()
		return
	var seeds: PackedStringArray = options.seeds.split("-", false)
	if seeds.size() != 2 or not seeds[0].is_valid_int() or not seeds[1].is_valid_int() or int(seeds[1]) < int(seeds[0]):
		fail("expected --seeds=start-end")
		return
	var results: Array[Dictionary] = []
	for seed_value in range(int(seeds[0]), int(seeds[1]) + 1):
		var result := play(style, seed_value, filter)
		if result.has("error"):
			fail(result.error)
			return
		results.append(result)
	var summary := summarize(results)
	summary["bot"] = options.get("bot", style)
	summary["unit"] = filter
	print("AUTOBATTLER_BATCH " + JSON.stringify(summary))
	quit()


func fail(message: String) -> void:
	printerr("AUTOBATTLER_ERROR " + message)
	quit(1)


func play(style: String, seed_value: int, filter: String) -> Dictionary:
	return Bot.new(style, seed_value).play(Campaign.new(seed_value, filter))


static func tally(stats: Dictionary, key: String, won: bool) -> void:
	if not stats.has(key):
		stats[key] = {"runs": 0, "wins": 0, "win_rate": 0.0}
	stats[key].runs += 1
	stats[key].wins += int(won)
	stats[key].win_rate = float(stats[key].wins) / int(stats[key].runs)


static func median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	values.sort()
	var left := (values.size() - 1) >> 1
	var right := values.size() >> 1
	return (values[left] + values[right]) * 0.5


static func summarize(results: Array[Dictionary]) -> Dictionary:
	var won := 0
	var lives_lost := 0
	var fights := 0
	var total_seconds := 0.0
	var dawn := 0
	var chains := []
	var late_chains := []
	var unit_stats := {}
	var boon_stats := {}
	var rounds := []
	var late_rounds: Array = Data.RULES.goals.late_rounds
	for _round in Data.ENEMIES:
		rounds.append({"reached": 0, "passed": 0})
	for result in results:
		won += int(result.won)
		lives_lost += int(Data.RUN.lives) - int(result.lives)
		chains.append(result.longest_chain)
		for kind: String in result.units:
			tally(unit_stats, kind, result.won)
		for boon: String in result.boons:
			tally(boon_stats, boon, result.won)
		var reached := {}
		var late := -1
		for battle: Dictionary in result.history:
			fights += 1
			total_seconds += battle.seconds
			dawn += int(battle.dawn)
			var row: Dictionary = rounds[battle.round - 1]
			if not reached.has(battle.round):
				row.reached += 1
				reached[battle.round] = true
			row.passed += int(battle.outcome == "win")
			if int(battle.round) >= int(late_rounds.front()) and int(battle.round) <= int(late_rounds.back()):
				late = maxi(late, battle.longest_chain)
		if late >= 0:
			late_chains.append(late)
	for kind: String in Data.UNITS:
		if Data.UNITS[kind].cost > 0 and not unit_stats.has(kind):
			unit_stats[kind] = {"runs": 0, "wins": 0, "win_rate": null}
	for boon: String in Data.BOONS:
		if not boon_stats.has(boon):
			boon_stats[boon] = {"runs": 0, "wins": 0, "win_rate": null}
	for row: Dictionary in rounds:
		row["pass_rate"] = float(row.passed) / results.size()
		row["pass_rate_if_reached"] = float(row.passed) / int(row.reached) if row.reached else null
	return {"runs": results.size(), "wins": won, "clear_rate": float(won) / results.size(),
		"rounds": rounds, "lives_lost": lives_lost, "mean_lives_lost": float(lives_lost) / results.size(),
		"battles": fights, "mean_battle_seconds": total_seconds / fights,
		"median_longest_chain": median(chains), "late_median_longest_chain": median(late_chains),
		"late_runs": late_chains.size(), "dawn_rate": float(dawn) / fights, "units": unit_stats, "boons": boon_stats}
