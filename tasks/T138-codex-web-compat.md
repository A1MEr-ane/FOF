---
id: T138
title: 网页版（兼容渲染器）画面修正：单位变黑、地面偏暗、兵种卡缺失
owner: codex
status: queued
branch: codex/t138-web-compat
worktree: ../FOF-t138
allowed: [attempts/single_battle/units3d/, attempts/single_battle/battle_units3d.gd, attempts/single_battle/hud/, attempts/single_battle/fx/, attempts/single_battle/map_style/lighthouse_art/, attempts/single_battle/painted_field.gd, attempts/single_battle/view_params.json, attempts/single_battle/siege_view.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/tests/, project.godot, export_presets.cfg, tools/verify/, docs/web-build.md, reports/agents/]
forbidden: [attempts/single_battle/siege.gd, attempts/single_battle/siege_unit.gd, attempts/single_battle/siege_params.json, attempts/single_battle/map_style/lighthouse.json, scripts/, proto/, tasks/, art/, docs/canon/]
verify: tools/verify/single_battle.sh
retry_limit: 3
max_minutes: 360
escalate_if: [需要改模拟代码, 桌面版（Forward+）画面或测试受影响, 兼容渲染器缺少必需功能且无替代写法]
---

## 背景
用户要一个可以在网页上试玩的灯塔 demo，之后发布到 itch.io。Lead 已完成导出：
- 网页导出模板 4.7.2 已装好（不带线程的版本）。`export_presets.cfg` 已有 "Web" 预设，排除了 art/ 里的大图。
- 导出命令：`godot --headless --path . --export-release "Web" build/web/index.html`。产物是 wasm 38 MB、pck 22 MB。
- 本地试玩：`python3 -m http.server 8060 --directory build/web`。游戏能跑，地图、守军、HUD 都在。

网页版只能用**兼容渲染器（gl_compatibility）**。桌面复现命令：`godot --path . --rendering-method gl_compatibility res://attempts/single_battle/main.tscn -- --capture=t133`。Lead 用这条命令复现出的问题：

1. **单位全黑**：守军和亡灵都渲染成纯黑剪影，只剩一圈描边。`units3d/toon.gdshader` 用了 `INSTANCE_CUSTOM`、`CUSTOM0`、`CUSTOM1`、顶点色和骨骼图集采样（`bone_atlas.gdshaderinc`）。请查清楚是哪一项在兼容渲染器下取值不对：自定义顶点属性、顶点色的 sRGB 与线性转换、骨骼图集的贴图格式或过滤，或者 MultiMesh 的自定义数据。
2. **整体偏暗**：草地、崖壁、海面都比 Forward+ 暗很多，对比度也低。可能是色彩空间（兼容渲染器在 sRGB 下混合）、色调映射、辉光或环境光的差异。目标是在兼容渲染器下观感接近 Forward+：明度差不超过 10%，夜色仍是蓝紫调。
3. **兵种卡不显示**：`hud/battle_hud.gd:129` 用 `Image.load_from_file` 读 png 原图，导出包里只有导入后的资源，网页版报 "Error opening file res://art/units/cards/*.png"。改成 `load()` 走导入资源（桌面版不变）。

## 要求
- 改法要让同一套代码在 Forward+ 和兼容渲染器下都正确。需要分支时，用 `RenderingServer.get_current_rendering_method()` 判断，或在着色器里避开不兼容的写法。桌面版画面不能变（对照 `shots/t133/`、`shots/t136/`）。
- 同时检查其他着色器在兼容渲染器下的表现：冥火溶解、崖后轮廓、灯塔光束、海面、受击闪白。有问题一并修，修不了的列进报告。
- 帧率：兼容渲染器下的整图压力 `full_map_benchmark.gd -- --feedback-stress --map=lighthouse`，加 `--rendering-method gl_compatibility`，报告实测或代理指标。网页上的实测由 Lead 来做。
- 新建 `docs/web-build.md`：导出命令、本地试玩、已知差异。
- 加一个测试：在兼容渲染器下取几个单位像素，断言不是纯黑（沙箱跑不了图形就写明，由 Lead 跑）。

## 验收
- `tools/verify/single_battle.sh` 退出 0（Forward+）。
- 兼容渲染器截图 `--capture=t133` 和 `t136_capture.gd` 的输出存到 `shots/t138/compat/`，Forward+ 的截图和改前一致。沙箱打不开窗口就写明，Lead 来跑。
