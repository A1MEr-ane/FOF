---
id: T121
title: 部署范围线改为按需显示（选卡提示一次、光标附近局部显示）
owner: codex
status: queued
branch: codex/t121-deploy-outline
worktree: ../FOF-t121
allowed: [attempts/single_battle/siege_view.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/tests/, tools/verify/single_battle.sh, docs/single-battle-v1.md, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_map.gd, attempts/single_battle/siege_params.json, attempts/single_battle/siege_director.gd, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 120
escalate_if: [整图 300 单位平均帧率低于 55, 现有测试需要放宽判定, 同 seed RESULT 变化]
---

## 背景
用户 2026-12-01："部署范围线条不要常态显示，不好看，想办法解决。"

现状：`siege_view.gd` 的 `refresh_deployment_outline()` 在 `card_selected` 为真时显示整条部署线。出兵后卡牌保持选中，所以线一直挂在屏幕上。只改表现，同 seed 的 RESULT 不能变。

## 设计（Lead）【议，参数放 view_params.json】
1. **默认隐藏**：没有在部署时，看不到任何部署线。
2. **选卡提示一次**：选中或切换卡牌时，整条线用 0.15 秒淡入，停 0.6 秒，再用 0.4 秒淡出。连续切卡时重新计时，不叠加。
3. **光标附近局部显示**：卡牌选中、光标在地图上时，只画光标周围的一段线。屏幕半径约 160 像素内完全不透明，到 260 像素降到 0，像手电筒照出来的一段。按住拖动连续部署时同样处理。
4. **非法位置**：光标落在禁区（`rejected_cursor` 显示）时，局部线的半径放大到约 1.5 倍、略微加亮。现有的禁区闪烁（`deployment_flash`）保留。
5. **线条样式**：改成细虚线（短划约 10 像素，间隔约 6 像素），颜色沿用 `DEPLOYMENT_EDGE`，透明度降到现在的 70% 左右，和墨线画风协调。
6. 实现要求：
   - 透明度按线段到光标的屏幕距离逐段计算。长边先切成短段（约 12 像素一段）再算。
   - 只在光标移动或镜头变化时重算，不要每帧全量重建。

## 测试（注册进 `tests/behavior_runner.gd`，同步 verify 总数）
- **P01 默认隐藏**：开局没有选卡时，部署线绘制透明度为 0。出兵后光标移到 HUD 上，透明度也为 0。
- **P02 选卡提示**：选卡后 0.2 秒内整条线可见。1.3 秒后只剩光标附近的局部线，离光标超过 260 像素的线段透明度为 0。
- **P03 局部显示**：光标在部署线附近时，最近线段的透明度至少 0.6，最远线段为 0。
- 原有测试全部通过，不放宽。V03、G06 基准不变。

## 验收
- `tools/verify/single_battle.sh` 全过。
- 截图 `--capture=t121` 输出到 `shots/t121/`：
  - `01-idle.png`：没有选卡，看不到线。
  - `02-select.png`：刚选卡，整条线可见。
  - `03-cursor.png`：光标靠近边界，只显示一段局部线。
- 报告 `reports/agents/T121.md`，开头 YAML 摘要。**报告和提交优先**。如果沙箱无法提交，在报告里说明，Lead 来提交。
