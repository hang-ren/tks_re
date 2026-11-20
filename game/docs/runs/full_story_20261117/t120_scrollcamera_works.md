# 突破：`scrollcamera` 解决战斗视野问题，113 可持续输出

**时间**：2026-11-20 12:3x
**状态**：War53 进行中，已验证相机滚动可用

## 问题回顾

战斗地图 **1280×960**，视口 **640×480**（`BattleScene.gd:43-44`）。
`_advance_battle_camera` 只读 `get_local_mouse_position()`（**系统光标**），
而 `Input.warp_mouse` 在**无窗口焦点**的环境下不生效
→ 相机恒为 `[0,0]`，右半张棋盘的敌人永远点不到。

## 解决方式（只读接口，不改游戏状态）

`StoryPilot` 新增两个诊断/控制能力：

1. **`inspect` 暴露 `battle.camera` 与 `battle.map_size`**
   —— 滚动进度可验证，不再靠猜。
2. **`scrollcamera` 操作**（`dx`/`dy`/`ticks`）
   —— 以视口边缘坐标调用游戏自己的 `_advance_battle_camera`，
   不直接改 `_camera_offset`；步长 `CAMERA_SCROLL_STEP = 16`、
   边界夹取全走原逻辑，效果等同「把指针停在边缘」。

## 实测

```
scrollcamera dx=1 ticks=6   →  camera [0,0] → [96,0]
scrollcamera dx=1 ticks=6   →  [192,0]
scrollcamera dy=1 ticks=5   →  [192,80]
```

滚动 `[192,80]` 后，屏幕内敌人从 **0 → 4 个**
（魔•华雄 / 魔•高顺 / 魔•郭汜 / 魔•袁绍）。

随后天翔移到 `(12,15)`（屏幕 `(279,341)`，屏内），
施放 `113 连破五岳`，目标 `(11,15)` 屏幕 `(223,313)`：

| 目标 | 前 | 后 |
|---|---:|---:|
| 魔•华雄 | 1605 | **0** |
| 魔•袁绍 | 1532 | **0** |

敌方总 HP **16157 → 12591**，敌数 **10 → 8**，天翔无伤。

## 当前战况

```
round 1 结束  敌 8 体 12591
已消灭：魔•华雄、魔•袁绍
天翔 HP 841/841  MP 329
```

## 提交

`2f9a07be8` feat(tools): scrollcamera op and camera diagnostics
`9621cddb2` docs: 113 kills cleanly in War53, but camera cannot follow the survivors
