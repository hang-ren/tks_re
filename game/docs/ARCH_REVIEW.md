# 架构二次审查（重构后）

> 目的：按 Godot 官方推荐范式复查重构结果，明确**哪些已经达标、哪些还不够**。
> 更新：2026-11-12 已完成全工程场景化，架构和逐项验收见 [SCENE_REFACTOR_PLAN.md](SCENE_REFACTOR_PLAN.md) 与 §12。
> §11 是本次场景化之前的规则/数据重构结果。
> §1—4、§8—10 保留前轮记录，不代表本次新增验证范围。
> 审查基准：`godot-best-practices` 技能的 scene-composition / project-structure 两份参考，
> 以及本工程「保真优先」的硬约束（原版数据即规范，见 AGENTS.md）。

## 1. 重构前后对比

| 文件 | 重构前 | 重构后 | 说明 |
|---|---|---|---|
| `map/MapEntity.gd` | 603 行，1 个 God object | **已拆分并删除** | 见 §2 |
| `map/entity/EntityRoot.gd` | — | 423 行 | 状态 + 对外 API（编排层） |
| `map/entity/EntityAnimator.gd` | — | 209 行 | 帧动画（原版 d14/d67/d68 语义） |
| `map/entity/EntityRecord.gd` | — | 133 行 | TKMat 记录只读视图 |
| `map/FrameSequence.gd` | — | 219 行 | JVG 帧 → SpriteFrames |
| `map/MapScene.gd` | 1613 行，节点全 `new()` | 1757 行 | 见 §4：地图拆成 206 个独立场景 |
| `battle/BattleScene.gd` | 3980 行 | 3981 行 | 只抽出单位场景（见 §5） |
| `battle/BattleUnit.gd` | — | 37 行 | 单位场景根 |

场景（基场景 4 个 + 每图一个）：

```
features/world/map/entity/MapEntity.tscn      MapEntity(EntityRoot) ← Shadow / Sprite(AnimatedSprite2D) / Glint
features/world/map/MapScene.tscn              **基场景**：FrameSequence / BackgroundLayer / World/Entities / Camera
features/world/map/scenes/map_NNN.tscn        206 个继承场景（一图一个，实体烘焙成子节点）
features/battle/BattleUnit.tscn         BattleUnit ← Sprite / Hud
app/main/Main.tscn                 已有
```

## 2. 已达标：实体组件化

`MapEntity.gd` 原本一个文件管六件事（帧动画、遮挡着色器、阴影、混合模式、
拾取高光、深度排序）。现在：

| 职责 | 归属 | 依据 |
|---|---|---|
| TKMat 30+ 字段解析 | `EntityRecord` | 具名字段替代 `raw[53]` 裸下标 |
| 帧索引 / SetAni 区间 / 走帧 | `EntityAnimator` | 原版 `sub_408704` 的循环/停帧分支 |
| 位移 / 朝向 / 手动与脚本行走 | `EntityRoot` | 原版 `sub_4075C0`、`sub_412BE8` |
| 阴影帧 / 混合模式 / 遮挡 | `EntityRoot`（节点树） | 原版 `sub_406864:39-69` |

**关键改进**：帧动画不再手写「换 texture + 改 position」循环。实测 JVG 的
PNG 可以直接进 `AnimatedSprite2D`（**Godot 不要求帧尺寸一致**），逐帧 `x_off/y_off`
通过 `frame_changed` → `offset` 还原，自检 `mismatch=0`：

```
[seqcheck] Cha block147 dir1 frames=9 offsets=9 fps=16.67 mismatch=0 range=0..8
[seqcheck] Cha block147 dir5 frames=9 offsets=9 fps=16.67 mismatch=0 range=36..44
[seqcheck] Aa block91  dir2 frames=5 offsets=5 fps=16.67 mismatch=0 range=5..9
[seqcheck] Ani block60  dir1 frames=10 offsets=10 fps=16.67 mismatch=0 range=0..9
[seqcheck] playback frame=1 offset=(-19.0,-105.0) playing=true
```

## 3. 顺手抓到的真实缺陷

