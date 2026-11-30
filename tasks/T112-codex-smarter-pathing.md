---
id: T112
title: 寻路改进：不再排成一条直线走
owner: codex
status: queued
branch: codex/t112-smarter-pathing
worktree: ../FOF-t112
allowed: [attempts/single_battle/siege.gd, attempts/single_battle/siege_map.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/siege_swordsman.gd, attempts/single_battle/siege_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/, attempts/single_battle/units3d/, attempts/single_battle/painted_field.gd, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 240
escalate_if: [现有行为测试需要放宽判定, 整图 300 单位平均帧率低于 55, 需要改地图数据 grey_tide.json]
---

## 背景
用户反馈："为什么士兵走直线，寻路能不能聪明一点"。Lead 读代码后的推断（未逐帧核对）：
1. `siege.gd` 里亡灵按 `grey_tide.json` 里手写的三条路线（main、side、cave）逐个路点推进，`u.slot = waypoint`。同一路线上的所有单位朝**同一个点**走，于是收拢成一条线，到路点后再折向下一个点，整条路是几段折线。
2. `siege_map.gd` 的 `direction()` 在视线通畅时直接朝目标直线走；不通畅时沿 8 方向流场走，走出来是横、竖、45° 的折线，而且贴着墙根。
3. 这些地方都没有横向散开：一群兵走成一列纵队，看起来既呆板又不像一支军队。

## 要做
1. **路线只表达意图，不再规定具体走法**：路线决定单位要去哪个缺口（城门、可破墙段、地道入口）和最终目标；移动本身交给流场。手写的中间路点不再作为每个单位必经的点。
2. **路径平滑**：沿流场往前看若干格，取视线通畅的最远一格作为当前朝向，消除 45° 锯齿。
3. **离墙代价**：紧贴城墙、建筑、水边的格子在流场里加代价，单位不贴墙走；目标本身就是墙或门时不加。
4. **横向散开**：每个单位有一个固定的横向偏移，从单位 id 推出，约 ±1.5 格，垂直于前进方向。接近窄口和目标时偏移渐收为 0，在开阔地上自然铺成一个宽的正面。到达目标时的落位沿正面展开，不挤到同一个点。
5. **拥堵分流**：保留并利用现有的 reroute 机制。一个缺口前排队太久的单位，可以改去另一个可用缺口，或在缺口两侧展开等待，不在原地排成一长列。
6. 守军的移动也用同一套平滑和离墙代价。
7. 新数值进 `siege_params.json`；`docs/single-battle-v1.md` 加"寻路"小节，标【议】。

## 测试
- 原有测试全过，不放宽。同 seed 的 RESULT 允许变化，在报告里列出 seed 7、11、23 改动前后的对比。
- 新增 P01 **散开**：20 个丧尸从海滩走向城门，在开阔地中段量一次横向分布宽度，要求 ≥ 6 格；当前实现的实测值也要写进报告。
- 新增 P02 **不贴墙**：沿城墙行进时，距离墙不到 0.5 格的单位帧数占比 ≤ 10%（攻击墙和门时不计）。
- 新增 P03 **不锯齿**：开阔地上单位朝向的平均每秒转角，低于当前实现的一半。
- 新增截图预设 `--capture=t112`，输出到 `shots/t112/`：俯视整图，叠加 10 秒的单位轨迹线（调试绘制，只在截图预设里开）；另外拍一张部署后 5 秒的整图。沙箱开不了图形就写明命令，Lead 来跑。

## 验收
- `tools/verify/single_battle.sh` 全过。
- `full_map_benchmark.gd -- --feedback-stress` 300 单位平均 ≥ 55 fps（Lead 来跑）。
- Lead 看轨迹图：开阔地上是一片散开、略带弧度的流线，不是几条直线。
- 报告 `reports/agents/T112.md`，开头 YAML 摘要（原因核对结论、P01–P03 前后数值、RESULT 对比、fps 影响）。结束前 `git status --short` 为空，提交不了就列出改过的文件。
