extends SceneTree

const Data := preload("../data/catalog.gd")
const Campaign := preload("../run/campaign.gd")
const Battle := preload("../sim/battle.gd")
const Bot := preload("../bot/player.gd")
const Main := preload("../main.tscn")
const OUTPUT := "res://shots/t139"

var view
var smoke := false
var failed := false
var count := 0


func _initialize() -> void:
	call_deferred("capture")


func save_frame(name: String) -> void:
	view.draw_current(0.0)
	await process_frame
	if not smoke:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var target := Vector2i(int(Data.RULES.view.capture_size[0]), int(Data.RULES.view.capture_size[1]))
		if image.get_size() != target:
			image.resize(target.x, target.y, Image.INTERPOLATE_LANCZOS)
		var error := image.save_png(OUTPUT.path_join(name + ".png"))
		failed = failed or error != OK
		print("T139_CAPTURE " + OUTPUT.path_join(name + ".png") + " " + error_string(error))
	else:
		print("T139_CAPTURE_SMOKE " + name)
	count += 1


func capture() -> void:
	smoke = DisplayServer.get_name() == "headless"
	root.size = Vector2i(int(Data.RULES.view.capture_size[0]), int(Data.RULES.view.capture_size[1]))
	if not smoke:
		var error := DirAccess.make_dir_recursive_absolute(OUTPUT)
		if error != OK:
			printerr("T139_CAPTURE " + error_string(error))
			quit(1)
			return
	view = Main.instantiate()
	view.initial_seed = 1
	view.manual = true
	root.add_child(view)
	await process_frame
	failed = not view.crowd.render_ok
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
		view.advance_visual_tick()
		for event: Dictionary in view.game.battle.events:
			collided = collided or event.event == "impact"
	failed = failed or not collided
	if collided:
		await save_frame("02-clash")

	# Closely spaced wounded defenders make the propagation visible at a known tick.
	var sim := Battle.new([], [], {"corpse_blast": 5, "chain_blast": 5}, 139, 0, 0, true)
	var reserve := sim.add_fighter("shield", 1, 0, 1, Vector2(4.0, 3.8))
	reserve.next_target = 1000
	var trigger := sim.add_fighter("giant", 1, 0, 2, Vector2(-2.4, 0))
	for row in 4:
		for col in 8:
			var fighter := sim.add_fighter("k_shield", 1, 1, -1, Vector2(col * 0.61 - 1.6, row * 0.61 - 1.24))
			fighter.hp = 10
			fighter.next_target = 1000
	sim.damage(null, trigger, trigger.hp, "fixture")
	view.game.battle = sim
	view.game.phase = Campaign.FIGHT
	view.begin_battle(false)
	while view.game.phase == Campaign.FIGHT and sim.longest_chain < 15:
		view.advance_visual_tick()
	failed = failed or sim.longest_chain < 15
	await save_frame("03-chain")

	var finished := Campaign.new(1)
	var result := Bot.new("greedy", 1).play(finished)
	failed = failed or result.has("error") or finished.phase != Campaign.END
	view.game = finished
	view.effects.reset()
	view.rebuild()
	await save_frame("05-result")
	print("T139_CAPTURE_DONE count=%d" % count)
	quit(1 if failed or count != 5 else 0)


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
					printerr("T139_CAPTURE projection side=%d cell=%s point=%s" % [side, cell, point])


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
