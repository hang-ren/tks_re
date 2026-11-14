# 《三国群侠传》Game 重制工程 — 工作区约定

本文件是 Qoder 记忆（`~/.qoder-cn/memory/` 与工程 memory）迁移到 DeepSeek Harness 后的等价物。
按主题分节，每节保留原记忆的「结论 / 为什么 / 怎么用」。

## 使用者与工作方式

项目负责人从零重制 2002 年的《三国群侠传》(TKS)，使用 Godot 4.7，工程在 `game/`。同时持有原版游戏数据与一整套逆向工具/文档，能够随时对照原始二进制与资源核对结论。

- 用中文交流；游戏内 UI 文本用中文（原始资源中出现繁体，如 移動 / 攻擊 / 獲得）。
- 对原作极熟：截图里错误的精灵、错误的菜单位置、非原版布局，一眼就能看出来。
- 以验收的方式评审：给出具体的视觉/数据缺陷，而不是泛泛的意见。
- 常会追问某个结论**是否真的验证过**（"大地图移动、碰撞区域是否核对"、"粒子特效有没有高清处理过"）。要用证据回应，不要只给保证。

## 保真原则（最重要的一条）

重做任何原版元素（战斗指令菜单、精灵/动画块、结算画面、布局）时，必须从**实际的原版资源 + 驱动它的逆向记录**推导。不要臆造偏移表、猜映射、做"差不多"的近似。

**为什么：** 已经有三处实现因为"没有参考原作"被打回：战斗指令菜单、NPC 攻击/施法时角色变成*别的*角色、战斗结算画面。动画那次的根因是按"guild block = char id + N"这类猜的表；真实链路是 `WarPC[525] → TKKon.tkact_id → TKAct` type-1 层 `jvg_block`。菜单那次的原始几何是 `sub_452658` 里硬编码的矩形 `(434, 129, 136, 28*n)`；结算画面的背景就是随游戏发行的 `lm.gxp`。三处其实一直都有忠实可用的原始依据。

**怎么用：** 动手前先定位原版资源（JVG/GXP/GRP 帧或数据记录）和选择它的反编译常量/表，再对照逆向材料里的参考截图。只有在确实不存在原版数据时才允许近似，并且要**明确说出来**。完成前用截图做视觉核对、用数据比对（例如表里每条记录都能解析到预期的块），再报告完成。

## 原版资料在哪

实现或"修"任何需要贴合原版的东西之前，先查这些：

- `tools/TKSSuite/docs/` — 逆向文档库，按子系统组织。战斗相关最常用的：`tksexe/`（battle_init_and_wardata、battle_menu_state_machine、battle_loop_and_rewards、tkact_record_structure、awt_awk_switch、animation_sprite_binding、sub_4400DC/sub_43E980 公式分析）、`warpc_editor/`（AwkJVG战斗武器精灵映射分析、战斗经验结算逻辑）、`item_editor/`（TKItem↔TKKon↔TKAct 链路）、`kon_editor/`、`skill_editor/`、`mat_editor/`。
- `tools/TKSSuite/docs/启动器补丁逆向核验进度.md` — 16:9 补丁工作的长日志；里面有原版战斗 UI 的具体常量（指令菜单矩形、结算页 `lm.gxp` 的绘制、幕布坐标）。
- `refs/screens/*.jpg` — 原版游戏截图，是视觉基准（如 `bili1.jpg` 指令菜单 + HUD、`bili2.jpg` 移动消耗浮层、`bili5.jpg` 技能名框）。
- `source/真三国群侠传/` — 原版 `.dat`/`.gxp` 文件；解出/解码的副本在 `game/assets/data/`（json + `data/raw/`）和 `game/assets/jvg/<Lib>/`（按块拆的 PNG 帧加 `manifest.json`）。
- `game/assets/gxp/lm.png` — 原版战斗结算页背景（640×480）。

解释决策时要引用具体的文档/常量。

## 反编译工作流（2026-11-14）

