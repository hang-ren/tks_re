# BUG-064【已定级为非缺陷】：棋盘 1280×960 大于 640×480 视口，靠相机滚动

**发现**：2026-11-20 12:0x，War53 第 3 回合
**结论**：**不是 bug**。原版战斗地图大于视口，需要相机跟随滚动。

## 现象

`battle.targets` / `reachable` 会给出 `x=695`、`x=751` 这类超过 640 的坐标，
直接点击落空。

## 真实机制（代码已核）

```gdscript
var map_width := 1280        # BattleScene.gd:43
var map_height := 960        # BattleScene.gd:44
const BOARD_AREA := Rect2(0, 0, 640, 480)

stage.position = -_camera_offset     # :713  相机偏移移动整个 stage
_camera_offset.x = clampf(_camera_offset.x, 0.0, map_width  - BOARD_AREA.size.x)
_camera_offset.y = clampf(_camera_offset.y, 0.0, map_height - BOARD_AREA.size.y)
```

即地图 1280×960，视口 640×480，**要靠 `_camera_offset` 滚动才能看到另一半**。
`inspect` 报的是 `stage.to_global(cell_to_px(...))`，
所以相机没滚过去时，右/下方的格子坐标自然超出 640×480。

## 相机滚动的触发条件（`_advance_battle_camera`）

```gdscript
if _state == "idle" or not BOARD_AREA.has_point(mouse_pos): return false
if mouse_pos.x >= BOARD_AREA.end.x - 1.0: direction.x = 1.0
...
var step := CAMERA_SCROLL_SHIFT_STEP if Input.is_key_pressed(KEY_SHIFT) else CAMERA_SCROLL_STEP
```

**鼠标停在视口右/下边缘**（x≥639、y≥479）就会持续滚动，
每 tick 步长 `CAMERA_SCROLL_STEP = 16`。

## 对遥控端的影响（真正的问题）

`tools/story_play.py` **没有 `mousemove` 操作**，只有 `click`。
而 `click` 会同时落下按键，在战斗里会被解释成棋盘点击/菜单选择，
无法"只移动指针、不点击"地把相机滚过去。

→ 遥控端**够不到屏幕外的格子**，这是工具能力缺口，不是游戏缺陷。

## 待办（非阻断，记录在此）

给 `story_play.py` 增加 `mousemove`（只发 `InputEventMouseMotion`，不带按键），
使遥控端能像真人一样把指针停在边缘滚动相机。

## 本轮对策

先用屏幕内可达格作战，等敌人进入屏内再处理。
