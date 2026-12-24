extends RefCounted

const Data := preload("../data/catalog.gd")
const Fighter := preload("fighter.gd")
const Boons := preload("boons.gd")

const STEP := Data.STEP
const HZ := int(Data.BATTLE.hz)
const BLAST_TICKS := ceili(float(Data.BATTLE.blast_delay) * HZ)
const SELECT_TICKS := roundi(float(Data.BATTLE.retarget) * HZ)
const DAWN_TICK := roundi(float(Data.BATTLE.dawn) * HZ)
const RAISED_SQUAD := 0
const BODY := float(Data.BATTLE.body_radius)
const CONTACT := float(Data.BATTLE.contact_range)
const BUCKET := 1.0

var units: Array[Fighter] = []
var armies: Array = [[], []]
var rng := RandomNumberGenerator.new()
var tick := 0
var outcome := ""
var levels: Dictionary
var boons: Boons
var watch: bool
var sample_damage := false
var hit_index := 0
var events: Array[Dictionary] = []
var queue := {}
var pending := 0
var exploded := {}
var chains: Array[int] = []
var longest_chain := 0
var max_hit := 0.0
var damage_by_squad := {}
var damage_samples := PackedFloat64Array()
var attack_bonus: float
var blast_bonus: float
var haste := 0.0
var dawn := false
var buckets := {}


func _init(player: Array, enemy: Array, perks: Dictionary, seed_value: int,
		attack_start := 0.0, blast_start := 0.0, visual_events := false) -> void:
	rng.seed = seed_value
	levels = perks.duplicate()
	boons = Boons.new(levels)
	attack_bonus = attack_start
	blast_bonus = blast_start
	watch = visual_events
	for side in armies.size():
		var squads := player if side == 0 else enemy
		for squad: Dictionary in squads:
			var count := int(Data.UNITS[squad.kind].count[squad.stars - 1])
			if side == 0 and squad.kind == "zombie":
				count += int(boons.active.get("horde", 0))
			for index in count:
				var offset := Data.formation(index, count)
				offset.y *= 1.0 if side == 0 else -1.0
				var unit := add_fighter(squad.kind, squad.stars, side, squad.id, Data.center(squad.cell, side) + offset)
				unit.max_hp *= float(squad.get("hp_scale", 1.0))
				unit.hp = unit.max_hp
				unit.attack *= float(squad.get("attack_scale", 1.0))
	emit_rule("on_battle_start", {"squads": player})


func add_fighter(kind: String, stars: int, side: int, squad: int, position: Vector2) -> Fighter:
	var unit := Fighter.new()
	unit.kind = kind
	unit.stars = stars
	unit.side = side
	unit.id = units.size()
	unit.squad = squad
	unit.pos = position
	unit.facing = Vector2(0, -1 if side == 0 else 1)
	unit.spec = Data.UNITS[kind]
	var stars_index := stars - 1
	var multiplier: float = unit.spec.get("multipliers", Data.BATTLE.stars)[stars_index]
	unit.max_hp = float(unit.spec.hp) * multiplier
	unit.hp = unit.max_hp
	unit.attack = float(unit.spec.attack) * multiplier
	unit.interval = float(unit.spec.interval)
	unit.reach = float(unit.spec.reach)
	unit.speed = float(unit.spec.speed)
	unit.ranged = unit.spec.get("ranged", false)
	unit.anchored = unit.spec.get("anchored", false)
	unit.mass = unit.spec.get("mass", 1.0)
	unit.arrow_block = unit.spec.get("arrow_block", 0.0)
	unit.next_target = tick + unit.id % SELECT_TICKS
	unit.cooldown = unit.interval * rng.randf() * float(Data.BATTLE.first_attack_fraction)
	unit.charge_ready = unit.spec.has("charge")
	if unit.spec.has("leap_delay"):
		unit.leap_tick = tick + roundi(float(unit.spec.leap_delay) * HZ)
	units.append(unit)
	armies[side].append(unit)
	return unit


