# 实时 3D 小兵制作手册

T92 精修了普通丧尸和缝合巨人。两套模型共用 12 骨骨架、卡通材质和墨线，可在 T85 灰潮外岛的独立场景里播放。比例、连体下半身和兵种辨识以 `docs/unit-sprites.md` 第 5 节及对应的 `*_in_game.png` 为准。

## 从 Blender 生成 Godot 资产

从仓库根目录运行以下命令。Blender 脚本是可重建的建模和动画源。加 `--blend-dir /tmp/unit3d-blend` 可另存可编辑的 Blender 文件。需要在 Blender 里查看某个动作时，在 Action Editor 选择同名 Action，NLA 轨道默认静音。

```sh
blender -b --factory-startup --python-exit-code 1 \
  -P tools/blender/units3d/build.py -- --output /tmp/unit3d-export
godot --headless --path . --script tools/blender/units3d/pack.gd -- /tmp/unit3d-export
```

第一步导出带骨架、顶点色和动作的 GLB，以及同名 JSON。第二步使用 Godot 自带的 glTF 载入器，以 60 Hz 打包为 `assets/models/units/*.scn`，并复制事件 JSON。仓库使用原生场景，可直接加载这两套资产。材质由 `unit_art.gd` 在运行时应用，GLB 方便在 Blender 和 Godot 之间检查或传递。

- 在 `build.py` 复用 `Figure` 的环剖面、倒角、缝线和连体脚团。新角色以站高的比例建模，Blender 是 Z 向上、−Y 朝前，Godot 中对应 Y 向上、+Z 朝前。丧尸站高 1.50 世界单位，巨人 2.55。头部约占站高 43%。裆到地约 22%，站姿脚底中央缺口约 7%。
- 站不稳的动作先改重心、肩头和武器剪影。脚团通过骨盆和两个脚骨产生交替变形，连接处由同一块网格蒙皮。提交前检查站姿和最大步幅、弓步、倒地时的连裆轮廓。
- 每个兵种输出一个网格表面，每顶点最多三个非零权重。建模脚本检查丧尸的 600–1,200 面预算和巨人的 2,000 面上限。当前两套模型分别为 1,092 和 1,737 三角面。

## 墨线、接触影和边光

【议】T92 样张的以下参数待三档截图、最暗夜景和 300 单位图形基准复核。

- **外轮廓**。色板写入线性顶点色。每个面的主 UV 的 U 低于 0.5 启用墨线外壳和边光，眼点、露牙、缝线等表面细节放在 U 高侧。外壳在裁剪空间沿投影法线外推 1.8 像素，只画背面，并沿深度往后移少许，减少对角色正面的遮挡。U 高侧的三角面在顶点阶段缩为零面积，省去细节的蒙皮与片元丢弃。使用暖黑 `#2a1d23`，三档镜头共用宽度。实际覆盖会随曲面、遮挡和抗锯齿变化。
- **内部墨线**。在头部最低的两个环之间留暗色窄带。拳套把织物折边和暗线写在同一块手部网格的相邻环上，动作中一起随手骨运动。其余贴皮零件使用顶点色和低面数曲线分界。总览优先读整块剪影，贴面细线在中近景读。
- **接触影**。每个脚下放一张水平双三角面，椭圆从中心向外软淡出。丧尸尺寸 1.26 × 0.96，巨人 2.10 × 1.58 世界单位。灰潮外岛抬高 0.075 单位以越过道路和刷痕表面，用场景深度挡住墙或高地。用实际地面高度调用 `Actor.set_ground_height(height)`，保留演员根节点与地面的高度差。离地 0.85 单位时，影子缩到原尺寸的 58%，中心不透明度从 0.72 降到 0.24。总览基准按兵种分两组实例批次，基准中的地面动作使用相同的脚下位移。换地形时检查接触面的高度偏移与坡面。
- **冥火**。正面按固定主光分三档，暗档偏冷蓝。依据视角与法线，只在背光侧的掠射边缘混入阵营色，强度用 `rim_strength` 调整。眼点和巨人缝线在 Blender 里写入低 V，glTF 翻转后由 Godot 读取高 V（大于 0.5）并保留亮色。亡灵默认 `#55dac1`，守军可向 `Art.material` 传暖金 `rim_color`。

