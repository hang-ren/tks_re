# R06 MenuTalk 等待刷新续修

日期：2026-11-14

## 原版依据

只查询工作区既有恢复样本缓存，未启动 Ghidra、未重新反编译、未使用 2013 强化版代码。

- `python3 tools/research/original_tks_corpus.py show 0x0040ebd4 --target game_restored`：opcode 7 调用 `FUN_0040b710`，返回后才将当前脚本 WORD PC 加 3。
- `python3 tools/research/original_tks_corpus.py show 0x0040b710 --target game_restored`：循环等待 `GetTickCount() - 4E7CD0 >= 0x3c`，认领共享时间戳后调用 `FUN_0040944c`，并在同一轮更新与绘制对话选项。
- 恢复样本 SHA-256 为 `56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23`。`40B710` 缓存记录 SHA-256 为 `553cad4be038a96b0c778a746087e1d9324688dfe587dc89ff392a246dd24b27`；`40EBD4` 缓存记录 SHA-256 为 `9cadbaa860021ea0361d3cb47a837a33ec9cd4e993e5ebfbd29e0721cfa9710a`。

## 复刻缺口与修复

`ScriptVM._menu_talk()` 会挂起等待选择；此时 `MapScene._process()` 因模态对话跳过普通地图派发，而原先的嵌套刷新只覆盖 TalkB。结果是 MenuTalk 等待期间其他实体冻结。

- `ScriptVM` 现在显式标记 MenuTalk 的刷新等待窗口。
- 普通实体拍挂起时，`MapScene` 每次共享逻辑拍只做一次受控的 40944C 等价派发；正在等待选择的 owner 不会重入，其他符合原版门控的实体继续处理。
- 该路径推进 TalkA 气泡寿命；TalkB 确认等待仍冻结 TalkA。Redraw 继续由其专用刷新循环驱动，不重复派发。
- `script_pc_probe` 覆盖等待标记、owner 门控、follower 派发、TalkA 到期、Redraw 专用派发不与普通 `_process` 重复，以及选择后的状态清理。

## 验证

- `SANGUO_SAVE_ROOT=/tmp/sanguo_menu_talk_refresh_20261114 Godot --headless --path game res://tests/script_pc_probe.tscn`：`SCRIPT_PC_PROBE PASS checks=1173 errors=0`。
- `python3 tools/verify_scene_refactor.py --output-dir tools/research/workspaces/original_tks/validation/r06_menu_talk_nested_refresh_full_v1_20261114`：完整回归 `41/41` 通过，无退出告警。
- `git diff --check` 通过。

## 场景 119 候选组合

直接读取原始派生数据 `assets/data/tkmat.json`、`assets/data/tkdefunit.json` 与
`assets/text/tkd_defines_sc.json` 后，用真实 `MapScene.enter()` 构建场景 119：

- #4009 的 flags 为 `0x7`，A 链当前/上限为 `1/5`。DEFINE `262734084`
  中 `MenuTalk(27445,3)` 位于包含 `Redraw(70)` 的后续分支之前，因此不能把它
  当成“该 owner 正在等 MenuTalk 时又进入自己的 Redraw”的证据。
- #4023 的 flags 为 `0x1`，A 链当前/上限为 `1/1`。DEFINE `263651584`
  含 `MenuTalk(27172,12)`，但 flags 不含刷新脚本门 `0x10000000`。
- `tests/r06_scene119_nested_gate_probe.tscn` 将这两条原始 DEFINE 顺序、
  场景实体和 flags 与运行时记录逐项比对；模拟 #4009 正在 Redraw、#4023
  已挂起 MenuTalk 的刷新轮次，确认二者的脚本派发 revision 都不增加。

随后对完整原始数据作只读筛查：

- TKMat 中设置 `0x10000000` 的实体只有 #2004（场景 6，flags `0x10000005`）；
  它的初始 A 链上限/当前值均为0，`script_pc=-1`，没有可启动的初始 DEFINE。
- 全部 `tkd_defines_sc.json` 中同时包含 `Redraw(` 与 `MenuTalk(` 的 DEFINE
  只有3条：`92078336`（实体#1405，flags `0x4`）、
  `143655169`（实体#2192，flags `0x10007`）和 `262734084`
  （实体#4009，flags `0x7`）。这三者均不带刷新脚本门 bit28；
  命令在同一 DEFINE 中按顺序串行执行，文本共现不表示嵌套执行。
- 该筛查覆盖发行版 TKMat 初始 flags、初始阶段/PC 与导出的 DEFINE 文本，
  没有覆盖从存档恢复的正 PC、运行中状态改写或原版 Windows 执行。

运行命令：

```sh
SANGUO_SAVE_ROOT=/tmp/sanguo_r06_scene119_gate_20261114 \
  /Applications/Godot.app/Contents/MacOS/Godot --headless --path game \
  res://tests/r06_scene119_nested_gate_probe.tscn
```

结果：`R06_SCENE119_GATE_PROBE PASS checks=17 errors=0`，无 Godot 错误日志。
场景119的原始 DEFINE 顺序与刷新门控均排除了该候选组合；全量初始数据筛查也未发现
能自然构成 Redraw→MenuTalk 的入口。探针构造的同时等待状态只用于检验门控。
存档恢复后的 PC、动态状态变化和原版 Windows 实机仍未覆盖，不能据此宣称所有运行态
都不存在刷新套刷。

## 仍开放

本修复只关闭 MenuTalk 普通地图等待期间的嵌套刷新缺口，不关闭 R06。发行版初始
TKMat/DEFINE 中没有找到自然的 Redraw→MenuTalk 入口；存档恢复与动态运行态仍待核。
刷新过程中再次刷新时的 `755258` 游标/寄存器覆盖、其余 `4E7CD0` 模态调用者、
原始字节码逐拍执行和原版 Windows 实机仍待核。
