# 原版全量函数缓存

2026-11-14：复用已经自动分析的 Ghidra 工程，以 `-process -noanalysis -readOnly` 导出；没有重新导入、自动分析或执行原版。工作区根目录为 `/Users/tianzuoxin/Desktop/sanguo`。

| 样本 | 内部函数返回 C | 外部符号 | 已知静态引用 | 计算流位置 | 带警告函数 |
| --- | ---: | ---: | ---: | ---: | ---: |
| `game_restored` 恢复玩法 | 4,379 / 4,379 | 385 | 131,005 | 2,797 | 573 |
| `loader` 原发行外壳 | 187 / 187 | 106 | 7,274 | 296 | 21 |
| `security` 派生加载器 | 207 / 207 | 88 | 6,488 | 372 | 26 |

本批反编译器返回失败0、超时0；仍须阅读各样本的 `warnings.json`。恢复玩法的质量标记为572个 `warning`、1个 `bad_instruction`，其余3,806个 `unreviewed`。例如 `0043B81F` 返回的 C 以 `halt_baddata()` 截断，`0049C5E2` 有跳转表截断/无法归一化及读无效地址警告，分析日志中的原文和行号也已收录。它们不是已经正确恢复的函数。恢复玩法可执行区域中仍有163,145字节未归属函数，按 `uncovered_executable_ranges.json` 逐段确认，不能全部当成缺失代码；动态调用和原版实机行为也不由本缓存证明。

`index.json` 给出当前统计、样本及内容哈希；`addresses.sqlite3` 为可重建的地址索引。每个样本下有 `inventory.json`、`externals.json`、`failures.json`、`warnings.json`、`references.jsonl`、`computed_flows.jsonl` 和 `functions/<入口>.json/.c/.asm`。JSON保留原始诊断、实际函数范围及缓存指纹；类型/边界修正后的显式刷新保留 `history/`。

工程、派生样本和迁入哈希清单在 `tools/research/workspaces/original_tks/`。其他历史工程保存在 `legacy/`，未逐一证明身份的工程仅归档，不作为玩法来源。旧临时副本保留用于迁入追溯，后续不再打开。

DSH于2026-11-14再次复核：工程、派生样本、伪代码、汇编、引用、日志及索引的
当前读写路径均在`/Users/tianzuoxin/Desktop/sanguo`内；三份样本哈希匹配，
三份`failures.json`均为空。manifest中`original_executable_path`保留迁入前来源，
实际读取使用`workspace_artifact_path`，不将历史路径改写为虚假的原始来源。
“全量完成”只覆盖已经识别的函数，警告、未识别代码及动态调用仍按上述边界保留。

日常按地址检索、看调用关系、读取伪代码/汇编，无需 Ghidra。查询、续跑及定点刷新命令见[工具链](../TOOLCHAIN.md)。新增全量缓存与旧 `headless/` 请求分别计数，历史scaffold未命中保持原状。

验证见 [validation_20261114.json](validation_20261114.json)：7项索引测试通过；三份程序续跑共4,773条缓存命中、重复反编译0，记录集合哈希不变；人为中断一份伪代码镜像后从JSON恢复且哈希相同；三个工程数据库文件均与迁入时SHA一致。SQLite完整性检查、函数内部地址、全局引用、无符号栈地址及坏指令标记查询均通过。
