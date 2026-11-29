---
id: T92
title: 3D 小兵样张精修：墨线、地面影子、冥火边光、脸部、帧时间波动
owner: codex
status: queued
branch: codex/t92-3d-refine
worktree: ../亡魂王子-t92
allowed: [attempts/single_battle/units3d/, tools/blender/units3d/, assets/models/units/, docs/unit-3d.md, reports/agents/]
forbidden: [attempts/single_battle/siege*.gd, attempts/single_battle/camera/, attempts/single_battle/terrain/, attempts/single_battle/tests/, attempts/single_battle/main.tscn, assets/sprites/, scripts/, proto/, tasks/, art/]
verify: tools/verify/verify.sh parse
retry_limit: 3
max_minutes: 300
escalate_if: [墨线在全图视角下无论怎么调都糊成一团, 加了描边和影子后 300 单位的 p95 帧时间超过 20ms 且没有办法压下来]
---

## 背景
用户看过 T91 样张（`shots/t91/`），方向通过，要求精修。精修通过后才批量做其余 5 个兵种，所以这一步要把"做法"定稳，写进 `docs/unit-3d.md`。

## Lead 审图看到的问题（都要解决）
1. **墨线看不见**：T91 卡要求的反向外壳描边在截图里没有出现。要求三档缩放下都能看到一圈深色轮廓（墨色偏暖黑，不是纯黑），线宽按屏幕像素保持约 1.5–2 px，全图视角下不能糊成色块。内部的主要分界（头和身体、拳头布条）也要有细线。
2. **没有地面影子**：小兵像浮在地上。每个单位脚下加一个柔边的接触影（椭圆暗斑，随单位大小缩放，跳起或被击飞时变小变淡）。不要用实时阴影贴图，成本要低。
3. **冥火边光太弱**：现在只有眼睛是青色。亡灵的背光侧要有一条清楚的冥火青绿边光（屏幕空间或法线-视角都行），在夜间暗调地形上一眼能认出阵营。眼睛和巨人的缝线保持发光。守军以后用暖金，参数留好接口。
4. **脸和头太素**：
   - 丧尸：脸要读得出"溺亡水手"——凹陷的眼窝、一边下垂的嘴角或露牙，帽子做成有帽檐的软布帽，不要像头盔。
   - 巨人：方块缝合头颅要有表情——不对称的眼睛（一大一小或一只被缝住）、宽下颌、几条明显的缝线和钉子。头部仍要小于肩宽，保持"扛在前面的肉墙"剪影。
   - 只靠几何和贴图色块做，不加面数上限之外的细节（丧尸 ≤1200 三角面，巨人 ≤2000）。
5. **帧时间波动**：T91 基准平均 67 帧，但 p95 23.9 ms、p99 28.7 ms。找出尖峰原因（GC、动画更新集中在同一帧、着色器编译等），目标：加上描边、影子和边光后，300 单位整图视角 **p95 ≤ 18 ms，平均 ≥ 60 帧**。

## 不要改的
- 比例（2.3 头身、巨人约 1.7 倍高）、配色、连体下半身、已有的动作节奏（巨人砸墙已经被认可）。
- 不接进单局模拟。

## 展示和交付
- 重拍 `shots/t92/`：01-overview、02-mid、03-close（与 T91 同机位，便于对比），04-actions-60fps，外加 05-night：在最暗的夜间光照下的中等缩放，检查边光和墨线是否还能读出来。截不了就写明。
- 基准用 `bench.tscn -- --benchmark --seconds=10`，报告里给出改前改后的平均帧、p50/p95/p99、draw calls。
- 报告 `reports/agents/T92.md`，开头 YAML 摘要（含 needs_claude）。
- 把描边、接触影、边光、脸部做法补进 `docs/unit-3d.md`，作为批量手册。
