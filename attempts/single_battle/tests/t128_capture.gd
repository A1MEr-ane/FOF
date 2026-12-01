extends "t126_capture.gd"

const Scenarios := preload("t128_scenarios.gd")


func run(battle_view: View) -> void:
	view = battle_view
	world = view.main
	var pikes: Array = world.sides[1].units.filter(func(unit): return not unit.ramp_post.is_empty())
	if not world.terrain.lighthouse or pikes.size() != 6:
		fail_capture("T128 需要灯塔地图和六名长坡枪兵")
		return
	get_window().size = Vector2i(1600, 900)
	view.interface.hide()
	var slope: Array = pikes[0].ramp_post.rect
	var center := float(slope[0]) + float(slope[2]) * 0.5
	var formation := view.ground(Vector3(center, 0, 22.9))
	if not await shot("01-pike-formation.png", formation, 11.0, 53.0):
		return
	if not await shot("04-archer-escort.png", view.ground(Vector3(13.5, 0, 42.5)), 9.8, 51.0):
		return

	Scenarios.spawn_infantry(world, slope, 30)
	var pushed = null
	while world.time < 12.0 and pushed == null:
		step_battle()
		for unit in world.sides[0].units:
			if unit.alive and unit.sliding_downhill and unit.nav_pos.z - unit.previous_pos.z > 0.025:
				pushed = unit
				break
	if pushed == null:
		fail_capture("没有拍到长坡击退")
		return
	if not await shot("02-pike-knockback.png", view.ground(pushed.nav_pos.lerp(pikes[0].nav_pos, 0.55)), 9.6, 48.0):
		return

	for unit in world.sides[0].units:
		unit.reassembled = true
		unit.bones_until = -1.0
		if unit.alive:
			unit.die(null)
	Scenarios.spawn_lich_line(world, slope)
	var deadline: float = world.time + 12.0
	while world.time < deadline and world.bolts.is_empty():
		step_battle()
	if world.bolts.is_empty():
		fail_capture("没有拍到巫妖从坡脚施法")
		return
	var bolt: Dictionary = world.bolts[0]
	step_battle()
	step_battle()
	if await shot("03-lich-cast.png", view.ground(bolt.from.lerp(bolt.to, 0.40)), 12.8, 47.0):
		get_tree().quit()


func step_battle() -> void:
	world.simulate()
	view.advance_feedback(float(world.params.simulation.step))


func fail_capture(message: String) -> void:
	push_error(message)
	get_tree().quit(3)
