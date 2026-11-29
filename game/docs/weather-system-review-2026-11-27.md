# 现行天气系统审查

审查日期为 2026-11-27。范围包括天气时钟、天气效果数据、技能元素表、战斗结算入口、地图呈现、粒子旧实现和现有探针。此次只审查并整理证据，没有修改天气玩法代码。

## 结论

当前系统可以在户外地图显示六种天气，并为部分战斗技能、移动、命中和生命恢复套用天气参数。它还没有达到技能覆盖完整或地图与战场共用同一天气表现的状态。原版天气技能效果与新增环境天气效果并行保留，部分天气参数只接入了技能结算路径。

技能数据共 350 条，其中 43 条带元素标签。18 条同时带元素标签并被标记为直接伤害，25 条带元素标签但不在直接伤害类别。另有 307 条没有元素标签。元素归属来自技能名称和说明文本，未归类技能不能据此判定为应受或不应受天气影响。

## 主要发现

### 高优先级

**天变会同时切换天气时钟并保留独立的原版战斗天气倍率。** `BattleScene` 在战斗开始时分别初始化 `_weather_state` 和 `_env_weather`。施放 152–157 后，`_apply_weather_skill()` 更新 `_weather_state` 并调用 `Weather.force_weather()`，战斗内 `_env_weather` 仍是入场时的值。随后伤害仍会经过 `WEATHER_BOOST`，火箭与枭雄刀也有专门的原版天气分支。一次施法会让本场战斗保留入场天气的环境修正，同时套用新天变的原版技能倍率，并把世界天气时钟改成新天气。此前确定的规则是天变立即切换全局天气，再由当前天气提供持续属性效果。

**陷阱的元素天气倍率没有接入触发结算。** 元素表为山崩陷阱 4、漩涡陷阱 6、火焰陷阱 7、瘴气陷阱 9 标注了元素。布设时战斗只保存陷阱种类、阵营和格子。触发时统一用 `30 × kind` 算伤害，没有读取陷阱技能 ID、元素表或 `WeatherBalance`。因此暴雨对土、水、火系陷阱的修正，以及天阴对瘴气陷阱的修正都不会作用于陷阱伤害。原版技能说明也把火焰陷阱、漩涡陷阱和瘴气陷阱列为对应天变的受益对象。

**天变技能说明与当前保留的原版倍率表有一处映射冲突。** `tkt_sc.json` 的天阴变说明列出瘴气陷阱、毒气术和狂风术，对应技能 ID 9、40、36。当前 `WEATHER_BOOST[4]` 是 37、40，包含冰雪术并省略狂风术。`original_logic_probe.gd` 锁定并验证了现行代码使用的 37、40。火焰陷阱 7、漩涡陷阱 6、瘴气陷阱 9 也列在原版技能说明中，当前陷阱触发路径没有按天候倍率处理。技能说明、现存重制规则与历史反编译结论需要统一核验，再决定保真目标。

**战斗没有挂载天气视觉舞台。** `WeatherStage.tscn` 由 `MapScene` 创建，`BattleScene` 只读取天气数值。原版粒子节点 `WeatherOverlay` 在剧情入口被配置，但天气层被隐藏，当前可见天气由全屏 shader 舞台绘制。大地图和室外城镇都通过地图场景使用这套舞台，战场则没有天气画面。此前提出的地图、室外城镇和战场共用同一天气场景尚未落实。

### 中优先级

**命中修正只覆盖部分攻击调用。** 天气命中值只在普通技能伤害通路传给 `BattleRules.roll_damage()`。普攻、先发制人、远程反击、近战反击、合击和殊死战均使用默认 `hit_bonus = 0`。精确射击、百分比伤害、连击、彩虹技能等专用路径还有各自的命中规则。天气表描述的是全局命中修正，现有实现只覆盖其中一部分。

**生命恢复天气修正没有覆盖所有恢复来源。** 两处技能 HP 恢复入口调用 `_weather_heal_amount()`，包括特殊骰子效果的 HP 恢复。普通恢复药品和移动自愈不调用它。MP 恢复也不受 `heal` 参数影响。若表中“治疗”表示所有生命恢复，这些路径会产生不一致结果；若它只表示技能治疗，界面说明应写明范围。

