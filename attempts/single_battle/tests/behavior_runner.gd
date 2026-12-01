extends SceneTree
## T86 行为场景入口。
## 无头：godot --headless --path . --script res://attempts/single_battle/tests/behavior_runner.gd -- --scenario=B01
## 回放：godot --path . --script res://attempts/single_battle/tests/behavior_runner.gd -- --scenario=B01 --watch

const B01 = preload("res://attempts/single_battle/tests/scenarios/b01_no_standing.gd")
const B02 = preload("res://attempts/single_battle/tests/scenarios/b02_gate_crowd.gd")
const B03 = preload("res://attempts/single_battle/tests/scenarios/b03_closed_wall.gd")
const B04 = preload("res://attempts/single_battle/tests/scenarios/b04_giant_breach.gd")
const B05 = preload("res://attempts/single_battle/tests/scenarios/b05_assassin_highland.gd")
const B06 = preload("res://attempts/single_battle/tests/scenarios/b06_dispatch_ratio.gd")
const B07 = preload("res://attempts/single_battle/tests/scenarios/b07_mission_lock.gd")
const B08 = preload("res://attempts/single_battle/tests/scenarios/b08_archer_melee.gd")
const B09 = preload("res://attempts/single_battle/tests/scenarios/b09_rally.gd")
const B10 = preload("res://attempts/single_battle/tests/scenarios/b10_retreat_route.gd")
const B11 = preload("res://attempts/single_battle/tests/scenarios/b11_cave_permission.gd")
const B12 = preload("res://attempts/single_battle/tests/scenarios/b12_clash_parry.gd")

const U01 = preload("res://attempts/single_battle/tests/scenarios/u01_reassembly.gd")
const U02 = preload("res://attempts/single_battle/tests/scenarios/u02_stealth.gd")
const U03 = preload("res://attempts/single_battle/tests/scenarios/u03_sweep.gd")
const U04 = preload("res://attempts/single_battle/tests/scenarios/u04_gravefire.gd")
const U05 = preload("res://attempts/single_battle/tests/scenarios/u05_entrance.gd")
const C01 = preload("res://attempts/single_battle/tests/scenarios/c01_orders.gd")
const E01 = preload("res://attempts/single_battle/tests/scenarios/e01_assassin_climb.gd")
const E02 = preload("res://attempts/single_battle/tests/scenarios/e02_giant_ramp.gd")
const E03 = preload("res://attempts/single_battle/tests/scenarios/e03_highground_range.gd")
const E04 = preload("res://attempts/single_battle/tests/scenarios/e04_cliff_sweep.gd")
const E05 = preload("res://attempts/single_battle/tests/scenarios/e05_uphill_melee.gd")
const E06 = preload("res://attempts/single_battle/tests/scenarios/e06_cliff_charge.gd")
const W01 = preload("res://attempts/single_battle/tests/scenarios/w01_gate_priority.gd")
const W02 = preload("res://attempts/single_battle/tests/scenarios/w02_mass_contact.gd")
const W03 = preload("res://attempts/single_battle/tests/scenarios/w03_overtake.gd")
const W04 = preload("res://attempts/single_battle/tests/scenarios/w04_crowd_bounds.gd")
const W05 = preload("res://attempts/single_battle/tests/scenarios/w05_shield_line.gd")
const PATHING = preload("res://attempts/single_battle/tests/pathing_scenarios.gd")
const T121 = preload("t121_scenarios.gd")
const T122 = preload("t122_scenarios.gd")
const T124 = preload("t124_scenarios.gd")
const T128 = preload("t128_scenarios.gd")
const WATCH_DRIVER = preload("res://attempts/single_battle/tests/watch_driver.gd")
const SIEGE_FIXES = preload("siege_fixes_scenarios.gd")
const FEEDBACK = preload("res://attempts/single_battle/tests/feedback_scenarios.gd")
const JITTER = preload("jitter_scenarios.gd")
const STROBE = preload("strobe_scenarios.gd")
const ELEVATION_FIXTURE := "res://attempts/single_battle/tests/fixtures/elevation_test.json"
const ELEVATION_CASES := ["B05", "E01", "E02", "E03", "E04", "E05", "E06"]

