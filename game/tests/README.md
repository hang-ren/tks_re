# 测试 / 验收脚本

全部用真实工程与 autoload，不 mock。行为检查可无头运行；截图检查使用真实窗口。运行前从进程环境传入独立 `SANGUO_SAVE_ROOT=/tmp/...`，不要使用玩家的默认存档目录。

| 入口 | 作用 | 命令 |
|---|---|---|
| `scene_architecture_check.tscn` | 全脚本编译、Node 构造守卫、全部场景实例化、Main 静态树/层序/信号/Audio结构 | 见下文 |
| `ui_scene_probe.tscn` | 40组属性/行为摘要：标题、对话、命名、浮字、片头、结局及七种小游戏 | `SANGUO_SAVE_ROOT=/tmp/ui_saves godot --headless --path game tests/ui_scene_probe.tscn` |
| `menu_scene_probe.tscn` | 33组菜单/交易语义，选填37张真实截图 | `SANGUO_SAVE_ROOT=/tmp/menu_saves godot --headless --path game tests/menu_scene_probe.tscn` |
| `world_battle_scene_probe.tscn` | 战斗呈现与天气/环境逐属性摘要 | 见场景回归说明 |
| `map_scenes_check.tscn` | 206 张地图场景 ↔ 原版数据一致性（实体、坐标、尺寸、脚本/传送目标） | `godot --headless --path game tests/map_scenes_check.tscn` |
| `map_behavior_probe.tscn` | 对 12 个场景采样碰撞/深度/传送/寻路签名，用于**改动前后 diff** | 同上，看 `tests/baseline/` |
| `map_pickup_approach_probe.tscn` | 原版50件隐藏物品、101组传送落点，逐tick真实点击发放与停步；内核固定140组方向、24组Bresenham路径、312组碰撞侧移断言；33组距离外另查Godot AStar可达性 | `python3 tools/verify_scene_refactor.py --only map_pickup_approach` |
| `map6_p0_reachability_probe.tscn` | 场景6开场落点到隐藏物品交互范围及南门入口的脚底碰撞/AStar可达性 | `python3 tools/verify_scene_refactor.py --only map6_p0_reachability` |
| `map_portal_landing_probe.tscn` | 遍历原版全部传送落点，在目标地图检查玩家脚底碰撞并输出具体异常门记录 | `python3 tools/verify_scene_refactor.py --only map_portal_landing` |
| `map_portal_edge_probe.tscn` | 对 #492/#1074/#4339 做真实 MapScene 首帧、无输入稳定性和逐方向脱离核对 | `godot --headless --path game tests/map_portal_edge_probe.tscn` |
| `runtime_pickup_approach_visual_probe.tscn` | 真实Main从原版入口远处点击#921/#903，保存四张截图和背包/停步字段 | `SANGUO_SAVE_ROOT=/tmp/map_saves SANGUO_PICKUP_APPROACH_SHOTS=/tmp/pickup_shots godot --path game tests/runtime_pickup_approach_visual_probe.tscn` |
| `battle_behavior_probe.tscn` | 固定双随机种子，采样真实战斗逐回合单位/RNG、奖励、状态和战报 | 见下文，支持 `player` / `ai` |
| `play_harness.tscn` | 像玩家一样跑 `SANGUO_PLAY` 步骤（寻路 + 传送 + 拾取 + 存档） | 改 `play_spec.txt` / `start_scene.txt` 后跑 |
| `original_logic_probe.tscn` | 原版文本/字段、A22装备防御、陌上桑/单双文义、A03当前样本奖励，当前188条断言 | `python3 tools/verify_scene_refactor.py --only original_logic` |
| `script_pc_probe.tscn` | AST WORD 游标、SetWait 按实体逻辑计数完成、等待命令保存下一条 PC、条件分支按保存路径续播、busy/wait/tick 门控顺序；明确不冒充原始字节码恢复 | `SANGUO_SAVE_ROOT=/tmp/script_pc_saves godot --headless --path game tests/script_pc_probe.tscn` |
| `dynamic_gate_script_probe.tscn` | 真实 `Main.tscn` 执行 #822 开门/关门脚本、跨场景门线和 AStar revision | `SANGUO_SAVE_ROOT=/tmp/gate_saves godot --headless --path game tests/dynamic_gate_script_probe.tscn` |
| `setnowdef_stage_probe.tscn` | 真实 `Main.tscn` 核验 #1431/#1694/#1704 的 `SetNowDef(-2,1,0)` 阶段回退、PC/DefUnit 清理、下一拍不重启与重挂载持久化 | `SANGUO_SAVE_ROOT=/tmp/setnowdef_saves godot --headless --path game tests/setnowdef_stage_probe.tscn` |
| `end_mode_semantics_probe.tscn` | 原版 `End(-1/-4)` 的 16 位无符号编码、ScriptVM 解码，以及 #21/#34/#43 的 A/C 阶段边界 | `SANGUO_SAVE_ROOT=/tmp/end_mode_saves godot --headless --path game tests/end_mode_semantics_probe.tscn` |

