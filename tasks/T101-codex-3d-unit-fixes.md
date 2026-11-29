---
id: T101
title: 3D 小兵遗留问题：月夜光照适配、接触影、巨人头部、墨线
owner: codex
status: queued
branch: codex/t101-unit-fixes
worktree: ../FOF-t101
allowed: [attempts/single_battle/units3d/, tools/blender/units3d/, assets/models/units/, docs/unit-3d.md, reports/agents/]
forbidden: [attempts/single_battle/map_style/, attempts/single_battle/siege*.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/terrain/, attempts/single_battle/camera/, attempts/single_battle/tests/, scripts/, proto/, tasks/, art/]
verify: tools/verify/verify.sh parse
retry_limit: 3
max_minutes: 240
escalate_if: [需要改地图或单局代码（T100 正在改）, 修改后 300 单位 p95 帧时间超过 20ms]
---

## 背景
T92 精修后 Lead 审图留下的问题，用户要求一并修掉。地图已改为"精致低模、明亮月夜"（见 `map_style/sample.tscn`、`map_style/grey_tide_full.tscn` 和 `docs/terrain-art.md`），小兵要和它协调。T100 同时在改地图和单局，不要碰那些文件；需要地图光照参数就只读引用。

## 要修的
1. **月夜光照适配**：T92 的 `05-night` 截图和 `02-mid` 几乎一样，夜间光照没生效。改成在 `map_style/sample.tscn` 同样的月光、天光、暗部颜色下着色（读同一组参数，或复制成小兵着色器的默认值）。暗部偏蓝紫、不发黑，冥火边光和眼睛在月夜下仍是最亮的青绿。
2. **接触影**：现在太淡几乎看不见。要在亮草地和石地上都清楚：椭圆、柔边、偏蓝紫的深色（不要纯黑），随单位大小缩放，跳起和被击飞时变小变淡。
3. **巨人头部**：头顶一大块平涂的亮肉色，像一块豆腐，抢画面；头宽接近肩宽。改为：头宽约为肩宽的 70%；头顶加缝线、补丁或几撮头发打破平面；肤色降低明度、加一层冷色暗部，让头不比身体更亮。保留不对称的眼睛和宽下颌。
4. **墨线**：轮廓线还不够明显。三档缩放下都要能看到一圈暖黑描边（约 1.5–2 px），全图视角下不糊。
- 不改比例（除巨人头宽）、配色方案、动作。

## 验收
- 把小兵放进 `map_style/sample.tscn` 的同款光照里拍图（可以在 `units3d/` 里建一个引用样张地形的展示场景，不改 `map_style/` 的文件）。
- 截图 `shots/t101/`：01-close（丧尸和巨人近景，在草地和石地上）、02-mid、03-overview、04-giant-head（巨人头部前后对比）。截图入口写进报告，截不了就写明。
- 基准：`units3d/bench.tscn -- --benchmark --seconds=10`，300 单位 p95 ≤ 20 ms，给数据。
- `docs/unit-3d.md` 更新对应章节。
- 报告 `reports/agents/T101.md`，开头 YAML 摘要；结束前确认 `git status` 干净，提交不了就列出改过的文件。
