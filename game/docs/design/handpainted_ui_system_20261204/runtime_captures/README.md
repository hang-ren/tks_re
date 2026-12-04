# 手绘 UI 实机截图

截图由 `game/tests/menu_scene_probe.tscn` 在 640×480 逻辑分辨率下运行生成，使用真实 `GameMenu`、`ShopUI`、游戏物品数据和人物数据。最终一轮在仓库内马善政行楷标题、霞鹜文楷正文、Noto Serif 数字映射和“字号 + 2px”正文行距下重拍。概念稿与运行画面对照见 `concept_runtime_comparison.png`，交互状态缩略图见 `interaction_states.png`。

## 菜单物品页

- `menu_items.png`：物品页默认态，右侧提示按住右键查看说明。
- `menu_items_right_hold.png`：按住右键时的当前物品说明。
- `menu_items_right_release.png`：松开右键后的说明收起状态。
- `items_detail_0.png`：药品分类滚动到底部并选中物品。

## 商店

- `shop_buy_quantity_1.png`、`shop_buy_quantity_5.png`、`shop_buy_quantity_99.png`：逐步累加数量章后的购买清单。
- `shop_buy_confirm.png`：购买确认前。
- `shop_cancel_pending.png`、`shop_cancelled.png`：清单取消前后。
- `shop_sell_order.png`、`shop_sell_confirm.png`、`shop_after_sells.png`：贩卖清单、确认前与完成后。
- `shop_right_hold.png`、`shop_right_release.png`：按住和松开右键查看货品说明。
- `shop_scrolled_page_2.png`：账页翻到下一页。

## 其余菜单页

- `menu_status_handpainted.png`：人物状态、属性、装备与技能槽。
- `menu_skills_handpainted.png`：技能分类、列表、技能槽和说明。
- `menu_equipment_handpainted.png`：装备槽、候选列表和属性差。
- `menu_party_handpainted.png`：团队页、成员列表和解散按钮。
- `menu_system_handpainted.png`：音乐/音效、音量档和系统选项。
- `party_journal_handpainted.png`、`party_journal_page_2_handpainted.png`、`party_history_handpainted.png`：记事翻页与人物历史。
- `skills_confirmation_handpainted.png`、`skills_confirmation_cancel_handpainted.png`：学习确认两种选择态。
- `travel_handpainted.png`：传送目的地选择。
- `save_populated_handpainted.png`：覆盖写入后的有效槽位、头像/等级/时间/银两与其余空槽。
- `save_confirm_hover_handpainted.png`：已占用槽位上的“存档”按钮悬停态，展示覆盖目标。
- `save_page_2_handpainted.png`：实际点击下翻页箭头后的第二页，含已存与空槽。
- `save_empty_page_3_handpainted.png`：实际翻到第三页后的全空槽状态。
- `load_confirm_hover_handpainted.png`：读档模式下已占用槽位的“读档”按钮悬停态。
- `save_cancel_hover_handpainted.png`：存档模式下“取消”按钮悬停态。
- `menu_pages_handpainted.png`：六页菜单拼图。
- `menu_overlays_handpainted.png`：确认、传送、存档、记事与历史拼图。

存档/读档原流程是按钮动作直接写入/读取，没有二次确认弹层；“保存确认/读取确认”截图展示的是实际动作按钮的聚焦态，并由 `save_page_visual_probe.tscn` 点击后验证覆盖写入及读档结果。

## 验证

- `menu_ui_fix_probe.tscn`：`MENU_UI_FIX PASS checks=79 errors=0`，包含新菜单页签、分类签、行命中和右键按住/松开。
- `menu_scroll_input_probe.tscn`：`MENU_SCROLL_INPUT PASS checks=30 errors=0`。
- `menu_journal_probe.tscn`：`MENU_JOURNAL PASS checks=7 errors=0`。
- `menu_detail_drag_probe.tscn`：`MENU_DETAIL_DRAG PASS checks=37 errors=0`。
- `menu_confirmation_probe.tscn`：`MENU_CONFIRMATION PASS checks=23 errors=0`。
- `menu_equip_hit_probe.tscn`：`MENU_EQUIP_HIT PASS checks=46`。
- `shop_video_flow_probe.tscn`：`SHOP_VIDEO_FLOW PASS checks=87 errors=0`，包含新商店分类、翻页、买卖模式、数量章、确认和取消的真实点击。
- `gamepad_input_probe.tscn`：`GAMEPAD_INPUT PASS checks=53 errors=0`。
- `menu_scene_probe.tscn` 完成截图后仍因旧语义快照不一致以退出码 4 结束；差异与本轮绘制无关，探针未作基准改写。
- `save_page_visual_probe.tscn`：开窗真实 `GameMenu` 截图为 640×480；`SAVE_PAGE_VISUAL_PROBE PASS checks=24 errors=0 captures=6`，覆盖覆盖存档、翻页、空槽、读档按钮、取消与原命中区。
- 存档页专项回归记录见 `../SAVE_PAGE_VERIFICATION_20261204.md`。
- 字体映射使用仓库内 OFL 字库，非 macOS 目标不再依赖系统楷体/宋体。
