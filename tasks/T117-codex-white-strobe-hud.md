---
id: T117
title: 修复人多时的白色频闪；部署卡发淡、消耗显示小数
owner: codex
status: queued
branch: codex/t117-strobe
worktree: ../FOF-t117
allowed: [attempts/single_battle/siege_view.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/units3d/, attempts/single_battle/hud/, attempts/single_battle/terrain/ghostfire.gdshader, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_spatial.gd, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 180
escalate_if: [整图 300 单位平均帧率低于 55, 现有测试需要放宽判定, 同 seed RESULT 变化, 需要改模拟文件]
---

## 背景
用户 2026-12-01 试玩 T116 合并后的 main：
- "人多的时候依然有白色频闪"
- 建筑遮挡时让建筑透明化是**后续需求，本卡不做**。

本卡只改表现层，同 seed 的 RESULT 不能变（`siege_params.json` 只允许改 `feedback` 一节的表现参数）。

## 要做的
### 1. 白色频闪（先复现，再修）
- Lead 推断：受击闪白。`siege_params.json` 的 `feedback.hurt_color` 是近白色 `#fff1d6`，`hurt_strength` 0.30，`hurt_seconds` 0.08。人多时同一时刻很多单位在挨打，整片画面就会一闪一闪。在 `siege_view.gd` 的 `refresh_sprite` 和 `battle_units3d.gd` 的 `push(..., flash)` 里用到。
- 其他可能的来源也要排查：`terrain/ghostfire.gdshader` 的加色混合（多团冥火叠在一起过曝）、`units3d/feedback_fx.gd` 的粒子和尘土、尸体批次换帧、MultiMesh 实例数变化时缺帧。
- 用逐帧截图或者逐帧的屏幕平均亮度确认是哪一个来源，结论写进报告。
- 修正规则【定，Lead 设计】：
  - 受击反馈不再闪白。改成极短的**压暗加暖色**（向深红棕偏，强度不超过 0.25），配合已有的挤压和后撤。远处看是一下轻微的颤动，不是一下亮光。
  - 同一单位两次受击反馈之间至少隔 0.3 秒。
  - 画面里同时显示受击反馈的单位不超过 24 个（【议】），超出的只做挤压，不变色。
  - 冥火之类加色混合的特效叠加后，亮度要有上限，不过曝成白色。
  - 数值写进 `docs/single-battle-v1.md`，标【议】。

### 2. 部署卡发淡
- 现象：截图里第二张卡发淡，第三、四张几乎看不见；只有港口那张截图里四张都正常。这时冥火是够的，所以不是"冥火不足"的状态。
- 查清原因（入场 tween 的时钟、截图时序、modulate 叠乘、冥火不足判定用错了数值等），修到四张卡在任何时刻都完整显示。只有冥火不足时才压暗。

### 3. 消耗显示整数
- 卡上的消耗现在显示 "5.0"、"17.5"，改成整数显示（四舍五入）。如果内部消耗本身带小数，只改显示，不改数值，报告里列出各兵种的实际消耗。

## 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **K01 不频闪**：200 单位混战 10 秒，逐帧算画面平均亮度。相邻帧的亮度跳变超过阈值（例如 4%）的次数，每秒不超过 0.5 次。报告给出修前和修后的数值。
- **K02 受击上限**：同一帧显示受击变色的单位不超过上限；单位的受击变色颜色不比它原本的颜色更亮。
- **K03 部署卡**：开战第 0、1、5、20 秒，四张卡的不透明度都是 1（冥火足够时）。
- **K04 整数消耗**：卡上的消耗文字不含小数点。
- 原有测试全部通过，不放宽；V03 和 G06 的基准不变。

## 验收
- `tools/verify/single_battle.sh` 全过。
- `full_map_benchmark.gd -- --feedback-stress` 300 单位平均 ≥ 55 fps（Lead 来跑）。
- 截图 `--capture=t117` 输出到 `shots/t117/`：`01-crowd-a.png` 到 `01-crowd-d.png`（城门前大混战，连续 4 帧，间隔 1/30 秒），`02-hud.png`（开战第 1 秒，四张卡）。
- 报告 `reports/agents/T117.md`，开头 YAML 摘要：频闪的来源、K01–K04 修前修后数值、部署卡发淡的原因。**报告和提交优先**。结束前 `git status --short` 为空。
