# 实时 3D 小兵制作手册

八种实时 3D 小兵沿用 12 骨人形骨架、卡通材质、墨线和接触影。弓和坐骑在这套骨架上扩展专用骨骼。T101 将小兵材质对齐明亮月夜样张，调整了接触影、墨线和巨人的头部。比例、连体下半身和兵种辨识以 `docs/unit-sprites.md` 第 5 节及对应的 `*_in_game.png` 为准，巨人头宽以本页规格为准。

## 从 Blender 生成 Godot 资产

从仓库根目录运行以下命令。Blender 脚本是可重建的建模和动画源。加 `--blend-dir /tmp/unit3d-blend` 可另存可编辑的 Blender 文件。需要在 Blender 里查看某个动作时，在 Action Editor 选择同名 Action，NLA 轨道默认静音。

```sh
blender -b --factory-startup --python-exit-code 1 \
  -P tools/blender/units3d/build.py -- --output /tmp/unit3d-export
godot --headless --path . --script tools/blender/units3d/pack.gd -- /tmp/unit3d-export
```

第一步导出带骨架、顶点色和动作的 GLB，以及同名 JSON。第二步使用 Godot 自带的 glTF 载入器，以 60 Hz 打包为 `assets/models/units/*.scn`，并复制事件 JSON。构建命令可重复传入 `--kind`，打包命令可在导出目录参数后列出对应 ID。材质由 `unit_art.gd` 在运行时应用。

- 在 `build.py` 复用 `Figure` 的环剖面、倒角、缝线和连体脚团。新角色以站高的比例建模，Blender 是 Z 向上、−Y 朝前，Godot 中对应 Y 向上、+Z 朝前。丧尸站高 1.50 世界单位，巨人 2.55。头部约占站高 43%。裆到地约 22%，站姿脚底中央缺口约 7%。
- 站不稳的动作先改重心、肩头和武器剪影。脚团通过骨盆和两个脚骨产生交替变形，连接处由同一块网格蒙皮。提交前检查站姿和最大步幅、弓步、倒地时的连裆轮廓。
- 每套模型输出一个网格表面，每顶点最多三个非零权重。建模脚本检查步兵的 600–1,200 面预算，以及骑兵和巨人的 2,000 面上限。

## T123 枪兵、骑兵与丧尸变体

【定】枪兵 `pikeman` 使用暖金边光、守军蓝米白制服、圆盔护颈和交叉皮带。深木杆和钢枪尖合计 3.30 单位，约为 1.50 单位站高的 2.2 倍。网格为 808 三角面。

| 动作 | 枪兵源帧（60 Hz） |
|---|---|
| `idle` | 枪立在身侧 |
| `walk` | 肩扛长枪，枪尖朝后上方。左、右落脚在 0 和 30 帧 |
| `brace` | 从肩扛抬枪过顶，跨步降低重心，前手托住枪杆。第 36 帧（0.60 秒）发出 `brace_done` |
| `attack` | 从架枪姿势收枪，第 25 帧蓄势、第 29 帧直刺（`impact`）、第 33 帧结束定格，第 60 帧收回架枪姿势 |
| `hit`、`death` | 第 7 帧受击回弹，第 40 帧倒地触地 |

【定】骑兵使用 1,756 三角面。沿马身纵向调整胸、腹和臀的截面，颈部环在躯干与头骨间蒙皮，头部短圆。鬃毛和两段尾骨随小跑和冲锋甩动。

【定】丧尸三套模型共享原来的 12 骨绑定和所有动作，出场动作继续按原来的三个变体编号选择。

| 资源 ID | 剪影和衣色 | 三角面 |
|---|---|---:|
| `zombie` | 瘦高、左臂断在袖口、灰褐 | 1,010 |
| `zombie_stocky` | 矮胖、破衣胸口露肋、暗绿 | 1,174 |
| `zombie_hunched` | 驼背、头朝前下探并偏斜、旧蓝 | 1,038 |

列队、出场预览和混编基准可以选用三套网格。当前战斗渲染通过 `zombie` 资源路径获取默认的瘦高变体。战斗里选用其他变体，以及把模拟兵种 `pike` 映射到 `pikeman` 并按架枪时序播放，由战斗接入处理。

```sh
git show 9441be3:assets/models/units/cavalry.scn > /tmp/t123-cavalry-before.scn
godot --path . --resolution 1280x720 attempts/single_battle/units3d/lineup.tscn -- \
  --capture-t123 --before-cavalry=/tmp/t123-cavalry-before.scn
```

截图写入 `shots/t123/`。依次为 `01-lineup.png`（八兵种）、`02-pikeman-actions.png`（待机、步行、架枪、直刺）、`03-cavalry.png`（左改前、右改后，上待机、下冲锋）、`04-zombies.png`（三变体）和 `05-zombies-mixed.png`（二十只混编）。