func raise_zombie(casualty: Fighter, position: Vector2, squad: int) -> void:
	var unit := add_fighter("zombie", 1, 0, squad, position)
	emit_visual("raise", {"id": unit.id, "from": casualty.id, "pos": position})


func advance(steps: int = 1) -> void:
	for _step in steps:
		if outcome != "":
			return
		step()


func step() -> void:
	tick += 1
	events.clear()
	# An entire wave shares the same due tick. Descendants enter a later bucket.
	var due: Array = queue.get(tick, [])
	queue.erase(tick)
	pending -= due.size()
	for blast: Dictionary in due:
		explode(blast)
	if tick >= DAWN_TICK:
		if not dawn:
			dawn = true
			emit_visual("dawn", {})
		apply_dawn()
	compact_armies()
	resolve_outcome()
	if outcome != "":
		return
	var count := units.size()
	for index in count:
		var unit := units[index]
		if unit.hp > 0:
			update_burn(unit)
			if unit.hp > 0:
				update_fighter(unit)
	separate()
	compact_armies()
	resolve_outcome()


func compact_armies() -> void:
	for side in armies.size():
		var army: Array = armies[side]
		var count := 0
		for unit: Fighter in army:
			if unit.hp > 0:
				army[count] = unit
				count += 1
		army.resize(count)


func resolve_outcome() -> void:
	if pending == 0:
		if armies[0].is_empty():
			outcome = "loss"
		elif armies[1].is_empty():
			outcome = "win"


func apply_dawn() -> void:
	@warning_ignore("integer_division")
	var seconds := (tick - DAWN_TICK) / HZ
	var fraction := (float(Data.BATTLE.dawn_rate) + seconds * float(Data.BATTLE.dawn_growth)) * STEP
	var count := units.size()
	for index in count:
		var unit := units[index]
		if unit.hp > 0:
			damage(null, unit, unit.max_hp * fraction, "dawn")


func set_target(unit: Fighter, target: Fighter) -> void:
	if unit.target != -1 and not unit.ranged:
		units[unit.target].focus -= 1
	unit.target = -1 if target == null else target.id
	if target != null and not unit.ranged:
		target.focus += 1


func choose_target(unit: Fighter) -> Fighter:
	var best: Fighter
	var best_score := INF
	var limit := int(Data.BATTLE.crowd)
	var penalty := float(Data.BATTLE.crowd_penalty)
	for enemy: Fighter in armies[1 - unit.side]:
		if enemy.hp <= 0:
			continue
		var score := unit.pos.distance_squared_to(enemy.pos)
		if not unit.ranged and enemy.focus - int(enemy.id == unit.target) >= limit:
			score *= penalty
		if score < best_score or (score == best_score and enemy.id < best.id):
			best_score = score
			best = enemy
	return best


func leap(unit: Fighter, back_row: bool, strength: float) -> void:
	var best: Fighter
	var best_priority := -INF
	var best_distance := INF
	for enemy: Fighter in armies[1 - unit.side]:
		if enemy.hp <= 0:
			continue
		var priority := enemy.pos.y * (-1 if unit.side == 0 else 1) if back_row else -enemy.hp
		var distance := absf(enemy.pos.x - unit.pos.x)
		if priority > best_priority or (priority == best_priority and distance < best_distance):
			best = enemy
			best_priority = priority
			best_distance = distance
	if best == null:
		return
	var origin := unit.pos
	unit.pos = best.pos + Vector2(0, -0.7 if unit.side == 0 else 0.7)
	unit.facing = (best.pos - unit.pos).normalized()
	set_target(unit, best)
	unit.leap_bonus = strength
	unit.cooldown = 0.0
	emit_visual("leap", {"id": unit.id, "from": origin, "pos": unit.pos})