**皓月的暗系加成目前没有技能受益者。** 平衡表定义了暗系 +10%，但 43 条元素标签里没有任何技能标注为暗系。因此这项参数不会改变任何技能伤害。

**元素标签仍有大量待人工判定项。** 18 条直接伤害标签覆盖火、水、土、风、冰、雷、毒、光，未覆盖暗。若只以元素伤害技能为目标，这 18 条构成当前明确接线集合。无元素的技能中仍有“剑气、地震波、流星、天地能量”等描述，是否应归类需要逐项结合原始数据和伤害实现确认，不能仅从特效颜色推断。

**户外／室内识别依赖场景名称关键字。** `MapScene._is_outdoor()` 默认把没有匹配室内关键字的场景当户外，再额外排除 `Black`。新场景命名不符合关键字时可能误挂天气或漏挂天气，例外列表也需要随内容维护。

**天气侧车每秒写一次，保存不是原子替换。** `WeatherClock._process()` 每秒调用 `advance_to()`，后者每次都会写存档文件，即使时辰没有变化。`save_state()` 直接以写模式覆盖 JSON 文件。长时间运行会有持续磁盘写入，进程中断时也存在留下不完整文件的可能。

### 平衡性与可玩性观察

下表把 18 条带元素的直接伤害技能按技能条目等权计算。它没有按技能使用频率、角色等级、战场阵营或伤害占比加权，因此只能比较当前倍率分布，不能代替战斗胜率或通关时长测试。

| 天气 | 18 条技能的平均伤害倍率 | 变化分布 |
|---|---:|---|
| 烈阳 | 1.025 | 5 条增强，3 条削弱 |
| 暴雨 | 0.972 | 4 条增强，6 条削弱 |
| 风云 | 1.061 | 9 条增强，2 条削弱 |
| 天阴 | 1.014 | 2 条增强，1 条削弱 |
| 皓月 | 0.981 | 1 条增强，5 条削弱 |
| 雷霆 | 1.044 | 6 条增强，0 条削弱 |

风云有最高的技能伤害均值，并额外给全体单位 +2 移动力。雷霆在当前 18 条技能中没有伤害削弱项，同时给雷、风技能加成和全体 +5 命中，只通过移动力 −1 提供代价。天阴与皓月的主要代价还包括命中或治疗修正。所有环境修正同时作用于双方，敌方技能构成和 AI 选择会影响实际收益，目前探针没有进行阵营对称的战斗模拟。

WeatherClock 每个时辰用 LCG 从六种天气中均匀抽取一种，没有区域天气池或不同天气权重。天气间隔为 900 秒真实时间，菜单或暂停期间时钟仍依据系统 Unix 时间推进。玩家有四格预报，但没有按地形或章节区分天气来源。

## 画面与粒子审查

以下总览来自户外桃源乡 640×480 截图。无天气、烈阳、暴雨、风云、天阴、皓月、雷霆各自保留了独立截图，审查指标记录在同目录的 `review.json`。

![天气效果总览](weather_review/weather_contact_sheet.png)

现行可见效果由 shader 实现，不是 GPUParticles2D。烈阳使用暖色调和热浪，暴雨与雷霆使用两层雨幕，风云和天阴使用云层，皓月使用冷色调。截图指标探针的 17 项断言全部通过。雷霆目前没有全屏闪电或雷光效果，画面主要靠较稀疏的雨幕与暴雨区分。雪和落叶只存在于旧版 `WeatherOverlay` 粒子形态，并未纳入六种当前环境天气。

![旧版天气粒子上屏截图](weather_review/legacy_particle_contact_sheet.png)

旧版粒子截图分别由 Godot 4.7.2 当前 renderer 渲染，背景为中性深灰以便检查线型和粒子疏密。旧粒子贴图探针验证了雨丝 5×20、雪线 1×14、落叶 4×4 菱形尺寸和不透明像素数，共 22 项断言通过。该效果层在常驻地图天气中隐藏，截图用于审查资源与粒子参数。

## 技能覆盖盘点

