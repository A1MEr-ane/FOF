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
	var showcase := Showcase.new()
	view.add_child(showcase)
	await showcase.run(view)
