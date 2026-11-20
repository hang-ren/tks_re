# `cellprobe` 验证：映射与事件路径都正确，BUG-065 的「菜单遮挡」假设被推翻

**时间**：2026-11-20 12:4x
**新增只读诊断**：`cellprobe`（不派发输入、不改状态）

## `cellprobe` 返回

```json
{"ok": true, "cell": [...], "state": "...", "active_cell": [...],
 "in_reachable": bool, "reachable_count": n, "camera": [...],
 "hovered_control": "..."}
```

## 实测结果

War53 第 1 回合（camera `[0,0]`，`select_move`，14 个可达格）：

| 探测坐标 | `cell_from_screen` | `in_reachable` | `hovered_control` |
|---|---|---|---|
| (527,393) | `[12,14]` ✓ | true | `Battle` |
| (583,421) | `[13,14]` ✓ | true | `Battle` |
| (639,393) | `[13,13]` ✓ | true | `Battle` |

**三点结论**：

1. **坐标换算正确** —— 反解结果与 `reachable` 报的 cell 完全一致。
2. **`hovered_control` 始终是 `Battle`** —— 即 `Main.tscn` 里
   `UILayer/Battle` 下的 `BattleScene` 自身（`Main.tscn:47`）。
   **没有任何其它控件拦截**，`_gui_input` 就是这条事件该去的地方。
3. **x > 434 完全可以点击** —— 我用 `(583,421)` 直接点击，
   天翔**成功移动到 `[13,14]`**。

## 因此「指令菜单矩形 (434,129,136,28n) 挡住棋盘点击」的假设

**不成立**。菜单 `mouse_filter = 2`（IGNORE），`hovered_control`
也从未指向它。

## BUG-065 的现状

原先「同帧核对过的可达格点了不移动」的现象**本轮未能复现**：
本轮 3 次移动（含 x>434 的）全部成功。

可能原因：
- 之前那几次操作时，`_state` 恰好不是 `select_move`
  （例如点击落在菜单项上导致切进 `menu`），而 `inspect` 的快照略早；
- 或点击时正处在回合切换的瞬间。

**处置**：BUG-065 降级为「未能复现，保留监控」。作战规程改为：
**每次移动前先 `cellprobe` 期望坐标，确认 `cell` 与 `in_reachable`，
点击后再 `inspect` 确认 `active.cell` 变化**。本轮按此规程执行，
移动零失败。

## 本场战果（War53 重新开打）

| 回合 | 动作 | 结果 |
|---|---|---|
| 1 | 移到 `[13,14]` → 113 打华雄 `[11,14]` | **华雄 1683 → 0、袁绍 1772 → 0**；天翔被反击 841→535 |
| 2 | 强疗术自愈 | 天翔 535 → **841**，MP 329→289 |

敌方 10 → **8 体**，总 HP 15876 → **12936**。
