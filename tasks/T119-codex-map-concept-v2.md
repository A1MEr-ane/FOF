---
id: T119
title: 灰潮港 v2 地图概念图（地形起伏、环境细节、两种氛围）
owner: codex
status: queued
branch: codex/t119-map-concept
worktree: ../FOF-t119
allowed: [art/map/t119/, reports/agents/]
forbidden: [art/prompts/, attempts/, scripts/, proto/, tasks/, docs/]
verify: none
retry_limit: 3
max_minutes: 120
escalate_if: [同一张图连续 3 次不符合提示词]
---

## 背景
用户 2026-12-01 试玩后说"地图依然简陋"，确认问题在：地面太平、缺环境细节、整体构图和氛围。用户选择先出概念图定方向，再改游戏内地图。本卡只出图，不改游戏。

## 要做的
- 提示词在 `art/prompts/map_v2.json`，由 Lead 编写，**不要改提示词**。每条把 `art/prompts/MAP_STYLE_v2.txt` 全文替换 `{MAP_STYLE}`，把 `layout` 字段替换 `{LAYOUT}`，`refs` 里的图按顺序作为参考图传入。
- 按顺序出三张：`01-overview-clear`、`02-overview-tide`、`03-gate-close`（第三张以第一张为参考，所以最后出）。16:9 横图，尽量高分辨率。
- 每张可以出 2 版，挑最符合提示词的放到 `file` 指定的路径，另一版放 `art/map/t119/alt/`。
- 检查（不符合就重出，最多 3 次）：
  - 布局对得上参考图：主堡靠北面断崖、东侧港湾伸进城里、西侧有河和桥、南墙中间是城门、门前是开阔坡地、最下方是沙滩。
  - 地形有明显的高低层次（沙滩最低、城在台地上、主堡最高、北面断崖），不是平地。
  - 没有文字、标签、人物、界面。
  - 门前开阔地保持开阔，没有被树和杂物塞满。
- 把每次调用的完整提示词（替换后的全文）和参考图记录进 `art/map/t119/PROMPTS.md`。

## 验收
- `art/map/t119/` 下有三张图和 `PROMPTS.md`。
- 报告 `reports/agents/T119.md`，开头 YAML 摘要：每张图出了几次、哪些检查项不完全符合。结束前 `git status --short` 为空；沙箱无法提交就在报告里说明。
