# BUG-056【待核实】灭魂击（skill 63）的「生命值减少 20%」在复刻端没有实现

**发现时间**：2026-11-19 09:2x
**场景**：War98 对五爪金龙
**级别**：待核实（影响 T50 战术选择，不是硬阻断）
**状态**：已取证；**未改代码**

## 现象

许褚移动到 `(15,14)`，紧贴 `#五爪金龙` 所在的 `(16,14)`：

```
命令菜单：移 动 / 攻 击 / 武术技能 / 物 品 / 防 御 / 待 机
武术子菜单：重 锤27 / 狮 子 吼27 / 连 击22 / 震 击13 / 灭 魂 击36
选择「灭 魂 击」后 targets = [{cell: [16,14], input_position: [364.57, 195.67]}]
点击目标后 → 回到行动选择，但 五爪金龙 hp 仍为 4384（完全没变）
```

即：**技能选择了、目标锁定了、流程走完了，血量没有变化。**

## 代码侧的定位（只读，未改）

1. `game/features/battle/BattleScene.gd` 的 `_resolve_skill_effects()` 用
   `skill_id` 硬编码分支来做特殊伤害：
   ```gdscript
   if rainbow_effect: ...
   elif skill_id == 70 and ... : rocket_damage
   elif skill_id == 113 and ...: five_peaks_damage
   elif skill_id == 50 and ... : combo_damage
   elif skill_id == 112 and ...: ...
   else: <通用物理/魔法伤害>
   ```
   **没有 `skill_id == 63` 的分支**，于是灭魂击走 `else` 的通用伤害路径。

2. `game/features/battle/BattleRules.gd`：
   - `SKILL_FLAT_DAMAGE := {118: 3000}` —— 只登记了腾龙八齐；
   - `skill_flat_damage()` 里有 `128 断头斩`、`58 五禽功`、`45 逆袭` 的专门公式，
     **没有 63 灭魂击**；
   - `SKILL_DAMAGE_SCALE := {113:3.0, 114:10.0, 56:3.0, 136:1.5}`，也没有 63。

3. `hp_pct` 字段：`tkskill.json` 里 `index 63` 的 `hp_pct = 0`，
   且全仓库 `.gd` 对 `hp_pct` 只有数据层引用，**战斗计算从不读它**。
   所以「20%」不是通过 `hp_pct` 表达的，需要另找原版依据。

## 待核实的原版依据

`tkt_sc_by_id.json` 的技能说明写着：

> 《灭魂击》武术类技能 耗费内力：40
> 对目标敌人发动灭魂一击，**若攻击命中，目标敌人生命值减少 20％**。

同类还有 `64 灭灵击`（内力减少 40%）。两者都需要：
- 确认原版是按 `当前 HP` 还是 `最大 HP` 的 20%；
- 确认命中判定走哪条链路（`resolve_fixed_effect_damage` 的 exec_flags & 4？）；
- 确认是否受 `role`/`special_flag` 免疫影响（金龙 `special_flag` 值需查）。

参考入口：`43E980`（伤害/加成汇总）、`4400DC`（命中判定）。
本轮**没有**深入反编译核对，因此不给出实现方案。

## 影响

- T50 如果指望「灭魂击削 20% × 5 次 = 打掉金龙」的战术，目前不成立。
- 但这不是 T50 的唯一打法；`warpc 134` 的 `physical_resist = 0`，
  普通物理伤害不打折，理论上可以硬打，只是需要队伍能扛住
  `118 腾龙八齐`（全体 3000 伤害）。

## 未做

- 未修改 `BattleScene.gd` / `BattleRules.gd`。
- 未添加任何 20% 削血的临时实现（缺少原版依据，不能凭说明文本臆造）。
