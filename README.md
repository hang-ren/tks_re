# 三国群侠传 · 重制版

一个基于 Godot 4.7 的《三国群侠传》（2002）重制项目。项目以原版游戏的数据结构、地图、角色、动画、战斗记录和脚本语义为依据，在现代 Godot 运行时中重建地图探索、角色交互、战斗、菜单、存档和剧情流程。

> 当前项目定位是可运行的单机重制工程。原版资源、逆向数据和复刻代码分别保存在 `extracted/` 与 `game/` 中。

## 项目背景

《三国群侠传》是一款以三国时代为背景的角色扮演游戏。复刻项目保留原作的地图探索、角色对话、传送门、随机遇敌、回合制战斗、技能成长、装备、物品、小游戏和剧情脚本结构，并将原版运行逻辑转译为 Godot 场景、节点和 GDScript。

项目重点包括以下内容。

- 使用原版 TKMat、TKD、TKT、TKS、JVG、GXP 和 GRP 数据进行运行时重建。
- 保持原版地图实体、碰撞盒、传送门、角色造型块、Ani 动画块和脚本 DEFINE 的数据关联。
- 通过 Godot 场景和自动化探针验证地图、动画、战斗、存档、输入和 UI 几何。
- 对地图背景进行高清化处理，同时继续保留原始尺寸地图作为数据和视觉对照。

## 技术栈

- Godot 4.7.x
- GDScript
- 2D CanvasItem、AnimatedSprite2D、CanvasLayer、Control 和 Camera2D
- Godot Compatibility 渲染器
- Godot 原生场景 `.tscn` 和资源系统
- JSON、二进制资源和原版数据解析
- Godot headless 测试场景
- Python、Pillow 和 FFmpeg 用于说明用截图与 GIF 的离线制作

项目配置的逻辑视口为 `640×480`，窗口默认按 4:3 比例放大显示。

## 运行项目

在仓库根目录执行：

```bash
godot --path game
```

