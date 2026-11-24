# 测试 / 验收脚本

全部用真实工程与 autoload，不 mock。行为检查可无头运行；截图检查使用真实窗口。运行前从进程环境传入独立 `SANGUO_SAVE_ROOT=/tmp/...`，不要使用玩家的默认存档目录。

| 入口 | 作用 | 命令 |
|---|---|---|
| `scene_architecture_check.tscn` | 全脚本编译、Node 构造守卫、全部场景实例化、Main 静态树/层序/信号/Audio结构 | 见下文 |
| `ui_scene_probe.tscn` | 40组属性/行为摘要：标题、对话、命名、浮字、片头、结局及七种小游戏 | `SANGUO_SAVE_ROOT=/tmp/ui_saves godot --headless --path game tests/ui_scene_probe.tscn` |
| `menu_equip_hit_probe.tscn` | BUG-077：装备页属性面板 `(556,250)` 不穿透；Canvas 路由 + 列表 hover/点击、四槽、滚动、右键说明共26项 | `SANGUO_SAVE_ROOT=/tmp/menu_equip_saves godot --headless --path game tests/menu_equip_hit_probe.tscn` |
| `menu_scene_probe.tscn` | 35组菜单/交易语义，选填41张真实截图 | `SANGUO_SAVE_ROOT=/tmp/menu_saves godot --headless --path game tests/menu_scene_probe.tscn` |
| `world_battle_scene_probe.tscn` | 战斗呈现与天气/环境逐属性摘要 | 见场景回归说明 |
| `map_scenes_check.tscn` | 206 张地图场景 ↔ 原版数据一致性（实体、坐标、尺寸、脚本/传送目标） | `godot --headless --path game tests/map_scenes_check.tscn` |
| `map_behavior_probe.tscn` | 对 12 个场景采样碰撞/深度/传送/寻路签名，用于**改动前后 diff** | 同上，看 `tests/baseline/` |
| `map_pickup_approach_probe.tscn` | 原版50件隐藏物品、101组传送落点，逐tick真实点击发放与停步；内核固定140组方向、24组Bresenham路径、312组碰撞侧移断言；33组距离外另查Godot AStar可达性 | `python3 tools/verify_scene_refactor.py --only map_pickup_approach` |
| `map6_p0_reachability_probe.tscn` | 场景6开场落点到隐藏物品交互范围及南门入口的脚底碰撞/AStar可达性 | `python3 tools/verify_scene_refactor.py --only map6_p0_reachability` |
| `map_portal_landing_probe.tscn` | 遍历原版全部传送落点，在目标地图检查玩家脚底碰撞并输出具体异常门记录 | `python3 tools/verify_scene_refactor.py --only map_portal_landing` |
| `map_portal_click_probe.tscn` | BUG-083：真实 Main 点击传送门后逐拍走入门框并触发场景切换 | `SANGUO_SAVE_ROOT=/tmp/portal_click_saves godot --headless --path game tests/map_portal_click_probe.tscn` |
| `map_portal_edge_probe.tscn` | 对 #492/#1074/#4339 做真实 MapScene 首帧、无输入稳定性和逐方向脱离核对 | `godot --headless --path game tests/map_portal_edge_probe.tscn` |
| `obs012_portal_depth_probe.tscn` | OBS-012：真实南阳城门玩家盒、L2深度与门条件核对 | `SANGUO_SAVE_ROOT=/tmp/obs012_saves godot --headless --path game tests/obs012_portal_depth_probe.tscn` |
| `story_pilot_input_validation_probe.tscn` | BUG-015/095，点击、鼠标移动、场景前置条件的非法类型结构化错误回执，以及传送门实际封锁状态快照，共18项 | `SANGUO_SAVE_ROOT=/tmp/story_pilot_input_saves godot --headless --path game tests/story_pilot_input_validation_probe.tscn` |
| `opening_caption_layout_probe.tscn` | BUG-001：开场三幕字幕在 640x480 逻辑视口内完整可见 | `SANGUO_SAVE_ROOT=/tmp/opening_caption_saves godot --headless --path game tests/opening_caption_layout_probe.tscn` |
| `runtime_pickup_approach_visual_probe.tscn` | 真实Main从原版入口远处点击#921/#903，保存四张截图和背包/停步字段 | `SANGUO_SAVE_ROOT=/tmp/map_saves SANGUO_PICKUP_APPROACH_SHOTS=/tmp/pickup_shots godot --path game tests/runtime_pickup_approach_visual_probe.tscn` |
| `battle_behavior_probe.tscn` | 固定双随机种子，采样真实战斗逐回合单位/RNG、奖励、状态和战报 | 见下文，支持 `player` / `ai` |
| `play_harness.tscn` | 像玩家一样跑 `SANGUO_PLAY` 步骤（寻路 + 传送 + 拾取 + 存档） | 改 `play_spec.txt` / `start_scene.txt` 后跑 |
| `original_logic_probe.tscn` | 原版文本/字段、奖励、装备派生、技能/物品事务与飞虹六式，当前822条断言 | `python3 tools/verify_scene_refactor.py --only original_logic` |
| `script_pc_probe.tscn` | 原版Else头WORD布局、旧JSON游标兼容与native转换、等待/分支续播、busy/wait/tick、DefUnit、TalkA/TalkB双池与确认等待、MenuTalk嵌套刷新、End返回；共享时钟、同步WaitWalk绘制、普通遍历续接、无效/未知opcode退出、TheEnd UI等待与Nop/SetWait出让，无头1173项，仍由AST执行 | `SANGUO_SAVE_ROOT=/tmp/script_pc_saves godot --headless --path game tests/script_pc_probe.tscn` |
| `dynamic_gate_script_probe.tscn` | 真实 `Main.tscn` 执行 #822 开门/关门脚本、跨场景门线和 AStar revision | `SANGUO_SAVE_ROOT=/tmp/gate_saves godot --headless --path game tests/dynamic_gate_script_probe.tscn` |
| `story_memory_probe.tscn` | 从隔离槽1加载真实Main，采样光标/门线/多轮切图耗时、内存和缓存释放；不保存剧情 | 先复制检查点到独立存档目录，命令见`docs/runs/story_map_performance_20261118/evidence.md` |
| `setnowdef_stage_probe.tscn` | 真实 `Main.tscn` 核验 #1431/#1694/#1704 的 `SetNowDef(-2,1,0)` 阶段回退、PC/DefUnit 清理、下一拍不重启与重挂载持久化 | `SANGUO_SAVE_ROOT=/tmp/setnowdef_saves godot --headless --path game tests/setnowdef_stage_probe.tscn` |
| `end_mode_semantics_probe.tscn` | 原版 `End(-1/-4)` 的 16 位无符号编码、ScriptVM 解码，以及 #21/#34/#43 的 A/C 阶段边界 | `SANGUO_SAVE_ROOT=/tmp/end_mode_saves godot --headless --path game tests/end_mode_semantics_probe.tscn` |
| `story_gate_1026_probe.tscn` | 真实 Main 执行 #1033 劫狱 A 链，核验 TalkB 确认、走位、SetBlock、显隐、旗标和重挂载 | `SANGUO_SAVE_ROOT=/tmp/gate1026_saves godot --headless --path game tests/story_gate_1026_probe.tscn` |
| `story_gate_888_probe.tscn` | 真实 Main 执行 #888 八阵图开门链，核验 MiniGame、TalkB、门线和显隐重挂载 | `SANGUO_SAVE_ROOT=/tmp/gate888_saves godot --headless --path game tests/story_gate_888_probe.tscn` |
| `story_gate_75_opening_probe.tscn` | 场景75正常开场，核验 #481 原始文本、style1 尺寸/尾巴、pool0 寿命和 #484→#483 接管；窗口截图可设 `SANGUO_OPENING_SHOT=/tmp/opening75.png` | `SANGUO_SAVE_ROOT=/tmp/opening75_saves godot --headless --path game tests/story_gate_75_opening_probe.tscn` |
| `story_gate_2429_probe.tscn` | 真实 Main 执行 #2429 动态门阶段脚本与跨场景传送链 | `SANGUO_SAVE_ROOT=/tmp/gate2429_saves godot --headless --path game tests/story_gate_2429_probe.tscn` |
| `main_setwait_save_load_probe.tscn` | 真实 Main 在 SetWait 中保存，JSON/native-only 读档后按 saved PC 续播 | `SANGUO_SCENE=6 SANGUO_SAVE_ROOT=/tmp/setwait_saves godot --headless --path game tests/main_setwait_save_load_probe.tscn` |
| `main_save_load_probe.tscn` | 真实 Main 菜单保存、JSON/native-only 读档和地图重挂载 | `SANGUO_SCENE=6 SANGUO_SAVE_ROOT=/tmp/main_save_saves godot --headless --path game tests/main_save_load_probe.tscn` |
| `main_disabled_entity_save_load_probe.tscn` | 禁用实体期间冻结 wait/tick/PC，跨 JSON/native-only 存档恢复后启用并续播 | `SANGUO_SAVE_ROOT=/tmp/disabled_save_saves godot --headless --path game tests/main_disabled_entity_save_load_probe.tscn` |
| `main_redraw_probe.tscn` | 真实Main运行原版两段Enable/Redraw片段，Ani550/549的35帧、期间PC及每轮计数，无头34项、窗口截图另2项 | `python3 tools/verify_scene_refactor.py --only main_redraw`；窗口可设`SANGUO_REDRAW_SHOT=/absolute/prefix` |
| `main_modal_clock_probe.tscn` | GameMenu打开时共享时钟推进、实体脚本停拍、关闭后恢复；14项 | `python3 tools/verify_scene_refactor.py --only main_modal_clock` |
| `main_shop_modal_clock_probe.tscn` | 真实 Main 的 ShopUI 模态期间共享时钟推进、实体脚本停拍、关闭后恢复；12项 | `python3 tools/verify_scene_refactor.py --only main_shop_modal_clock` |
| `main_waitwalk_probe.tscn` | 真实Main场景6、原版DEFINE65601536的#2004行走片段；真实地形、动画、busy/PC及后续SetPos，无头20项、窗口21项 | `python3 tools/verify_scene_refactor.py --only main_waitwalk`；窗口可设`SANGUO_WAITWALK_SHOT=/absolute/file.png` |
| `main_world_travel_probe.tscn` | 山川图8073原始场景门控、四选项与取消/存档、实际挂载四张目标图，52项；窗口截图另1项 | `python3 tools/verify_scene_refactor.py --only main_world_travel` |
| `runtime_animation_visual_probe.tscn` | 真实窗口检查运行时角色动画帧、偏移和播放状态 | `godot --path game tests/runtime_animation_visual_probe.tscn` |
| `entity_tick_probe.tscn` | 普通/Redraw两路共享wait/tick、Ani/移动冻结、转向相位与零预算边界 | `godot --headless --path game tests/entity_tick_probe.tscn` |
| `runtime_occlusion_visual_probe.tscn` | 真实窗口检查运行时遮挡材质与层序 | `godot --path game tests/runtime_occlusion_visual_probe.tscn` |
| `entity_animation_probe.tscn` | 角色/Ani/JVG 帧序列、方向组和偏移断言 | `godot --headless --path game tests/entity_animation_probe.tscn` |
| `tkact_action_probe.tscn` | TKAct帧/绑定、定身术四条WarPC链路与四方向本体、数组隔离及真实Main施法，64项；窗口截图另4项 | `python3 tools/verify_scene_refactor.py --only tkact_action`；窗口可设`SANGUO_TKACT_SHOT=/absolute/prefix` |
| `battle_navigation_probe.tscn` | 全地图战斗入口导航与落点签名 | `python3 tools/verify_scene_refactor.py --only battle_navigation` |
| `battle_turn_camera_probe.tscn` | BUG-079：真实 `Main.tscn` + 真实 `_battle_loop()`，`_debug_autoplay` 只替代玩家点击（不改分支），逐回合断言镜头等于「行动者格 − 半视口」经边界 clamp 的值，覆盖连续玩家/AI 行动者切换；开窗时另存玩家/AI 回合截图 | `godot --headless --path game tests/battle_turn_camera_probe.tscn`（默认隔离到 `/tmp/battle_turn_camera_saves`；也可传 `SANGUO_SAVE_ROOT`、开窗用 `SANGUO_CAMERA_SHOT_DIR`） |
| `battle_viewport_interaction_probe.tscn` | 真实 Main 核验 640×480 战场裁剪、1024 格鼠标逆投影、菜单态滚屏门控与四边镜头滚动、单位悬停、空目标攻击范围、施法精灵叠层、指令字块列中心与地图指针隔离 | `SANGUO_SAVE_ROOT=/tmp/battle_viewport_saves godot --headless --path game tests/battle_viewport_interaction_probe.tscn` |
| `map_collision_probe.tscn` | 全图脚底碰撞、四边采样和方向滑动断言 | `python3 tools/verify_scene_refactor.py --only map_collision` |
| `map_entity_render_probe.tscn` | 206 张地图实体节点和可见性渲染摘要 | `python3 tools/verify_scene_refactor.py --only map_entity_render` |
| `map_gate_probe.tscn` | 路径线动态门封锁、解锁与 AStar 缓存 | `python3 tools/verify_scene_refactor.py --only map_gate` |
| `map_interaction_probe.tscn` | 拾取、交互距离和隐藏物品行为 | `python3 tools/verify_scene_refactor.py --only map_interaction` |
| `map_occlusion_probe.tscn` | 全图遮挡层序和露出点签名 | `python3 tools/verify_scene_refactor.py --only map_occlusion` |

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
SANGUO_PROBE_EXPECT=res://tests/baseline/original_queue_battle_player_20261114.txt \
godot --headless --path game tests/battle_behavior_probe.tscn
```

AI 用例把 `SANGUO_PROBE_MODE` 改为 `ai`，期望文件改为
`res://tests/baseline/original_queue_battle_ai_20261114.txt`。不传 `SANGUO_PROBE_EXPECT` 时只采样，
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

