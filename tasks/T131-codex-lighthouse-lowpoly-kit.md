---
id: T131
title: 灯塔地图改为真正的低模环境：石块套件随机组合、块面显纹理、崖壁有立体感
owner: codex
status: queued
branch: codex/t131-lowpoly-kit
worktree: ../FOF-t131
allowed: [attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/camera/, attempts/single_battle/fx/lighthouse_*, attempts/single_battle/tests/full_map_benchmark.gd, attempts/single_battle/tests/lighthouse_*, tools/blender/, docs/map-lighthouse.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege_params.json, attempts/single_battle/siege*.gd, attempts/single_battle/map_style/full_*.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/units3d/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 480
escalate_if: [需要改地形格子、碰撞或模拟代码, 灰潮港画面或测试受影响, 整图压力帧率低于 30 且合批后仍提不上来]
---

## 背景
**用户 2026-12-02 原话**："现在的问题是地图全是贴图，应该都是低模的环境，数种石块随机组合，纹路要显现而不是用灰白贴图。整个设计一点立体感都没有"

这和 `docs/alignment-2026-11-28.md` 第 7 节 11-29 定下的方向一致："圆润厚实的精致低模：倒角、块面大、高饱和、轮廓清楚，物件像玩具模型一样做工干净"，光照为"明亮的月夜"。

目标图：`art/map/lighthouse/01-overview.png`。看它的崖壁：一根根竖向的岩柱和大石块挤在一起，每块石头有明面和暗面，顶上压一圈苔藓草皮，脚下堆着碎石。我们现在的崖壁是一条平的灰色带子，草地、道路、沙滩都是贴图。

**核心原则**：形状和明暗由几何体块面产生，不靠贴图画纹理。贴图只允许用于极小的颜色抖动。地形格子、碰撞、高度判定都不变，只换视觉网格。

## 1. 石块套件（先做，首件）
- 用 Blender 脚本（放 `tools/blender/lighthouse_rock_kit.py`，命令 `blender -b -P ...`）或 Godot 里的程序化网格生成一套低模石块，导出到 `map_style/lighthouse_art/kit/`：
  - **崖壁岩柱** 4–5 种：竖向、高宽比约 2:1 到 4:1、6–10 个侧面、顶面倾斜、边缘有小倒角；
  - **大石块** 3–4 种：圆钝的多面体，块面大；
  - **石板/岩台** 2 种：扁平、可做崖顶的突出岩檐；
  - **碎石** 3 种：小块，堆在崖脚和路边；
  - **苔藓草皮帽** 2–3 种：盖在岩柱顶上、边缘下垂的不规则低模片。
- 每块石头顶点数控制在 30–150。平直着色（flat shading），颜色用顶点色：灰紫/灰靛为主，每块随机偏移色相和明度，顶面偏亮偏暖，底部偏暗。
- 先出一张套件预览 `shots/t131/00-kit.png`：所有部件一字排开，在游戏同样的光照下渲染。

## 2. 用套件拼崖壁和海岸
- 沿每一条崖线（台地边缘）按间距 0.6–1.2 格摆岩柱：随机选型、随机绕竖轴旋转、随机缩放 0.8–1.3、高度随崖高拉伸，相邻岩柱错开前后 0.1–0.4 格，让崖面凹凸不平。
- 崖顶盖苔藓草皮帽，偶尔伸出岩檐；崖脚堆 2–5 块碎石和大石块。
- 海岸：沙滩边缘和崖脚入海处摆大石块和礁石，海里散布礁石群。
- 用确定的随机种子，每次加载结果相同。
- 所有石块用 MultiMesh 按型号合批，一种型号一个 MultiMesh。

## 3. 光照让块面显出来
- 块面的明暗要清楚：一束固定方向的月光（从左上方来）照出明面和暗面，暗面和明面明度差 ≥ 30%。不想用实时光的话，在石块着色器里用固定光向量算 Lambert，加一层环境色和按高度的 AO（崖脚更暗）。
- 去掉 T127、T129 叠的那层整体灰雾，整体对比度提高：暗部更深，灯光光斑更暖更亮。夜色保持蓝紫调，但每个物件都看得清楚。

## 4. 地面也换成几何体
- **草地**：台地顶面网格加轻微起伏（不影响碰撞，视觉 ±0.05 格），顶点色做大块色斑；撒低模草丛、灌木团、小花丛（MultiMesh），离崖边越近越密，路边稀。
- **道路**：路面略低于草地 0.02–0.04 格，两边摆小石块描边，路面顶点色有车辙深浅。
- **沙滩**：低模起伏的沙面，散布小石块、贝壳和海草。
- **树**：北缘森林和台地上零散的树改成多层锥体的低模松树和圆团阔叶树（2–3 种，随机缩放、旋转）。

## 5. 镜头
- 让崖壁的立面能被看到：灯塔图的镜头俯角从 53° 降到 40–45°（加一个按地图覆盖的参数，放 `view_params.json` 或灯塔美术目录里，不改 `siege_params.json`）。镜头旋转和缩放照常工作。
- 高台背后的单位被崖壁挡住时，单位要有透出来的轮廓（`camera/building_occlusion.gd` 已有类似机制，可以复用）。
- 如果俯角降低以后点选或部署明显出错，保留 53°，在报告里说明原因。

## 6. 性能
- `godot --path . --script res://attempts/single_battle/tests/full_map_benchmark.gd -- --feedback-stress --map=lighthouse --perf-breakdown`：帧率 ≥ 30 即可（用户 2026-12-02："30帧就行，不强求60帧"）。画面质量优先，不必为了帧率砍细节，但仍要合批。报告给出 draw call 和顶点数前后对比。
- 合批手段：每种石块一个 MultiMesh；草丛、树同样处理；屏幕外的部分不生成；静态网格按材质合并。

## 7. 验收
- `tools/verify/single_battle.sh` 退出 0。
- 截图 `godot --path . res://attempts/single_battle/main.tscn -- --map=lighthouse --capture=t131` 输出到 `shots/t131/`：00 套件预览 + T129 的 01–09 机位 + 10 崖壁近景（能看清岩柱块面和苔藓帽）。沙箱打不开窗口就写明，Lead 来跑。
- 报告对照 `01-overview.png` 写明还差什么。
