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

游戏主场景为 `game/app/main/Main.tscn`。正常启动后进入标题界面，选择“开始游戏”会直接进入初始地图。三页开场旁白节点已经从主场景中移除。

## 已实现功能

### 探索与地图

- 地图场景加载、背景图、L1/L2 遮挡层和地图深度排序。
- 角色移动、点击寻路、方向朝向和行走动画。
- 地图实体、交互盒、阻挡盒、事件区、遭遇区和传送门。
- 传送门目标场景、落点方向、场景名提示和提示框边界钳制。
- 场景切换淡入淡出、地图 BGM 和玩家状态保存。
- 原版地图背景与高清化地图背景并存。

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
- 战斗行动镜头、浮字、战斗标题和结算页。
- 角色属性、经验、等级、JP、技能栏、装备和物品数据。

### UI、小游戏和素材

- 标题界面、主菜单、状态页、技能页、装备页、物品页、商店和小游戏界面。
- 菜单位图字体、战斗字体、光标、悬停态和选中态资源。
- 原版地图场景的高清化背景。

## 高清化对比

下面的对比图使用于吉住所场景。左侧为原始 `800×600` 地图，右侧为项目中使用的 `1600×1200` 高清背景。

![地图高清化对比](game/assets/readme/map_hd_comparison.jpg)

原始地图文件位于 `game/assets/grp/sc/sc_005_800x600.png`，高清背景位于 `game/art/hd/005.webp`。

## 复刻版实机宣传录制

以下 GIF 由 Godot 运行中的复刻工程截图合成，包含真实复刻版的剧情地图对白画面和战斗画面。素材来自当前工程运行实例，没有使用原版 AVI 作为宣传画面。

![复刻版剧情与战斗宣传录制](game/assets/readme/promo_recreated.gif)

同时保留两张实机录制静帧，便于单独查看。

- [复刻版剧情实机截图](game/assets/readme/promo_story.png)
- [复刻版战斗实机截图](game/assets/readme/promo_battle.png)

## 已修复 BUG

- 左慈住所、于吉住所的隐藏脚本物品没有高光。现在根据原始 DEFINE 的拾取逻辑识别隐藏物品，并保持高光常亮与拾取后关闭。
- 传送门悬停时门图标和场景名提示框重叠。现在根据 Cur.JVG 门光标块 3 的实际帧尺寸和偏移计算提示位置，提示框与门光标不相交。
- 门光标、场景名提示和普通地图实体的悬停提示状态没有同步清除。现在移出实体后提示会隐藏。
- 地图实体逐帧动画的帧偏移不一致。现在使用 Ani/Cha manifest 中的逐帧 `x_off/y_off`。
- 隐藏物品高光受玩家距离影响而熄灭。现在高光按实体状态显示，不再用玩家距离关闭。
- 战斗地格选中框和鼠标反解位置偏移。
- 战斗标题、结算页和部分 UI 位图字体的尺寸、颜色、阴影和布局问题。
- 菜单技能栏、装备命中、物品描述和技能描述的多项数据绑定问题。
- 新游戏进入时的三页旁白流程已移除，开始游戏直接进入初始地图。

## 未修复与待确认 BUG

以下项目仍属于待实现、待适配或需要继续对照原版验证的范围。

- 天气系统尚未完成。雨、雪、雾、雷电和天气状态对地图光照与遭遇逻辑的完整表现仍待补齐。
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

### 战斗与 UI 测试

```bash
godot --headless --path game tests/battle_behavior_probe.tscn
godot --headless --path game tests/battle_result_visual_probe.tscn
godot --headless --path game tests/menu_scene_probe.tscn
godot --headless --path game tests/tkact_action_probe.tscn
```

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

## 目录结构

```text
sanguo/
├── README.md                 项目说明
├── extracted/                原始提取数据和资源
└── game/
    ├── app/                  Main、诊断和运行入口
    ├── art/                  高清地图、字体和 UI 素材
    ├── assets/               JVG、GRP、GXP、音频、文本和游戏数据
    ├── autoload/             Godot 运行时交互服务器
    ├── core/                 数据、状态、存档、音频和脚本 VM
    ├── features/             地图、战斗、UI、商店和小游戏
    ├── tests/                headless、视觉和运行时回归测试
    └── project.godot         Godot 项目配置
```

## 开发优先级

1. 完成天气系统和天气对地图、光照、遭遇的联动。
2. 完成技能特效重置，逐项对照原版 JVG 帧和战斗表现。
3. 完成 iOS 触摸、窗口、音频、存档和导出适配。
4. 完成 Android 触摸、性能、存储、音频和导出适配。
5. 持续运行完整剧情路线，补齐剩余原版行为差异。