入口先做引擎导入、地图生成器幂等、原版 `DEFCMD.LST` 与 ScriptVM 命令 WORD 长度核对，再运行35个场景/主流程用例，共38项。每项使用独立临时存档、保存日志并检查明确的PASS/字段标记，同时把Godot日志中的脚本/运行错误判为失败。原版逻辑专项另输出逐项断言JSON，不覆盖重构前基线。退出期ObjectDB警告单独列出，不会被隐藏。支持 `--godot /path/to/Godot`、`--output-dir /tmp/scene_logs`、`--jobs 4`；`--only architecture ui menu` 可选择复查范围。

当前32个场景/主流程用例，加引擎导入、地图生成器和命令 WORD 长度校验共35项；2026-11-13 全套回归 35/35 通过。部分真实 Main/战斗探针仍有退出期 ObjectDB warning，详见运行时日志，不予隐藏。新增接近专项固定101组原版入口和整数移动内核预期，输出`map_pickup_approach.json`；直接运行场景时可用`SANGUO_PICKUP_APPROACH_CASE=6:921:2007`检查单组。专项PASS表示分类、发放和停步符合已核实预期，不表示50件物品从所有入口都能单击获得。场景6 P0探针固定开场落点、隐藏物品交互范围和南门候选入口的脚底碰撞及AStar可达性；新增全地图门落点探针覆盖原版395条有效传送记录，结果需结合剧情门状态逐项审阅。

