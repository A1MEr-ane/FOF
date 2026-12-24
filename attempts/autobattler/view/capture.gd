extends SceneTree

const Data := preload("../data/catalog.gd")
const Campaign := preload("../run/campaign.gd")
const Bot := preload("../bot/player.gd")
const Main := preload("../main.tscn")
const OUTPUT := "res://shots/t140"
const CHAIN_GOAL := 15

var view
var smoke := false
var failed := false
var saved := {}


func _initialize() -> void:
	call_deferred("capture")


func save_frame(name: String) -> void:
	if saved.has(name):
		return
	view.draw_current(0.0)
	await process_frame
	check_labels(view.modal, name)
	if not smoke:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var target := Vector2i(int(Data.RULES.view.capture_size[0]), int(Data.RULES.view.capture_size[1]))
		if image.get_size() != target:
			image.resize(target.x, target.y, Image.INTERPOLATE_LANCZOS)
		var error := image.save_png(OUTPUT.path_join(name + ".png"))
		failed = failed or error != OK
		print("T140_CAPTURE " + OUTPUT.path_join(name + ".png") + " " + error_string(error))
	else:
		print("T140_CAPTURE_SMOKE " + name)
	saved[name] = true


func check_labels(node: Node, name: String) -> void:
	if node is Label and node.autowrap_mode != TextServer.AUTOWRAP_OFF:
		check(node.size.x <= node.custom_minimum_size.x + 0.5, "%s: label wider than its card: %s" % [name, node.text])
		check(node.get_line_count() * node.get_line_height() <= node.size.y + 0.5, "%s: label taller than its card" % name)
		check(node.position.x + node.size.x <= node.get_parent().size.x, "%s: label leaves its card" % name)
	for child in node.get_children():
		check_labels(child, name)


func capture() -> void:
	smoke = DisplayServer.get_name() == "headless"
	root.size = Vector2i(int(Data.RULES.view.capture_size[0]), int(Data.RULES.view.capture_size[1]))
	if not smoke:
		var error := DirAccess.make_dir_recursive_absolute(OUTPUT)
		if error != OK:
			printerr("T140_CAPTURE " + error_string(error))
			quit(1)
			return
	view = Main.instantiate()
	view.initial_seed = 1
	view.manual = true
	root.add_child(view)
	await process_frame
	check(view.crowd.render_ok, "model bake")
	verify_board_projection()
	var bot := Bot.new("greedy", 1)
	await save_frame("04-boon")
	view.choose(bot.pick(view.game))
	bot.prepare(view.game)
	view.rebuild()
	if smoke:
		verify_drag()
	await save_frame("01-prep")
	view.take_action()
	var collided := false
	while view.game.phase == Campaign.FIGHT and not collided:
		advance_frame()
		for event: Dictionary in view.game.battle.events:
			collided = collided or event.event == "impact"
	check(collided and not view.market.visible, "first impact and collapsed market")
	if collided:
		await save_frame("02-clash")

	var replay := find_late_replay()
	check(not replay.is_empty(), "no seeded build_blast run with a late chain and round 8")
	if not replay.is_empty():
		await capture_late_replay(replay)
	print("T140_CAPTURE_DONE count=%d" % saved.size())
	quit(1 if failed or saved.size() != 8 else 0)


func find_late_replay() -> Dictionary:
	for seed_value in range(1, 17):
		var result := Bot.new("build_blast", seed_value).play(Campaign.new(seed_value))
		if result.has("error"):
			continue
		var late_chain := false
		var end_seconds := 0.0
		for fight: Dictionary in result.history:
			late_chain = late_chain or (fight.round >= 5 and fight.longest_chain >= CHAIN_GOAL)
			if fight.round == 8 and end_seconds == 0.0:
				end_seconds = fight.seconds
		if late_chain and end_seconds > 0.0:
			return {"seed": seed_value, "midpoint": roundi(end_seconds * 0.5 / Data.STEP)}
	return {}


