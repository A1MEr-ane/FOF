---
id: T116
title: 修复港口频闪和单位碰撞时的抽搐
owner: codex
status: queued
branch: codex/t116-jitter
worktree: ../FOF-t116
allowed: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/units3d/, attempts/single_battle/painted_field.gd, attempts/single_battle/terrain/, attempts/single_battle/map_style/, attempts/single_battle/siege_params.json, attempts/single_battle/view_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [scripts/, proto/, tasks/, art/, docs/canon/, docs/map-greytide-v2.md]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 240
escalate_if: [整图 300 单位平均帧率低于 55, 现有测试需要放宽判定, 修复需要改变兵种数值或索敌规则]
---

## 背景
用户 2026-12-01 试玩（T114、T115 合并后的 main）：
- "解决港口和碰撞单位频闪抽搐问题"

两个现象，原因还没查，Lead 只给推断：
1. **港口频闪**：港区的码头、水面、船附近画面闪。推断是深度冲突（z-fighting）：码头板、港区地面、水面或 `shore_masks` 的码头阴影几乎在同一高度，镜头移动或缩放时交替显示；也可能是水面着色器和陆地边缘透明排序来回切换，或者灰潮港 v2 的港湾和旧地图 `terrain/kit.gd` 里写死坐标的码头（`_dock`、`_harbor`）重叠。
2. **单位碰撞抽搐**：单位挤在一起时（门口、窄巷、混战）模型来回抖、朝向来回转、一闪一闪。推断的可能原因：
   - 碰撞分离（`separation_strength` 3、`max_separation_speed` 1.2）和寻路目标、T112 的横向偏移、T106 的体重让位互相拉扯，位置每步来回跳。
   - 朝向跟着分离速度走，速度方向每帧翻转，模型就来回转身。
   - 渲染层的位置没有插值或平滑，模拟步之间跳变直接上屏。
   - T114 新的索敌滞后不够，目标在两个单位之间切换。
   - 尸体或死亡淡出、潜行批次切换的时候，模型缺一帧。

## 要做的
1. **先复现，再修**：两个现象都要给出能稳定复现的 seed、时间点、镜头位置，用逐帧截图或数值记录确认原因，写进报告。不要只凭猜测改参数。
2. **港口**：修掉频闪。重叠的面要拉开高度或合并；旧地图写死坐标的码头如果在灰潮港 v2 里不该出现，就按 v2 的数据生成或者去掉。在默认镜头和最近缩放下都不能闪。
3. **单位抽搐**：
   - 挤在一起的单位允许轻微的位置调整，但不能来回抖：同一个单位的位置在连续 3 个模拟步里不能出现反复的反向修正。
   - 朝向只在移动意图（寻路或攻击目标）改变时才转，不跟着分离推力转；转身要有最小保持时间或者角速度上限。
   - 渲染层对位置和朝向做平滑或插值，不让模拟步的跳变直接上屏。表现层改动不能改变 RESULT。
4. 改动的规则和数值写进 `docs/single-battle-v1.md`，数值标【议】。

## 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **J01 港口无深度冲突**：检查港区的码头、地面、水面、阴影贴片相互之间的高度差都 ≥ 设定的最小值（或者确实是同一个网格），截图里看不到闪。
- **J02 位置不抖**：20 个丧尸挤在城门前和 20 个守军混战 10 秒，统计每个单位相邻两步位移方向翻转（夹角大于 150°）的次数，每单位每秒平均不超过 0.5 次，最坏的单位不超过 2 次/秒。报告里给出修前和修后的数值。
- **J03 朝向不抖**：同一场景里，统计模型朝向在 0.5 秒内来回翻转超过 90° 的次数，修后为 0（攻击目标切换引起的除外）。
- 原有测试全部通过，不放宽。如果模拟层改动让同 seed 的 RESULT 变了，报告里给出 seed 7、11、23 的新旧对照，并同步 V03 和 G06 的基准哈希。

## 验收
- `tools/verify/single_battle.sh` 全过。
- `full_map_benchmark.gd -- --feedback-stress` 300 单位平均 ≥ 55 fps（Lead 来跑）。
- 截图 `--capture=t116` 输出到 `shots/t116/`：`01-harbor-close.png`（港口最近缩放）、`02-gate-crowd-a.png` 和 `02-gate-crowd-b.png`（城门挤压混战，间隔 1/30 秒的两帧）。
- 报告 `reports/agents/T116.md`，开头 YAML 摘要：港口频闪原因、抽搐原因、J01–J03 修前修后数值、RESULT 是否变化。**报告和提交优先**：快做完时先写报告、先提交，再做收尾。结束前 `git status --short` 为空。