如果本机 Godot 不在 `PATH`，使用实际可执行文件路径：

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path game
```

游戏主场景为 `game/app/main/Main.tscn`。正常启动后进入标题界面，选择“开始游戏”即可进入初始地图开始游玩。

## 已实现功能

### 探索与地图

- 地图场景加载、背景图、L1/L2 遮挡层和地图深度排序。
- 角色移动、点击寻路、方向朝向和行走动画。
- 地图实体、交互盒、阻挡盒、事件区、遭遇区和传送门。
- 传送门目标场景、落点方向、场景名提示和提示框边界钳制。
- 场景切换淡入淡出、地图 BGM 和玩家状态保存。
- 原版地图背景与高清化地图背景并存。

### 天气与战斗环境

- `WeatherClock` 管理当前时辰和天气时间轴，地图左下角只显示当前天气图标与当前时辰。
- 地图户外场景与战场共用 `WeatherStage`，支持烈阳、暴雨、风云、天阴、皓月和雷霆六种天气。
- 天气范围由 `scene_weather_scope.json` 明确控制，室内场景和无天气过场不会挂载天气舞台。
- 战斗通过全局天气读取元素伤害、命中、治疗和移动范围修正，地图天气与战斗天气保持同步。
- 暴雨和雷霆使用独立的 GPU 雨粒子层，远景雨幕、天气图标和时辰显示均纳入图形验收。

### 角色、动画与隐藏物品

- Cha.JVG 多方向角色动画。
- Ani.JVG 特效动画和逐帧偏移。
- 角色阴影、前景/背景层和 L1 遮挡。
- 原版 `type=110` 拾取物高光。
- 左慈住所、于吉住所等场景中由脚本 DEFINE 产生的隐藏物品高光。
- 拾取后实体和高光同步关闭。
- 地图悬停时的门光标和场景名提示。

### 剧情、交互与存档

- NPC 对话、黑屏对白、选择框和对白气泡。
- DEFINE 脚本驱动的移动、等待、对话、启用/禁用实体、物品奖励、旗标和场景跳转。
- 新游戏、读档、保存、菜单返回和场景状态恢复。
- 剧情试运行、请求/响应驱动的 StoryPilot 和运行时截图探针。

### 战斗与成长

- 回合制战斗场景、棋盘地格、角色站位和行动顺序。
- 战斗指令菜单、技能、物品、装备和防御操作。
- 技能消耗、伤害、治疗、状态、反射、连击和范围判定。
- 任意战斗会在可通行且未占用的地格中独立随机生成陷阱格和宝物格，两类格子的随机密度分别为 `0%–30%`，并且不会占用同一格。
- 陷阱格支持伤害、诅咒、燃烧和中毒效果，宝物格支持物品奖励或集中、刚体、云身等增益；同一格只结算一种效果。
- 同一个单位在单场战斗中最多触发 3 次陷阱和 3 次宝物，两类触发次数独立计算；固定战场陷阱继续按原版数据加载。
- 宝物格需要移动类技能 336「搜寻宝物」才能拾取，环境探索技能 321–323 继续独立提供经验和技能点。
- 战斗行动镜头、浮字、战斗标题和结算页。
- 角色属性、经验、等级、JP、技能栏、装备和物品数据。

### UI、小游戏和素材

- 标题界面、主菜单、状态页、技能页、装备页、物品页、商店和小游戏界面。
- 菜单位图字体、战斗字体、光标、悬停态和选中态资源。
- 原版地图场景的高清化背景。

## 高清化对比

项目对原版地图进行了高清化重绘，同时保留原始尺寸地图作为数据来源。下面分别是**大地图**和**桃源乡**的对比效果，左侧为原版地图，右侧为重制版高清背景。

### 大地图

![大地图高清化对比](sources/map_comparison_world.jpg)

### 桃源乡

![桃源乡高清化对比](sources/map_comparison_peach.jpg)

## 实机演示

以下 GIF 为游戏实机录制画面，来自当前 Godot 工程的实际运行画面，包含桃源乡的剧情对白与回合制战斗。

![游戏实机演示](sources/gameplay_demo.gif)

实机录制静帧：

- [桃源乡剧情画面](sources/screenshot_story.png)
- [战斗画面](sources/screenshot_battle.png)

## 已修复 BUG

- 左慈住所、于吉住所的隐藏脚本物品没有高光。现在根据原始 DEFINE 的拾取逻辑识别隐藏物品，并保持高光常亮与拾取后关闭。
- 传送门悬停时门图标和场景名提示框重叠。现在根据 Cur.JVG 门光标块 3 的实际帧尺寸和偏移计算提示位置，提示框与门光标不相交。
- 门光标、场景名提示和普通地图实体的悬停提示状态没有同步清除。现在移出实体后提示会隐藏。
- 地图实体逐帧动画的帧偏移不一致。现在使用 Ani/Cha manifest 中的逐帧 `x_off/y_off`。
- 隐藏物品高光受玩家距离影响而熄灭。现在高光按实体状态显示，不再用玩家距离关闭。
- 战斗地格选中框和鼠标反解位置偏移。
- 战斗标题、结算页和部分 UI 位图字体的尺寸、颜色、阴影和布局问题。
- 菜单技能栏、装备命中、物品描述和技能描述的多项数据绑定问题。
- 战斗右键优先级：选项动作期间右键取消当前动作（退出攻击/施法目标选择、撤回移动），只有没有任何操作时才隐藏界面。
- 移动后的指令菜单保留「移動」并置灰（43961C 的 `44B028(0x01)`），不再删除整行；右键可撤回移动。
- 普通攻击特效按原版 `sub_4434BC` 分锚点：type2 剑弧跟随施术者、type3 受击段锚目标格；`start_delay` 期间整层跳过，不再提前画首帧，挥剑段与受击段按各自延迟起播（如 TKAct6 为 4/5 tick）；同时把动作首帧恢复到 60ms 的独立动作时钟。
- 击败表现改为原版 `43C340` 的 18 帧闪动消失，移除原版没有的「击破」文字。
- 被动/状态图标使用与伤害数字同一张 18 帧 Y 曲线（`sub_433690`）跃动，不再原地静止。
- 伤害分段按 `sub_4400DC` 同批入队，队列序号参与 X 偏移，多段数字横向递进而不是叠在同一点。
- 物品/装备页右键说明改回原版长按语义：按住右键 hover 到哪一行显示哪一行，松手或移出列表立即消失。
- 记事/功绩/历史页补上原版 `sub_417F0C` 左右箭头的点击翻页；滚轮不再改页码。
- 天气预报列表收敛为当前天气，图标下显示当前时辰，并统一地图与战场的天气舞台、粒子和层级。
- 战斗天气改为读取全局 `WeatherClock`，天气增益与减益覆盖战斗中的伤害、命中、治疗和移动范围。

## 未修复与待确认 BUG

以下项目仍属于待实现、待适配或需要继续对照原版验证的范围。

- 技能特效重置尚未完成。部分技能仍需要继续核对原版特效帧、播放区间、颜色、层级和命中表现。
- iOS 适配尚未完成。触摸输入、窗口比例、资源导入、音频和打包流程仍需单独验证。
- Android 适配尚未完成。触摸输入、性能、存储路径、音频、权限和导出模板仍需单独验证。
- 个别长流程剧情和原版硬件相关表现仍需要在完整流程中继续验收。

## 测试脚本使用说明

测试脚本都位于 `game/tests/`，大多数测试是 Godot 场景，文件名成对出现：

```text
some_probe.gd
some_probe.tscn
```

### 运行单个 headless 测试

在仓库根目录执行：

```bash
godot --headless --path game tests/scene_architecture_check.tscn
godot --headless --path game tests/map_glint_probe.tscn
godot --headless --path game tests/map_portal_hint_probe.tscn
```

典型通过输出如下：

```text
SCENE_ARCH PASS
MAP_GLINT PASS checks=81 errors=0
MAP_PORTAL_HINT PASS checks=29 errors=0
```

### 场景结构检查

```bash
godot --headless --path game tests/scene_architecture_check.tscn
```

该测试会编译 `game/app`、`game/core`、`game/features` 下的脚本，加载场景并检查节点脚本、场景实例和 Main UI 组合结构。

### 地图与隐藏物品高光

```bash
godot --headless --path game tests/map_glint_probe.tscn
```

覆盖原版拾取物和隐藏脚本物品，并检查左慈住所、于吉住所、高光显隐和拾取后状态。

### 传送门提示

```bash
godot --headless --path game tests/map_portal_hint_probe.tscn
```

覆盖传送门场景名、悬停文本、提示清除、视口钳制和门光标与提示框的非重叠断言。

### 地图行为与碰撞

```bash
godot --headless --path game tests/map_behavior_probe.tscn
godot --headless --path game tests/map_collision_probe.tscn
godot --headless --path game tests/map_portal_landing_probe.tscn
godot --headless --path game tests/map_portal_edge_probe.tscn
```

### 动画与遮挡

```bash
godot --headless --path game tests/entity_animation_probe.tscn
godot --headless --path game tests/entity_tick_probe.tscn
godot --headless --path game tests/runtime_occlusion_visual_probe.tscn
```

需要窗口截图的视觉测试不能使用 `--headless`。例如：

```bash
SANGUO_ANIMATION_SHOTS=/tmp/sanguo_animation_shots \
godot --path game tests/runtime_animation_visual_probe.tscn
```

### 天气截图验收

`weather_acceptance_probe` 会检查世界地图、户外城镇、街道、室内场景和战斗场景的六种天气，并验证天气层级、天气 HUD、对白层级、战斗命令菜单层级和 GPU 雨粒子。该探针需要实际图形驱动，headless dummy 驱动不会提供可读取的 `SubViewport` 纹理。

macOS 示例：

```bash
SANGUO_WEATHER_ACCEPTANCE_DIR=/tmp/sanguo_weather_acceptance \
GODOT_BRIDGE_PORT=19100 \
godot --path game \
  --scene res://tests/weather_acceptance_probe.tscn \
  --display-driver macos \
  --rendering-method gl_compatibility \
  --resolution 640x480 \
  --disable-vsync
