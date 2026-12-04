# 灯塔 Demo 网页导出与验收

使用 Godot 4.7.2 和同版本 Web 导出模板。`Web` 预设使用单线程模板，浏览器需要 WebGL 2。首次出包前先让 Godot 完成资源导入。无头导入若停在 Blender 路径检查，可在编辑器中配置 Blender，或在用于出包的本地配置里关闭 `.blend` 导入。

```sh
godot --headless --path . --import
mkdir -p build/web
godot --headless --path . --export-release "Web" build/web/index.html
python3 -m http.server 8000 --directory build/web
```

在浏览器打开 `http://localhost:8000/`，确认四张兵种卡和中文标签可见。用 `1` 选丧尸并部署到西滩，检查移动、轮廓和冥火亮带。用 `2` 选刺客，检查潜行外观，再按 `R` 重开。发布到 itch.io 时，把 `build/web/` 内的文件打成 ZIP，确保 `index.html` 位于 ZIP 根目录。

兵种卡和字体通过 Godot 导入资源读取。网页导出插件保留旧精灵加载器直接读取的侧影 SVG 与 `*_ink.png`，方便同一个预设在全新导入后出包。

## 兼容渲染验收

```sh
tools/verify/single_battle.sh
godot --path . --rendering-method gl_compatibility -- --capture=t133 --out=res://shots/t138/compat/t133
godot --path . --rendering-method gl_compatibility --script res://attempts/single_battle/tests/t136_capture.gd -- --out=res://shots/t138/compat/t136
godot --path . --rendering-method forward_plus -- --capture=t133 --out=res://shots/t138/forward/t133
godot --path . --rendering-method forward_plus --script res://attempts/single_battle/tests/t136_capture.gd -- --out=res://shots/t138/forward/t136
godot --path . --rendering-method gl_compatibility --disable-vsync --script res://attempts/single_battle/tests/full_map_benchmark.gd -- --map=lighthouse
```

- T136 的兼容渲染截图会输出两条 `T138 PIXELS`，分别检测丧尸和盾兵。脚本以同一取景下隐藏该批次的截图为背景，统计可见单位像素，画面过暗或单位消失时以非零状态退出。
- 将新增的 Forward+ 截图与 `shots/t133/`、`shots/t136/` 的基准对照。名为 `01-overview.png` 的地图截图可在左上草地、左侧中层崖壁和右下外海各取同位置的小块，避开轮廓、海沫和灯光边缘。对 sRGB 样本做线性化并求平均亮度 `Y = 0.2126R + 0.7152G + 0.0722B`，分别以 Forward+ 的 `Y` 为分母比较，目标是各处相对误差不超过 10%。
- 用 `05-beam-on-village.png`、`06-headland-lamp-out.png` 和 T136 的消亡序列复核灯光、熄灭后的烟、亮带、描边和残留火星。兼容渲染器在 sRGB 中混合透明层，半透明效果仍可能有细微差别。