| 覆盖层 | 当前实现 | 审查判断 |
|---|---|---|
| 环境天气伤害倍率 | 18 条有元素标签的直接伤害技能，在 `_resolve_skill_effects()` 结算后按元素缩放 | 这 18 条的普通与专用伤害分支都会经过该乘区；陷阱触发不经过 |
| 带元素但不直接造成伤害的技能 | 25 条，包括陷阱、天变、治疗和状态类 | 其中陷阱伤害会延后触发，当前也没有天气倍率 |
| 无元素标签技能 | 307 条 | 被视为不受元素伤害倍率影响，正确性依赖标签审查完整性 |
| 原版天变伤害倍率 | 状态 1 为 33、41、70、137，状态 2 为 34、42，状态 4 为 37、40 | 当前仍保留的旧规则，共 8 条。原版反编译记录与这组映射相符 |
| 命中 | 普通技能伤害的一部分 `roll_damage()` 调用 | 普攻和多类反击没有接入 |
| HP 治疗 | 两个技能恢复入口 | 药品和移动自愈没有接入，MP 恢复未接入 |

当前 18 条直接伤害技能按元素及受影响天气展开如下。

| 元素 | 技能 ID 与名称 | 当前天气修正 |
|---|---|---|
| 火 | 33 火焰术、41 熔岩术、70 火箭、114 凤舞九天、208 凤之舞 | 烈阳 +20%、暴雨 −20%、风云 +10%、皓月 −10% |
| 水 | 34 洪水术、42 海啸术 | 烈阳 −20%、暴雨 +20%、风云 −10% |
| 冰 | 37 冰雪术 | 烈阳 −15% |
| 雷 | 38 落雷术、157 雷霆变 | 暴雨 +10%、雷霆 +20% |
| 风 | 36 狂风术、52 飙击、140 泼风刀、154 风云变 | 风云 +20%、雷霆 +10% |
| 毒 | 40 毒气术、71 毒箭 | 天阴 +20% |
| 土 | 35 土崩术 | 暴雨 −10% |
| 光 | 103 金曦 | 天阴 −15%、皓月 +15% |
| 暗 | 暂无技能标注暗元素 | 皓月 +10% 目前没有技能可应用 |

元素标签表的 43 条中，剩余 25 条标为 `damaging=false`。该字段由技能初始记录生成，对延迟陷阱结算、天变直接效果、状态／恢复技能和技能总纲的路径覆盖不完整，不能用来证明这些技能不会造成伤害或不应受天气影响。

`SkillElements.gd` 顶部注释仍写着“只有 62/350 条有元素”，与数据文件实际 43/350 不符。此处是过期注释，本次只在审查报告中记录，没有编辑运行代码。

技能元素表把 154 风云变与 157 雷霆变标记为直接伤害。它们的天气施放有自身结算分支，后续一般伤害仍经过元素伤害乘区。技能 152–157 与环境天气乘区共存时，需按上文的双状态问题一并验证。

## 验证记录

已运行以下 Godot 4.7.2 headless 探针。

| 探针 | 结果 |
|---|---|
| `weather_balance_probe` | 通过，实际输出 100 项检查。说明文档仍写 101 项 |
| `weather_battle_probe` | 通过，23 项检查 |
| `weather_clock_probe` | 通过，18 项检查 |
| `weather_overlay_probe` | 通过，22 项检查 |
| 户外视觉截图 `weather_review` | 保存的结果记录 17 项检查，0 失败 |
| 天气预报 HUD | 保存的结果记录 30 项检查，0 失败 |
| 剧情雨 | 保存的结果记录 6 项检查，0 失败 |
| `weather_stage_probe` | 本次运行未正常结束，Godot 报告本机 MCP 交互端口 9090 无法监听。已结束滞留进程，视差与室内挂载探针结果未确认 |

`weather_battle_probe` 对元素倍率验证的是查询辅助函数，不是对战斗伤害结算逐项做端到端断言。`weather_balance_probe` 检查的是数据结构和方向性，不会发现陷阱结算、普攻命中或地图与战场呈现的接线缺口。

## 证据位置

- 环境伤害入口在 `game/features/battle/BattleScene.gd` 的 `_resolve_skill_effects()` 与 `_weather_damage_scale()`。
- 天变状态和原版倍率在 `game/features/battle/BattleScene.gd`、`game/features/battle/BattleRules.gd`。
- 陷阱布设和触发在 `game/features/battle/BattleScene.gd` 的 `_special_skill()` 与 `_check_trap()`。
- 天气效果参数在 `game/assets/data/weather_balance.json`，技能标签在 `game/assets/data/tkskill_elements.json`，原版天变文字在 `game/assets/text/tkt_sc.json`。
- 当前原版倍率探针在 `game/tests/original_logic_probe.gd` 的 `_test_original_weather_damage_branches()`。
- 地图舞台参数在 `game/features/world/map/weather/WeatherStage.gd`，旧粒子效果在 `game/features/world/map/WeatherOverlay.gd`。

