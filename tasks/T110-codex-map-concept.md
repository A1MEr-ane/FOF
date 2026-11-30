---
id: T110
title: 地图美术线：单局整图概念图
owner: codex
status: queued
branch: codex/t110-map-concept
worktree: ../FOF-t110
allowed: [art/map/t110/, reports/agents/]
forbidden: [attempts/, scripts/, assets/, tools/, tasks/, docs/, art/prompts/, art/chars/, art/story/]
verify: test -f art/map/t110/01-overview-a.png && test -f art/map/t110/01-overview-b.png && test -f art/map/t110/02-gate-closeup.png
retry_limit: 2
max_minutes: 90
escalate_if: [出图工具不可用, 需要改 allowed 以外的文件]
---

## 目标
用户觉得单局地图简陋、地面图案粗糙廉价。在改着色器之前，先用概念图定下"地图应该长什么样"，再按它改实现。本任务只出图，不改任何代码。

## 输入
- 画风提示词：`art/prompts/MAP_STYLE.txt`（Lead 写的，原样放在每张图提示词最前面，不改动、不删减）。
- 布局参考：`art/map/t110/layout-ref.png`（现在游戏里的整图截图）。概念图保留它的城内布局：南侧中央城门、左右两段外城墙、门后外城广场、北侧主堡和内院、城内民房、东侧守军港和两条小船、南面城外的登陆海岸、西侧和西南的零散小屋。只改画风和细节，不改城内布局。
- **地形改动（用户 2026-11-30 更正）**：不要四面环海。只有南面城外的登陆海岸和东侧守军港临海；北面、西面和东北接陆地，外围用密林和岩石压暗收边，一直延伸出画面。参考图里北、西两侧的海面和西南那片内湾改成陆地（草地、林地）。忽略截图里的 UI、文字和小兵。

## 要做
在 MAP_STYLE 后面接下面的场景描述，出 3 张图，横版 16:9：
1. `01-overview-a.png`：整张地图俯视全景，城内布局同参考图，地形按上面的更正。
2. `01-overview-b.png`：同一全景的变体，地面配色和植被疏密换一种处理（例如草地更偏青、灌木更密集成团），给 Lead 做对比。
3. `02-gate-closeup.png`：镜头拉近到城门一带：城门、两侧城墙、门后广场的一角、门前城外的空地和一段海岸。这张重点展示地面的中尺度细节（草色斑块、小草丛、石子、门前磨出的土地）和城墙石块的做工。

场景描述可以按需要补充具体物件，但不能写任何游戏、工作室或画师的名字，也不能和 MAP_STYLE 冲突。每张至少多出 1 张备选，放在 `art/map/t110/alt/`。生成图从 `~/.codex/generated_images/` 复制过来。

## 产物
- `art/map/t110/01-overview-a.png`、`01-overview-b.png`、`02-gate-closeup.png`，以及 `alt/` 里的备选。
- `art/map/t110/PROMPTS.md`：每张图实际用的完整提示词。
- 报告 `reports/agents/T110.md`，开头 YAML 摘要（出了几张、哪张自评最好、偏离布局的地方）。

## 验收
- [ ] 三张主图存在。
- [ ] 布局和参考图一致（Lead 看图判断）。
- [ ] 地面有中尺度细节，不是大片平涂；没有路；夜色明亮不发黑；没有青绿环境光（Lead 看图判断）。
- [ ] 结束前 `git status --short` 为空，提交不了就列出改过的文件。
