---
id: T139
title: 肉鸽军团自走棋原型
owner: codex
model: gpt-6.2-sol
effort: medium
branch: codex/t139-autobattler
worktree: ../FOF-t139
allowed: [attempts/autobattler/, tools/verify/autobattler.sh, reports/agents/]
forbidden: [attempts/single_battle/, scripts/, proto/, art/, docs/, tasks/, project.godot, export_presets.cfg]
verify: tools/verify/autobattler.sh
retry_limit: 3
max_minutes: 300
escalate_if: [必须修改 attempts/single_battle 才能复用模型, 规则文档自相矛盾且无法用合理默认值解决]
---

## 目标
从零做一个能完整玩一局的自走棋原型。规则、数值、界面全部在 `docs/autobattler.md`，先通读。文档没写到的地方取最简单的做法，记进报告，不要停下来问。

## 代码结构（都放在 attempts/autobattler/）
- `data/*.json`：兵种、敌阵、增益、经济、棋盘参数。文档里的所有数字都放数据文件，不写死在代码里。
- `sim/`：纯模拟，`RefCounted`，不依赖场景树、不读渲染。固定步长 1/30。输入是两边的队伍布置、增益和种子，输出是逐步状态和事件流。
- `run/`：一局的状态机（命、魂火、商店、备战席、合成、增益、场次）。也不依赖场景树，界面和机器人调用同一套方法。
- `view/`：渲染、界面、特效。只读模拟状态和事件。
- `bot/`：文档第 8 节的机器人和批量统计。
- `main.tscn` 入口：`godot --path . res://attempts/autobattler/main.tscn`，支持 `-- --seed=N`。

## 复用
- 小兵模型在 `attempts/single_battle/units3d/models/*.scn`，骨骼动画烘成图集后用 MultiMesh 批量画，做法见 `attempts/single_battle/battle_units3d.gd`（`bake`、`instanced_mesh`、`push`）和 `units3d/toon.gdshader`、`outline.gdshader`、`death_dissolve.gdshaderinc`、`death_timing.gd`。可以 preload 这些文件和它们的静态函数，但那个类和攻城的 `siege_unit.gd`、`main` 绑得很紧，不要硬接：在 `view/` 里写一个自己的精简渲染器，只认自走棋的单位数据。不许改 single_battle 里的任何文件。
- 模型对应：zombie → ghost / zombie_stocky / zombie_hunched 三种混用；assassin、giant、lich 用同名模型；盾卫、弓手用 shield、archer 模型，换成亡灵配色（青灰皮肤、冥火青绿点缀），和敌方的剑盾兵、弓兵一眼能分开；k_pike → pikeman，k_cavalry → cavalry。
- 中文字体：`attempts/single_battle/hud/t56-sans.ttf`，用 `FontFile.data = FileAccess.get_file_as_bytes(...)` 读（它没有被导入过，load 会失败）。用到的字先检查字形是否齐全。
- 要同时能在 Forward+ 和 gl_compatibility 下正常显示（之后会导出网页版）。

## 手感要求
- 开打的瞬间要有对撞感：两边前排相撞时有击退和小幅震屏，骑兵、巨人撞进人堆要把人推开。
- 爆炸是一圈一圈推出去的，不是同一帧全炸。
- 拖放队伍要跟手，格子高亮，放错地方弹回原位。
- 打完停 1 秒左右再弹结果，让人看清最后一下。
- 胜负已定后不用等清场动画全部结束。

## 测试（tools/verify/autobattler.sh，全部通过才退出 0）
1. 解析无报错。
2. 确定性：同一种子和布置跑两遍，状态哈希一致；1×/2× 速度结果一致。
3. 合成、卖出、备战席满、上场上限、输了重打同一敌阵、命归零、通关。
4. 每个增益至少一条测试，验证效果确实发生（例如尸爆真的炸到人、燃点清空层数、招魂出来的单位属于我方）。
5. 连爆队列：200 人挤在一起全部连炸，不卡死，不重复炸，单步耗时有上限。
6. 无头完整跑一局：`godot --headless --path . --script res://attempts/autobattler/bot/run.gd -- --bot=greedy --seed=1`，输出一行 `AUTOBATTLER {json}`。
7. 机器人批量：`--bot=<名字> --seeds=1-200` 输出统计 `AUTOBATTLER_BATCH {json}`（通关率、每场通过率、平均时长、最长连爆中位数、进入天亮的比例、各兵种和增益的胜率）。批量平衡不作为退出码条件。

## 平衡
功能全部做完并通过测试后，用机器人批量调数值，朝文档第 8 节的目标靠。只改 `data/`，每次改动记进报告（原值、新值、为什么）。最多调 8 轮，够不到就把当前数字如实写进报告。

## 截图
写一个 `view/capture.gd`：备战、对撞瞬间、连爆中、三选一、结算各一张，1280×720，输出到 `shots/t139/`。沙箱里打不开窗口就写明，由 Lead 来跑，但脚本要先用 headless 冒烟跑通。

## 交付报告
`reports/agents/T139.md`，开头是 docs/collab.md 要求的结构化摘要，后面写：平衡数据表、和规则文档不一致的地方、已知问题。
