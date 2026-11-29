---
id: T102
title: 单局地图修正：地面颜色、树和石头区分、杂物不禁放、整图 300 单位帧率
owner: codex
status: queued
branch: codex/t102-map-fixes
worktree: ../FOF-t102
allowed: [attempts/single_battle/]
forbidden: [attempts/single_battle/units3d/, assets/models/units/, scripts/, proto/, docs/canon/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [帧率瓶颈在模拟逻辑本身且不改行为就降不下来, 需要改 units3d]
---

## 背景
T100 把新地图接进了单局，有顶建筑、门楼、主堡内院、无路径都做对了。Lead 实拍（`shots/t100/`）后发现以下问题。月夜规则仍按 `docs/alignment-2026-11-28.md` 第 7 节末尾"月夜的处理方法"。

## 要修的
1. **帧率（最重要）**：`tests/full_map_benchmark.gd` 在本机（Apple M1，Metal，1280×720）实测 **平均 22 帧**，目标 ≥ 55。先定位瓶颈并写进报告（GPU 还是 CPU；是地面着色、杂物实例、透明光斑、影子、标签，还是单位显示或模拟），再优化。常见手段：静态杂物合并或用多实例渲染、光斑改成一张烘焙贴图、去掉不必要的透明叠加和实时影子。不能改变行为测试结果。
2. **地面太白**：现在整片是发白的淡蓝紫，带粉白斑块，像雪地。改成**中等明度、低饱和的蓝绿草地**（环境冷色罩在草绿上，不是把草染成白），斑块要大而柔和、数量少，不要碎噪点。物件要比地面亮。
3. **树和石头分不清**：现在都是蓝灰色团块。树要有看得见的树干和更深、偏绿的树冠；石头是浅灰、带棱角。两者明度和色相都要拉开。
4. **杂物不禁放**：部署白线现在在树丛、石头周围也画了小框。只有建筑、城墙、守军阵地生成禁放区；树、石、灌木不生成（单位可以在它们旁边放下，寻路照常绕开）。
5. 海面右侧的月光反射可以保留，但再淡一档。

## 验收
- `tools/verify/single_battle.sh` 全过；镜头确定性仍过；seed 7 结果写进报告。
- `tests/full_map_benchmark.gd` 平均 ≥ 55 帧（同样 300 单位、1280×720），报告写改前改后和瓶颈分析。
- 截图 `shots/t102/`：01-full-map、02-deploying-zombie、03-gate、04-keep（与 T100 同机位）。截图入口沿用 `--capture=t100` 的方式改成 `--capture=t102`。截不了就写明。
- 报告 `reports/agents/T102.md`，开头 YAML 摘要；结束前确认 `git status` 干净，提交不了就列出所有改过的文件。