func update_fighter(unit: Fighter) -> void:
	unit.moving = false
	if unit.leap_tick >= 0 and not unit.leap_done:
		if tick >= unit.leap_tick:
			unit.leap_done = true
			leap(unit, true, unit.spec.leap_multiplier)
		else:
			return
	if tick >= unit.next_target or (unit.target != -1 and units[unit.target].hp <= 0):
		unit.next_target = tick + SELECT_TICKS
		set_target(unit, choose_target(unit))
	unit.cooldown -= STEP * (1.0 + haste if unit.side == 0 else 1.0)
	unit.pos += unit.impulse * STEP
	unit.impulse = unit.impulse.move_toward(Vector2.ZERO, float(Data.BATTLE.knock_drag) * STEP)
	if unit.target == -1:
		return
	var enemy := units[unit.target]
	var offset := enemy.pos - unit.pos
	var distance := offset.length()
	if distance > 0.001:
		unit.facing = offset / distance
	var contact := maxf(CONTACT, unit.reach if unit.charge_ready else CONTACT)
	if not unit.ranged and not enemy.ranged and distance <= contact:
		collide(unit, enemy)
	if distance > unit.reach:
		unit.moving = true
		unit.pos += unit.facing * minf(distance - unit.reach, unit.speed * STEP)
	elif unit.cooldown <= 0.0:
		unit.cooldown = unit.interval
		unit.last_attack = tick
		attack(unit, enemy, distance)


func collide(unit: Fighter, other: Fighter) -> void:
	if unit.collided and other.collided:
		return
	var force := float(Data.BATTLE.impact_push)
	if not unit.collided:
		unit.collided = true
		shove(unit, -unit.facing, force / unit.mass)
	if not other.collided:
		other.collided = true
		shove(other, unit.facing, force / other.mass)
	emit_visual("impact", {"pos": (unit.pos + other.pos) * 0.5, "heavy": false})


func shove(unit: Fighter, direction: Vector2, force: float) -> void:
	if not unit.anchored:
		unit.impulse += direction * force


func separate() -> void:
	# A uniform grid keeps normal formations from paying for every possible pair.
	buckets.clear()
	for army: Array in armies:
		for unit: Fighter in army:
			if unit.hp <= 0:
				continue
			var key := (unit.pos / BUCKET).floor()
			if not buckets.has(key):
				buckets[key] = []
			buckets[key].append(unit)
	for key: Vector2 in buckets:
		var occupants: Array = buckets[key]
		for index in occupants.size():
			var unit: Fighter = occupants[index]
			for other_index in range(index + 1, occupants.size()):
				push_pair(unit, occupants[other_index])
		# Check only four forward neighbors so each pair is visited once.
		for direction: Vector2 in [Vector2.RIGHT, Vector2(1, 1), Vector2.DOWN, Vector2(-1, 1)]:
			var neighbors: Array = buckets.get(key + direction, [])
			if neighbors.is_empty():
				continue
			for unit: Fighter in occupants:
				for other: Fighter in neighbors:
					push_pair(unit, other)


func push_pair(unit: Fighter, other: Fighter) -> void:
	var radius := BODY * (sqrt(unit.mass) + sqrt(other.mass))
	var delta := other.pos - unit.pos
	var distance_squared := delta.length_squared()
	if distance_squared >= radius * radius:
		return
	var distance := sqrt(distance_squared)
	var direction := delta / distance if distance > 0.0001 else Vector2.RIGHT.rotated(float(unit.id + other.id))
	var push := direction * (radius - distance) * float(Data.BATTLE.push_rate) * STEP
	unit.pos -= push / unit.mass
	other.pos += push / other.mass