func capture_late_replay(replay: Dictionary) -> void:
	view.start_run(replay.seed)
	var bot := Bot.new("build_blast", replay.seed)
	while view.game.phase != Campaign.END:
		if view.game.phase == Campaign.PICK:
			view.choose(bot.pick(view.game))
		bot.prepare(view.game)
		view.rebuild()
		var round_number: int = view.game.round_index + 1
		if round_number == 7 and not saved.has("06-round7-prep"):
			verify_prep_framing()
			await save_frame("06-round7-prep")
		if not view.game.start(true):
			check(false, "could not start replay battle")
			return
		view.begin_battle(false)
		while view.game.phase == Campaign.FIGHT:
			advance_frame()
			var battle = view.game.battle
			if view.effects.chain >= 3 and not saved.has("03-chain"):
				await save_frame("03-chain")
			if round_number >= 5 and view.effects.chain >= CHAIN_GOAL and not saved.has("08-blast-build"):
				for _step in 2:
					if view.game.phase == Campaign.FIGHT:
						advance_frame()
				print("T140_CAPTURE_REPLAY seed=%d round=%d tick=%d chain=%d" %
					[replay.seed, round_number, battle.tick, view.effects.chain])
				await save_frame("08-blast-build")
			if round_number == 8 and battle.tick >= replay.midpoint and not saved.has("07-round8-melee"):
				check(not battle.armies[0].is_empty() and not battle.armies[1].is_empty(), "round 8 midfield armies")
				await save_frame("07-round8-melee")
		view.finish_battle()
	await save_frame("05-result")


func advance_frame() -> void:
	view.advance_visual_tick()
	view.frame_battle(Data.STEP, 0.0)
	if smoke:
		for army: Array in view.game.battle.armies:
			for unit in army:
				var feet: Vector2 = view.effects.screen(unit.pos)
				if feet.y < view.FIELD_TOP or feet.y > view.SIZE.y or feet.x < 0 or feet.x > view.SIZE.x:
					check(false, "battle camera clipped a living fighter")
					return


func verify_prep_framing() -> void:
	check(view.effects.screen(Data.center(Vector2i(3, 0), 0)).x <
		view.effects.screen(Data.center(Vector2i(3, 0), 1)).x, "player is left of enemy")
	var zombie_feet: Vector2 = view.effects.screen(Vector2.ZERO, 0)
	var shortest := INF
	var top_enemy := INF
	for path: String in Data.UNITS.zombie.models:
		var height: float = view.crowd.models[path].height
		shortest = minf(shortest, zombie_feet.y - view.effects.screen(Vector2.ZERO, height).y)
	check(shortest >= 42.0, "one-star zombie model height")
	for unit in view.preview.armies[1]:
		var feet: Vector2 = view.effects.screen(unit.pos)
		var path: String = unit.spec.models[unit.id % unit.spec.models.size()]
		var height: float = view.crowd.models[path].height * Data.BATTLE.model_scale[unit.stars - 1]
		var head: Vector2 = view.effects.screen(unit.pos, height)
		top_enemy = minf(top_enemy, head.y)
		check(head.y >= view.FIELD_TOP and feet.y < view.FIELD_BOTTOM and head.x < view.SIZE.x - 24,
			"round 7 enemy %s at %s stays clear of prep panels" % [unit.kind, head])
	print("T140_CAPTURE_FRAMING zombie_px=%.1f top_enemy_px=%.1f" % [shortest, top_enemy])


func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		printerr("T140_FAIL " + message)


func verify_board_projection() -> void:
	var columns := int(Data.BOARD.columns)
	var rows := int(Data.BOARD.rows)
	for side in 2:
		for x in columns:
			for y in rows:
				var cell := Vector2i(x, y)
				var point: Vector2 = view.effects.screen(Data.center(cell, side))
				if view.board_cell(point, side) != cell:
					failed = true
					printerr("T140_CAPTURE projection side=%d cell=%s point=%s" % [side, cell, point])


func verify_drag() -> void:
	var squad: Dictionary = view.game.deployed()[0]
	var home: Vector2i = squad.cell
	var target := Vector2i(0, 1)
	var origin: Vector2 = view.effects.screen(Data.center(home, 0))
	var point: Vector2 = view.effects.screen(Data.center(target, 0))
	view.drag = {"id": squad.id, "start": origin, "cell": home}
	view.begin_drag(point)
	view.update_pointer(point)
	failed = failed or not view.highlight.visible
	view.end_drag(point)
	failed = failed or squad.cell != target
	view.drag = {"id": squad.id, "start": point, "cell": target}
	view.begin_drag(Vector2.ZERO)
	view.end_drag(Vector2.ZERO)
	failed = failed or squad.cell != target or view.tween == null
	view.tween.kill()
	view.empty(view.drag_layer)
	view.game.move(squad.id, home)
	view.rebuild()
