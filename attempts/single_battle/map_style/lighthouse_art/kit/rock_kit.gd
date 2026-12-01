extends RefCounted
## Each ring is shared by its neighbouring planes. The normals split at the edges.

const MOONLIT := preload("moonlit.gdshader")
const LIBRARY := "res://attempts/single_battle/map_style/lighthouse_art/kit/rock_meshes.tres"
const COLUMNS := &"岩柱"
const BOULDERS := &"大石"
const LEDGES := &"岩檐"
const RUBBLE := &"碎石"
const SOD := &"苔帽"
const STONE := [Color("#9690a9"), Color("#8589a8"), Color("#9086a3"), Color("#838097")]
const MOSS := [Color("#708a4c"), Color("#829450"), Color("#597c51")]
# sides, width, height, depth, crown tilt, crown drift, stratification
const FORMS := {
	COLUMNS: [
		[7, 0.98, 2.54, 0.92, Vector2(0.23, -0.18), Vector2(-0.10, 0.02), 0.52],
		[6, 1.00, 3.08, 0.83, Vector2(-0.14, 0.25), Vector2(0.11, -0.06), 0.33],
		[8, 0.86, 2.96, 0.88, Vector2(0.33, 0.02), Vector2(-0.14, 0.06), 0.67],
		[7, 0.91, 3.29, 0.79, Vector2(0.18, 0.39), Vector2(0.08, -0.13), 0.47],
		[8, 1.09, 2.63, 0.88, Vector2(-0.26, -0.21), Vector2(0.13, 0.06), 0.61],
	],
	BOULDERS: [
		[6, 1.00, 0.74, 0.88, Vector2(0.10, -0.21), Vector2(-0.09, 0.07), 0.54],
		[7, 1.15, 0.59, 0.95, Vector2(-0.12, 0.18), Vector2(0.09, 0.02), 0.44],
		[8, 0.98, 0.85, 1.03, Vector2(0.10, 0.16), Vector2(0.03, -0.06), 0.62],
		[6, 1.27, 0.65, 0.83, Vector2(-0.15, -0.09), Vector2(-0.10, -0.06), 0.58],
	],
	LEDGES: [
		[7, 1.47, 0.33, 0.91, Vector2(0.03, -0.08), Vector2(-0.05, 0.03), 0.48],
		[8, 1.66, 0.40, 0.86, Vector2(-0.06, 0.08), Vector2(0.10, -0.02), 0.60],
	],
	RUBBLE: [
		[5, 0.40, 0.27, 0.32, Vector2(0.07, 0.04), Vector2(0.01, -0.03), 0.38],
		[6, 0.45, 0.22, 0.28, Vector2(-0.04, 0.04), Vector2(-0.03, 0.02), 0.50],
		[5, 0.31, 0.29, 0.36, Vector2(0.06, -0.05), Vector2(0.04, 0.01), 0.61],
	],
	SOD: [
		[7, 1.09, 0.25, 0.92, Vector2(0.03, -0.08), Vector2(0.05, -0.03), 0.42],
		[8, 1.17, 0.29, 1.03, Vector2(0.06, 0.11), Vector2(-0.04, 0.02), 0.53],
		[6, 0.98, 0.22, 0.97, Vector2(-0.04, 0.09), Vector2(0.04, 0.05), 0.48],
	],
}

var material := ShaderMaterial.new()
var models: Dictionary[StringName, Array] = {}


func _init() -> void:
	material.shader = MOONLIT
	var rng := RandomNumberGenerator.new()
	rng.seed = 131017
	for kind: StringName in FORMS:
		var variants: Array[ArrayMesh] = []
		for i in FORMS[kind].size():
			var moss := kind == SOD
			var palette := MOSS if moss else STONE
			var pigment: Color = palette[i % palette.size()]
			var piece := make_piece(FORMS[kind][i], pigment, moss, rng)
			piece.resource_name = "%s %02d" % [kind, i + 1]
			variants.append(piece)
		models[kind] = variants


