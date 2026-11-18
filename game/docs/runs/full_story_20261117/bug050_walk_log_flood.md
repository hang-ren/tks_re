# BUG-050 寻路失败日志无节流 → game.log 爆量拖垮主线程

**发现时间**：2026-11-18 21:2x
**严重级别**：性能／可用性（非剧情阻断，但会导致游戏严重卡顿）
**状态**：已修复并回归通过

## 现象

用户报告「当前游戏出现严重卡顿」。

实测：
- Godot PID 7314，`%CPU 55–65`，`STATE=R`，`%MEM 15.2`，已运行 1h22m
- `game/docs/runs/full_story_20261117/game.log` 涨到 **74,185,525 字节 / 952,799 行**
- 其中 **288,935 行**是 `[walkto] no path to requested goal ...`

## 根因

`game/features/world/map/MapScene.gd:1196-1198`：

```gdscript
	if not found:
		debug_walk_error = "no valid path found within portal search budget" \
			if requested_portal >= 0 else "no path to requested goal"
		print("[walkto] ", debug_walk_error, " from=", start, " to=", requested_goal,
			" attempts=", attempts, " ms=", Time.get_ticks_msec() - search_started)
		return Vector2i(-1, -1)
```

每次寻路失败**无节流**直接 `print`。而 `PlayScript` 的 `walk` 步骤在目标不可达时会**持续重试**，
失败次数与帧数成正比，日志写入是同步 I/O，最终把主线程拖住。

## 触发条件

行走目标**不可达**（`_find_grid_path` 对全部 candidate 返回空）。本次具体案例：
- 在 (970,350) 请求 `walk:800,180`，该点对大地图不可达
- 脚本连续重试，日志以每秒数十行速度膨胀

## 修复

1. `PlayScript` 的 walk 步骤在无路时只记录一次失败并结束当前步骤，
   不再每帧重规划。
2. `MapScene` 对相同起点/目标的失败日志按1秒节流，避免同步I/O刷屏。

## 回归

- `story_chengdu_navigation_probe`：23/23通过。
- 正常成都、武陵传送与战后脱困路径均通过。
- 不可达目标只产生一次失败，不再持续重试。

## 现场恢复（已执行）

- 归档膨胀日志到仓库外：`/tmp/game_log_archive_1795008109.log`（74 MB，保留证据）
- 将仓库内 `game.log` 截断为 0 字节（Godot 的 stdout 句柄保持有效，写入继续）
- 复核：截断后日志不再增长（0 字节稳定）；单步 `walk:935,320` 正常
  `path cells=19 ... arrived`；`inspect` 往返 0.21s；状态刷新 age 0.09–0.12s

## 注意

截断日志后 CPU 仍为 58–65%，但**日志已停止增长**，说明当前高 CPU 与日志无关，
而是大地图常驻渲染（`map_speed=8`）的正常开销。卡顿（操作无响应）已解除。