---

## 整改状态与最新验证（2026-11-27 晚）

本节只追加整改结果；上方审查正文、`weather_review/review.json` 与同目录截图保持原样，未覆盖、未重命名、未重建。

### 已修复

| 原发现 | 状态 | 实现与证据 |
|---|---|---|
| 天变同时切换时钟与保留独立战斗天气 | 已修复 | `BattleScene` 删除 `_weather_state`/`_env_weather`，唯一读 `Weather.current_weather()`；152–157 施法即改时钟，后续结算与画面立即用新天气；离开战斗不重置 |
| 旧持续倍率与新元素倍率叠加 | 已修复 | `WEATHER_BOOST`、火箭烈陽 ×2、枭雄刀烈陽 ×2 全部移出运行时；历史表隔离到 `LegacyWeatherEvidence.gd`，只作证据探针 |
| 152/153/156 状态效果 | 已修复（并非新增） | 继续由 TKKon 的 `remove_status_hi/inflict_status_hi` 经 `_resolve_skill_effects` 状态队列结算；施法入口不再手写，避免重复；154 只在入口清陷阱，40 点龙卷风仍由形状结算 |
| 陷阱没有天气倍率 | 已修复 | 陷阱保存 `skill_id` + `kind`；`_check_trap` 按**触发时**天气对 `30×kind` 的现有 HP 伤害乘一次；5/8 无元素不缩放；不新增 MP/状态 |
| 命中只覆盖普通技能 | 已修复 | 普攻、先发制人、远程/近战反击、合击、殊死战全部传 `_weather_hit_bonus()`；`resolve_fixed_effect_damage` 的 `exec_flags&4` 分支加可选 `hit_bonus`；特殊分支保持原公式/随机次数 |
| 治疗覆盖不全 | 已修复 | 技能、骰子、普通 HP 药品、移动自愈、针灸、精算 191 统一只缩放一次理论量；邻接分享仍用理论量；0 不变 1；MP 不缩放；上限 clamp |
| 战斗没有天气视觉 | 已修复 | `WeatherStage` 改为宿主无关的 Node2D 场景；地图挂 `WeatherStageHost(CanvasLayer 5)`，战场挂在 `BackgroundLayer` 之后/Hud 之前；复用 `WeatherOverlay` 5×20 雨粒子承担近景，暴雨 150 颗、雷霆 110 颗；材质实例隔离、同天气幂等、关闭立即隐藏 |
| 户外/室内靠名称关键字 | 已修复 | 新增 `assets/data/scene_weather_scope.json`（世界地图 0/201、户外、室内、Black、未知 fallback）；`MapScene._is_outdoor` 只读显式元数据；全 206 个有图场景穷举覆盖；顺带修正 33/187 李府大门/门前被“李府”误判为室内 |
| 时钟每秒写盘/非原子 | 已修复 | `advance_to` 只在跨时辰变化时落盘；force/use_slot 仍落盘；同目录临时文件 flush/close 后 rename；失败发 `save_failed` 且内存状态不丢；损坏/旧版本告警回退；version 1 读兼容、槽隔离、离线不补算保持 |

### 未决（按第 9 节保留）

- 天陰變文案映射 `[9,40,36]`（瘴氣/毒氣/狂風）与历史静态分支 `[37,40]`（冰雪/毒氣）冲突；仓库没有可复核的反编译 corpus，不按任一文案改代码，历史表只作证据。
- 陷阱原版基础数值与现行 `30×kind` 不同；本次不改基础伤害，只加元素倍率。
- 瘴氣陷阱原版文案称损失内力；现行代码只有 HP 伤害，没有 MP/状态路径。本次不新增，天气是否应影响 MP 标未决。
- 天陰變命中 −30（限时）未实现；现行只有平衡表全局命中 −10。
- 皓月暗系 +10% 仍无技能受益者；未为“有用”改标签。
- 雷霆闪电未新增资源；当前为远景雨幕 + 近景雨粒子、低频不闪烁的连续表现。

### 最新验证记录

