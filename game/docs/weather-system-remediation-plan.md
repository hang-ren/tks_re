# 天气系统整改方案（2026-11-27）

> 审查基线：`game/docs/weather-system-review-2026-11-27.md`、`game/docs/weather_review/review.json`
> 与同目录 7 张户外天候截图、3 张旧版粒子上屏截图。
>
> 约束：本方案与后续整改**不修改、不覆盖、不重命名、不重建**上述审查报告、`review.json`
> 与 `weather_review/` 截图；不提交 commit；不调整 `weather_balance.json` 的现有数值；
> 不删除旧 `WeatherOverlay` 资源与 22 项粒子基线。
>
> 本方案先落盘，再按 Phase 顺序实施；每个 Phase 完成后更新实现与测试，全部完成后只在
> `weather-system-review-2026-11-27.md` 末尾追加修复状态与最新验证记录。

---

## 1. 核对结论与风险排序

### 1.1 当前代码/数据事实（本次重新核对）

| 面 | 事实 | 证据 |
|---|---|---|
| 双天气状态 | `BattleScene` 同时维护 `_weather_state`（原版天变，入场 0）与 `_env_weather`（入场时抓一次时钟）。施放 152–157 只更新前者并 `Weather.force_weather`，后者整场不变 | `BattleScene.gd:132,135,305-306,3206-3215` |
| 旧持续倍数 | `WEATHER_BOOST` 仍是 ×2.0，用于通用伤害乘区；`rocket_damage` 在 `weather_state==1` 时再 ×2，`skill_flat_damage(137)` 在 `weather_state==1` 时再 ×2 | `BattleRules.gd:7-11,651-676,884-907`、`BattleScene.gd:2694-2696,2726` |
| 天变状态效果 | 152/153/156 的解除冰冻/燃烧、施加明镜**已经由 TKKon 通用入口实现**：`skill_kon_shape` 经 `WarPC._raw16[273+skill_id]` 取 TKKon，`shape.cure/ inflict` 在 `_resolve_skill_effects` 的 `status_queue` 走 `apply_skill_status/remove_status`，并沿用目标过滤、明镜免疫、状态免疫、概率与 RNG。152 变体 146/324/422/496 `remove_status_hi=128`，153 变体 147/325/423/497 `remove_status_hi=64`，156 变体 150/328/426/500 `inflict_status_hi=8192`。**不要**在施法入口再手写一遍 | `GameSkillCatalog.gd:205-235`、`BattleScene.gd:2787-2805`、TKKon 记录 |
| 154 场地动作 | 154 的「解除全场陷阱」目前未实现；40 点龙卷风由 TKKon 154 形状（`hp_damage 40`、全场 any）在通用伤害路径结算。157 的 200 点天雷由 TKKon 157 形状（`hp_damage 200`、排除中心）结算 | TKKon 148/326/424/498、151/329/427/501 |
| 陷阱 | 布设保存 `{cell, kind=skill_id-3, ally}`；触发统一 `maxi(1,30*kind)` HP 伤害，不读元素/天气。**kind 取值 1..6，不存在 kind 9**；skill 9（瘴氣陷阱）对应 kind 6。当前**没有** MP 损失或状态施加实现 | `BattleScene.gd:3713-3717,3902-3929`；6 个陷阱技能 4..9 的元素为 土/无/水/火/无/毒 |
| 命中 | `roll_damage(..., hit_bonus=0)` 只在普通技能伤害传入 `_weather_hit_bonus()`；普攻、先发制人、远程/近战反击、合击、殊死战全部用默认 0 | `BattleScene.gd:2736-2737,3098,3126,3144,3176,3832,3848,3856` |
| 治疗 | `_weather_heal_amount` 只接技能 `hp_restore` 两处；普通药品 `hp_heal`、移动自愈、针灸/精算治愈未接；MP 恢复不经过 | `BattleScene.gd:2144-2156,2536-2546,2647-2659,3932-3941,4425-4433` |
| 视觉 | `MapScene` 挂 `WeatherStage.tscn`（内部 `ParallaxBackground layer4` + `CanvasLayer layer5`）；`BattleScene` 无天气视觉。`Main.tscn` 把 `Battle` 放在 `UILayer=CanvasLayer(10)`，因此直接复用现行舞台的 4/5 层会被压在战斗根层下面 | `MapScene.gd:1095-1106`、`WeatherStage.tscn`、`Main.tscn:26-46` |
| 时钟 | `_process` 每秒 `advance_to`，`advance_to` 无条件 `save_state`；`save_state` 直接覆盖写 | `WeatherClock.gd:49-57,79-88,157-162` |
| 范围 | `_is_outdoor` 用室内关键字黑名单 + 默认 true；`NO_WEATHER_SCENES=["Black"]` | `MapScene.gd:179-186,512-544` |
| 元素表 | 350 条，43 条带元素（18 `damaging=true`、25 `false`、307 无元素）；`SkillElements.gd` 注释仍写 62/350 | `tkskill_elements.json`、`SkillElements.gd:4` |

### 1.2 trap skill_id / kind 对照（约束中的“kind9”需澄清）

| 技能 ID | 技能 | 元素 | 布设后 `kind` | 触发时现行效果 |
|---:|---|---|---:|---|
| 4 | 山崩陷阱 | 土 | 1 | `30×1=30` HP |
| 5 | 泥沼陷阱 | 无 | 2 | `30×2=60` HP |
| 6 | 漩渦陷阱 | 水 | 3 | `30×3=90` HP |
| 7 | 火焰陷阱 | 火 | 4 | `30×4=120` HP |
| 8 | 滾木陷阱 | 无 | 5 | `30×5=150` HP |
| 9 | 瘴氣陷阱 | 毒 | 6 | `30×6=180` HP |

结论：**kind = skill_id − 3，范围 1..6**。约束里“kind9 当前由代码表现为 MP 损失和状态”与现行代码不符；skill 9 是 kind 6，且当前只有 HP 伤害，没有 MP 损失、没有状态。整改以 TKSkill/TKKon 与 `_check_trap` 实际代码为准：

- 不新增 MP 损失、不新增状态、不虚构 HP 伤害；
- 对触发时**实际存在**的 HP 伤害应用当前有效天气的元素倍率（4/6/7/9 有元素，5/8 无元素不缩放）；
- 在文档和报告里标注“原版文案称瘴氣陷阱损失内力，复刻端未实现 MP 路径，因此 MP 是否受天气影响未决，且本次不对 MP 施加倍率”。

### 1.3 原版证据可得性

- 仓库内**没有**原始反编译 corpus/IDC/汇编导出；`原版/真三国群侠传/` 只有游戏二进制与数据文件，`sources/`、`hd/` 不含天气分支反编译。
- 因此 `WEATHER_BOOST[4]=[37,40]`（冰雪/毒气）与 `tkt_full.json` 天陰變文案 `[9,40,36]`（瘴氣/毒气/狂风）的冲突**无法在本次重新用静态反编译裁决**。
- 处理：把历史倍率表与文案映射**隔离为只读证据**（新脚本/常量，不参与运行时伤害），运行时不再有任何旧持续倍率；报告与方案中明确标“未决”。

### 1.4 风险排序

| 级别 | 风险 | 主要缓解 |
|---|---|---|
| P0 | 双状态导致一次施法两种天候、旧 ×2 与新 +% 叠加 | Phase 1：单一 `Weather.current_weather()` + 删除旧乘数 + 一次性动作只在一处触发 |
| P0 | 天变状态效果被误判为“未实现”而在施法入口重复手写，导致明镜/解冻/灭火重复结算 | Phase 1：删除手写状态循环，只保留 154 清陷阱；测试走真实 TKKon 对象 |
| P1 | 陷阱延迟结算 + 元素倍率 × 旧倍率叠加 | Phase 2：显式 effect mapping；触发时按当前天气只乘一次 |
| P1 | 命中修正只覆盖部分入口，改动随机次序会破坏原版逐位一致 | Phase 3：只给标准 `roll_damage` 传入 bonus，特殊分支零改动，固定种子断言 |
| P1 | 治疗统一后邻接分享重复放大、0 变 1 | Phase 4：先缩放一次再分享；`amount<=0` 原样返回；真实入口测试 |
| P1 | 战斗内复用舞台触发层级/输入遮挡 | Phase 5：舞台改为宿主无关的 CanvasItem 场景；按树序分层；逐帧输入与像素测试 |
| P2 | 场景范围改显式元数据漏掉既有户外 | Phase 6：从现行分类冻结全量清单 + 穷举测试；未知 fallback 保持户外 |
| P2 | 时钟每秒写盘/非原子写损坏 | Phase 7：只在边界/force/use_slot 写；同目录临时文件 + 原子替换 + 可观察失败 |
| P2 | 探针/文档数字过期 | Phase 8：实跑记录、覆盖报告、报告修复状态 |

