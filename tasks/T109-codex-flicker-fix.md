---
id: T109
title: 修复混战时部队一闪一闪
owner: codex
status: queued
branch: codex/t109-flicker-fix
worktree: ../FOF-t109
allowed: [attempts/single_battle/units3d/feedback_fx.gd, attempts/single_battle/units3d/toon.gdshader, attempts/single_battle/units3d/outline.gdshader, attempts/single_battle/battle_units3d.gd, attempts/single_battle/siege_view.gd, attempts/single_battle/siege_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/map_style/, tools/blender/, assets/, scripts/, proto/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 150
escalate_if: [需要改模拟逻辑文件, 整图 300 单位平均帧率低于 55, 现有测试需要放宽判定, 同 seed RESULT 变化]
---

## 背景
用户反馈：打起来部队一闪一闪。Lead 读代码推断主因是 T107 的受击闪白：
- `toon.gdshader` 把颜色往纯白拉 90%（`hurt_flash * 0.9`），`outline.gdshader` 描边也拉白 62%。
- `feedback.hurt_interval` = 0.15 秒，`hurt_seconds` = 0.08 秒。混战中每个单位每秒闪 3～6 次，敌我同时闪，整片人群像频闪。

这是推断，还没逐帧核对；也可能有其他来源（见第 3 条）。

## 要做的
1. **收敛闪白**：
   - 强度降到约 0.3，颜色改暖白（约 #fff1d6），不是纯白。
   - 描边不再变色。
   - 同一单位最短间隔改为约 0.5 秒。
   - 只在下列情况闪：单次伤害 ≥ 该单位最大血量的 15%，或打完后血量 ≤ 30%，或被击飞/击倒。普通小伤不闪。如果 `hurt` 事件拿不到伤害值或血量，停下写进报告"疑问"，不要改模拟文件。
   - 曲线改成命中瞬间最亮，然后平滑衰减（不要先停留再掉）。
2. 数值进 `siege_params.json` 的 `feedback` 段，`docs/single-battle-v1.md` 的反馈小节同步（仍标【议】）。
3. **排查其他闪烁来源**：关掉闪白（`hurt_seconds` = 0 或开关），看混战是否还闪。重点查：
   - 动作图集按 `row / atlas_rows` 取帧时，相位到 1.0 附近或跨动作切换时，是否采样到相邻动作的行（滤波串行）。
   - `allocate()` 改 `instance_count` 时 MultiMesh 数据被清空，导致一帧全体错位或消失。
   - 单位在 `body` 和 `stealth` 两个批次之间切换、或死亡淡出时，是否有一帧缺失。
   - 同一单位在相邻帧之间姿态行来回跳。
   找到就修，并在报告里写清楚原因。

## 测试
- 更新 F04 节流测试以匹配新规则：0.5 秒内多次重击只闪一次，普通小伤不闪。
- 新增 F05：给一个固定 seed 的混战，逐帧记录每个单位的闪白值，统计"一秒内闪白次数 ≥ 3 的单位占比"，要求 ≤ 5%。
- 如果找到第 3 条里的问题，给对应的回归测试（例如：动作行采样不越出本动作区间）。
- 原有测试全部通过，不放宽。

## 验收
- `tools/verify/single_battle.sh` 全过。
- `full_map_benchmark.gd -- --feedback-stress` 300 单位平均 ≥ 55 fps（Lead 来跑）。
- 新增截图预设 `--capture=t109`：在一场混战里连续拍 12 帧（间隔约 1/30 秒）到 `shots/t109/`，Lead 逐帧看有没有闪。
- 报告 `reports/agents/T109.md`，开头 YAML 摘要（闪烁原因结论、F05 数值）。结束前 `git status --short` 为空，提交不了就列出改过的文件。