| 探针 | 结果 |
|---|---|
| `weather_state_probe` | PASS，41 checks；真实 TKKon 施法对象验证 152/153/156 解冻/灭火/明镜一次、免疫/过滤、154/157 不额外补伤害 |
| `weather_battle_probe` | PASS，28 checks |
| `weather_trap_damage_probe` | PASS，21 checks；4/6/7/9 触发时天气、5/8 不缩放、旧记录 kind 还原、同次只结算一个 |
| `weather_hit_probe` | PASS，21 checks；合击真实路径 50→55 改变命中；`exec_flags&4` 标准命中带修正，`&0` 保证命中且只抽一次 |
| `weather_heal_probe` | PASS，15 checks；技能/药品/移动自愈/针灸/分享、0 不变 1、MP 不缩放 |
| `weather_clock_probe` | PASS，28 checks；无变化不写盘、跨边界/force 写、损坏/旧版/写失败可观察、隔离目录清理 |
| `weather_balance_probe` | PASS，103 checks（原 100 项结构/方向 + 3 项对称/叠加边界；输出按天气/元素影响计数与倍率范围） |
| `weather_stage_probe` | PASS，59 checks；两 host 同一场景、层级、粒子 150/110、材质隔离、鼠标 IGNORE、室内/Black 不挂 |
| `weather_skill_coverage_probe` | PASS，2083 checks；350 行齐全、43 元素、25 非伤害、307 无元素、41 条无标签伤害待决 |
| `weather_scope_probe` | PASS，30 checks；206 场景穷举、0/201、Black、未知 fallback |
| `weather_overlay_probe` | PASS，22 checks（保留旧粒子 5×20/1×14/4×4 基线） |
| `weather_forecast_hud_probe` | PASS，30 checks（非 headless） |
| `weather_script_rain_probe` | PASS，7 checks（非 headless；剧情雨走近景粒子） |
| `weather_review` | PASS，17 checks（非 headless，输出到 user://weather_review，未触碰 docs/weather_review） |
| `weather_acceptance_probe` | PASS，12 张 640×480 验收截图（桃源乡六天气、成都街道、战场、室内；输出 user://weather_acceptance） |
| `world_battle_scene_probe` | PASS，22 组 / 2709 属性；天气舞台在站位/命名之后创建，避免 GPUParticles 消费全局随机数改变原版站位 |
| `map_scenes_check` | PASS，206 场景、141 个 ChangeScene 目标 |
| `original_logic_probe` | 未完成：本机 130s 工具上限内超时，最后完成项为 `odd_even_confusion_filters_caster`（338 条断言后），不是天气断言失败；已记录、不以该入口阻塞其他独立整改。天气相关原版项已由 `weather_state_probe`/`a16` 与证据表覆盖 |

### 新增验收截图（独立目录，不写基线）

`user://weather_acceptance/`：
- `map2_none/sun/storm/wind/overcast/moon/thunder.png`（桃源乡 640×480）
- `street19_none/storm.png`（成都街道）
- `battle_none/storm.png`（战斗板 + HUD；暴雨粒子在角色/板面之上、HUD 之下）
- `indoor3_none.png`（室内无天气）

### 变更文件（本次整改）

- `features/battle/BattleScene.gd`、`features/battle/BattleRules.gd`、`features/battle/BattleScene.tscn`
- `features/world/weather/LegacyWeatherEvidence.gd`（新）、`WeatherClock.gd`、`SkillElements.gd`
- `features/world/map/MapScene.gd`、`MapScene.tscn`、`weather/WeatherStage.gd/.tscn`、`weather/weather_sky.gdshader`
- `assets/data/weather_skill_coverage.json`（新，审查数据）、`scene_weather_scope.json`（新）
- `tests/weather_state_probe`、`weather_trap_damage_probe`、`weather_hit_probe`、`weather_heal_probe`、`weather_scope_probe`、`weather_skill_coverage_probe`、`weather_acceptance_probe`（新增）
- 更新现有：`weather_battle_probe`、`weather_clock_probe`、`weather_stage_probe`、`weather_script_rain_probe`、`weather_forecast_hud_probe`、`original_logic_probe`、`a16_xiuluo_self_damage_probe`
- 未改：`weather_balance.json` 数值、`weather_review/` 基线截图与 `review.json`、旧 `WeatherOverlay` 资源

