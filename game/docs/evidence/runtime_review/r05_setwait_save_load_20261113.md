# R05 SetWait 跨存档续播验收

日期：2026-11-13

本阶段依据 2002 原版 `script_engine_SCE.md`、`save_system_runtime.md` 与 `sub_409618` 的既有逆向记录；没有使用 2013 强化版逆向代码。

## 验证入口

新增 `tests/main_setwait_save_load_probe.tscn`，实例化真实 `app/main/Main.tscn`，选择一个启用且有 A 链 DEFINE 的剧情实体，将该 DEFINE 临时替换为：

```text
SetWait(-2,6,6)
SetFlag(65432,1)
End(4)
```

探针在 `SetWait` 已经写入实体 d[3]、并将下一条 WORD 游标写入 `raw[42]` 后，通过真实菜单保存。随后破坏内存状态，经两条路径读档：

1. 槽位 3：保留 JSON 与 native，走 JSON 读档；
2. 槽位 4：删除 JSON，只保留 native `sav.4`，走 native fallback。

## 验证结果

```text
MAIN_SETWAIT_SAVE_LOAD_PROBE slot=3 route=json entity=1001 wait=6
MAIN_SETWAIT_SAVE_LOAD_PROBE slot=4 route=native entity=1001 wait=6
MAIN_SETWAIT_SAVE_LOAD_PROBE PASS checks=31 errors=0
```

两条路径都验证：

- 存档保存等待计数与 `script_PC=4`；
- 读档后实体仍启用，等待计数和 PC 恢复；
- `SetFlag(65432,1)` 在等待期间不会提前执行；
- 60ms 逻辑拍递减 d[3] 到 0；
- VM 从保存的下一条 PC 执行 `SetFlag`，不重放 `SetWait`；
- `End(4)` 完成后等待清零、PC 回到结束态。

## 结果

该验收补齐了 G5/H4/H5 之间的真实入口边界：运行态字段不仅被写入存档，也能在真实地图宿主重新挂载后重新接管逻辑拍和 AST 续播。原始 SCE 字节码逐字节 PC、发行版逐拍中断样本和全部动态脚本仍保持未完成边界。