---

## 2. 目标语义

1. **唯一有效天气**：`Weather.current_weather()`（`WeatherClock` 槽 0，`fixed_weather` 优先）是全局唯一事实源。`BattleScene` 不再保存入场天气副本；所有伤害、命中、治疗、移动、画面都读同一个来源。
2. **天变时序**：施放 152–157 时，在同一个动作内：
   1. 用技能 ID 得到目标天气（151 返回 0，保持“不改天气”）；
   2. `Weather.force_weather(target)` 立即改写槽 0/1 并发出 `weather_changed`；
   3. 战斗内一次性动作立即执行；
   4. 战斗画面（舞台）立即 `apply(target)`；
   5. 该动作后续伤害/状态结算读到的就是新天气。
   战斗结束后不重置天气；回到大地图继续使用该天气。
3. **天变动作**（每次施法恰好一次，不因自然换天/画面刷新/场景重挂重复）：
   - 152 烈陽變：`remove_status_hi=128` → 通用入口解除冰凍；
   - 153 暴雨變：`remove_status_hi=64` → 通用入口解除燃燒；
   - 156 皓月變：`inflict_status_hi=8192` → 通用入口施加明鏡；
   - 以上三条**不在施法入口手写**，继续由 `_resolve_skill_effects` 的 status_queue 结算；
   - 154 風雲變：施法入口清除全场陷阱；40 点龙卷风仍由 TKKon 全场形状结算，不额外补；
   - 157 雷霆變：200 点天雷仍由 TKKon 排除中心形状结算，不额外补；
   - 155 天陰變：不新增额外动作（命中 −30 的限时版未实现，见未决）。
4. **旧持续倍率全部下线的运行时含义**：`WEATHER_BOOST`、`rocket_damage` 的烈陽 ×2、`skill_flat_damage(137)` 的烈陽 ×2 不再参与任何伤害；历史表只作证据保留。元素倍率由 `weather_balance.json` 唯一提供。
5. **陷阱天气按触发时生效**：布设时保存稳定 `skill_id` 与 `kind`；触发时读取当前天气，对实际 HP 伤害乘一次元素系数（四舍五入、下限 1）。MP/状态不新增。
6. **命中**：平衡表 `hit` 是全局命中修正；所有采用标准命中公式 `50+hit-eva` 的战斗命中都加一次，clamp 10..95 不变。特殊路径（精准射击、百分比、连击、彩虹、腾龙、火箭固定/百分比、龙胆等）保持各自既定命中/随机次数。
7. **治疗**：`heal` 是 HP 恢复乘区，只作用于明确 HP 恢复：技能 `hp_restore`、骰子技能 HP 恢复、普通 HP 药品、移动自愈、针灸、精算治愈。MP 恢复不缩放。缩放只做一次，再 clamp 到 max；`amount<=0` 原样返回（0 不得变 1）。
8. **视觉**：只有一份 `WeatherStage` 实现/一套 shader 表，地图（大地图 + 室外小地图）与战场两个 host 装载同一场景并共用 `WeatherClock`。室内与 Black 不挂载、不显示。FX 在战场板/角色之上，在命令 UI/对白/HUD 之下，不拦鼠标与格子输入。
9. **场景范围**：显式元数据（世界地图 0/201、户外、室内、Black），未知场景 fallback 为户外并一次性告警；不以名称 substring 作为运行时唯一依据。
10. **时钟持久性**：只在时辰边界、`force_weather`、`use_slot` 等持久状态变化时落盘；原子替换；读档损坏/旧版可恢复、可观察；内存状态不因 IO 失败丢失。

---

## 3. 分阶段文件变更

### Phase 0 — 基线冻结与可重复命令

- 不改代码。记录现行探针输出（check 数/failure），作为整改前基线。
- 命令模板（Godot 4.7.2，禁止用 shell 直接跑 Godot；用会话的 `godot_run_headless`）：
  ```text
  godot_run_headless(project_path="game", scene="tests/weather_balance_probe.tscn", timeout_ms=60000)
  ...
  ```
- 视觉探针输出目录固定到临时目录（`/tmp/...` 或 `user://...`），**不得**指向 `game/docs/weather_review`。

### Phase 1 — 单一天气状态 + 旧倍数去重 + 天变一次性动作

文件：
- `features/battle/BattleScene.gd`
  - 删除 `_weather_state`、`_env_weather`；
  - 新增 `_current_weather() -> int`（`Weather.current_weather()`，异常时 0）；
  - `_setup_battle()` 不再抓入场天气副本；
  - 所有乘区/命中/治疗/移动改读 `_current_weather()`；
  - `_apply_weather_skill()` 重写：`state=weather_state_for_skill`；`state<=0` 直接返回；`Weather.force_weather(state)`；仅 154 清陷阱（场地动作）；刷新战斗舞台（Phase 5 前先留统一入口 `_refresh_weather_visual()`）；
  - **不新增** 152/153/156 的状态处理：它们由 TKKon 的 `shape.cure/inflict` 在 `_resolve_skill_effects` 统一结算；
  - 删除对 `BattleRules.weather_skill_multiplier`、`skill_flat_damage(..., weather_state)`、`rocket_damage(..., weather_state)` 的旧天气依赖。
- `features/battle/BattleRules.gd`
  - 新增 `LegacyWeatherEvidence.gd`（`features/world/weather/`）保存历史 `WEATHER_BOOST` 与文案映射，运行时不可达；
  - `weather_skill_multiplier` 若保留则只供证据探针，不再被 BattleScene 调用（或删除并同步探针）；
  - `rocket_damage`、`skill_flat_damage` 去掉天气参数/分支；其余公式、整数除法、随机次序逐位不变。
- 新测试 `tests/weather_state_probe.gd/.tscn`
  - 单一来源：固定时钟 4 → `_current_weather()==4`；不存在 `_env_weather/_weather_state`；
  - 天变：153 后 `Weather.forecast()[0..1]==2`，后续伤害乘区=暴雨（火 0.8/水 1.2）；
  - 151 不改时钟；
  - **真实待施法对象**：用 `GameData.skill_kon_shape(10, id)` 构造 shape，走 `_apply_weather_skill` + `_resolve_skill_effects`；断言施法入口本身不改状态，152/153/156 的状态只由通用入口结算一次；
  - 明镜/解冻/灭火遵守明镜免疫、状态免疫、死亡过滤与目标过滤；154 清陷阱在入口、40 伤害在通用路径；157 中心外受 200 伤害；
  - 旧倍数下线：固定种子下 `rocket_damage`、`skill_flat_damage(137)` 不再出现烈陽 ×2；新元素倍率只乘一次。

验收：`weather_state_probe` 通过；`original_logic_probe` 天气相关项按新语义更新并通过；`weather_battle_probe` 更新后通过。

### Phase 2 — 伤害入口盘点、陷阱延迟结算、350 条覆盖矩阵

**不新增运行时 registry/helper 去 gate `SkillElements`**：现有 `SkillElements.element(skill_id)`
已经是唯一运行时元素来源，另建“18 条直接伤害名单”会形成两份易漂移数据。本阶段只补：
真实执行路径清单（审查数据/测试断言）+ 陷阱延迟结算。