- Ghidra 工程、派生样本、反编译、汇编、引用、日志及索引统一保存在本工作区。恢复玩法工程在 `tools/research/workspaces/original_tks/ghidra/`，外层工程在 `loader-ghidra/`，样本在同级 `artifacts/`；历史临时输出已复制至同级 `legacy/`。不再打开 `/tmp` 工程或把临时目录作为证据存放处。
- 全量缓存位于 `game/docs/evidence/original_tks_rea/corpus/`，按 `game_restored`、`loader`、`security` 隔离样本。先用 `python3 tools/research/original_tks_corpus.py show/refs/callers/callees` 按地址查索引，再直接读 `functions/*.c`、`*.asm`、`*.json`。完整命令见该证据目录的 `TOOLCHAIN.md`。
- 复用现有工程并使用 `-process -noanalysis -readOnly`。日常查询不启动 Ghidra；只有修正函数边界或类型后，才以精确入口和修正原因显式 `export --refresh`。续跑跳过已有成功及失败结果，指纹变化标为 `stale`，旧版本留在 `history/`。
- 同时查 `failures.json` 和 `warnings.json`。`complete` 仅表示反编译器返回了 C，不代表函数边界、跳转表或语义已正确；外部符号无函数体，计算调用目标和未识别代码仍有覆盖边界。旧 `headless/` 与 REA Evidence ID 保留，不能跨样本复用缓存。

## 怎么真正跑起来验证

这个项目的视觉/行为验证都走游戏本体：`game/src/main/Main.gd`（主场景 `res://src/main/Main.tscn`）的调试入口读取 `SANGUO_*` 环境变量，无头或开窗驱动会话。

**为什么：** 独立探针（`godot --headless --script /tmp/x.gd`）解析不到本工程的 autoload 单例，会以 "Identifier not found" 挂掉；对使用 autoload 的文件跑 `--check-only --script` 同样如此，那类报错是预期内的、不是真问题。另外 `get_tree().paused`（比如菜单打开时）会冻结 `_process` 的 delta 累积，任何计时调试钩子必须在 pause 分支之外累加 delta。

**怎么用：** 用环境变量钩子启动真实工程来验证。已验证可用的开关：`SANGUO_BATTLE=<id>`、`SANGUO_BATTLE_AUTOPLAY=1`、`SANGUO_BATTLE_DEBUG=1`、`SANGUO_BATTLE_HOLD_RESULT=1`、`SANGUO_AUTO=1`、`SANGUO_PARTY=1,11`、`SANGUO_SCENE=<id>`、`SANGUO_SHOT=<path>` 配 `SANGUO_SHOT_DELAY=<sec>`、`SANGUO_EXIT_AT=<sec>`。截图是原生窗口尺寸（本机约 2626×1970），看图前先缩放。数据层面的检查要在游戏内钩子里打印，不要用脚本。长时间自动战斗到结算画面大约要 30–60 秒，截图延迟要按这个预算。

## 当前进度与待办

截至 2026-11-08，用户正在做战斗画面的截图验收。同一轮报出的三类缺陷都在改用原版派生数据后修好了：原版菜单矩形 434/129/136/28n、攻击块走 `WarPC[525] → TKKon → TKAct`、结算页基于 `lm.gxp`。

**怎么用：** 其余尚未核对的界面（技能/物品菜单、地图 UI、小游戏）一律当作**待查缺陷**，不要当作已完成。提下一步时，主动给下一轮保真核对（例如战斗内的技能/物品子菜单、大地图 UI），并用原版资源 + 逆向常量佐证。声称完成前先用截图确认。

### 第四轮：逻辑语义修正（2026-11-08）

这一轮修的是"实现存在但语义错位"的玩法逻辑（详见 `game/docs/FEATURE_AUDIT.md` 的 L2 段）。

**为什么：** 表面上通过的自检掩盖了两类真实缺陷：

1. `TKSSaveCodec` 把 `warpc_schema.py` 里的**字节偏移**当成了 word 索引（`W_CUR_HP=10` 应为 5、`W_EQUIP_ID=146` 应为 73、技能槽 164/172 应为 82/86）。因为读写是对称的，往返 `diff=0` 一直"通过"，但读出来的角色属性/装备全错。
2. 成长与结算把 `*_cur`/`max_hp` 当基数，导致装备加成每级复利叠加。

