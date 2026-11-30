---
id: T108
title: 反馈加强：城门"裂"档看得出、守军魂火更显眼
owner: codex
status: queued
branch: codex/t108-feedback-polish
worktree: ../FOF-t108
allowed: [attempts/single_battle/painted_field.gd, attempts/single_battle/units3d/feedback_fx.gd, attempts/single_battle/siege_view.gd, attempts/single_battle/siege_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_spatial.gd, tools/blender/, assets/, scripts/, proto/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 120
escalate_if: [需要改模拟逻辑文件, 整图 300 单位平均帧率低于 55, 现有测试需要放宽判定, F01 同 seed RESULT 变化]
---

## 背景
T107（已合并）加了击杀与破城反馈。Lead 看截图后有两处不够：
1. 城门"裂"档（≤66%）几乎看不出，只多了几道横木；"碎"档才明显。玩家在正常镜头距离下要一眼看出门已经受伤。
2. 守军死亡的青绿魂火太小，群战里被单位和尘土淹没。

只改表现层，不碰规则和数值。

## 要做的
1. **"裂"档**（`painted_field.gd`）：
   - 门板上出现 2–3 道明显的深色斜裂纹（平涂、带描边，跟现有低模风格一致），裂纹在正常镜头距离（默认 zoom）下宽度至少约 2–3 像素。
   - 门板整体压暗约 15%，或在裂处露出浅色木茬，二选一，以"一眼看出"为准。
   - "碎"档在"裂"档基础上再加重（缺角、歪斜的板），保持三档逐级递进，不要"裂"和"碎"看起来一样。
2. **魂火**（`feedback_fx.gd`）：
   - 尺寸放大到约现在的 2 倍，上飘高度约 1.5 倍，时长从 0.6 秒加到约 0.9 秒。
   - 加一圈柔和外发光（加法混合或第二层半透明大精灵），颜色仍是 #55dac1，核心偏白。
   - 不能被同点的尘土盖住：魂火的绘制顺序在尘土之上。
   - 节点上限仍为 64，不新增每帧开销明显的东西。
3. 新数值进 `siege_params.json` 的 `feedback` 段，`docs/single-battle-v1.md` 的"击杀与破城反馈"小节同步更新（仍标【议】）。

## 测试
- 原有 33 项全部通过，不放宽；F01（反馈不改结果）、F02（节点上限）、F03（城门分级）必须仍过。
- 如有必要可补一个检查"裂"档贴图/参数确实与"完好"不同的断言。

## 验收
- `tools/verify/single_battle.sh` 全过。
- `full_map_benchmark.gd -- --feedback-stress` 300 单位平均 ≥ 55 fps（Lead 来跑）。
- 截图沿用 `--capture=t107` 预设，输出到 `shots/t108/`（让预设支持换输出目录，或新增 t108 预设复用同样四个镜头）。Codex 沙箱开不了图形就写明命令，Lead 来跑。
- 报告 `reports/agents/T108.md`，开头 YAML 摘要。结束前 `git status --short` 为空，提交不了就列出改过的文件。