const T118 := preload("t118_scenarios.gd")
const T120 := preload("t120_scenarios.gd")

const TABLE := {
	"B01": {"script": B01, "title": "1 亡魂 vs 1 盾兵：3 秒内接战，无站立超时", "seconds": 8.0},
	"B02": {"script": B02, "title": "10 亡魂挤过城门：不永久卡死，有其他路时改道", "seconds": 23.0},
	"B03": {"script": B03, "title": "城门关闭、墙未破：不穿墙，等待或改道", "seconds": 12.0},
	"B04": {"script": B04, "title": "巨人破可破墙：走到墙下、持续攻击、破口后通行", "seconds": 18.0},
	"B05": {"script": B05, "title": "刺客对高地弓兵：走崖壁、先杀弓兵、不纠缠盾兵", "seconds": 18.0},
	"B06": {"script": B06, "title": "小股佯攻：派兵与威胁成比例，其他战区保留最低驻防", "seconds": 4.0},
	"B07": {"script": B07, "title": "威胁阈值附近波动：任务锁定，不来回调动", "seconds": 20.0},
	"B08": {"script": B08, "title": "弓兵被近身：后撤或换近战，不站着被砍", "seconds": 6.0},
	"B09": {"script": B09, "title": "集结指令：2 秒内转向，到达后恢复自主", "seconds": 24.0},
	"B10": {"script": B10, "title": "攻占主堡：剩余守军走最短路去港口，不反击", "seconds": 12.0},
	"B11": {"script": B11, "title": "山洞权限：只有有权限的单位能走，容量满时排队", "seconds": 10.0},
	"B12": {"script": B12, "title": "拼刀和格挡：按规格第 7 节触发，进度差取绝对值", "seconds": 1.0},
	"U01": {"script": U01, "title": "丧尸倒伏四秒再起、驻敌阻止、每兵一次", "seconds": 10.0},
	"U02": {"script": U02, "title": "潜行避开锁定和威胁、首击秒杀后排、脱战三秒", "seconds": 10.0},
	"U03": {"script": U03, "title": "攻城五倍伤害、三敌触发扇形横扫、击落水中", "seconds": 1.5},
	"U04": {"script": U04, "title": "巫妖维持射距、冥火弹范围眩晕与冲锋中断", "seconds": 7.0},
	"U05": {"script": U05, "title": "部署出场期间不可行动、不可被选为目标、不计威胁，刺客出场后潜行", "seconds": U05.DURATION},
	"N01": {"script": T120, "title": "四种亡灵的部署扣费与卡面一致", "seconds": 0.0},
	"N02": {"script": T120, "title": "冥火恢复曲线各阶段 30 秒恢复量为旧版的两倍", "seconds": 0.0},
	"C01": {"script": C01, "title": "固定步指挥、狂化与虚弱、两次上限", "seconds": 7.0},
	"E01": {"script": E01, "title": "刺客绕盾墙并双向攀崖，攀爬中潜行禁攻", "seconds": 18.0},
	"E02": {"script": E02, "title": "巨人跨层走坡道", "seconds": 16.0},
	"E03": {"script": E03, "title": "高地弓兵和巫妖命中基础射程外的低地目标", "seconds": 4.0},
	"E04": {"script": E04, "title": "巨人横扫击下陆地悬崖，落地伤害与眩晕", "seconds": 2.0},
	"E05": {"script": E05, "title": "坡道仰攻降低近战攻速", "seconds": 0.0},
	"E06": {"script": E06, "title": "骑兵冲锋击退造成坠崖", "seconds": 2.0},
	"W01": {"script": W01, "title": "十名丧尸先挤到城门，巨人及时到门开砸，两侧留有攻击位", "seconds": 17.0},
	"W02": {"script": W02, "title": "正面接触按体重分摊，巨人位移至多为丧尸的三成", "seconds": 1.5},
	"W03": {"script": W03, "title": "刺客排队半秒后侧移，三秒内超过巨人", "seconds": 3.0},
	"W04": {"script": W04, "title": "水边绕行和关闭城门处让位，路径合法且避开敌人", "seconds": 4.0},
	"W05": {"script": W05, "title": "巨人携丧尸顶开盾兵阵线，禁用横扫和击退", "seconds": 5.5},
	"W06": {"script": T122, "title": "拉弓受击打断，硬直结束后重拉", "seconds": 0.0},
	"W07": {"script": T122, "title": "被近身的弓兵先后撤，撤不开则弱近战", "seconds": 0.0},
	"W08": {"script": T122, "title": "枪兵移动中禁攻，停步架枪 0.6 秒", "seconds": 0.0},
	"W09": {"script": T122, "title": "枪兵先手克巨人，架枪反刺打断冲锋", "seconds": 0.0},
	"W10": {"script": T122, "title": "盾兵转身每秒最多 180 度，背面承受全伤", "seconds": 0.0},
	"W11": {"script": T122, "title": "骑兵过窄坡禁冲锋，开阔地冲锋后硬直", "seconds": 0.0},
	"A01": {"script": T122, "title": "守军目标锁定与切换分差", "seconds": 0.0},
	"H01": {"script": T122, "title": "支援清场 6–8 秒后回原岗位", "seconds": 0.0},
	"H02": {"script": T122, "title": "回防途中交战，击杀后继续回防", "seconds": 0.0},
	"H03": {"script": T122, "title": "原岗失守，改去最近的己方战区", "seconds": 0.0},
	"F01": {"script": FEEDBACK, "title": "反馈开关不改变三个种子的完整战斗结果", "seconds": 0.0},
	"F02": {"script": FEEDBACK, "title": "同一步 200 次死亡时粒子池遵守上限并全部回收", "seconds": 0.0},
	"F03": {"script": FEEDBACK, "title": "城门与可破墙分级，破口震动不影响逻辑镜头", "seconds": 0.0},
	"F04": {"script": FEEDBACK, "title": "普通小伤不变色，重击、低血量、倒地和击飞共用 0.5 秒节流", "seconds": 0.0},
	"F05": {"script": FEEDBACK, "title": "固定种子混战中一秒变色至少三次的单位占比不超过 5%", "seconds": 0.0},
	"P01": {"script": T121, "title": "开局和选卡 2 秒后均无部署底色", "seconds": 0.0},
	"P02": {"script": T121, "title": "选卡淡入、停留与淡出，切卡立即替换区域", "seconds": 0.0},
	"P03": {"script": T121, "title": "点击禁区时重播部署底色并保留禁区闪烁", "seconds": 0.0},
	"P04": {"script": PATHING, "title": "20 名丧尸由海滩向城门推进，开阔地横向散开至少 6 格", "seconds": 10.0},
	"P05": {"script": PATHING, "title": "守军沿墙行军，距墙不到 0.5 格的单位帧占比至多 10%", "seconds": 4.0},
	"P06": {"script": PATHING, "title": "开阔地斜向行军，平均每秒转角低于基线的一半", "seconds": 4.0},
	"V01": {"script": preload("visual_scenarios.gd"), "title": "200 单位混战，逐帧模型倾斜至多 20 度", "seconds": 0.0},
	"V02": {"script": preload("visual_scenarios.gd"), "title": "两方死亡模型回收、守军留血迹、亡灵复活实例独立", "seconds": 0.0},
	"V03": {"script": preload("visual_scenarios.gd"), "title": "三个种子的完整战报与固定基准、1×、2× 一致", "seconds": 0.0},
	"G01": {"script": SIEGE_FIXES, "title": "海滩攻门、破口通行", "seconds": 40.0},
	"G02": {"script": SIEGE_FIXES, "title": "偏好索敌与巨人受围", "seconds": 1.0},
	"G03": {"script": SIEGE_FIXES, "title": "视野内就近攻击", "seconds": 0.5},
	"G04": {"script": SIEGE_FIXES, "title": "外岗回援与门外夹击", "seconds": 10.0},
	"G05": {"script": SIEGE_FIXES, "title": "城内空地仅允许刺客部署", "seconds": 0.0},
	"G06": {"script": SIEGE_FIXES, "title": "三组种子的倍速结果一致", "seconds": 0.0},
	"J01": {"script": JITTER, "title": "灰潮港码头、海面与船体的重叠表面无深度冲突", "seconds": 0.0},
	"J02": {"script": JITTER, "title": "城门前 40 单位近战，相邻位移步不反复折返", "seconds": 10.0},
	"J03": {"script": JITTER, "title": "城门前模型转身，半秒内同目标无大角度折返", "seconds": 10.0},
	"J04": {"script": JITTER, "title": "100 单位走坡道、台阶与桥面，逐帧足底离地误差", "seconds": 10.0},
	"J05": {"script": JITTER, "title": "两列各 20 人在开阔地接敌，五秒后混战宽度与参与率", "seconds": 18.0},
	"K01": {"script": STROBE, "title": "200 单位混战十秒逐帧取样，屏幕平均亮度跳变率 ≤ 0.5 次/秒", "seconds": 10.0},
	"R01": {"script": T120, "title": "狂化地环、范围内外身体叠色与恢复", "seconds": 0.0},
	"K02": {"script": STROBE, "title": "同帧受击变色至多 24 个单位，变色不提亮", "seconds": 0.0},
	"K03": {"script": STROBE, "title": "开战 0、1、5、20 秒，冥火足够的四张卡完整显示", "seconds": 20.0},
	"K04": {"script": STROBE, "title": "部署卡消耗四舍五入为整数，实际消耗保持原值", "seconds": 0.0},
	"D01": {"script": T118, "title": "亡灵倒地后连续溶解、冥火粒子与模型回收", "seconds": 0.0},
	"D02": {"script": T118, "title": "守军血迹贴地、避水、保留淡出和批次上限", "seconds": 0.0},
	"O01": {"script": T118, "title": "整图与近景下单个墙段或主堡透明、延迟恢复", "seconds": 0.0},
	"O02": {"script": T118, "title": "队列沿城墙移动十秒时每个物体切换间隔至少一秒", "seconds": 10.0},
	"S01": {"script": T118, "title": "倍速按钮与 Tab 分别将固定步模拟速度切换到 2× 并恢复 1×", "seconds": 0.0},
	"L01": {"script": T124, "title": "四层台地连通、鹰岩唯一入口与海面部署", "seconds": 0.0},
	"L02": {"script": T124, "title": "鹰岩高处弓手的崖脚死角", "seconds": 0.0},
	"L03": {"script": T124, "title": "光束角度确定性、察觉保留与层高限制", "seconds": 0.0},
	"L04": {"script": T124, "title": "占领油库后熄灯、夺回后继续衰减、岬顶胜利", "seconds": 0.0},
	"L05": {"script": T124, "title": "木栅受击破坏并打通之字坡", "seconds": 0.0},
	"L06": {"script": T124, "title": "东湾佯攻调出驻屯所预备队并触发回防", "seconds": 0.0},
	"L07": {"script": T124, "title": "纯丧尸受阻、巫妖助攻破栅、洞线夺油进入岬顶", "seconds": 0.0},
	"L20": {"script": T128, "title": "完整长坡阵地守住 30 名正面冲坡丧尸", "seconds": 60.0},
	"L21": {"script": T128, "title": "完整长坡阵地守住两名巨人和 10 名丧尸", "seconds": 60.0},
	"L22": {"script": T128, "title": "三名巫妖从坡脚压制枪阵，丧尸 60 秒内抵达木栅", "seconds": 60.0},
	"L23": {"script": T128, "title": "每队灯塔弓兵附近都有等量以上的步兵", "seconds": 0.0},
}

