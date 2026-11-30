---
id: T113
title: 灰潮港 v2：新地图布局（灰盒）与战术时间实测
owner: codex
status: queued
branch: codex/t113-greytide-v2
worktree: ../FOF-t113
allowed: [attempts/single_battle/map_style/, attempts/single_battle/siege_map.gd, attempts/single_battle/siege.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_params.json, attempts/single_battle/battle_assets.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/camera/, attempts/single_battle/terrain/, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/units3d/, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_spatial.gd, scripts/, proto/, tasks/, art/, docs/canon/, docs/map-greytide-v2.md]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [需要改 siege_unit.gd 或 siege_spatial.gd, 整图 300 单位平均帧率低于 55, 现有行为测试需要放宽判定（只因坐标迁移而改夹具位置不算放宽）, 设计文档里的尺寸互相矛盾或放不下]
---

## 目标
用户已确认新地图布局：`docs/map-greytide-v2.md`（必读，第 2–5 节是本任务的规格）。本任务把单局地图换成这张 88 × 72 格的"灰潮港"，**先做灰盒**：规则数据、地形、城防、守军配置正确，并实测战术时间。美术沿用 T111 现有的画风管线，能正确画出新地形即可，不追求精修（精修是下一个任务）。

## 要做
1. **地图数据**：按文档第 2–4 节重写 `grey_tide.json`（或新建 `greytide_v2.json` 并切换过去，旧文件保留不删）。格网 88 × 72，以文档里的示意坐标为准，尺寸按第 4 节的表：
   - 北面断崖：不可行走，不可部署；主堡背靠断崖，北面不建墙。
   - 东面港湾：伸进城里的水湾，城墙两端止于水边；湾口立港塔（装饰兼弓手位）。东北短墙从断崖修到港湾北岸。
   - 西面河：从北流入海，不可行走；河上一座 3 格宽的桥，桥头有哨塔；河和西城墙之间留 10 格宽的河岸带。
   - 南墙是主防线，城门居中，两侧有门塔；西墙中段为可破墙段。
   - 主堡前的矮内墙中间留 3 格宽的门洞，不可破坏。
   - 门前开阔地 20 × 12，门内校场 12 × 8，中央广场 14 × 10，主堡内院 16 × 8，码头 18 × 5；西区民房之间留 2 格窄巷和小院。
   - 营房放在城门东侧（守军预备队从这里出发）。
   - 地道：入口在海滩东侧礁石，出口在港区仓库院子。
   - 城外据点：桥头哨塔和两处海滩渔棚，开局各有小股守军。
   - 撤离：主堡攻占后，守军从主堡走到码头登船；码头和船在城内水边。
2. **zones、routes、部署区**：战区按新布局划分（至少：登陆海滩、门前开阔地、河岸带、门内校场、中央广场、西区、港区、主堡内院）。路线意图沿用 T112 的方式（只标出要去的缺口：城门、可破墙段、地道）。部署：城墙以内整体禁放，各兵种禁放带规则不变，断崖、河、港湾不可部署（幽灵接口照旧）。
3. **镜头**：边界和最远缩放适配新尺寸，最远时看不到格网外的边。
4. **地形外圈**：格网外的陆地、密林、海按新海岸线延伸。

## 测试
- 原有测试全过。夹具坐标随新地图迁移可以，判定和阈值不能改。
- 新增 **城防闭合**：从海滩出发，不经过城门、可破墙段、地道就到不了墙内任何一格；断崖、河、港湾都不可通行。
- 新增 **战术时间实测**（用实际寻路距离和兵种速度算，再跑模拟核对），写进报告并和文档第 5 节的目标并排列出：
  - 海滩到城门（丧尸、巨人）；
  - 海滩经河岸带到可破墙段（丧尸）；
  - 营房到城门、营房到可破墙段（盾兵）；
  - 城门到主堡门洞（丧尸）；
  - 主堡到码头（盾兵）。
  只报数，不自行改布局去凑；偏差超过 30% 的写进"疑问"。
- seed 7、11、23 的 RESULT 写进报告（新地图，没有前后对比的意义，只记录胜负、时长、兵力）。
- 新增截图预设 `--capture=t113`，输出到 `shots/t113/`：`01-full-map.png`（全景）、`02-max-zoom-out.png`、`03-gate.png`、`04-harbor.png`（港湾、码头、港塔）、`05-west-river.png`（河、桥、可破墙段）、`06-battle.png`（混战）。沙箱开不了图形就写明命令，Lead 来跑。

## 验收
- `tools/verify/single_battle.sh` 全过。
- 300 单位平均 ≥ 55 fps（Lead 用 `full_map_benchmark.gd -- --feedback-stress` 跑；基准需要适配新地图就一起改）。
- Lead 看截图：布局和文档一致，城防闭合合理，北面不建墙、东面靠港湾。
- 报告 `reports/agents/T113.md`，开头 YAML 摘要（战术时间对照表、RESULT、偏离文档的地方）。结束前 `git status --short` 为空，提交不了就列出改过的文件。
