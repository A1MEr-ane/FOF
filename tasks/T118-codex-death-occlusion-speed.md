---
id: T118
title: 死亡表现改版（亡灵化冥火、守军留血迹）、建筑遮挡透明化、倍速测试
owner: codex
status: queued
branch: codex/t118-death-occlusion
worktree: ../FOF-t118
allowed: [attempts/single_battle/siege_view.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/units3d/, attempts/single_battle/hud/, attempts/single_battle/map_style/, attempts/single_battle/painted_field.gd, attempts/single_battle/terrain/, attempts/single_battle/camera/, attempts/single_battle/view_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/siege_params.json, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [整图 300 单位平均帧率低于 55, 现有测试需要放宽判定（V02 按本卡改写除外）, 同 seed RESULT 变化, 需要改模拟文件]
---

## 背景
用户 2026-12-01 试玩 T117 合并后的 main：
- "部队死亡自然化成冥火消散没做出来，守军死后变成地面血迹，不留尸体。"（用户确认：亡灵化冥火，守军留血迹，两方都不留尸体）
- "倍速按钮没有任何实际作用。"
- "实现建筑的透明化。"（单位在城墙、建筑背后被挡住时）

本卡只改表现层，同 seed 的 RESULT 不能变。新参数放 `view_params.json`，不动 `siege_params.json`（它整体进战报哈希）。

## 要做的
### 1. 死亡表现【定，用户确认】
替换 T115 的尸体规则（两方都不再留尸体）。
- **亡灵**：倒地动作约 0.4 秒，然后用约 1.2 秒**从身体边缘和上方溶解**成青绿冥火（#55dac1）：溶解边缘发光，碎成上升的冥火火星，最后一缕火苗升起约 1.5 秒后淡出。过程要连续、自然，不能是一帧消失或者直接换成一团特效。溶解做在模型材质上（噪声阈值 + 发光边），火星用现有 `feedback_fx` 的粒子批次。
- **守军**：倒地动作后，身体在约 0.6 秒内淡出或沉下，原地留下一摊**血迹**贴花：
  - 颜色要收敛：暗红褐（参考 #5a2a26 到 #3d1d1b），不用鲜红，和整体墨线画风协调；形状不规则，至少 3 种变体，随机旋转和缩放。
  - 血迹贴地，不和码头、水面、阴影贴片产生深度冲突（T116 J01 的最小间距同样适用），不画在水面上。
  - 血迹保留 60 秒，用 3 秒淡出；同屏上限 150，超出时最旧的先淡出。用 MultiMesh 或贴花批次，不能每摊一个节点。
- 冥火、血迹都只是表现，不参与碰撞和寻路。
- T115 的尸体系统（`units3d/battle_corpses.gd`）删除或改造成血迹批次；V02 按新规则改写（这是规则变更，不算放宽）。
- `docs/single-battle-v1.md` 第 11 节的尸体规则改成新规则，标【定】，注明用户 2026-12-01 决定；数值标【议】。

### 2. 建筑遮挡透明化【定，Lead 设计】
- 单位（任一阵营）在镜头视线上被建筑、城墙段、塔楼、主堡挡住时，**只让挡住它的那个物体**变透明，其他建筑不动。
- 判定：从镜头到单位身体中心（和头顶）的视线和物体的包围盒或网格相交。城墙按段处理，不让整圈城墙一起变透明。
- 透明方式用**屏幕网点抖动（dither）**的透明，保持不透明管线和深度写入，避免透明排序问题。透明度降到约 35%（【议】），用 0.15 秒淡出，恢复用 0.3 秒。
- 防闪烁：物体最后一个被挡单位离开后，再等 0.5 秒才开始恢复；同一物体每秒最多切换一次状态。
- 屋顶和墙体一起淡，物体轮廓保持可辨认（可以保留一条细的墨线轮廓）。
- 远处缩放（看全图）时同样生效；性能上用空间格子或包围盒粗筛，不要每帧对每个单位和每个物体做全量射线检测。

### 3. 倍速
- Lead 已在 main 修正：`siege_view.gd` 的 `toggle_speed()` 现在调用 `main.set_simulation_speed()`（原来只改了 `args.speed`，模拟只在开局读一次）。
- 加测试确认按钮和 Tab 真的让模拟时间走得快一倍，并在报告里写明。

## 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **D01 亡灵溶解**：亡灵死亡后 0.4–1.8 秒内材质的溶解进度从 0 连续升到 1（相邻帧单调不减），期间有冥火粒子；2 秒后没有遗留的模型实例或尸体。
- **D02 守军血迹**：守军死亡 1 秒内身体消失、出现一个血迹实例；血迹在水面上不生成；60 秒后开始淡出；数量不超过上限。
- **O01 遮挡透明**：把一个单位放在城墙段和主堡的正后方（相对镜头），0.2 秒内只有挡住它的物体透明度 ≤ 0.4，相邻的墙段和其他建筑保持不透明。
- **O02 不闪烁**：一列单位沿城墙背后走 10 秒，每个物体的透明状态切换每秒不超过 1 次。
- **S01 倍速生效**：按下倍速按钮（或调用 Tab 的处理）后，同样的真实时长里模拟时间增加约 2 倍（误差 10%），再按一次恢复 1 倍。
- 原有测试全部通过，不放宽；V03 和 G06 的基准不变。

## 验收
- `tools/verify/single_battle.sh` 全过。
- `full_map_benchmark.gd -- --feedback-stress` 300 单位平均 ≥ 55 fps（Lead 来跑，血迹上限打满时也要达标）。
- 截图 `--capture=t118` 输出到 `shots/t118/`：`01-undead-dissolve-a.png`、`01-undead-dissolve-b.png`（同一亡灵溶解的前后两个时刻，近景）、`02-blood.png`（混战后地上的血迹，近景）、`03-occlusion.png`（单位在城墙或建筑背后，挡住的物体透明）。
- 报告 `reports/agents/T118.md`，开头 YAML 摘要：D01–D02、O01–O02、S01 的结果，帧率风险。**报告和提交优先**。结束前 `git status --short` 为空；如果沙箱无法提交，在报告里说明，Lead 来提交。
