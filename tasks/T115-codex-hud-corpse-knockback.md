---
id: T115
title: 单局表现与界面：保留尸体、收敛击飞动作、HUD 重做、兵种头像部署卡、倍速按钮
owner: codex
status: queued
branch: codex/t115-hud-corpse
worktree: ../FOF-t115
allowed: [attempts/single_battle/siege_view.gd, attempts/single_battle/battle_units3d.gd, attempts/single_battle/units3d/, attempts/single_battle/hud/, attempts/single_battle/view_params.json, attempts/single_battle/main.tscn, attempts/single_battle/tests/, tools/verify/single_battle.sh, art/units/cards/, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_director.gd, attempts/single_battle/siege_phase_b.gd, attempts/single_battle/siege_spatial.gd, attempts/single_battle/siege_map.gd, attempts/single_battle/siege_params.json, attempts/single_battle/map_style/, art/prompts/, docs/single-battle-v1.md, scripts/, proto/, tasks/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 300
escalate_if: [需要改模拟文件才能拿到数据, 整图 300 单位平均帧率低于 55, 现有测试需要放宽判定, 同 seed RESULT 变化, 出图连续 3 次不符合提示词]
---

## 背景
用户 2026-12-01 试玩灰潮港 v2 后的反馈，本卡只做表现层和界面。模拟层由 T114 并行处理，**两张卡不能改同一个文件**：
- 本卡不改 `siege_params.json`，新数值放进新文件 `attempts/single_battle/view_params.json`，由 `siege_view.gd` 读取。
- 新的 HUD 脚本放在新目录 `attempts/single_battle/hud/`。
- `docs/single-battle-v1.md` 归 T114 改；本卡要写进文档的内容（尸体、击飞、HUD 规则和数值）放在报告的"文档补充"一节，由 Lead 合并。
- `tests/behavior_runner.gd` 和 `tools/verify/single_battle.sh` 两张卡都会改，只在末尾追加，冲突由 Lead 合并时处理。

用户原话：
- "一打起来倒一倒的"
- "我方单位死后放动画直接化成冥火消失，没有尸体"
- "守军被击飞动作也过于夸张，尽量避免整体旋转模型"
- "UI 太丑了，冥火条，时间等等都要符合整体风格。部署按钮改成单位头像（参考部落冲突，消耗在左上角）。增加倍速按钮。"

## 要做的
### 1. 动作：去掉整体旋转
- 查清"倒一倒"是哪里来的：受击、击退、击飞、击倒、体重让位时，是不是把整个模型绕水平轴转（翻滚、前后倾倒）。Lead 推断主要是击飞和受击的整体倾倒，混战里大量单位同时倒来倒去。结论写进报告。
- 规则【定，用户原话】：**尽量避免整体旋转模型**。
  - 击飞：只做位移弧线（抛起、落地），落地时用挤压回弹和尘土表达冲击，不翻滚。身体倾斜不超过约 15°，而且只绕竖直轴以外的轴轻微后仰，不转圈。
  - 受击和击退：只做后撤位移和动作帧，不倾倒。
  - 击倒：有倒地动作帧就播动作帧；没有就压扁倒地，不整体翻转 90°。
- 这一条对守军和亡灵都适用。

### 2. 尸体保留
- 现在亡灵死后直接化成冥火消失。改成**保留尸体**：播完死亡动作后，尸体（倒地的最后一帧，或骨堆）留在原地；冥火只从尸体上冒一缕（按 canon：亡魂死亡冒一缕青绿火苗），不能替代尸体。
- 守军尸体同样保留（以后招魂要用，见 `docs/units.md`）。
- 尸体存在 40 秒后用 2 秒慢慢沉入地面消失；同屏尸体上限 150，超出时最旧的先沉。尸体用 MultiMesh 或静态批次画，不能每具一个节点。
- 尸体只是表现，不参与碰撞和寻路。

### 3. HUD 重做（风格规范见 `docs/ui-motion.md` 第 1 节，必读）
统一材质语言：**深墨蓝漆面 + 一条细金线**，冥火是青绿 #55dac1；克制，大面积安静，细节只在 1–2 像素的金线和字上。不用锻铁、铆钉、绳子这类材质，不用 Godot 默认的灰色控件外观。字体用仓库里现有的 `proto/ui_motion/fonts/t56-sans.ttf`，复制到 `hud/` 下使用（数字用同一字体的粗体，或者合成粗体）。

- **部署卡（屏幕下方中间，一排）**：
  - 每个兵种一张竖卡，约 96×120 像素（按 1080p，随分辨率缩放），卡面是兵种头像，深墨蓝底，细金边。
  - **消耗放在左上角**：一个青绿的冥火圆标，里面是白色数字。
  - 卡下沿放兵种名，小字。
  - 状态：
    - 选中：卡片上移 8 像素，金边变亮，外圈有淡青绿光。
    - 冥火不够：头像压暗、去饱和，数字变红灰。
    - 悬停：放大 1.04 倍，用时 90 毫秒。
  - 保留现有的快捷键。
- **冥火条**：放在部署卡正上方，横条。墨蓝底槽，细金框，里面是青绿的冥火填充，填充末端有一点轻微飘动的光。左边是冥火图标，右边是"当前/上限"数字。
- **时间**：屏幕上方中间，显示"距天亮 mm:ss"。配一条细的弧线或横线：从深夜蓝渐变到天亮的淡金，标记点随时间前进。剩 60 秒时数字转为暖金色并有一次轻微脉冲。不要用 Godot 默认的 Label 样式。
- **倍速按钮**：放在屏幕右下角，点击在 1× 和 2× 之间切换（显示"1×"或"2×"），快捷键 Tab。
  - 按 T114 报告里的倍速接口接入。如果 T114 还没合并，先用 `siege_params.json` 里已有的 `simulation_speed`（只读）或 `Engine.time_scale` 临时实现，在报告里写明。
  - 要求同一 seed 的 RESULT 不受倍速影响。
- 其他现有的 HUD 文字（城门血量、提示等）统一成同一套样式。用不到的就收进暂停时才显示，战斗时 HUD 只保留部署卡、冥火条、时间、倍速按钮四样（规范第 2 节）。
- 动效按 `docs/ui-motion.md` 第 3.1 节的通用参数。

### 4. 兵种头像（出图）
- 提示词在 `art/prompts/unit_cards.json`，由 Lead 编写，**不要改提示词**。每条把 `art/prompts/STYLE.txt` 全文替换 `{STYLE}`，把 `shared` 替换 `{SHARED}`，然后用图片生成出图。
- 存到 `art/units/cards/<id>.png`（1024 方图），再导出游戏用的 256 方图 `art/units/cards/<id>_256.png`。
- 每个兵种可以出 2 张，挑一张最符合提示词的，另一张放 `art/units/cards/alt/`。
- 检查要求：左上角是空的暗色区域；没有文字和边框；缩到 96 像素时轮廓可以辨认。不符合就重出，最多 3 次。
- 生成记录写进 `art/units/cards/GENERATION-LOG.json`。

## 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **V01 不翻滚**：逐帧记录 200 单位混战中所有单位模型的倾斜角（相对竖直方向），最大值 ≤ 20°。
- **V02 尸体保留**：一个单位死亡后 5 秒内仍有尸体实例；40 秒后开始下沉；尸体数量不超过上限。
- **V03 反馈不改结果**：seed 7、11、23 的 RESULT 和开工前的 main 一致（本卡只改表现）。
- 原有测试全部通过，不放宽。

## 验收
- `tools/verify/single_battle.sh` 全过。
- `full_map_benchmark.gd -- --feedback-stress` 300 单位平均 ≥ 55 fps（Lead 来跑，尸体上限打满时也要达标）。
- 截图 `--capture=t115` 输出到 `shots/t115/`：
  - `01-hud.png`：完整 HUD，开战约 20 秒，选中一张卡。
  - `02-hud-poor.png`：冥火不足时，有卡是灰的。
  - `03-corpses.png`：混战后地上留有两方的尸体。
  - `04-knockback.png`：巨人横扫，守军被击飞的瞬间。
  - `05-cards.png`：四张头像卡的特写拼图。
- 报告 `reports/agents/T115.md`，开头 YAML 摘要：倒一倒的原因、V01–V03 结果、头像出图结果、倍速的接入方式。结束前 `git status --short` 为空，提交不了就列出改过的文件。
