---
id: T135
title: 灯塔 demo 入口：双击即玩灯塔攻防，整局可打完
owner: codex
status: queued
branch: codex/t135-demo-entry
worktree: ../FOF-t135
allowed: [project.godot, attempts/single_battle/battle_assets.gd, attempts/single_battle/main.tscn, attempts/single_battle/main.gd, attempts/single_battle/hud/, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/map-lighthouse.md, AGENTS.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/, attempts/single_battle/siege_params.json, attempts/single_battle/units3d/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 240
escalate_if: [需要改模拟数值或地图数据才能打完一局, 灰潮港测试因默认地图切换以外的原因失败]
---

## 背景
灯塔攻防 demo 的地图、美术、守军、兵种克制都已合并（T124–T134）。现在 `godot --path .` 打开的还是早期原型 `scenes/main.tscn`，要玩灯塔得手动加 `res://attempts/single_battle/main.tscn -- --map=lighthouse`。本卡把 demo 入口理顺，不改玩法和美术。

## 要做
1. `project.godot` 的主场景改为 `res://attempts/single_battle/main.tscn`；单局不带 `--map` 时默认进灯塔。`--map=greytide`（或现有灰潮港的写法）仍能进灰潮港。
2. 所有依赖"默认是灰潮港"的测试、截图脚本、`tools/verify/single_battle.sh` 改成显式传灰潮港参数，期望不变。
3. 一局从开始到结束能顺利走完：开局提示、部署、胜负判定、结算画面、按 R 重开。检查有没有卡住、无提示的死局、结算后无法重开等问题，发现就修（只限入口、HUD 和流程，不改数值）。
4. 无头整局：灯塔图用机器人带巫妖的打法跑种子 1–5，输出每局结果、用时、是否到达灯塔；纯丧尸打法跑种子 1–3，应在长坡被挡（这是设计）。结果写进报告。
5. `AGENTS.md` 的"运行与验证"一节更新运行命令；`docs/map-lighthouse.md` 补一段"如何游玩 demo"（操作、目标、提示：长坡需要巫妖破阵，冥火上限 200）。

## 验收
- `tools/verify/single_battle.sh` 退出 0。
- `godot --path .` 直接进入灯塔单局（沙箱打不开窗口就写明，Lead 来跑）。
- 报告列出第 4 条的整局结果表。
