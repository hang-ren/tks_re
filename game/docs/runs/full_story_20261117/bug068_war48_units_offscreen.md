# BUG-068【已修复】战斗相机未跟随行动单位，导致其格子落在视口外而点不到（菜单命中正常）

**登记**：2026-11-20 16:40
**限定**：2026-11-20 16:25 —— 范围收窄为「诊断坐标 + 鼠标选格」，**菜单命中正常**
**阻断性**：**中** —— 不影响战斗主循环，只影响"鼠标点格子"
**战斗 ID**：**48（War48 首战）**，scene 112 江夏街道，`random_encounter=false`
**检查点**：`p263_cai_released`（未改动）

## 已确认为**正常**的部分

| 项目 | 实测 |
|---|---|
| 菜单按钮命中 | ✅ 点「待 机」(502,285)/(502,257) 成功结束天翔、黄忠、孙尚香回合并推进到敌方回合 |
| 战斗主循环 | ✅ round 1→2 正常推进，我方全员满血，敌方 7 体 681HP 存活 |
| 攻击目标枚举 | ✅ 点「攻 击」后 `targets` 返回 **4 个**相邻敌人 |
| 渲染 | ✅ 截图可见战场、地形、敌方精灵 |

→ **战斗系统本身工作正常**，不是战斗主循环缺陷。

## 失配的确切范围

### 1. `battle.reachable[].input_position` / `battle.targets[].input_position`
恒等于 `cell_to_px` 的**原始 local 值**，未叠加 `stage` 位移：

```
cell_to_px(gx,gy) = (359 + 56*(gx-10) - 56*(gy-15),
                     365 + 28*(gx-10) + 28*(gy-15))

天翔 (17,8)  -> 上报 (1143,365)   = local 完全相等
许褚 (19,11) -> 上报 (1087,505)   = local 完全相等
目标 (17,9)  -> 上报 (1087,393)   = local 完全相等
```
可达 14 格的 local x ∈ [975,1199]、y ∈ [281,449]，**全部越出 640×480 视口**。

### 2. 鼠标点格无效（复现命令）
战斗 ID 48、round 1、`state=menu` 下依次点击：

| 点击坐标 | 结果 |
|---|---|
| (368,195) 截图青色可达格处 | 无移动，仍 `menu` |
| (306,243) | 无移动 |
| (250,215)/(320,240)/(400,300)/(300,300)/(200,250) | 全部无移动 |
| (212,393) / (540,190) `select_target` 下 | 目标未选中，仍 `select_target` |

反向用 `cell_from_screen` 的 identity 反算：
`(368,195)` → cell **(7,12)**，而可达集合是 (14..19, 6..10)
→ 点到的格与画面上看到的格**不同源**。

### 3. 键盘选格亦未生效
`↓ + Enter` 后仍停在 `select_target`，敌方总 HP 681 不变。

## 结论（准确表述）

`StoryPilot._battle_cell_input()` 用
`battle.stage.to_global(battle.cell_to_px(...))` 计算上报坐标，
但 `BattleScene._layout_board()` 里 `stage.scale = Vector2.ONE`、
`stage.position = -_camera_offset`，且**渲染路径另有位移**，
导致 `to_global` 结果与实际屏幕位置不一致。
**这是诊断上报与鼠标选格的坐标缺陷，不是战斗规则缺陷。**

## 影响与规避

- 影响：无法用鼠标点格子移动/选目标
- 不影响：菜单按钮、战斗推进、胜负判定、结算
- 规避：使用**项目已有的正常自动战斗入口**推进（不写 result、不改存档）

## 待办

修复方向：让 `_battle_cell_input()` 与 `cell_from_screen()` 严格互逆
（把 `stage` 的世界→屏幕变换取全，含相机 `_camera_offset`）。

## 追加复现（2026-11-20 17:00，War43 / battle 43 / scene 117）

同一缺陷在 War43 复现，且**黄忠散箭射击的目标格也无法点击**：

| 场景 | 数据 |
|---|---|
| battle id | **43**（War43） |
| scene | 117 江夏城外平原 |
| 当前单位 | 黄忠 id=13 |
| 黄忠 cell | (13,8) |
| 黄忠 `input_position` | **(919, 253)** ← 越界 |
| 可达格范围 | local x ∈ **[807, 975]**，y ∈ [197, 281] ← 全部越界 |
| 散箭目标 | cell (13,12)，`input_position` **(695,365)** ← 越界 |

### 点击复现（全部无效）
| 点击坐标 | 期望 | 实际 |
|---|---|---|
| (695,365) 散箭目标格 | 施放散箭 | 无变化，仍 `select_target` |
| (345,265) 画面可见青色格 | 黄忠移动 | 无变化，仍 `select_move`、cell (13,8) |
| 之前 War48 的 (368,195)/(306,243)/(212,393) 等 | 同上 | 全部无变化 |

### 键盘
`↓ + Enter` 在 `select_target` 下无效；`Escape` 可正常返回 `menu`。

### 确认正常的入口
- 菜单项点击：`射击技能`(502,201)、`移 动`(502,145)、`待 机`(502,285) 全部有效
- 技能弹窗条目点击：`散箭射击`(308,142) 可选中（state 正确变为 `select_target`）

→ **只有"战场格子"的鼠标命中失效**，菜单与弹窗均正常。这与 BUG-068 的限定一致。


---

## 根因（2026-11-20 17:10 定位）

`BattleScene._layout_board()` 里：
```gdscript
stage.scale = Vector2.ONE
_camera_offset.x = clampf(_camera_offset.x, 0.0, map_width  - 640)
_camera_offset.y = clampf(_camera_offset.y, 0.0, map_height - 480)
stage.position = -_camera_offset
```
`_camera_offset` 初始为 **(0,0)**，且**只有 `_advance_battle_camera()`
（鼠标贴边滚屏）会改变它**，没有任何"跟随当前行动单位"的逻辑。

战场地图 **800×600**（scene 49）> 视口 **640×480**，因此当行动单位
落在 `y > 480` 或 `x > 640` 时：

```
实测 battle 41 / scene 118：
  camera = [0.0, 0.0]           ← 未移动
  天翔 cell(21,23) input_position = (527, 897)   ← y=897 越界
  许褚 cell(27,18) input_position = (1143, 925)  ← 双双越界
```

`input_position = stage.to_global(cell_to_px)` 本身**是正确的**
（已扣除 camera=(0,0)），错的是 **camera 没有对准行动单位**，
导致画面里看不到该单位，鼠标自然也点不到。

## 修复（commit f4d7ca14e）

新增 `_focus_camera_on(unit)`，在 `_player_turn()` 每回合开始时调用：

```gdscript
var focus := cell_to_px(cell.x, cell.y)
var wanted := focus - BOARD_AREA.size * 0.5
_camera_offset.x = clampf(wanted.x, 0.0, maxf(0.0, map_width  - 640))
_camera_offset.y = clampf(wanted.y, 0.0, maxf(0.0, map_height - 480))
stage.position = -_camera_offset
```

- 不改 `stage.scale`（保持 1:1 原版像素）
- 不改边缘滚屏 `_advance_battle_camera`
- 不改菜单按钮 / 技能弹窗 / 非战斗输入
- clamp 边界与原逻辑一致

## 回归

| 探针 | 结果 |
|---|---|
| `battle_behavior` | **PASS**，snapshot/RNG 与修复前**完全一致**（确定性未变） |
| `aoe_self_centered` | **30/30 PASS** |
| `a04_a08_skill_data` | 40/40 PASS（本轮前次运行） |