## 为什么需要 `play_harness`

`SANGUO_*` 钩子在 `Main._ready()` 里读环境变量，而 `--script` 入口既没有 autoload
也传不了环境变量。harness 先 `OS.set_environment` 再实例化真实 `Main.tscn`，
走的是玩家启动游戏的同一条路径。起始场景与出生点写在 `start_scene.txt`
（`scene,x,y`）——**出生点必须落在可行走格上**，否则 `can_walk` 会拒绝一切移动，
表现为 `[walkto] no path`。

宿主同时设置 `GameState.save_root`，因为 autoload 的 `_init()` 早于宿主 `_ready()`，
仅在 `_ready()` 设置环境变量不能重定向已经初始化的存档服务。默认保存到工程的
`.tmp_saves/`，也可从进程启动时传 `SANGUO_SAVE_ROOT=/tmp/sanguo_test_saves`。

## 验收做法：改动前后跑同一套脚本

地图重构的行为回报不看截图，看可 diff 的签名：

```
# 改动前
echo -n before > tests/baseline/tag.txt && godot --headless --path game tests/map_behavior_probe.tscn
# 改动后
echo -n after  > tests/baseline/tag.txt && godot --headless --path game tests/map_behavior_probe.tscn
diff tests/baseline/map_signature_before.txt tests/baseline/map_signature_after.txt   # 必须为空
```

`play_harness` 同理：同一份 `play_spec.txt` 在改动前后各跑一次，逐行对比
`path cells=`、落点坐标、`failures=`。

## 校验器必须能失败

`map_scenes_check` 会先 `load()` 26 个关键脚本（含领域规则与战斗组件）并检查 `can_instantiate()`，
失败直接退出 1。**加这条是因为踩过坑**：Godot 对脚本编译错误不改变进程退出码，
曾经出现依赖脚本编译失败、校验器照样打印 OK 并返回 0 的假通过
（那次是 `FloatText` 的类型推断错误）。

反向验证过一次：手改 `map_012.tscn` 里一个实体的坐标 →
`FAIL scene 12: entity 903 at (999,332), data says (313,332)`，退出码 1。

## 引擎组件替换怎么验

换 Godot 原生组件（Audio/粒子/FloatText/相机）同样用上面两套：
签名 `diff` 必须为空 + `play_harness` 逐行一致，另外对「渲染类」改动补一次
真机截图（雨景、浮动文字）做视觉核对——因为签名覆盖不到像素。

## 战斗重构的确定性回归

`battle_behavior_probe` 实例化真实 `Main.tscn`，通过相同的调试入口开始战斗 101。
固定种子 `20261112` 同时用于全局随机数与战斗自己的 RNG，队伍为主角/曹操/关羽；
产品的默认随机流程不变。`player` 使用原有的玩家自动操作入口，`ai` 使用单位 AI。
探针在每次行动开始时记录行动者、RNG 状态和单位逻辑字段的 SHA256；结算后比较
奖励、角色/背包/旗标等完整持久状态、战报与界面文字。`play_seconds` 和动画播放帧
随运行时间变化，故不进入行为签名。基线须先在同一版本重复两次，确认逐行相同。

```bash
SANGUO_PROBE_MODE=player \
SANGUO_PROBE_OUTPUT=/tmp/battle_player_current.txt \
SANGUO_PROBE_EXPECT=res://tests/baseline/arch_battle_player_20261112.txt \
godot --headless --path game tests/battle_behavior_probe.tscn
```

AI 用例把 `SANGUO_PROBE_MODE` 改为 `ai`，期望文件改为
`res://tests/baseline/arch_battle_ai_20261112.txt`。不传 `SANGUO_PROBE_EXPECT` 时只采样，
输出文件由 `SANGUO_PROBE_OUTPUT` 指定；与期望不符退出 4，超时退出 1。
真实窗口截图可额外传 `SANGUO_RESULT_SHOT=/tmp/battle_result.png` 并去掉 `--headless`。

## 全工程场景化守卫

```bash
SANGUO_SAVE_ROOT=/tmp/scene_arch_saves godot --headless --path game tests/scene_architecture_check.tscn
```

