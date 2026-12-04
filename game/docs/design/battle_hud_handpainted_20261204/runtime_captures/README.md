# 战斗 HUD 实机截图

由 `game/tests/video_battle_ui_probe.tscn` 在 640×480 逻辑分辨率下开窗运行生成；归档单图缩放为 640×480。原稿与实机对照使用同一 640 视口。最终一轮已隐藏调试用自制光标后截图。

## 截图

- `selection_actor.png`：当前角色的手绘角色纸、顶部行动横卷与左下行动名牌。
- `selection_enemy.png`：悬停敌人时的目标纸条、等级、气血与物抗/法防；左上仍保持当前角色。
- `command_menu.png`：手绘指令木牌与原有指令行。
- `item_popup.png`：战斗物品列表，使用真实物品 101「小续命丹」及其真实说明；含木牌底板、纸签标题、朱砂悬停条、物品说明与数量，说明卡随文本自适应宽高。
- `skill_popup.png`：战斗技能列表，含木牌底板、纸签标题、朱砂悬停条与自适应技能说明纸卡。
- `battle_hud_runtime.png`：以上状态的拼图（640×480 单图）。

## 验证

- `VIDEO_BATTLE_UI` 开窗 `PASS checks=21 errors=0`；无头 `PASS checks=16 errors=0`
- `BATTLE_VIDEO_FLOW PASS checks=43 errors=0`
- `BATTLE_HUD_FACTION_COLOR PASS checks=31 errors=0`
- `BATTLE_UI_HIDE PASS checks=28 errors=0`
- `BATTLE_HUD_EFFECTS PASS checks=42 errors=0`
- `BATTLE_CHOICE_POPUP_INPUT PASS checks=14 errors=0`
- `BATTLE_VIEWPORT_INTERACTION PASS checks=61 errors=0`
- `MENU_ART PASS checks=26 errors=0`
- `WORLD_BATTLE_SCENE PASS groups=22 properties=2710`

目标纸条中的“畏火”按概念稿专属信息处理：原版 `WarPC`、`WarData`、`TKDefUnit`、`TKKon` 没有元素弱点字段；实机改显示真实物抗/法防。