## 2026-11-12 A03 奖励基线更新

当前发行样本43B7FC确认JP池逐个存活者完整发放，原基线把32均分为10。核对后仅更新两个battle基线中的STATE哈希及RESULT_TEXT的JP10→32，45个回合快照、RNG、战报、奖励原始池和最终战场单位全部相同；完整重跑14/14通过。证据与36条新增奖励断言说明见[原版奖励台账](../docs/evidence/original_tks_a03_rewards.md)。

## 2026-11-13 音频与存档退出复验

`python3 tools/verify_scene_refactor.py --output-dir /tmp/sanguo_full_audio_lifecycle_20261113`
为33/35：两个战斗签名与旧基线不符，其余检查通过，全部检查无退出告警。
`main_save_load_probe` 在菜单操作间等待实际帧，读取重挂载后的地图并在读档前保存旧场景编号；
`setnowdef_stage_probe` 等待音频关闭。此结果仅覆盖这批回归的退出路径。
# 2026-11-14 A23 回归补充

`/tmp/sanguo_a23_final_20261114` 完整回归33/35；`original_logic` 265条通过，`world_battle` 使用固定敌槽输入后原有22组、2757项属性通过。`battle_player` 和 `battle_ai` 的旧签名仍不一致，未更新基线；不能将此结果视为完整战斗行为通过。