| # | 缺陷 | 现象 | 修法 |
|---|---|---|---|
| 1 | `AnimatedSprite2D` 没有 `texture` 属性 | 点选判定崩在 `sprite.texture` | 改 `_current_frame_texture()` 经 `sprite_frames` 取当前帧 |
| 2 | GDScript `String %` **不支持 `%b`** | 整个格式串原样返回 → 所有缓存键相同 → 不同块返回同一个 `SpriteFrames` | 改 `%s` + `str(loop)` |
| 3 | `_clear_scene()` 销毁结构节点 | 切场景后第二次 `load_scene` 引用已释放节点 | 节点树由 .tscn 持有，只清实体子节点与贴图 |

第 2 条尤其隐蔽：自检一开始只有方向 1 通过、其余全 mismatch，
若不是把「期望值也从实现取」改成「回查 manifest」，会误判成方向换算写错。

## 4. 已达标：每张地图是独立场景，传送就是换场景

**这一轮换了方向。** 原计划是把 `MapScene` 再拆成 `MapCollision` / `MapTriggers`
/ `MapScriptHost` / `MapCamera` 四个组件，但那只是把一个大文件切成四个，游戏仍然是
「一个 MapScene 反复 `load_scene()` 改内部状态」——节点树里的实体是运行时 `new()`
出来的，编辑器里看不到任何一张图，也没法单独预览某张地图。

现在按 scene-composition 的 **Pattern 2（Scene Inheritance）+ Pattern 3
（Container Scenes）** 做：

```
features/world/map/MapScene.tscn              基场景（节点树 + unique_name_in_owner）
features/world/map/scenes/map_000..213.tscn   206 个继承场景，一图一个
  Map012 (instance=MapScene.tscn)
    scene_id = 12                  ← 编辑器里一眼看出是哪张图
    map_size = Vector2(800, 600)
    World/Entities/Entity903 …     ← 本图实体，烘焙成 MapEntity.tscn 实例
```

`Main._mount_scene()` 变成「按 scene_id 取场景路径、instantiate、`enter()`」，
换地图 = 换场景实例。旧的 `load_scene()` 路径已删除（`_clear_scene()` 的
「销毁结构节点后第二次引用已释放节点」那类隐患随之消失）。

**哪些进 .tscn、哪些留代码，是刻意分工的：**

| 内容 | 位置 | 理由 |
|---|---|---|
| 节点树、`scene_id`、`map_size`、每个实体的 `entity_id` + 坐标 | .tscn | 这正是「这张图是什么」该由场景表达的部分 |
| L1 遮挡图 / L2 行走图装载 | 代码 | 原版二进制图层，塞进 206 个场景文件只是重复 |
| 背景贴图（2x 水彩图） | 代码 | 同上；`art/hd/NNN.png|webp` 命名即约定 |
| 运行时状态（flags/造型/动画区间/拾取） | 代码，从 `tkmat.json` 取权威值 | 否则场景文件与原版数据两份真相，必然漂移 |

**生成器是唯一入口**：`tools/gen_map_scenes.py` 从
`assets/grp/sc/manifest.json` + `assets/data/tkmat.json` 烘焙，`--check` 模式供 CI
校验幂等。手改场景文件会在 `tests/map_scenes_check.tscn` 里被逐条抓出来
（已实测：把某实体坐标改错一格 → `FAIL scene 12: entity 903 at (999,332),
data says (313,332)`，退出码 1）。

顺带核过的数据事实（决定「一图一场景」是安全的）：

- `SetScene` 在全库 1539 段脚本里 **0 处调用**；`type == 0` 实体 0 条。
- `scene == -1` 的全局实体只有 3 条（#0 主角、#1921、#1949），每张图都带上。
- 脚本里 141 处 `ChangeScene(...)` 目标、191 扇传送门目标，全部有对应场景文件。
- 数据本身缺 8 个场景号（37/93/159/186/188/189/198/199），原版就没有。

`MapScene.gd` 仍是一个文件（1682 → 1757 行），但职责边界现在是「**一张地图的运行时**」，
而不是「所有地图的装载器 + 一张图的运行时」。行数没降、甚至略增，是因为新增了
「认领烘焙实体 / 数据漂移报错 / 场景路径查找」这些原来不存在的工作；继续拆成四个
组件不再是收益最高的一步——真正的结构重复（206 份背景与图层装载）已经被数据驱动掉。