var args := {}
var selected: Array = []
var strict := false


func _initialize() -> void:
	call_deferred("run")


func parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			continue
		var parts: PackedStringArray = arg.substr(2).split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	strict = args.has("strict")
	if args.has("scenario"):
		for id in str(args.scenario).split(",", false):
			selected.append(id.strip_edges().to_upper())
	elif args.has("all"):
		selected = TABLE.keys()
	else:
		selected = TABLE.keys()


func run() -> void:
	parse_args()
	if args.has("list"):
		for id in TABLE:
			print("%s  %s" % [id, TABLE[id].title])
		quit(0)
		return
	if selected.is_empty():
		printerr("没有选中场景。用 --scenario=B01 或 --all。")
		quit(2)
		return
	for id in selected:
		if not TABLE.has(id):
			printerr("未知场景: " + id)
			quit(2)
			return
	if args.has("render-k01"):
		if DisplayServer.get_name() == "headless" or selected != ["K01"]:
			printerr("--render-k01 需要窗口渲染，并且只运行 --scenario=K01")
			quit(2)
			return
		var scenario := STROBE.new()
		scenario.configure("K01", TABLE.K01.title, TABLE.K01.seconds, args)
		await scenario.run_rendered(root)
		scenario.print_result()
		var passed := scenario.failures.is_empty()
		scenario.dispose()
		quit(0 if passed else 1)
		return
	if args.has("watch"):
		if selected.size() != 1:
			printerr("--watch 一次只能回放一个场景，请用 --scenario=Bxx。")
			quit(2)
			return
		start_watch(selected[0])
		return
	run_headless()


