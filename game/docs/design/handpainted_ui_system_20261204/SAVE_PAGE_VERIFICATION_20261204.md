# 存档/读档页专项验证（2026-12-04）

## 视觉与交互范围

- 仅调整 `GameMenuSavePage` 的手绘绘制分支；旧 `_draw_save_page()` 保留为回退实现。
- `GameMenuSavePage.ACTION_RECT`、`CANCEL_RECT`、`ARROW_UP_RECT`、`ARROW_DOWN_RECT`、`hit_test()` 及 `GameMenu` 存读档流程未改。
- 三页状态签只显示当前页码，翻页仍由原有上下箭头与滚轮/键盘处理。
- 当前存档页直接执行存档或读档，没有二次确认弹层；确认截图呈现真实按钮聚焦态，再由探针执行对应操作。

## 运行截图

截图由 Godot 4.7.2 开窗运行 `GameMenu` 场景生成，并统一保存为 640×480：

- `runtime_captures/save_populated_handpainted.png`：覆盖写入后的有效槽位和空槽。
- `runtime_captures/save_confirm_hover_handpainted.png`：覆盖写入前的存档按钮聚焦态。
- `runtime_captures/save_page_2_handpainted.png`：点击下翻箭头后的第二页。
- `runtime_captures/save_empty_page_3_handpainted.png`：第三页全空槽。
- `runtime_captures/load_confirm_hover_handpainted.png`：读档按钮聚焦态。
- `runtime_captures/save_cancel_hover_handpainted.png`：取消按钮聚焦态。

视觉探针命令：

```sh
SANGUO_SAVE_ROOT=/tmp/sanguo_save_page_visual_probe_20261204 \
SANGUO_SAVE_PAGE_SHOT_DIR="$PWD/game/docs/design/handpainted_ui_system_20261204/runtime_captures" \
Godot --path game --scene res://tests/save_page_visual_probe.tscn
```

结果：`SAVE_PAGE_VISUAL_PROBE PASS checks=24 errors=0 captures=6`。探针验证存档/取消/箭头命中矩形未变、按钮间隙无命中；通过真实菜单动作写入 slot 1、覆盖 slot 1、写入 slot 4、箭头翻页、取消存档页，并从 slot 1 读回银两 `23456`。

## 存档与菜单回归

- `menu_ui_fix_probe.tscn`：`MENU_UI_FIX PASS checks=79 errors=0`。
- `main_save_load_probe.tscn`：设置 `SANGUO_SCENE=82`、`SANGUO_NO_ENCOUNTER=1` 与隔离存档目录后，`MAIN_SAVE_LOAD_PROBE PASS checks=199 errors=0`；覆盖 JSON 保存、地图重挂载及“不再写原生档”。
- `menu_scene_probe.tscn`：仍以退出码 4 因历史语义基准差异结束。差异位于技能候选快照 `snapshot 1`、物品快照 `snapshot 4–9` 与装备候选快照 `snapshot 10–13`；没有改写基准。本轮另有 `menu_ui_fix_probe` 和 `main_save_load_probe` 通过，故此差异不作为本次视觉回归处理。

首次运行 `main_save_load_probe.tscn` 时未提供调试场景环境变量，`Main.tscn` 因而停留在标题态；在显式提供隔离启动场景后探针通过。未因此改动游戏启动逻辑。
