---
id: T128
title: 灯塔守军加强：弓兵配步兵、枪兵守长坡（高伤害高击退），冥火上限 200
owner: codex
status: queued
branch: codex/t128-lighthouse-garrison
worktree: ../FOF-t128
allowed: [attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege_params.json, attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_swordsman.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_bot.gd, attempts/single_battle/siege_metrics.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/hud/, attempts/single_battle/fx/, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/map-lighthouse.md, docs/units.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/map_style/full_*.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/units3d/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 360
escalate_if: [灰潮港的行为测试因非数值原因失败, 枪兵改动让灰潮港任一路线完全打不通, 长坡在 T127 的新地形里不存在]
---

## 背景
T127 已把灯塔图改成大陆伸出的岬角，中层平台到岬顶院子之间有一条长 10–12 格、宽 3 格的长坡，坡顶是之字坡木栅（见 `docs/map-lighthouse.md` 和 `lighthouse.json`）。

**用户 2026-12-01 原话**："冥火上限改成200。守军太少了，一队弓箭手至少配一队步兵吧，枪兵守长坡，有高伤害和击退。这样只有用远程的巫妖才能突破"

这是用户明确的玩法决定，本卡按它改数值和编制。

## 1. 冥火上限
- `siege_params.json` 的 `economy.capacity` 从 100 改成 200（全局，两张图都改）。开局值、恢复曲线不动。
- HUD 冥火条按新上限显示。`docs/units.md` 第 24 行的"上限 100"改成 200。

## 2. 守军编制（lighthouse.json 的 garrisons）
- **每一队弓兵都配一队步兵**（盾兵或枪兵，人数不少于弓兵），步兵站在弓兵和来敌方向之间 1.5–3 格处，弓兵被近身时步兵优先回援。鹰岩、东崖哨、岬顶院子的弓兵都要满足。
- **长坡枪兵**：长坡上布 2 排枪兵（每排 3 人，共 6 人），坡顶木栅后再有 1 队弓兵 + 1 队盾兵。
- 其他前哨（西滩、东湾、渔村、驻屯所预备队）人数可适当增加，守军总数从 33 增加到 50–60。帧率不能因此低于 T127 合并后的水平 3 fps 以上。
- 编制表同步写进 `docs/map-lighthouse.md` 第 4 节。

## 3. 枪兵：高伤害、高击退、守坡
- 枪兵伤害、击退明显提高：起始参考伤害 1 → 2，击退 0.7 → 1.6（可调）。被击退的亡灵沿坡下滑，挤在后面的亡灵也被推开。
- 守长坡的枪兵是"守位"模式：架枪后不离开坡道追击（leash 只到坡内），面朝坡下。对普通丧尸、刺客、巨人的正面冲坡要能顶住。
- 枪兵的已有弱点保留：停步 0.6 秒才架好枪，贴近 0.7 格内前摇翻倍，转身慢。远程打击对枪兵正常生效。
- 改的是枪兵通用数值，灰潮港也受影响。灰潮港测试因为数值变化需要改期望值的可以改，报告里逐条列出；行为逻辑失败按 escalate_if 处理。

## 4. 巫妖是长坡的解法
- 巫妖射程 6.4 大于枪兵 1.8；巫妖站在坡下或坡侧，可以在枪兵够不到的地方把枪兵打掉或眩晕，之后近战部队才能上坡。
- 不用为此加强巫妖。如果实测巫妖站位被地形挡住（坡两侧的崖边视线）、根本打不到坡上的枪兵，报告给出原因和建议，不要自己改地形。

## 5. 验收
- `tools/verify/single_battle.sh` 退出 0。
- 新增行为测试（长坡场景，用灯塔图的真实长坡）：
  - L20：30 名普通丧尸正面冲坡，6 名架好的枪兵守住（坡顶木栅未被攻破，枪兵存活 ≥ 4）。
  - L21：2 名缝合巨人 + 10 名丧尸冲坡，同样守住。
  - L22：3 名巫妖 + 10 名丧尸，巫妖先在射程外消耗枪兵，60 秒内突破到木栅。
  - L23：每个弓兵阵地旁 3 格内都有步兵（静态检查编制）。
- 机器人四种打法（main / cove / cave_oil / mixed）种子 1–5 的胜负和用时写进报告，作为参考，不作为验收。
- 截图 `godot --path . res://attempts/single_battle/main.tscn -- --map=lighthouse --capture=t128` 输出到 `shots/t128/`：长坡枪兵阵、枪兵把丧尸顶下坡的瞬间、巫妖在坡下施法、弓兵与步兵的配对阵地。若沙箱打不开窗口，写明，Lead 来跑。