```

验收通过时输出如下：

```text
WEATHER_SHOTS PASS shots=30 failures=0
```

### 战斗与 UI 测试

```bash
godot --headless --path game tests/battle_behavior_probe.tscn
godot --headless --path game tests/battle_result_visual_probe.tscn
godot --headless --path game tests/menu_scene_probe.tscn
godot --headless --path game tests/tkact_action_probe.tscn
godot --headless --path game tests/battle_fidelity_round2_probe.tscn
godot --headless --path game tests/menu_journal_probe.tscn
godot --headless --path game tests/menu_detail_drag_probe.tscn
```

战斗格子和技能结算可以使用以下探针：

```bash
godot --headless --path game tests/original_logic_probe.tscn
godot --headless --path game tests/weather_trap_damage_probe.tscn
godot --headless --path game tests/weather_state_probe.tscn
godot --headless --path game tests/review_reaction_groups_probe.tscn
godot --headless --path game tests/review_passives_probe.tscn
```

这些探针覆盖随机陷阱与宝物的密度、候选地格、固定陷阱、伤害与状态效果、单格效果互斥、单位触发上限，以及指令技能、反应组和被动技能的结算。

### 隔离存档目录

需要真实 Main、剧情、商店、菜单或战斗状态的测试应使用隔离存档目录：

```bash
SANGUO_SAVE_ROOT=/tmp/sanguo_test_save \
godot --headless --path game tests/story_pilot_probe.tscn
```

常见运行参数如下。

| 变量 | 用途 |
| --- | --- |
| `SANGUO_SAVE_ROOT` | 隔离测试存档和 StoryPilot 输出目录 |
| `SANGUO_SCENE` | 启动时指定场景号 |
| `SANGUO_X`、`SANGUO_Y` | 指定玩家地图坐标 |
| `SANGUO_NO_ENCOUNTER=1` | 禁用随机遇敌，便于视觉和路线测试 |
| `SANGUO_SHOW_HERO=1` | 直接显示主角，跳过召唤前隐藏状态 |
| `SANGUO_BATTLE` | 启动指定战斗调试入口 |
| `SANGUO_MENU` | 启动后打开菜单 |
| `SANGUO_SHOP` | 启动后打开商店 |
| `SANGUO_SHOT` | 保存运行窗口截图 |
| `SANGUO_SHOT_DELAY` | 延迟截图时间 |
| `SANGUO_PLAY` | 使用 PlayScript 按玩家操作计划推进 |
| `SANGUO_KEYS` | 自动按键计划 |
| `SANGUO_INTERACT` | 自动交互实体计划 |
| `SANGUO_CURSOR_AT` | 自动移动地图光标并检查光标块 |
| `SANGUO_TRACE=1` | 打印诊断运行轨迹 |

例如从指定地图位置启动并保存截图：

```bash
SANGUO_SCENE=5 \
SANGUO_X=300 \
SANGUO_Y=300 \
SANGUO_NO_ENCOUNTER=1 \
SANGUO_SHOT=/tmp/yj_room.png \
godot --path game
```

## 版本库与镜像

- **完整历史**：本地 `main` 与 gitee（`origin`，`https://gitee.com/giteeguguji/tks_re.git`）。
- **GitHub 镜像**：`github`，`git@github.com:xiaojigugu/tks_re.git`，只保留**最新一棵树的单提交历史**。