文件：
- 新审查数据 `assets/data/weather_skill_coverage.json`（**只被探针/文档读取，运行时不用**）：
  - 350 行逐条：`index`、`name`、`element`、`damaging`、`execution_path`、`weather_effect`、`evidence`、`pending`；
  - `execution_path` 取值如 `direct_damage`、`delayed_trap`、`weather_state_cure`、`weather_state_inflict`、`delayed_shape_damage`、`heal`、`status_only`、`summon`、`physical_damage_no_element`、`passive`、`none`；
  - 43 条有元素逐条有去向；25 条 `damaging=false` 逐条判定（陷阱/天变/治疗/状态/召唤等）；
  - 307 条无元素中，凡有 `hp_damage/特殊分支` 的（如 136/137、物理技能）标 `physical_damage_no_element`/`pending`，并写明“无元素标签，不进入元素乘区；是否需要标签待原版证据”；
  - `notes`：`damaging` 不是覆盖证明；皓月暗系无受益者；天阴映射冲突单列。
- `BattleScene.gd`
  - `_special_skill` 陷阱项保存稳定 `skill_id` 与 `kind`；
  - `_check_trap` 读取当前有效天气，对 `maxi(1,30*kind)` 乘
    `WeatherBalance.damage_scale(SkillElements.element(skill_id), weather)`；四舍五入、下限 1；只乘一次；
  - 通用技能伤害继续用现有 `_weather_damage_scale(skill_id)`（内部就是 SkillElements），不另设名单；
  - 明确注释：陷阱天气按触发时；MP/状态未实现，不缩放 MP；kind=skill_id-3，skill 9→kind 6。
- 测试 `tests/weather_trap_damage_probe.gd/.tscn`
  - 布设 4/6/7/9 → 触发时天气 1/2/4 的期望伤害（含 30×kind 基准与四舍五入）；
  - 布设时天气 A、触发时天气 B → 按 B；同一陷阱只触发一次；5/8 无元素不缩放；
  - 物理攻击/物品/自伤/骰子/状态伤害不受元素倍率；
  - 运行时只用 SkillElements，不存在第二份 18 条 gate（源码断言）。
- 测试 `tests/weather_skill_coverage_probe.gd/.tscn`
  - 350 行齐全、索引唯一；
  - 43 条元素行与 `tkskill_elements.json` 逐条一致；
  - 18 条 `damaging=true` 全部有执行路径；25 条 `damaging=false` 全部有判定；
  - 307 条无元素行全部有 `weather_effect=none` 或 `pending` 记录；
  - 生成/输出覆盖统计（每种天气影响技能数、倍率范围），注明条目等权、未经实战加权。

### Phase 3 — 命中修正覆盖所有标准命中

文件：
- `features/battle/BattleScene.gd`
  - `_attack` 普攻、先发制人、远程反击、近战反击、`_joint_attack`、`_death_match` 的 `roll_damage` 全部传入 `_current_weather_hit_bonus()`；
  - 普通技能已有入口改用同一 getter；
  - `resolve_fixed_effect_damage` 增加默认值为 0 的 `hit_bonus` 参数，`exec_flags & 4` 分支加入天气修正；保证命中分支保留现有随机消费；
  - 特殊分支保持原样：`precise_shot_damage`（保证命中）、`physical_percentage_damage`/`combo_damage`/`rainbow_damage`（各自 `five_peaks_hit_chance`）、`tenglong_damage`、`rocket_damage` 固定/百分比、`dragon_charge_damage`；不改变随机调用次数。
- 测试 `tests/weather_hit_probe.gd/.tscn`
  - 固定种子，对比天气 0 与天气 3/6 下真实 `_attack`/反击/合击/殊死战的 `roll_damage` 入参或结果差异（构造 hit/eva 使 clamp 边界可测）；
  - 固定效果分别测试 `exec_flags & 4` 为真、为假的两条入口，核对命中阈值和随机调用次数；
  - clamp 10..95：低于 10 仍 10，高于 95 仍 95；
  - 特殊分支：精准射击仍必中、百分比/连击/彩虹的随机次数与命中阈值不因天气改变；
  - 无天气与默认参数逐位等于旧行为。

### Phase 4 — 治疗统一

文件：
- `features/battle/BattleScene.gd`
  - 唯一入口 `_apply_weather_heal(amount)`：`amount<=0` 原样返回；否则 `round(amount*heal_scale)`，不强制下限 1（避免 0→1），调用方再 clamp max；
  - 接入：技能 heal（含 549/643 物品走 heal 的分支）、骰子 `hp_restore`、普通药品 `hp_heal>0`、移动自愈、针灸、精算 191；
  - 邻接分享：**保持原版“理论恢复量”语义**——天气只把理论量缩放一次，然后把该理论量传给 `_share_resource_restore`；不要改成 clamp 后的实际 HP 增量，不二次缩放；满血仍按原有分享规则处理；MP 恢复不经过；
  - 保持 HP 恢复上限 clamp。
- 测试 `tests/weather_heal_probe.gd/.tscn`
  - 真实路径：技能 heal、药品 `_use_battle_item_on`、`_apply_move_regen`、针灸、精算 191 在天气 4/5 下的 HP 增量；
  - 0 恢复仍 0；满血不溢出；MP 恢复不变；
  - 邻接分享按缩放后的**理论量**分享一次（构造 reaction group 9 单位；满血仍保持原分享语义）。

### Phase 5 — 共享天气舞台（地图 + 战场）

文件：
- `features/world/map/weather/WeatherStage.tscn/.gd`
  - 去掉内部 `ParallaxBackground/CanvasLayer`，根改为 `Node2D`，子层为普通 `ColorRect`/`Control`（`Sky`、`Fx/Veil`、`Fx/Streak`、`Fx/Haze`），全部 `mouse_filter=IGNORE`；
  - `apply(weather)` 与 `WEATHER_TABLE` 原样保留（同一份 shader 表）；
  - 新增 `parallax_camera: Camera2D` 与天空 shader `camera_offset` uniform：有相机时按 0.1 滚动比更新，无相机时静态；云仍由 TIME 漂移；
  - 新增 `set_host_visible`/`kind` 查询，供两个 host 复位。
- `features/world/map/MapScene.gd`
  - 新增 `WeatherStageLayer`（CanvasLayer layer=5），把唯一 `WeatherStage` 挂进去；连接 `Weather.weather_changed` 与 `set_ambient_weather`；离开地图不销毁时钟天气；
  - 剧情 `SetWeather` 仍压过环境天气，行为不变；旧 `WeatherOverlay` 保持“配置但不显示”。
- `features/battle/BattleScene.tscn/.gd`
  - 在 `BackgroundLayer` 与 `Hud` 之间加入 `WeatherStageHost`（Node2D），实例化同一个 `WeatherStage.tscn`；
  - `_setup_battle()` 后 `apply(_current_weather())`；监听 `Weather.weather_changed` 刷新；天气技能 force 后同一帧刷新；
  - 室内/Black 由 Phase 6 范围决定，不创建/隐藏舞台；
  - 离开战斗不写天气、不 reset 时钟。
- 测试 `tests/weather_stage_probe.gd/.tscn`（改造）
  - 地图与战场都挂载同一 `WeatherStage` 场景/脚本（同 resource path）；
  - 战场树序：舞台在 `BackgroundLayer` 之后、`Hud/BattleHud/CommandMenu` 之前；像素/层级断言 HUD 不被雨幕遮挡；
  - 鼠标：舞台所有 ColorRect `mouse_filter==IGNORE`，点击格子不被拦截；
  - 六种天气 apply 的正确层开关；室内/Black 无舞台；
  - 640×480 逻辑画布；视差用 `camera_offset` 变化断言；
  - 截图输出到临时目录（不写 docs/weather_review）。
