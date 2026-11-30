---
id: T106
title: 兵种体重与让位：巨人顶线、快兵绕行、城门不被小兵堵死
owner: codex
status: queued
branch: codex/t106-crowd-weight
worktree: ../FOF-t106
allowed: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/siege_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/behavior-goals.md, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/units3d/, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_units3d.gd, tools/blender/, assets/, attempts/single_battle/map_style/, attempts/single_battle/terrain/, scripts/, proto/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [需要改动画或渲染文件, 整图 300 单位平均帧率低于 55, 现有行为测试需要放宽判定才能通过, 规则与 docs/single-battle-v1.md 的兵种定位冲突]
---

## 背景
单局（`attempts/single_battle/`）的兵种已有不同的 `speed`、`radius`、`mass`（见 `siege_params.json` 的 `units`），但单位之间的分离推力（`siege.gd` 的 `separation()` 和 `fine_spatial.separate()（`siege_spatial.gd`）`）是**对称的**：只看半径，不看体重。结果：
- 巨人（mass 4、半径 0.35）被一群丧尸推来推去，开战截图里丧尸挤满城门，巨人被挤到门侧够不着门，破城定位失效。
- 快兵（刺客 2.6、丧尸 2.0）跟在慢兵（巨人 1.05）后面时只能顶着走，看起来全军一个速度、挤成一团。

如果某个文件名与上面 allowed 列表不一致，以实际实现分离和寻路的文件为准，并在报告里写明改了哪些文件。

## 要做的
1. **按体重分配推力**：两个单位重叠时，推开的位移按对方质量占比分摊（重的少动、轻的多动），巨人基本推不动、能把丧尸挤开。守军盾兵对丧尸也要比丧尸重。体重缺省为 1，参数进 `siege_params.json`。
2. **让位**：同阵营里，正在走向破城目标（城门、可破墙段）的巨人前方有己方小兵挡路时，小兵向两侧让开；巨人到位开砸后，小兵在巨人两侧和身后攻击，不站在巨人与门之间。
3. **快兵绕行**：同阵营快兵被前方慢兵挡住超过约 0.5 秒时，侧移绕过去，不长期贴在后面以慢兵速度走。不能因此穿墙、下水或穿过敌人。
4. **巨人顶线**：巨人与丧尸同时冲向守军阵线时，巨人体重让它能顶进盾兵阵、把阵线顶开缺口；丧尸跟在两侧涌入。不要加硬编码的嘲讽或护卫逻辑，靠体重和让位自然形成。
5. 参数都进 `siege_params.json`，写进 `docs/single-battle-v1.md`（兵种表下方新增"体重与让位"小节，标【议】）。

## 行为测试（新加，注册进 `tests/behavior_runner.gd`，并把 `tools/verify/single_battle.sh` 里的总数同步改掉）
- **W01 巨人到门**：10 个丧尸先到城门挤成一团，巨人随后到达；巨人在合理时间内（给出数值）贴到城门并开始攻击，城门被打破的时间不比"没有丧尸时"慢太多（给出比例上限）。
- **W02 体重推挤**：巨人与丧尸正面相撞，巨人位移远小于丧尸位移（给比例）。
- **W03 快兵绕行**：刺客跟在巨人后面同向走，刺客在给定时间内超过巨人。
- **W04 不越界**：绕行和让位过程中，没有单位进入水、墙体或不可走格。
- **W05 顶阵**：巨人加丧尸对一排盾兵，巨人进入盾兵阵线后方的时间有上限。

## 验收
- `tools/verify/single_battle.sh` 全部通过（现在 24/24，加上新测试后总数同步），**原有测试不放宽判定**。seed 7 的结果写进报告。
- `full_map_benchmark.gd` 300 单位平均 ≥ 55 fps（现在 60 fps 封顶），给数据。
- 截图 `shots/t106/`（扩展 `--capture=t106`，参照已有 t105 预设）：`01-gate.png` 巨人与丧尸同时攻门时的近景（巨人应贴门，丧尸在两侧）、`02-line.png` 巨人顶盾兵阵。
- 报告 `reports/agents/T106.md`，开头 YAML 摘要（含每个新测试的数值）。Codex 沙箱开不了图形就写明截图和基准命令，Lead 来跑。结束前 `git status --short` 必须为空，提交不了就列出所有改过的文件。