守卫编译全部 `src/**/*.gd`，用引擎 ClassDB、全局类表和脚本常量解析每个 `.new()` 的真实基类。Node 子类和 `load(gd).new()` 被拒绝，RefCounted/Resource 的纯数据构造合法。之后实际实例化全部 `.tscn`，检查所有节点脚本与 Main 固定组成、UI 绘制顺序、6条稳定信号连接及 Audio 场景 autoload。反向检查已在本轮迁移前的代码上检出149处结构问题并退出1。

新增类或场景之后先运行 `godot --headless --editor --path game --quit` 更新全局类和资源缓存。检查日志中无 `SCRIPT ERROR`、`Parse Error`、`Compile Error`，不能只看进程退出码。

## 场景迁移的属性与画面回归

UI探针默认比较 `tests/fixtures/ui_scene_sha256.json` 的40组摘要，覆盖19,152个完整属性叶值的本轮前后对照。可传 `SANGUO_UI_EXPECT` 指定基准，`SANGUO_UI_OUTPUT` 输出摘要；开窗时 `SANGUO_UI_SHOTS=/tmp/ui_shots` 保存标题/存档/选择与7种小游戏共10张截图。为逐像素比较，标题截图固定隐藏随机粒子并结束初始淡入；产品显示逻辑不变。

菜单探针默认比较 `tests/baseline/scene_menu_20261112.json`，覆盖六页/技能分类滚动/物品分类详情/装备槽及动作/队伍记事/存取档，以及五种商店分类、购买/出售数量、无钱提示与关闭信号。支持 `SANGUO_MENU_PROBE_EXPECT`、`SANGUO_MENU_PROBE_OUTPUT` 和开窗 `SANGUO_MENU_SHOT_DIR=/tmp/menu_shots`。输出存档再次放在隔离目录的 `menu_scene_probe` 子目录中。

地图行为探针新增 `SANGUO_MAP_OUTPUT=/tmp/map_signature.txt` 与 `SANGUO_MAP_EXPECT=res://tests/baseline/arch_map_20261112_before.txt`，避免默认输出改写仓库历史记录，并在签名不同时退出1。

场景迁移保真基准是**迁移前相同版本**。这些测试不等同于已经重新验收全部原作界面；原版布局/资源映射仍遵循 `AGENTS.md` 与逆向资料。粒子节点构造与 `restart()` 会消耗Godot全局随机数，因此关闭天气时不提前创建GPUParticles，才能保持原战斗初始位置和随机调用顺序。

战斗/地图呈现探针支持 `SANGUO_WORLD_EXPECT` 覆盖 `tests/baseline/scene_world_battle_20261112.json`，`SANGUO_WORLD_OUTPUT` 输出完整属性JSON；开窗 `SANGUO_WORLD_SHOT=/tmp/world.png` 保存弹窗画面。覆盖技能非空列表、指令、单位HUD/状态、头像队伍、结算字帧、浮字与开场，天气1→2→3→关闭→1和环境重配，原版对照共2,757个属性叶值相等。

## 一键完整回归

```bash
python3 tools/verify_scene_refactor.py
```

入口先做引擎导入与地图生成器幂等检查，再运行12个场景/主流程用例，共14项。每项使用独立临时存档、保存日志并检查明确的PASS/字段标记，同时把Godot日志中的脚本/运行错误判为失败。原版逻辑专项另输出逐项断言JSON，不覆盖重构前基线。退出期ObjectDB警告单独列出，不会被隐藏。支持 `--godot /path/to/Godot`、`--output-dir /tmp/scene_logs`、`--jobs 4`；`--only architecture ui menu` 可选择复查范围。

当前累计22个场景/主流程用例，加导入/地图生成器共24项。新增接近专项固定101组原版入口和整数移动内核预期，输出`map_pickup_approach.json`；直接运行场景时可用`SANGUO_PICKUP_APPROACH_CASE=6:921:2007`检查单组。专项PASS表示分类、发放和停步符合已核实预期，不表示50件物品从所有入口都能单击获得。场景6 P0探针固定开场落点、隐藏物品交互范围和南门候选入口的脚底碰撞及AStar可达性；新增全地图门落点探针覆盖原版395条有效传送记录，结果需结合剧情门状态逐项审阅。

## 2026-11-12 A03 奖励基线更新

当前发行样本43B7FC确认JP池逐个存活者完整发放，原基线把32均分为10。核对后仅更新两个battle基线中的STATE哈希及RESULT_TEXT的JP10→32，45个回合快照、RNG、战报、奖励原始池和最终战场单位全部相同；完整重跑14/14通过。证据与36条新增奖励断言说明见[原版奖励台账](../docs/evidence/original_tks_a03_rewards.md)。
