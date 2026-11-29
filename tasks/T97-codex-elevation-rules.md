---
id: T97
title: 高低差规则进单局（灰盒）：悬崖、坡道、攀崖、居高临下、坠崖
owner: codex
status: queued
branch: codex/t97-elevation
worktree: ../FOF-t97
allowed: [attempts/single_battle/siege*.gd, attempts/single_battle/siege_params.json, attempts/single_battle/terrain/grey_tide.json, attempts/single_battle/painted_field.gd, attempts/single_battle/tests/, tools/verify/single_battle.sh, reports/agents/]
forbidden: [attempts/single_battle/map_style/, attempts/single_battle/units3d/, assets/, tools/blender/, scripts/, proto/, docs/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [规则之间冲突或数值让某个兵种完全失效, 需要改 units3d 或 map_style]
---

## 背景
用户决定高低差要**影响玩法**。规则写在 `docs/elevation.md`，按它实现；文档里标【议】的数值先用起步值，写进 `siege_params.json` 方便调。地图美术另有 T96 在独立场景里做，本任务用现有地图加灰盒高度，不追求好看，但层次要看得出来。

## 要做的
1. 地图数据里加 3 层高度和悬崖、坡道，布局按 `docs/elevation.md` 的"地图要求"：城门路线是主坡道，另有一条侧坡道，"松脊高地"做成弓兵守的 2 层高地，留一段刺客捷径悬崖。现有的 `cliff_entry/cliff_exit` 可以并进来。
2. 寻路：悬崖不可通行，坡道可通行；刺客可攀崖（约 2 秒一层，攀爬中不出手、保持潜行）；巨人只走坡道。
3. 战斗：远程居高临下射程加成，坡道仰攻攻速惩罚，越过崖边坠落（眩晕、少量伤害）。
4. 部署：禁放区规则不变，各层陆地都能放；自动部署适应新地形。
5. 行为测试：新增至少 4 个场景——刺客攀崖绕过盾墙、巨人走坡道不爬崖、高地弓兵射程更远、巨人崖边横扫把守军扫下去。原有 17 项仍须通过（判定标准不改，地形变了导致的必要调整写进报告）。

## 验收
- `tools/verify/single_battle.sh` 全过；镜头确定性检查仍过。seed 7 的新结果写进报告。
- 截图 `shots/t97/`：01-full-map（看得出三层）、02-ramp-fight（坡道争夺）、03-assassin-climb。截不了就写明。
- 报告 `reports/agents/T97.md`，开头 YAML 摘要。
