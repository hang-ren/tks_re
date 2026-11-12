# 架构二次审查（重构后）

> 目的：按 Godot 官方推荐范式复查重构结果，明确**哪些已经达标、哪些还不够**。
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
src/map/entity/MapEntity.tscn      MapEntity(EntityRoot) ← Shadow / Sprite(AnimatedSprite2D) / Glint
src/map/MapScene.tscn              **基场景**：FrameSequence / BackgroundLayer / World/Entities / Camera
src/map/scenes/map_NNN.tscn        206 个继承场景（一图一个，实体烘焙成子节点）
src/battle/BattleUnit.tscn         BattleUnit ← Sprite / Hud
src/main/Main.tscn                 已有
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
src/map/MapScene.tscn              基场景（节点树 + unique_name_in_owner）
src/map/scenes/map_000..213.tscn   206 个继承场景，一图一个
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

## 5. 未达标：BattleScene 仍是单体

3981 行，只抽出了 `BattleUnit`（37 行）。战斗的回合时序、AI、伤害公式、结算页
仍全在一个 Control 里。这是**全工程质量风险最高的文件**。

由于战斗逻辑已经过大量逆向核对（`43E980` 伤害公式、`4458B0` 技能硬编码分支、
`43B7FC` 战后奖励），拆分必须以「行为完全不变」为前提，建议下一轮单独做，
并用 `SANGUO_BATTLE=101 SANGUO_BATTLE_AUTOPLAY=1` 的前后行为对比作为回归。

## 6. 其它偏离推荐范式之处

| 项 | 现状 | 推荐 | 优先级 |
|---|---|---|---|
| 全局数据 | `GameData` / `GameState` 两个巨型 autoload（1020 + 1345 行） | 按域拆（Items/Party/Flags/…） | 中 |
| 裸 raw 下标 | `MapScene` 仍有 32 处 `raw[...]` | 经 `EntityRecord` 具名字段 | 中 |
| 信号 | 大量直接方法调用 | signal up, call down | 低（现有结构可接受） |
| `class_name` 依赖 | 新文件用 `preload` 常量而非 `class_name` | 统一用 `class_name` + 重建类缓存 | 低 |
| 类型标注 | 部分 `var x =` 无类型（为了绕开推断连锁） | 补全显式类型 | 中 |

> 关于 `class_name`：本轮曾因 `.godot/global_script_class_cache.cfg` 未包含新类而
> 编译失败，改用 `preload` 常量规避。正确做法是让 Godot 重新扫描（编辑器打开一次
> 或删缓存），后续应统一回 `class_name`。

## 7. 下一轮建议顺序

1. **拆 `BattleScene`**：指令菜单 / 单位 AI / 伤害结算 / 结算页
   （风险高，需先建行为对比基线；`tests/play_harness.gd` 的「同一脚本跑前后两版」
   做法可以直接复用）
2. **拆 `GameData` / `GameState`**（风险中，影响面广）
3. 统一回 `class_name`，清理兼容字段（`EntityRoot` 里的 `data` / `raw` / `flags_value` 等）
4. 地图侧的下一步不是继续切文件，而是把 `L1/L2` 也纳入资源管线
   （见 §4：目前仍是运行时从 `assets/grp/sc/` 读原始图）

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
