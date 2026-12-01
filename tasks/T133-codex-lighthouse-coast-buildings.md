---
id: T133
title: 灯塔低模第三轮：海岸线去锯齿、建筑做大做厚、院子石板不规则
owner: codex
status: queued
branch: codex/t133-coast-buildings
worktree: ../FOF-t133
allowed: [attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/camera/, attempts/single_battle/fx/lighthouse_*, attempts/single_battle/tests/full_map_benchmark.gd, attempts/single_battle/tests/lighthouse_*, tools/blender/, docs/map-lighthouse.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege_params.json, attempts/single_battle/siege*.gd, attempts/single_battle/map_style/full_*.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/units3d/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 420
escalate_if: [需要改地形格子、碰撞或模拟代码, 灰潮港画面或测试受影响, 整图压力帧率低于 30]
---

## 背景
T131、T132 已合并：崖壁是岩柱块面，草地沙滩是三角面片，道路是几何条带（`shots/t132/01、09、10`）。用户方向："应该都是低模的环境……整个设计一点立体感都没有"。本卡收尾剩下的三处平面感。目标图仍是 `art/map/lighthouse/01-overview.png`。

## 1. 海岸线去锯齿
`shots/t132/01-overview.png` 底部和左下：沙滩与海水的交界还是一级一级的格子锯齿（y≈780–840、x≈100–1100），右下码头两侧也有。
- 沙滩外缘改成平滑的不规则曲线（噪声扰动的样条），向海一侧有一圈略低、略深的湿沙斜面网格入水，水边白沫贴着这条曲线。
- 只改视觉网格，可走范围不变；轮廓可向海外扩或在可走格内收不超过 0.3 格。

## 2. 建筑做大做厚
现在的房子、灯塔小屋在整图里只有小方块大小，屋顶是平涂的一块，像贴纸。
- 在不改占地格子的前提下，视觉上放大到占满自己的占地（必要时屋檐外挑 0.2–0.3 格），墙体加高。
- 低模化：屋顶做成有厚度的坡面（屋脊、山墙、檐口），瓦面用 2–3 条横向块面或顶点色条表现，不用贴图；墙角有木柱或石基，窗户发暖光；加烟囱、木桶、篱笆等小物（MultiMesh）。
- 灯塔塔身做 12–16 边的锥柱，红白条是几何分段，底座一圈石基。
- 单位在建筑后面时，`building_occlusion.gd` 的透视仍要生效。

## 3. 院子石板不规则
灯塔院子的石板（`shots/t132/09` 右上）是整齐的砖墙式网格，太规整。改成大小不一的不规则多边形石板，缝宽不一，边缘向草地散开、夹杂草皮，院子外轮廓不是矩形。

## 4. 验收
- `tools/verify/single_battle.sh` 退出 0。
- 整图压力 ≥ 30 fps（T132 合并后 Lead 实测 39.4）。
- 截图 `--capture=t133`（复用 00–10 机位，另加 11：渔村房屋近景）到 `shots/t133/`。沙箱打不开窗口就写明，Lead 来跑。
