# 迁移到 Windows 11 — 完整步骤

目标：把这套开发环境搬到 Win11，让原版 `TKS.exe` 能实机运行，
从而取得运行时内存/随机序列/视觉节奏等**只有实机才能拿到**的证据，
用于推进工作区台账里剩余的「需实机」边界。

源环境（本机 Mac）已核实的事实：

| 项 | 值 |
| --- | --- |
| DSH 版本 | `0.2.2-rc.1` |
| Node | `v24.22.2`（nvm 安装） |
| pnpm | 通过 npx 调用（未全局安装） |
| 项目体积 | 16 GB（`.git` 5.6 GB + `game` 2.0 GB + `tools` 3.1 GB + `source` 2.7 GB） |
| DSH 配置 | 567 MB，其中真正需要迁移的约 15 MB |

---

## 阶段 0：先决条件

Win11 上需要：

1. **Node.js 24.x**（与 mac 的 v24.22.2 对齐，避免插件 ABI 差异）
   - 官网安装包或 `winget install OpenJS.NodeJS.LTS`
2. **Git for Windows**（含 bash，部分脚本用到）
3. **DeepSeek Harness 桌面版 0.2.2-rc.1** — 装好但**先别启动**

> ⚠️ 不要用 Node 18/20。本仓库的 MCP 服务依赖现代 ESM 特性，
> mac 上系统默认 node 是 v18 就是因为这个才专门用 nvm 装 24。

---

## 阶段 1：搬项目代码

### 1.1 选择搬运方式

| 方式 | 适合 | 注意 |
| --- | --- | --- |
| `git clone` | 只要代码和历史 | `tools/research/workspaces/` 被 gitignore，**不会跟过去** |
| 移动硬盘整体复制 | 要保留验证证据 | 约 16 GB；`wine_run/` 可先删除（9 GB 的无用副本） |

**推荐：先删掉可再生的体积，再整体复制。**

应该删（可再生产物）：

```
tools/research/workspaces/original_tks/validation/takeover_20261114/wine_run/game/   # 909 MB，原版副本
tools/ghidra_12.1.4.zip                                                             # 172 MB，已有解压版
```

### 1.2 gitignore 覆盖情况（已核实）

`.gitignore` 第 41 行 `/tools/research/workspaces/` 覆盖整个验证目录。
所以 `git clone` 之后，`tools/research/workspaces/` 需要**单独复制**才能保留证据。

### 1.3 路径敏感项

项目内没有 macOS 绝对路径硬编码（已扫描）。但 DSH 配置里有 6 处，见阶段 2。

---

## 阶段 2：迁移 DSH 配置

### 2.1 目标目录

Win11 上是 `%USERPROFILE%\.dsh\`（通常是 `C:\Users\<你>\.dsh\`）。

### 2.2 需要复制的文件（本包 `config/` 已备好）

| 本包文件 | 复制到 | 说明 |
| --- | --- | --- |
| `AGENTS.md` | `~/.dsh/AGENTS.md` | 全局约定 |
| `cordis.patch.yml` | `~/.dsh/profiles/desktop/` | **含凭据，勿提交到公开仓库** |
| `cordis.yml` | `~/.dsh/profiles/desktop/` | 空的 profile 根，可原样 |
| `package.json` | `~/.dsh/profiles/desktop/` | **含 link: 路径，需改** |
| `skills/` | `~/.dsh/skills/` | 技能目录 |

### 2.3 必须修改的 6 处 mac 路径

`cordis.patch.yml` 与 `package.json` 里有这些 mac 绝对路径，Win11 上不存在：

| 原路径 | Win11 改成 |
| --- | --- |
| `/Users/tianzuoxin/.nvm/versions/node/v24.22.2/bin/node` | `C:\Program Files\nodejs\node.exe` |
| `/Users/tianzuoxin/.nvm/versions/node/v24.22.2/lib/node_modules/rea-agents/scripts/rea.mjs` | rea-agents 在 Win11 的安装路径（若不用可整段禁用） |
| `/Users/tianzuoxin/.qoder-cn/plugins/cache/qoder-marketplace/Presentations/0.1.4/runtime/server.cjs` | 若 Win11 没有 Qoder 插件缓存，**整段删除** |
| `/Users/tianzuoxin/.qoder-cn/plugins/cache/qoder-marketplace/office-docx/0.4.0/runtime/server.cjs` | 同上 |
| `/Users/tianzuoxin/.qoder-cn/plugins/cache/qoder-marketplace/office-excel/0.1.2/runtime/server.cjs` | 同上 |
| `/Users/tianzuoxin/Desktop/sanguo/tools/godot-mcp/build/index.js` | `<项目根>\tools\godot-mcp\build\index.js`（需 npm install 生成 build） |

`package.json` 里的 link 依赖也要改：

```json
"@local/dsh-connect-workbuddy-fixed": "link:<新的 dsh插件 目录路径>"
```

原路径是 `/Users/tianzuoxin/Desktop/dsh插件/dsh-connect-workbuddy-fixed`（5 MB），
需要把这个目录也复制到 Win11 并更新路径。**如果 Win11 上不用 workbuddy，
把这条 dependency 和 bundles 里对应项一起删掉。**

### 2.4 凭据处理

`cordis.patch.yml` 内含 API key / token。建议：

- **不要**把它们提交到 git
- 迁移后按需重新填写（`cordis.patch.redacted.yml` 是脱敏版，可安全传阅）

---

## 阶段 3：逐个重建工具链

### 3.1 Godot（必须）

- 装 **Godot 4.7 Windows 版**
- 项目路径：`<项目根>\game`
- 验证：`godot --headless --path game --quit-after 5`

mac 上的路径 `/Applications/Godot.app/Contents/MacOS/Godot` 在 Win11 换成 `Godot_v4.7-stable_win64.exe`。

> DSH 的 godot-bridge 插件需要配置引擎路径，首次使用时会提示。

### 3.2 Ghidra（必须，用于逆向查询）

`tools/ghidra_12.1.4_PUBLIC/` 已在仓库里，直接可用。
**日常不需要启动 Ghidra**，用 corpus 缓存即可：

```powershell
python tools\research\original_tks_corpus.py status
python tools\research\original_tks_corpus.py show 0x40ebd4
```

### 3.3 Python（必须）

- Python 3.11+（与 mac 上一致）
- 装依赖：`pip install -r tools\TKSSuite\build\requirements.txt`
- 验证：`python tools\verify_scene_refactor.py --only editor`

### 3.4 MemoryBear（可选但建议）

mac 上跑在 Docker（8000 端口 + 5175 Web）。
Win11 需装 **Docker Desktop for Windows**，然后在 `MemoryBear\local-deploy\` 下
用同样的 `start.sh`（需要 Git Bash 或 WSL）。

**如果不搬 MemoryBear**：DSH 的 `mcp__memorybear__*` 工具会不可用，
但项目本身、台账、证据都不受影响。

### 3.5 本地服务（最难，逐项确认）

mac 上在跑：

| 端口 | 服务 | Win11 能否重建 |
| --- | --- | --- |
| 19803 | workbuddy 代理 | **需确认是否内网服务** |
| 19805 | sse_json_shim.py | Python 脚本，可直接跑 |
| 19806 | local_model_server.py | 需重下 fastembed 模型缓存 |
| 8000 | MemoryBear API | Docker |

> 19803 如果指向的是公司/内网服务，Win11 只要能访问同一内网就行；
> 如果它也是本机进程，需要找到它的源码和启动方式。

---

## 阶段 4：验收清单

在 Win11 上按顺序验证，每步通过再走下一步：

```powershell
# 1. 项目完整性
cd <项目根>
git log --oneline -3          # 应看到 dc0a8cb20 / 1939241eb 等
git status --porcelain        # 应干净

