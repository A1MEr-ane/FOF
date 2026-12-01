---
id: T120
title: 亡灵数值调整（消耗、冥火恢复、巨人、丧尸）与视觉（丧尸疯狂感、刺客可读性、狂化特效）
owner: codex
status: queued
branch: codex/t120-balance-visuals
worktree: ../FOF-t120
allowed: [attempts/single_battle/siege_params.json, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/units3d/, attempts/single_battle/hud/, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, docs/units.md, reports/agents/]
forbidden: [attempts/single_battle/siege_director.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/map_style/, attempts/single_battle/terrain/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [整图 300 单位平均帧率低于 55, 现有行为测试需要放宽判定, 需要改 allowed 以外的文件, 需要重做模型或骨骼]
---

## 背景
用户 2026-12-01 试玩后的要求（原话）：
- "兵种消耗也要改，依次做成5，15，60，25。冥火恢复速度对应增加一倍。"
- "削弱巨人的攻击伤害，暗影刺客看上去是一团黑，增加丧尸的移动速度，让它们看起来更疯狂。"
- "狂化要有视觉效果"

本卡是数值和表现，地图不动。数值改动会改变固定种子的战报，**V03、G06 的基准允许按本卡重录一次**。报告里列出新旧基准的胜负和关键指标对比（胜负、剩余冥火、守军剩余、结束时间）。

## 要做的
### 1. 数值（`siege_params.json`）
- 消耗：普通丧尸 `ghost` 5，暗影刺客 `assassin` 15，缝合巨人 `giant` 60，巫妖 `lich` 25。卡面显示整数，和实际消耗一致。
- 冥火恢复：`economy.regen_curve` 每一档速率乘 2（1.1/1.55/2.4/3.3 → 2.2/3.1/4.8/6.6）。初始值和上限不变。
- 巨人攻击伤害：`giant.damage` 1.4 → 0.9【议】。血量不变。
- 丧尸移动速度：`ghost.speed` 2 → 2.5【议】。
- `docs/units.md` 和 `docs/single-battle-v1.md` 里对应的数值同步，标【议】，注明用户 2026-12-01 要求。

### 2. 丧尸看起来更疯狂（表现层）
- 跑动姿态前倾，步频比现在快约 1.3 倍，手臂乱甩，头部有不规则抖动。每个丧尸的相位、幅度略有随机，不能整齐划一。
- 移动中偶尔有短促的冲刺或踉跄（纯表现，不改模拟位置）。
- 用现有骨骼和动画混合或程序化叠加实现，不重做模型。T116 的贴地修正（脚底不低于地面）必须保持。

### 3. 暗影刺客可读性
现在远看是一团黑。要求：
- 保留暗色调，但轮廓要读得出人形：加一圈冷色边缘光（青绿冥火色 #55dac1 的低饱和版本），兜帽下两点亮眼，双刃有细的冥火刃光。
- 身体明暗分出两到三层（斗篷、身体、刃），不再是一块平黑。
- 截图里在草地、沙滩、石板三种地面上都能一眼认出是刺客，并且能和普通丧尸区分开。

### 4. 狂化法术视觉效果
现在只有数值没有表现。设计（Lead）：
- **施放瞬间**：施法点地面炸开一圈紫红色冲击波环（#c03ad8 附近，配合冥火青绿做对比），扩到法术半径后停住。
- **持续期间**：法术范围内地面有一层半透明紫色光圈，边缘有缓慢旋转的符纹或细粒子，持续时间结束前 1 秒开始闪烁、淡出。
- **受影响的亡灵**：身体叠一层脉动的紫红色调（压暗叠色，不能是加亮，避免 T117 的白闪问题），头顶冒出向上飘的紫色怒气粒子，动画播放速度和模拟里的加速倍率一致。离开范围或效果结束后 0.3 秒内恢复。
- 粒子复用 `feedback_fx` 的批次，不能每个单位一个节点。
- 参数放 `view_params.json`。

## 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **B01 消耗**：四种亡灵的部署扣费分别为 5/15/60/25，卡面显示一致。
- **B02 冥火恢复**：同样 30 秒内恢复量是旧曲线的 2 倍（误差 2%）。
- **R01 狂化表现**：施放后 0.2 秒内出现地面光圈；范围内亡灵的狂化叠色强度 > 0，范围外为 0；结束后 0.3 秒内全部恢复为 0。施放期间 K01 的亮度跳变检测仍然通过。
- 原有测试全部通过，不放宽（V03、G06 按上面说明重录基准）。

## 验收
- `tools/verify/single_battle.sh` 全过。
- 整图 300 单位平均帧率不低于 55（Lead 来跑）。
- 截图 `--capture=t120` 输出到 `shots/t120/`：
  - `01-zombie-run.png`：一群丧尸奔跑的近景。
  - `02-assassin.png`：刺客分别在草地、沙滩、石板上，旁边有普通丧尸作对比。
  - `03-frenzy-cast.png`：施放瞬间。
  - `04-frenzy-active.png`：持续期间，范围内外都有亡灵。
- 报告 `reports/agents/T120.md`，开头 YAML 摘要写明测试结果、新旧基准对比、帧率风险。**报告和提交优先**。如果沙箱无法提交，在报告里说明，Lead 来提交。

## Lead 补充（2026-12-01，第一轮被 B02 阻塞后）
- 第一轮结论：丧尸移速 2.5 时，B02 只有 3/10 通过（旧速度 9/10）。用户明确要求丧尸更快，**不降速，也不放宽 B02**。
- 先查原因。允许为此修改 `siege_unit.gd`、`siege.gd` 里的排队、让行、改道逻辑。可能的原因有：
  - 停滞判定、改道判定的阈值用的是固定距离或固定时间，没有按速度换算。
  - 速度变快后分离推力和前进方向打架，造成互锁。
- 修完后 B02 不低于 5/10，同时 T116 的 J02–J05（抽搐、参战比例）不能退步。
- 然后完成原卡第 2–4 节的视觉部分（丧尸疯狂感、刺客可读性、狂化特效），以及 B01、B02、R01 测试和截图。
- 报告里写明 B02 的根因和修法。