不用普通 `git push` 的原因：完整历史里有多个超过 GitHub 100MB 单文件上限的对象
（`game/docs/runs/full_story_20261117/actions.jsonl` 1.05GB、`tools/ghidra_12.1.4.zip` 543MB、
`source/真三国群侠传.rar` 475MB、`source/*.JVG` 等），推上去会被 GH001 拒收。

同步 GitHub 用脚本（详见 `tools/sync_github.sh` 头部注释）：

```bash
tools/sync_github.sh                 # 提交信息自动取 HEAD 的短哈希 + 标题
tools/sync_github.sh "自定义说明"
DRY_RUN=1 tools/sync_github.sh       # 只预检，不推送
```

脚本行为：工作区不干净则拒绝；与上次推送的树相同则跳过；预检单文件 < 100MB、总量 < 2GB；
造无父提交后强推 `main`，并把快照记到 `refs/github-snapshot`。

> GitHub 仓库目前是**公开**的，约 1.3GB 游戏素材已在公网。若不宜公开，需在仓库
> Settings 里改成 Private（不影响本地与 gitee）。

## 目录结构

```text
sanguo/
├── README.md                 项目说明
├── sources/                  说明文档使用的截图与演示素材
├── extracted/                本地提取源（不入库）
├── tools/                    开发工具脚本（含 sync_github.sh 镜像同步）
└── game/                     Godot 工程
```

> `extracted/` 是本地提取源，整个目录不入库（原版媒体与数据合计 1.0GB）。
> 游戏运行时读取的是 `game/assets/` 下的副本，克隆后缺少 `extracted/` 不影响运行；
> 需要原始文件时，可用提取脚本从原版安装目录重新生成。

### game 目录

