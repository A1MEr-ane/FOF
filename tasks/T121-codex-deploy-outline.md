---
id: T121
title: 部署范围改为选卡时短暂显示青绿色可部署区域
owner: codex
status: queued
branch: codex/t121-deploy-outline
worktree: ../FOF-t121
allowed: [attempts/single_battle/battle_units3d.gd, attempts/single_battle/siege_view.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_map.gd, attempts/single_battle/siege_params.json, attempts/single_battle/siege_director.gd, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 120
escalate_if: [整图 300 单位平均帧率低于 55, 现有测试需要放宽判定, 同 seed RESULT 变化]
---

## 背景
用户 2026-12-01："部署范围线条不要常态显示，不好看，想办法解决。"

现状：`siege_view.gd` 的 `refresh_deployment_outline()` 在 `card_selected` 为真时显示整条部署线。出兵后卡牌保持选中，所以线一直挂在屏幕上。只改表现，同 seed 的 RESULT 不能变。

## 设计（用户 2026-12-01 提出，Lead 补充）【定；数值【议】，参数放 view_params.json】
用户原话："只有选卡切卡时短暂显示青绿色可部署区域然后一秒后淡出呢"。
1. **默认不显示**：取消常驻的部署线，也不画任何边界线。
2. **选卡或切卡时**：当前卡牌的可部署区域在地面上铺一层青绿色半透明底色（冥火色 #55dac1，透明度约 0.22）。边缘加一条柔和的亮边（约 0.4），不用硬线。
   - 时序：0.15 秒淡入，停 1 秒，0.5 秒淡出。
   - 连续切卡时直接切到新区域并重新计时，不叠加。
   - 不同卡牌的区域不同（例如刺客能进城），按各自的 `DeploymentArea` 显示。
3. **点到禁区时**（Lead 补充）：在保留现有禁区闪烁（`deployment_flash`）的同时，把可部署区域按第 2 条的时序再亮一次，提醒玩家能放在哪。
4. **实现**：
   - 底色贴在地面上，跟着地形高低起伏，不画在建筑和单位上面。可以复用 `painted_field.gd` 里现有的部署闪烁着色器和区域矩形数据。
   - 和 T117 一样，叠色用压暗加偏色的方式，不能加亮发白。
   - 只在触发时更新，平时不占开销。
5. 删掉 `siege_view.gd` 里常驻部署线的绘制逻辑。截图预设 `t90` 也改成显示新的底色。

## 附加：把新模型接进对局（Lead 2026-12-01 补充）
- T123 已经合并了枪兵模型 `pikeman` 和三种丧尸变体（`zombie`、`zombie_stocky`、`zombie_hunched`），但对局里还没用上。
- 在 `battle_units3d.gd` 里：
  - 模拟兵种 `pike` 对应模型 `pikeman`，算作守军。T122 正在并行加 `pike` 兵种，本卡只做映射。
  - 普通丧尸按单位 id 确定性地分配到三种变体，比例大致相同。
- 枪兵的动作映射：移动时播 `walk`；停步时先播 `brace`（架枪），再进入 `idle` 或 `attack`。用模拟单位上能拿到的状态判断，拿不到的状态就按速度是否为 0 来近似。
- 截图加一张 `04-zombie-variants.png`：对局里一群丧尸的近景，能看出三种变体。

## 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **P01 默认不显示**：开局没选卡时底色强度为 0；选卡 2 秒后也为 0。
- **P02 选卡显示**：选卡后 0.2 秒内底色强度达到峰值；1.15 秒后开始下降；1.7 秒时为 0。0.5 秒内切卡时，新区域立刻显示，旧区域立刻消失。
- **P03 禁区再提示**：在禁区点击后，0.2 秒内可部署区域重新显示，禁区闪烁仍然出现。
- 原有测试全部通过，不放宽。V03、G06 基准不变。

## 验收
- `tools/verify/single_battle.sh` 全过。
- 截图 `--capture=t121` 输出到 `shots/t121/`：
  - `01-idle.png`：没有选卡，看不到任何部署提示。
  - `02-select.png`：刚选普通丧尸，可部署区域铺上青绿底色。
  - `03-select-assassin.png`：切到刺客，显示刺客的区域。
- 报告 `reports/agents/T121.md`，开头 YAML 摘要。**报告和提交优先**。如果沙箱无法提交，在报告里说明，Lead 来提交。
