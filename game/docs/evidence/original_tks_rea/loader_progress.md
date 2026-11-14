# 当前发行版加载链还原记录

更新：2026-11-12。本记录只使用 source/真三国群侠传/TKS.exe 的字节及从它派生的载荷。没有使用 2013 程序、反编译代码或版本差分。所有步骤均为静态读取；没有运行原版 EXE/DLL，没有访问注册表。

## 样本与派生物

| 对象 | 字节数 | SHA-256 | 用途与限制 |
| --- | ---: | --- | --- |
| 原发行 TKS.exe | 602673 | aa20fbe42bb9a46564c0855e339f60a4cb66ebcb0f670f70a7fa4f1a31f7fd6a | 唯一输入，原文件未修改。 |
| 第一流 Security.dll | 65536 | c000978738a9c544fd3d2689bc8017dd42fdbf9428ae9183c8742baf34dd96c4 | Armadillo 保护层，非玩法代码；不要混淆同目录 image.dll。 |
| 程序信息 | 3449 | 4c4644fe169a04c8fb9b3c375853e7c1fd53d26f13738720aa87fb6025ae731f | 44 条长度前缀字符串及加密参数记录。 |
| 启动 BMP | 103720 | 80dfc1779df95d1803bb9c33862ac400b2e45a87212af847783a4b0cfc45c81d | 与 mode=2 的分配长度相符。 |
| 占位 PE scaffold | 1046528 | 6536d244e65aed6189d9fb5a9b6a52e19f6eb7f4c4d49c28e20c9e4612d81e2a | .text 全为 58 占位，不能分析玩法；对该哈希的未命中结果已归档。 |
| 离线回填 PE | 1046528 | 56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23 | 根据 406271 和 405FA8 回填 .text 与入口两字节，供静态分析；未验证 Windows 运行兼容性。 |

## 原版代码链

外层 WinMain 406BB0 → 40562C 打开自身，406A4C(4) 给出 overlay 偏移 F000。406A4C(i) = uint32[40D084 + 4*i] XOR 48630311。本样本 i=0..5 分别为 2、43B81F、403C362E、4013A8、F000、C7717FA1。后面的索引没有在这条路径使用，不推断其含义。

406139 的块格式：LE uint32 长度；bit31 表示不压缩，0 结束。非空块在参数4非零时先经 40438B 解密。压缩方法2走 404549 → 4024B0 → 401DF2/401E3F 算术及重复符号解码 → 402539 逆 MTF → 402618 逆 BWT → 402813 RLE。4011E6 更新 258 符号的频率：加1，右移越过严格较小频率，总频率到 3FFF 时所有频率向上取整减半。对应伪代码和汇编均在 index.json。

| 输入区间（结束偏移不含） | 读取方 | 结果 |
| --- | --- | --- |
| F000–17563 | 406492，cipher=0 | Security.dll，2块。 |
| 17563–17567 | 100026CA | uint32=7496，用于分配/边界；实际解码3449字节，不把它当块长度，也不声称它等于实际解压长度。 |
| 17567–17B79 | 100026CA → 10002900 | 程序信息，1块；10002900调用外层解压回调404549。 |
| 17B79–17B81 | 405B33–405B69 | mode=2的 flags=80000005、分配长度19528。 |
| 17B81–1D280 | 405BC6 → 406139，cipher=0 | 启动BMP，2块，长度等于19528。 |
| 1D280–25C58 | 405D27 → 406492 | 加密的占位PE，17块；不能跳过下面的回填。 |
| 25C58–9322D | 405E1A → 406271 | 代码回填流，15块；前10字节是目标地址、长度、原入口字。 |
| 9322D–93231（文件末尾） | 406271末次406139 | 额外空流终止符，全部输入消费完毕。 |

SetFunctionAddresses(100020AA) 把原版 403C40 构造、404318 销毁、404332 加密、40438B 解密、404549 解压和404EF4校验回调交给 DLL，并传入配置403C362E。GetProgramInfo(100053D3) 成功后将对象+1FC写给外层40DFAC。

