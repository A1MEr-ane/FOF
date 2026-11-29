---
id: T95
title: 单局地图美术优化：夜战暗调加细节（暖光、雾、水面、地面、建筑）
owner: codex
status: queued
branch: codex/t95-map-art
worktree: ../FOF-t95
allowed: [attempts/single_battle/terrain/, attempts/single_battle/style_frame/, attempts/single_battle/battle_assets.gd, assets/models/terrain/, assets/textures/terrain/, tools/blender/terrain/, docs/terrain-art.md, reports/agents/]
forbidden: [attempts/single_battle/painted_field.gd, attempts/single_battle/siege*.gd, attempts/single_battle/camera/, attempts/single_battle/tests/, attempts/single_battle/units3d/, assets/models/units/, scripts/, proto/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [需要改模拟、镜头或部署代码（T94 正在改）, 整图视角加 300 单位时帧率低于 55, 要改建筑占地或碰撞（会影响部署判定）]
---

## 背景
用户看过 T93 整图截图，认为整张地图美术还要优化。方向【定】：**保留夜战暗调，加细节**。先看 `shots/t93/`（现状）、`docs/art-style.md`、`docs/world-r2.md`（夜战、冥火保密）。

## 现状的问题（Lead 审图）
- 地面是一大片均匀的灰绿，只有浅色路面，没有材质变化和杂物，像灰盒。
- 建筑是简单方块加城垛，没有手绘感，窗户只有一两点微光。
- 水面是平的深色，岸线只有一圈浅色描边，没有反光和浪。
- 整体灰蓝一片，没有光的焦点；冥火青绿和守军暖光都没撑起画面层次。

## 要做的
1. **光**：城里窗户、城门、塔楼、码头加火把和窗户的暖光（暖橙，小范围光池照亮周围地面），作为守军一侧的焦点；夜色整体保持冷暗。冥火青绿仍是画面中最亮、最饱和的颜色，暖光亮度要低于它。
2. **大气**：低处薄雾（海面、水洼上更浓），远处轻微加深；可选飘动的雾带。不能挡住单位的读图。
3. **水面**：月光反射的细碎高光、岸边浪线随时间动、码头和船在水里有倒影或暗影。
4. **地面**：草地、泥地、石板路、沙岸至少四种材质，用涂色或贴图混合；加杂物：石块、木桶、栅栏、残破的木车、草丛、墓碑或枯树，沿路和建筑边缘布置。
5. **建筑**：保持现有的占地和碰撞**不变**（T94 的部署禁放区依赖它们），只改外观：屋顶的瓦和檐、木梁、墙面的砖石起伏和污迹、旗帜、手绘感的墨线轮廓（与小兵墨线风格一致）。
6. **性能**：整图视角加上 T92 的 300 单位基准规模，平均帧率不低于 55。

## 文件分工
- `painted_field.gd` 归 T94（部署显示在里面）。你的改动放在 `terrain/`、`style_frame/` 的着色器和新节点里；如果确实需要在 `painted_field.gd` 里加一两行接入，写进报告的"需要 Lead 接入"，由 Lead 合并时加。

## 验收
- `tools/verify/single_battle.sh` 全过（只改外观，seed 7 结果应与改前一致）。
- 截图 `shots/t95/`：01-full-map、02-mid-zoom（城门一带）、03-close-zoom（码头或民房）、04-before-after（与 T93 同机位对比拼图）。截不了就写明。
- 做法写进 `docs/terrain-art.md`，作为以后其他地图的手册。
- 报告 `reports/agents/T95.md`，开头 YAML 摘要。