## 5. 战斗：已拆规则、决策、奖励与呈现场景，编排层仍可继续收敛

2026-11-12 已将 `BattleScene.gd` 从 3981 行降至 2694 行。固定节点树现在由
`BattleScene.tscn` 持有，`Main` 实例化 PackedScene；不再直接 `BattleScene.new()`。

| 职责 | 归属 | 边界 |
|---|---|---|
| 伤害、成长、状态、时序与技能参数 | `BattleRules` | 23 个静态方法；随机源和天气显式传入，不持有场景 |
| 目标、技能、移动路径决策 | `BattleAI` | 接收单位/可达格，返回决策；不播放动画、不改节点、不 await |
| 命中/击杀累计、掉落队列、战后分配与回写 | `BattleRewards` | 一场战斗一份事务；保留 4400DC/43B7FC/43BF20 顺序 |
| 头像、数值栏、行动名、队伍列 | `BattleHud.tscn` + `BattleHud` | 固定几何可在编辑器查看；只消费显示数据与贴图查询 |
| 指令菜单 | `BattleCommandMenu.tscn` | 向父级发 `command_selected(StringName)`；父级处理玩法 |
| 结算面板 | `BattleResultPanel.tscn` | lm.gxp、标题字帧、淡入与确认；不发放奖励 |
| 地格叠画 | `BattleBoardOverlay` | 原 wm.JVG 帧号/叠画顺序与投影；没有宿主引用 |
| 回合、输入、动画/技能效果调度 | `BattleScene` | 保留 coroutine 执行时序与原版技能特判 |

**尚有债务**：编排层仍持有单位字典构造、战斗动画和复杂技能执行，并非所有战斗逻辑
都已经组件化。本次先稳定规则/呈现边界，未改变原版算法、输入结果或资源映射。

## 6. 其它偏离推荐范式之处（2026-11-12 更新）

| 项 | 本次结果 | 后续 |
|---|---|---|
| 巨型 autoload | 技能/文本移至 `GameSkillCatalog` / `GameTextParser`；角色规则移至 `CharacterStats` / `CharacterSkills` | `GameData` 714 行、`GameState` 1043 行，物品/世界查询与存档事务仍在兼容入口 |
| MapScene 裸 raw 下标 | 运行时裸索引已消除；门户/遇敌/拾取/路径线集中到 `EntityRecord` | 原始下标只留在原版记录解码层与独立验证中 |
| 信号 | 战斗指令采用 signal up；呈现组件没有反向宿主依赖 | 其他已有直接调用按实际职责逐步处理，不做机械替换 |
| class_name / preload | 新领域类、地图实体组件统一 `class_name`；Main 的地图帧/操作驱动采用类型名 | PackedScene 继续用 `preload`；未改无关 UI 的既有加载方式 |
| 类型标注 | 地图组件/实体引用、BattleScene 场景节点和 Main 战斗引用补显式类型 | 旧字典模型仍含 Variant，后续可按稳定边界引入类型 |
| 兼容字段 | 移除 `EntityRoot.data/raw/flags_value`，门户自动操作与地图探针迁移 | Main/ScriptVM 仍用的造型接口保留 |

## 7. 上轮提出的演进方向（当前场景化范围以 §12 为准）

1. 继续收敛 `BattleScene` 的单位构造、动画与技能效果执行，逐步减少单位字典字符串键耦合。
2. 分离 `GameState` 的背包/队伍/世界状态与存档事务、`GameData` 的物品/世界查询；继续保留
   现有公共接口与原版存档字节语义。
3. 技能/物品子菜单、地图 UI 等尚未完成原版视觉核对；结构重构通过不等于保真验收完成。
4. L1/L2 暂保留原始字节装载。若纳入导入资源管线，必须另做原始碰撞/遮挡逐值与行为比对，
   不能只把格式换成 Godot 资源就声称等价。

## 8. 回归证据（本轮）

**关键：地图重构的行为回归用「改动前后跑同一套签名」证明，而不是靠肉眼。**

