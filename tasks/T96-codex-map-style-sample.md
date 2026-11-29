---
id: T96
title: 地图画风样张：精致低模、明亮月夜、带高低差（一块区域）
owner: codex
status: queued
branch: codex/t96-map-style
worktree: ../FOF-t96
allowed: [attempts/single_battle/map_style/, assets/models/terrain/, assets/textures/terrain/, tools/blender/terrain/, docs/terrain-art.md, reports/agents/]
forbidden: [attempts/single_battle/siege*.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/terrain/, attempts/single_battle/camera/, attempts/single_battle/tests/, attempts/single_battle/units3d/, assets/models/units/, scripts/, proto/, tasks/, art/]
verify: tools/verify/verify.sh parse
retry_limit: 3
max_minutes: 300
escalate_if: [需要改单局模拟或地图数据, 精致程度和 300 单位 55 帧不能兼得]
---

## 背景
用户对 T95 的地图不满意，原话："要求低模但是精致……加上高低差。"新的方向见 `docs/alignment-2026-11-28.md` 第 7 节最后一条，高低差规则见 `docs/elevation.md`。本任务只做**一块区域的样张**，用户通过后才改整张地图。

## 画风（Lead 定）
- **造型**：圆润厚实的低模。所有硬边都有明显倒角；块面大、数量少；比例略夸张（屋顶厚、墙垛大、门洞大）；物件像做工干净的玩具模型。不要写实的砖缝贴图和噪点，细节靠造型和少量手绘色块。
- **颜色**：高饱和，同类物件明度分得开。草地是饱满的蓝绿偏暖，土路是暖褐，石墙是浅灰蓝带暖色勾边，屋顶用红褐或深蓝，海是饱满的深青蓝。
- **光照：明亮的月夜**。主光是偏蓝白的月光，亮度足够让所有物件清楚可读；暗部是蓝紫色，不是黑。暖光（窗户、火把）是第一强调色；冥火青绿是第二强调色，只属于亡灵。
- **轮廓**：建筑和悬崖顶边有细墨线或明暗勾边，与小兵的墨线一致。
- **水**：平静、干净、饱和；岸边只有一圈柔和的白色浪线，靠浅水颜色过渡。不要斜纹和等高线式的多圈环线（这是 T95 被否的地方）。
- **高低差**：按 `docs/elevation.md` 做 3 层。悬崖是厚实的岩块，侧面有分层的岩纹和倒角，顶面有草皮包边；坡道清楚可见，宽度能过巨人。
- 不得复制任何具体游戏的建筑造型、素材或配色。只学"精致低模、可读性优先"这一类做法。

## 样张内容
在 `attempts/single_battle/map_style/sample.tscn` 里做一块约占整图 1/4 的区域：
- 0 层海滩和一个木码头；
- 1 层台地，一段城墙加城门、一座塔楼、两座民房，城门前一条主坡道；
- 2 层高地，一座弓兵塔，侧面一段刺客能爬的悬崖；
- 杂物：栅栏、木桶、石块、灌木、树，数量适中，不挡路。
- 放几只 T92 的 3D 丧尸和巨人（直接实例化 `units3d/` 的资源，不改它们），检查小兵和地图是否协调。

## 验收
- 截图 `shots/t96/`：01-overview（整体视角的缩放档）、02-mid、03-close（城门和坡道）、04-cliff（悬崖和高地）。截不了就写明，Lead 会补拍。截图入口：`godot --path . attempts/single_battle/map_style/sample.tscn -- --capture --out=<dir>`。
- 帧率：样张区域加 300 个单位（可复用 bench 的布置）平均 ≥ 55 帧，报告里写方法和数据。
- 做法写进 `docs/terrain-art.md` 的新章节（覆盖 T95 的方向说明），作为改整张地图的手册。
- 报告 `reports/agents/T96.md`，开头 YAML 摘要。
