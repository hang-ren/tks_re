# R05 真实 Main 菜单存档与读档验收

日期：2026-11-13

本阶段只依据 2002 原版 `save_system_runtime.md` 与当前 Godot `Main.tscn` 入口验证；没有使用 2013 强化版逆向代码。

## 验证入口

新增 `tests/main_save_load_probe.tscn`，实例化真实 `app/main/Main.tscn`，通过 `GameMenu` 的保存/读取入口执行两轮：

1. 槽位 1：JSON 与 native 同时存在，走 `GameState.load_game()` 的 JSON 路径。
2. 槽位 2：保存后删除伴随 JSON，只保留 `sav.2`，走 `GameState.load_game()` 的 native fallback。

两轮都先修改主角和非主角实体的运行态，再保存；随后故意篡改内存中的场景、控制实体、位置和脚本字段，最后由菜单读档信号触发 `Main._on_menu_load_requested()` 和地图重新挂载。

## 验证结果

```text
MAIN_SAVE_LOAD_PROBE slot=1 route=json scene=6 player=0 entity=693 pos=(222, 518) pc=31
MAIN_SAVE_LOAD_PROBE slot=2 route=native scene=6 player=0 entity=693 pos=(235, 537) pc=32
MAIN_SAVE_LOAD_PROBE PASS checks=75 errors=0
```

75 项断言覆盖：

- JSON 与 native 文件均生成，槽位可被菜单索引；
- JSON 的场景、控制实体、主角位置/方向和非主角 96 DWORD `runtime_raw`；
- native Frame1 的非主角位置、方向、wait/tick、`script_PC/saved_PC/DefUnit`；
- 菜单读档后真实 `Main.tscn` 重挂载到保存场景；
- 控制实体、主角出生点与方向恢复；
- 非主角实体重新挂载后恢复坐标、方向、wait/tick、`script_PC/saved_PC/DefUnit`；
- 删除 JSON 后 native-only 读档仍通过同一菜单入口恢复以上状态。

## 边界

这项验收把 H4/H5 从“仅有 GameState/MapScene 探针”推进到“真实 Main 菜单往返已验证”。当前仍未覆盖全部 206 张地图、所有发行版动态脚本中断点，以及原始 SCE 字节码逐字节 PC 恢复，因此 H4/H5 不宣称全量完成。