# 2. Godot 能跑
godot --headless --path game --quit-after 5

# 3. Python 工具链
python tools\research\test_original_tks_corpus.py    # 期望 7 passed
python tools\verify_scene_refactor.py --only editor map_generator script_command_lengths

# 4. DSH 启动
#    启动后应能看到 skills 目录里的技能、MCP 工具

# 5. 原版实机（核心目标）
#    .\source\真三国群侠传\TKS.exe
#    能进游戏 → 装 x64dbg → 开始采运行时数据
```

---

## 阶段 5：原版实机（这是搬家的真正目的）

Win11 上原版的关键优势（已在 mac 上核实）：

| 检查项 | 结果 |
| --- | --- |
| `TKS.exe` 架构 | PE32 i386 → Win11 WoW64 完整支持 |
| 导入 DLL | 仅 `KERNEL32/USER32/GDI32`，**无 DirectX** |
| 子系统 | GUI (2) |

所以兼容性风险很低，**不需要** dgVoodoo / DDrawCompat。

### 已知的坑

`TKS.exe` 是 **Armadillo 加壳**（二进制含 `ARM*.TMP`）。
壳有反调试：直接挂 x64dbg 可能被检测。对策：

1. 先用 **Cheat Engine** 附加（比调试器温和），做「找出是什么改写了这个地址」
2. 必要时用 **ScyllaHide** 插件隐藏调试器
3. 或者直接改壳的检测点

### 需要采的数据（对应台账 28 条「需实机」边界）

| 目标 | 地址/方法 | 用途 |
| --- | --- | --- |
| 共享时钟 | `0x4E7CD0` 读写 | 验证 30ms/60ms 提交节拍 |
| 刷新游标 | `0x755258`、`0x75526C` | 抓重入时的写入者 |
| 普通游标 | `0x755278`、`0x75528C` | 确认两组独立 |
| 随机数 | `0x452AC0` 调用点 | 取真实随机序列 |
| 小游戏间隔 | `0x4EAC6C` | 确认 30ms 与复位时机 |
| 战斗事务 | `0x4458B0` 断点 | 看状态队列真实顺序 |

---

## 回退方案

**原 Mac 环境保持不动**，直到 Win11 完全跑通。
如果 Win11 阶段 3 卡住（尤其 19803 服务），可以：

- 项目继续在 Mac 上推进（现有 61/61 回归可跑）
- 只在需要实机时才用 Win11

---

## 本包内容

```
tools/migration_win11/
├── README.md                      ← 本文件
├── config/
│   ├── AGENTS.md                  ← 全局约定
│   ├── cordis.patch.yml           ← 完整配置（含凭据，勿外传）
│   ├── cordis.patch.redacted.yml  ← 脱敏版，可安全传阅
│   ├── cordis.yml
│   ├── package.json               ← 含 link: 路径，需改
│   └── skills/                    ← 技能
└── scripts/
    ├── preflight.ps1              ← Win11 环境自查
    └── fix-paths.ps1              ← 批量替换 mac 路径
```
