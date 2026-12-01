---
id: T125
title: 灯塔战役：帧率回到 55，攻城体验与可读性第一轮
owner: codex
status: queued
branch: codex/t125-lighthouse-feel
worktree: ../FOF-t125
allowed: [attempts/single_battle/map_style/lighthouse.json, attempts/single_battle/siege.gd, attempts/single_battle/siege_map.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_swordsman.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_bot.gd, attempts/single_battle/siege_metrics.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/camera/, attempts/single_battle/hud/, attempts/single_battle/fx/, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/map-lighthouse.md, reports/agents/]
forbidden: [attempts/single_battle/units3d/, attempts/single_battle/map_style/greytide_v2.json, attempts/single_battle/siege_params.json, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 360
escalate_if: [灰潮港现有测试需要放宽, 需要改 siege_params.json 的数值]
---

## 背景
T124 灯塔灰盒已合并（`--map=lighthouse`，设计 `docs/map-lighthouse.md`）。Lead 实测：
- 整图压力 `full_map_benchmark.gd -- --feedback-stress --map=lighthouse` 只有 **43.05 fps**，灰潮港 55.81。无头每步灯塔 21.6 ms，灰潮港 17.9 ms。
- 截图 `shots/t124/01–04`：地形是纯色方块，层与层之间读不出高差；光束是一块平涂的米色扇形；守军回防、弓兵被近身、枪兵架枪在画面上看不出来。

**用户方向：demo 期间不调难度，不改数值，只做玩法手感、视觉效果、攻城体验。** 不要改 `siege_params.json`，不要为胜率改任何东西。

## 1. 性能（必须）
灯塔图整图压力平均帧率 ≥ 55（Lead 在图形会话复测，你用无头每步耗时做代理，目标灯塔 ≤ 18 ms/步）。
先用 profiler 或计时找出灯塔比灰潮港多出的 3.7 ms 在哪（光束每步对全体单位做扇形检测？崖脚死角/视线按高度逐格查？多层流场？）。报告给出分项前后数据。常见做法：光束只检测扇形包围盒内的格子桶里的单位；死角和视线结果按格缓存（地形不变）；多层寻路场预计算。不改规则语义；同 seed 结果允许变化，基准按最终版本重录。

## 2. 高差可读性（灰盒层面，不做美术）
- 每层台地顶面按层级用明度区分（越高越亮一点），崖壁面用更深的竖直面色，并在崖顶边缘画一圈 1 像素级的亮边，像墨线勾边。参数放 `view_params.json`。
- 坡道顶面画成与台面不同的纹理方向（横向条纹或阶梯条），一眼能认出"这里能走上去"。
- 单位站在高处时脚下投一个比低处稍大的圆影，帮助判断所在高度。

## 3. 光束（攻城体验的核心节拍）
- 光束从扁平扇形改成**有体积感的光**：中心亮、边缘软、远端渐隐；地面上被照的区域有一个更亮的光斑在扫。
- 被光束照到的亡灵：身上闪一下白边（0.15 s），头顶出一个小"眼睛"标记，持续到暴露结束；守军被惊动时朝光斑方向转身。
- 光束即将扫到某个亡灵所在扇区前 1.5 s，地面在光束前沿出现一道淡淡的预告线，让玩家有时间躲（躲 = 体验，不是数值）。
- 油库被占领后：灯塔灯光闪烁两下后熄灭，光束消失，顶上冒一缕黑烟。熄灭期间灯塔顶部用暗红余烬表示，复燃前 3 s 灯光开始抖动。

## 4. 守军行为可读性
- **回防**：守军进入回防状态时头顶出一个短暂的小箭头指向原岗位，回防路上走得稍快的步态（只换表现，不改速度数值）。
- **弓兵被近身**：弓兵因 1.2 格内不能放箭而后撤或拔短刀时，头顶出现慌乱的小图标（`!` 抖动），拉弓被打断时箭掉落的小特效。
- **枪兵架枪**：架枪完成时枪尖出一道短闪光，架枪状态下脚下有一个朝前的半透明扇形（只在选中亡灵单位或亡灵靠近 4 格内时显示），读出"别从正面冲"。
- **盾兵侧背受击**：侧背命中时打击火花更大、更红，并有一个短暂的顿帧（0.05 s，只在表现层）。
- **骑兵冲锋后硬直**：硬直期间马低头喘气的姿态或头顶小星星。

## 5. 攻城打击感
- 木栅被打时每次命中抖动+木屑，耐久低于 1/3 时出现裂纹贴图或变色，被攻破时碎成几块飞出，镜头轻微震动（复用已有镜头震动，若无则加一个表现层的轻震）。
- 坠落（从崖上被击落）落地时尘土圈 + 短暂眩晕星。
- 占领院子的过程：院子边缘一圈旗帜颜色随占领进度从守军色过渡到冥火青绿。

## 6. 验收
- `tools/verify/single_battle.sh` 退出 0；新增展示测试至少覆盖：光束预告线出现、油库熄灯、回防箭头、弓兵慌乱标记、木栅破碎。
- 截图 `godot --path . res://attempts/single_battle/main.tscn -- --map=lighthouse --capture=t125` 输出到 `shots/t125/`：全图、光束扫过亡灵（含眼睛标记和预告线）、熄灯后的灯塔、木栅破碎瞬间、弓兵被近身、枪兵架枪扇形、回防箭头。若沙箱打不开窗口，写明，Lead 来跑。
- 报告写分项性能数据前后对比。