- **粒子与四维验收（用户补充）**：
  - 粒子效果必须接入**同一份** `WeatherStage`，在地图与战场两个 host 都可见；不允许再保留“旧粒子层配置但不显示”的双轨表现；旧 `WeatherOverlay` 资源/22 项结构基线保留，不删除、不改贴图规格；
  - 粒子层与 shader 层共用同一 `apply(weather)` 入口和同一份天候表；粒子参数（生成区、线型、速度、量）从旧 `WeatherOverlay` 资源读取/复用，不复制第二套算法；
  - 四维验收：① 结构（唯一 stage、两 host、同一实例路径/同一 apply）；② 视觉（六天气粒子可见、可读性、与 shader 不打架、截图指标）；③ 交互（不拦鼠标/格子输入、层级在 HUD 下）；④ 性能/稳定（粒子量上限、长时间运行、室内/Black 关闭、无残留进程）；
  - 粒子可见性用真实渲染像素断言（粒子前后帧差/覆盖率），不能只断言节点 visible；
  - 雷霆闪电仍按主任务约束：没有稳定渲染 + 低频不刺眼测试前不新增资源；若补充明确要求闪电，按补充执行并补闪烁频率/幅度测试；
  - 粒子实现和四类审查验收执行第 11 节的完整交付要求。

- 视觉回归：`weather_review` 输出到临时目录，对比 17 项指标；`weather_overlay_probe` 22 项保持通过；不新增闪电资源，雷霆仍为雨幕变体（若后续要闪电，另立稳定渲染 + 低频不刺眼测试方案）。

### Phase 6 — 场景天气适用范围

文件：
- 新数据 `assets/data/scene_weather_scope.json`
  - `version`、`world_maps:[0,201]`、`outdoor:[...]`、`indoor:[...]`、`weatherless:[1]`、`unknown_fallback:"outdoor"`、`notes`；
  - 清单从现行 `INDOOR_KEYWORDS` 行为冻结（对全部 210 个有图场景保持现状），再人工核对 `石洞/石陣/道觀/廣場/庭院/軍營` 等边界并记录；
- `MapScene.gd`
  - `_is_outdoor` 优先查元数据；未登记场景 fallback 户外并 `push_warning` 一次；
  - `_is_weatherless_scene` 仍覆盖 Black；世界地图 0/201 明确为户外；
- 测试 `tests/weather_scope_probe.gd/.tscn`
  - 穷举 `GameData.scenes` 全部 id：必有分类，分类合法；
  - 0/201 户外；Black 无天气；抽样室内（3/7/9/18/39/52/110/122/180 等）无舞台；未知 id fallback 户外且有告警。

### Phase 7 — 时钟持久性

文件：
- `features/world/weather/WeatherClock.gd`
  - `advance_to()` 返回是否变化；只有跨边界才 `save_state()`；
  - `save_state()` 同目录临时文件（`path+".tmp"`）写完整 → flush → close → `DirAccess.rename_absolute` 替换；失败时保留旧文件、`push_warning` + `save_failed(path,error)` 信号，内存状态不变；
  - `load_state()`：文件缺失/JSON 坏/version≠1/slots 非法 → 告警、保持可用默认，不崩溃、不静默伪装成功；
  - version 1 读兼容；save slot 隔离与离线不补算不变；
  - 增加 `save_count`（成功落盘次数）供测试观察。
- 测试 `tests/weather_clock_probe.gd/.tscn`（扩展）
  - 隔离 `save_dir`（如 `user://weather_clock_probe_<pid>`），绝不写 `user://saves`；测试后清理；
  - 无变化 `advance_to` 不写盘（`save_count` 不变、文件内容不变）；
  - 跨边界写一次；force/use_slot 写；
  - 临时文件残留/替换失败：旧文件仍可读、内存槽位不变、失败可观察；
  - 损坏 JSON、旧版本、slots 非法：恢复默认并告警；
  - version 1 存档往返、离线不补算、槽隔离保持通过。

### Phase 8 — 平衡诊断、探针与报告

- `SkillElements.gd` 注释改为 43/350（18 damaging、25 not、307 无元素）。
- `weather_balance_probe`：保留 100 项结构/方向断言；新增数据化覆盖报告（每种天气影响技能数、倍率范围），明确“条目等权、未按胜率/章节进度加权，不代表战斗平衡”。不改 `weather_balance.json` 数值。
- 探针矩阵全部实跑并记录实际 check 数（当前 `weather_balance_probe` 实际 100，旧文档写 101 需改）。
- `weather_stage_probe` 重跑，确认视差/室内/战场挂载；端口 9090 冲突时用非 9090 端口或记录失败原因，不谎报通过。
- `original_logic_probe` 天气相关项更新为“旧倍率仅证据、不参与运行时”，其余原版分支逐位保持。
- `map_scenes_check`、`world_battle_scene_probe` 基线实跑；如战斗新增节点不影响基线分组，保持原基线文件不动；若确实影响，记录差异原因，不擅自改基线。
- 更新 `weather-system-review-2026-11-27.md`：追加“整改状态 + 最新验证记录”，逐条标记 已修复/未决；保留报告正文、截图与 `review.json`。

---

## 4. 数据/接口设计

### 4.1 `weather_skill_coverage.json` 审查数据

数据由技能表、元素表、WarPC 关联的全部 TKKon 变体及特殊入口核对结果生成，保留 350 个唯一技能 ID。每行字段执行第 11.3 节要求，并与 `tkskill_elements.json` 的元素逐项校验。

| 字段 | 内容 |
|---|---|
| `index`、`name` | 原技能 ID 与名称 |
| `element`、`damaging` | 当前标签及原始生成标记 |
| `kon_variants` | WarPC 关联的 TKKon 索引及对应伤害、恢复、状态字段 |
| `execution_path` | 通用技能、陷阱、骰子、精算、状态、召唤、被动等实际入口 |
| `weather_effect` | 元素伤害、标准命中、HP 恢复、移动、天气切换等适用项 |
| `evidence` | 数据键、实现函数与人工核对依据 |
| `pending`、`verification` | 待决原因与实际探针结果 |

运行时元素查询继续读取 `SkillElements`。陷阱记录以 `skill_id` 查询元素，以 `kind` 计算当前基础伤害。命中和恢复的执行覆盖由相应入口探针验证。

### 4.2 `scene_weather_scope.json`（新）

```json
{
  "version": 1,
  "world_maps": [0, 201],
  "outdoor": [2, 6, 8, ...],
  "indoor": [3, 4, 5, ...],
  "weatherless": [1],
  "unknown_fallback": "outdoor"
}
```

### 4.3 `WeatherStage` host 契约

- `apply(weather:int)`：0/未登记 → 全隐；1..6 → 按 `WEATHER_TABLE`。
- `parallax_camera: Camera2D`：可选；地图设置，战场不设。
- `kind: int`：当前表现天候，供探针。
- 场景根 `Node2D`，无内部 CanvasLayer；所有子节点 `mouse_filter=IGNORE`。

### 4.4 `LegacyWeatherEvidence`（新）

- `WEATHER_BOOST`：历史 `{1:[70,33,41,137], 2:[42,34], 4:[37,40]}`；
- `TEXT_MAPPING`：`{1:[7,33,41], 2:[6,34,42], 4:[9,40,36]}`（来自 `tkt_full.json` 文案）；
- `CONFLICTS`：`4` 的 37 vs 36、9（陷阱）是否应含在内；
- 仅被 `original_logic_probe`/文档读取，**BattleScene/BattleRules 运行时不引用**。

---

## 5. 迁移与存档兼容

- 天气侧车文件名/槽位不变（`user://saves/weather_clock_<slot>.json`），schema 保持 version 1；旧档直接读，无需迁移。
- 旧档若 `slots` 缺失/长度≠4/值越界 → 视为损坏，重建 4 格并告警；不覆盖失败前的旧文件（原子替换保证）。
- 写失败（磁盘满/权限/rename 失败）：内存槽位继续推进，玩家本次会话天气不丢；下次成功保存时再落盘；报告 `save_failed`。
- 战斗不持久化天气状态：天气在 `WeatherClock`，离开战斗/读档后由时钟继续；离线不补算保持。
- 场景范围是只读数据，不写入存档；未知场景 fallback 户外，不改旧档。

---

## 6. 故障语义

