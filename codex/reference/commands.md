# SCE 脚本指令表

<small>操作码来源：`game/assets/data/DEFCMD.LST` + `sub_40EBD4`；描述与参数语义来源：`tools/TKSSuite/mat_editor/mat_script_desc.py` SCRIPT_CMD_DESC / SCRIPT_CMD_PARAMS（含反编译引证）。</small>

| 指令 | 语料中出现次数 | 参数数 | 参数含义 |
|---|---|---|---|
| TalkB | 10176 | 4 | 1·实体, 2·文本ID, 3·立绘/头像帧, 4·对话框位置 |
| CheckFlag | 2573 | 3 | 1·标志ID(0-1023), 2·期望值, 3·操作符 |
| End | 2428 | 1 | 1·结束模式 |
| SetPos | 2308 | 4 | 1·实体, 2·X, 3·Y, 4·朝向 |
| Disable | 2220 | 1 | 1·实体 |
| Enable | 2112 | 1 | 1·实体 |
| AddFlag | 1390 | 2 | 1·标志ID(0-1023), 2·增量 |
| SetWalk | 1368 | 3 | 1·实体(仅type200), 2·目标X, 3·目标Y |
| GetItem | 1328 | 2 | 1·道具ID, 2·数量(正=获得 负=移除) |
| SetWait | 1286 | 3 | 1·实体, 2·最小tick, 3·最大tick |
| CheckResult | 1260 | 2 | 1·变量槽, 2·期望值 |
| WaitWalk | 1196 | 2 | 1·实体(仅type200), 2·模式 |
| Switch | 1143 | 2 | 1·实体(仅type200), 2·模式 |
| FadeIn | 691 | 4 | 1·R, 2·G, 3·B, 4·每步延迟ms |
| SetVisible | 664 | 2 | 1·实体, 2·标志 |
| Attribute | 664 | 3 | 1·目标, 2·属性, 3·变化值(正=增 负=减) |
| SetNowDef | 641 | 3 | 1·实体, 2·链, 3·新位置(1-based) |
| SetFlag | 640 | 2 | 1·标志ID(0-1023), 2·值 |
| MenuTalk | 580 | 2 | 1·文本ID(选项), 2·变量槽(存选中索引) |
| FadeOut | 545 | 4 | 1·R, 2·G, 3·B, 4·每步延迟ms |
| PlayerAct | 513 | 1 | 1·模式 |
| SetCursor | 363 | 3 | 1·Cur.JVG块, 2·帧延迟, 3·显隐 |
| Note | 261 | 2 | 1·标记槽(0-999), 2·值 |
| CheckItem | 259 | 3 | 1·道具ID, 2·期望数量, 3·操作符 |
| CheckTeam | 231 | 3 | 1·类别, 2·值, 3·操作符 |
| TalkA | 180 | 5 | 1·实体, 2·文本ID, 3·立绘/头像帧, 4·对话框位置, 5·持续帧数 |
| SetTick | 175 | 2 | 1·实体, 2·tick周期(帧) |
| SetChaPic | 145 | 2 | 1·实体(仅type200), 2·Cha.JVG立绘块 |
| ChangeScene | 137 | 4 | 1·场景ID, 2·玩家X, 3·玩家Y, 4·朝向 |
| War | 130 | 1 | 1·战斗ID |
| Redraw | 106 | 1 | 1·帧数 |
| SetTalkB | 93 | 4 | 1·实体, 2·文本ID, 3·立绘/头像帧, 4·对话框位置 |
| SetBlock | 92 | 2 | 1·传送点实体(仅type10), 2·封锁 |
| TeamMember | 91 | 2 | 1·角色, 2·模式 |
| SetMusic | 78 | 2 | 1·场景ID, 2·音乐ID |
| SetCamera | 58 | 1 | 1·实体 |
| SetAni | 40 | 7 | 1·实体, 2·Ani.JVG块, 3·帧起点, 4·帧终点, 5·当前帧, 6·保留末帧, 7·循环 |
| BlackTalk | 31 | 4 | 1·文本ID, 2·X, 3·Y, 4·颜色索引 |
| BuyMenu | 30 | 3 | 1·商店编号, 2·分类, 3·附加参数 |
| Nop | 29 | 1 | 1·填充 |
| StopWalk | 27 | 2 | 1·实体(仅type200), 2·方向 |
| CheckMember | 26 | 4 | 1·角色, 2·属性类型, 3·期望值, 4·操作符 |
| PlaySound | 21 | 2 | 1·音效ID, 2·循环 |
| DoTalkB | 21 | 0 | — |
| Random | 17 | 3 | 1·变量槽, 2·最小值, 3·最大值 |
| SetFlagVar | 17 | 2 | 1·标志ID, 2·变量槽 |
| MiniGame | 13 | 3 | 1·游戏类型, 2·通关分阈值, 3·比较模式 |
| SetPlayer | 12 | 1 | 1·实体(须type200) |
| SetEnabled | 12 | 2 | 1·实体, 2·标志 |
| SlideTo | 11 | 3 | 1·目标X(视口中心), 2·目标Y, 3·帧数(时长) |
| SysTalk | 7 | 6 | 1·文本ID, 2·字体/颜色索引, 3·持续帧数, 4·闪烁, 5·位置, 6·追加 |
| Else | 5 | 0 | — |
| StopSound | 4 | 1 | 1·音效ID |
| SetSwitch | 3 | 2 | 1·开关槽(0-31), 2·值 |
| PlayMusic | 3 | 2 | 1·音乐ID, 2·循环 |
| SetWeather | 3 | 2 | 1·天气类型, 2·开关 |
| TheEnd | 3 | 1 | 1·结局ID |
| ShowMenu | 1 | 1 | 1·菜单类型 |
| SetView | 1 | 2 | 1·世界X, 2·世界Y |


## 语料中未出现的标准指令

SetHint, SetScene, SetShadow, SetVar, AddFlagVar, Fix, Yield, Jump, ShowText, MenuChoice, SetPosFade, SceneFade, SceneBGM, Camera, WaitInput, SetGlobal, SetWord, WaitTimer, Music
