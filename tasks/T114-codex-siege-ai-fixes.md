---
id: T114
title: 单局模拟修正：卡门、索敌规则、守军反应、哨岗位置、刺客城内部署
owner: codex
status: queued
branch: codex/t114-siege-ai-fixes
worktree: ../FOF-t114
allowed: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/siege_swordsman.gd, attempts/single_battle/siege_map.gd, attempts/single_battle/siege_bot.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/siege_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege_view.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/units3d/, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, scripts/, proto/, tasks/, art/, docs/canon/, docs/map-greytide-v2.md]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [需要改 forbidden 里的视图文件, 整图 300 单位平均帧率低于 55, 现有行为测试需要放宽判定, 索敌规则和 docs/single-battle-v1.md 已有【定】冲突]
---

## 背景
用户 2026-12-01 试玩灰潮港 v2（T113）后的反馈，本卡只处理模拟层。表现层和界面另有 T115 并行，**两张卡不能改同一个文件**；T115 的视图参数放在新文件 `view_params.json`，本卡不要碰。

用户原话：
- "丧尸和巨人会卡墙（城门）"
- "守军反应不够灵敏（里面死光了外面哨岗不动，这个位置也要稍微调一下）"
- "所有兵种攻击偏好都有索敌范围。视野距离内没有偏好单位就近攻击。"

## 要做的
1. **卡门**：丧尸和巨人在城门、可破墙段前卡住不动（贴着墙推、来回抖、或者堵成一团不进攻）。
   - 先复现：给出能稳定复现的 seed 和时间点，查清原因（寻路目标落在墙格里、攻击距离算到格中心而不是门的边缘、碰撞分离把单位推出攻击距离、T112 的横向偏移把单位推到门洞外侧等），写进报告。
   - 修正后：到达城门的单位在 1 秒内开始攻击门；门破开后单位在 2 秒内穿过门洞，不在门框两侧卡住。
2. **索敌规则统一【定，用户原话】**：每个兵种都有"偏好目标 + 索敌范围"。偏好目标在索敌范围内时优先打它；范围内没有偏好目标时，**就近攻击视野内的任意敌人**；视野内也没有敌人就按原来的路线推进或回防。数值进 `siege_params.json` 的 `units.<兵种>.targeting`，下表是 Lead 的初值，可按实测调整，文档里标【议】：

   | 兵种 | 偏好目标 | 偏好索敌范围 | 视野（就近攻击范围） |
   |---|---|---|---|
   | 普通丧尸 | 无（只就近） | — | 6 |
   | 缝合巨人 | 城门、可破墙段 | 12 | 4 |
   | 暗影刺客 | 弓兵 | 12 | 5 |
   | 巫妖 | 骑兵（打断冲锋） | 8 | 7 |
   | 盾兵 | 正在攻击城门或墙段的单位 | 8 | 6 |
   | 弓兵 | 巫妖，其次丧尸 | 10 | 9（射程） |
   | 骑兵 | 刺客、巫妖 | 10 | 7 |

   - 巨人的偏好是建筑：门或墙段在 12 格内就去砸，被敌人贴身围住时（视野 4 内）先打人，再回去砸门。保留已有的"横扫"规则。
   - 刺客的潜行规则不变：潜行中的刺客不会被守军索敌。
   - 目标切换要有滞后（例如当前目标仍在视野内时，至少保持 1 秒才换），避免来回换目标抖动。
3. **守军反应**：
   - 守军不再死守原位。某个区域没有敌人时，空闲守军按威胁去增援：城门或墙段正在被攻击，或者城内出现亡灵，就去增援最近的受威胁点。
   - **城外据点（桥头哨塔、渔棚）**：开局守在原位，作为第一批接触战；如果 8 秒内视野里没有敌人、而城内已经开打，就撤回城内增援（从城门或最近的入口进城）。城门已经被亡灵占住时，改为从背后夹击门口的亡灵。
   - 城内守军全部阵亡、外面还有守军时，外面的守军必须动起来，不能原地站到天亮。
4. **哨岗位置**：现在城外据点离亡灵的主进攻路线太远，没人经过，守军就一直站着。调整 `greytide_v2.json` 里桥头哨塔和两处渔棚的位置和守军站位：
   - 渔棚放在海滩登陆点到城门的必经路线旁边（离主路线 4–8 格），亡灵冲城门时会被侧面骚扰。
   - 桥头哨塔放在桥的东岸桥头，正对过河去可破墙段的路线。
   - 改完给俯视截图，标出新旧位置。改动要符合 `docs/map-greytide-v2.md`（只读）的结构，那份文档里的据点位置以本卡为准，报告里列出需要 Lead 更新的段落。
5. **刺客城内部署（修 T113 的错误）**：恢复"暗影刺客可以部署在城墙内的空地上"（用户此前已定）。普通丧尸、巨人、巫妖仍然只能放在城外。城内的禁放区（建筑、墙、水面）对刺客依然生效。
6. **倍速的接口**：T115 会在界面上加 1× / 2× 倍速按钮。模拟需要提供一个设置倍速的接口（例如每帧跑 N 个固定步），要求同一 seed 在 1× 和 2× 下 `RESULT` 完全相同。接口名写进报告，T115 按报告接入；如果 `siege_params.json` 已有 `simulation_speed` 可以直接用，写清楚怎么用。

## 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **G01 不卡门**：10 个丧尸、2 个巨人从海滩冲城门，统计"贴近城门 2 格内、超过 3 秒没攻击也没移动"的单位数，要求为 0；门破后 5 秒内至少 80% 的单位已经进入门内。
- **G02 索敌偏好**：刺客附近同时有弓兵和盾兵，刺客打弓兵；把弓兵移出 12 格外，刺客就近打盾兵。巨人在 12 格内有城门时去砸门；被 3 个盾兵贴身围住时先打人。
- **G03 就近攻击**：偏好目标不在范围内、视野内有敌人时，单位在 0.5 秒内开始攻击最近的敌人，不会直接走过去。
- **G04 据点回援**：城内开打、据点视野内 8 秒没有敌人，据点守军开始向城内移动；城内守军全灭时，城外守军在 10 秒内全部开始移动。
- **G05 刺客城内部署**：刺客可以放在城内空地，其他三种亡灵放不进城内。
- **G06 倍速一致**：seed 7、11、23 在 1× 和 2× 下 RESULT 相同。
- 原有测试全部通过，不放宽。规则变了，同 seed 的 RESULT 会变化，这是允许的，报告里给出 seed 7、11、23 的新旧 RESULT 对照。

## 验收
- `tools/verify/single_battle.sh` 全过。
- `full_map_benchmark.gd -- --feedback-stress` 300 单位平均 ≥ 55 fps（Lead 来跑）。
- 截图 `--capture=t114` 输出到 `shots/t114/`：`01-gate-assault.png`（丧尸和巨人在砸城门，没有卡住）、`02-outposts.png`（俯视，标出据点新旧位置）、`03-reinforce.png`（据点守军撤回城内增援）。
- 报告 `reports/agents/T114.md`，开头 YAML 摘要：卡门原因、G01–G06 结果、RESULT 新旧对照、倍速接口名、需要 Lead 更新的文档段落。结束前 `git status --short` 为空，提交不了就列出改过的文件。
