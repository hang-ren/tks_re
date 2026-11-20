# BUG-064【误报·已关闭】：屏外坐标是相机视野外的真实棋格

**发现**：2026-11-20 12:0x，War53 第 3 回合
**终判**：**误报，从有效缺陷计数中排除。项目代码无缺陷。**

## 我最初的错误判断

我把 `inspect` 报出的 `targets.input_position = [751,337]`（视口 640×480）
当成「坐标换算越界 bug」。**这是错的。**

## 真实机制（代码已核，保留为证据）

```gdscript
var map_width := 1280                 # BattleScene.gd:43
var map_height := 960                 # BattleScene.gd:44
const BOARD_AREA := Rect2(0, 0, 640, 480)

stage.position = -_camera_offset      # :713
_camera_offset.x = clampf(_camera_offset.x, 0.0, map_width  - BOARD_AREA.size.x)
_camera_offset.y = clampf(_camera_offset.y, 0.0, map_height - BOARD_AREA.size.y)
```

战斗地图 **1280×960**，视口 **640×480**。
`inspect` 的 `input_position` 是 `stage.to_global(cell_to_px(...))`，
相机偏移为 0 时，右/下方的棋格自然落在 640×480 之外 —— **这是正确行为**，
表示「该格在当前镜头视野之外」，而不是坐标算错。

## 原版相机滚动（`_advance_battle_camera`）

```gdscript
if _state == "idle" or not BOARD_AREA.has_point(mouse_pos): return false
if mouse_pos.x >= BOARD_AREA.end.x - 1.0: direction.x = 1.0
if mouse_pos.y >= BOARD_AREA.end.y - 1.0: direction.y = 1.0
var step := CAMERA_SCROLL_SHIFT_STEP if Input.is_key_pressed(KEY_SHIFT) else CAMERA_SCROLL_STEP
# CAMERA_SCROLL_STEP = 16, CAMERA_SCROLL_SHIFT_STEP = 24
```

指针停在视口右/下边缘就持续滚动。**这就是原版看远处棋格的方式。**

## 保留：工具侧限制（不是项目 bug）

`tools/story_play.py` 只有 `click`，没有纯指针移动。
`click` 会同时落下按键，所以遥控端没法「只把指针停在边缘滚屏」。

已在 `StoryPilot.gd` 增加 `mousemove`（只 push `InputEventMouseMotion`，
`button_mask = 0`）。这是**控制工具能力补齐**，不是修游戏缺陷；
按用户要求限定最小范围，重启后单独验证，不在战斗中热改。

## 战斗中的对策

只用**当前镜头内**（`x<640 && y<480`）的可达格与目标；
够不到就让敌人靠近，不用边缘点击试探（会误消耗行动）。
