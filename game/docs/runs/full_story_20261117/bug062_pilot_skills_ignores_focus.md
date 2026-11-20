# BUG-062：`StoryPilot` 的技能页行列表忽略 `focus`，槽位模式下报错数据

**发现时间**：2026-11-20 11:4x
**严重性**：诊断工具缺陷（非游戏逻辑缺陷），但会**误导装配流程**

## 现象

在技能页把焦点移到技能槽（`focus >= 4`）后，游戏 UI 的左侧列表
应当切换成 `state 20..39` 的**已学技能**（`GameMenuData.learnable_skills` 的
`slot_focus` 分支）。但 `inspect` 返回的 `rows` 仍然是 `state 10..19` 的
可学技能（解毒术/挣脱术/敏捷术…），完全不含目标技能 `113 连破五岳`。

## 根因

`game/app/diagnostics/StoryPilot.gd:388`：

```gdscript
var skills: Array = menu._learnable_skills(menu._skill_category)   # ← 漏了 focus
```

`_learnable_skills(category, focus)` 的签名带第二个参数，游戏内 UI
（`GameMenuSkillsPage.gd:11`）调用时传的是：

```gdscript
var rows := _learnable_skills(_state.skill_category, _state.skill_focus)
```

所以真实 UI 是对的，**只有 inspect 的报告没传 focus**，
导致报告出来的行列表与屏幕上看到的不是同一份数据。

## 影响

- 无法通过 `inspect` 定位槽位模式下的技能行坐标，只能靠截图盲点。
- 违反工具「报告即真实」的约定：`rows` 与 UI 不一致。

## 修复

`StoryPilot` 第 388 行补上 `menu._skill_focus`：

```gdscript
var skills: Array = menu._learnable_skills(menu._skill_category, menu._skill_focus)
```

## 状态

待修复（本轮先记录，随后改并跑回归）。
