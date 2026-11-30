---
id: T111
title: 按概念图 B 改单局地图美术（地面、装饰、临海陆地、城墙闭合）
owner: codex
status: queued
branch: codex/t111-map-art-b
worktree: ../FOF-t111
allowed: [attempts/single_battle/map_style/, attempts/single_battle/painted_field.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/siege_map.gd, attempts/single_battle/units3d/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 240
escalate_if: [需要改模拟逻辑文件, 整图 300 单位平均帧率低于 55, 现有测试需要放宽判定, 行为测试因地形改动失败且无法只靠数据修正]
---

## 目标
用户嫌单局地图简陋、地面图案粗糙廉价，已选定概念图 B 作为目标。把游戏里的地图改到接近它。

## 输入
- 目标图：`art/map/t110/01-overview-b.png`（全景）和 `art/map/t110/02-gate-closeup.png`（做工细节）。画风文字说明见 `art/prompts/MAP_STYLE.txt`。
- 现状：`art/map/t110/layout-ref.png`；代码在 `attempts/single_battle/map_style/`，地形数据在 `map_style/grey_tide.json`。
- 约束见 `docs/alignment-2026-11-28.md` 第 7 节：圆润厚实的精致低模，明亮月夜，不画路，平地，有顶建筑照常有顶，不做码头（守军港除外），冥火青绿只属于亡灵。

## 要做
1. **地形外圈：临海陆地，不是岛**（用户 2026-11-30 更正）。
   - 只有南面登陆海岸和东侧守军港临水。北面、西面、东北接陆地。
   - 格网外加一圈视觉用的陆地和密林（不可行走），比内部暗一档，延伸到镜头最大缩放范围以外，看不到地图边。
   - 格网内除南岸和东港以外的水面（例如西南内湾）改成陆地：改 `grey_tide.json` 的 `land_rects` 和相关 zone 数据。这会改变寻路，同 seed 的 RESULT 允许变化，但行为测试一项都不能放宽；在报告里列出 RESULT 前后对比。
2. **城墙闭合成一圈**（用户 2026-11-30："你这城墙和没有有什么区别"）。
   - 现在外城墙只有西段和南段，原来靠海挡住北面和东面。改成陆地后绕过城墙就能进城，城墙失去意义。概念图 B 在这一点上同样是错的，不要照抄。
   - 外城墙围成闭合的一圈，把主堡、内院、外城广场和城内民房全部围在里面。墙角和转折处加圆塔。
   - 缺口只有三处：南面城门、西面可破墙段、东面守军港的水门。守军港和船留在墙内侧的水边。亡灵不能走水路进城，幽灵是以后的兵种，这次不管。
   - 墙外到格网边缘要留一圈空地，城墙才看得出是城墙。外围的密林只是画面收边，不能拿来代替城墙挡路。
   - 西面高地的哨所和西南的小屋留在墙外，作为外围据点。
   - 同步修改 `grey_tide.json` 里的 `wall_rects`、`routes`、`zones`、`port`、`boat` 和地道端点（`cave_b` 必须在墙内，刺客才有绕墙的意义），以及部署禁放规则所依据的数据。用户已定的规则是外城墙以内整体禁放。
   - 新增断言：从登陆海岸出发，不穿过城门、可破墙段或地道，就走不到墙内任何一格。
3. **地面着色器**（`full_ground.gdshader`）：去掉规则的椭圆光斑。
   - 改成 3～4 个相近蓝绿明度拼成的不规则有机色斑（世界坐标噪声，斑块尺度约 2～5 格，边缘柔和）。
   - 建筑门前、城门前磨出小片土地和几块踏脚石，但不连成路。
   - 保留中心亮、边缘暗的月光区，以及火把的暖光圈。
4. **装饰物**（`full_settlement.gd`、`mesh_palette.gd` 等）：
   - 树至少 3 种形状 × 2～3 种大小（含针叶树），石头几种大小、半埋在地里；另有灌木、草丛、小花丛、落叶。都用低模，圆润带倒角。
   - 成团摆放：沿城墙脚、房屋周围、海岸和角落密集，开阔地稀疏。照概念图 B 的密度，城墙和房屋外侧要有一圈灌木。
   - 城外开阔地留出成片空地，不遮挡部署和单位。装饰物不改变可行走格子。
   - 同类物件随机旋转、缩放、换色，不能看出是同一个模型复制。
5. **海岸**：低矮圆润的土石岸，岸边散布大小石块，水线有白色浪花。水是深蓝色，有月光反射，近岸一圈浅色浅水带。
6. **铺石广场和主堡内院**：石块大小不一，有几块破损和缺块，边缘不规整；放少量杂物（木桶、箱子、火盆）。
7. **城墙做工**：石块略不规则、垛口圆润厚实，参照城门近景图。城门两侧火把的光晕保留。
8. **性能**：装饰物一律用 MultiMesh，不逐个建节点。

## 测试
- 原有测试全过，不放宽。
- 新增断言：装饰物不占用任何可行走格子以外的规则数据（可行走格子集合只因 `land_rects` 改动而变化）；格网外的视觉陆地不可行走。
- 新增截图预设 `--capture=t111`，输出到 `shots/t111/`：
  - `01-full-map.png`：与 t102 的 01 同样的镜头；
  - `02-gate.png`：城门近景；
  - `03-max-zoom-out.png`：镜头缩到最远，确认看不到地图边；
  - `04-battle.png`：混战中的整图。
  沙箱开不了图形就写明命令，Lead 来跑。

## 验收
- `tools/verify/single_battle.sh` 全过。
- `full_map_benchmark.gd -- --feedback-stress` 300 单位平均 ≥ 55 fps（Lead 来跑）。
- Lead 把截图和概念图 B 并排对比：城墙闭合；地面有中尺度色斑和成团细节，没有路，不是岛，夜色明亮不发黑。
- 报告 `reports/agents/T111.md`，开头写 YAML 摘要（改了哪些、RESULT 前后对比、装饰物实例数）。结束前 `git status --short` 为空，提交不了就列出改过的文件。
