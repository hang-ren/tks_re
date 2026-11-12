# 原版 TKS.exe Ghidra 工具链

目标样本固定为 `source/真三国群侠传/TKS.exe`，SHA-256 `aa20fbe42bb9a46564c0855e339f60a4cb66ebcb0f670f70a7fa4f1a31f7fd6a`。不使用2013版本二进制或反编译代码。

## 先查已有证据

`index.json` 分列旧REA记录、headless函数和指令/引用/manifest。请求地址可能只是函数内部，必须同时核对target_sha256、requested_address、function_entry。旧REA的40118B→4010AA、403B6E→403ACC、403C4A→403C40已记录，不把请求地址当真实入口。

`tools/research/ExportOriginalTks.java` 已提供按精确入口批量导出；输出有完整伪代码、函数体汇编、状态及样本哈希，缓存命中会检查样本和请求地址。`ExportOriginalTksReferences.java` 保存全局引用与指令上下文，拒绝覆写输出文件。归档完成后运行索引生成器及--check。

## 离线提取真实玩法代码

从仓库根目录运行，输出目录必须不存在：

```sh
python3 tools/research/unpack_original_tks.py source/真三国群侠传/TKS.exe /tmp/sanguo-original-chain-new --loader-chain
```

脚本校验输入哈希，只静态读取，不执行EXE/DLL或访问注册表。`game_payload.bin` 是占位PE，其.text全为58；必须使用继续回填后的 `game_restored.exe`。恢复哈希应为 `56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23`。全部加载流和入口恢复依据见[加载链记录](loader_progress.md)。额外重复执行的哈希与拒绝测试保存在 `headless/unpack_verification.json`。

## 建立或复用 Ghidra 工程

仓库 `tools/ghidra_12.1.4_PUBLIC/support/analyzeHeadless` 与本机OpenJDK25.0.2已实测成功。首次导入恢复后的PE：

```sh
task_out=$(mktemp -d /tmp/tks-restored-ghidra.XXXX)
tools/ghidra_12.1.4_PUBLIC/support/analyzeHeadless "$task_out" OriginalRestored \
  -import /tmp/sanguo-original-chain-new/game_restored.exe \
  -analysisTimeoutPerFile 120
```

已存在的工程为 `/tmp/sanguo-restored-ghidra-v1/OriginalRestored.gpr`；程序名 `game_restored.exe`。无需重复导入或自动分析，已有入口先读归档。确有新地址时可复用：

```sh
tools/ghidra_12.1.4_PUBLIC/support/analyzeHeadless /tmp/sanguo-restored-ghidra-v1 OriginalRestored \
  -process game_restored.exe -noanalysis \
  -scriptPath /Users/tianzuoxin/Desktop/sanguo/tools/research \
  -postScript ExportOriginalTks.java /tmp/sanguo-restored-decomp-v1 0x41f784
```

上例入口已归档，日常应直接读取，不因示例重复反编译。对于43B7FC，函数体汇编枚举只有入口短块，连续范围另用Capstone保存；不要把短列表当成完整控制流。

```sh
python3 tools/research/index_original_tks_evidence.py
python3 tools/research/index_original_tks_evidence.py --check
```

## 工具限制

REA MCP仍报告Ghidra provider unavailable，Hopper未安装。仓库headless可独立工作，不改全局MCP配置；其输出不冒充REA Evidence ID。缺失GDI32/KERNEL32/USER32库不妨碍静态分析。离线恢复产物没有在Windows执行，不能据此声明运行兼容性已验证。
