# 缺陷确认：站在门格上时 `walk` 无法移出（MapScene._portal_at + _walk_to 交互）

**时间**：2026-11-19 15:2x–15:3x
**性质**：**工具/驱动侧缺陷**（`_walk_to` 的门分支与 `_portal_at` 的脚底框重叠判定叠加），
不是存档数据损坏、也不是输入锁。
**复现**：重启后**仍复现**（旧 PID 41855 → 新 PID 49954 从 `p391_zhangjiao_ready` 恢复）。

## 现象

大地图 `#4345`（上黨入口，box `[1839,564,60,60]`）附近，
玩家停在 `(1880,627)` 后**任何 `walk` 都不产生移动**：

```
walk:1930,640   -> 位置不变（path cells=1）
walk:1900,620   -> 移到 (1901,629)   ← 这个点不在门格里，能动
walk:1880,605   -> 移到 (1880,627)   ← 到了门格附近就停
walk:1840,627   -> 不变
walk:1790,627   -> 不变
walk:1850,650   -> 不变
walk:1950,660   -> 移到 (1950,660)   ← 远离门格就能动
```

日志固定为：

```
[walkto] path cells=1 (1880, 627) -> (1880, 627) start_portal=4345 goal_portal=4345
[walkto] arrived at (1880.0, 627.0)
```

## 代码根因（两处逻辑叠加）

### 1) `_portal_at()` 用脚底框判定（MapScene.gd:1334）

```gdscript
func _portal_at(cell: Vector2i) -> int:
    var foot := Rect2(Vector2(cell) - Vector2(10, 8), Vector2(20, 16))
    ...
    if _trigger_rect(entity).intersects(foot):
        return entity.entity_id
```

`(1880,627)` 的脚底框是 `x 1870..1890, y 619..635`，
与 `#4345` 的 `[1839,564,60,60]`（x 1839..1899, y 564..624）
在 **y 619..624** 这一段相交 → 被判为「当前在 4345 门格上」。

### 2) `_walk_to()` 在 `requested_portal >= 0` 时只接受门内终点（MapScene.gd:1216-1233）

```gdscript
var requested_portal := _portal_at(requested_goal)      # 目标格所在的"门"
...
if requested_portal >= 0 and not portal_cells.has(endpoint):
    continue                                            # 非门内终点直接丢弃
if not candidate_path.is_empty() or candidate_cell == planning_start:
    goal = endpoint; path = candidate_path; found = true; break
...
_walk_path = path
if _walk_path.is_empty():
    return goal                                         # ← 判定"已到达"，不移动
```

`_find_grid_path(start, goal, true)`（第三参数 `stop_at_portal=true`）一旦
发现起点已经在门内，就返回**空路径**；`path` 空 + `candidate_cell == planning_start`
→ `found = true` → 直接 `return`，**完全不产生位移**。

### 叠加结果

站在门格里时，目标格又被 `_portal_at` 认成同一个门 → 永远走 `requested_portal >= 0` 分支
→ 永远返回空路径 → **无法用 `walk` 离开门格**。

## 为什么以前没暴露

之前每次进出门都是「从门外走进 → 传送生效」，落地就在新场景，
从不长时间停留在门格里。这次落地后停在 `(1880,627)`（脚底框擦到门盒下沿），
才踩中这个死角。

## 影响

- 不影响游戏本体：门本身逻辑正确（`armed` 要求先离开再进入，原版语义）。
- 影响自动化推进：一旦停在门格重叠区，`walk` 全线失效，
  只能靠「目标点远离所有门」的 `walk`（本次用 `walk:1950,660` 成功脱离）。

## 可行绕法（已验证）

给一个**明确不在任何门盒内、且路径不穿过门盒**的目标点，就能移动：

```
walk:1950,660    → 成功到达 (1950, 660)
```

## 待办

这只是驱动侧的探索缺陷，不影响本次剧情推进（已用上述绕法脱离）。
若后续频繁遇到，再给 `_walk_to` 加一条「起点在门内时忽略 requested_portal」
的收敛分支，并补回归。**本次先不改进游戏代码。**