`tests/map_behavior_probe.gd` 对 12 个代表性场景（Black/桃源乡/南华住所/英雄亭/
九鼎/王殿/大地图/密道/结局场景）采样碰撞、深度、触发器、传送门、寻路，
每张图取 6 组 sha256 签名，共 13 行（含一次重复挂载）：

```
diff map_signature_before.txt map_signature_after.txt
→ 完全一致（12 场景 + reload，碰撞/深度/触发器/传送/寻路逐项相同）
```

`tests/play_harness.gd` 用**同一份** `SANGUO_PLAY` 脚本跑真实工程（拾取 →
走邺城市集进民房 → 走回市集 → 存档），改动前后逐行一致：

| 用例 | 改动前（HEAD） | 改动后 |
|---|---|---|
| 拾取 #903 文王卦签 | 8099 入包 | 同 |
| 走进民房（12→15） | `path cells=263`，落点 (536,444) | 同 |
| 走回市集（15→12） | `path cells=87`，落点 (504,391) | 同 |
| 存档 | `failures=0`，24.1s | `failures=0`，24.2s |

其余用例：

| 用例 | 结果 |
|---|---|
| 帧序列组装（5 个块 × 逐帧 offset） | mismatch=0，真机播放 offset 正确 |
| 走路 + 拾取 | `assert:item:8099:1 PASS` |
| 换装造型持久化（切场景/JSON/原生/跨场景/旧档） | 5 条路径全过，`d51=1 d52=3 d16=9 d17=0 d14=3` |
| 战斗（101，4 回合） | `result=1`，结算正常 |
| 206 张地图场景 ↔ 原版数据一致性 | `tests/map_scenes_check.tscn`：`entity_nodes=3089`，0 差异 |
| 生成器幂等 | `python3 tools/gen_map_scenes.py --check` 退出码 0 |
| 漂移检测有效性（反向验证） | 手改一格坐标 → `FAIL ... data says (313,332)`，退出码 1 |
| 画面（邺城市集 12） | 高清背景/NPC/主角遮挡层序正确（真机截图核对） |

## 9. 引擎组件替换（本轮）

方向：**复刻的是玩法，不是原版代码结构。** 凡是 Godot 原生组件能做到的，就不再手写。
判断标准是「换掉之后玩法/数值/时序不变」，并用同一套签名与端到端脚本证明。

| 位置 | 原来手写的 | 现在用 | 为什么等价 |
|---|---|---|---|
| `autoload/Audio.gd` | 8 个 `AudioStreamPlayer` + 轮转下标 + 按 id 逐个 stop | **`AudioStreamPolyphonic`**（一个实例多 voice，`play_stream`/`stop_stream`） | 原版 `StopSound(id)` 全库仅 4 处、只涉 2 个 id；叠加与停止语义不变 |
| `map/WeatherOverlay.gd` | `_drops` 数组 + 每帧 `+= v*delta` + `draw_line/draw_circle` 循环 | **`GPUParticles2D` + `ParticleProcessMaterial`**（生成区/速度/重力/角度全用导出属性） | 生成矩形仍是原版 940×560 缓冲带；雨丝按原版 `draw_line(-4.5,+19)` 的倾角与线长还原 |
| `ui/FloatText.gd` | `_draw` 里 `draw_rect` 底板 + 逐段 `draw_string` 累加游标 | **`Panel` + `RichTextLabel`（BBCode 分段着色）** 节点池 | 布局常量不变（步长 17、框高 24、内缩 12、居中 260 / 左对齐 460）；计时仍按 60Hz 帧，闪烁仍按 `timer & 3` |
| `map/MapScene.gd` 相机 | 每帧 `pos = lerp(pos, target, delta*9)` + 手算 weight 的滑镜 | **`Camera2D.position_smoothing`** + **`Tween`** | 平滑速度仍取 9.0（与原时间常数一致）；`SetCameraPos` 用 `reset_smoothing()` 保持瞬时定位语义 |

顺带修掉的真实缺陷：

- **`EntityRoot` 缺 `set_hint`**：`SetHint`（脚本命令 6，`sub_40B650`）与地图悬停
  `sub_4070E0` 两条路径都在调它，实际运行时报 `Nonexistent function 'set_hint'`
  （上一轮已存在，本轮补上：写 d23 并置/清 flags bit3）。
