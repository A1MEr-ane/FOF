# 夜战地图美术制作手册

## 灰潮外岛

【定】夜色以冷暗色块为底。城门、塔楼、主堡和守军港的暖橙火光引导视线。青绿冥火留给亡灵与战斗特效，遵循 [世界观修订 R2](world-r2.md) 的保密设定。午夜收暗，破晓沿用五分钟单局的时间比例。

## 地表与建筑

- 在 `attempts/single_battle/terrain/ground.gd` 沿海岸、坡地和道路构建网格。`paint.gdshader` 以顶点色 RGB 定底色，顶点色 alpha 选材质。0.0 为草，0.2 为沙，0.4 为泥，0.6 为石板，0.8 为窗格，约 0.87 为火焰，1.0 为普通石墙和道具。着色器输出不透明颜色。
- 草地用低频斑块混入土色，沙岸按高程过渡到潮湿深色。城外土路保留车辙，城内主路、港路和广场用错缝石板，石缝和石面高光随像素尺寸过渡。新地图先画大色块，最后补近景笔触。
- 在 `kit.gd` 复用瓦顶、屋檐、木柱和石砖。用深色线压住檐口和塔冠，用较细的线画砖缝、窗棂和墙面接缝。墙面风化颜料用世界坐标取样。栅栏、散桶、破车、墓碑和草丛成组放在路肩与建筑边缘，给主路、战区和部署边线留出可读的轮廓。
- 地面与静态建筑各合成一个网格。可破墙、城门和撤离船沿用独立网格，切换状态时检查墙基及通行边界。建筑、陈设和材质效果由地形节点呈现，通行格、占地和碰撞由 `grey_tide.json` 与单局模拟管理。

## 暖光、海雾与水面

- `shore_masks.gd` 在载入时生成一张 226 × 216 的 RGB8 掩码。红色通道存到潮线的归一化距离，绿色存暖光池，蓝色存码头暗影。`Ground.SHORE_ORIGIN` 与 `SHORE_SIZE` 把地图 X/Z 映射到纹理。所有沿岸陈设和柔边都需落在纹理覆盖范围内。
- 窗格、火把和港口灯用原网格批量绘制。通过 `lamp(center, radius, strength)` 在光源前方压入暖色椭圆，重叠取最大值。火芯做轻微明暗变化，破晓压低暖光池。调整新地图时先同屏对照冥火，检查暖光在门口和脚边的面积。
- `tide.gdshader` 在同一张海面绘制碎月光、潮线及退水泡沫。沿潮线距离推进浪头，用纵向噪声打断白边。缓慢吹移的雾色在近岸和泻湖加重，地面按高度做弱雾，远岸略收暗。把浓雾留在水面，测试低处单位剪影和部署标记。
- 用 `dock(origin, heading, length, width)` 把码头暗影压入蓝色通道。船通过 `set_boat_progress()` 把世界坐标传给海面，随离港进度移动船影。移植时在海面着色器调整 `moon_path` 和 `lagoon` 的位置与范围。

## 桌面截图与帧率验收

从仓库根目录运行。截图入口实例化真实单局，定在入场的 seed 7，依次拍整图、城门和守军港。`01-full-map` 使用与 T93 一致的单局默认机位。对比图左为 T93，右为 T95。

```sh
godot --path . --resolution 1280x720 \
  --script res://attempts/single_battle/terrain/capture.gd -- --strategy=manual --seed=7

ffmpeg -i ../FOF/shots/t93/01-full-map.png -i shots/t95/01-full-map.png \
  -filter_complex '[1:v]scale=1280:720[after];[0:v][after]hstack=inputs=2' \
  -frames:v 1 -update 1 shots/t95/04-before-after.png
```

用 T92 的 280 个丧尸和 20 个巨人取整图基准。保留墨线、接触影和单局的 2× MSAA。预热 2 秒，采样 10 秒，记录 `T92 BENCH` 的实际视口、`fps` 和帧时间分位。T95 门槛为 1280 × 720 下平均 55 FPS。

```sh
godot --path . --resolution 1280x720 --disable-vsync --delta-smoothing disable \
  res://attempts/single_battle/units3d/bench.tscn -- --benchmark --seconds=10 --msaa-2x
tools/verify/single_battle.sh
godot --headless --path . --script attempts/single_battle/terrain/verify.gd
```
