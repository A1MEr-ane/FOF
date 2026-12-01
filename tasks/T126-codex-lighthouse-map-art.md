---
id: T126
title: 灯塔战役地图美术：程序生成的崖壁、台地、渔村、灯塔与夜景，替换灰盒
owner: codex
status: queued
branch: codex/t126-lighthouse-art
worktree: ../FOF-t126
allowed: [attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/camera/, attempts/single_battle/fx/, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/map-lighthouse.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/full_*.gd, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/siege*.gd, attempts/single_battle/siege_params.json, attempts/single_battle/units3d/, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 480
escalate_if: [需要改模拟代码或 siege_params.json, 灰潮港画面或测试受影响]
---

## 背景
灯塔战役（`--map=lighthouse`）的规则、路线和可读性反馈已完成（T124、T125），画面还是灰盒（`painted_field.gd` 在 `level_height > 0` 时走 `build_fallback()`）。本卡把它换成正式地图美术。

**目标图（必看）**：`art/map/lighthouse/01-overview.png`（全景）、`02-headland-close.png`（岬顶）、`03-beach-eagle-close.png`（西滩与鹰岩）。位置以 `art/map/lighthouse/layout-ref.png`（灰盒截图）和 `lighthouse.json` 为准；概念图里位置对不上的地方，以灰盒为准，取它的材质、色彩、氛围和细节密度。
**做法参考**：灰潮港 v2 的程序化美术 `map_style/full_map.gd`、`full_land.gd`、`full_settlement.gd`、`full_dressing.gd`、`mesh_palette.gd` 和它的着色器。只读参考、可以 preload 复用里面的工具函数或材质，**不要改这些文件**；灯塔的代码全部放新目录 `map_style/lighthouse_art/`。

不改任何模拟代码和数值。地图格子、可走区域、坡道位置、碰撞完全不变，美术只贴合现有的 `lighthouse.json` 地形。

## 1. 地形（land）
- **崖壁**：替换方块竖面。灰紫色岩层，竖向裂理，块面有明暗两面（受光面偏冷灰紫，背光面深靛蓝），崖脚有碎石和浪花泡沫。崖边轮廓用噪声扰动成不规则的线（只扰动视觉网格，边缘向内收不超过 0.3 格，不能盖住可走格）。
- **台地顶面**：深苔绿草地为底，夹灰石露头和小块紫白野花；离崖边 1 格内草更短、露更多石头。层级越高，草色稍偏冷偏亮（保留 T125 的分层亮度思路，但用色相/明度微调，不再是平涂蓝块）。
- **沙滩（L0）**：暖灰褐湿沙，靠海一侧更深更亮（湿反光），散落贝壳石子。
- **道路**：主路是土黄色碎石小路，从西滩主坡蜿蜒穿过渔村到之字坡，再到岬顶院子，路宽与可走坡道一致；之字坡两段画成有石砌护边的坡道；东湾石阶画成真正的石台阶；鹰岩窄坡画成木栈道或凿出的岩阶。坡道必须一眼看出能走。
- **岬顶院子**：石板铺地 + 一圈低矮木栅栏；占领区边界就是这圈栅栏（T125 的旗帜颜色进度保留，旗插在栅栏柱上）。
- **北缘**：整排深色针叶林和阔叶树，遮住地图上边缘，树冠用 2–3 种深青绿。
- **海**：深靛蓝夜海，近岸浅一些，岸边断续白色泡沫线，礁石散布在东侧和礁石滩。复用灰潮港水面着色器的思路即可。

## 2. 建筑与道具（settlement / dressing）
- **灯塔**（最重要的地标）：圆柱塔身红白横纹，顶部玻璃灯室 + 铁栏回廊（弓手站位处），底部石基。高度要明显超过一切（约 3 层高）。T125 的灯光、光束、熄灯、黑烟、余烬全部挂在新灯室上，位置对齐。
- **守灯人小屋**：石墙红瓦，暖光窗。
- **渔村**：4 栋渔屋（坐标见 lighthouse.json / 设计稿），红瓦或橙瓦、木框墙，窗户暖光；屋间晾网架、木桶、小菜园、石围墙。驻屯所做成更大的木石房子挂红色军旗。
- **弓手台**：鹰岩、东崖哨各一座木质平台（有栏杆、旗、火盆）。
- **油库**：小石屋 + 一堆木桶，门口挂灯。被占领/熄灯后油桶有烟（可复用 T125 的烟）。
- **木栅（之字坡）**：削尖原木栅门，两侧火把；T125 的打击、裂纹、破碎表现保留并贴到新模型上。
- **西滩船屋**：红顶船屋、倒扣的小船、锚、渔网架。**东湾**：木栈桥 + 一艘带帆小船 + 小舢板 + 货摊。
- **海蚀洞**：东侧崖壁上的黑色洞口（入口和出口两端）。
- **灯火**：沿主路和建筑放暖橙色灯笼/火盆（只做自发光贴片 + 地面暖色光斑，不用实时光源），这是夜景的关键：冷蓝底色上的暖色点。

## 3. 色调与镜头
- 整体是冷蓝紫夜色，暖光只来自灯塔、窗户、灯笼、火盆；光束是暖黄色，扫过地面时照亮的区域显出草和路的真实颜色。
- 亡灵的青绿冥火是画面里唯一的冷亮色，地图上**不要**用青绿色，以免抢读。
- 单位在任何地面上都要清楚：地面明度和饱和度压低，别比单位亮。
- 保留 T125 的高差可读性：崖顶边缘一圈细亮边（可改成苔藓亮边）、高处单位圆影。

## 4. 性能（必须）
- 静态部件合批成少量网格（参考灰潮港做法），不用实时光源，不用每帧更新的材质参数（除水面时钟和光束）。
- 灯塔图整图压力 `full_map_benchmark.gd -- --feedback-stress --map=lighthouse` 平均 ≥ 55 fps（当前灰盒 52）。Lead 在图形会话复测；你给出 draw call 数和顶点数前后对比。
- 加载时间：灯塔图从启动到可操作不超过灰潮港的 1.5 倍。

## 5. 验收
- `tools/verify/single_battle.sh` 退出 0，灰潮港画面、测试不受影响。
- `--graybox` 参数仍能回到灰盒（调试用）。
- 截图 `godot --path . res://attempts/single_battle/main.tscn -- --map=lighthouse --capture=t126` 输出到 `shots/t126/`：全景（与 01-overview 同角度）、岬顶近景、西滩鹰岩近景、渔村近景、光束扫过渔村、熄灯后的岬顶、之字坡木栅、东湾和海蚀洞。若沙箱打不开窗口，写明，Lead 来跑。
- 报告列出概念图里没做或做不到的元素。