| 故障 | 行为 |
|---|---|
| `Weather` autoload 缺失（测试/独立场景） | `_current_weather()` 返回 0；天气乘区/演出全部中性；不崩溃 |
| 天气时钟存档损坏/旧版 | 告警（`push_warning`），重建默认 4 格；不静默当成功，不崩溃 |
| 天气时钟写盘/rename 失败 | 内存保持；`save_failed` + 告警；旧文件保留；不打断运行 |
| 场景范围数据缺失/非法 | fallback 户外 + 一次性告警；不因缺数据关闭全部天气 |
| `WeatherStage` 场景/shader 缺失 | host 跳过挂载并告警；战斗数值仍工作 |
| 端口 9090 被用户实例占用 | 测试实例记录 `listen` 失败但继续；不杀用户/编辑器进程；探针结果按实际记录 |
| 探针超时/卡住 | 记录未完成，不写“通过”；结束/清理本次启动的进程 |

---

## 7. 测试矩阵

| # | 探针 | 覆盖 | 类型 |
|---|---|---|---|
| 1 | `weather_state_probe`（新） | 单一来源、天变立即生效、151、一次性动作恰好一次、旧倍数下线 | headless |
| 2 | `weather_trap_damage_probe`（新） | 陷阱 skill_id/kind、触发时天气、倍率一次、无元素不缩放、其他伤害入口不入乘区 | headless |
| 3 | `weather_hit_probe`（新） | 普攻/先发/反击/合击/殊死战、clamp、特殊分支零改动、无天气逐位一致 | headless |
| 4 | `weather_heal_probe`（新） | 技能/骰子/药品/移动自愈/针灸/精算、0 不变 1、MP 不缩放、邻接分享一次 | headless |
| 5 | `weather_scope_probe`（新） | 全部场景分类穷举、0/201、Black、未知 fallback | headless |
| 6 | `weather_clock_probe`（扩展） | 不无变化写盘、原子替换、失败可观察、损坏/旧版、槽隔离、离线不补算 | headless |
| 7 | `weather_stage_probe`（改造） | 地图+战场同一舞台、层级、鼠标、六天气、室内、640×480、视差 | 非 headless（截图） |
| 8 | `weather_battle_probe`（更新） | 乘区/移动/命中/治疗 getter、天变接时钟、旧倍率不再参与 | headless |
| 9 | `weather_balance_probe` | 结构/方向/覆盖报告（不改数值） | headless |
| 10 | `weather_forecast_hud_probe` | 30 项现有断言 | headless |
| 11 | `weather_overlay_probe` | 22 项原版粒子基线 | 非 headless（截图） |
| 12 | `weather_script_rain_probe` | 剧情雨 6 项 | 非 headless |
| 13 | `weather_review` | 17 项视觉指标，输出到临时目录 | 非 headless |
| 14 | `original_logic_probe` | 天气相关项 + 其余原版分支 | headless |
| 15 | `world_battle_scene_probe` | Battle/Map 基线分组（不改基线文件） | headless |
| 16 | `map_scenes_check` | 地图场景完整性 | headless |

每个新探针必须断言真实入口/真实数据，不允许只测 helper 数值。

---

## 8. 验收标准

1. 代码中不存在 `_weather_state`/`_env_weather` 双状态；任何战斗天气读数都来自 `Weather`。
2. 施放 153 后同一动作：时钟槽 0/1=2、战斗元素乘区=2、舞台=2；战斗结束后 `Weather.current_weather()==2`；151 不改时钟。
3. 152/153/154/156 的一次性动作各触发一次；自然换天/舞台重挂/读档不重复触发；154 不额外补 40 伤害、157 不额外补 200 伤害。
4. 旧 `WEATHER_BOOST`/火箭 ×2/枭雄 ×2 不在任何运行时伤害路径；历史表只出现在证据脚本与文档。
5. 陷阱：同一陷阱按布设 skill_id 与触发时天气结算一次；4/6/7/9 有倍率，5/8 无；瘴氣陷阱不新增 MP/状态。
6. 所有标准命中入口带天气修正；特殊分支命中/随机次数与旧行为一致；无天气逐位一致。
7. HP 治疗来源统一且只缩放一次；0→0；上限 clamp；MP 不缩放。
8. 地图与战场共用唯一 `WeatherStage`；战场 FX 不遮命令 UI/对白/HUD、不拦输入；室内/Black 无天气。
9. 场景范围全量显式分类；0/201 户外；未知 fallback 户外。
10. 时钟无变化不写盘；原子替换；写失败可观察且不丢内存；损坏/旧版可恢复；测试不写 `user://saves`。
11. 相关探针全部实跑通过（或有明确失败记录，不谎报）；无本次启动的 Godot 进程残留。
12. 审查报告与截图原样保留；仅追加修复状态/验证记录；无 commit。

---

## 9. 未决原版证据（不在本次擅自裁决）

1. **天陰變映射冲突**：文案 `[9,40,36]`（瘴氣/毒气/狂风）vs 历史静态分支 `[37,40]`（冰雪/毒气）。仓库无反编译 corpus，无法复核；运行时不使用任一旧倍率，冲突隔离在 `LegacyWeatherEvidence`，报告标“未决”。
2. **天陰變命中 −30（限时）**：现行全局天气命中 −10 是新增平衡表；原版文案的 −30/持续等级×5 行动未实现，本次不新增限时状态，避免与全局 −10 叠加成第三种规则。
3. **陷阱原版数值**：文案 12~120、4~40 等与现行 `30×kind` 不同；本次不改基础伤害，只加元素倍率。
4. **瘴氣陷阱 MP 损失**：原版文案称损失内力，复刻端未实现 MP 路径；本次不新增，天气是否影响 MP 未决。
5. **皓月暗系 +10%**：元素表无暗系技能，参数无受益者；不为了“有用”改标签或加技能。
6. **雷霆闪电视觉**：本次不新增闪电资源/随机闪光；如后续加入，需独立方案验证渲染稳定性、低频不刺眼、可关闭。

---

## 10. 执行顺序与停止条件

1. Phase 1 → 2 → 3 → 4 → 5 → 6 → 7 → 8。
2. 每个 Phase 先改代码/数据，再写/改探针，实跑；失败先修，不跳过。
3. 不修改 `weather_balance.json` 数值、不删除旧粒子资源/基线、不覆盖 `docs/weather_review/`。
4. 不 commit；结束时检查 Godot 进程与临时文件。
5. 若出现与原版证据冲突且无法在仓库内裁决，按第 9 节标未决，不写“已解决”。

## 11. 细节补充与 DSH 执行验收

本节将可靠性、可玩性、完整性、平衡性以及粒子交付落实为执行项。第 1 至第 10 节出现相应描述时，以本节复核后的语义为准。表中预算是实施目标，实际性能结果由实测记录给出。

### 11.1 战斗结算契约

- 天变通过 `WarPC._raw16[273 + skill_id]` 查询 TKKon。技能 152、153、156 的状态效果继续经 `shape.cure/inflict`、目标过滤与状态队列结算。完整施法必须检查施加次数、免疫、目标阵营、状态随机数消费和后续伤害。自然换天与画面重挂仅刷新表现。
- 技能 154 在施法动作清除陷阱，其 40 点基础伤害与技能 157 的 200 点基础伤害各由通用伤害入口结算。天气在效果事务开始前切换，后续适用乘区读取新天气。
- 陷阱记录同时保存 `skill_id` 和 `kind`。技能 4 至 9 对应 kind 1 至 6，元素查询使用技能 ID，基础伤害使用 `30 × kind`。旧式记录缺少 `skill_id` 时通过合法 kind 还原。天气采用触发时值，陷阱每次消费一次。
- 伤害元素复用 `SkillElements` 的当前数据。审查矩阵记录实际执行路径与证据，并由探针检测数据漂移。元素名称逐字使用数据中的 `風` 等键。
- `resolve_fixed_effect_damage` 的 `exec_flags & 4` 分支使用标准命中公式。该分支与所有 `roll_damage` 调用均接收天气命中修正，默认参数为 0。保证命中分支、技能自身 accuracy、特殊公式和随机消费顺序按各自既有规则验证。
- HP 恢复先对理论恢复量应用天气一次，再由接收单位执行最大 HP clamp。邻接分享继续使用缩放后的理论恢复量，满血来源的分享沿用原有语义。技能、骰子、药品、移动自愈、针灸、精算分别覆盖。恢复 0 返回 0，MP 恢复沿用原公式。

