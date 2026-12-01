extends SceneTree

const Battle := preload("../main.tscn")
const View := preload("../siege_view.gd")
const Showcase := preload("t125_capture.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var world = Battle.instantiate()
	root.add_child(world)
	world.set_process(false)
	var view := View.new()
	world.view = view
	world.add_child(view)
	view.setup(world)
	if not world.terrain.lighthouse or (view.field.lighthouse_art != null) == world.args.has("graybox"):
		printerr("T126 FAIL 灯塔地图与 --graybox 模式不匹配")
		quit(1)
		return
	if view.field.lighthouse_art != null and not check_art(view):
		printerr("T126 FAIL 美术地面、坡道站位或灯室接入不正确")
		quit(1)
		return
	print("T126 MAP: " + ("graybox" if world.args.has("graybox") else "art and lamp alignment"))
	var showcase := Showcase.new()
	view.add_child(showcase)
	await showcase.run(view)


func check_art(view: View) -> bool:
	var field := view.field
	var land = field.lighthouse_art.land
	var lamp = field.lamp
	var steps := Vector3(64.24, 0, 45.5)
	var gallery_steps := Vector3(75.85, 0, 15)
	var height: float = view.main.terrain.height_at(steps)
	return field.ground_mesh == land.ground and field.water_mesh == land.water \
		and field.walking_surface(steps).y > height and field.walking_surface(steps).y < height + 0.22 \
		and is_equal_approx(field.walking_surface(gallery_steps).y, view.main.terrain.top_height + 1.5) \
		and lamp.lamp.is_equal_approx(field.lighthouse_art.settlement.lamp_position) \
		and is_equal_approx(lamp.lamp.y, view.main.terrain.top_height + 12.0) \
		and lamp.sweep_materials == [land.ground_material, land.water_material] and lamp.oil_smoke.size() == 2