func run_headless() -> void:
	print("T86 behavior scenarios · %d selected · headless" % selected.size())
	var failed := 0
	for id in selected:
		var info: Dictionary = TABLE[id]
		var scenario = info.script.new()
		scenario.configure(id, info.title, float(info.seconds), args, fixture_for(id))
		scenario.run_headless()
		scenario.print_result()
		if not scenario.failures.is_empty():
			failed += 1
		scenario.dispose()
	print("T86 SUMMARY: %d passed, %d failed, %d total" % [selected.size() - failed, failed, selected.size()])
	if strict and failed > 0:
		quit(1)
	else:
		quit(0)


func start_watch(id: String) -> void:
	var info: Dictionary = TABLE[id]
	if info.script == T121:
		printerr("P01–P03 为无头场景，窗口取证使用 --capture=t121")
		quit(2)
		return
	if info.script == T122:
		printerr("T122 场景用无头验证")
		quit(2)
		return
	if id in ["G02", "G03", "G04", "G05", "G06"]:
		printerr("G02–G06 为无头场景，窗口取证使用 --capture=t114")
		quit(2)
		return
	if info.script == FEEDBACK:
		printerr("F01–F05 为无头场景，窗口预设使用 --capture=t107 或 --capture=t109")
		quit(2)
		return
	if info.script == T118:
		printerr("D01–D02、O01–O02、S01 的窗口取证使用 --capture=t118")
		quit(2)
		return
	if info.script == STROBE:
		printerr("K01–K04 的窗口取证使用 --capture=t117，亮度检查使用 --scenario=K01 --render-k01")
		quit(2)
		return
	var scenario = info.script.new()
	scenario.configure(id, info.title, float(info.seconds), args, fixture_for(id))
	scenario.build()
	if scenario.w == null:
		printerr("场景未能建立模拟世界")
		quit(2)
		return
	var driver = WATCH_DRIVER.new()
	root.add_child(driver)
	driver.start(scenario, args)
	print("T86 WATCH %s · %s" % [id, info.title])
	print("窗口回放中；关闭窗口退出。可用 --speed=2 加速。")


func fixture_for(id: String) -> String:
	if id in ELEVATION_CASES:
		return ELEVATION_FIXTURE
	return PATHING.MAP_FIXTURE if TABLE[id].script in [PATHING, SIEGE_FIXES] else ""
