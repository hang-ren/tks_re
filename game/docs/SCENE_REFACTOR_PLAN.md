# 全工程场景化重构计划与验收表

建立：2026-11-12。范围是 `game/` 全部运行时节点结构，`source/` 是只读原作依据。
本次基线：`/tmp/sanguo_scene_baseline_20261112`；原工作区状态：`/tmp/sanguo_scene_initial_status.txt`。
默认存档只读备份：`/tmp/sanguo_scene_user_saves_backup_20261112`。全部验收从进程启动传入独立 `SANGUO_SAVE_ROOT`。

## 架构决策

采用按功能共址的 Godot 场景组合：每个可独立显示/运行的系统有入口 `.tscn`，其固定节点、布局、样式、组件和稳定信号连接由场景持有；`.gd` 只负责输入、状态、数据绑定和流程编排。动态数量的单位、选项、物品、文字、卡牌和粒子使用有语义的子场景模板。父级通过公开方法向下传数据，子级通过信号向上传递用户意图。

纯原作数据视图、字节编解码、公式、AI 决策和存档事务不需要 Node 生命周期，继续使用 RefCounted/Resource。不能为了消除 `.new()` 把纯计算变成节点。原版位图字体、地格和小游戏画布可以在明确的场景节点中 `_draw`；不改变字模度量、绘制顺序和坐标。

目录保留现有功能边界，避免没有业务收益的批量移动和破坏资源 UID：

```text
app/main/Main.tscn             # 唯一游戏组合根，静态持有地图宿主、UI、调试驱动
  MapHost                     # 动态挂载 206 个地图 PackedScene
  GameCursor                  # 独立最高 CanvasLayer，暂停时继续更新
  UILayer                     # layer=10，以下顺序为实际绘制顺序
    Dialogue / FloatText / GameMenu / ShopUI / Battle
    Minigame / Opening / Title / Fader / Ending
  Diagnostics                 # MainDiagnostics.tscn：环境驱动/调度，显式依赖与向上信号
    DataChecks                # MainDataChecks.tscn：数据/存档自检与固定RewardVM
    PlayScript / FrameSequence / SequenceProbe
features/ui/*.tscn + *.gd          # 各界面入口
features/ui/menu/                 # 菜单固定页和页面逻辑
features/ui/shop/                 # 商店动态行和分类按钮
features/ui/minigames/            # 独立小游戏体与棋子/骰子等模板
features/battle/*.tscn + *.gd      # 战斗呈现组件及动态模板；规则/AI/奖励是纯领域对象
features/world/map/MapScene.tscn         # 地图基场景，固定天气/环境/帧服务/世界/相机
features/world/map/scenes/map_NNN.tscn   # 原数据生成的 206 个继承地图
features/world/map/entity/MapEntity.tscn # 实体 + Animator / Sprite / Shadow / Glint
features/story/script_runtime/ScriptVM.tscn      # 原脚本执行会话，有 Node 生命周期
core/audio/Audio.tscn       # 固定 BGM/SFX 播放器
core/data/、core/state/         # 纯数据查询和角色规则
```

Autoload 只保留跨场景共享的资源访问、原始数据库、持久游戏状态、存档编解码与音频。界面和地图不是全局单例。地图资源继续由原版表驱动，不将运行时 flags/造型烘焙成第二份真相。

## 全工程审查

已审查 `src/` 中全部 `.gd` 的构造、继承与场景入口。初始构造清单：`/tmp/sanguo_scene_audit_new.txt`。

| 范围 | 初始问题 | 迁移策略 |
|---|---|---|
| Main | 组合根仅空壳，所有顶层 UI 与调试节点由代码 new | 完整静态节点树，typed onready，稳定信号落入场景 |
| GameMenu / ShopUI | Canvas、商店固定树和动态行在代码构造；菜单绘制与动作混杂 | 独立场景、菜单页组件、状态/查询边界、动态条目模板 |
| 通用 UI | 标题、对话、片头、结局、遮幕、鼠标、浮字都运行时拼节点 | 入口场景固定树；选项/存档行/浮字/片头元素模板 |
| 小游戏 | 一个脚本构建所有游戏体与通用节点 | 固定 shell + 各游戏体独立场景 + 专用重复组件 |
| Battle | 已有场景仍含 popup、HUD、指令按钮、标题字帧动态构造 | 完整呈现场景、单位HUD、队伍槽、选项、字帧模板 |
| Map | 天气与环境层、粒子、Animator、ScriptVM 运行时创建 | 固定组件场景、实体 Animator 节点、VM 会话场景 |
| Audio | autoload gd 内 new 两个播放器 | 场景 autoload，Polyphonic 作为场景资源 |
| Assets / GameData / GameState / Codec / data / state | 跨场景服务、数据/规则类 | 已审查；合理保留数据对象，禁止构造呈现树 |

## 逐项计划

状态只能在实现并验证后改为完成；行为验证和原作保真验收分别记录。