static func load_models() -> Dictionary:
	var library := load(LIBRARY) as Resource
	return library.get_meta(&"models")


func make_piece(form: Array, pigment: Color, moss: bool, rng: RandomNumberGenerator) -> ArrayMesh:
	var sides: int = form[0]
	var size := Vector3(form[1], form[2], form[3])
	var tilt: Vector2 = form[4]
	var drift: Vector2 = form[5]
	var tall := size.y > 2.0
	if tall:
		drift *= 1.46
	var seam: float = form[6]
	var bevel := minf(0.11, size.y * 0.22)
	var phases := rng.randf() * TAU
	var rings: Array[PackedVector3Array] = []
	var heights := [0.0, bevel, size.y * seam, size.y - bevel, size.y]
	var scales := [0.68, 0.92, 1.0, 0.90, 0.70]
	if moss:
		scales = [0.86, 1.00, 0.96, 0.81, 0.66]
	for level in heights.size():
		rings.append(PackedVector3Array())
	for i in sides:
		var angle := phases + TAU * (i + rng.randf_range(-0.14, 0.14)) / sides
		var radial := Vector2.from_angle(angle) * rng.randf_range(0.88, 1.12)
		var edge := radial * Vector2(size.x, size.z) * 0.5
		var droop := (0.042 + 0.061 * sin(angle * 2.0 + phases)) if moss else 0.0
		var twist := Vector2.from_angle(angle + 0.55) * (rng.randf_range(-0.14, 0.10) if tall else rng.randf_range(-0.086, 0.069))
		for level in rings.size():
			var y: float = heights[level]
			var t := y / size.y
			var p := edge * float(scales[level]) + drift * t
			if level == 2:
				p += twist * size.x
				if tall:
					p += Vector2(-drift.y, drift.x) * 0.52
			# Crown vertices share a single tilted plane. The lower fringe dips in and out.
			var slant := (p - drift).dot(tilt)
			rings[level].append(Vector3(p.x, y + slant * t - droop * (1.0 - t), p.y))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom := pigment.darkened(0.33 if not moss else 0.44)
	var crown := pigment.lerp(Color("#d0bc8d"), 0.21 if moss else 0.17)
	for i in sides:
		var next := (i + 1) % sides
		for level in range(1, rings.size()):
			var lower := rings[level - 1]
			var upper := rings[level]
			var pigments := [bottom, pigment.darkened(0.15), pigment, pigment.lightened(0.035), crown]
			var low: Color = pigments[level - 1]
			var high: Color = pigments[level]
			var variation := rng.randf_range(-0.077, 0.053)
			low = low.lerp(bottom if variation < 0.0 else crown, absf(variation))
			high = high.lerp(bottom if variation < 0.0 else crown, absf(variation))
			var a := lower[i]
			var b := lower[next]
			var c := upper[next]
			var d := upper[i]
			# A shared normal on the two triangles keeps the broad side readable.
			var normal := (c - a).cross(b - d).normalized()
			triangle(tool, a, b, c, normal, [low, low, high])
			triangle(tool, a, c, d, normal, [low, high, high])
	for i in range(1, sides - 1):
		var top := rings[-1]
		var normal := Vector3(-tilt.x, 1.0, -tilt.y).normalized()
		triangle(tool, top[0], top[i], top[i + 1], normal, [crown, crown, crown])
		var foot := rings[0]
		triangle(tool, foot[0], foot[i + 1], foot[i], Vector3.DOWN, [bottom, bottom, bottom])
	tool.index()
	tool.set_material(material)
	return tool.commit()


static func triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3, pigments: Array) -> void:
	var points := [a, b, c]
	for i in 3:
		tool.set_normal(normal)
		tool.set_color(pigments[i].srgb_to_linear())
		tool.add_vertex(points[i])