### 11.2 共享粒子与画面交付

`WeatherStage.tscn` 是大地图、室外小地图和战场共同实例化的入口。舞台内部复用现有 `WeatherOverlay` 雨丝粒子以及现有 shader 资源，由唯一的天气表现表选择层和参数。

| 天气 | 天色与背景 | 粒子层目标 | 画面验收 |
|---|---|---|---|
| 无天气 | 所有天气层关闭 | 停止发射并立即隐藏尾粒子 | 内容清晰、进入室内后无残留 |
| 烈阳 | 现有暖调与热浪 | 关闭降水粒子 | 暖调、热浪可见，文字清晰 |
| 暴雨 | 现有远景淡雨幕 | 复用雨丝粒子承担近景层，上限 150 颗 | 雨丝连续、边缘无突现，远近层可辨 |
| 风云 | 现有快速云层 | 按现有六天气配置关闭降水粒子 | 云层移动可见，移动网格可辨 |
| 天阴 | 现有阴云 | 关闭降水粒子 | 亮度变化保留人物、地形对比 |
| 皓月 | 现有冷调与薄云 | 关闭降水粒子 | 冷调可辨，HUD 可读 |
| 雷霆 | 现有雷霆氛围 | 雨丝粒子数量低于暴雨，目标上限 110 颗 | 与暴雨可区分，使用连续、低刺激表现 |

- 同一近景雨层通过配置选择 GPU 粒子或 shader 回退。远景 shader 可承担淡雨幕。验收检查实际启用组合和总雨量。
- 雨粒子沿用现有 5×20 贴图、生成区与速度区间。暴雨和雷霆的数量、不透明度、速度差异集中配置，所有宿主读取同一份配置。雪与落叶的现有资源和 22 项粒子基线作为资源交付保留。
- 每个宿主最多一个舞台和一个近景粒子发射器。重复 `apply` 相同天气复用节点与材质，避免粒子重启和信号重复连接。切换到关闭态时立即消除可见尾粒子。
- `ShaderMaterial` 与 `ParticleProcessMaterial` 按实例隔离。地图和战场同时存在时，两个宿主切换互不污染。隐藏或释放宿主时停止其发射与逐帧处理。
- 宿主提供 640×480 逻辑画布和层级。天气覆盖世界内容，命令 UI、对白、HUD 与结果面板保持清晰。所有天气 `Control` 使用 `MOUSE_FILTER_IGNORE`，粒子节点接受输入由宿主保持关闭。
- 记录粒子数量、节点数量、帧时与渲染器。性能比较使用同一地图、镜头和采样时长，对照无天气、暴雨、雷霆。预算超出时优先降低共享配置中的数量和屏幕采样开销，具体数值随实测更新。
- 新截图写入独立验收目录，包含大地图、室外城镇、战场及室内关闭态。大地图、室外城镇和战场各保存无天气与六天气画面，另保存 HUD、对白和格子输入验收。已有 `weather_review` 截图作为审查基线保留。

### 11.3 350 条技能覆盖矩阵

为每个技能保留一行记录，至少包含技能 ID、名称、元素、TKSkill 类型、WarPC 实际关联的 TKKon 变体、HP/MP 伤害、HP/MP 恢复、状态效果、特殊执行入口、天气适用项、证据位置与验收状态。

- 18 条已标注直接元素伤害逐条验证其实际伤害入口。四类元素陷阱验证触发时天气，其余两种陷阱验证当前基础伤害。
- 25 条 `damaging=false` 元素记录逐条解释其作用。精算冰/火 189/190、骨骰子 245 为状态入口，医圣扁鹊 216 为 HP 恢复，毒蜘蛛 229 和闪闪生光 251 为召唤入口。天气应用跟随实际效果。
- 307 条无元素记录逐条保留覆盖结论和依据。剑气 108/109/110、杀神斩 116、天摇地动 142、星之舞 202 列出文案与实际结算，元素归属证据不足的条目标记待决。
- 召唤技能和召唤单位的后续攻击分别追踪。状态持续伤害、反射、自伤、物品、固定必杀等入口列出既有规则及天气适用边界。
- 覆盖率同时记录已检查条目、已验证入口、等待证据条目和测试失败条目。探针的结构检查通过数与端到端战斗通过数分别记录。

### 11.4 四类审查的执行矩阵

| 执行项 | 代码与数据文件 | 探针与场景 | 通过条件 | 失败记录 |
|---|---|---|---|---|
| 单一天气与施法事务 | `BattleScene.gd`、`WeatherClock.gd`、`GameSkillCatalog.gd` | `weather_state_probe`、真实 TKKon 施法路径 | 天气立即同步，状态与伤害每动作结算一次，进出战保留天气 | 技能 ID、施术者、目标、施法前后状态与 RNG |
| 全技能覆盖 | `SkillElements.gd`、`tkskill_elements.json`、覆盖矩阵产物 | `weather_skill_coverage_probe`、`weather_trap_damage_probe` | 350 个唯一技能 ID 全部有记录，43 个元素条目均有路径结论，待决项有证据描述 | 漏项 ID、实际入口、数据版本、对应日志 |
| 命中与治疗接线 | `BattleScene.gd`、`BattleRules.gd` | `weather_hit_probe`、`weather_heal_probe` | 所有标准命中路径接入，HP 恢复与分享只缩放一次，边界值正确 | 固定种子、天气、修正前后数值、预期与实得 |
| 粒子共享与可读性 | `WeatherStage`、`WeatherOverlay`、两类 host | `weather_stage_probe`、`weather_overlay_probe`、`weather_review` | 宿主共用舞台资源，降水粒子可见，UI 与格子输入可用，隐藏宿主停止处理 | 天气、宿主、渲染器、截图、节点与粒子数量 |
| 场景范围与剧情切换 | `MapScene.gd`、场景范围数据、`BattleScene.gd` | `weather_scope_probe`、`weather_script_rain_probe` | 全量场景分类完整，世界地图/室外/室内/Black 与剧情覆盖规则一致 | 场景 ID、元数据、预期范围、实际舞台状态 |
| 时钟与存档恢复 | `WeatherClock.gd` | `weather_clock_probe`、槽位往返 | 无变化时避免写盘，跨边界/强制切天/换槽可靠保存，损坏与写失败可观察 | 路径、错误码、保存前后内容、内存槽与信号次数 |
| 平衡与双方对称 | `weather_balance.json`、覆盖矩阵 | `weather_balance_probe`、相同种子双方镜像用例 | 现行数值可追溯，元素乘区一次，双方同源，记录增强/削弱技能数与倍率范围 | 天气、阵容、技能、倍率、命中、HP 恢复、移动预算 |
| 综合回归与清理 | 天气相关修改及测试 | `original_logic_probe`、`world_battle_scene_probe`、`map_scenes_check` | 保存可复现命令、退出码、checks/failures、截图路径，回收本次启动的进程 | 阻塞步骤、最后日志、超时原因、进程身份 |

平衡诊断覆盖火、水、风、雷、毒、光阵容及无元素对照，记录天气带来的伤害、命中、治疗和移动变化。交换敌我位置后使用相同输入再次执行，验证阵营对称。技能耗费与天变行动成本从现有数据读取。等权条目均值和战斗结果各自保留，综合胜率需要对应战斗样本与种子。

### 11.5 DSH 交付状态

DSH 在每阶段回报中列出修改文件、执行命令、实际检查数、失败详情和下一项实施内容。天阴映射、陷阱原版基础数值、暗元素归属等证据问题按第 9 节保留待决记录。当前分阶段方案及本节一并作为 DSH 的实施输入，粒子资源、共享接线、验收截图和技能覆盖矩阵均列入本次交付。

---

## 12. 实施回写（2026-11-27 晚）

本节记录实际实现与第 1–10 节的差异/落点；与第 11 节冲突时以第 11 节与本节实测为准。

