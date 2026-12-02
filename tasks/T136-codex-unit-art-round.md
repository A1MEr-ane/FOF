---
id: T136
title: 小兵美术：建模圆润化、消亡动画重做
owner: codex
status: queued
branch: codex/t136-unit-round
worktree: ../FOF-t136
allowed: [tools/blender/units3d/, tools/blender/capture_unit.gd, attempts/single_battle/units3d/, attempts/single_battle/battle_units3d.gd, attempts/single_battle/view_params.json, attempts/single_battle/tests/, docs/art-direction.md, reports/agents/]
forbidden: [attempts/single_battle/siege*.gd, attempts/single_battle/siege_params.json, attempts/single_battle/map_style/, attempts/single_battle/fx/lighthouse_*, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 480
escalate_if: [需要改模拟、碰撞或死亡判定时序, 整图压力帧率低于 30 且加 LOD 后仍提不上来]
---

## 背景
**用户 2026-12-02 原话**："优化小兵美术，消亡动画太粗糙，小兵建模不够圆润"

地图已换成圆润厚实的低模（T131–T134），小兵现在跟不上。方向沿用 `docs/alignment-2026-11-28.md` 第 7 节："圆润厚实的精致低模：倒角、块面大、高饱和、轮廓清楚，物件像玩具模型一样做工干净"。

Lead 审 `shots/t123/01-lineup.png`、`04-zombies.png`、`shots/t118/01-undead-dissolve-a.png` 的结论：
- 截面用的是 `build.py` 里的 OCTAGON、HEXAGON，头、躯干、四肢都是八边或六边棱柱，头像方盒（丧尸、巨人最明显），四肢像方条，拐角硬。
- 消亡就是原地溶解，再撒几颗火星和一簇火苗，几具尸体叠在一起褪色，看不出倒下的过程和重量感。

## 1. 建模圆润化（全部 8 个兵种：丧尸 3 变体、巨人、刺客、巫妖、盾兵、弓兵、骑兵、枪兵）
- **截面**：主体部件（头、躯干、上臂、大腿、手、脚）改用 12–16 边截面，环数加密，在部件两端做收口，形成胶囊或圆角盒，不要硬切的平顶。头做成略扁的圆球或圆角立方（圆角半径 ≥ 边长的 30%），要有下巴和后脑的曲面。
- **着色**：主体用平滑法线（smooth shading），只在衣服边缘、盔甲棱、武器刃这些地方保留硬边。整体看起来像软胶玩具，不是积木。
- **比例**：保持 Q 版比例和现有剪影识别（`docs/art-direction.md`），头身比不变或头再大一点。巨人要更圆更胖（肚子、肩膀是大圆块），刺客的兜帽要有布料的圆弧，盾兵的头盔是圆顶。
- **面数**：单兵 ≤ 1500 三角形，巨人、骑兵 ≤ 2500 三角形。如果整图压力掉到 30 以下，给远景做 LOD（距离远时换成现在的低面数版本）。
- **颜色**：顶点色分区照旧，可以加一层由下到上的明度渐变（脚暗头亮）和更清楚的描边，增强体积感。

## 2. 消亡动画重做
目标：每次死亡都能读出"被打倒、倒下、化掉"三个阶段，总时长 1.2–1.8 秒，干净利落，不拖泥带水。

**亡灵（冥火化）**
1. **受击定格**（0.06–0.1 s）：最后一击时模型闪白，定格一下。
2. **倒下**（0.35–0.5 s）：按受击方向后仰或侧倒，膝盖先软，带一次落地的轻微弹跳和压扁（squash）。每个兵种的 `death` 动作要像真的倒地，不要原地缩成一团。巨人倒地有尘土环和轻微震屏（已有震屏，保留）。
3. **冥火化**（0.6–0.9 s）：从脚和边缘开始溶解，溶解边缘是一圈发亮的青绿冥火（颜色取冥火主色），带软的辉光；化掉的部分变成上升的细小火星，火星要少而亮（每具 6–10 颗），向上飘、渐隐，不要一大坨。最后一缕小魂火往上飘起后消失。
4. 骨堆（如果有重组机制）：留下的骨堆要和溶解衔接，不要溶解结束后突然冒出来。

**守军（倒地淡出）**
1. 同样有定格和倒下。
2. 倒地后停留 0.6 s，然后整体压暗、向下沉 0.1 格并淡出，下面留血迹（T118 已有，保留）。不发冥火。

**多具尸体同时死亡**：错开 0–0.12 s 的随机延迟，倒向各自不同；溶解时不要叠成一团同步褪色。

**技术要求**：倒下的时序只是视觉，不改模拟的死亡判定时间；同屏 30 具同时死亡也要合批（沿用 `battle_units3d.gd` 的实例自定义数据和 `death_dissolve.gdshaderinc`）。

## 3. 验收
- `tools/verify/single_battle.sh` 退出 0。
- 整图压力 `--feedback-stress --map=lighthouse` ≥ 30 fps（当前 42.8）。
- 截图输出到 `shots/t136/`（沙箱打不开窗口就写明，Lead 来跑）：
  - 01 八兵种排排站，改前改后对比（可以复用 t123 的 lineup 取景）；
  - 02 头部特写：丧尸、巨人、盾兵；
  - 03 亡灵消亡序列：同一个丧尸在 0、0.1、0.4、0.8、1.2 秒的 5 帧拼图；
  - 04 守军消亡序列，同上；
  - 05 灯塔长坡上 10 具以上同时死亡的实战画面。
- 报告列出每个兵种的三角形数（前后对比）和整图帧率。
