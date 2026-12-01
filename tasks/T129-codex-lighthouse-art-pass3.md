---
id: T129
title: 灯塔地图第三轮：帧率回到 55、光束真正柔和、台地去方块
owner: codex
status: queued
branch: codex/t129-lighthouse-art3
worktree: ../FOF-t129
allowed: [attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/units3d/, attempts/single_battle/fx/lighthouse_*, attempts/single_battle/tests/full_map_benchmark.gd, attempts/single_battle/tests/lighthouse_*, reports/agents/]
forbidden: [attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege_map.gd, attempts/single_battle/siege*.gd, attempts/single_battle/siege_params.json, attempts/single_battle/map_style/full_*.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/hud/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 420
escalate_if: [需要改 lighthouse.json 或任何模拟代码, 灰潮港画面或测试受影响]
---

## 背景
T127 已合并：岬角、北缘森林、长坡都有了。Lead 在图形会话的实测和截图（`shots/t127/01–09`）发现三个问题。
**本卡和 T128 并行**。T128 负责改 `lighthouse.json`（守军编制）和模拟代码，本卡一律不碰。地形格子、碰撞、坡道都不变，只改视觉网格、着色器和渲染。

## 1. 帧率（最重要）
`godot --path . --script res://attempts/single_battle/tests/full_map_benchmark.gd -- --feedback-stress --map=lighthouse` 的实测：T126 是 52 fps，T127 是 **44.74 fps**，目标 **≥ 55**。
- 先定位。在 benchmark 里加一个可选参数 `--perf-breakdown`，用 `RenderingServer.get_rendering_info` 打印每帧的 draw call、物体数、图元数。再分别关掉地图装饰、光束、单位、海面，各测一次，报告列出每项的帧时间占比。
- T127 新增的地图几何：surface 从 33 增到 39，还有森林、碎石、礁石、栏杆、灯火这些实例。按材质合并，静态的全部做成 MultiMesh 或合并网格；看不见的部分（画面外的森林深处、崖壁背面）不要生成。
- 透明物体要少。光楔、光晕、雾、灯笼光斑这些透明面片会大量叠画，尽量合并成一两张面片，或者改成在地面着色器里直接算（例如光斑和灯笼光写进 terrain.gdshader，用 uniform 数组传位置）。
- 如果单位渲染是主要瓶颈，可以给 `units3d/` 和 `battle_units3d.gd` 加 LOD 或合批，但不改模型外观。
- 沙箱打不开图形窗口时，用无头的 draw call 和顶点数作为代理指标，在报告里写明；最终帧率由 Lead 复测。

## 2. 光束：真正柔和
现状（见 `05-beam-on-village.png`）：光楔是一个硬边三角形，左边一条亮细线从灯室一直拉到地面，右边也是直边，像一块贴纸。
- 光楔横截面的亮度用平滑函数从中心衰减到边缘：`smoothstep` 衰减，边缘透明度为 0，不出现任何可见的直边或细线。纵向从灯室往外逐渐变淡，到地面光斑处和光斑自然连上。
- 把空中光楔和地面光斑看成一个整体：地面光斑同样是软边，中心提亮、去蓝，显出草和路的本来颜色。
- 灯室光晕要柔和，不要出现一圈白色硬环（`01-overview.png` 里灯室顶部现在有一道白色硬环）。
- 预告弧照旧，也要软边。
- 验收：把 05 号截图放大到光楔边缘，看不出任何连续的硬边像素。

## 3. 台地和崖线去方块
现状（见 01、09）：
- 台地顶面有很多矩形的色块分区，明暗分界都是笔直的横线和竖线，例如长坡左右两侧的草地、渔村中层台地。这些分区要么去掉，要么改成跟世界坐标连续噪声混合的柔和过渡（过渡宽度不少于 3 格），看不出矩形。
- 崖线现在是一段一段的直线，接头处有错位。崖顶轮廓要连续：一条用噪声扰动过的折线或样条，转角处做圆角，不要有错位的台阶。
- 西缘和东缘的海岸崖是一级一级的方块台阶（01 左侧 y=380–650、右侧 y=130–550），改成连续、不规则的岩岸轮廓。
- 地图左上角和右上角各有一块深色竖板（01 的左上 x<90, y<150 和右上），这是错误的崖壁面，删掉，用森林盖住。
- 只改视觉网格。轮廓可以向不可走一侧外扩，或在可走格内收不超过 0.3 格。

## 4. 验收
- `tools/verify/single_battle.sh` 退出 0。
- 截图 `godot --path . res://attempts/single_battle/main.tscn -- --map=lighthouse --capture=t129` 输出 01–09 到 `shots/t129/`，另加 10：光楔边缘的放大图。如果沙箱打不开窗口，写明，Lead 来跑。
- 报告给出帧率分项表（前后对比）。
