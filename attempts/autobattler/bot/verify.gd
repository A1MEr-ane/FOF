extends SceneTree

const Data := preload("../data/catalog.gd")
const CLI := preload("run.gd")
const Battle := preload("../sim/battle.gd")
const Campaign := preload("../run/campaign.gd")
const Fighter := preload("../sim/fighter.gd")
const View := preload("../view/main.gd")
const FONT := "res://attempts/single_battle/hud/t56-sans.ttf"

var failures := 0
var checks := 0


func _initialize() -> void:
	determinism()
	campaign()
	statistics()
	combat()
	perks()
	stress()
	glyphs()
	boon_wrapping()
	print("T139_TESTS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("T139_FAIL " + message)


func near(actual: float, expected: float) -> bool:
	return is_equal_approx(actual, expected)


func squad(id: int, kind: String, x: int, y: int, stars := 1) -> Dictionary:
	return Data.squad(id, kind, stars, Vector2i(x, y))


func scenario(watch := false) -> Battle:
	return Battle.new(
		[squad(1, "shield", 3, 0, 2), squad(2, "lich", 4, 2), squad(3, "zombie", 4, 0)],
		[squad(-1, "k_cavalry", 4, 0), squad(-2, "k_archer", 3, 2), squad(-3, "k_pike", 3, 1)],
		{"corpse_blast": 2, "chain_blast": 1, "raise": 1, "grave_arrow": 2}, 17, 0.0, 0.0, watch)


func fight_hash(sim: Battle) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	while sim.outcome.is_empty():
		sim.advance()
		digest.update(var_to_bytes([sim.state(), sim.events]))
	return digest.finish().hex_encode()


func determinism() -> void:
	var a := scenario(true)
	var b := scenario(true)
	var first := fight_hash(a)
	check(first == fight_hash(b), "same seed: each tick and event hash")
	var double_speed := scenario()
	while double_speed.outcome.is_empty():
		double_speed.advance(2)
	check(var_to_bytes(a.state()) == var_to_bytes(double_speed.state()), "1x vs 2x final state")
	print("T139_DETERMINISM sha256=%s ticks=%d" % [first, a.tick])


func stack(game: Campaign, kind: String, count: int) -> void:
	game.shop.assign([])
	for _index in count:
		game.shop.append(kind)


func ready_game() -> Campaign:
	var game := Campaign.new(72)
	game.choose(game.offers[0])
	return game


func campaign() -> void:
	var game := ready_game()
	stack(game, "zombie", 3)
	check(game.buy(0), "first purchase")
	var survivor := game.roster[0]
	check(game.move(survivor.id, Vector2i(3, 0)), "bench to board")
	check(game.buy(1) and game.merges_on_buy("zombie") and game.buy(2), "three copies across bench and board")
	check(game.roster.size() == 1 and survivor.stars == 2 and survivor.cell == Vector2i(3, 0), "merge keeps board slot")
	var money := game.fire
	check(game.sell(survivor.id) and game.fire == money + 6, "two star sell")
	game.fire = 100
	stack(game, "zombie", 9)
	for index in 9:
		game.buy(index)
	check(game.roster.size() == 1 and game.roster[0].stars == 3, "cascading merge")
	money = game.fire
	var sold: bool = game.sell(game.roster[0].id)
	check(sold and game.fire == money + 15, "three star sell")
	stack(game, "zombie", 1)
	game.buy(0)
	money = game.fire
	check(game.sell(game.roster[0].id) and game.fire == money + 3, "one star sells at cost")

	game = ready_game()
	game.fire = 100
	game.shop.assign(game.available_units())
	for slot in game.shop.size():
		game.buy(slot)
	stack(game, "zombie", 1)
	check(game.vacant_bench().x < 0 and not game.buy(0), "full bench blocks purchase")
	for index in game.cap():
		check(game.move(game.roster[index].id, Vector2i(index, 0)), "fill deployment")
	check(not game.move(game.roster[3].id, Vector2i(7, 0)), "deployment cap blocks empty tile")
	check(game.move(game.roster[3].id, Vector2i(0, 0)) and game.unit_at(Vector2i(3, -1)).kind == "zombie",
		"bench can swap into occupied spot at cap")
	var first := game.unit_at(Vector2i(0, 0))
	var second := game.unit_at(Vector2i(1, 0))
	check(game.move(first.id, second.cell) and game.unit_at(Vector2i(0, 0)) == second, "board swap")
	check(not game.move(first.id, Vector2i(-1, 4)) and first.cell == Vector2i(1, 0), "invalid drop preserves slot")
	var same_enemy := game.enemy.duplicate(true)
	var same_shop := game.shop.duplicate()
	var attempts := game.lives
	for index in attempts:
		money = game.fire
		force_result(game, false)
		check(game.lives == attempts - index - 1 and game.fire == money + int(Data.RUN.loss_fire), "loss costs life and grants fire")
		check(game.enemy == same_enemy and game.shop == same_shop and game.round_index == 0, "loss repeats original formation and shop")
	check(game.phase == Campaign.END and not game.won, "zero lives ends run")
	game = ready_game()
	game.fire = 100
	stack(game, "shield", 1)
	game.buy(0)
	game.move(game.roster[0].id, Vector2i(3, 0))
	for index in Data.ENEMIES.size():
		money = game.fire
		force_result(game, true)
		check(game.fire == money + int(Data.RUN.win_base) + index + 1, "win reward by round")
		if index < Data.ENEMIES.size() - 1:
			check(game.phase == Campaign.PICK and game.round_index == index + 1 and game.shop.size() == int(Data.RUN.shop_size), "new round gets options and free shop")
			check(game.offers.size() == int(Data.RUN.boon_options) and distinct(game.offers), "unique options")
			check(related(game), "related boon guaranteed")
			game.choose(game.offers[0])
	check(game.won and game.phase == Campaign.END and game.offers.is_empty(), "round 8 wins, no extra boon")
	game = Campaign.new(5)
	money = game.fire
	check(game.reroll() and game.fire == money - int(Data.RUN.boon_cost) and distinct(game.offers), "paid three-way reroll")
	var key := game.offers[0]
	game.levels[key] = int(Data.RUN.boon_cap)
	game.choose(key)
	check(game.levels[key] == int(Data.RUN.boon_cap), "boons never exceed cap")
	money = game.fire
	check(game.refresh() and game.fire == money - int(Data.RUN.shop_cost), "paid shop refresh")


func distinct(options: Array) -> bool:
	var unique := {}
	for key: String in options:
		unique[key] = true
	return unique.size() == options.size()


func related(game: Campaign) -> bool:
	for key: String in game.offers:
		for owned: String in game.levels:
			for path: String in Data.BOONS[key].paths:
				if path in Data.BOONS[owned].paths:
					return true
	return false


func force_result(game: Campaign, win: bool) -> void:
	check(game.start(), "start through normal API")
	for unit: Fighter in game.battle.armies[1 if win else 0]:
		unit.hp = 0
	game.advance()
	check(game.phase == Campaign.AFTER and game.settle(), "resolve and apply battle result")


func fixture(levels: Dictionary) -> Battle:
	return Battle.new([], [], levels, 139, 0, 0, true)


func find_event(sim: Battle, kind: String) -> bool:
	return sim.events.any(func(event: Dictionary) -> bool: return event.event == kind)


func statistics() -> void:
	var sample: Array[Dictionary] = [
		{"won": true, "lives": 2, "units": ["zombie"], "boons": {"corpse_blast": 1}, "longest_chain": 17,
			"history": [{"round": 7, "seconds": 17, "dawn": false, "longest_chain": 17, "outcome": "win"},
				{"round": 8, "seconds": 50, "dawn": true, "longest_chain": 11, "outcome": "win"}]},
		{"won": false, "lives": 0, "units": ["shield", "zombie"], "boons": {}, "longest_chain": 0,
			"history": [{"round": 3, "seconds": 12, "dawn": false, "longest_chain": 0, "outcome": "loss"}]}
	]
	var summary := CLI.summarize(sample)
	check(summary.lives_lost == 4 and near(summary.mean_lives_lost, 2), "life losses include retries and elimination")
	check(summary.late_runs == 1 and near(summary.late_median_longest_chain, 17), "late chain median counts rounds seven and eight")
	check(near(summary.clear_rate, 0.5) and near(summary.rounds[6].pass_rate, 0.5), "clear and stage rate denominators")
	check(near(summary.dawn_rate, 1.0 / 3.0) and near(summary.mean_battle_seconds, 79.0 / 3.0), "per battle duration and dawn rates")
	check(near(summary.units.zombie.win_rate, 0.5) and near(summary.boons.corpse_blast.win_rate, 1), "unit and boon stats conditioned on usage")


func combat() -> void:
	var sim := fixture({})
	var archer := sim.add_fighter("k_archer", 1, 1, -1, Vector2(0, -4))
	var shield := sim.add_fighter("shield", 1, 0, 1, Vector2.ZERO)
	archer.facing = Vector2.DOWN
	sim.attack(archer, shield, 4)
	check(near(shield.max_hp - shield.hp, archer.attack * 0.4), "shield blocks front arrows")
	archer.facing = Vector2.UP
	sim.attack(archer, shield, 4)
	check(near(shield.max_hp - shield.hp, archer.attack * 1.4), "rear arrow bypasses block")
	var cavalry := sim.add_fighter("k_cavalry", 1, 1, -2, Vector2(0, -1))
	var ally := sim.add_fighter("zombie", 1, 0, 2, Vector2(0.3, 0))
	shield.hp = shield.max_hp
	sim.attack(cavalry, shield, 1)
	check(near(shield.hp, shield.max_hp - cavalry.attack) and shield.impulse == Vector2.ZERO and ally.impulse == Vector2.ZERO, "shield stops charge and knockback")
	cavalry.charge_ready = true
	sim.attack(cavalry, ally, 1)
	check(ally.hp <= 0 and ally.impulse.length() > 0, "charge triples damage and scatters")
	var giant := sim.add_fighter("giant", 1, 0, 3, Vector2.ZERO)
	var pike := sim.add_fighter("k_pike", 1, 1, -3, Vector2(0, -1.5))
	sim.attack(pike, giant, 1.5)
	check(near(giant.max_hp - giant.hp, pike.attack * 2.0), "pikes counter giant")
	var nearby := sim.add_fighter("k_shield", 1, 1, -4, Vector2(0.45, -1.15))
	var behind := sim.add_fighter("k_shield", 1, 1, -5, Vector2(0, 1.0))
	sim.attack(giant, pike, 1.5)
	check(near(nearby.max_hp - nearby.hp, giant.attack) and behind.hp == behind.max_hp and pike.impulse.length() > 0, "giant sweeps and pushes forward")
	var lich := sim.add_fighter("lich", 1, 0, 4, Vector2(0, 5))
	sim.attack(lich, nearby, 6)
	check(pike.hp < pike.max_hp - giant.attack, "lich splashes the adjacent target")
	sim = fixture({})
	var assassin := sim.add_fighter("assassin", 1, 0, 1, Vector2(0, 4))
	var front := sim.add_fighter("k_shield", 1, 1, -1, Vector2(0, -2))
	var rear := sim.add_fighter("k_archer", 1, 1, -2, Vector2(0, -8))
	front.next_target = 1000
	rear.next_target = 1000
	sim.advance(roundi(float(assassin.spec.leap_delay) * Battle.HZ) - 1)
	check(not assassin.leap_done, "assassin waits before leap")
	sim.advance()
	check(assassin.leap_done and assassin.pos.distance_to(rear.pos) < assassin.pos.distance_to(front.pos) and rear.hp <= 0,
		"assassin leaps to rear and deals a double first strike")
	sim = fixture({})
	var p := sim.add_fighter("shield", 1, 0, 1, Vector2.ZERO)
	var e := sim.add_fighter("k_shield", 1, 1, -1, Vector2.ZERO)
	p.hp = 0.01
	e.hp = 0.01
	sim.tick = Battle.DAWN_TICK - 1
	sim.advance()
	check(sim.dawn and sim.outcome == "loss" and p.hp == 0 and e.hp == 0, "dawn hurts both armies, a tie loses")


func perks() -> void:
	var sim := fixture({"corpse_blast": 1, "chain_blast": 1, "big_blast": 1})
	var giant := sim.add_fighter("giant", 1, 0, 1, Vector2.ZERO)
	var friend := sim.add_fighter("shield", 1, 0, 2, Vector2(0, 0.4))
	var near_enemy := sim.add_fighter("k_shield", 1, 1, -1, Vector2(0.4, 0))
	var far_enemy := sim.add_fighter("k_pike", 1, 1, -2, Vector2(1.95, 0))
	near_enemy.next_target = 1000
	far_enemy.next_target = 1000
	friend.next_target = 1000
	sim.damage(null, giant, giant.hp, "fixture")
	sim.advance(Battle.BLAST_TICKS - 1)
	check(near_enemy.hp == near_enemy.max_hp and sim.pending == 1, "corpse blast delay")
	sim.advance()
	check(near_enemy.hp == 0 and friend.hp == friend.max_hp, "corpse_blast hurts enemies only")
	check(near(sim.blast_bonus, 0.01), "big_blast permanent damage")
	check(sim.longest_chain == 1 and sim.pending == 1, "chain_blast queues a corpse for later")
	sim.advance(Battle.BLAST_TICKS)
	check(far_enemy.hp < far_enemy.max_hp and sim.longest_chain == 2, "chain blast damages outlying foe")
	sim = Battle.new([squad(1, "zombie", 0, 0)], [], {"horde": 2}, 1)
	check(sim.units.size() == int(Data.UNITS.zombie.count[0]) + int(Data.value("horde", 2)), "horde adds soldiers to starting squads")
	sim = fixture({"seam_burst": 2})
	giant = sim.add_fighter("giant", 2, 0, 1, Vector2.ZERO)
	sim.damage(null, giant, giant.hp, "fixture")
	check(sim.units.size() == 9 and sim.units[8].kind == "zombie" and sim.units[8].stars == 1 and sim.units[8].side == 0, "seam_burst summons eight allied zombies")
	sim = fixture({"raise": 5, "rise_again": 5, "dirge": 2})
	var zombie := sim.add_fighter("zombie", 1, 0, 8, Vector2.ZERO)
	var enemy := sim.add_fighter("k_pike", 1, 1, -1, Vector2.RIGHT)
	sim.rng.seed = 0
	sim.damage(zombie, enemy, enemy.hp, "attack")
	check(sim.units.size() == 3 and sim.units[2].side == 0 and sim.units[2].kind == "zombie" and sim.units[2].squad == 8, "raise creates player zombie")
	sim.damage(enemy, zombie, zombie.hp, "attack")
	check(zombie.revived and near(zombie.hp, 30.0), "rise_again returns half HP")
	var haste_per_death := Data.value("dirge", 2)
	check(near(sim.haste, haste_per_death), "dirge scales attack speed")
	var before := sim.haste
	var cooldown := zombie.cooldown
	sim.update_fighter(zombie)
	check(near(cooldown - zombie.cooldown, Data.STEP * (1.0 + before)), "dirge changes cooldown progression")
	sim.damage(enemy, zombie, zombie.hp, "attack")
	check(zombie.hp == 0 and near(sim.haste, 2.0 * haste_per_death), "rise_again is once per fighter")
	var wildfire_level := 2 if Data.value("wildfire", 1) < 2 else 1
	sim = fixture({"grave_arrow": 2, "wildfire": wildfire_level, "flashpoint": 1})
	var archer := sim.add_fighter("archer", 1, 0, 1, Vector2.ZERO)
	enemy = sim.add_fighter("k_pike", 1, 1, -1, Vector2(0, -0.8))
	var adjacent := sim.add_fighter("k_shield", 1, 1, -2, Vector2(0.4, -0.8))
	var farther := sim.add_fighter("k_shield", 1, 1, -3, Vector2(0.7, -0.8))
	var outside := sim.add_fighter("k_shield", 1, 1, -4, Vector2(5, 5))
	sim.attack(archer, enemy, 0.8)
	check(enemy.burn == 2 and near(enemy.max_hp - enemy.hp, archer.attack * 0.5), "grave_arrow stacks on hit and point blank arrows halve damage")
	sim.tick = enemy.burn_next
	var hp := enemy.hp
	sim.update_burn(enemy)
	check(near(hp - enemy.hp, 2.0 * float(Data.BOONS.grave_arrow.damage)) and find_event(sim, "on_burn_tick"), "grave_arrow deals periodic damage")
	sim.damage(archer, enemy, enemy.hp, "attack")
	check(adjacent.burn == 4 and farther.burn == 4 and outside.burn == 0, "wildfire transfers all stacks including the lethal hit")
	sim.add_burn(adjacent, int(Data.value("flashpoint", 1)) - adjacent.burn, archer.id)
	check(adjacent.burn == 0 and sim.pending == 1, "flashpoint clears at threshold")
	sim.advance(Battle.BLAST_TICKS)
	check(adjacent.hp < adjacent.max_hp and farther.hp < farther.max_hp and outside.hp == outside.max_hp, "flashpoint actually deals area damage")
	sim = fixture({"beheading": 2, "reaper": 2, "soul_eater": 2})
	var assassin := sim.add_fighter("assassin", 1, 0, 1, Vector2.ZERO)
	enemy = sim.add_fighter("k_shield", 1, 1, -1, Vector2(0, 1))
	adjacent = sim.add_fighter("k_archer", 1, 1, -2, Vector2(6, 5))
	outside = sim.add_fighter("k_shield", 1, 1, -3, Vector2(0, 2))
	enemy.hp = enemy.max_hp * 0.15
	sim.damage(assassin, enemy, 1.0, "attack")
	check(enemy.hp == 0, "reaper executes below threshold")
	check(near(sim.attack_bonus, Data.value("soul_eater", 2)), "soul_eater adds persistent attack")
	check(assassin.target == adjacent.id and near(assassin.leap_bonus, Data.value("beheading", 2)) and assassin.pos.distance_to(adjacent.pos) < 1,
		"beheading jumps to weakest enemy and buffs next hit")
	sim = Battle.new([squad(1, "shield", 2, 0), squad(2, "shield", 3, 0), squad(3, "shield", 4, 0),
		squad(4, "shield", 6, 0), squad(5, "archer", 3, 3)], [],
		{"shield_wall": 5, "vanguard": 2}, 1, 0, 0, true)
	check(near(sim.units[0].damage_reduction, 0.6) and sim.units[15].damage_reduction == 0,
		"shield_wall scales contiguous same-row squads and caps at 60 percent")
	check(near(sim.units[0].max_hp, 130.0 * 1.45) and near(sim.units[20].attack, 12.0 * 1.45), "vanguard buffs front HP and back attack")
	hp = sim.units[0].hp
	sim.damage(null, sim.units[0], 10.0, "fixture")
	check(near(hp - sim.units[0].hp, 4.0), "shield_wall actually reduces damage")


func stress() -> void:
	var sim := fixture({"corpse_blast": 5, "chain_blast": 5})
	var size := int(Data.BATTLE.stress_units)
	var trigger := sim.add_fighter("giant", 1, 0, 1, Vector2(-2, 0))
	for index in range(1, size):
		var unit := sim.add_fighter("k_shield", 1, 1, -1, Vector2((index % 20) * 0.18 - 1.8, floorf(index / 20.0) * 0.17))
		unit.hp = 1
		unit.next_target = 1000
	sim.damage(null, trigger, trigger.hp, "fixture")
	var corpses := {}
	var waves := {}
	var slowest := 0
	var finish := 120
	while sim.outcome.is_empty() and sim.tick < finish:
		var start := Time.get_ticks_usec()
		sim.advance()
		slowest = maxi(slowest, Time.get_ticks_usec() - start)
		for item: Dictionary in sim.events:
			if item.event == "explode":
				check(not corpses.has(item.corpse), "corpse exploded once")
				corpses[item.corpse] = true
				waves[item.tick] = true
	check(corpses.size() == size and sim.longest_chain == size and sim.pending == 0, "all 200 queued explosions drained")
	check(waves.size() > 1 and sim.tick < finish, "stress chain propagates across ticks")
	check(slowest < int(Data.BATTLE.max_step_us), "stress step under time limit")
	print("T139_CHAIN corpses=%d waves=%d max_step_us=%d limit_us=%d" %
		[corpses.size(), waves.size(), slowest, Data.BATTLE.max_step_us])


func glyphs() -> void:
	var font_file := FontFile.new()
	font_file.data = FileAccess.get_file_as_bytes(FONT)
	var sources := ["view/main.gd", "data/units.json", "data/boons.json", "data/enemies.json"]
	var expression := RegEx.create_from_string("[\\p{Han}◆◇×→•‰]")
	var missing := {}
	var checked := {}
	for file: String in sources:
		var content := FileAccess.get_file_as_string("res://attempts/autobattler/".path_join(file))
		for match: RegExMatch in expression.search_all(content):
			var glyph := match.get_string()
			checked[glyph] = true
			if not font_file.has_char(glyph.unicode_at(0)):
				missing[glyph] = true
	check(missing.is_empty() and not checked.is_empty(), "font glyphs missing: " + "".join(missing.keys()))
	print("T139_FONT checked=%d missing=%s" % [checked.size(), "".join(missing.keys())])

func boon_wrapping() -> void:
	var view := View.new()
	view.game = Campaign.new(1)
	view.game.attack_bonus = 3.25
	view.game.blast_bonus = 4.10
	var font_file := FontFile.new()
	font_file.data = FileAccess.get_file_as_bytes(FONT)
	var maximum_lines := 0
	var measured := 0
	for key: String in Data.BOONS:
		for level in range(1, int(Data.RUN.boon_cap) + 1):
			var paragraph := TextParagraph.new()
			paragraph.width = View.BOON_NOTE.size.x
			paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
			paragraph.add_string(view.boon_note(key, level, level - 1), font_file, View.BOON_FONT_SIZE)
			maximum_lines = maxi(maximum_lines, paragraph.get_line_count())
			for index in paragraph.get_line_count():
				check(paragraph.get_line_size(index).x <= View.BOON_NOTE.size.x + 0.01,
					"boon note width: %s Lv.%d line %d" % [key, level, index])
			check(paragraph.get_size().y <= View.BOON_NOTE.size.y, "boon note height: %s Lv.%d" % [key, level])
			var upgrade := view.boon_upgrade(key, level - 1, level)
			var width := font_file.get_string_size(upgrade, HORIZONTAL_ALIGNMENT_LEFT, -1, View.BOON_FONT_SIZE).x
			check(width <= View.BOON_UPGRADE.size.x, "boon upgrade width: %s Lv.%d" % [key, level])
			measured += 1
	check(measured == 80, "all 16 boons measured at all 5 levels")
	check(view.boon_upgrade("corpse_blast", 1, 2).contains("35% → 60%"), "owned boon shows before and after")
	check(view.amount("seam_burst", 1) == "5 只" and view.amount("grave_arrow", 1) == "1 层",
		"units and stacks use integers")
	view.free()
	print("T140_WRAP cards=%d width=%d max_lines=%d" % [measured, View.BOON_NOTE.size.x, maximum_lines])
