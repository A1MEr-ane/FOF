extends Node3D
## A body occupies one instance. Overflow leaves room by sinking the oldest first.
const Units3D := preload("../battle_units3d.gd")

class Corpse extends RefCounted:
	var id: int
	var kind: String
	var faction: int
	var at: Vector3
	var yaw: float
	var height: float
	var died_at: float
	var ready_at: float
	var sink_at: float
	var batch_key: String

var config: Dictionary
var models: Units3D
var bones: Texture2D
var display_clock := 0.0
var visible_bodies: Array[Corpse] = []
var waiting: Array[Corpse] = []
var batches: Dictionary[String, Units3D.Batch] = {}
var dirty := false
var peak_count := 0


func setup(settings: Dictionary, units: Units3D, fallback: Texture2D) -> void:
	config = settings
	models = units
	bones = fallback


func record(id: int, kind: String, faction: int, at: Vector3, facing: Vector3, height: float,
		died_at: float, animation_seconds: float) -> void:
	remove(id)
	var body := Corpse.new()
	body.id = id
	body.kind = kind
	body.faction = faction
	body.at = at
	body.yaw = atan2(facing.x, facing.z)
	body.height = height
	body.died_at = died_at
	body.ready_at = died_at + animation_seconds
	body.sink_at = died_at + float(config.hold_seconds)
	body.batch_key = kind if models != null and models.models.has(kind) else "bones%d" % faction
	waiting.append(body)


func remove(id: int) -> void:
	for i in range(visible_bodies.size() - 1, -1, -1):
		if visible_bodies[i].id == id:
			visible_bodies.remove_at(i)
			dirty = true
			break
	for i in range(waiting.size() - 1, -1, -1):
		if waiting[i].id == id:
			waiting.remove_at(i)
			break


func update(now: float, revived: Dictionary) -> void:
	display_clock = now
	var duration := float(config.sink_seconds)
	for i in range(visible_bodies.size() - 1, -1, -1):
		var body := visible_bodies[i]
		if revived.has(body.id) or now >= body.sink_at + duration:
			visible_bodies.remove_at(i)
			dirty = true
		elif now >= body.sink_at:
			dirty = true

	# Remove stale bodies and long bursts without uploading any instance over the cap.
	var limit := int(config.limit)
	var ready := 0
	for i in range(waiting.size() - 1, -1, -1):
		var body := waiting[i]
		if revived.has(body.id) or now >= body.sink_at + duration:
			waiting.remove_at(i)
		elif now >= body.ready_at:
			ready += 1
	var overflow := maxi(0, ready - limit)
	for body in waiting:
		if overflow == 0:
			break
		if now >= body.ready_at:
			body.sink_at = minf(body.sink_at, now)
			overflow -= 1

	var slots := limit - visible_bodies.size()
	var before := slots
	var index := 0
	while index < waiting.size() and slots > 0:
		var body := waiting[index]
		if body.ready_at > now:
			index += 1
			continue
		visible_bodies.append(body)
		waiting.remove_at(index)
		slots -= 1
		ready -= 1
		dirty = true
	if slots < before:
		visible_bodies.sort_custom(func(a: Corpse, b: Corpse): return a.died_at < b.died_at or (a.died_at == b.died_at and a.id < b.id))

	# Reserve each occupied slot for its full sink animation. Waiting arrivals
	# replace those instances only after the oldest bodies have sunk.
	for i in mini(ready, visible_bodies.size()):
		var body := visible_bodies[i]
		body.sink_at = minf(body.sink_at, now)
		dirty = true

	if dirty:
		upload(now)
		dirty = false


func upload(now: float) -> void:
	var counts := {}
	for body in visible_bodies:
		counts[body.batch_key] = int(counts.get(body.batch_key, 0)) + 1
	for key: String in counts:
		if not batches.has(key):
			batches[key] = build_batch(key)
		batches[key].allocate(counts[key])
	for batch in batches.values():
		batch.count = 0
	for body in visible_bodies:
		var at := position_at(body, now)
		var basis := Basis(Vector3.UP, body.yaw)
		var batch := batches[body.batch_key]
		if body.batch_key == body.kind:
			var model := models.models[body.kind]
			batch.push(Transform3D(basis.scaled_local(Vector3.ONE * model.scale_factor), at))
		else:
			batch.push(Transform3D(basis.scaled_local(Vector3.ONE * body.height), at + Vector3.UP * 0.04))
	for batch in batches.values():
		batch.flush()
	peak_count = maxi(peak_count, visible_bodies.size())

func position_at(body: Corpse, now: float) -> Vector3:
	var sink := smoothstep(0.0, float(config.sink_seconds), now - body.sink_at)
	return body.at - Vector3.UP * (sink * body.height * float(config.sink_depth_in_heights))

func build_batch(key: String) -> Units3D.Batch:
	if models != null and models.models.has(key):
		var model := models.models[key]
		return Units3D.Batch.new(self, model.corpse_mesh, model.corpse_material, false)
	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	quad.size = Vector2(1.15, 0.82)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.albedo_texture = bones
	material.albedo_color = Color("#afbaa8") if key == "bones0" else Color("#d1b693")
	return Units3D.Batch.new(self, quad, material, false)
