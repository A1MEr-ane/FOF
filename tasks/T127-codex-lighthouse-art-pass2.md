---
id: T127
title: 灯塔地图第二轮：改成大陆伸出的岬角（不再是岛）、长坡、光束重做、崖壁海岸去方块、帧率 55
owner: codex
status: queued
branch: codex/t127-lighthouse-art2
worktree: ../FOF-t127
allowed: [attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege_map.gd, docs/map-lighthouse.md, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/units3d/, attempts/single_battle/fx/, attempts/single_battle/tests/, tools/verify/single_battle.sh, reports/agents/]
forbidden: [attempts/single_battle/map_style/full_*.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_swordsman.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_bot.gd, attempts/single_battle/siege_params.json, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 480
escalate_if: [需要改单位行为代码或 siege_params.json, 灰潮港画面或测试受影响, 改地形后任一路线走不通]
---

## 背景
T126 已合并（`map_style/lighthouse_art/`），截图 `shots/t126/01–08`。目标图仍是 `art/map/lighthouse/01-overview.png`、`02-headland-close.png`、`03-beach-eagle-close.png`。

**用户 2026-12-01 反馈（原话）**："为什么地图棱角这么分明，作为岛很不自然，而且灯塔的光看着也很奇怪。可以设定为岸边突出的一小块地图，灯塔后面是森林或者码头。"
本卡先做第 0 节（地形改形）和第 0.5 节（光束重做），再做后面的美术项。数值、单位行为不改（守军编制和冥火在下一张卡 T128）。

## 0. 地形改形：大陆伸出的岬角（最重要，可以改 lighthouse.json 的 map 段）
现在 `land_rects` 拼出的是一座四面环海的矩形岛，北边树林后面也是海，台地之间还有几块方形"海坑"（如东湾上方、渔村下方的深色方块）。改成：
- **北边是大陆**：地图北缘整条（含西北、东北角）连到画面外，深色森林一直铺到画面边缘之外，不出现北侧海岸线和崖底的海。增援出生点 `reinforcement_spawn` 在北缘，画一条从森林里出来的土路。灯塔背后（北/东北）是森林；岬顶院子东侧或东北可以加一个小补给码头（木栈桥伸进东侧海里，视觉即可）。
- **岬角向南伸进海里**：海只在西、南、东三面。整体轮廓是一块不规则的半岛：西滩、渔村台地、东湾逐级下降到南面海岸。外轮廓用多边形或更多小矩形逼近，不要整齐直角；凸出的岩嘴、内凹的小海湾都可以。
- **填掉所有内部海坑**：两个台地之间的非可走格改成陆地上的不可走岩坡/崖壁（`blocked_rects` 或新的 rock 标记），视觉上是岩石，不是水。
- **长坡**：中层平台（L2）到岬顶院子（L3）的通道改成一条明显的长坡：长 10–12 格、宽 3 格，沿崖壁斜上，坡顶仍是之字坡木栅（gate）。这是守军的关键防线，下一张卡会让枪兵守在这里。坡两侧是陡崖（只有坡能走）。
- 其他关键点（三个部署点、海蚀洞两端、油库、鹰岩、东崖哨、驻屯所、渔屋、灯塔）的相对位置和路线结构保持；坐标可以随轮廓微调。改坐标后同步 `zones`、`routes`、`garrisons` 的 anchor、`deploy_points`、`phase_b`、`lighthouse` 段，保证三条路线（main / cove / cave_oil）机器人都还能走到岬顶（只检查走得通，不看胜率）。
- 若 `siege_map.gd` 只认矩形，可以给它加多边形或格子掩码的读取（最小改动），或者继续用更多小矩形。改动写进 `docs/map-lighthouse.md`。
- 先出一张新布局的灰盒俯视图 `shots/t127/00-layout.png`（`--graybox`），再做美术。

## 0.5 光束重做
现状：灯室射出一根细硬直线，远处地面另铺一块扇形，二者不连贯；画面左侧还有一根孤立的细直线（预告线）。
- 俯视下光束是一个**从灯室出发、向外张开的柔和光楔**：起点就在灯室屏幕位置，越远越宽、越淡；中心亮、边缘软（羽化 ≥ 光楔宽度的 25%），没有任何硬边细线。
- 光楔落地处的光斑与光楔连成一体，照亮的地面显出草和路的本来颜色（略提亮、去蓝）。光楔被高处崖边/建筑挡住的地方可以简单截断或减弱，不要求真实阴影。
- 灯室本身有一团大而软的暖色光晕。
- 预告线：改成地面上光楔前沿一道柔和的淡色弧带（不是细直线），只在 1.5 s 内有亡灵将被扫到时出现。
- 熄灯后光楔、光晕全部消失，只剩暗红余烬和黑烟。
- 规则（扇形角度、范围、周期、判定）不变。

## 1. 去掉"方块感"（最重要）
现在整张图读起来是几个矩形拼在一起：崖线、海岸线都是笔直的长边和直角。
- **崖边与海岸轮廓**：视觉网格的崖顶边线和海岸线用低频噪声扰动（振幅 0.3–0.6 格，波长 3–6 格），转角做圆角/缺口，偶尔有凸出的岩嘴。只能向不可走的一侧扰动或在可走格内收不超过 0.3 格，碰撞不变。
- **崖壁面**：现在是均匀饱和的蓝紫竖条纹，像窗帘。改成：明度更低、饱和度降一半的灰紫/灰靛岩石；用 2–3 层不规则的横向岩层 + 断续竖裂隙 + 大块面的明暗（朝镜头的面亮、侧面暗）；崖顶一圈苔藓/草皮垂边（不规则长短）；崖脚堆碎石块（几何体，不只是贴图）。崖面高度方向下暗上亮的渐变。
- **沙滩**：现在是一整块平灰色板。改成暖灰褐，靠海边缘有湿沙深色带 + 断续白色泡沫线（复用海面泡沫思路），沙面上低频的明暗起伏和少量石子、海草。海岸线同样不规则。
- **海**：靠岸一圈浅色过渡（浅滩），远处更深；现在几乎没有浅滩层次。

## 2. 去掉方格噪点
- 草地上能看到一格一格的浅色方块（格子对齐的噪声），道路和屋顶有像素化的粗颗粒。全部改为世界坐标连续噪声（多八度、平滑插值），不要与格子对齐的色块。
- 草地：深苔绿基调，低频大色斑（偏黄绿/偏蓝绿）+ 稀疏草簇几何体或贴片 + 少量紫白小花点；靠路边和崖边草更稀。
- 道路：现在太宽、边缘是像素锯齿的团块。道路宽度收窄到可走坡道宽度附近（主路约 2–3 格视觉宽），边缘软、有碎石点缀和车辙两道深色线；路面用平滑噪声，不用像素颗粒。
- 屋顶：瓦片做成规整的横排瓦（法线/明暗条纹），而不是随机色块噪点。

## 3. 灯塔是地标，要高
- 现在灯塔只比民房高一点。塔身加高到约现在的 2 倍（顶部灯室在全景镜头里应接近或超出北缘树线），塔身略收分（下粗上细），红白横纹 3 段，石基更宽，灯室有金属顶盖和尖顶避雷针，回廊栏杆清晰。
- 灯室暖光加一个大而软的光晕（屏幕空间或面片），全景里一眼看到。光束起点对齐新灯室高度；地面光斑位置不变（规则不变）。
- 弓手站在回廊上（若单位的模拟高度不能改，至少在灯塔基座旁做一个有台阶的木平台作为视觉解释，弓手站位处视觉合理即可，不要让弓手悬空或埋在塔身里）。

## 4. 坡道与通道
- 西侧鹰岩窄坡、渔村东侧坡道现在是灰色的条纹盒子。改成：岩石凿出的台阶（每级一个小几何体，两侧有岩石护边）或木栈道（木板 + 扶手），和概念图一致；之字坡两段做石砌护墙的土坡。
- 东湾石阶：真实台阶几何。

## 5. 氛围
- 灯笼光斑现在是方形边缘的暖色块，改成圆形软边光斑。
- 整体加一层很淡的远景雾（边缘海面和北缘树林更暗更蓝），让中心战场更亮。
- 屋顶颜色收敛：红/橙两种，饱和度略降；窗光保留。

## 6. 性能（必须）
`full_map_benchmark.gd -- --feedback-stress --map=lighthouse` 当前 52 fps，目标 ≥ 55（Lead 图形会话复测）。几何细节增加的同时要合批：静态部件按材质合成少量 MultiMesh 或合并网格；碎石、草簇用 MultiMesh；树用 MultiMesh。报告给出 draw call、顶点数前后对比，并说明主要瓶颈（可以用 `--feedback-stress` 期间的 Performance monitor 打印 draw calls / primitives）。如果 3D 小兵渲染是主要瓶颈，可在 `units3d/` 和 `battle_units3d.gd` 里做 LOD 或合批，但不改模型外观。

## 7. 验收
- `tools/verify/single_battle.sh` 退出 0。
- 截图 `--map=lighthouse --capture=t127` 输出到 `shots/t127/`：00 灰盒布局 + T126 同样的 8 个机位（机位按新布局调整），外加 09 长坡近景。若沙箱打不开窗口，写明，Lead 来跑。
- 机器人三条路线各跑种子 1–3，报告是否能走到岬顶（不看胜负）。
- 报告写明与概念图对比还差什么。
