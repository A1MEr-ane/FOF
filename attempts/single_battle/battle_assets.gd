extends RefCounted
## 通行布局的磁盘入口。独立地图和正式单局读取同一份数据。
const NAVIGATION := "res://attempts/single_battle/map_style/greytide_v2.json"
const LIGHTHOUSE := "res://attempts/single_battle/map_style/lighthouse.json"
const LEGACY_NAVIGATION := "res://attempts/single_battle/map_style/grey_tide.json"
const TERRAIN_SCENE := "res://attempts/single_battle/map_style/full_map.tscn"
const GREYTIDE_CAPTURES := ["t86", "t90", "t93", "t94", "t98", "t100", "t102", "t105",
	"t106", "t107", "t108", "t109", "t112", "t113", "t114", "t115", "t116", "t117", "t118", "t120", "t121"]

static func apply_terrain(params: Dictionary, args: Dictionary) -> String:
	var map_id: String = str(args.get("map", ""))
	var capture: String = str(args.get("capture", ""))
	var graybox := args.has("graybox")
	if args.is_empty():
		# 单局在灰盒模式下传入空字典，从命令行保留地图选择。
		var cli := OS.get_cmdline_user_args()
		graybox = cli.has("--graybox")
		if graybox:
			for arg in cli:
				if arg.begins_with("--map="):
					map_id = arg.get_slice("=", 1)
				elif arg.begins_with("--capture="):
					capture = arg.get_slice("=", 1)
	if map_id.is_empty():
		map_id = "greytide" if capture in GREYTIDE_CAPTURES else "lighthouse"
	var path := str(args.get("terrain", LIGHTHOUSE if map_id == "lighthouse" else NAVIGATION))
	if graybox and path != LIGHTHOUSE:
		return ""
	if not FileAccess.file_exists(path):
		return "找不到通行数据 " + path if args.has("terrain") else ""
	var doc = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not doc is Dictionary or int(doc.get("schema_version", 0)) != 1 or not doc.get("map") is Dictionary:
		return "通行数据需要 schema_version=1 和 map 对象 " + path
	for key in ["width", "depth", "land_rects", "wall_rects", "zones", "gate_rect", "weak_rect", "deployment_line", "routes", "port", "boat", "cave_a", "cave_b"]:
		if not doc.map.has(key):
			return "通行数据缺少 map." + key
	if not doc.map.zones is Array or doc.map.zones.is_empty():
		return "通行数据缺少战区"
	for zone in doc.map.zones:
		if not zone is Dictionary or not zone.has("id") or not zone.has("label"):
			return "通行数据战区需要 id 和 label"
	if not doc.get("phase_b") is Dictionary or not doc.get("deploy_points") is Dictionary or not doc.get("surfaces") is Array:
		return "通行数据缺少 phase_b、deploy_points 或 surfaces"
	var full_map := path in [NAVIGATION, LEGACY_NAVIGATION]
	if full_map and not ResourceLoader.exists(TERRAIN_SCENE, "PackedScene"):
		return "通行数据缺少地形场景 " + TERRAIN_SCENE
	merge(params.map, doc.map)
	merge(params.phase_b, doc.phase_b)
	merge(params.strategies.deploy_points, doc.deploy_points)
	params.map.surfaces = doc.surfaces
	if doc.map.has("lighthouse"):
		params.map.routes = doc.map.routes
		params.strategies.deploy_points = doc.deploy_points
		params.strategies.names = ["main", "cove", "cave_oil", "mixed"]
		params.view.camera_yaw = 0.0
		merge(params.structures, doc.structures)
		for kind in ["ghost", "assassin", "giant", "lich"]:
			params.units[kind].deploy_profile.allow_water = true
	if doc.has("garrisons"):
		params.garrisons = doc.garrisons
	if doc.has("reinforcement_spawn"):
		params.reinforcements.spawn = doc.reinforcement_spawn
	if full_map:
		params.view.terrain_scene = TERRAIN_SCENE
	return ""

static func merge(base: Dictionary, overlay: Dictionary) -> void:
	for key in overlay:
		if base.get(key) is Dictionary and overlay[key] is Dictionary:
			merge(base[key], overlay[key])
		else:
			base[key] = overlay[key]
