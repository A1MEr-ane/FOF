---
id: T123
title: 枪兵 3D 低模与动作；修骑兵的马太方、三种丧尸变体看不出区别
owner: codex
status: queued
branch: codex/t123-pikeman-model
worktree: ../FOF-t123
allowed: [tools/blender/, assets/models/units/, attempts/single_battle/units3d/lineup.gd, attempts/single_battle/units3d/lineup.tscn, attempts/single_battle/units3d/unit_catalog.gd, attempts/single_battle/units3d/bench.gd, docs/unit-3d.md, reports/agents/]
forbidden: [attempts/single_battle/siege*.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/map_style/, attempts/single_battle/terrain/, attempts/single_battle/tests/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/verify.sh parse
retry_limit: 3
max_minutes: 240
escalate_if: [需要改 unit_art.gd、unit_actor.gd、bone_atlas.gd 现有函数的签名或行为, 300 单位混编 p95 帧时间超过 20ms]
---

## 背景
T122 在模拟里新增守军兵种枪兵 `pike`（规则见 `docs/map-lighthouse.md` 第 4.1 节）：站定后用长枪远距离刺击，移动中不能攻击，停步后要架枪。本卡按 T104 的同一套管线（`tools/blender/` 的批量建模脚本、同一骨架、卡通材质、墨线、接触影、月夜光照）把模型和动作做出来。另外修两个旧问题。

## 1. 枪兵 `pikeman`
- 比例、材质、边光和盾兵、弓兵同一家族（Q 版约 2.3 头身，守军边光暖金）。
- 辨识点：
  - 一根很长的枪，约身高的 2.2 倍，远看就能和盾兵、弓兵区分。
  - 小圆盔加护颈。
  - 胸前交叉皮带。
  - 没有盾。
  - 配色用守军的蓝和米白，枪杆深木色，枪头亮钢色。
- 动作：
  - `idle`：枪立在身侧。
  - `walk`：枪扛在肩上、枪尖朝后上方。读出"移动时不能攻击"。
  - `brace`：架枪。0.6 秒内从扛枪放平到前指，下盘压低。这是停步后能攻击的信号。
  - `attack`：长距离直刺，带明显的收枪后摇。
  - `hit`、`death`。
- 面数 600–1,200。生成 `assets/models/units/pikeman.scn` 和 `pikeman.json`（事件帧格式照现有：打击帧、落脚帧，加 `brace_done`）。
- 在 `unit_catalog.gd` 的 `KINDS` 里加 `pikeman`，边光算作守军。只新增，不改现有函数行为。

## 2. 骑兵的马太方
现在马身像个箱子。改成：
- 圆胸、收腹、圆臀，脖子有弧度，头型短而圆，仍然是 Q 版。
- 鬃毛和尾巴做成大块的形状，奔跑时会甩动。
- 面数仍然不超过 2,000。

## 3. 丧尸三个变体看起来一样
三个变体在剪影上要有明显区别：
- 体型：瘦高、矮胖、驼背。
- 残缺部位：断臂、露肋、歪头。
- 破衣颜色：灰褐、暗绿、旧蓝。
混在一群里也能看出不是复制粘贴。骨架和动作共用，不改接口。

## 验收
- `tools/verify/verify.sh parse` 通过。
- 截图 `shots/t123/`：
  - `01-lineup.png`：8 个兵种近景并排，含枪兵。
  - `02-pikeman-actions.png`：枪兵 idle、walk、brace、attack 的关键帧格图。
  - `03-cavalry.png`：骑兵前后对比。
  - `04-zombies.png`：三个丧尸变体并排，再加一张 20 只混在一起的中景。
- 基准：`bench.tscn` 混编（8 兵种共 300 单位）p95 ≤ 20 ms，给数据。
- `docs/unit-3d.md` 补充枪兵和修改说明。
- 报告 `reports/agents/T123.md`，开头 YAML 摘要。截不了图就写明入口命令，由 Lead 来截。**报告和提交优先**。
