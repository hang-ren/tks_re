# R01 TKAct 多层动作运行时接入（2026-11-13）

本轮继续只依据 2002 原版数据与 `TKSSuite` 文档，不使用 2013 强化版逆向代码。

## 已确认的原版链路

- `WarPC[525] → TKKon.tkact_id → TKAct` 是普通攻击动作链。
- `WarPC[273 + skill_id] → TKKon.tkact_id → TKAct` 是角色使用技能时的动作链；`tkact_id=-1` 时继承普通攻击动作。
- TKAct 方向表为 4 行 × 8 槽，槽值是 1-based layer slot。
- layer type 1 使用 `Aa.jvg`，type 2/3 使用 `Af.jvg`，type 4 是坐标锚点，type 5 是结束标记，不直接绘制。
- 记录级总帧数来自 `param16[2]`；图层自己的 `first_frame/last_frame/loop_behavior/start_delay` 控制显示区间。

依据：`tools/TKSSuite/docs/tksexe/tkact_record_structure.md`、
`tools/TKSSuite/docs/tksexe/animation_sprite_binding.md`、
`tools/TKSSuite/docs/tksexe/direction_mapping.md`，以及已有
`game/docs/evidence/original_tks_r01_tkact_gap_20261113.md`。

## 本轮实现

- `GameSkillCatalog.tkact_action()` 保留完整方向表、图层槽位、偏移、帧区间和推进字段。
- `GameSkillCatalog.skill_anim()` 接入技能动作链。
- `BattleUnit.tscn` 预置 `ActionLayers/Layer0..Layer7`，由节点脚本统一管理动作层，避免战斗运行中继续 `Node.new()`。
- `BattleScene` 按 TKAct 方向表生成 Aa/Af 多层 Sprite2D，使用原始帧 offset 加图层方向 offset；动作播放使用原版 60ms 逻辑节拍。
- 普通攻击与技能现在分别读取普通攻击动作和技能动作记录；技能不再默认复用普通攻击的 Aa 主块。

## 验证

```text
SCENE_ARCH scripts=70 scenes=267 nodes=18789 data_constructors=29 failures=0
SCENE_ARCH PASS
TKACT_ACTION PASS
BATTLE_PROBE PASS
Scene regression: 24/24 passed
```

`TKACT_ACTION` 探针确认：650 条 TKAct 均可解析；记录 3 的图层类型为 `[1,2,2,3,3]`；角色 36 技能 11 正确绑定 `TKAct 7`，且保留 4 个动作层。

## 尚未完成

本轮只完成动作数据链和多层绘制骨架。受击/死亡动作、逐层 blend 参数、移动步进事件、真实原版逐帧截图对照仍未完成；C9 继续保持 `partial`，不能把本轮接入当作全量视觉验收完成。