```text
game/
├── project.godot             Godot 4.7 项目配置：autoload、640×480 逻辑视口、GL Compatibility
│
├── app/                      应用层：组合根与调试入口
│   ├── main/                 Main.tscn / Main.gd —— 唯一组合根，负责挂载地图、UI 与场景切换
│   └── diagnostics/          MainDiagnostics（调试环境变量）、PlayScript（脚本化操作）、
│                             StoryPilot（剧情请求/响应探针）、MainDataChecks（数据自检）
│
├── core/                     核心服务层，多为 autoload 或纯逻辑，不含场景表现
│   ├── assets/               Assets.gd：定位 extracted/ 或 assets/ 下的原始资源，缓存图片、音频、JSON
│   ├── audio/                Audio.tscn：BGM、SFX、语音三路播放
│   ├── data/                 GameData（地图/实体/物品/技能等原版表）、
│   │                         GameSkillCatalog（技能目录）、GameTextParser（文本与颜色标记）
│   ├── save/                 TKSSaveCodec：原版存档格式编解码
│   └── state/                GameState（运行时状态与存档接口）、CharacterStats / CharacterSkills
│                             （角色属性与技能）、GameSaveRepository（存档读写）、TksRandom（原版随机）
│
├── features/                 玩法与界面，一个子目录一类场景
│   ├── world/map/            地图运行时
│   │   ├── MapScene.tscn    地图基场景：FrameSequence、ClickWalk、背景、实体层、相机、
│   │   │                    气泡、环境特效、天气层与悬停提示
│   │   ├── *.gd / *.tscn    帧序列、点击寻路、气泡、悬停提示、环境粒子、天气叠加、遮挡 shader
│   │   ├── entity/          EntityRoot（实体编排）、EntityRecord（原版记录）、
│   │   │                    EntityAnimator（Cha/Ani 帧动画）、MapEntity.tscn
│   │   └── scenes/          map_000.tscn … map_213.tscn，共 206 张地图场景；
│   │                        每张地图继承基场景，声明自身实体并预关联对应高清背景
│   │
│   ├── battle/               回合制战斗
│   │   ├── BattleScene.tscn 战斗根场景：战场、单位、HUD、指令菜单、结算与开场标题
│   │   ├── *.gd             BattleRules（规则）、BattleAI（敌方决策）、BattleRewards（结算奖励）、
│   │   │                    BattleNavigation、BattleBoardOverlay（棋盘与地格反解）、
│   │   │                    BattleHud、BattleCommandMenu、BattleResultPanel、BattleDamageText（飘字）
│   │   └── components/      单位、HUD、指令按钮、浮字、情报面板、选择弹窗等可复用组件场景
│   │
│   ├── story/script_runtime/ ScriptVM.tscn：原版脚本指令解释器，驱动剧情、传送、奖励与旗标
│   │
│   └── ui/                   界面层
│       ├── *.tscn / *.gd    标题、对话框、主菜单、商店、小游戏、结尾、淡入淡出、指针、浮字
│       ├── menu/            菜单各页面场景：状态、技能、物品、装备、队伍、存档、系统
│       ├── shop/            商店行与分类按钮
│       ├── minigames/       各小游戏棋盘场景（Type1–Type7、EmptyBoard）
│       └── components/      对话框选项按钮、小游戏棋子与骰子、存档行等基础组件
│
├── art/                      重制版美术
│   ├── hd/                   高清地图背景 000.webp … 213.webp，共 206 张
│   ├── ui/                   标题用水墨图与菜单按钮的常态/悬停态
│   ├── font/                 位图字体（战斗 16/24px、属性、描述等 PNG + JSON 度量）
│   └── title_bg.png          标题背景
│
├── assets/                   原版游戏资源（运行时按需读取，均为已解析格式）
│   ├── jvg/                  动画帧：Cha（角色）、Ani（特效）、Aa/Af/Awk/Awt（技能与场景）、
│   │                         wm（界面与标题字形）、Fa（头像）、Mu/Mu2（图标与状态）、MG_*（小游戏）
│   ├── grp/                  地图底图与 L1 遮挡 / L2 行走层：sc/（场景）、wsc/（世界地图）
│   ├── gxp/                  界面底图（结算页 lm.png、菜单、存档页等）
│   ├── audio/                bgm/、wav/、voice/ 三类音频
│   ├── text/                 原版文本表与 DEFINE 脚本数据
│   ├── data/                 解析后的数据表与 raw/ 原始数据
│   ├── ui/                   图标等界面用图
│   └── video/                片尾视频
│
├── autoload/                 mcp_interaction_server.gd：运行时交互服务，供调试工具驱动游戏
│
├── reference/                参考数据，不参与游戏运行
│   └── data/                 原版 .dat 原始字节副本，供测试与字段核对使用
│
└── tests/                    回归测试
    ├── *.gd / *.tscn         197 个探针脚本、195 个测试场景，覆盖地图、实体、战斗、存档、UI
    ├── fixtures/             基准数据（UI 快照哈希、字体度量等）
    └── baseline/             基线输出
```

阅读顺序建议：先看 `app/main/Main.gd` 了解组合根如何挂载场景，再看
`features/world/map/MapScene.gd` 与 `features/battle/BattleScene.gd` 两条主玩法线，
数据来源统一在 `core/data/GameData.gd` 与 `core/state/GameState.gd`。

## 开发优先级

1. 完成技能特效重置，逐项对照原版 JVG 帧和战斗表现。
2. 完成 iOS 触摸、窗口、音频、存档和导出适配。
3. 完成 Android 触摸、性能、存储、音频和导出适配。
4. 持续运行完整剧情路线，补齐剩余原版行为差异。