1. **152/153/156**：未新增任何手写状态循环。继续由 TKKon `remove_status_hi`（152=128 / 153=64）与 `inflict_status_hi`（156=8192）经 `_resolve_skill_effects` 状态队列结算；施法入口只做天气切换与 154 清陷阱。`weather_state_probe` 用真实 `GameData.skill_kon_shape(10, id)` 验证。
2. **粒子**：`WeatherStage` 改为宿主无关 `Node2D`（无内部 CanvasLayer/ParallaxBackground）。地图挂 `WeatherStageHost`（CanvasLayer 5），战场挂 `WeatherStageHost`（Node2D，位于 BackgroundLayer 之后、Hud 之前）。
   - 近景：复用 `WeatherOverlay.tscn` 的 5×20 雨丝粒子；暴雨 150 颗 / 雷霆 110 颗，其余天气停止并隐藏；`amount` 最小 1，靠 `visible=false + emitting=false` 立即清尾粒子。
   - 远景：保留 `Veil` shader 淡雨幕；暴雨 opacity 0.55、雷霆 0.42（为通过 17 项视觉指标实测调整）。
   - 历史 `Streak` shader 节点保留但恒隐藏；不再参与近景。
   - `ShaderMaterial`/`ParticleProcessMaterial` 均按实例 duplicate；同天气 apply 幂等；地图/战场同时存在互不污染。
3. **随机数**：GPUParticles2D 实例化会消费全局 RNG。战斗舞台改到 `_setup_battle` 的站位/节点命名完成之后创建，避免改变原版初始站位；`world_battle_scene_probe` 基线重新通过（22 组 / 2709 属性）。
4. **陷阱**：kind=skill_id−3（1..6）；skill 9=kind 6；触发时读当前天气；旧记录无 `skill_id` 时用 kind+3 还原；不新增 MP/状态。
5. **命中**：所有 `BattleRules.roll_damage()` 调用传 `_weather_hit_bonus()`；`resolve_fixed_effect_damage` 增加可选 `hit_bonus` 并保留默认 0；`exec_flags&4` 标准命中、`&0` 保证命中且一次随机。生产端当前无该函数调用点，BattleScene 保留 `_resolve_fixed_effect_damage` 统一入口。
6. **治疗**：`_weather_heal_amount` 不再 `max(1)`；技能/骰子/药品/移动自愈/针灸/精算 191 都只缩放一次；邻接分享传缩放后的理论量；MP 不缩放。
7. **场景范围**：`scene_weather_scope.json` 从现行行为冻结后修正 33/187 两个“李府大门/门前”误判；Black 只留在 weatherless；未知 fallback 户外并告警一次。
8. **时钟**：`advance_to` 返回 bool 且只在变化时落盘；`save_state` 临时文件 + rename；失败 `save_failed` + 告警、内存不丢；`from_dict` 校验 version/slots 并返回 bool；损坏告警回退；测例用隔离目录并清理。
9. **覆盖矩阵**：`weather_skill_coverage.json` 每行含 skill_type/atk_type、WarPC 关联 TKKon 变体、HP/MP 伤害、HP/MP 恢复、状态 cure/inflict、执行路径、天气适用、证据、pending、acceptance；运行时仍只用 `SkillElements`，不新增 gate。
10. **未决**：天陰映射 9/40/36 vs 37/40、陷阱原版基础值、瘴氣 MP、天陰限时 −30、皓月暗系、雷霆闪电，均按第 9 节保留，不在本次代码中裁决。

---

## 13. 方案补充：可靠性 / 可玩性 / 完整性 / 平衡性与粒子交付（v2 执行项）

本节把整改方案视为 v2 可执行方案；与第 1–12 节冲突时以本节与实测为准。每项按“代码文件 / 数据文件 / 探针 / 通过条件 / 失败记录”五列执行。

### 13.1 粒子交付清单（必须逐项验收）

| 交付物 | 代码文件 | 数据/资源 | 探针 | 通过条件 | 失败记录 |
|---|---|---|---|---|---|
| 唯一共享 WeatherStage | `features/world/map/weather/WeatherStage.gd/.tscn` | `weather_sky/rain/heat.gdshader` | `weather_stage_probe` | 地图与战场实例化同一 `res://features/world/map/weather/WeatherStage.tscn`；根为 Node2D，无内部 CanvasLayer | 记录宿主、实例路径、节点数 |
| 共享粒子子层 | `WeatherStage.tscn` 的 `RainParticles`（实例化 `WeatherOverlay.tscn`） | 5×20 雨丝贴图、`ParticleProcessMaterial` | `weather_stage_probe`、`weather_overlay_probe` | 只有一个近景粒子发射器；参数由天气表显式给出；`WeatherOverlay` 资源与 22 项 legacy probe 保留 | 粒子节点数、amount、材质是否隔离 |
| 地图 host | `MapScene.gd/.tscn` | `scene_weather_scope.json` | `weather_stage_probe`、`weather_scope_probe` | 大地图/室外小地图挂 `WeatherStageHost(CanvasLayer 5)`，低于预报(7)/HoverHint(8) | 场景 ID、host 层级、舞台是否为空 |
| 战场 host | `BattleScene.gd/.tscn` | — | `weather_stage_probe`、`world_battle_scene_probe` | stage 在 BackgroundLayer 之后、Hud 之前；不进站位随机数 | 树序、基线组、随机数影响 |
| 六天气粒子开关/参数 | `WeatherStage.gd` `WEATHER_TABLE` | 表内 `particle_kind/amount/lifetime/velocity/opacity` | `weather_stage_probe` | 暴雨 150、雷霆 110；其余关闭；雷霆雨量低于暴雨；参数与表一致 | 天气、amount、emitting、visible |
| legacy 粒子基线 | `WeatherOverlay.gd/.tscn` 不改 | `docs/weather_review/legacy_*.png` | `weather_overlay_probe` | 22 项通过；贴图 5×20/1×14/4×4 不重建、不覆盖 | 实测尺寸/不透明像素 |
| 新共享舞台截图 | `tests/weather_acceptance_probe.gd/.tscn` | `user://weather_acceptance/` | `weather_acceptance_probe` | 桃源乡六天气、成都街道、战场、室内共 12 张；HUD 可读、战场雨在角色上/HUD 下 | 截图路径、尺寸、缺失项 |

- 粒子可与 shader 氛围层并存，但近景只允许一个发射器；`Veil` 远景 shader 与 GPU 粒子的职责在表里分开，禁止再开近景 `Streak`（当前恒隐藏）。
- 新粒子 `Control` 全部 `MOUSE_FILTER_IGNORE`，粒子是 Node2D；不盖命令 UI/对白/HUD、不拦格子输入；逻辑画布 640×480。
- 性能预算：暴雨 150、雷霆 110 粒子为上限；低端降级通过 `SANGUO_WEATHER_LOW_END=1` 将粒子数按 0.5 缩放并记录；不新增雪/落叶/雾，除非已有资源与证据。
- `WeatherStage.apply` 必须幂等：同天气不重启发射器、不新增连接；场景重挂后由 host 重新 `apply(current)`；`weather_changed` 只刷新表现，不改时钟。

### 13.2 可靠性验收

| 项 | 代码/数据 | 探针 | 通过条件 | 失败记录 |
|---|---|---|---|---|
| WeatherClock 唯一状态源 | `WeatherClock.gd`、`BattleScene.gd` | `weather_state_probe`、`weather_clock_probe` | 无第二套战斗天气；force/自然换天/进出战/读档各只产生一次状态变更；`stage.apply` 无副作用 | 变更次数、前后 forecast、信号计数 |
| 存档原子替换 | `WeatherClock.save_state` | `weather_clock_probe` | 临时文件 + rename；无变化不写；跨边界/force/use_slot 写；失败 `save_failed`、内存不丢；损坏/旧版可恢复 | 路径、错误码、save_count |
| 进程清理 | 测试运行 | 人工/命令检查 | 运行结束无本次启动的 Godot 残留；不杀用户/编辑器实例 | 进程 PID、端口 |

### 13.3 可玩性验收

