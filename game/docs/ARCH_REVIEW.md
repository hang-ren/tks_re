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
| `map/MapScene.gd` | 1613 行，节点全 `new()` | 1682 行 | 节点树外置到 .tscn（行数未降，见 §4） |
| `battle/BattleScene.gd` | 3980 行 | 3981 行 | 只抽出单位场景（见 §5） |
| `battle/BattleUnit.gd` | — | 37 行 | 单位场景根 |

新增场景（4 个）：

```
src/map/entity/MapEntity.tscn   MapEntity(EntityRoot) ← Shadow / Sprite(AnimatedSprite2D) / Glint
src/map/MapScene.tscn           MapScene ← FrameSequence / BackgroundLayer / World/Entities / Camera
src/battle/BattleUnit.tscn      BattleUnit ← Sprite / Hud
src/main/Main.tscn              已有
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

## 4. 未达标：MapScene 仍是大文件

**诚实结论：`MapScene.gd` 行数没降（1613 → 1682）。** 这一轮只做了「节点树外置」，
没有做「职责拆分」。它现在仍然同时负责：

- L2 碰撞与寻路（`AStarGrid2D`、`can_walk`、深度计算）
- 传送/触发/遇敌区三种判定（type 10/15/16）
- 脚本 VM 生命周期（`_start_script` / `_advance_script_stage`）
- 交互与拾取
- 摄像机与天气

按参考文档的「single responsibility」，应当再拆成 `MapCollision` / `MapTriggers`
/ `MapScriptHost` / `MapCamera` 四个组件。**这是下一轮的主要工作。**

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

1. **拆 `MapScene`**：`MapCollision` / `MapTriggers` / `MapScriptHost` / `MapCamera`
   （风险中，有完整回归脚本）
2. **拆 `BattleScene`**：指令菜单 / 单位 AI / 伤害结算 / 结算页
   （风险高，需先建行为对比基线）
3. **拆 `GameData` / `GameState`**（风险中，影响面广）
4. 统一回 `class_name`，清理兼容字段（`EntityRoot` 里的 `data` / `raw` / `flags_value` 等）

## 8. 回归证据（本轮）

| 用例 | 结果 |
|---|---|
| 帧序列组装（5 个块 × 逐帧 offset） | mismatch=0，真机播放 offset 正确 |
| 走路 + 拾取 | `assert:item:8099:1 PASS` |
| 跨场景传送（106→107→106） | 正常 |
| 换装造型持久化（切场景/JSON/原生/跨场景/旧档） | 5 条路径全过，`d51=1 d52=3 d16=9 d17=0 d14=3` |
| 战斗（101，4 回合） | `result=1`，结算正常 |