- **校验器假通过**：`map_scenes_check` 曾在依赖脚本编译失败时仍打印 OK 并返回 0
  （Godot 对 compile error 不改退出码）。现在先 `load()` 13 个关键脚本并检查
  `can_instantiate()`，失败直接退出 1。**本轮它立刻抓出了 FloatText 的类型推断错误。**

## 10. 尚未替换（有意保留手写）

不是漏掉，而是换掉会破坏保真或得不偿失：

| 位置 | 保留原因 |
|---|---|
| `MenuFont`（位图字体图集 → `draw_string` 手绘） | 原版 `FONT9696` 字模逐字宽高与间距都是数据，换 `Font` 资源需先证明度量一致 |
| 战斗地格 `_draw`（wm.JVG 精灵按帧号画格） | 帧号语义来自 `sub_43A050`，且范围叠加顺序影响可读性，暂不改成 TileMap |
| `TKSSaveCodec`（LZSS / BlockA/B/WarPC 手工编解码） | 原版二进制格式，必须逐字节保真，没有引擎替代品 |
| `ScriptVM`（TKD 脚本解析与执行） | 这是原版脚本引擎本身的复刻对象，不是「Godot 该有的功能」 |

## 11. 2026-11-12：本次整合证据与运行方式

### 实现边界

改动仅涉及 `game/app`、`game/core`、`game/features`、验收脚本与本报告。`source/` 继续作为原工程参考，未写入；
没有调整原版资源、地图烘焙结果、菜单坐标、技能参数、成长公式、存档字段偏移或默认随机行为。

原版证据继续沿用：

- `tksexe/battle_menu_state_machine.md` 与 `启动器补丁逆向核验进度.md` 的
  `sub_452658(434,129,136,28*n)`；行数与额外边距保留既有实现。
- `warpc_editor/战斗经验结算逻辑逆向分析.md`：4400DC 命中/击杀累计、43B7FC 战后分配、
  43BF20 回写；原整数除法与抽随机数顺序没有改动。
- `WarPC[525] → TKKon.tkact_id → TKAct type=1 jvg_block` 动作映射，仍经原记录查询。
- `mat_editor` 的传送点、随机战斗、Type110 特殊机关与场景渲染报告：具名记录沿用原 DWORD 下标。
- 结算背景仍为 `assets/gxp/lm.png`（原 lm.gxp），标题仍为 wm.JVG 12/13 块逐字帧。

### 行为与数据回归

所有游戏行为走真实 Main/项目场景，未用脱离 autoload 的 `--script` 探针。

| 验证 | 结果 |
|---|---|
| GameData/GameState 旧新直接比较 | **549,765 项，0 差异**；14,435 文本、350 技能、143 角色、成长/装备/技能状态/共享容器 |
| BattleRules 23 方法旧新直接比较 | **52,028 项，0 差异**；143 WarPC、650 TKKon、成长分段、31 状态、天气/HP/参数边界、2,016 伤害随机案例、全部四骰组合 |
| HUD 节点属性旧新直接比较 | **13,442 项，0 差异**；坐标/尺寸/主题/纹理/鼠标过滤/z/行动框开关/clear |
| 战斗 101：玩家操作自动驱动 | 两次旧版基线先证明可重复；当前 **51 行签名逐行相同** |
| 战斗 101：全 AI 驱动 | 同样 **51 行签名逐行相同**，覆盖施法与增益分支 |
| 战斗固定种子结果 | 44 行动、15 击杀；经验池 630、JP 池 32、金钱池 821；单位/RNG/持久状态/战报/结算文字相同 |
| 指令信号接线 | 真实 Button.pressed → 子场景信号 → 父级 attack/wait/defend/flee 均通过 |
| 地图碰撞/深度/触发/门户/寻路 | 12 场景 + reload，**13 行签名逐行相同** |
| 端到端拾取/走门/存档 | 8099 入包；263/87 格路径与 (536,444)/(504,391) 落点一致；23 条操作语义相同、failures=0 |
| 原生 sav.1 | char1 Lv36、HP304、装备301/403、技能99/121/270/277/315/333；A/B/C **diff=0** |
| 场景/脚本完整性 | **26 脚本载入、206 地图、3089 实体通过**；生成器 --check 无漂移 |
| 真机截图 | 菜单/HUD 已缩图对照；结算前后除系统鼠标位置造成的 GameCursor 区域外，RGB 像素完全相同 |

