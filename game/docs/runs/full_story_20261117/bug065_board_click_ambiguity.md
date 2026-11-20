# BUG-065【阻断·已定位到几何】棋盘右半的邻格必落在指令菜单矩形内

**时间**：2026-11-20 13:0x
**战场**：War53 第 3–6 回合
**状态**：根因已缩小到「菜单矩形与棋盘邻格重叠」，待 `cellprobe` 实证

## 复现（严格同帧）

```
state: select_move, active: 天翔, cell [13,13], camera [320,208]
reachable 含 [16,13] → input_position [487,269]
点击 (487,269) → 天翔未移动，active 转 孙权，round 仍为 5
```

同一帧内另一格 `[13,12] → [375,157]`，点击后**成功移动**。

## 坐标换算已完全排除

22 个 `reachable` 点最小二乘，零偏差：

```
px = 319 + 56*(cx-cy)   = 639 - camera.x + 56*(cx-cy)
py = -543 + 28*(cx+cy)  = -335 - camera.y + 28*(cx+cy)
```

`cell_from_screen(487,269)` 手算回到 `[16,13]`，与 `cell_to_px` 互为逆运算。**映射是对的。**

## 几何重叠（新发现）

原版指令菜单矩形（`BattleCommandMenu.gd:3`，出自 `sub_452658`）：

```gdscript
const ROW_HEIGHT := 28
_draw_panel(Rect2(434, 129, 136, commands.size() * ROW_HEIGHT))
```

6 项时占 **x 434–570, y 129–297**。

而 War53 里李傕在 `(16,11)`，它周围**所有**一格/两格邻位的屏幕坐标：

| 邻格 | 屏幕坐标 | 是否在菜单矩形内 |
|---|---|---|
| (16,12) | (543,241) | **是** |
| (15,11) | (543,185) | **是** |
| (15,12) | (487,213) | **是** |
| (14,11) | (487,157) | **是** |
| (16,13) | (487,269) | **是** |
| (17,12) | (599,269) | 否（但超出 x 570） |

而**能成功点击**的格子全部满足 `x < 434`：

```
[13,12] (375,157) ✓     [15,13] (431,241) ✓     [14,12] (431,185) ✓
```

→ **凡屏幕坐标落在菜单矩形内的格子，点击都不会到达 `_on_board_click`。**

## 已排除

- 坐标公式错 ×（22 点零偏差）
- `camera` 未计入 ×（公式含 `camera`，实测吻合）
- 过期 `reachable` ×（点击前同帧重新 inspect 并逐字段核对）
- `mouse_filter` ×（`BattleCommandMenu.tscn` 全为 2 = IGNORE，
  理论上不拦截；**正因如此才需要用 `cellprobe` 实测命中控件**）

## 下一步（按用户指示，不再试探点击）

已加入只读诊断 `cellprobe`（`x`,`y`）：

```json
{"cell": <cell_from_screen 结果>, "state": ..., "active_cell": ...,
 "in_reachable": bool, "camera": ..., "hovered_control": <gui_get_hovered_control().name>}
```

它**不派发输入、不改状态**，能直接回答：
1. `cell_from_screen(487,269)` 是否等于 `[16,13]`；
2. 该格是否在 `_reachable` 里；
3. 该坐标上 GUI 命中的控件是谁（若是菜单，坐实遮挡）。

`hovered_control` 需要真实光标，可能为空；此时改用 `hover` 字段
（`_update_battle_hover` → `overlay.hover`）配合 `mousemove` 交叉验证。

## 本轮损失

War53 打到第 6 回合：消灭 4 体（华雄/袁绍/高顺/郭汜），
天翔 841 满血、MP 284，敌剩 6 体 9162 HP。
因移动失败浪费第 3/4/5 回合各一次行动。
