extends SceneTree
## godot --path . --rendering-method gl_compatibility --script res://attempts/single_battle/tests/capture_elevation.gd -- --map=greytide --strategy=mixed --seed=7

const Battle := preload("res://attempts/single_battle/main.tscn")
const OUT := "res://shots/t97"

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(OUT) != OK:
		push_error("T97 screenshots require a rendering window and a writable shots/t97.")
		quit(2)
		return
	root.size = Vector2i(1440, 900)
	var world = Battle.instantiate()
	world.args.map = "greytide"
	root.add_child(world)
	world.set_process(false)
	var view = world.view
	var map = world.terrain
	var gate: Array = map.cfg.gate_rect
	var ramp := Vector3(float(gate[0]) + float(gate[2]) * 0.5, 0, float(gate[1]) + 4.0)
	var ok := await save(view, "01-full-map.png", view.camera.focus, view.camera.full_size)
	var ramp_fight := false
	var climb := false
	var half_climb := float(world.params.elevation.climb_seconds_per_level) * 0.5
	for step in 3600:
		world.simulate()
		if not climb:
			for u in world.sides[0].units:
				if u.transit_kind == "cliff" and u.cave_until >= 0 and absf(u.cave_until - world.time - half_climb) < 0.02:
					climb = await save(view, "03-assassin-climb.png", u.nav_pos, view.camera.closest_size)
					break
		if not ramp_fight:
			for u in world.sides[0].units:
				if (u.targetable() and map.on_ramp(u.nav_pos) and u.distance_to(ramp) < 4.2
						and u.enemy != null and u.enemy.targetable() and u.enemy_dist < 1.15 and u.in_combat()):
					ramp_fight = await save(view, "02-ramp-fight.png", ramp, view.camera.closest_size)
					break
		if (climb and ramp_fight) or world.finished:
			break
	if not (ok and ramp_fight and climb):
		push_error("T97 capture did not save all requested moments.")
	world.free()
	quit(0 if ok and ramp_fight and climb else 1)

func save(view, name: String, focus: Vector3, size: float) -> bool:
	view.camera.set_pose(focus, size)
	view.refresh()
	await RenderingServer.frame_post_draw
	var path := OUT.path_join(name)
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(path) != OK:
		return false
	print("T97 SHOT %s at %.2fs" % [path, view.main.time])
	return true