程序信息的明文结构由100026CA/100023EB/10002458/1000243A支持：头部位标志、uint16长度程序名、8字节二元记录（双0结束）、44个uint16长度字符串，随后是uint32长度加密记录。程序名为 Shareware Example；此字符串是原始保护层名称，不是游戏身份鉴定依据。加密记录从D45开始，首条40字节。

默认路径10003F9B → 10002F3F → 1000301A：DEFAULT 的404EF4原始CRC值23E4013A，与配置403C362E异或；构造14个DWORD，第一项为该异或值，后续为前项ROR2再异或。以其56字节小端序为key、31415921为seed构造cipher，每条记录解密1000次。首个DWORD与第二个DWORD互补才接受，当前样本得到payload key B704EB3D；40字节解码记录哈希见program_info_manifest.json。没有枚举或猜测key。

403C7B使用18个标准Blowfish P初值，但1024个S值由原版PRNG派生，不能直接调用标准Blowfish替代：40C1C0/4/8为100000000、10000、31415821，state=(state*31415821+1)%100000000，每输出字节取 (state//10000)*256//10000。key字节按MOVSX符号扩展后OR。40420E/4042C3/4043E4定义轮函数和解密；块内以两个小端DWORD读写，不足8字节的尾部不变。外层405C2C用4字节payload key和配置C7717FA1生成后续cipher。

406271的回填头为 destination=401000、size=E47BC（935868）、entry_word=44C7；流长度935878。将其后字节放入scaffold的.text（raw offset A00），再按405FA8把43B81F处的EBFE临时循环恢复为C744。此操作在副本里离线重现，未调用CreateProcess/WriteProcessMemory。

## 复用与验证命令

从仓库根目录运行（输出目录必须不存在）：

    python3 tools/research/unpack_original_tks.py source/真三国群侠传/TKS.exe tools/research/workspaces/original_tks/artifacts-new --loader-chain
    python3 tools/research/index_original_tks_evidence.py
    python3 tools/research/index_original_tks_evidence.py --check

解包脚本校验原样本SHA-256、拒绝覆写目录，manifest记录每块解密与各级解压哈希。解包产物保存在临时目录；复现脚本和manifest随仓库提交。Ghidra必须导入game_restored.exe；scaffold虽有PE节区/导入表，玩法地址仍是占位。

2026-11-14 已将原有工程完整迁入工作区：外层 `tools/research/workspaces/original_tks/loader-ghidra/TKS.gpr`，恢复玩法 `tools/research/workspaces/original_tks/ghidra/OriginalRestored.gpr`；派生样本同级 `artifacts/`。当前查询优先用 `corpus/` 全量缓存，命令见 [TOOLCHAIN](TOOLCHAIN.md)。缓存不得跨样本复用：先查index的target_sha256 + requested_address + function_entry。旧REA请求40118B、403B6E、403C4A实际返回入口4010AA、403ACC、403C40，索引已分列。headless和corpus结果没有REA Evidence ID。

## 后续清单

| 工作 | 状态 |
| --- | --- |
| 原版保护层和所有后续流可重复离线提取 | 已完成；记录样本、派生哈希和完整输入消费。 |
| A03奖励/回写、A10/A11技能分发的当前样本函数导出 | 已完成34个玩法入口导出，包含奖励、回写、技能、装备、清状态、队伍旗标；地址和未确认边界见[玩法后续记录](gameplay_followup.md)。 |
| 根据当前样本函数核对台账，修复有证据的复刻差异 | A03战后分配/饰品与A10确定差异已修；专项112条，A11/A18及普通奖励累积系数继续待核，不从参考样本直接移植。 |
| 工程回归与全量提交 | A10工程回归14/14通过、开窗113条；原战斗基线未修改，证据归档后提交。 |

重复离线恢复验证：再次运行完整链，Security.dll、scaffold、restored三者哈希完全一致；已有输出目录拒绝覆写、错误样本在创建输出前拒绝，详见 `headless/unpack_verification.json`。函数索引当前为64个headless请求（56完成、8未命中），旧REA39记录/38唯一Evidence单列。
