# R04 `SetNowDef` 阶段语义核对

日期：2026-11-13

本记录只依据 2002 原版数据、已有 REA 归档和 TKSSuite 文档，不使用 2013 强化版逆向代码。

## 原版依据

- `tools/TKSSuite/docs/mat_editor/脚本加载触发机制分析.md` 的 `40B520.c:39-43`：`SetNowDef` 写入目标实体的 `cur_A`、`cur_B` 或 `cur_C`；写入值超过对应链的最大阶段时归零。
- `tools/TKSSuite/docs/mat_editor/Enable4292_触发机制分析.md`：三个链分别对应 `[33]`、`[34]`、`[35]`，阶段值按各自最大值环绕。
- `game/assets/text/tkd_defines_sc.json` 的 DEFINE `65601536` 含 `SetNowDef(0,2,1)`。实体 `#0` 是 `scene=-1` 的全局实体，因此 `#0` 不能被当作普通无效 ID 跳过。

## 本阶段修复

- `game/core/state/GameState.gd`：`set_entity_stage()` 不再跳过实体 `#0`，统一写入 `cur_a/cur_b/cur_c` 覆盖值。
- `game/features/story/script_runtime/ScriptVM.gd`：`_set_now_def()` 从“钳制到最大阶段”改为原版环绕语义：阶段小于 0、链长度为 0、或阶段大于最大阶段时写入 0；合法阶段原样保留。
- `game/tests/original_logic_probe.gd`：新增四项断言，覆盖全局实体、零长度链、超过最大阶段和合法阶段。

## 验证

```text
Scene regression: 3/3 passed
PASS original_logic
DYNAMIC_GATE_SCRIPT PASS checks=501 errors=0
```

动态门 #822 的开关脚本、`End(2)`、跨场景门线恢复和 AStar revision 回归未受影响。

## 原版 A 链阶段回退运行核验（2026-11-13）

新增 `tests/setnowdef_stage_probe.tscn`，从真实 `Main.tscn` 分别挂载场景 145、210、211，
执行原版 DEFINE：

| 实体 | 场景 | DEFINE | 结果 |
|---:|---:|---:|---|
| #1431 | 145 | 93782016 | `SetNowDef(-2,1,0)` 后 A=0 |
| #1694 | 210 | 111017984 | `SetNowDef(-2,1,0)` 后 A=0 |
| #1704 | 211 | 111673344 | `SetNowDef(-2,1,0)` 后 A=0 |

探针在真实 `ScriptVM → MapScene` 链上逐项检查：脚本结束、`raw[42]`/`raw[43]`/`raw[44]`
清零、运行时 `script_define_id` 清除、后续 1.2 秒逻辑拍没有以旧 DEFINE 重启，
以及重挂载原场景后 A 阶段仍为 0。原版 War 分支通过探针已有的无战斗 UI 自动胜利路径继续，
没有改动产品逻辑。

运行结果：

```text
SETNOWDEF_STAGE PASS checks=48 errors=0
```

这确认了当前实现的阶段回退/旧 PC 隔离边界；它仍不等同于原始 SCE 字节码 `script_PC` 的
逐字节恢复，G5 继续保持 `PART`。

## 尚未完成的边界

原版恢复记录 `game/docs/evidence/original_tks_rea/headless/game-00409618.json` 仍显示 `script_PC` 是原版 16 位字偏移。当前复刻的 `MapScene._run_auto_scripts()` 仍从 DEFINE AST 入口重新执行，尚未按 `script_PC` 做逐字节续播；不能把本阶段的阶段值修复表述为完整的原版脚本调度恢复。

下一阶段应先记录 `script_PC` 的初始化、递增、`wait`/tick 门控和跨实体保存边界，再实现最小可验证的续播路径，并用真实 `Main.tscn` 探针回归动态门脚本。