## 2026-11-14 R06 / B04 / A21 补充

新增山川图用例后共36项。`/tmp/sanguo_r06_b04_full_20261114`为33/36：
两场旧战斗签名及转换器Node构造守卫失败；后者改为实例化现有场景后，
`/tmp/sanguo_r06_else_native_v2_20261114`补验5/5，SCRIPT_PC 178项通过。
original_logic 822项、山川图无头52项通过；窗口53项与四张目标地图挂载通过，
截图见`docs/evidence/runtime_review/a21_travel_20261114.png`。两场战斗基线仍待独立审查。

## 2026-11-14 整数队列基准与A02/R06

两种战斗模式各重复三次逐字相同；每种模式的34项队列独立复算与4个击杀奖励
逐事件复算均通过，采用新日期基准并保留旧文件。完整回归中的两种战斗用例会
自动输出trace并运行这两个复算器。审查范围和未覆盖行为见
`docs/evidence/runtime_review/battle_baseline_review_20261114.md`。
A02最终无头4/4、窗口68项及四张截图检查通过；Redraw专项9/9，
SCRIPT_PC增至208项。全套当前37项，以上专项不替代完整结果。

后续完整批次`/tmp/sanguo_a02_redraw_full_20261114`为37/37，包含每种战斗模式各
34项队列和4次击杀奖励的独立复算。进一步从绘制后启动Redraw并用非让帧命令Fix
检查返回边界，修复前n=-1/0/1有三项窗口失败；修复后无头212项、窗口216项通过。
原版共享时钟、嵌套实体调度和原始字节码完整执行仍保持待核。

