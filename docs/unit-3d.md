# 实时 3D 小兵制作手册

T91 提供普通丧尸和缝合巨人两套样张。两套模型共用 12 骨骨架、卡通材质和外壳描边，可在 T85 灰潮外岛的独立场景里播放。比例、连体下半身和兵种辨识以 `docs/unit-sprites.md` 第 5 节及对应的 `*_in_game.png` 为准。

## 从 Blender 生成 Godot 资产

从仓库根目录运行以下命令。Blender 脚本是可重建的建模和动画源。加 `--blend-dir /tmp/t91-blend` 可另存可编辑的 Blender 文件。需要在 Blender 里查看某个动作时，在 Action Editor 选择同名 Action，NLA 轨道默认静音。

```sh
blender -b --factory-startup --python-exit-code 1 \
  -P tools/blender/units3d/build.py -- --output /tmp/t91-export
godot --headless --path . --script tools/blender/units3d/pack.gd -- /tmp/t91-export
```

第一步导出带骨架、顶点色和动作的 GLB，以及同名 JSON。第二步使用 Godot 自带的 glTF 载入器，以 60 Hz 打包为 `assets/models/units/*.scn`，并复制事件 JSON。仓库使用原生场景，可直接加载这两套资产。材质由 `unit_art.gd` 在运行时应用，GLB 方便在 Blender 和 Godot 之间检查或传递。

- 在 `build.py` 复用 `Figure` 的环剖面、倒角、缝线和连体脚团。新角色以站高的比例建模，Blender 是 Z 向上、−Y 朝前，Godot 中对应 Y 向上、+Z 朝前。丧尸站高 1.50 世界单位，巨人 2.55。头部约占站高 43%。裆到地约 22%，站姿脚底中央缺口约 7%。
- 站不稳的动作先改重心、肩头和武器剪影。脚团通过骨盆和两个脚骨产生交替变形，连接处由同一块网格蒙皮。提交前检查站姿和最大步幅、弓步、倒地时的连裆轮廓。
- 每个兵种输出一个网格表面，每顶点最多三个非零权重。建模脚本检查丧尸的 600–1,200 面预算和巨人的 2,000 面上限。当前两套模型分别为 1,170 和 1,946 三角面。
- 色板写入线性顶点色。主 UV 的 U 低于 0.5 启用墨线外壳和边光，细小缝线与眼点位于 U 高侧。V 低于 0.5 为发光区域。新增零件时将贴在主体表面的细节排除出外壳，以免细节互相描边。
- 正面材质按固定主光量化成三档，暗档偏冷蓝，背光只在侧后缘给阵营色。亡灵用默认青绿色，守军可以传入暖金 `rim_color`。反向外壳沿法线在裁剪空间推出 1.65 像素，三个正交机位共用同一宽度。宽度是屏幕偏移量，实际可见轮廓仍受投影法线、网格形状和遮挡影响。

## 骨骼动作和事件

| 动作 | 普通丧尸 | 缝合巨人 |
|---|---|---|
| `idle` | 塌肩、轻微偏摆 | 扛着大拳换重心 |
| `walk` | 前倾、错拍拖步 | 第 0／30 帧左右脚交替触地，随后压低躯干并在落脚点扬尘 |
| `attack` | 24 帧拉刀，27–30 帧扑砍定格，空手前抓 | 28 帧蓄势，31–34 帧拳击定格，躯干随拳前送 |
| `hit` | 先挤压，7 帧时头肩后仰，随后弹回 | 7 帧后仰，回弹时胸肩下压 |
| `death` | 后倒，40 帧发出触地事件 | 重心先塌，44 帧发出触地事件 |
| `wall_slam` | — | 29 帧双拳举起，32–35 帧砸下定格 |

在 `motion.py` 中给关键姿势写骨骼位移、旋转和缩放。每个动作播放一秒，帧 0–59 是实际采样，帧 60 是最后的端点，循环的端点与帧 0 一致。JSON 中的 `frames`、`loop` 和 `events` 都由该脚本生成。打击和落脚事件按源帧号发射，即使播放速度调整也跟随同一姿势。近景默认切换混合为 0.12 秒，实例播放速度在 0.92–1.08 随机取值，初始步态相位随机。用于碰撞、位移和伤害的时序由以后的单局接入任务决定。

## 场景与验收

```sh
godot --path . attempts/single_battle/units3d/showcase.tscn
godot --path . --resolution 1280x720 \
  attempts/single_battle/units3d/showcase.tscn -- --capture
godot --headless --path . --fixed-fps 60 \
  attempts/single_battle/units3d/showcase.tscn -- --smoke
```

展示场景使用 T85 午夜海岸。按 **1／2／3** 切换总览、16 单位中景、5.5 单位近景，**Q／E** 旋转中景和近景。**I／W／A／S／H／X** 分别播放待机、走路、攻击、巨人砸墙、受击、死亡，**空格**恢复演示循环。

拍照输出为 `shots/t91/01-overview.png`、`02-mid.png`、`03-close.png`、`04-actions-60fps.png`。最后一张从左到右、从上到下读，每格是同一源动画帧，左侧丧尸扑砍，右侧巨人砸墙，共 60 格。评审时要在三张实际尺寸截图中检查眼点和整块剪影的可读性，以及近景线条在高对比色块交界处是否抢眼。

## 同屏基准

```sh
godot --path . --resolution 1280x720 --disable-vsync \
  attempts/single_battle/units3d/bench.tscn -- --benchmark
godot --path . --resolution 1280x720 --disable-vsync \
  attempts/single_battle/units3d/bench.tscn -- --benchmark --terrain-only
godot --headless --path . \
  attempts/single_battle/units3d/bench.tscn -- --cpu-only
```

同屏场景用 T85 的 42.5 单位总览机位，陆滩队列中有 280 个丧尸和 20 个巨人。实例以不同起始相位和 ±8% 播放速度在步行、攻击和转身之间循环。阴影印、扬尘和死亡演示在近景场景中使用。基准记录了两个兵种的主体和描边，以及 T85 地形的绘制。

每类角色启动时通过 Godot 的 `Skeleton3D` 烘焙三条动作，得到一个 36 × 183 的 RGBA16F 骨骼矩阵图集。每实例参数包含当前与上一动作的取样坐标、混合权重。GPU 插值并蒙皮，CPU 每帧批量写两份 MultiMesh 缓冲，单位主体和外壳预计合计四次绘制提交。选骨骼图集可以复用同一套动画，在保留随机相位和切换混合的同时降低逐实例动画遍历和绘制提交的开销。每个图集约 51.5 KiB，大小取决于骨数和动作帧数。提交方式和像素描边分别参照 [Godot MultiMesh](https://docs.godotengine.org/en/4.5/classes/class_multimesh.html) 和 [Godot 空间着色器](https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html)。

基准先预热 2 秒，默认采样 10 秒，可用 `--seconds=N` 调整。查看 `T91 BENCH` 中的帧时间均值、P50／P95／P99、CPU 实例更新和渲染计时。60 帧对应约 16.67 ms，结合 P95 和实测总览判断是否稳定。GPU 计时不可用时字段为 `null`。无头模式的帧间隔只含无头调度，实用指标是 `update_cpu_ms`，图形 FPS 以图形会话的 `--benchmark` 为准。
