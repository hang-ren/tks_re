extends Node
## 物品/装备页「右键说明」的显示时机回归。
##
## 原版语义（用户 2026-11-26 更正）：
##   **按住右键**后，指针 hover 到列表哪一行就显示该行物品/装备的说明；
##   **松开右键**立即消失；**指针移出列表行**也立即消失。
##   不是「点一下常驻」，也不是「按住期间离开行仍保留上一行」。
##
## 说明：GameMenu 是 Control 派生的场景脚本，在裸 Node 探针里实例化会卡在
## 依赖的 autoload 初始化上，所以这里做**结构化断言**（读源码 + 校验几何常量），
## 行为验证走真实场景探针（tests/menu_equip_hit_probe.gd）。

const MENU := "res://features/ui/GameMenu.gd"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("MENU_DETAIL_DRAG ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var src := FileAccess.get_file_as_string(MENU)
	if src.is_empty():
		errors.append("cannot read GameMenu.gd")
		return

	# ---- 1. 右键按下：置 held 并显示指针所在行 ----
	_check("has_held_state", src.contains("var _detail_held"))
	_check("press_holds_detail", src.contains("_detail_held = true"))
	_check("press_sets_detail", src.contains("_detail_item = row_item"))

	# ---- 2. 松开右键：**立即**清空说明，不留常驻 ----
	var release_at := src.find("MOUSE_BUTTON_RIGHT and not mouse.pressed")
	_check("release_branch_found", release_at >= 0)
	var release_end := src.find("\nfunc ", release_at) if release_at >= 0 else -1
	var release_block := src.substr(release_at, release_end - release_at) \
		if release_at >= 0 and release_end > release_at else ""
	_check("release_clears_held", release_block.contains("_detail_held = false"))
	_check("release_clears_detail", release_block.contains("_detail_item = -1"))
	# 旧实现的两个常驻标记必须彻底消失。
	_check("no_dragging_flag", not src.contains("_detail_dragging"))
	_check("no_repeat_press_flag", not src.contains("_detail_repeat_press"))

	# ---- 3. 按住右键移动：hover 换行；移出列表行立即清空 ----
	_check("motion_checks_held",
		src.contains("if _detail_held and (_page == 2 or _page == 3):"))
	_check("motion_recomputes_row", src.contains("var drag_row := _row_at"))
	_check("motion_updates_detail", src.contains("_detail_item = drag_item"))
	_check("motion_clears_when_outside",
		src.contains("var drag_item := _row_item(drag_row) if drag_row >= 0 else -1"))
	_check("motion_refreshes", src.contains("_refresh_pages()"))
	var hold_at := src.find("if _detail_held and (_page == 2 or _page == 3):")
	var hold_block := src.substr(hold_at, 700) if hold_at >= 0 else ""
	_check("motion_returns_early", hold_block.contains("return"))

	# ---- 4. 左键 / 关闭菜单仍清空 ----
	_check("left_click_clears_detail",
		src.contains("_detail_held = false\n\t\t\t_detail_item = -1\n\t\t\t_on_click(mouse.position)"))
	_check("has_clear_detail_helper", src.contains("func _clear_detail() -> void:"))
	var close_at := src.find("func close() -> void:")
	var close_block := src.substr(close_at, 900) if close_at >= 0 else ""
	_check("close_clears_detail", close_block.contains("_detail_item = -1"))

	# ---- 5. 非物品/装备页右键仍是关闭菜单 ----
	_check("other_pages_close", src.contains("func _handle_right_click(pos: Vector2)"))

	# ---- 6. 几何常量与 _row_at 的分支一致 ----
	_check("item_row_geometry", src.contains("(pos.y - 103) / 31"))
	_check("equip_row_geometry", src.contains("(pos.y - 83) / 31"))
	_check("item_row_bounds", src.contains("103 + 31 * 10"))
	_check("equip_row_bounds", src.contains("83 + 31 * 12"))

	# ---- 7. 记事/功绩：箭头可翻页；滚轮不再改页码 ----
	_check("journal_arrow_prev", src.contains("_journal_page -= 1"))
	_check("journal_arrow_next", src.contains("_journal_page += 1"))
	_check("journal_wheel_pages",
		src.contains("_journal_page = clampi(_journal_page + delta, 0, pages - 1)"))

	# ---- 8. 说明框资源与尺寸（原版 Mu 158、372x113、行高 16）----
	var items_src := FileAccess.get_file_as_string(
		"res://features/ui/menu/GameMenuItemsPage.gd")
	_check("items_use_shared_detail", items_src.contains("_draw_item_description(_state.detail_item"))
	var page_src := FileAccess.get_file_as_string("res://features/ui/menu/GameMenuPage.gd")
	_check("shared_detail_uses_frame_158", page_src.contains("_blit(158, 252"))
	_check("shared_detail_wraps_at_16", page_src.contains("350, 16, MenuFont.palette(16)"))
	_check("shared_detail_draws_extra_panel",
		page_src.contains("_draw_item_extra(item_id, box_y)"))
	_check("extra_panel_uses_mu_158", page_src.contains("_mu(158)"))
	_check("extra_panel_keeps_bottom_border", page_src.contains("StyleBoxTexture"))
	var extra_item := 0
	for item in GameData.item_by_index:
		var item_id := int(item.get("item_id", -1))
		if item_id > 0 and not GameData.item_extra_description(item_id).strip_edges().is_empty():
			extra_item = item_id
			break
	_check("hidden_attribute_item_exists", extra_item > 0)
	_check("hidden_attribute_text_nonempty",
		GameData.item_extra_description(extra_item).strip_edges() != "")
	var equip_src := FileAccess.get_file_as_string(
		"res://features/ui/menu/GameMenuEquipmentPage.gd")
	_check("equipment_use_shared_detail", equip_src.contains("_draw_item_description(_state.detail_item"))
	_check("equipment_delta_tracks_selected_row", equip_src.contains("var selected_index := _state.equip_row"))
	_check("items_guard_visible_row", items_src.contains("row_index < mini(10, rows.size())"))
	_check("equipment_guard_visible_row", equip_src.contains("row_index < mini(12, rows.size())"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
