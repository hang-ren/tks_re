# 原版 TKS.exe Ghidra 工具链

目标样本固定为 `source/真三国群侠传/TKS.exe`，SHA-256 `aa20fbe42bb9a46564c0855e339f60a4cb66ebcb0f670f70a7fa4f1a31f7fd6a`。不使用2013版本二进制或反编译代码。

## 先查已有证据

`index.json` 分列旧REA记录、headless函数和指令/引用/manifest。请求地址可能只是函数内部，必须同时核对target_sha256、requested_address、function_entry。旧REA的40118B→4010AA、403B6E→403ACC、403C4A→403C40已记录，不把请求地址当真实入口。

优先查 `corpus/addresses.sqlite3`，由 `tools/research/original_tks_corpus.py` 提供查询。日常查询只读本地缓存，不启动 Ghidra：

```sh
python3 tools/research/original_tks_corpus.py status
python3 tools/research/original_tks_corpus.py show 0x4400dc
python3 tools/research/original_tks_corpus.py show 0x4458b1 --view assembly
python3 tools/research/original_tks_corpus.py refs 0x9d7006
python3 tools/research/original_tks_corpus.py callers 0x4458b0
python3 tools/research/original_tks_corpus.py callees 0x4458b0
```

`show` 支持函数内部地址，按实际不连续的 `body_ranges` 定位，不把范围间的空隙视为函数。`refs` 默认查询指向该地址的引用，可加 `--direction from` 或 `--size`；输出保留 READ/WRITE/CALL/DATA/PARAM 等原始类型，不把非 READ/WRITE 引用猜成读写。壳和 Security 查询分别加 `--target loader/security`，外部符号可用 `EXTERNAL:0x3` 或完整名称查询。

完整文本可直接检索 `corpus/game_restored/functions/*.c`、`*.asm`。每个 `.json` 同时保留伪代码、汇编、当前元数据、来源、指纹、诊断和耗时。`warnings.json` 与 `failures.json` 分列；`complete` 只表示返回 C，警告仍必须核实。计算调用/跳转的位置及已知候选保存在 `computed_flows.jsonl`，不宣称间接目标已完整恢复。

SQLite同时提供独立 `quality` 标记（`bad_instruction`、`warning`、`unreviewed`、`external`），不把无警告等同已审核。告警表保留伪代码WARNING原文及工作区日志中的callback警告位置。`manifest` 的缓存/反编译计数只统计本次运行，`stored_legacy_records` 与总索引的 `legacy_records` 才是持久来源数量。

## 离线提取真实玩法代码

从仓库根目录运行，输出目录必须不存在：

```sh
python3 tools/research/unpack_original_tks.py source/真三国群侠传/TKS.exe tools/research/workspaces/original_tks/artifacts-new --loader-chain
```

脚本校验输入哈希，只静态读取，不执行EXE/DLL或访问注册表。`game_payload.bin` 是占位PE，其.text全为58；必须使用继续回填后的 `game_restored.exe`。恢复哈希应为 `56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23`。全部加载流和入口恢复依据见[加载链记录](loader_progress.md)。额外重复执行的哈希与拒绝测试保存在 `headless/unpack_verification.json`。

## 工作区持久路径

全部反编译资产统一保存在本工作区。2026-11-14 已从原临时目录复制并逐文件核验 SHA-256：

| 内容 | 路径（仓库根目录起） |
| --- | --- |
| 恢复玩法工程 | `tools/research/workspaces/original_tks/ghidra/OriginalRestored.gpr` |
| 外层壳及 Security 工程 | `tools/research/workspaces/original_tks/loader-ghidra/TKS.gpr` |
| 恢复PE、加载流及派生清单 | `tools/research/workspaces/original_tks/artifacts/` |
| 历史工程、按需输出及失败尝试 | `tools/research/workspaces/original_tks/legacy/` |
| 逐文件迁入校验 | `tools/research/workspaces/original_tks/migration_20261114.json` |
| 三份样本的统一缓存 | `game/docs/evidence/original_tks_rea/corpus/` |

工程的历史 `original_executable_path` 仍保留原导入路径；当前可复查样本由 manifest 的 `workspace_artifact_path` 指向工作区并核验哈希，不需要旧临时目录。数据库、样本及大体量生成文本被定向忽略但仍在工作区；脚本、清单、失败/警告表和索引摘要入库。

## 首次导出、续跑与定点刷新

`ExportOriginalTksCorpus.java` 一次遍历内部函数，独立枚举外部符号，导出全部内存来源的静态引用。驱动程序复用三份现有 Program，始终使用 `-process -noanalysis -readOnly`，并校验工作区样本 SHA。没有 `-import`，不重跑自动分析：

```sh
python3 tools/research/original_tks_corpus.py export --target all
python3 tools/research/original_tks_corpus.py build
python3 tools/research/index_original_tks_evidence.py
python3 tools/research/index_original_tks_evidence.py --check
```

上面的 export 用于首次建立或中断续跑，日常只查缓存。指纹覆盖函数体真实范围及字节、签名、局部类型和引用到的函数/数据类型；不变结果（含失败、超时）直接复用。指纹变化标为 `stale`，不悄悄覆盖旧证据。只有修正函数边界或类型后，才指定精确入口和原因，例如：

```sh
python3 tools/research/original_tks_corpus.py export --target game_restored \
  --refresh 0x4400dc --reason "记录实际完成的函数边界或类型修正"
```

这不是日常查询命令。旧记录进入 `history/`，刷新原因写入 `refresh_requests.jsonl`，进行中与结果写入 `attempts.jsonl`。首次迁入的124条玩法旧记录仅在样本、精确入口及完整汇编相同时复用，另9/13条属于壳/Security；旧记录没有类型指纹，`reuse_limit` 明确记录该限制，不倒填成旧反编译时已验证的类型。

导出及单独重建索引共享进程锁；JSON是规范记录，文本镜像的中断续跑可从JSON原样恢复，无需再次反编译。本机Python3.11.9与OpenJDK25.0.2已验证。索引边界回归入口：`python3 tools/research/test_original_tks_corpus.py`。

对于43B7FC，函数体枚举只有入口短块，连续范围另有既存 Capstone 证据；缓存忠实保存 Ghidra 识别的范围，不自行修边界或把短列表当完整控制流。未覆盖的可执行范围保存在 `uncovered_executable_ranges.json`，不能仅凭空隙判断是未识别函数。

## 工具限制

REA MCP仍报告Ghidra provider unavailable，Hopper未安装。仓库headless可独立工作，不改全局MCP配置；其输出不冒充REA Evidence ID。缺失GDI32/KERNEL32/USER32库不妨碍静态分析。离线恢复产物没有在Windows执行，不能据此声明运行兼容性已验证。
