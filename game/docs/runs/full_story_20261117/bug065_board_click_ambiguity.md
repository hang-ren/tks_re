# BUG-065（候选）：`select_move` 下点格子可能直接消耗行动，遥控端易误触

**发现时间**：2026-11-20 12:4x
**战场**：War53 第 3–4 回合
**性质**：**交互歧义**，非崩溃；对遥控端是真实困扰

## 现象

在 `state == "select_move"` 时，我按 `inspect.reachable` 报的 `input_position`
点击 `(16,13)` → 屏幕 `(487,269)`，期望「移动过去」。
实际结果：**天翔没有移动，回合被消耗**（active 转给孙权）。

## 代码依据（`BattleScene._on_board_click`）

```gdscript
"select_move":
    if _reachable.has(cell) and cell != active["cell"]:
        await _move_active_to(_reachable[cell])
        ...
        _moved = true
        _open_action_menu(active)
    else:
        var foe := _unit_at(cell)
        if not foe.is_empty() and not bool(foe["ally"]):
            if _grid_dist(active["cell"], foe["cell"]) <= 1:
                await _execute_attack(foe)        # ← 直接攻击，消耗行动
            else:
                hint_label.text = "距离太远，请先移动"
```

也就是说：**点到一个「不在 `_reachable` 里」的格子时**，
如果那里站着敌人且相邻就立刻攻击，否则只弹提示 —— 两种都不会移动。

于是当 `inspect.reachable` 是**上一帧**的数据、而棋盘状态已经变化时，
按旧坐标点击就会落进 `else` 分支，白耗一次行动。

## 影响

- 遥控端每次移动前都必须**重新 `inspect` 拿同一帧的 `reachable`**，
  且要确认目标格确实在列表里（我这次没有逐格核对，是操作失误）。
- 原版玩家用鼠标时，画面即时反馈（绿格高亮）不会踩这个坑，
  所以严格说**这是遥控流程的约束，不是游戏缺陷**。

## 处理

1. 记为**候选 BUG（遥控端流程约束）**，不改游戏逻辑。
2. 作战规程补充：**每次移动前必须在本帧 `reachable` 里精确匹配 cell 与
   `input_position` 再点**；点击后立刻 `inspect` 确认 `active.cell` 变了。
3. 若同一格在连续两帧 `reachable` 里都存在却仍不移动，才升级为真 BUG。

## 本轮实际损失

War53 第 3、4 回合各误耗一次天翔行动（未造成减员，天翔始终 841 满血）。
