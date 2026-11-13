# R04 脚本 PC 续播阶段记录

日期：2026-11-13

本阶段只依据 2002 原版发行数据、已有 REA 归档和 TKSSuite 文档；没有使用 2013 强化版逆向代码。

## 原版依据

- `tools/TKSSuite/docs/tksexe/script_command_mapping.md`：SCE 命令按 WORD 读取，命令 ID 和参数具有稳定长度。
- `tools/TKSSuite/docs/tksexe/script_engine_SCE.md`：`SetWait`、`WaitWalk`、`Nop` 等让出执行权的命令需要保存下一条 PC；`End(0)` 不推进链阶段。
- `game/docs/evidence/original_tks_rea/headless/game-00409618.json`：原版实体记录的 `raw[42]`/`raw[43]` 是 16 位字偏移语义的 `script_PC`/`saved_PC`，由实体级 wait/tick 门控使用。

## 本阶段实现

1. `game/features/story/script_runtime/ScriptVM.gd` 根据命令映射为 AST 节点生成稳定 WORD 游标：每个节点记录 `pc`、`next_pc`、条件正文和 Else 的范围。
2. `Nop`、`SetWait`、`WaitWalk` 在异步等待前保存下一条游标；普通同步命令结束后推进到 `next_pc`。
3. `game/features/world/map/MapScene.gd` 通过 `set_script_pc()` 同步 `EntityRecord.script_pc`、`script_saved_pc` 与 `raw[42]`/`raw[43]`，并在下一次实体脚本启动时从保存游标进入。
4. 从保存游标进入条件节点时，按游标所在正文/Else 范围恢复原先路径，不重新执行已完成的条件副作用。
5. 复刻端保留原版 `raw[44]` 的 DefUnit 索引语义，并另加运行时 `EntityRecord.script_define_id`。脚本启动时同时检查当前阶段解析出的 DefUnit 索引和 DEFINE ID；脚本被中止后只有在当前实体仍指向启动时同一 DEFINE 时才保留 PC。`SetNowDef`、读档或外部阶段切换导致索引/DEFINE 改变时清除旧 PC，避免将旧 AST 游标套到新阶段。
6. `SetWait` 现在读取 `MapScene.script_wait_remaining()`，以实体 d[3] 被 60ms 逻辑拍递减到 0 作为完成条件；没有 MapScene 宿主时才回退到墙钟等待。输入锁或模态界面暂停逻辑拍时，脚本等待也保持暂停。

## 明确边界

本阶段是**基于原版 WORD 长度的稳定 AST 游标适配**，不是原始 SCE 字节码逐字节恢复。当前 AST 仍由复刻端解析器执行；尚未证明所有原版 opcode 的真实字节偏移、异常中断点和跨存档字节级状态都与原版完全一致。因此 G5 继续保持 `partial`，后续仍需以原版 `script_PC` 运行样本核对逐 tick 保存、恢复和 `SetNowDef` 阶段回退。

## 验证记录

```text
SCRIPT_PC_PROBE PASS checks=25 errors=0
DYNAMIC_GATE_SCRIPT PASS checks=501 errors=0
STORY_GATE_888 PASS checks=3077 errors=0
STORY_GATE_1026 PASS checks=1252 errors=0
STORY_GATE_2429 PASS checks=85 errors=0
Scene regression: 24/24 passed
git diff --check: pass
```

### #1026 入口门控补充

场景 122 的原始 `tkmat` 记录显示 #1033 为 type-5 自动剧情实体，初始
`flags=0`、`cur_A=1`、`DEFINE=67698688`。原版劫狱战斗结束分支先执行
`Enable(1033)`，再由实体主循环调度 A 链；因此探针不能只调用
`MapScene._start_script()`，必须先恢复同一启用状态。直接启动时首个
`Redraw(10)` 将等待写入 #1033 的 `d[3]`，但未启用实体不会进入
`sub_409618` 的逻辑拍递减，表现为 VM 永久停在 `vms=[1033]`。补上原版
入口门控后，#1033 的走位、对话、门线、旗标、阶段和重挂载核对全部通过。

该结论来自 `game/assets/data/tkmat.json` 的 #1033 原始记录、
`game/assets/text/tkd_sc.txt` 中 `DEFINE 263258372` 的
`Enable(1033)` 以及 `DEFINE 67698688` 本体；没有使用 2013 强化版代码。

真实 `Main.tscn` 动态门上下文（`SANGUO_SCRIPT_CONTEXT_DEBUG=1`）确认：

- #822 开门 B 链 `DEFINE 19988737`：`chain=1, stage=2, pc=0, saved_pc=-1`，以 `End(2)` 结束后 `pc=-1`、B 阶段推进到 3。
- #822 关门 A 链 `DEFINE 78970880`：从 `pc=0` 启动并正常结束；跨场景重挂载后门线和 AStar revision 与当前状态一致。
- 场景自动链的 `End(0)` 实体仍可在后续逻辑拍重新启动，正常结束会清除 PC；中止恢复路径由 DEFINE 一致性守卫控制。

动态门完整输出仍归档在 `evidence/runtime_review/r04_dynamic_gate_script_probe_20261113.txt`；本阶段新增的 PC/逻辑等待断言入口为 `game/tests/script_pc_probe.tscn`。该改动仍是 AST 游标适配，不宣称原始 SCE 字节码逐字节恢复。