func attack(unit: Fighter, target: Fighter, distance: float) -> void:
	var amount := unit.attack * (1.0 + attack_bonus if unit.side == 0 else 1.0)
	var charge := unit.charge_ready
	if charge:
		unit.charge_ready = false
		if not target.spec.get("brace", false):
			amount *= float(unit.spec.charge)
			heavy_impact(unit, target.pos)
		else:
			shove(unit, -unit.facing, float(Data.BATTLE.impact_push))
			emit_visual("impact", {"pos": target.pos, "heavy": true})
	if unit.leap_bonus > 1.0:
		amount *= unit.leap_bonus
		unit.leap_bonus = 1.0
	if unit.spec.has("anti_heavy") and target.mass > 1.0:
		amount *= float(unit.spec.anti_heavy)
	if unit.spec.has("close_multiplier") and distance < float(Data.BATTLE.melee_arrow_distance):
		amount *= float(unit.spec.close_multiplier)
	emit_visual("attack", {"id": unit.id, "target": target.id, "pos": unit.pos, "to": target.pos, "ranged": unit.ranged})
	if unit.spec.has("sweep"):
		heavy_impact(unit, target.pos)
		area_attack(unit, unit.pos, float(unit.spec.sweep), amount, true)
	elif unit.spec.has("splash"):
		area_attack(unit, target.pos, float(unit.spec.splash), amount, false)
	else:
		if unit.spec.get("arrow", false) and target.arrow_block > 0 and target.facing.dot(-unit.facing) > 0:
			amount *= 1.0 - target.arrow_block
		damage(unit, target, amount, "attack")


func heavy_impact(unit: Fighter, center: Vector2) -> void:
	var radius := float(Data.BATTLE.heavy_radius)
	var force := float(Data.BATTLE.heavy_push)
	for other: Fighter in armies[1 - unit.side]:
		if other.hp <= 0:
			continue
		var offset := other.pos - center
		if offset.length_squared() <= radius * radius:
			var direction := (other.pos - unit.pos).normalized()
			shove(other, direction, force / other.mass)
	emit_visual("impact", {"pos": center, "heavy": true})


func area_attack(unit: Fighter, center: Vector2, radius: float, amount: float, forward: bool) -> void:
	var enemies: Array = armies[1 - unit.side]
	var count := enemies.size()
	for index in count:
		var target: Fighter = enemies[index]
		var offset := target.pos - center
		if target.hp > 0 and offset.length_squared() <= radius * radius and (not forward or offset.dot(unit.facing) >= 0):
			damage(unit, target, amount, "attack")


func damage(source: Fighter, target: Fighter, amount: float, cause: String, chain := -1) -> void:
	if target.hp <= 0 or amount <= 0.0:
		return
	amount *= 1.0 - target.damage_reduction
	var threshold := float(boons.active.get("reaper", 0))
	if target.side == 1 and target.hp < target.max_hp * threshold:
		amount = maxf(target.hp, amount)
	var applied := minf(target.hp, amount)
	target.hp -= applied
	if cause != "dawn":
		target.last_hurt = tick
	if source != null and source.side == 0:
		damage_by_squad[source.squad] = float(damage_by_squad.get(source.squad, 0.0)) + applied
		max_hit = maxf(max_hit, applied)
	if source != null:
		hit_index += 1
		if sample_damage:
			damage_samples.append(applied)
	var payload := {"source": source, "target": target, "cause": cause, "chain": chain}
	emit_rule("on_hit", payload)
	if target.hp <= 0:
		set_target(target, null)
		target.death_tick = tick
		emit_visual("death", {"id": target.id, "pos": target.pos})
		emit_rule("on_death", payload)
		if source != null:
			emit_rule("on_kill", payload)
	if watch:
		emit_visual("hit", {"id": target.id, "pos": target.pos, "amount": applied, "side": target.side, "index": hit_index if source != null else 0})