| ID | 任务 | 状态 | 验收证据 |
|---|---|---|---|
| A0 | 全量构造审查、完整代码基线、存档备份、架构与计划表 | 完成 | 本文及上述 `/tmp` 快照 |
| A1 | Main 静态组合根、稳定连接与强类型节点引用 | 完成 | 主组合根6条UI信号+3条诊断向上信号，结构守卫通过 |
| A2 | Main 调试节点与 PlayScript 场景结构 | 完成 | 5组逐帧offset零差异、播放offset一致；真实play 8步failures=0 |
| A3 | Audio 场景 autoload | 完成 | Audio.tscn autoload，SFX Polyphonic=32/BGM固定节点；菜单33组回归通过 |
| A4 | MainDiagnostics 场景组件、MainDataChecks 数据验收节点、PlayScript 显式依赖；迁移 `_parse_debug_env/_debug_boot_requested`、开局调试覆盖、`_parse_*_plan`、`_run_seq_check/_run_walk_check/_tick_walk_check/_log_hero_cha/_debug_run_define/_run_dress_check/_debug_show_dialog`、自检 `_run_item_check/_run_equip_verify/_run_text_check/_run_grant_check/_run_selfcheck/_check_mail_reward/_collect_commands/_run_save_codec_check/_print_diff`、调试 `_process/_wall_delta/_tick_play_script/_update_cursor_debug/_start_debug_battle/_start_debug_minigame/_print_trace/_capture_screenshot/_debug_controllable/_update_press_plan/_update_key_plan`；保留 Main 公开字段兼容与生产计时 | 完成 | Main 266行且仅3项验收入口转发；play 8步0失败；seq 6行/数据自检57行与旧主域精确一致；读档后菜单快照相同；双模式战斗签名字节等于现有基准；详见 `/tmp/sanguo_diag_*.log` |
| U1 | GameMenu 场景、六个页面组件、状态/数据边界 | 完成 | 33组菜单/交易签名一致；37张新旧截图像素diff=0 |
| U2 | ShopUI 固定场景、商品行与分类模板 | 完成 | 分类/数量/买卖/无钱/关闭全部通过；固定按钮高度已对齐 |
| U3 | TitleScreen / DialogueBox / Fader / GameCursor | 完成 | 40组UI属性/行为中的对话/选项/命名/标题/遮幕/鼠标全部相等 |
| U4 | OpeningCutscene / EndingScreen | 完成 | 片头council/跳过finished、结局贴图/closed事件相等 |
| U5 | FloatText 队列与条目场景 | 完成 | 浮字位置/颜色/闪烁/帧计时/过期与基线相等 |
| U6 | MinigameUI shell、全部小游戏场景与专用模板 | 完成 | 七个游戏体独立场景+根控制器，初始化/关键输入/胜利/关闭与基线一致 |
| B1 | Battle 固定背景/选择弹窗/开场、选项模板 | 完成 | 双模式原51行签名逐行一致；技能非空列表/滚动重置与交互通过 |
| B2 | 单位HUD / 状态图标 / 队伍槽 / 指令按钮 / 结算字帧 | 完成 | 22组/2757属性基线一致，1600×1200截图逐像素diff=0 |
| M1 | Map 天气/环境组件场景 | 完成 | 天气1/2/3/关闭/重开、环境重配逐属性0差异；地图13行签名相等 |
| M2 | EntityAnimator 场景节点、ScriptVM 会话场景 | 完成 | 206场景3089实体一致、生成器stale=0；拾取/传送/存档8步通过 |
| Q1 | 全脚本 Node 构造守卫、全部场景加载/实例化与生命周期检查 | 完成 | 全67脚本编译，267场景/18571节点实例化；Node.new=0；27处数据/资源构造合法；旧代码149项反向失败 |
| Q2 | 双模式战斗、地图、拾取/传送/存档、真实 sav 字节回归 | 完成 | 统一13/13通过；地图13行、双战斗各51行一致；play8步0失败；sav A/B/C diff0；默认19存档文件哈希未变 |
| Q3 | 所有界面真实运行截图与布局属性比对 | 完成 | 53张新旧真实窗口截图逐像素一致；UI19152/战斗地图2757属性一致；独立动画探针位置/帧/offset一致 |
| Q4 | 回写 ARCH_REVIEW、测试说明与最终验收结果 | 完成 | ARCH_REVIEW §12、tests/README、一键回归脚本及scene_regression_20261112.md已同步 |

## 必须保持的行为

- Main 原 UI 最终顺序不变；Fader 覆盖普通 UI，Ending 覆盖结局白幕；Cursor 始终最高层。
- 原版战斗菜单 `sub_452658(434,129,136,28*n)`、`WarPC[525] → TKKon → TKAct` 动作映射、`lm.gxp` 结算背景不变。
- 地图生成器幂等、206 场景/3089 实体、原始碰撞与遮挡数据不变。
- 协程、随机数调用顺序、奖励、背包、成长和存档字节不变。
- 测试使用真实 Main 与 autoload，日志必须检查编译/运行错误；退出码 0 本身不是通过证据。

## 完成条件

1. 全部固定运行时节点由 `.tscn` 表达，动态 Node 来自语义子场景，`src/` 无 Node 子类 `.new()` 或 `load(gd).new()`。
2. 所有脚本编译、场景资源和关键场景 ready 生命周期通过；结构守卫能拒绝再次在脚本拼固定树。
3. 地图/战斗确定性签名与基线相同；拾取、走路、传送、存档和真实 sav 字段/字节回归通过。
4. 所有界面入口实际运行并对照本轮结构迁移前的属性/截图，布局和交互保持。
5. 本表逐项完成并附证据。保留现存退出期 ObjectDB 警告的客观记录，不宣称所有警告消失。

## 最终结果

2026-11-12 全表完成。`python3 tools/verify_scene_refactor.py --output-dir /tmp/sanguo_scene_final_regression_20261112`：13/13通过。产品脚本中的Node构造归零；可选天气以完整PackedScene惰性挂载，保留关闭天气时的原随机调用顺序。

本表“全部完成”指本次全工程场景结构迁移及行为等价验收完成；没有把既有原版技能/物品UI全面保真核验或纯规则模型改写混入该结论。退出期已有ObjectDB警告仍客观记录在最终回归报告；新UI/菜单/呈现探针用音频收尾避免宿主提前quit噪音。