## 脸部和软帽

- **丧尸**。两侧眼窝大小与高度略有差别，外圈先抬起形成眉骨，再朝内折到深色眼窝，少量青白眼点沉在里面。用几片贴脸色块表现下垂嘴角和露出的牙。帽冠偏向一侧，帽檐在前方从帽冠下压出，底面和帽冠留一道暗线。
- **巨人**。放宽下颌的环剖面，上方仍保留方头与窄于肩宽的剪影。用一大一小的眼窝、歪嘴、断续缝线和颊钉明确表情。头脸细节随 `head` 骨移动，拳套纹样随 `hand_l`／`hand_r`。余下兵种优先复用简单的环和色块表情，再按预算加识别度最高的细节。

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

展示场景使用 T85 午夜海岸。按 **1／2／3** 切换总览、16 单位中景、5.5 单位近景，**Q／E** 旋转中景和近景。**I／W／A／S／H／X** 分别播放待机、走路、攻击、巨人砸墙、受击、死亡，**空格**恢复演示循环。**N** 切到最暗时段或恢复原光照。

拍照输出为 `shots/t92/01-overview.png`、`02-mid.png`、`03-close.png`、`04-actions-60fps.png` 和 `05-night.png`。前三张使用 T91 机位，动作格图从左到右、从上到下读，每格是同一源动画帧，左侧丧尸扑砍，右侧巨人砸墙，共 60 格。夜景使用 16 单位中景，地形时间取 0.38，位于曝光最低区间。评审时以原图像素检查整图剪影、近景分界、脚底接触以及最暗背景上的青绿边光。

## 同屏基准

```sh
godot --path . --resolution 1280x720 --disable-vsync \
  --delta-smoothing disable attempts/single_battle/units3d/bench.tscn -- --benchmark --seconds=10
godot --path . --resolution 1280x720 --disable-vsync \
  attempts/single_battle/units3d/bench.tscn -- --benchmark --terrain-only
godot --headless --path . \
  attempts/single_battle/units3d/bench.tscn -- --cpu-only
```

同屏场景用 T85 的 42.5 单位总览机位，陆滩队列中有 280 个丧尸和 20 个巨人。实例以不同起始相位和 ±8% 播放速度在步行、攻击和转身之间循环。基准包括 T85 地形、两个兵种的主体、墨线外壳、边光和接触影。扬尘和死亡在近景演示。

每类角色启动时通过 Godot 的 `Skeleton3D` 采样三条动作，把切换混合和转身烘焙进 36 × 364 的 RGBA16F 骨骼矩阵图集，每个约 102.4 KiB。MultiMesh 的初始位置、参考朝向、相位和速率只上传一次。CPU 每帧更新共享材质时钟。GPU 按相位做图集插值、蒙皮和位移，接触影共享位移函数。每兵种预期各有一次主体、一次外壳、一次影子的可见绘制提交。提交方式和像素描边分别参照 [Godot MultiMesh](https://docs.godotengine.org/en/4.5/classes/class_multimesh.html) 和 [Godot 空间着色器](https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html)。

基准先预热 2 秒，默认采样 10 秒，可用 `--seconds=N` 调整。查看 `T92 BENCH` 的平均 FPS、P50／P95／P99、可见 draw calls、CPU 实例更新、渲染计时和采样期间的管线编译增量。目标为平均 ≥60 FPS、P95 ≤18 ms。可分别加 `--terrain-only`、`--no-outline`、`--no-shadows` 对照渲染开销，或用 `--msaa-2x` 测试较低的抗锯齿开销。正式对照沿用项目 4× MSAA。GPU 计时不可用时字段为 `null`。无头模式只用 `update_cpu_ms` 比较实例更新，图形 FPS 和 draw calls 以图形会话的 `--benchmark` 为准。
