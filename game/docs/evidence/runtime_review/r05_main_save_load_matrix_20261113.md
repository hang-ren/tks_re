# R05 Main 存档读档场景矩阵

日期：2026-11-13

复用 `tests/main_save_load_probe.tscn`，通过真实 `Main.tscn` 的 `GameMenu` 保存/读取入口，对 6 张代表性地图分别验证 JSON 和 native-only 两条路径。每张地图 75 项断言，共 450 项。

| 场景 | 覆盖用途 | JSON/native-only | 结果 |
| ---: | --- | --- | --- |
| 0 | 开场/全局实体 | 75 | PASS |
| 6 | 普通探索/晶矿链 | 75 | PASS |
| 75 | 八阵图相关地图 | 75 | PASS |
| 122 | 劫狱剧情地图 | 75 | PASS |
| 139 | 剧情分支地图 | 75 | PASS |
| 179 | #761/#762 所在场景 | 75 | PASS |

每张图都验证：JSON 与 native 存档生成、场景与控制实体、主角位置/方向、非主角实体位置/方向、wait/tick、`script_PC/saved_PC/DefUnit`，以及删除 JSON 后由菜单 native fallback 重新挂载地图。

## 汇总

```text
scene 0   MAIN_SAVE_LOAD_PROBE PASS checks=75
scene 6   MAIN_SAVE_LOAD_PROBE PASS checks=75
scene 75  MAIN_SAVE_LOAD_PROBE PASS checks=75
scene 122 MAIN_SAVE_LOAD_PROBE PASS checks=75
scene 139 MAIN_SAVE_LOAD_PROBE PASS checks=75
scene 179 MAIN_SAVE_LOAD_PROBE PASS checks=75
```

退出时每次仍有既有的 `ObjectDB` 清理警告，但没有保存/读档断言失败。该矩阵提高了 H4/H5 的真实入口覆盖，不能替代 206 张地图全量运行与发行版动态脚本逐拍覆盖。