HUD 场景化曾暴露一个迁移细节：动态 Label 在应用字体前受默认主题最小高度约束，
直接反序列化短尺寸会产生行高差异。现由默认主题动态取得相同下限，13,442 项比较通过；
没有写死本机字体高度。整合回归也实际抓到了 Main 自检与 PlayScript 门户操作的旧接口引用，
已迁到 BattleRules / EntityRecord。

测试宿主现显式设置 `GameState.save_root`，修正“autoload._init 早于宿主._ready，
只设置环境变量无法隔离存档”的旧问题。首次基线测试覆盖了默认存档目录已有的 `slot_12.json` / `sav.12`，没有运行前备份可恢复；
后续运行均隔离到
工程 `.tmp_saves/` 或 `/tmp/sanguo_arch_*_saves`，不应把测试通过理解成旧宿主原本已隔离。

部分基线与当前用例在直接退出时有 ObjectDB 引用警告（包括原有 Audio 多声道播放），
不将其描述为“全工程零警告”。本次未把退出生命周期作为另一项玩法改动混入。

2026-11-13单独处理Audio生命周期：verbose确认常见的1实例告警为
`AudioStreamPlaybackPolyphonic`。音效混音器改为首次有效音效播放时启动，退出时停止
SFX/BGM、清voice记录并释放服务引用。地图/架构/原版逻辑等7项复查通过，原来的
地图与原版逻辑单实例告警消失；实际音轨的首次播放、StopSound与再次播放检查通过。
记录见`evidence/runtime_review/audio_lifecycle_20261113.txt`。完整22项回归仍有
`battle_player=49`、`battle_ai=48`、`data_save=2`、`play=2`个退出对象告警，
序列专项仍有另外2实例；这些都不是本次音频修复可以外推的“全工程零警告”。

### 可复跑入口

固定签名已保存在 `tests/baseline/arch_battle_{player,ai}_20261112.txt` 与
`tests/baseline/arch_map_20261112_before.txt`。先让编辑器扫描新 `class_name`，再运行：

```bash
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --editor --path game --quit
SANGUO_PROBE_MODE=player \
SANGUO_PROBE_EXPECT=res://tests/baseline/arch_battle_player_20261112.txt \
"$GODOT" --headless --path game tests/battle_behavior_probe.tscn
SANGUO_PROBE_MODE=ai \
SANGUO_PROBE_EXPECT=res://tests/baseline/arch_battle_ai_20261112.txt \
"$GODOT" --headless --path game tests/battle_behavior_probe.tscn
"$GODOT" --headless --path game tests/map_scenes_check.tscn
"$GODOT" --headless --path game tests/map_behavior_probe.tscn
SANGUO_SAVE_ROOT=/tmp/sanguo_arch_replay_saves \
"$GODOT" --headless --path game tests/play_harness.tscn
SANGUO_SELFCHECK=1 SANGUO_SCENE=12 SANGUO_NO_ENCOUNTER=1 \
"$GODOT" --headless --path game
python3 tools/gen_map_scenes.py --check
```

运行期旧新直接比较的临时旧类不进入产品；本次日志与源探针保留于本机 `/tmp`：
`sanguo_services_equivalence.log`、`sanguo_services_probe_sources/`、
`battle_rules_direct_diff.gd/.log`、`sanguo_hud_equivalence.log`。
常规回归方法见 `tests/README.md`。

## 12. 2026-11-12：全工程转为场景组合

前轮已有的 `.tscn` 不足以表达完整界面，Main、菜单、对话、小游戏、战斗弹窗/单位HUD、天气与音频仍在 GDScript 中拼树。本次先全面审查全部运行时脚本并建立 `SCENE_REFACTOR_PLAN.md`，再按主场景/菜单/通用UI/战斗/地图/服务逐项实施。

### 最终职责边界

