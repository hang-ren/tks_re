# BUG-065【阻断·已复现】：`reachable` 里的格子点击后不移动、反而消耗行动

**时间**：2026-11-20 12:5x
**战场**：War53 第 5 回合
**判定**：**确认是项目缺陷**（此前我按「遥控端约束」记的候选是错的）

## 复现步骤（严格按图）

1. `inspect` 取**同一帧**数据：

```json
state: "select_move"
active: 天翔   active.cell: [13,13]
camera: [320, 208]
reachable: 含 [16,13] → input_position [487,269]   ← 逐字段核对过
```

2. 点击 `(487, 269)`（就是该帧 `reachable` 里 `[16,13]` 的 `input_position`）。

3. 结果：

```json
state: "select_move"
active: 孙权            ← 天翔的回合被消耗
round: 5
```

**天翔没有移动，也没有攻击，回合直接过去了。**

## 坐标换算已排除

用该帧 22 个 `reachable` 点做最小二乘，得到零偏差公式：

```
px = 319 + 56*(cx - cy)      = 639 - camera.x + 56*(cx-cy)
py = -543 + 28*(cx + cy)     = -335 - camera.y + 28*(cx+cy)
```

22/22 完全吻合，且 `camera=[320,208]` 已正确计入。
→ **不是我算错屏幕坐标**。

## 已排除的其他可能

| 假设 | 结论 |
|---|---|
| 我用了过期 `reachable` | 否：点击前同一帧重新 `inspect` 并核对过 |
| 坐标公式没算 `camera` | 否：拟合 22 点零偏差，`camera` 已含 |
| 点到了敌人（`_on_board_click` 的 else 分支直接攻击） | `[16,13]` 在当前帧没有任何单位；且天翔未受伤、无攻击动画，是**回合被消耗**而非攻击 |
| 目标格是当前格 | 否：`[16,13] != [13,13]` |

## 与代码的矛盾

`BattleScene._on_board_click` 的 `select_move` 分支首条件是：

```gdscript
if _reachable.has(cell) and cell != active["cell"]:
    await _move_active_to(_reachable[cell])
```

`cell` 由 `cell_from_screen(pos)` 反解。既然坐标公式与 `cell_to_px` 一致，
反解理应回到 `[16,13]` 并命中 `_reachable`。**实际却走进了 else 分支
（或根本没到 `_on_board_click`）**，需要在运行时验证：

- `cell_from_screen((487,269))` 实际返回什么；
- `_reachable.has(...)` 的结果；
- 点击事件是否真的落到 `_on_board_click`（而非被别的控件吞掉）。

## 影响

遥控端**无法可靠移动天翔**：每次移动有概率白耗一回合。
War53 已因此损失第 3/4/5 回合各一次行动（天翔 841 满血，未减员，但输出被拖延）。

## 本轮损失

War53 打了 5 回合，只成功施放 2 次 113（消灭 4 体：华雄/袁绍/高顺/郭汜），
其余 3 个回合因移动失败被浪费。

## 下一步（按用户指示）

先用 hover 校准（`inspect` 的 `hover` 字段已加），
若仍不一致则定位 `cell_from_screen` 与事件投递路径，修复后回归。
