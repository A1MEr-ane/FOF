---
id: T107
title: 击杀与破城反馈：受击闪白、死亡魂火、城门受损分级与破门演出
owner: codex
status: queued
branch: codex/t107-kill-breach-feedback
worktree: ../FOF-t107
allowed: [attempts/single_battle/siege_view.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/units3d/toon.gdshader, attempts/single_battle/units3d/outline.gdshader, attempts/single_battle/units3d/feedback_fx.gd, attempts/single_battle/camera/, attempts/single_battle/siege_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_spatial.gd, tools/blender/, assets/, scripts/, proto/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [需要改模拟逻辑文件（siege.gd、siege_unit.gd 等）才能拿到事件, 整图 300 单位平均帧率低于 55, 现有行为测试需要放宽判定才能通过, 反馈影响模拟结果（同 seed 的 RESULT 变化）]
---

## 背景
单局（`attempts/single_battle/`）现在打起来"没手感"：单位被砍只播受击动作，死亡后淡出，城门从完好直接消失，没有过程。本任务只做**表现层**，不改任何战斗规则和数值。

可用的数据源（只读）：
- `siege_events.gd` 的钩子：`hurt`、`kill`、`death`（在 `siege_unit.gd` 里发布），在视图层 `subscribe` 即可。
- `main.effects`（`siege.gd` 写入，`siege_view.gd` 的 `refresh_effects()` 渲染）。
- `main.gate_hp`、`main.weak_hp`、`params.structures.gate_hp`、`main.terrain.gate_broken / weak_broken`、`main.structure_work`。
- `painted_field.gd` 的 `sync_structure()` 已有 closed / broken / breached 状态。

如果拿不到某个事件必须改模拟文件，停下来写进报告的"疑问"，不要自己改。

## 要做的（按优先级）
1. **受击闪白**：被命中的单位模型整体提亮约 0.08 秒（着色器参数，MultiMesh 每实例一个值，不新建材质）。同一单位 0.15 秒内不重复触发，避免群战时满屏闪。
2. **死亡魂火**：
   - 守军死亡：尸体处升起一小团青绿冥火（颜色沿用 `UNDEAD_RIM` #55dac1），约 0.6 秒上飘、缩小、消失。
   - 亡灵死亡：保持现有倒地与骨堆，只加一小股灰白尘土，不加冥火（冥火是亡灵的，不从亡灵身上冒）。
   - 巨人、骑兵这类大单位死亡时效果放大 1.5 倍，并有一次极轻的镜头震动（幅度 ≤ 0.06 正交单位，0.2 秒）。
3. **城门受损分级**：城门、可破墙段按剩余血量分三档显示——完好、裂（≤ 66%）、碎（≤ 33%）。用贴图换色或加裂纹贴片都可以，在 `painted_field.gd` 里做，跟现有低模风格一致（平涂、描边，不加写实细节）。正在被攻击时，每次掉血在门前溅一点木屑（复用现有 `dust` 精灵即可）。
4. **破门演出**（城门被打破的那一刻，可破墙段同理但减半）：
   - 碎片向内外迸散（6–10 块低模碎块或精灵，1 秒内落地淡出）+ 一圈尘土。
   - 镜头震动约 0.35 秒，幅度 ≤ 0.15 正交单位，随时间衰减。
   - 视觉顿帧：渲染层停 0.08 秒（只停画面，**不停模拟**；模拟时间和 RESULT 不受影响）。
   - 屏幕上方中间出一行字"城门已破"，淡入 0.2 秒、停 1.2 秒、淡出 0.4 秒，字体和配色沿用现有 HUD。
5. 所有时长、幅度、频率上限进 `siege_params.json` 新的 `feedback` 段；`docs/single-battle-v1.md` 加"击杀与破城反馈"小节，标【议】。
6. 不加音效（项目还没有音频系统），但在报告里列出每个反馈点适合挂的音效名，供以后接入。

## 性能与约束
- 300 单位混战时，同屏同时存在的魂火 / 尘土 / 碎片节点总数设上限（建议 64），超出时丢弃最旧的；用对象池，不要每次 `new` 再 `queue_free`。
- 镜头震动只改视图偏移，不改镜头的逻辑位置（不影响点选和部署拖拽的坐标换算）。
- 无头模式（`--headless`）下所有反馈直接跳过。

## 测试（注册进 `tests/behavior_runner.gd`，同步 `tools/verify/single_battle.sh` 的总数）
- **F01 不改结果**：同 seed（7、11、23）开反馈与关反馈，`RESULT` JSON 完全相同。
- **F02 节点上限**：200 单位同时死亡的场景，任意时刻反馈节点数 ≤ 上限，且结束 3 秒后全部回收。
- **F03 城门分级**：把城门血量依次设到 100% / 60% / 20% / 0，结构状态分别为完好 / 裂 / 碎 / 破。
- **F04 闪白节流**：同一单位 0.1 秒内被命中 3 次，只触发一次闪白。

## 验收
- `tools/verify/single_battle.sh` 全部通过（现在 29/29，加上新测试后同步），**原有测试不放宽**。
- `full_map_benchmark.gd` 300 单位平均 ≥ 55 fps，给开反馈的数据。
- 截图 `shots/t107/`（扩展 `--capture=t107`，参照 t105 / t106 预设）：
  - `01-gate-cracked.png` 城门"裂"档，巨人在砸
  - `02-gate-shattered.png` 城门"碎"档
  - `03-gate-breach.png` 破门瞬间（碎片、尘土、"城门已破"字样都在画面里）
  - `04-souls.png` 一群守军刚死，魂火升起
- 报告 `reports/agents/T107.md`，开头 YAML 摘要（各测试结果、fps、反馈节点峰值）。Codex 沙箱开不了图形就写明截图和基准命令，Lead 来跑。结束前 `git status --short` 必须为空，提交不了就列出所有改过的文件。
