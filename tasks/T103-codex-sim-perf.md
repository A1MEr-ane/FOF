---
id: T103
title: 单局模拟性能：300 单位整图达到 55 帧（错相决策、空间网格）
owner: codex
status: queued
branch: codex/t103-sim-perf
worktree: ../FOF-t103
allowed: [attempts/single_battle/siege*.gd, attempts/single_battle/tests/, reports/agents/]
forbidden: [attempts/single_battle/map_style/, attempts/single_battle/units3d/, attempts/single_battle/siege_params.json, assets/, scripts/, proto/, docs/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [不改行为就达不到 55 帧, 需要改成 C# 或 GDExtension]
---

## 背景
T102 后 `tests/full_map_benchmark.gd`（300 单位、1280×720、Apple M1）实测平均 44.7 帧，目标 55。T102 的分段采样：模拟 30 Hz，每步约 21–22 ms，主要在感知 7.7 ms（含最近敌人搜索 2.8 ms）、排队 4.6 ms、分离 2.5 ms。展示约 2.8 ms。详见 T102 报告（已合并到 main 的 `reports/agents/T102.md`，没有就看 git 历史）。

## 要做的（只在 GDScript 里做算法层优化）
- **错相决策**：感知和目标选择不必每步每个单位都算。按 `docs/badnorth-behavior-spec.md` 的错相节拍思路，把单位分成 3–4 组轮流做感知，其余步沿用上一次结果；受击、目标死亡这类事件立即重算。
- **空间网格**：最近敌人搜索、分离、排队改用均匀网格（或复用现有 `siege_spatial.gd`），只查邻近格子。
- 减少每步的临时数组和字典分配，热路径里的属性查找缓存到局部变量。
- 目标：模拟每步平均 ≤ 9 ms，整图 300 单位 **平均 ≥ 55 帧**。
- 如果错相导致行为测试的判定变化：判定标准不改，调整实现直到通过；确实做不到就停下写进报告。

## 验收
- `tools/verify/single_battle.sh` 全过，镜头确定性仍过；seed 7 结果写进报告（允许和 T102 不同，但写明原因）。
- 报告给出改前改后的分段耗时表和 `full_map_benchmark.gd` 帧率（图形窗口起不来就写无头的模拟耗时，Lead 补测帧率）。
- 报告 `reports/agents/T103.md`，开头 YAML 摘要；结束前确认 `git status` 干净，提交不了就列出所有改过的文件。
