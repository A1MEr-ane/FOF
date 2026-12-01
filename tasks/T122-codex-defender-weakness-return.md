---
id: T122
title: 守军弱点（后摇机制）、新增枪兵（模拟）、索敌与回防逻辑
owner: codex
status: queued
branch: codex/t122-defender-ai
worktree: ../FOF-t122
allowed: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_swordsman.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_bot.gd, attempts/single_battle/siege_metrics.gd, attempts/single_battle/siege_params.json, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/units.md, docs/map-lighthouse.md, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege_view.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/units3d/, attempts/single_battle/hud/, attempts/single_battle/terrain/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [需要改表现层文件, 现有行为测试需要放宽判定（基准重录除外）, 整图 300 单位 headless 模拟耗时比现在多 30% 以上]
---

## 背景
用户 2026-12-01：
- "加上 badnorth 这样的弓兵被近身难以反击，枪兵移动难攻击的机制（通过受击后摇等等实现，总之每个守军要有可以针对的弱点）"
- "守军在没有可见敌人的情况下会回防"
- "索敌回防逻辑优化，兵种克制"

设计见 `docs/map-lighthouse.md` 第 3、4、4.1 节。本卡只做模拟和规则，在现有灰潮港地图上实现和测试。灯塔地图是下一张卡。枪兵的模型由 T123 并行制作，本卡里枪兵的表现先借用盾兵模型（只在 `siege_params.json` 和模拟里加 `pike` 兵种），T123 合并后由 Lead 接上。

战报基准（V03、G06）允许重录一次。报告里列出新旧对比。

## 要做的
### 1. 通用：攻击前摇、后摇、受击硬直
- 每个兵种的攻击拆成三段：前摇 `windup`、出手、后摇 `recovery`，参数放进 `units.<kind>`。前摇期间被击中会打断攻击并进入受击硬直 `hit_stagger`，硬直中不能攻击、不能转身。
- 现有数值（`cooldown`）换算成三段后，总节奏和现在接近，这次不重做平衡。

### 2. 守军弱点（数值【议】）
| 守军 | 规则 |
|---|---|
| 盾兵 `shield` | 转身速度上限约 180°/秒；正面 ±60° 内受伤乘 `front_damage_scale`，侧面、背后全额；受击硬直期间不能转身 |
| 弓兵 `archer` | 有敌人在 1.2 格内时不能放箭，只能用 `melee_damage` 近战，近战前摇 0.6 秒；拉弓 1.0 秒，期间受击就打断，并进入 0.5 秒硬直；被近身时优先后撤一步再拉弓（撤不开就近战） |
| 枪兵 `pike`（新增） | 攻击距离 1.8 格；只有站定才能攻击，停步后要架枪 0.6 秒；移动时 `can_attack=false`；敌人贴到 0.7 格以内，前摇翻倍；对冲锋中或大型单位（巨人）先手反刺，伤害 ×1.6 |
| 骑兵 `cavalry` | 冲锋需要 `charge_min_range` 以上的直线助跑，路线上的地形宽度不足 2 格（坡道、木栅、窄门）时不能发起冲锋；冲锋结束后 1.2 秒硬直，期间受伤 ×1.3 |

亡灵这边也要有可读的弱点，保持克制循环：巨人前摇长（约 0.8 秒）怕枪兵先手；刺客血少，被盾兵正面挡住打不进去；巫妖怕骑兵。详细写进 `docs/units.md`，标【议】。

### 3. 索敌优化
- 守军选目标的打分加入：距离、目标是否正在攻击友军、兵种克制偏好（现有 `preferences`）、目标是否在硬直中，以及离锚点的距离（不追出拴绳 `defender_leash`）。
- 防止目标来回切换：换目标需要新目标的分数比当前高 25% 以上，并且至少锁定 0.8 秒。
- 弓兵优先射正在攻击友军的亡灵，其次是巫妖，然后是最近的目标。不射正在和友军近战、并且被友军身体挡住的目标（可以用简单的视线遮挡近似）。

### 4. 回防【定，用户要求；6 秒是【议】】
- 被调走的守军（支援、夺回、前哨救援），到达后连续 6 秒自己视野内没有可见的亡灵，并且所在战区的威胁低于阈值，就返回原岗位 `home`。
- 返回途中看到亡灵照常交战，交战结束后继续返回。
- 原岗位被亡灵占领时，改去最近的己方战区。
- 调度日志 `record` 增加 `return_home` 事件。

### 5. 枪兵加入编制（灰潮港上做验证）
在 `greytide_v2.json` 的城门内校场 `yard` 驻军里放 4 个枪兵，替换 4 个盾兵。

## 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **W01 弓兵被近身**：1 个丧尸贴到弓兵身边，10 秒内弓兵放箭次数为 0（或者先后撤成功拉开 1.2 格后才放箭），近战伤害输出明显低于远程。
- **W02 枪兵移动不能攻击**：枪兵沿路移动时，经过敌人身边不出手；停下 0.6 秒后才出手。
- **W03 枪兵克巨人**：1 枪兵对 1 巨人正面，枪兵先手命中次数 ≥ 1。
- **W04 盾兵侧背**：同样 3 个丧尸，从正面打和从背后打，盾兵掉血比例至少相差 1.6 倍。
- **W05 骑兵窄地**：在宽 1.5 格的坡道上不发起冲锋；开阔地正常冲锋；冲锋后 1.2 秒内不能攻击。
- **W06 打断**：弓兵拉弓期间被击中，这一箭不发出。
- **A01 不乱换目标**：两个距离接近的亡灵在弓兵面前来回移动，10 秒内目标切换不超过 4 次。
- **H01 回防**：在一个战区制造威胁，调来支援，然后移除所有亡灵，支援在 6–8 秒后出发回原岗，并且最终到达。
- **H02 回防途中交战**：回防路上放一个亡灵，守军先交战，打完继续回防。
- **H03 原岗失守**：原岗位被占领时，守军去最近的己方战区，不回原岗。
- 原有测试全部通过，不放宽。V03、G06 重录基准，报告里写新旧对比。

## 验收
- `tools/verify/single_battle.sh` 全过。
- headless 整局耗时不比现在多 30% 以上（报告里给出前后数据）。
- 报告 `reports/agents/T122.md`，开头 YAML 摘要。**报告和提交优先**。如果沙箱无法提交，在报告里说明，Lead 来提交。
