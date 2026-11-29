---
id: T105
title: 3D 小兵接入单局，部署出场规则
owner: codex
status: queued
branch: codex/t105-3d-into-battle
worktree: ../FOF-t105
allowed: [attempts/single_battle/siege_view.gd, attempts/single_battle/battle_sprites.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_events.gd, attempts/single_battle/siege_params.json, attempts/single_battle/battle_units3d.gd, attempts/single_battle/tests/, attempts/single_battle/main.tscn, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/units3d/, tools/blender/, assets/models/, attempts/single_battle/map_style/, attempts/single_battle/terrain/, scripts/, proto/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [必须改 units3d/ 里的文件才能接入, 整图 300 单位平均帧率低于 55, 行为测试需要放宽判定才能通过]
---

## 背景
单局（`attempts/single_battle/main.tscn`）里的小兵还是旧的 2D 精灵。3D 低模管线在 `attempts/single_battle/units3d/`（说明见 `docs/unit-3d.md`）：MultiMesh 实例化、骨骼矩阵图集、卡通材质、墨线、接触影，300 单位约 258 fps。目前有丧尸 `zombie` 和缝合巨人 `stitched_giant` 两套模型（`assets/models/units/`）；T104 正在并行做其余 5 个兵种和出场特效，**本任务只读 `units3d/`，不改**。

## 要做的
1. **3D 小兵替换精灵**：新建 `battle_units3d.gd`（或在 `siege_view.gd` 里接入），按兵种把单局单位画成 3D 实例：位置、朝向、动作（待机、走、攻击、受击、死亡）、播放速度跟模拟状态同步，接触影贴实际地面高度。
   - 兵种到模型的映射按配方 id（`docs/unit-sprites.md` 第 2 节）。**模型文件不存在的兵种自动退回旧精灵**，这样 T104 合并后新兵种直接出现，不用再改代码。保留一个开关（命令行 `--sprites`）切回全精灵对照。
   - 守军边光暖金，亡灵冥火青绿。
   - 选中、血条、击倒、击飞、落水等现有表现照常工作。
2. **部署出场**（规则见 `docs/single-battle-v1.md` 第 6 节）：部署后单位进入出场状态，时长按兵种（丧尸 0.4、巨人 1.0、刺客 0.3、巫妖 0.6 秒，写进 `siege_params.json`）。出场期间不行动、不能被锁定或攻击、不计入守军威胁评估；结束后才开始行动，刺客出场结束直接潜行。
   - 表现：有 `assets/models/units/<kind>` 的 `spawn` 动作就播放，没有就用简单的从地面升起加挤压回弹代替。
   - 特效：若 `res://attempts/single_battle/units3d/entrance_fx.gd` 存在，调用 `EntranceFx.play(parent, kind, position)`（接口见 T104 卡，用 `load()` 动态加载，文件不存在时不报错）；否则放一个通用的冥火青绿落点闪光。
3. 行为测试加一个出场场景：部署后出场期内守军不攻击该单位、该单位不移动，出场结束后正常行动。

## 验收
- `tools/verify/single_battle.sh` 全部通过（现在 23/23），不放宽判定。seed 7 的结果写进报告。
- 性能：`full_map_benchmark.gd` 在 3D 小兵下 300 单位平均 ≥ 55 fps（现在精灵版 81 fps），给数据；同时给 `--sprites` 对照。
- 截图 `shots/t105/`（扩展 `--capture=t105`）：`01-overview.png` 全图开战中、`02-mid.png` 前线混战、`03-close.png` 近景、`04-spawn.png` 连续部署一排丧尸和一个巨人时的出场分帧（至少 4 帧）。
- `docs/single-battle-v1.md` 第 6 节补实现说明（参数位置、退回规则）。
- 报告 `reports/agents/T105.md`，开头 YAML 摘要。Codex 沙箱开不了图形就写明截图和基准命令，Lead 来跑。结束前 `git status --short` 必须为空，提交不了就列出所有改过的文件。
