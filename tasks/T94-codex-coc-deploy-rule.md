---
id: T94
title: 部署规则改为部落冲突式：建筑禁放带加白色细线，城墙内整体禁放
owner: codex
status: queued
branch: codex/t94-deploy-rule
worktree: ../FOF-t94
allowed: [attempts/single_battle/siege_map.gd, attempts/single_battle/siege.gd, attempts/single_battle/siege_bot.gd, attempts/single_battle/siege_view.gd, attempts/single_battle/camera/, attempts/single_battle/painted_field.gd, attempts/single_battle/tests/, attempts/single_battle/siege_params.json, tools/verify/single_battle.sh, reports/agents/]
forbidden: [attempts/single_battle/terrain/, attempts/single_battle/style_frame/, attempts/single_battle/battle_assets.gd, attempts/single_battle/units3d/, assets/, scripts/, proto/, docs/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 240
escalate_if: [需要改地形或建筑文件（T95 正在改）, 新规则下行为测试必须改判定标准才能通过]
---

## 背景
用户决定（`docs/alignment-2026-11-28.md` 第 7 节末尾）部署按部落冲突的做法。T93 的手画部署线和整片红色着色作废。

## 规则
- **禁放区 = 外城墙围起的整个区域 + 每座城外建筑（塔、民房、码头、山洞口、守军阵地）周围一圈禁放带**。禁放带宽度做成参数，起步约 1.5 个小兵身位。
- 禁放区以外的**所有陆地**都能放兵（水里不能放）。禁放区由建筑和城墙的占地自动生成，不再手画多边形；以后换地图不用重画。
- 判定和显示用同一份数据。

## 显示
- 选中兵种卡、准备部署时：禁放区的外缘画一条**白色细线**（半透明，约 1.5 px，可以是细虚线），每块禁放区各自闭合。不再整片铺红色。
- 玩家点到或拖到禁放区内：在那块禁放区**闪一下淡红色**（约 0.4 秒淡出），兵不放下。
- 平时（没选卡）白线隐去。

## 文件分工
- `painted_field.gd` 你只改部署显示相关的部分（`deployment_` 开头的变量和函数）；地形外观归并行的 T95，不要动。

## 连带调整
- `siege_bot.gd` 的自动部署要适应新规则（能从多个方向放兵）。
- 行为测试 B01–B12、U01–U04、C01 必须仍然通过。部署位置变了，seed 7 的结果可以变，在报告里写出新结果。
- 镜头确定性检查（同一 seed 两次运行结果一致）仍须通过。

## 验收
- `tools/verify/single_battle.sh` 全过。
- 截图 `shots/t94/`：01-full-map-deploying（白线）、02-forbidden-flash（点到禁放区闪红的那一帧）、03-mid-zoom-deploying。截不了就写明。
- 报告 `reports/agents/T94.md`，开头 YAML 摘要。
