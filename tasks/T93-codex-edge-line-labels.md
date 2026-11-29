---
id: T93
title: 整体视角修正：部署边线连成闭合线、禁放区着色、缩小时标签简化
owner: codex
status: queued
branch: codex/t93-edge-line
worktree: ../亡魂王子-t93
allowed: [attempts/single_battle/siege_view.gd, attempts/single_battle/siege_map.gd, attempts/single_battle/camera/, attempts/single_battle/painted_field.gd, attempts/single_battle/tests/, reports/agents/]
forbidden: [attempts/single_battle/units3d/, attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_swordsman.gd, attempts/single_battle/siege_params.json, assets/, tools/blender/, scripts/, proto/, docs/, tasks/, art/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 180
escalate_if: [边线必须改模拟规则（部署判定）才能画连续, 需要改 units3d 目录]
---

## 背景
T90 把单局改成了整体视角加缩放、沿边线部署（参考部落冲突）。Lead 审 `shots/t90/` 发现两处读图问题，本任务只修这两处，不改规则。

## 要做的
1. **边线读不出来**：现在边线只画出零散的线段，看不出一圈。改成：
   - 可部署区域的外缘画一条**连续、闭合**（或在地图边缘处断开）的虚线或细实线，颜色用冥火青绿、低饱和、半透明。
   - **禁放区**（城墙内、守军阵地周围）整体铺一层淡淡的暖红或暗色斜纹，玩家一眼知道哪里不能放。
   - 只有在玩家选中兵种卡或按住部署时才完整显示；平时淡到几乎看不见，不抢画面。
   - 线的位置必须和现有的部署判定完全一致（同一份数据生成），不允许画出来能放、实际不能放。
2. **标签重叠**：全图视角下战区名、城门名这些标签挤在一起。按缩放分档：缩到全图时只留几个最重要的（城门、主要战区），其余淡出；放大后再出现。互相重叠的自动错开或隐藏低优先级的。

## 验收
- `tools/verify/single_battle.sh` 全部通过，CAMERA DETERMINISM 不变（seed 7 结果与 T90 一致）。
- 截图 `shots/t93/`：01-full-map（未选卡）、02-full-map-deploying（选中卡时的边线和禁放区）、03-mid-zoom。截不了就写明。
- 报告 `reports/agents/T93.md`，开头 YAML 摘要。