专用脚本门控续修后SCRIPT_PC无头238项、窗口242项；新增真实Main原版
Enable/Redraw用例，无头34项、窗口36项及两张截图通过，
`/tmp/sanguo_redraw_main_target_20261114`专项10/10。验证器现共38项。

最终完整回归`/tmp/sanguo_redraw_dispatch_full_20261114`为38/38，无退出告警；
两场战斗的队列/奖励独立复算均通过。当前日志与窗口截图副本见
`docs/evidence/runtime_review/r06_redraw_frame_20261114/`。

## 2026-11-14 R06共享实体拍与返回

完整批次`tools/research/workspaces/original_tks/validation/r06_shared_tick_end_full_v1_20261114/`
为39/39，无退出告警，战斗队列/奖励独立复算通过。新增`entity_tick_probe`70项；
SCRIPT_PC无头578项、窗口582项，覆盖正负End、非法End、直接执行/SetWait续播、
普通/Redraw两路的后续实体wait门控。Nop与SetWait须由实体调度同步恢复，
无真实地图的fixture需显式派发实体拍，不能只等待渲染帧。

真实Main的SetWait存档扩展至slot5/6负wait=-3与Ani帧3冻结，共46项；
禁用存档扩展至slot9/10无A链、d44=1、PC7续播，共76项。两者均覆盖JSON/native-only。
八阵图先执行#474原版前置，再执行#1981 B链；3301项并断言前置期间没有意外切图。

窗口动画在启用真实玩家后从L2筛选可走区域，共24图：
八方向行走/停步16图、锁输入脚本行走三拍及转向4图、战斗动作4图。
最终日志为`r06_animation_diagnostics_v2_20261114/animation_window_visible.log`，
截图和`frames.txt`在同批`animation_shots/`，contact sheet与原图已检查。
详细原版地址和失败批次见
`docs/evidence/runtime_review/r06_shared_tick_context_20261114.md`。

## 2026-11-14 R06共享时间戳与同步返回

最新已完成全量`r06_interpreter_exits_full_v2_20261114/`为40/40，无退出告警；
两场战斗队列与奖励独立复算通过。实体拍85项覆盖共享4E7CD0的59/60ms、
跨地图、DWORD回绕、卡顿不补跑及真实`_process()`门控。
脚本无头1095项、窗口1102项覆盖WaitWalk空闲/移动/禁用及错误目标、
首轮不写时间戳、后续共享拍、绘制/PC、中止清理，以及普通遍历等待同步命令
结束/出让后按返回码续接。另检查同步命令后的Nop/SetWait不会提前执行；
六类变量/检查操作的索引边界与TheEnd负返回/PC保留也有正反边界矩阵。
后续专项`r06_unknown_opcode_ending_v1_20261114/`扩展到SCRIPT_PC 1144项，
覆盖未知命令/条件负返回、TheEnd等待UI关闭期间及关闭后的PC/savedPC和派发信号；
4项选中场景通过。该轮完整与窗口回归尚待执行。
修复前13项WaitWalk失败和12项遍历续接失败分别保留。

真实Main的`main_waitwalk_probe`无头20项、窗口21项，
使用场景6原版地形及#2004，执行DEFINE65601536的SetWalk/WaitWalk/SetPos片段；
窗口观察8个位置、6个动画帧，PC590保持至WaitWalk返回，SetPos后PC598。
截图`r06_main_waitwalk_v1_20261114/waitwalk_2004_window.png`已检查。
所有批次均在`tools/research/workspaces/original_tks/validation/`；
修复前无效WaitWalk 37项、参数守卫157项错误分别保留；
修复后R06敏感回归11/11、完整40/40通过。
详见`docs/evidence/runtime_review/r06_shared_clock_waitwalk_20261114.md`。

## 2026-11-24 结局图文回归

`main_ending_probe` 经真实Main依次执行结局1、2、0，
覆盖8张图、22句原文、NAME展开、左键逐句推进、
右键与Enter/小键盘Enter/Space/Escape保持，以及返回标题和指针复位。
开窗设置 `SANGUO_MAIN_ENDING_SHOT` 后保存8张逐页截图，
并检查台词区域的实际绘制像素。窗口260项通过。
原版地址、修前失败及最终全量日志见
`docs/runs/bug094_ending_20261124/evidence.md`。
