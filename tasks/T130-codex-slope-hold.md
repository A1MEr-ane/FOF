---
id: T130
title: T128 续：长坡要守得住（坡顶整阵联防），只有巫妖能破
owner: codex
status: queued
branch: codex/t128-lighthouse-garrison
worktree: ../FOF-t128
allowed: [attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege_params.json, attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_swordsman.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_bot.gd, attempts/single_battle/siege_metrics.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/map-lighthouse.md, docs/units.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/map_style/full_*.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/units3d/, attempts/single_battle/fx/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 4
max_minutes: 360
escalate_if: [灰潮港任一路线完全打不通, 灰潮港行为测试因非数值原因失败]
---

## 背景
本卡接着 T128 在同一个分支和工作树上做（`codex/t128-lighthouse-garrison`，`../FOF-t128`）。先读 `reports/agents/T128.md`。T128 的结果：L20 失败（30 丧尸 30.5 秒把 6 枪兵全歼），L21 失败（只剩 3 名枪兵），N02 还在断言上限 100，L07 的纯丧尸回放进不了岬顶。

**用户原话**："守军太少了，一队弓箭手至少配一队步兵吧，枪兵守长坡，有高伤害和击退。这样只有用远程的巫妖才能突破"

Lead 决定：
1. **长坡是一个整体阵地**：两排枪兵、坡顶木栅、木栅后的弓兵和盾兵一起防守。L20 和 L21 改成用这个完整阵地来测，不再让 6 名枪兵孤军守坡。目标是弓兵在坡顶持续放箭，枪阵把冲上来的亡灵顶回坡下，在坡上反复消耗亡灵。
2. **数值可以继续往上调**，以 L20、L21 通过为准，下面是参考方向，自己选组合：
   - 枪兵伤害 2→3，或者对普通丧尸一击致死；
   - 击退把亡灵沿坡推下 2 格以上，并连带推开身后的亡灵（链式推挤）；
   - 坡道上的亡灵上坡减速（只在长坡格子上生效，参数放 lighthouse.json）；
   - 枪兵在坡上受到正面近战伤害减半（架枪状态）；
   - 后排枪兵补位：前排倒下时后排上前顶住。
   改的是枪兵通用数值的话，灰潮港也会受影响，可以接受；数值期望变化逐条列出。
3. **巫妖必须仍然能破**：L22（3 巫妖 + 10 丧尸，60 秒内到木栅）必须继续通过。巫妖不加强。
4. **L07 改期望**：灯塔图的纯丧尸 main 和 cove 回放进不了岬顶，这就是用户要的设计。L07 改成：纯丧尸打法在长坡被挡住是预期结果；带巫妖的打法（mixed 或给机器人加一个带巫妖的长坡打法）种子 1–3 至少 2 个能进岬顶。cave_oil 路线保持能进。
5. **N02**：期望改成上限 200。

## 验收
- `tools/verify/single_battle.sh` 退出 0。
- L20：30 丧尸冲完整长坡阵地，木栅不破，枪兵存活 ≥ 4。
- L21：2 巨人 + 10 丧尸，同上。
- L22：3 巫妖 + 10 丧尸，60 秒内到木栅。
- 报告列出最终数值，以及灰潮港测试期望的变化。
- 截图沿用 `--capture=t128`；沙箱打不开窗口就写明，Lead 来跑。