## 月夜光照、墨线和接触影

【议】T101 参数以三档月夜截图和 300 单位图形基准复核。

- **月夜**。小兵着色器沿用样张 `map_style/mesh_palette.gd` 的月光方向 `(-0.58, 0.80, 0.18)`、白蓝月光 `(0.96, 1.05, 1.29)` 和天空阴影 `(0.36, 0.40, 0.72)`，作为运行时默认值。受光面趋近白光以保留固有色，阴面加入中性补光并保留蓝紫色偏。亮暗过渡压成软边的三档色面。
- **外轮廓**。色板写入线性顶点色。每个面的主 UV 的 U 低于 0.5 启用墨线外壳和边光，眼点、露牙、缝线等表面细节放在 U 高侧。外壳只画背面，沿投影法线外推 2.0 像素，并在视空间向后移 0.035 单位。U 高侧的三角面在顶点阶段缩为零面积。三档镜头共用暖黑 `#24191e` 和相同的像素宽度。实际覆盖随曲面、遮挡和抗锯齿变化。
- **内部墨线**。在头部最低的两个环之间留暗色窄带。拳套把织物折边和暗线写在同一块手部网格的相邻环上，动作中一起随手骨运动。其余贴皮零件使用顶点色和低面数曲线分界。总览优先读整块剪影，贴面细线在中近景读。
- **接触影**。用水平双三角面绘制深蓝紫 `#22243e` 的柔边椭圆。标准尺寸为丧尸 1.26 × 0.96、巨人 2.10 × 1.58 世界单位，演员缩放时同步缩放。以实际地表高度调用 `Actor.set_ground_height(height)`。影子在地表上方 0.075 单位，用场景深度处理遮挡。离地 0.85 单位时，影子缩至原尺寸的 58%，中心不透明度由 0.88 降至 0.23。基准按兵种分两组实例批次，影子和主体共享脚下位移。换地形时检查接触面的高度偏移与坡面。
- **冥火**。依据视角与法线，在背光侧的掠射边缘混入阵营色，强度用 `rim_strength` 调整。眼点和巨人缝线在 Blender 里写入低 V，glTF 翻转后由 Godot 读取高 V（大于 0.5）。这些面保留青绿亮色，独立于月夜明暗。亡灵默认边光为 `#55dac1`，守军可向 `Art.material` 传暖金 `rim_color`。

## 脸部和软帽

- **丧尸**。两侧眼窝大小与高度略有差别，外圈先抬起形成眉骨，再朝内折到深色眼窝，少量青白眼点沉在里面。用几片贴脸色块表现下垂嘴角和露出的牙。帽冠偏向一侧，帽檐在前方从帽冠下压出，底面和帽冠留一道暗线。
- **巨人**。头部横向收至原宽的 85%，宽下颌约为躯干肩线的 69%。头顶用斜向冷色补丁和五针缝线打断大色面，头脸压低明度并留蓝紫阴面。保留一大一小的眼窝、歪嘴、断续缝线和颊钉。头脸细节随 `head` 骨移动，拳套纹样随 `hand_l`／`hand_r`。余下兵种优先复用简单的环和色块表情，再按预算加识别度最高的细节。

## 骨骼动作和事件

| 动作 | 普通丧尸 | 缝合巨人 |
|---|---|---|
| `idle` | 塌肩、轻微偏摆 | 扛着大拳换重心 |
| `walk` | 前倾、错拍拖步 | 第 0／30 帧左右脚交替触地，随后压低躯干并在落脚点扬尘 |
| `attack` | 24 帧拉刀，27–30 帧扑砍定格，空手前抓 | 28 帧蓄势，31–34 帧拳击定格，躯干随拳前送 |
| `hit` | 先挤压，7 帧时头肩后仰，随后弹回 | 7 帧后仰，回弹时胸肩下压 |
| `death` | 后倒，40 帧发出触地事件 | 重心先塌，44 帧发出触地事件 |
| `wall_slam` | — | 29 帧双拳举起，32–35 帧砸下定格 |

在 `motion.py` 和 `batch_motion.py` 中给关键姿势写骨骼位移、旋转和缩放。一秒动作以 60 帧为端点，循环的端点与帧 0 一致。架枪和出场等短动作使用各自的结束帧。生成的 JSON 包含 `frames`、`loop` 和 `events`。打击和落脚事件按源帧号发射，即使播放速度调整也跟随同一姿势。近景默认切换混合为 0.12 秒，实例播放速度在 0.92–1.08 随机取值，初始步态相位随机。用于碰撞、位移和伤害的时序由单局接入处理。

