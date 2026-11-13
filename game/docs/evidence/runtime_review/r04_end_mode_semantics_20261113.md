# R04 End 模式语义核对（2026-11-13）

## 结论

原版 TKD 文本中的负数 `End(-1)`、`End(-4)` 是 16 位无符号脚本参数的有符号显示，不是独立的负模式：

- `End(-1)` → `0xFFFF` → 原版模式 `1`，A 链递增；
- `End(-4)` → `0xFFFC` → 原版模式 `4`，A 链清零；
- `End(0)` 保持模式 `0`，只结束当前块并恢复 saved PC。

## 原版依据

- `tools/TKSSuite/docs/mat_editor/TKDefUnit链式组织分析.md` 第 2.1 节把 `0xFFFF/0xFFFC` 明确列为模式 1/4，并对应 `cur_A += 1` / `cur_A = 0`。
- `tools/TKSSuite/mat_editor/mat_script_desc.py` 的 `SCRIPT_CMD_DESC['End']` 对文本 `-1/-4` 分别归类为“A 链递增 / A 链重置”，与 `40EBD4.c` 的 `uint16` 参数解释一致。
- `tools/TKSSuite/docs/tksexe/script_engine_SCE.md` 第 6 节记录正模式 1..6 的 A/B/C 链推进和清零，`End(0)` 不递增。

原版数据样本：

| 实体 | DEFINE | 原文 | 预期链影响 |
| --- | ---: | --- | --- |
| #21 | 1376256 | `End(-1)` | A 链模式 1；`cur_A=1/max_A=1` 时环绕到 0 |
| #34 | 2228224 | `End(-1)` | A 链模式 1；`cur_A=1/max_A=1` 时环绕到 0 |
| #43 | 2818048 | `End(-4)` | A 链模式 4；只清零 A，不修改 C |

## 复刻修复

`game/features/story/script_runtime/ScriptVM.gd` 在 `End` 命令边界把 `-1..-6` 解码为模式 `1..6`；未知负值保留原值，避免把非法模式静默转换。`MapScene._advance_script_stage()` 只接收已经解码的原版模式，不再把 `-1` 当作“仅完成 type5”或把 `-4` 错映射到 C 链。

## 验证

真实 Godot 探针：

```text
SANGUO_SAVE_ROOT=/tmp/end_mode_saves2 \
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game \
tests/end_mode_semantics_probe.tscn
END_MODE_SEMANTICS PASS checks=24 errors=0
```

探针同时验证了 ScriptVM 的 `End` 边界、三个原版 DEFINE 文本、#21/#34 的 A 链环绕，以及 #43 的 A 清零/C 保持。该探针是静态原版数据 + 真实 ScriptVM/MapScene 逻辑验证，不声称替代原版发行版逐帧运行捕获。
