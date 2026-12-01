---
id: T124
title: 灯塔战役灰盒：四层台地地图、光束、崖脚死角、油库、木栅、守军编制、可玩可测
owner: codex
status: queued
branch: codex/t124-lighthouse-graybox
worktree: ../FOF-t124
allowed: [attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege.gd, attempts/single_battle/siege_map.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_bot.gd, attempts/single_battle/siege_metrics.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/siege_params.json, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/camera/, attempts/single_battle/hud/, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/map-lighthouse.md, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/units3d/, attempts/single_battle/terrain/, attempts/single_battle/map_style/greytide_v2.json, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 360
escalate_if: [灰潮港现有测试需要放宽, 整图 300 单位平均帧率低于 55, 某条设计路线在机器人对战里完全走不通（只看能否走通，不看胜率）]
---

## 背景
新单局地图"天涯灯塔"，设计见 `docs/map-lighthouse.md`（全文必读）。本卡先做**灰盒**：地形、路线、规则、守军都真实可玩，画面用现有的灰盒或兜底渲染（`painted_field.gd` 在 `level_height > 0` 时走 `build_fallback()`），美术是后续任务。灰潮港保留不动，它的测试照常通过。

前置：T122（守军弱点、枪兵、索敌、回防）已合并，本卡直接使用 `pike` 兵种和回防逻辑。

## 1. 地图 `map_style/lighthouse.json`（坐标是格子，x 向东，z 向南，镜头从南往北看）
尺寸 96×80。层高沿用 `elevation.level_height`。L0 是海滩层，L1、L2、L3 依次升高一层。
| 区域 | 层 | 范围（x, z, 宽, 深） | 内容 |
|---|---|---|---|
| 北缘森林崖 | 不可走 | 0,0,96,6 | 树林，画面背景 |
| 岬顶 summit | L3 | 60,6,30,16 | 灯塔 4×4 在 (76,10)；守灯人小屋 3×2 在 (66,12)；院子是占领区 |
| 中层平台 terrace | L2 | 26,22,36,8 | 之字坡的中段平台 |
| 东崖哨 eastpost | L2 | 68,22,20,16 | 弓手台在 (74,30)；油库 3×3 在 (82,24)；海蚀洞出口 (84,34) |
| 鹰岩 eagle | L2 | 6,34,16,14 | 弓手台在 (12,40)；南面和西面是崖壁 |
| 渔村 village | L1 | 22,30,46,22 | 4 栋渔屋：(30,40)、(36,46)、(48,44)、(56,38)，各 3×3；驻屯所 6×4 在 (44,31) |
| 西滩 west_beach | L0 | 0,52,56,14 | 船屋前哨 3×2 在 (20,57)；z ≥ 66 是海 |
| 东湾 cove | L0 | 64,44,20,16 | 栈桥 2×8 从 (74,56) 伸进海里；z ≥ 60 是海 |
| 礁石滩 reef | L0 | 84,40,10,22 | 碎石，减速 0.7；海蚀洞入口 (88,56) |
| 海 | — | x ≥ 92 全部，z ≥ 66（西滩前），z ≥ 60（东湾前） | |

坡道和通道（只有这些地方能上下层）：
- 西滩 → 渔村：主坡 8 格宽，x 30–38，z 50–54；侧坡 2 格宽，x 46–48，z 50–54。
- 渔村 → 鹰岩：窄坡 2 格宽，x 22–24，z 40–44（唯一入口）。
- 东湾 → 渔村：石阶 2 格宽，x 64–66，z 44–48。
- 渔村 → 中层平台：之字坡第一段，3 格宽，x 40–43，z 28–32。
- 中层平台 → 岬顶：之字坡第二段，3 格宽，x 58–61，z 20–24。坡顶有木栅门（复用城门结构，可破坏，耐久【议】），位置 (58,19,3,1)。
- 东崖哨 → 岬顶：攀崖小路 1 格宽，x 86–87，z 20–22。攀爬耗时按 `climb_seconds_per_level` 的 2 倍算。
- 海蚀洞：入口 (88,56) → 出口 (84,34)，沿用现有洞穴规则（只有刺客能进）。

亡灵部署：边线以外的 L0 和海面（西滩、东湾、礁石滩、海）。刺客的 `allow_city` 规则照旧，城内对应 L1 及以上。

## 2. 新规则（`docs/map-lighthouse.md` 第 3 节）
- **崖脚死角**：目标在崖壁水平 1.5 格内，并且比弓手低至少一层时，弓手不能瞄准它。只对高处往低处射有效。
- **灯塔光束**：
  - 光源在灯塔顶，扇形张角 20°，长 60 格，12 秒转一圈，顺时针。
  - 只照到 L1 及以下的格子，L2 以上照不到。
  - 被照到的亡灵在照到期间和之后 1 秒内算作"已被察觉"：调度器的感知计入它；在射程（含高度加成）内的弓手可以瞄准它，不受平时的视野限制。
  - 光束角度只由模拟时间决定，保证确定性。
- **油库**：可占领点，占领计时沿用 `capture.seconds`。亡灵占领后，光束在 20 秒内逐渐熄灭，之后不再恢复。守军可以夺回，但不会重新点亮光束。
- **胜负**：亡灵占领岬顶即胜；天亮（`night_seconds`）或冥火耗尽且场上没有亡灵即负。

## 3. 守军编制（总 36）
| 战区 | 驻军 | 备注 |
|---|---|---|
| west_beach 船屋前哨 | 盾 2 | outpost |
| cove 栈桥前哨 | 盾 2 | outpost |
| village | 盾 4 | |
| barracks 驻屯所 | 盾 4、骑 3 | 预备队 |
| eagle 鹰岩 | 弓 3、盾 2 | min_garrison 2 |
| eastpost 东崖哨 | 弓 2 | |
| switchback 木栅 | 枪 3 | |
| summit 岬顶 | 盾 3、枪 3、弓 2 | 弓手站在灯塔回廊（L3 高度再加半层，射程加成按 L3 算） |
| 增援 | 沿用 `reinforcements`，从北缘 (74,7) 出现 | |

## 4. 运行入口
- `godot --path . res://attempts/single_battle/main.tscn -- --map=lighthouse` 能玩。不带参数时默认仍是灰潮港（demo 定稿后由 Lead 切换默认）。
- HUD 的战区标签、占领进度、光束在小地图或地面上的可视化（灰盒阶段画一个半透明扇形就行）。
- 机器人策略 `siege_bot.gd` 增加三条路线的策略：主路 `main`、东湾 `cove`、刺客走洞关灯再主攻 `cave_oil`。现有的 `mixed` 策略适配新地图。

## 5. 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **L01 连通性**：从西滩到岬顶的寻路只经过列出的坡道。把鹰岩窄坡封住后，鹰岩不可达。
- **L02 崖脚死角**：鹰岩弓手对崖脚 1 格处的丧尸不能瞄准，对 3 格处的可以。
- **L03 光束确定性**：同一 seed 跑两次，光束角度序列完全相同；被照到的亡灵在照射期间算作被察觉，离开光束 1 秒后不再算。
- **L04 油库熄灯**：占领油库后 20 秒内光束强度降到 0，之后一直是 0。
- **L05 木栅**：木栅关闭时，之字坡不能通行；破坏后可以通行。
- **L06 回防**：在东湾佯攻，驻屯所的预备队被调走；亡灵全部撤走或死亡后，预备队在 6–8 秒内开始回防。
- **L07 机器人对战**：每个策略跑 10 个 seed，报告胜率、平均结束时间、剩余冥火、各路线的亡灵损失。
  - 只用于确认三条路线都能走通（每条路线至少有一个策略能打进灯塔院子）；胜率和数值平衡不作为验收项，不要为胜率调数值（用户：demo 期间不调难度）。
  - 达不到合格线时，可以调守军编制和光束参数，写进报告；连地图结构都要改的，升级给 Lead。
- 灰潮港原有测试全部通过，不放宽。

## 验收
- `tools/verify/single_battle.sh` 全过。
- 灯塔地图整图 300 单位平均帧率不低于 55（Lead 来跑，需要提供 `full_map_benchmark.gd -- --map=lighthouse` 的入口）。
- 截图 `--capture=t124` 输出到 `shots/t124/`：
  - `01-overview.png`：全图。
  - `02-beam.png`：光束扫过西滩。
  - `03-switchback.png`：之字坡和木栅。
  - `04-eagle.png`：鹰岩弓手射击海滩。
- `docs/map-lighthouse.md` 更新实际坐标和调过的参数。
- 报告 `reports/agents/T124.md`，开头 YAML 摘要写明测试结果、机器人对战表、帧率风险。**报告和提交优先**。如果沙箱无法提交，在报告里说明，Lead 来提交。