## 场景与验收

T101 的展示场景复用 `map_style/sample.tscn` 的地形和建筑生成器。**1／2／3／4** 切换 42.5 单位总览、16 单位中景、5.65 单位草地及石地近景。基准模型取 T101 开工前的提交，头部对比使用同机位、姿势和月夜材质。左为改前，右为改后。

```sh
git show e321ee9:assets/models/units/stitched_giant.scn > /tmp/t101-giant-before.scn
godot --path . --resolution 1280x720 \
  attempts/single_battle/units3d/moonlit_showcase.tscn -- --capture \
  --before-giant=/tmp/t101-giant-before.scn
```

入口输出 `shots/t101/01-close.png`（左草右石）、`02-mid.png`、`03-overview.png` 和 `04-giant-head.png`。按原图像素核对两种地表上的椭圆、暖黑剪影和青绿眼点。

T92 动作演示沿用原入口。

```sh
godot --path . attempts/single_battle/units3d/showcase.tscn
godot --path . --resolution 1280x720 \
  attempts/single_battle/units3d/showcase.tscn -- --capture
godot --headless --path . --fixed-fps 60 \
  attempts/single_battle/units3d/showcase.tscn -- --smoke
```

动作场景使用 T85 午夜海岸。按 **1／2／3** 切换总览、16 单位中景、5.5 单位近景，**Q／E** 旋转中景和近景。**I／W／A／S／H／X** 分别播放待机、走路、攻击、巨人砸墙、受击、死亡，**空格**恢复演示循环。**N** 同时切换地形时段和小兵光照。

拍照输出为 `shots/t92/01-overview.png`、`02-mid.png`、`03-close.png`、`04-actions-60fps.png` 和 `05-night.png`。前三张使用 T91 机位，动作格图从左到右、从上到下读，每格是同一源动画帧，左侧丧尸扑砍，右侧巨人砸墙，共 60 格。夜景使用 16 单位中景，地形时间取 0.38，位于曝光最低区间。评审时以原图像素检查整图剪影、近景分界、脚底接触以及最暗背景上的青绿边光。

## 同屏基准

```sh
godot --path . --resolution 1280x720 --disable-vsync \
  --delta-smoothing disable attempts/single_battle/units3d/bench.tscn -- --benchmark --seconds=10
godot --path . --resolution 1280x720 --disable-vsync \
  attempts/single_battle/units3d/bench.tscn -- --benchmark --terrain-only
godot --headless --path . \
  attempts/single_battle/units3d/bench.tscn -- --cpu-only
godot --path . --resolution 1280x720 --disable-vsync \
  --delta-smoothing disable attempts/single_battle/units3d/bench.tscn -- --benchmark --mixed --seconds=10
```

同屏场景用 T85 的 42.5 单位总览机位，默认陆滩队列有 280 个丧尸和 20 个巨人。T123 的 `--mixed` 把 300 个位置轮流分配给八个兵种，丧尸位置再轮流分配给三个变体。`T104 BENCH` 行记录八个兵种的数量和三个丧尸变体的子计数。实例以不同起始相位和 ±8% 播放速度在步行、攻击和转身之间循环。基准包括 T85 地形、兵种主体、墨线外壳、边光和接触影。扬尘和死亡在近景演示。

每套模型启动时通过 Godot 的 `Skeleton3D` 采样三条动作，把切换混合和转身烘焙进 RGBA16F 骨骼矩阵图集。12 骨的图集为 36 × 364，每个约 102.4 KiB。MultiMesh 的初始位置、参考朝向、相位和速率只上传一次。CPU 每帧更新共享材质时钟。GPU 按相位做图集插值、蒙皮和位移，接触影共享位移函数。每套模型预期各有一次主体、一次外壳、一次影子的可见绘制提交。提交方式和像素描边分别参照 [Godot MultiMesh](https://docs.godotengine.org/en/4.5/classes/class_multimesh.html) 和 [Godot 空间着色器](https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html)。

基准先预热 2 秒，默认采样 10 秒，可用 `--seconds=N` 调整。查看 `T92 BENCH` 的平均 FPS、P50／P95／P99、可见 draw calls、CPU 实例更新、渲染计时和采样期间的管线编译增量。T101 的交付门槛为 300 单位图形帧时间 P95 ≤20 ms，沿用项目 4× MSAA。可分别加 `--terrain-only`、`--no-outline`、`--no-shadows` 对照渲染开销，或用 `--msaa-2x` 对照抗锯齿开销。GPU 计时不可用时字段为 `null`。无头模式记录 `update_cpu_ms` 以比较实例更新，图形帧时间、FPS 和 draw calls 由图形会话的 `--benchmark` 测量。