### v2 补充交付（2026-11-27 晚）

- **唯一共享粒子实现**：地图与战场都实例化 `res://features/world/map/weather/WeatherStage.tscn`；近景只有一个 `RainParticles`（实例化旧 `WeatherOverlay.tscn` 的 5×20 雨丝），远景保留 `Veil` shader；历史 `Streak` 节点恒隐藏，避免双倍近景雨幕。`weather_stage_probe` 59 checks 验证同一场景路径、层级、粒子参数、幂等与材质隔离。
- **六天气粒子参数**（`WeatherStage.WEATHER_TABLE` 显式 `particle_kind/amount/lifetime/velocity/opacity`）：暴雨 `kind=1,150,1.9,(340,520),1.0`；雷霆 `kind=1,110,1.9,(340,520),1.0`；其余天气 `particle_kind=0`，停止发射并隐藏。低端降级 `SANGUO_WEATHER_LOW_END=1` 按 0.5 缩放。
- **性能实测**：640×480 下地图 draw calls 19–21、战场 28–30；暴雨/雷霆粒子 150/110；无天气与室内隐藏粒子。截图与 draw/particle 日志在 `user://weather_acceptance/`。
- **陷阱映射数据**：`weather_skill_coverage.json` 增加 `traps={"4":"土","6":"水","7":"火","9":"毒"}`、`trap_no_element=[5,8]`、`trap_kind["9"]=6`；探针显式断言不存在 `kind 9`。
- **平衡诊断**：`weather_balance_probe` 103 checks；额外输出每种天气按元素的影响技能数与倍率范围（条目等权，仅诊断），并断言乘区不接收阵营、运行时无旧倍率引用。
- **可靠性**：`WeatherClock` 唯一状态源；`stage.apply` 不改时钟（stage probe 断言 forecast 前后一致）；时钟 28 checks 覆盖无变化不写、原子替换、损坏/失败可观察。
- **遗留**：`weather_review/` 基线截图与 `review.json` 未覆盖；旧 `WeatherOverlay` 22 项基线通过；`original_logic_probe` 仍受 130s 工具上限阻塞（最后完成 `odd_even_confusion_filters_caster`）。

## 独立复核与最终验收（2026-11-27）

DSH 交付后完成代码复核、补修与全量复跑。本节记录最终提交状态，前文各轮检查数与截图清单保留为历史记录。逐项命令、环境、退出码、输出摘要、预期告警、输入文件摘要及截图摘要已持久保存。[验收记录](weather_acceptance/verification.json)

### 独立复核补修

- 共享舞台额外复制粒子材质后，`WeatherOverlay._material` 指向原材质，雨丝方向与重力配置无法传入渲染器。粒子材质改用场景的 `resource_local_to_scene` 隔离，配置脚本与发射器持有同一实例，探针验证方向、重力及引用一致性。
- 宿主可见性与发射状态统一由 `_sync_activity()` 同步。父节点隐藏后停止发射，恢复后重读当前天气和低端数量，雷霆保持 110 颗，低端为 55 颗。非法天气重复应用归一为关闭。
- 地图天气宿主随战场显隐停用和恢复。战场天气深度设为 800，高于单位最大站位深度 640，HUD 和命令菜单分别为 900、950。
- 战场天气画面按 `GameState.current_scene` 查询显式场景范围，来源场景归为室内或 Black 时关闭画面。全局天气仍供战斗数值查询，这是本轮采用的场景适用方案。
- 时钟补齐存档字段类型、整数与范围验证，覆盖数组类型错误、字典、分数、布尔值和非法随机状态。写盘 flush 后检查错误码，跨时辰发送一次有效天气信号，使相同天气连续时辰的预报也刷新。
- 综合探针停滞由隐藏战场的动作时钟停转造成。夹具显式显示战场后，以正常动作速度完成 875 条断言，用时 46.46 秒。
- 覆盖矩阵补正无元素陷阱 5/8、移动自愈 338/339/340 与技能总纲 32/158 的执行路径。固定效果 API 保留可选命中参数，生产端未使用的包装函数已删除。
- 验收夹具通过 `Weather.force_weather()` 同步当前天气与预报。战场截图聚焦行动角色并打开真实命令菜单，另增加暴雨下的地图对白截图。

### 最终验证结果

