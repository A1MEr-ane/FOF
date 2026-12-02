---
id: T137
title: T136 续：小兵圆润化做到肉眼可见、消亡三处修正
owner: codex
status: queued
branch: codex/t136-unit-round
worktree: ../FOF-t136
allowed: [tools/blender/units3d/, tools/blender/capture_unit.gd, attempts/single_battle/units3d/, attempts/single_battle/battle_units3d.gd, attempts/single_battle/view_params.json, attempts/single_battle/tests/, docs/art-direction.md, reports/agents/]
forbidden: [attempts/single_battle/siege*.gd, attempts/single_battle/siege_params.json, attempts/single_battle/map_style/, attempts/single_battle/fx/lighthouse_*, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 480
escalate_if: [需要改模拟、碰撞或死亡判定时序, 整图压力帧率低于 30]
---

## 背景
本卡接着 T136 在同一个分支和工作树上做，先读 `reports/agents/T136.md`。**用户原话**："优化小兵美术，消亡动画太粗糙，小兵建模不够圆润"

Lead 在图形会话审 `shots/t136/01–05` 的结论（帧率 41.9，合格）：

## 1. 圆润化力度不够（最重要）
`01-lineup-before-after.png` 上下两排几乎一样。截面加密了，但形体没变：巨人的头还是竖长的方墩，丧尸是瘦长的方条身，四肢细直。在游戏镜头下（`05-lighthouse-slope.png`）看不出任何差别。

要改的是**形体**，不只是截面：
- **头**：做成大圆球（宽 ≥ 高，略扁），头再大 10–15%。帽子、头盔、兜帽贴着球形头顶，是圆顶不是平顶。巨人头改成宽圆的南瓜形或土豆形，不要竖长。
- **身体**：躯干做成圆鼓鼓的豆子、梨形，肩膀圆滑，没有方肩。巨人要有圆滚的大肚子，肩膀是两个大圆球。
- **四肢**：短粗、两端圆头（像香肠），手是圆团（拳头或手套），脚是圆头靴。
- **整体剪影**：在 `05` 的镜头距离下，每个兵的轮廓线应该全是弧线，看不到直边和直角。参照地图上的低模草丛和石块：块面清楚，但轮廓是圆的。
- 自检：把 01 的新旧两排各缩到 30 像素高并排，要能一眼看出新的更圆。在报告里附上这张缩略对比图（`shots/t136/06-silhouette-small.png`）。
- **LOD**：远景不要再用旧的方形网格，用新模型减面后的版本，保证远近形体一致。

## 2. 消亡修正
- **亡灵滑出去**：`03-undead-sequence.png` 里，0.4–0.8 秒尸体平移了将近一个身位，1.2 秒骨堆却出现在原地，两者对不上。倒地只能绕脚下的支点倾倒，位移 ≤ 0.3 格（击退造成的位移是模拟算的，那部分保留，但倒地动画本身不要再额外滑动）。骨堆要出现在尸体溶解的位置。
- **冥火边看不见**：0.8 秒时只有几丝青色。溶解边缘要是一条连续、明亮、有宽度（屏幕上 2–4 像素）的青绿亮带，带辉光，从脚向头扫过身体。火星要少而亮，向上飘。
- **守军淡出不要网点**：`04` 的 1.2 秒是一片网点（dither），很粗糙。改成整体压暗加下沉，最后 0.2 秒用平滑的透明淡出（用透明批次也行，同屏 30 具的规模要合批），或者用"沉入地面"的方式代替淡出：身体在 0.4 秒内沉到地面以下。

## 3. 验收
- `tools/verify/single_battle.sh` 退出 0。
- 整图压力 `--feedback-stress --map=lighthouse` ≥ 30 fps。
- 重出 `shots/t136/01–05`，新增 `06-silhouette-small.png`。沙箱打不开窗口就写明，Lead 来跑（`godot --path . --script res://attempts/single_battle/tests/t136_capture.gd`）。
- 报告列出三角形数和 LOD 的切换距离。