| 项 | 代码/数据 | 探针 | 通过条件 | 失败记录 |
|---|---|---|---|---|
| 六天气优势/代价可查询 | `weather_balance.json`、`WeatherBalance.gd` | `weather_balance_probe` | 每种天气都有增益与代价；`damage/move/hit/heal` 可读；预报文案与表一致 | 天气、字段、期望/实得 |
| 敌我对称 | 全局乘区 | `weather_balance_probe` / 覆盖矩阵 | 乘区只看天气+元素，不看阵营；同元素双方同倍率 | 阵营、元素、倍率 |
| 天变同动作同步 | `BattleScene._apply_weather_skill` | `weather_state_probe` | force 后同动作 `_current_weather`/伤害乘区/舞台 kind 一致 | 技能 ID、前后天气、画面 kind |
| 室内/Black | `scene_weather_scope.json` | `weather_stage_probe`、`weather_scope_probe` | 无舞台、无粒子、无预报 | 场景 ID、stage 是否为空 |
| 粒子可读性 / HUD / 对白 | `WeatherStage`、宿主层级 | `weather_review`、`weather_stage_probe`、`weather_acceptance_probe` | 17 项视觉指标通过；HUD/对白在雨幕之上；截图含战场与室内 | 截图、层级、指标 |
| 雷霆不高频强闪 | `WeatherStage` | `weather_review`、`weather_stage_probe` | 雷霆仅连续雨幕/粒子，无新增高频闪光资源 | 截图、参数、是否新增资源 |

### 13.4 完整性验收（实际入口矩阵）

| 入口 | 代码 | 探针 | 通过条件 | 失败记录 |
|---|---|---|---|---|
| 直接 HP 伤害 | `_resolve_skill_effects` | `weather_battle_probe`、`weather_skill_coverage_probe` | 18 条 damaging 元素技能走真实 `_weather_damage_scale`；无元素物理不缩放 | 技能 ID、倍率、伤害 |
| 陷阱延迟 HP 伤害 | `_special_skill`、`_check_trap` | `weather_trap_damage_probe` | 保存 `skill_id` 4..9；`kind=skill_id-3` 只算基础伤害；触发时天气；5/8 无元素；skill 9=kind 6 | 技能/kind/天气/期望/实得 |
| 标准命中 | `roll_damage`、`resolve_fixed_effect_damage` | `weather_hit_probe` | 普攻/先发/反击/合击/殊死战/固定 `&4` 全接；特殊分支随机次数不变 | 种子、命中、伤害、RNG |
| HP 恢复 | 技能/骰子/药品/移动/针灸/精算 | `weather_heal_probe` | 只缩放理论量一次；分享不二次；0→0；MP 不缩放 | 来源、天气、理论/实得 |
| 天气技能 152–157 | `_apply_weather_skill`、TKKon | `weather_state_probe` | 152/153/156 走 KKN 状态；154 清陷阱；154/157 形状伤害不额外补；151 不改 | 技能 ID、状态、HP、RNG |
| 地图/战场视觉 | `WeatherStage`、hosts | `weather_stage_probe`、`weather_review` | 同一 stage；层级/鼠标/粒子/室内；17 项视觉 | 宿主、层级、截图 |
| 范围与时钟存档 | `scene_weather_scope.json`、`WeatherClock` | `weather_scope_probe`、`weather_clock_probe` | 206 场景穷举；原子/损坏/失败；槽隔离 | 场景/路径/信号 |

- 元素映射 JSON 的陷阱键必须是技能 ID 字符串 `"4"/"6"/"7"/"9"`，并显式写 `5/8` 无元素；不得出现 `kind` 键或 `kind 9`。
- MP/状态没有实现就不新增；覆盖矩阵中的 pending 只记录证据缺口。

### 13.5 平衡验收

| 项 | 代码/数据 | 探针 | 通过条件 | 失败记录 |
|---|---|---|---|---|
| 保留数值 | `weather_balance.json` | `weather_balance_probe` | 不改现有倍率；100 项结构/方向断言通过 | 表版本、diff |
| 影响计数/范围 | 覆盖矩阵 | `weather_skill_coverage_probe` | 输出每天气影响技能数、倍率范围、按元素/入口计数 | 天气、元素、入口、计数 |
| 叠加检查 | 运行时 | `weather_balance_probe`/源码断言 | 旧 `WEATHER_BOOST`/火箭/枭雄 ×2 不在运行时；新元素只乘一次 | 运行时引用、重复乘区 |
| 对称性 | 全局乘区 | `weather_balance_probe` | 同元素双方同倍率；移动/命中/治疗不分阵营 | 阵营、倍率 |
| 等权平均 | 探针输出 | `weather_balance_probe` | 只作诊断，不声称完成平衡；需胜率/章节样本 | 输出说明 |

### 13.6 执行要求

- 探针必须走真实入口；失败不得写通过。
- 完成后提交：方案、实现、探针输出、未决原版证据。
- 不 commit；不改写/删除 `game/docs/weather_review/` 与审查报告正文（只追加整改状态与验证记录）。

## 14. DSH 交付后的独立复核与提交验收

本节按用户“粒子效果也一并提交”的要求完成本地 Git 交付。第 13.6 节的 commit 限制用于 DSH 执行阶段，复核后的实现、粒子、探针、方案、覆盖数据和验收图一并进入本次提交。

### 14.1 最终实现落点

| 项目 | 最终实施 |
|---|---|
| 粒子材质隔离 | `WeatherOverlay.tscn` 的 `resource_local_to_scene` 为每个宿主创建独立材质，`WeatherOverlay._material` 与实际发射器引用一致。共享舞台只额外复制 shader 材质 |
| 可见性与低端参数 | `_sync_activity()` 同时读取宿主启用状态、实际可见性与当前天气，隐藏后停止发射，恢复后应用 150/110 或 75/55 的配置 |
| 战场画面范围 | 使用 `GameState.current_scene` 的场景元数据决定天气画面适用性，室内和 Black 来源战场关闭画面 |
| 战场层级 | 天气 z_index 为 800，单位最大站位深度为 640，HUD 为 900，命令菜单为 950 |
| 固定伤害命中 API | `BattleRules.resolve_fixed_effect_damage` 提供默认 0 的可选命中修正，探针验证 API。删除生产端没有调用点的 `BattleScene` 包装函数 |
| 时钟恢复 | 严格验证 slots、版本、时间与随机状态，flush 后检查写错误，跨时辰发出一次有效天气通知 |
| 综合回归夹具 | 显式显示战场，按正常动作速度推进异步结算，875 条断言全部通过 |
| 覆盖矩阵 | 350 行完整，补正无元素陷阱、移动自愈与技能总纲。18 条元素直接伤害逐一验证天气 0–6 和双方阵营 |
| 图文同步 | 截图通过真实天气切换更新预报，战场聚焦行动人物并打开命令菜单，补地图暴雨对白图。系统说明和生成脚本同步最终实现 |

### 14.2 执行结果

19 项独立检查、20 次执行全部通过。共享舞台分别跑无头和渲染验证。最新检查数为 state 347、stage 75、clock 37、coverage 2085、original 875，其他探针的精确输出、实际命令、环境和退出码保存于验收记录。[最终验收记录](weather_acceptance/verification.json)

30 张 640×480 截图覆盖大地图、桃源乡、成都街道和战场各七态，以及室内和地图暴雨对白。最新采集使用固定 60 帧步进，耗时 27.87 秒。一次实时采集触及 100 秒宿主超时，后续两次固定帧步进采集完成。每张图的尺寸和文件摘要均已记录。

### 14.3 视觉指标校准

GPU 近景雨丝使用 150/110 颗配置。雨丝高频边缘相对无天气的最低差值校准为暴雨 2.0、雷霆 1.0，最终实测为 2.57、1.30。探针另关闭远景雨幕，在静态区域检测到 8 个 GPU 雨丝变化像素，前次重复采样为 114。地图对白按 CanvasLayer 10 验证，战场菜单按 z_index 950 验证。

### 14.4 证据与平衡后续

当前系数完成结构、方向、双阵营及叠加边界检查。实战胜率和章节难度样本继续用于后续调参。41 条伤害技能的元素归属及第 9 节的原版证据冲突各自保留待决说明。
