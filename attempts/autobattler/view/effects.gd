extends Control

const Data := preload("../data/catalog.gd")
const Fighter := preload("../sim/fighter.gd")

var camera: Camera3D
var font: Font
var clock := 0.0
var items: Array[Dictionary] = []
var largest := {}
var leaps := {}
var chain := 0
var chain_time := 0.0
var chain_pop := -1.0
var shake := 0.0
var battle


func reset() -> void:
	items.clear()
	leaps.clear()
	largest.clear()
	chain = 0
	chain_time = 0.0
	chain_pop = -1.0
	shake = 0.0
	battle = null


func collect(events: Array[Dictionary]) -> void:
	for event in events:
		var kind: String = event.event
		if kind == "explode":
			if event.chain >= int(Data.RULES.view.chain_notice) and (clock >= chain_time or event.chain >= chain):
				chain = event.chain
				chain_time = clock + 1.35
				chain_pop = clock
			shake = maxf(shake, minf(0.05 + 0.010 * event.chain, 0.30))
			fx(event, 0.45)
		elif kind == "impact":
			shake = maxf(shake, 0.16 if event.heavy else 0.075)
			fx(event, 0.26)
		elif kind == "hit" and largest.has(event.index):
			fx(event, 0.72)
		elif kind == "attack" and event.ranged:
			fx(event, 0.2)
		elif kind == "leap":
			leaps[event.id] = {"time": clock, "from": event.from}
		elif kind == "raise" or kind == "revive":
			fx(event, 0.45)


func fx(event: Dictionary, duration: float) -> void:
	var item := event.duplicate()
	item["start"] = clock
	item["duration"] = duration
	items.append(item)


func update_fx(time: float) -> void:
	clock = time
	while not items.is_empty() and clock >= items[0].start + 1.0:
		items.pop_front()
	for id: int in leaps.keys():
		if clock - float(leaps[id].time) > 0.28:
			leaps.erase(id)
	queue_redraw()


func screen(point: Vector2, height := 0.065) -> Vector2:
	return camera.unproject_position(Vector3(point.x, height, point.y))


func ring(center: Vector2, radius: float, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for index in range(41):
		points.append(screen(center + Vector2.RIGHT.rotated(index * TAU / 40.0) * radius))
	draw_polyline(points, color, width, true)


func disk(center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for index in range(28):
		points.append(screen(center + Vector2.RIGHT.rotated(index * TAU / 28.0) * radius))
	draw_colored_polygon(points, color)


func draw_chain() -> void:
	if chain <= 0 or clock >= chain_time:
		return
	var fade := smoothstep(0.0, 0.4, chain_time - clock)
	var pop := 1.0 - smoothstep(0.0, 0.16, clock - chain_pop)
	var pixels := roundi(minf(34.0 + chain * 1.3, 84.0) * (1.0 + 0.16 * pop))
	var value := "连爆 ×%d" % chain
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var at := Vector2((size.x - width) * 0.5, 138.0)
	var heat := clampf(chain / 30.0, 0.0, 1.0)
	var ink := Color("#d8fff0").lerp(Color("#fff3b0"), heat)
	draw_string_outline(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, 12, Color(0.05, 0.16, 0.13, fade))
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color(ink, fade))


func _draw() -> void:
	if camera == null:
		return
	for item in items:
		var progress := (clock - float(item.start)) / float(item.duration)
		if progress >= 1.0:
			continue
		var fade := 1.0 - progress
		var point: Vector2 = item.pos
		match item.event:
			"explode":
				var radius := float(item.radius) * (0.12 + 1.42 * ease(progress, 0.42))
				disk(point, radius, Color(0.10, 0.80, 0.58, fade * fade * 0.34))
				ring(point, radius, Color(0.16, 0.98, 0.72, fade * 0.9), 5.0 * fade + 1.0)
				if progress < 0.42:
					# White core plus embers thrown outward, over the units.
					var core := 1.0 - progress / 0.42
					draw_circle(screen(point, 0.55), 10.0 + 22.0 * core, Color(0.45, 1.0, 0.76, core * 0.45))
					draw_circle(screen(point, 0.55), 4.0 + 13.0 * core, Color(0.95, 1.0, 0.94, core * 0.95))
				for spark in 6:
					var angle := spark * TAU / 6.0 + float(item.tick % 7)
					var reach := radius * (0.55 + 0.12 * (spark % 3))
					var lift := 0.4 + sin(progress * PI) * (1.0 + 0.3 * (spark % 2))
					draw_circle(screen(point + Vector2.RIGHT.rotated(angle) * reach, lift),
						3.2 * fade, Color(0.62, 1.0, 0.80, fade))
			"impact":
				var radius := (1.7 if item.heavy else 0.85) * (0.2 + progress)
				ring(point, radius, Color(1.0, 0.83, 0.52, fade * 0.72), 2.0)
			"hit":
				var position := screen(point, 1.15) + Vector2(0, -26.0 * progress)
				var ink := Color(0.80, 1.0, 0.89, fade) if item.side == 1 else Color(1.0, 0.83, 0.57, fade)
				var content := str(roundi(item.amount))
				draw_string_outline(font, position, content, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, Color(0.09, 0.21, 0.17, fade))
				draw_string(font, position, content, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
			"attack":
				var source := screen(point, 1.05)
				var target := screen(item.to, 0.85)
				var end := source.lerp(target, progress)
				var tail := source.lerp(target, maxf(0.0, progress - 0.23))
				var unit: Fighter = battle.units[item.id]
				var color := Color("#ffdf9c") if unit.side == 1 else Color("#a6f8d8")
				draw_line(tail, end, color, 2.0 if unit.kind != "lich" else 4.0, true)
				if unit.kind == "lich":
					draw_circle(end, 2.5, Color("#dcfff1"))
			"raise", "revive":
				ring(point, 0.25 + progress * 0.85, Color(0.46, 1, 0.78, fade * 0.85), 2.0)
	if battle != null:
		for army: Array in battle.armies:
			for unit: Fighter in army:
				if unit.hp <= 0 or unit.burn <= 0:
					continue
				var strength := clampf(unit.burn / float(Data.BOONS.flashpoint.base), 0.13, 1.0)
				var point := screen(unit.pos, 1.05)
				draw_circle(point, 1.5 + 3.0 * strength, Color(0.22, 1.0, 0.69, 0.25 + strength * 0.54), true, -1, true)
	draw_chain()
