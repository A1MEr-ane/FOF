---
id: T132
title: 灯塔低模第二轮：地面去贴图、近景崖壁补岩柱
owner: codex
status: queued
branch: codex/t132-ground-geometry
worktree: ../FOF-t132
allowed: [attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/camera/, attempts/single_battle/fx/lighthouse_*, attempts/single_battle/tests/full_map_benchmark.gd, attempts/single_battle/tests/lighthouse_*, tools/blender/, docs/map-lighthouse.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege_params.json, attempts/single_battle/siege*.gd, attempts/single_battle/map_style/full_*.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/units3d/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 420
escalate_if: [需要改地形格子、碰撞或模拟代码, 灰潮港画面或测试受影响, 整图压力帧率低于 30]
---

## 背景
T131 已合并：崖壁换成岩柱、苔帽、碎石，整图和中景（`shots/t131/01、03、09`）立体感到位。先读 `reports/agents/T131.md`。
**用户原话**（T131 起因）："地图全是贴图，应该都是低模的环境，数种石块随机组合，纹路要显现而不是用灰白贴图。整个设计一点立体感都没有"

Lead 在图形会话审图发现的问题：

## 1. 近景崖壁没有岩柱（bug，先修）
`shots/t131/10-eagle-cliff.png`：镜头拉近到鹰岩，崖面只剩一整块平的深色墙，没有岩柱、苔帽、碎石；左右两侧也一样。中景 03 同一段崖壁是有岩柱的。推测是近景镜头的活动分区没把这段实例激活（T131 的"随镜头切换活动分区"）。要求：任何缩放、平移、旋转下，画面内的崖线都有岩柱。加一个测试：在 10 号机位和最大缩放的几个机位，断言画面内每段崖线都有活动岩柱实例。

## 2. 地面仍是模糊贴图
01、03、09 里草地、道路、沙滩还是低分辨率的绘制贴图：草地是大片模糊色斑；道路边缘有明显的像素锯齿台阶（09 中间那条弯路、03 右侧土路），车辙是糊的；沙滩是一片糊黄。和石块的锐利块面放在一起很不协调。
- **道路**：改成真正的几何条带网格：沿路径中线生成，宽度带轻微随机，边缘平滑（不出现格子锯齿），路面比草地低 0.02–0.04 格并有一圈斜边；车辙用两条略暗的顶点色带或下凹的细条；路边隔一段摆小石块或草丛描边。
- **草地**：去掉模糊色斑贴图。台地顶面用三角面片网格（三角边长约 0.5–1 格，带轻微起伏），每个三角面一个顶点色，在 2–3 种绿之间按世界坐标噪声取色，做出低模地面的块面感。崖边一圈颜色略亮、略黄。
- **沙滩**：同草地做法，三角面片 + 顶点色，靠近水边更暗更湿，散布的小石块保留。
- **灯塔院子**：01 里灯塔周围是一块半透明灰蓝矩形，像贴了一层膜。改成石板地面（低模石板拼接，MultiMesh），边缘不是直角矩形。
- 地表网格只是视觉层，部署闪烁和提示要继续能覆盖在上面（T131 已处理过一次，照着保留）。

## 3. 小项
- `00-kit.png` 的标签错了：岩柱那组标成了 BOULDERS，大石那组标成了 COLUMNS。对调。

## 4. 性能
整图压力 `--feedback-stress --map=lighthouse --perf-breakdown` ≥ 30 fps（T131 合并后 Lead 实测 34.6）。地面三角网格按材质合并成少量大网格。

## 5. 验收
- `tools/verify/single_battle.sh` 退出 0。
- 截图 `--capture=t132`（复用 t131 的 00–10 机位）到 `shots/t132/`。沙箱打不开窗口就写明，Lead 来跑。
- 报告写明：近景崖壁 bug 的原因；地面三角数、draw call 前后对比。
