# R06 原版编译器的分支 WORD 布局

日期：2026-11-14。仅使用工作区的2002原始 `DEFCMD.LST`、TKD和恢复样本全量缓存，没有重新反编译或运行原版。
样本身份见 [A21证据](../original_tks_a21_travel.md)。

## 原版链路

- `4030F0` 将TKD逐字节异或0xff恢复为文本。
- `402E88` 定位DEFINE并调用 `41425C`；后者建立输出流、调用 `4146A0`，最后写入 `0xffff` WORD终止字。
- `41335C` 从 `DEFCMD.LST` 读取Normal/Special/NoArg三段，按名称、参数数、opcode生成10字节表项。Special位于对象+0x3e8，NoArg位于+0x4b0。
- `4146A0` 解析DEFINE头和左花括号，`414CC4` 逐行调用 `414F64`；遇右花括号直接返回已编译长度，不生成闭合标记。
- `414F64` 普通命令写 `(参数数+1)` WORD；Special和NoArg块另写跳转长度占位，递归编译正文后回填“本条头部+正文”的WORD数。
- `DEFCMD.LST` 明确给出CheckFlag=61、3参数，Nop=15、0参数，End=0、1参数，Else=82且无参数。

最小例子：

```text
CheckFlag(1,2,3){Nop}Else{Nop}End(0)

WORD offset  0  1  2  3  4   5   6  7   8   9 10    11
value       61  1  2  3  6  15  82  3  15   0  0  ffff
```

CheckFlag头5 WORD，跳转距离6；Else头2 WORD，跳转距离3。End位于PC9，不是旧AST的PC7。
没有Else时不增加头部；显式空Else仍占两个WORD。嵌套分支累计相同头部长度。

`40EBD4` 在每次解释器入口清零 `755AAC`，每条命令前减1；条件**失败**才置2，跳至Else时该值减到1，进入Else正文。
成功分支不置2，到Else时值不大于0，按其长度跳过。Nop保存下一PC并返回；下次入口重置标志，因此保存于Else opcode的PC应跳过Else正文。
DSH初次报告把Delphi异常清理状态当成行号，并颠倒条件分支；以上结论由主代理逐段阅读汇编/C及原始命令文件后更正。

## 修复

- AST明确保留 `has_else`，使显式空Else可与没有Else区分。
- 新布局计入Else头，正文、下一命令、War/MiniGame分支恢复均使用实际WORD偏移。
- 恢复到Else opcode/头部时跳过其块，避免把成功分支出让后的PC当作Else正文。
- 新JSON快照记录 `script_pc_layout=2`。带复刻DEFINE字段但无布局标记的旧JSON按layout1续播，直到保存上下文结束。
- 旧JSON导出原生sav时只转换输出快照：当前PC按当前DEFINE，saved_PC按A链当前阶段DEFINE转换；不改正在运行的JSON游标。原生读档使用layout2。
- 不带复刻布局标记的历史native-only存档无法证明来自原版还是旧复刻；本轮不会凭数值猜测其来源。

## 验证与边界

`/tmp/sanguo_r06_else_red_20261114` 复现9项分支偏移/恢复错误。
`/tmp/sanguo_r06_else_v1_20261114` 为14/14，覆盖三个剧情门、75开场、禁用实体、Main存读档及山川图。
补入旧JSON到原生sav的当前/暂存PC转换后，`SCRIPT_PC_PROBE PASS checks=178 errors=0`；
包括显式空Else、嵌套War、Else头恢复、两种布局缓存隔离、JSON保留原游标和native转换。

本轮全工程 `/tmp/sanguo_r06_b04_full_20261114` 为33/36；两项历史战斗签名和新转换器的Node构造守卫失败。
转换器已改为实例化现有 `ScriptVM.tscn`；补验 `/tmp/sanguo_r06_else_native_v2_20261114`
为5/5，涵盖引擎导入、地图幂等、命令长度、架构守卫及SCRIPT_PC 178项。战斗基线未刷新。
已有命令长度检查仍逐项核对64条Normal/Special，Else布局由专项额外核对。

当前仍用AST执行，没有原版Windows逐拍中断样本；特殊命令错误出口、完整阻挡/中断调度、未知PC与发行版脚本补丁差异仍待验收。此次消除已确认的Else地址偏移，不将R06或G5标为全部完成。
