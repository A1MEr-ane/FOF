---
id: T104
title: 3D 小兵批量：其余 5 个兵种建模与动作，4 个亡灵的出场动画
owner: codex
status: queued
branch: codex/t104-unit-batch
worktree: ../FOF-t104
allowed: [attempts/single_battle/units3d/, tools/blender/units3d/, assets/models/units/, docs/unit-3d.md, reports/agents/]
forbidden: [attempts/single_battle/siege*.gd, attempts/single_battle/battle_sprites.gd, attempts/single_battle/battle_assets.gd, attempts/single_battle/painted_field.gd, attempts/single_battle/map_style/, attempts/single_battle/terrain/, attempts/single_battle/camera/, attempts/single_battle/tests/, attempts/single_battle/main.tscn, scripts/, proto/, tasks/, art/]
verify: tools/verify/verify.sh parse
retry_limit: 3
max_minutes: 300
escalate_if: [需要改单局代码（T105 正在改）, 需要改 unit_art.gd 或 unit_actor.gd 的现有公开接口签名, 300 单位混编 p95 帧时间超过 20ms]
---

## 背景
丧尸和缝合巨人的 3D 低模已经定稿（T92、T101，见 `docs/unit-3d.md`）。现在按同一套骨架、卡通材质、墨线、接触影和月夜光照，把其余 5 个兵种做完，并给 4 个亡灵兵种做出场动画。T105 同时在把 3D 小兵接进单局，它只读本目录；**不要改 `unit_art.gd`、`unit_actor.gd`、`bone_atlas.gd` 已有函数的签名和行为**，只新增。

## 兵种
造型、配色、装备、辨识点以 `docs/unit-sprites.md` 第 2 节表格和第 5 节（含 5.x 腿部、5.z 刺客）为准，比例按 Q 版 B 比例（约 2.3 头身，裆到地约 0.22），与丧尸同一家族。
1. 暗影刺客 `shadow_assassin`：兜帽和衣服连体，前倾瘦身，双反握短刃。
2. 巫妖 `lich`：尖兜帽、短袍摆露短腿、裂叉杖，青光集中在杖叉；行走是漂浮加上下浮动，不迈步。
3. 盾兵 `shieldman`：圆顶宽檐盔，大圆角蓝盾；格挡时盾向前顶。
4. 弓兵 `archer`：真正的长弓（一整根弓臂加弓弦）、背箭袋；射击分搭箭、满弓、放箭三段。
5. 骑兵 `cavalry`：Q 版短腿圆身马加 Q 版骑手；冲锋时骑手贴前、骑枪压平。可用独立的马骨链，三角面上限 2,000。
- 守军边光暖金（`Art.material` 的 `rim_color`），亡灵边光冥火青绿。
- 面数：普通兵 600–1,200，骑兵 ≤2,000。

## 动作
每个兵种至少：`idle`、`walk`、`attack`（弓兵为 `shoot`，巫妖为 `cast`）、`hit`、`death`。盾兵加 `block`，骑兵加 `charge`，刺客加 `stealth_walk`（压低身体小步）。每个动作有清楚的预备、出手、收势，关键帧剪影差别要大。事件 JSON（打击帧、发射帧、落脚帧）照现有格式生成。

## 出场动画（`spawn`，只做 4 个亡灵）
规则见 `docs/single-battle-v1.md` 第 6 节（时长是起步值，可微调并写进文档）：
| 兵种 | 出场 | 时长 |
|---|---|---|
| 普通丧尸 | 从地里扒土爬出；姿势和时机随机错开，连放时像尸潮涌出 | 0.4 s |
| 缝合巨人 | 冥火柱中蜷着站起，捶胸，落脚震出一圈尘土 | 1.0 s |
| 暗影刺客 | 从一团影子里浮出，结束时进入潜行姿态 | 0.3 s |
| 巫妖 | 冥火法阵中升起，法阵消散 | 0.6 s |
- 丧尸出场要和"残躯再起"（撑身站起）明显区分。准备 2–3 个丧尸出场变体。
- **美术方向**：卡通、厚重、一眼可读的出场特效。短促有弹性，夸张的挤压拉伸，形状块大、轮廓清楚、颜色饱和；冥火青绿是主色，落点先闪一下。不要写实粒子雾，不要细碎粒子。
- 特效做成可复用的场景或脚本，固定接口（T105 会按这个接口调用，接口名不要改）：
  - 新文件 `attempts/single_battle/units3d/entrance_fx.gd`，`class_name EntranceFx`
  - `static func duration(kind: StringName) -> float`
  - `static func play(parent: Node3D, kind: StringName, position: Vector3, variant: int = -1) -> void`：在 `position` 放落点闪光和该兵种的地面特效，自动在结束后释放；不负责播放小兵的 `spawn` 骨骼动作。
  - kind 用上面的配方 id；未知 kind 只放通用落点闪光。
- 幽灵（水面由雾凝成）只在文档里留一行，不做。

## 验收
- 展示：扩展 `units3d/showcase.tscn` 或新建 `units3d/lineup.tscn`，7 个兵种在月夜样张光照下并排。截图 `shots/t104/`：
  - `01-lineup.png`：7 兵种近景并排；`02-mid.png`：16 单位中景混编；`03-overview.png`：总览
  - `04-actions-<kind>.png`：每个新兵种的关键动作格图
  - `05-spawn.png`：4 个亡灵出场的分帧格图（每个兵种至少 6 帧）
- 基准：`bench.tscn` 加混编选项（7 兵种共 300 单位，带墨线和接触影），p95 ≤ 20 ms，给数据。
- `docs/unit-3d.md` 补充新兵种、动作表、出场动画和 `EntranceFx` 接口。
- 报告 `reports/agents/T104.md`，开头 YAML 摘要；截不了图就写明入口命令。结束前 `git status --short` 必须为空，提交不了就列出所有改过的文件。
