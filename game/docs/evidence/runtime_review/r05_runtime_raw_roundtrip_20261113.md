# R05 TKMat 运行态跨存档恢复

日期：2026-11-13

本阶段只依据 2002 原版发行数据、已有 REA 归档和 TKSSuite 文档；没有使用 2013 强化版逆向代码。

## 原版依据

- `tools/TKSSuite/docs/mat_editor/TKMat分析文档.md`：TKMat 为 6000 条、每条 96 DWORD 的 Frame1；`[1]` 是 scene_id，`[2]` 是 flags，`[3]/[4]/[5]` 是 wait/tick/累加器，`[10]/[11]/[13]` 是坐标/方向，`[42]/[43]/[44]` 是 script_PC/saved_PC/DefUnit。
- `tools/TKSSuite/docs/tksexe/save_system_runtime.md`：原版 `sav.N` 的 Frame1 原样保存 TKMat 实体表，Frame2 保存 BlockA、BlockB 与 WarPC；读档先恢复 Frame1，再按当前控制实体重挂载地图。
- `tools/TKSSuite/docs/tksexe/entity_map_event_system.md`：实体调度和脚本阶段状态直接读取 TKMat 运行态字段，不能只恢复静态地图记录。

## 本阶段实现

1. `GameState.capture_active_map_runtime()` 在保存及 Main 地图卸载边界收集当前 `EntityRoot.record.raw`，并同步坐标、方向、flags、wait/tick、PC、saved_PC、DefUnit、动画派生字段与 A/B/C 阶段。
2. 新存档的 native Frame1 以 `GameData.entity().raw` 静态表为底，不再写全零 TKMat；当前地图运行态覆盖对应实体槽位。
3. `load_native()` 清除旧槽位实体覆盖，从 Frame1 解码差异记录，恢复 runtime_raw 与具名状态；当前控制实体的位置和方向由 Frame1 恢复。
4. JSON 读档在旧 JSON 缺少 `runtime_raw` 时，从同槽位 `sav.N` 补入 Frame1 运行态；已有 JSON 扩展字段优先保留。
5. `MapScene` 在重建实体节点时应用 runtime_raw；主角保留本次进入场景传入的出生点/方向，脚本与动画状态仍从运行态恢复。全局实体 #0 的运行态跨场景保留。
6. Cha 角色在换装、转向和行走时同步 d52/d16/d17/d14 等派生字段，保证 Frame1 读档后的帧号仍落在正确方向组。

## 验证

命令：

```text
SANGUO_SAVE_ROOT=/tmp/script_pc_saves \
/Applications/Godot.app/Contents/MacOS/Godot \
  --headless --path game tests/script_pc_probe.tscn
```

结果：

```text
SCRIPT_PC_PROBE PASS checks=55 errors=0
```

新增断言覆盖：

- native save/load 的 Frame1 runtime_raw 96 DWORD 完整存在；
- wait=9、tick=2、PC=123、saved_PC=50、DefUnit=8；
- 坐标 `(321,456)`、方向 `7`、控制实体位置一致；
- JSON save/load 保留 runtime_raw 与 PC。
- 使用不同于静态表的 Cha 块保存后，真实 `MapScene`/`EntityRoot` 重挂载保留 PC、wait、位置和当前造型帧，避免重复 `SetChaPic` 将帧重置到 0。

同时通过：

```text
python3 tools/verify_scene_refactor.py \
  --only architecture maps map_behavior map_interaction original_logic --jobs 2
PASS editor
PASS map_generator
PASS maps
PASS architecture
PASS map_behavior
PASS original_logic
PASS map_interaction
Scene regression: 7/7 passed
git diff --check: pass
```

## 边界

G5 从“仅有静态覆盖”推进为“原生/JSON 运行态恢复已接入并验证”，但仍保持 `PARTIAL`：原始 SCE 字节码的所有异常中断点、实际发行版逐 tick 存档样本和原版运行中动态场景覆盖的完整统计仍需后续继续核对。当前实现恢复的是经原版字段布局证实的 TKMat 运行态，不宣称复刻端已经具备原始 SCE 字节码逐字节执行器。
