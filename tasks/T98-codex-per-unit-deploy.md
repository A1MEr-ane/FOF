---
id: T98
title: 按兵种区分部署区域：巨人更远、刺客可放城内空地、幽灵接口
owner: codex
status: queued
branch: codex/t98-unit-deploy
worktree: ../FOF-t98
allowed: [attempts/single_battle/siege*.gd, attempts/single_battle/siege_params.json, attempts/single_battle/painted_field.gd, attempts/single_battle/camera/, attempts/single_battle/tests/, tools/verify/single_battle.sh, reports/agents/]
forbidden: [attempts/single_battle/map_style/, attempts/single_battle/units3d/, attempts/single_battle/terrain/, assets/, tools/blender/, scripts/, proto/, docs/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 240
escalate_if: [按兵种的禁放区和高低差规则冲突, 需要改地形布局]
---

## 背景
用户决定部署按兵种区分，见 `docs/alignment-2026-11-28.md` 第 7 节最后一条（2026-11-29）。在 T94（建筑禁放带加白线）和 T97（高低差）的基础上改。**不改地形和地图布局。**

## 规则
每个兵种在 `siege_params.json` 里有一份部署配置（例如 `deploy_profile`），判定和显示都从它生成：
| 兵种 | 城墙内 | 建筑和城墙周围禁放带 | 水面 |
|---|---|---|---|
| 普通丧尸、巫妖 | 禁放 | 标准宽度（T94 的值） | 不能 |
| 缝合巨人 | 禁放 | 标准的 2.5 倍（参数） | 不能 |
| 暗影刺客 | **可放在空地** | 标准宽度，城内建筑也有 | 不能 |
| 幽灵（只做接口） | 按配置 | 按配置 | **可以** |
- 幽灵现在不做兵种，只要配置里加一个 `allow_water` 之类的开关，写一个测试用的假配置验证水面可放、显示正确。
- 刺客放进城内后的行为不变（潜行、找弓兵）；守军对它的反应按现有逻辑。

## 显示（参照 T94 的做法）
- 选中某张兵种卡时，显示**该兵种**的禁放边界（白色半透明细线）；切换兵种卡时，边界在约 0.15 秒内切换过去。
- 点到或拖进该兵种的禁放区：闪淡红，兵不放下。
- 没选卡时不显示。
- 边界的计算要缓存，切卡不能卡顿。

## 自动部署和测试
- `siege_bot.gd` 按各兵种的配置选点，巨人自然会放得更靠后，刺客可以选城内空地。
- 新增测试：巨人在标准禁放带外、巨人禁放带内被拒；刺客能放进城内空地、不能放在城内建筑旁；丧尸不能放进城内；假幽灵配置能放在水面。原有测试全部通过。
- 镜头确定性检查仍过；seed 7 新结果写进报告。

## 验收
- `tools/verify/single_battle.sh` 全过。
- 截图 `shots/t98/`：01-zombie-selected、02-giant-selected、03-assassin-selected（同一机位，便于对比三条边界）、04-forbidden-flash。截图入口沿用 `--capture=t98`。截不了就写明。
- 报告 `reports/agents/T98.md`，开头 YAML 摘要。