| 模块 | 场景持有 | 脚本负责 |
|---|---|---|
| Main | 地图宿主、完整UI层、独立鼠标层、诊断组件；固定UI层序与稳定信号 | 游戏会话、标题/新游戏/加载、地图切换、窗口与真实输入 |
| GameMenu | 外框、六个页面、存档页 | 控制器处理输入/操作；页面只消费State/Data/Sprites绘制原版字模 |
| ShopUI | 面板、字段、数量/模式按钮与样式 | 库存和交易；动态商品行/分类按钮实例化专用场景 |
| 通用UI | 标题/对话/命名/遮幕/指针/片头/结局完整树，浮字10个池槽 | 输入、文本与资源绑定、协程、动画计时；动态选项/存档行/字帧用子场景 |
| MinigameUI | 公共外框 + 七种独立游戏体，各自棋盘和语义重复组件 | 外框负责切换/关闭；每个游戏体独立控制器，status/finishing/completed信号向上 |
| Battle | 背景、HUD、指令菜单、结算页、开场、列表弹窗；动态单位状态/队伍槽/按钮/字帧/浮字模板 | BattleScene编排时序；组件只显示或发送用户意图；Rules/AI/Rewards是纯计算 |
| Map | 206个原数据生成的地图、实体Animator节点、环境微粒、固定天气层 | 原始图层/碰撞/触发/路径；天气首次启用实例化WeatherOverlay场景；ScriptVM会话用场景 |
| Audio | SFX/BGM两个播放器，32路Polyphonic资源，场景autoload | 原音效/音乐查询与播放/停止/音量入口 |

不是把 `.new()` 换成通用节点工厂：场景各自表达语义和固定树，GDScript 不再构造 Node。`RefCounted` 与 `Resource.new()` 仍适用于 EntityRecord、GameSkillCatalog、CharacterStats/Skills、菜单状态/查询、SpriteFrames、AStarGrid2D、字模、材质和解析器。这些没有需要编辑器组合的节点树，保留纯代码是明确架构选择。

BattleScene 的战斗单位字典和原版技能调度、MapScene 的原始TKMat运行时，以及GameState/Codec存档事务继续承载原算法。它们不是尚未迁移的呈现节点。将所有字典换成资源、将每个公式变Node或重写存档格式不属于本次保行为的场景化目标。原版技能/物品等UI的全面保真审查仍与本轮“迁移前后等价”验收区分。

### 迁移中捕获的行为差异

1. Godot `CPUParticles2D`/`GPUParticles2D` 构造与 `restart()` 会消耗全局随机数。把未启用天气的粒子提前实例化，导致单位初始格子改变，双模式战斗行动/奖励与基线不同。已恢复首次启用天气才实例化组件，并删除首次配置的多余restart；原51行战斗签名恢复，不修改基准。
2. Label的默认主题最小高度、Control设置size与字体的先后顺序，会让场景序列化后的最终矩形不同。已按实际最小高度/原顺序对齐单位HUD、头像标记、指令按钮和商店固定按钮。
3. 复用战斗滚动列表必须在每次begin清零scroll，否则与原来每次创建新列表的行为不同。已补重置。

### 验收证据入口

- `tests/scene_architecture_check.tscn`：全脚本真实编译、按基类拒绝Node.new、全部场景实例化、Main固定树/层序/9条信号、Audio场景结构。旧版运行会失败，避免只验证自身实现。
- `tests/ui_scene_probe.tscn`：40组完整属性/行为的摘要，覆盖19,152叶值；七种小游戏均执行关键操作与胜利关闭。
- `tests/menu_scene_probe.tscn`：33组菜单/库存/装备/队伍/存取档/交易/信号结果；37张前后截图逐像素相同。
- `tests/world_battle_scene_probe.tscn`：战斗呈现、列表、状态/队伍/字帧、天气1/2/3/关闭重开及环境重配的属性摘要。
- 原有206地图完整性、13行地图行为、双模式战斗各51行签名、真实8步拾取/传送/存档、sav.1字段与A/B/C逐字节检查继续执行。
- 原版菜单坐标、动作资源链、结算lm.gxp、原始地图资源与生成器输出不变。`source/` 未改动，用户默认存档与本轮开始备份逐文件哈希一致。

详细最终数量、命令、日志和警告记录见 `tests/baseline/scene_regression_20261112.md`。
