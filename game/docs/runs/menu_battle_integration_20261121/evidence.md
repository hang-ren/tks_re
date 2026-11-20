# 菜单与战斗修复整合

2026-11-21，合并提交 `20c2e78f3` 将以下提交合入 Desktop 的 main 分支。

- `569042d72`，原版人物首次入队成长、数据初始化和原生存档。
- `06be46663`，战斗技能与物品列表。
- `c6401409d`，装备属性预览跟随列表选择。
- `33cc9c58e`，战斗指令文字与选择期间的边缘滚屏。
- `287c33e00`，菜单和执行层的道具权限。

整合前 DSH 的运行实例尚未加载这些修改。整合后已通知其从安全存档重启。
已有未提交的 StoryPilot、工程设置、剧情记录与存档均保留。
缺陷台账的本地修改在合并时单文件暂存，恢复后已核对差异仅含本轮合入的战斗状态记录。

所有检查通过真实工程场景启动，使用独立存档和桥接端口。

| 日志 | 探针 | 通过 |
|---|---|---|
| permissions.log | a22_enter_type_guard | 380 |
| viewport.log | battle_viewport_interaction | 5143 |
| party.log | review_party_initialization | 26 |
| popup.log | battle_choice_popup_input | 11 |
| equip.log | menu_detail_drag | 23 |

本轮仅验证所列断言。完整原版录像、间歇性精灵发暗的成对现场与窗口尺寸像素对照仍待补齐。
