---
id: T134
title: T133 续：灯塔图取消道路
owner: codex
status: queued
branch: codex/t133-coast-buildings
worktree: ../FOF-t133
allowed: [attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/painted_field.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/tests/lighthouse_*, docs/map-lighthouse.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege_params.json, attempts/single_battle/siege*.gd, attempts/single_battle/map_style/full_*.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/units3d/, attempts/single_battle/terrain/, attempts/single_battle/map_style/land.gd, attempts/single_battle/style_frame/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 2
max_minutes: 180
escalate_if: [道路被模拟或寻路代码读取, 灰潮港画面或测试受影响]
---

## 背景
本卡接着 T133 在同一个分支和工作树上做，先读 `reports/agents/T133.md`。
**用户 2026-12-02 原话**："路还是不好看，事实上也没人走，要不就取消吧"

道路只是灯塔美术层的装饰（`lighthouse_art/roads.gd`），`lighthouse.json` 没有道路数据，不影响寻路和部署。

## 要做
- 灯塔图去掉全部道路：路面条带、车辙、路边描边的小石块。原路面位置恢复成普通草地或沙滩的三角面片，和周围连成一片，看不出原来有路。
- 只为道路服务的路灯、路牌：保留能照亮村子和关口的灯笼，删掉沿路成排的；留下的灯笼放在房前、关口、码头这些有意义的位置。
- 草丛、灌木原来"路边稀"的规则去掉，按普通草地密度撒。
- 长坡坡面（3×11 格）是地形，不是道路，保留。坡面视觉保持石阶或压实土面，和草地有区别。
- 删掉只测道路的测试断言（如 T132 几何测试里的道路下凹、车辙检查），改成断言灯塔图没有道路网格。
- `docs/map-lighthouse.md` 记一条：【定】灯塔图不设道路（用户 2026-12-02）。
- 灰潮港不动。

## 验收
- `tools/verify/single_battle.sh` 退出 0。
- 整图压力 ≥ 30 fps。
- 截图 `--capture=t133` 重出到 `shots/t133/`（沙箱打不开窗口就写明，Lead 来跑）。