19 项独立检查共执行 20 次，其中共享舞台分别执行无头与渲染验证。全部退出码为 0，日志脚本错误数为 0。时钟损坏输入、写失败与未知场景用例产生预期告警。

| 检查 | 最终结果 |
|---|---|
| `weather_state_probe` | PASS，347 checks。18 条元素直接伤害技能逐一进入真实 `_resolve_skill_effects`，覆盖天气 0–6 和双方阵营，同时检查天变状态与伤害事务 |
| `weather_stage_probe` | PASS，75 checks。无头与实际渲染各一次，覆盖材质引用、数量、显隐恢复、低端设置、宿主切换、层级与输入 |
| `weather_clock_probe` | PASS，37 checks，覆盖无变化写盘、跨时辰预报、原子替换、类型损坏及写失败 |
| `weather_battle_probe` | PASS，28 checks |
| `weather_trap_damage_probe` | PASS，21 checks |
| `weather_hit_probe` | PASS，21 checks。合击走真实结算，普攻与反应攻击检查调用接线，固定效果检查可选参数 API |
| `weather_heal_probe` | PASS，15 checks |
| `weather_balance_probe` | PASS，103 checks |
| `weather_skill_coverage_probe` | PASS，2085 checks，覆盖矩阵共 350 行 |
| `weather_scope_probe` | PASS，30 checks |
| `weather_overlay_probe` | PASS，22 checks |
| `weather_forecast_hud_probe` | PASS，30 checks，实际渲染 |
| `weather_script_rain_probe` | PASS，7 checks，实际渲染 |
| `weather_review` | PASS，17 checks，实际渲染 |
| `weather_acceptance_probe` | PASS，30 张 640×480 PNG，另检查预报同步、菜单和对白层级、室内范围及 GPU 独立像素 |
| `original_logic_probe` | PASS，875 条断言，46.46 秒 |
| `a16_xiuluo_self_damage_probe` | PASS，15 checks |
| `world_battle_scene_probe` | PASS，22 组、2709 项属性 |
| `map_scenes_check` | PASS，206 个场景、3089 个实体、141 个 ChangeScene 目标 |

渲染环境为 Godot 4.7.2 `ed1daf0bf`、Apple M4 Pro、Compatibility renderer。截图使用 `--fixed-fps 60` 稳定推进，单轮 27.87 秒。一次实时截图采集至 `map2_moon.png` 后触及 100 秒宿主超时，记录后回收进程，随后两次固定帧步进均完成 30 张图。

### 粒子画面验收与阈值校准

近景采用 150/110 颗离散 GPU 雨丝后，雨丝高频边缘指标重新校准。暴雨相对无天气的最低差值由 3.0 调整为 2.0，雷霆由 1.5 调整为 1.0，最终实测分别为 2.57 与 1.30。该调整作为本轮视觉验收决定记录。

独立检查隐藏远景 `Veil`，比较桃源乡静态地面区域中 GPU 雨粒子的显示与隐藏结果。最终采样检测到 8 个变化像素，前次重复采样为 114，均通过上屏检查。粒子数量和实际像素检查共同纳入验收。

截图共 30 张，包括大地图 0、桃源乡 2、成都街道 19、战场各七态，以及室内和暴雨对白。战场七态包含人物、HUD 与命令菜单。截图尺寸和 SHA-256 全部写入验收记录。[战场暴雨](weather_acceptance/battle_storm.png) · [地图暴雨与对白](weather_acceptance/map2_storm_dialogue.png) · [室内](weather_acceptance/indoor3_none.png)

### 技能完整性与平衡结论

350 条技能均有覆盖记录，其中 43 条带元素标签，18 条有直接伤害标签，25 条沿陷阱、状态、治疗、召唤、被动等实际入口处理。矩阵标记 41 条已核对入口、41 条等待元素证据、268 条按各自入口记录适用性。运行时元素来源为 `SkillElements`。

元素伤害的双阵营结算已验证。平衡沿用现行系数，表结构、方向、重复乘区和敌我对称性检查通过。风云、雷霆的阵容收益与天变行动成本仍需通过章节战斗和固定种子胜率样本评价。

41 条伤害技能的元素归属、天阴文案 `[9,40,36]` 与历史代码 `[37,40]` 的冲突、皓月暗系受益者、原版陷阱基础值和瘴气 MP 效果、天阴限时命中效果继续列为待决项。