两者都只能靠**真实 sav.1 的原始字值**发现（char1 word2=36, w5=304, w7=304, w8=304, w73=301, w82..87=99/121/270/277/315/333）。

**怎么用：**

- 涉及 WarPC 字段时，文档偏移一律先 `/2` 转成 word 索引。空槽在"未入队=0 / 已入队=-1"两种写法间不统一，写回时**保持原字节**，只覆写有值的槽。
- 成长只作用于 `base_hp/base_mp` 与六维 `*_base`；`max_hp/atk/...` 一律由 `_apply_equipment_stats()` 从基础值重算。
- 技能状态机：`41E248` 学会写 20/30 并**向上游 ref 传播 weight**；`41E40C` 物品只把 1..19→10；`42234C` 装备 40→20/30、1..19→10；`422EF4` 卸下 20/30→40、10..19→1。
- 全局计数器编号：10=任务、11=特殊物品、12=胜、13=败、15=杀敌、16=灵魂、17=兽元（`COUNTER_*` 常量）。
- 自检方式：`SANGUO_SELFCHECK=1` 会打印真实 sav.1 的解码结果与 A/B/C 三段回写 diff，必须同时看**字段值合理**与 **diff=0**。

**尚未对齐（不要臆造）：** 技能强化等级（无原版依据）、`TKSkill.trigger_prob` 的 50/75 档语义、`TKSkill.turn_shift` 速度系数的接入时序。

## MemoryBear 部署

MemoryBear（红熊记忆系统）部署在 `~/Desktop/MemoryBear`，服务于本工程的代码逻辑/任务清单/剧情记忆。

- **启停**：`~/Desktop/MemoryBear/local-deploy/start.sh` / `stop.sh`（重启机器后需手动 start；Docker 容器自恢复）。日志在 `local-deploy/logs/`。
- **凭据**：`~/Desktop/MemoryBear/local-deploy/.secrets.env`（chmod 600，含 service API key、workspace id、管理员账号）。管理员 JWT 临时存于 `/tmp/mem_token`（会过期，重新登录 `POST /api/token`，JSON `{email,password}`）。
- **入口**：Web http://127.0.0.1:5175（admin@example.com / admin_password）；API http://127.0.0.1:8000；MCP http://127.0.0.1:8000/v1/mcp/memory。
- **本 Harness 接入**：已在 `~/.dsh/profiles/desktop/cordis.patch.yml` 注册为 `memorybear` 服务器（streamable-http，Bearer + `X-End-User-Other-Id: qoder-tianzuoxin`），工具 `mcp__memorybear__write_memory` / `read_memory` / `recall_coding_preferences`。
- **模型拓扑**：LLM=deepseek-v4.1-flash 经 workbuddy 代理（127.0.0.1:19803，强制 SSE）→ 本地适配层 19805（`sse_json_shim.py` 聚合为 JSON）；embedding=jina-embeddings-v2-base-zh(768d) 与 rerank=bge-reranker-base 由本地 fastembed 服务 19806 提供（`local_model_server.py`，模型缓存经 hf-mirror 下载）。
- **工作空间**：sanguo（neo4j 存储），默认记忆配置已激活，场景"在线教育"（可后续换成更通用场景）。

用户要求"记住/回忆"工程信息时优先用 `mcp__memorybear__*` 工具；服务异常时先跑 `start.sh` 并查 `local-deploy/logs/`。

## 本机工具链（Harness 侧）

- Godot：`/Applications/Godot.app/Contents/MacOS/Godot`，通过 `mcp__godot__*` 工具驱动（`mcp__godot__run_project`、`get_debug_output`、`stop_project` 等）。
- 逆向：`mcp__rea__*`（229 个工具，默认在配置里禁用；需要反编译/二进制分析时把 `~/.dsh/profiles/desktop/cordis.patch.yml` 中 `mcp-rea` 的 `disabled` 改为 `false`）。
