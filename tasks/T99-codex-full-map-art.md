---
id: T99
title: 整张单局地图按 T96 画风重做：平地、无登陆码头、建筑不封顶、更像月夜
owner: codex
status: queued
branch: codex/t99-full-map-art
worktree: ../FOF-t99
allowed: [attempts/single_battle/map_style/, assets/models/terrain/, assets/textures/terrain/, tools/blender/terrain/, docs/terrain-art.md, reports/agents/]
forbidden: [attempts/single_battle/siege*.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/terrain/, attempts/single_battle/camera/, attempts/single_battle/tests/, attempts/single_battle/units3d/, assets/models/units/, scripts/, proto/, tasks/, art/]
verify: tools/verify/verify.sh parse
retry_limit: 3
max_minutes: 300
escalate_if: [不封顶的建筑无法表达某种功能建筑（例如主堡）, 需要改单局模拟或地图数据]
---

## 背景
用户通过了 T96 的精致低模方向，同时提出三条修改（`docs/alignment-2026-11-28.md` 第 7 节最后一条）：不做码头、本图不做高低差、建筑不封顶。本任务把**整张灰潮外岛**按这个画风做出来，先在独立场景里完成；接进单局由后续任务做（T98 正在改单局代码）。

## 布局
- 读 `attempts/single_battle/terrain/grey_tide.json` 和 `siege_params.json` 里的战区、城墙、城门、建筑位置，**按同样的平面布局**摆放（坐标一致，以后接入时部署禁放区和寻路不用变）。
- **全部平地**：忽略 T97 加的高度层，地面只保留很小的自然起伏（≤0.15 个丧尸身高），不做悬崖和坡道。
- **不做码头**：登陆海岸是干净的沙滩。只保留主堡旁的**守军港**（一段短石岸加两三条撤离小船），因为守军撤离是玩法的一部分。

## 建筑：不封顶
目的：刺客刺杀、守军调动在任何建筑旁边都看得清楚。
- 民房、营房改成**院墙围起的露天院子**：矮墙（不超过约 1 个丧尸身高）、院里有桌椅、木箱、晾衣架、火堆这类可读的陈设。
- 塔楼改成**没有屋顶的塔台**：顶部是带墙垛的平台，弓兵站在上面看得见。
- 主堡：外圈城墙加露天内院，主楼可以是一座敞开的大厅（只有柱子和半截墙，或残缺的屋顶只盖住后半部分），内院必须完全看得见。
- 也可以用敞开的棚子、帐篷（只有顶布的一角）、残垣。
- 镜头在整体视角和中等缩放下，任何单位都不能被建筑完全遮住。

## 画风（沿用 T96，加两处修改）
- 倒角、块面大、高饱和、玩具模型般干净，同 T96。
- **更像月夜**：整体色调往蓝紫偏一档，天光和暗部更冷；水面加一条月光反射的高光带和零星闪光；可以加少量萤火或灯笼光点。亮度保持 T96 的可读性，不要变暗。
- 窗户、火堆、火把的暖光仍是第一强调色；冥火青绿只属于亡灵。

## 验收
- 场景 `attempts/single_battle/map_style/grey_tide_full.tscn`，截图入口同 T96 的 `-- --capture --out=<dir>`。
- 截图 `shots/t99/`：01-overview（整体视角，与单局默认机位一致）、02-mid（城门一带）、03-close（主堡内院）、04-courtyard（一个院子，里面放几只丧尸和守军，证明看得见）。截不了就写明，Lead 会补拍。
- 帧率：整图加 300 个单位，平均 ≥ 55 帧，报告里写数据或写明没测。
- `docs/terrain-art.md` 补"不封顶建筑""月夜色调"两节。
- 报告 `reports/agents/T99.md`，开头 YAML 摘要；最后确认 `git status` 干净。
