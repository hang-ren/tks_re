class_name GameMenuState
extends RefCounted
## 菜单会话的选择状态；由控制器与页面共享，不引用场景节点。

var page := 0
var party_index := 0
var skill_category := 0
var skill_focus := -1
var skill_row := 0
var skill_scroll := 0
var pending_skill_id := -1
var skill_confirm_choice := 0
var item_category := 0
var item_row := 0
var item_scroll := 0
var equip_slot := 0
var equip_row := 0
var equip_scroll := 0
var team_tab := 0
var journal_page := 0
var save_mode := 0
var save_page := 0
var hover := Vector2(-1, -1)
var click_row := -1
var detail_item := -1
var travel_choice := 0