func add_burn(unit: Fighter, layers: int, owner: int) -> void:
	var settings: Dictionary = Data.BOONS.grave_arrow
	if unit.burn <= 0:
		unit.burn_next = tick + roundi(float(settings.tick) * HZ)
	unit.burn += layers
	unit.burn_owner = owner
	unit.burn_expires = tick + roundi(float(settings.duration) * HZ)
	var threshold := int(boons.active.get("flashpoint", 0))
	if threshold > 0 and unit.burn >= threshold:
		var flash: Dictionary = Data.BOONS.flashpoint
		var per_layer := float(flash.damage) + (int(levels.flashpoint) - 1) * float(flash.damage_growth)
		queue_blast(unit.pos, owner, unit.burn * per_layer, flash.radius, new_chain())
		unit.burn = 0


func update_burn(unit: Fighter) -> void:
	if unit.burn <= 0:
		return
	var settings: Dictionary = Data.BOONS.grave_arrow
	if tick >= unit.burn_next and tick <= unit.burn_expires:
		unit.burn_next += roundi(float(settings.tick) * HZ)
		var source := units[unit.burn_owner]
		emit_rule("on_burn_tick", {"source": source, "target": unit, "layers": unit.burn})
		damage(source, unit, unit.burn * float(settings.damage), "burn")
	if tick >= unit.burn_expires:
		unit.burn = 0


func new_chain() -> int:
	chains.append(0)
	return chains.size() - 1


func queue_corpse(unit: Fighter, owner: int, amount: float, chain: int) -> void:
	if exploded.has(unit.id):
		return
	exploded[unit.id] = true
	queue_blast(unit.pos, owner, amount, Data.BOONS.corpse_blast.radius, new_chain() if chain < 0 else chain, unit.id)


func queue_blast(center: Vector2, owner: int, amount: float, radius: float, chain: int, corpse := -1) -> void:
	var due := tick + BLAST_TICKS
	if not queue.has(due):
		queue[due] = []
	queue[due].append({"pos": center, "owner": owner, "amount": amount, "radius": radius, "chain": chain, "corpse": corpse})
	pending += 1


func explode(blast: Dictionary) -> void:
	var source := units[blast.owner]
	var amount := float(blast.amount) * (1.0 + blast_bonus)
	var chain: int = blast.chain
	var radius := float(blast.radius)
	var center: Vector2 = blast.pos
	chains[chain] += 1
	longest_chain = maxi(longest_chain, chains[chain])
	emit_rule("on_explode", blast)
	emit_visual("explode", {"pos": center, "radius": radius, "chain": chains[chain], "corpse": blast.corpse})
	var enemies: Array = armies[1 - source.side]
	var count := enemies.size()
	for index in count:
		var target: Fighter = enemies[index]
		if target.hp > 0 and center.distance_squared_to(target.pos) <= radius * radius:
			damage(source, target, amount, "explode", chain)


func emit_rule(event: String, payload: Dictionary) -> void:
	boons.dispatch(self, event, payload)
	if watch:
		var public := {}
		for key: String in payload:
			var value = payload[key]
			public[key] = value.id if value is Fighter else value
		emit_visual(event, public)


func emit_visual(event: String, payload: Dictionary) -> void:
	if watch:
		payload["event"] = event
		payload["tick"] = tick
		events.append(payload)


func result() -> Dictionary:
	return {"outcome": outcome, "seconds": tick * STEP, "dawn": dawn, "longest_chain": longest_chain,
		"max_hit": max_hit, "damage": damage_by_squad.duplicate()}


func state() -> Array:
	var snapshot := []
	for unit: Fighter in units:
		snapshot.append([unit.id, unit.side, unit.squad, unit.kind, unit.stars, unit.pos,
			unit.facing, unit.impulse, unit.hp, unit.max_hp, unit.attack, unit.target, unit.focus, unit.cooldown,
			unit.next_target, unit.death_tick, unit.last_attack, unit.last_hurt, unit.leap_done, unit.leap_bonus,
			unit.charge_ready, unit.revived, unit.collided, unit.moving, unit.burn, unit.burn_owner,
			unit.burn_expires, unit.burn_next])
	return [tick, rng.state, outcome, dawn, haste, attack_bonus, blast_bonus, snapshot, queue, exploded, chains, result()]
