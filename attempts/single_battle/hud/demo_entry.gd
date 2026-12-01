extends "../siege.gd"


func _ready() -> void:
	super._ready()
	if view != null:
		setup_demo_hud()


func setup_demo_hud() -> void:
	if view.hud == null or view.watch:
		return
	view.hud.restart_battle = view.restart
	if terrain.lighthouse and strategy == "manual" and not capture_mode:
		view.hud.show_lighthouse_briefing()


func finish() -> void:
	super.finish()
	if view != null and view.hud != null and view.hud.briefing != null:
		view.hud.briefing.hide()
