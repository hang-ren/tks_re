extends Node
## 物品/装备页「右键说明」的显示时机回归。
##
## 原版语义（用户验收 + 录像复核）：
##   在列表行上**点一下右键** → 显示该行物品/装备的说明框并**常驻**；
##   按住右键不放**上下滑动** → 说明框跟随指针所在行；
##   松开右键 → 只结束"拖动跟随"，说明框**不消失**；
##   清除时机：下一次左键点击 / 切页 / 关闭菜单 / 在同一行再次右键。
##
## 被修复的缺陷：旧实现是"右键按下显示、松开立即清空"。桌面鼠标的一次右键
## press+release 落在同一帧附近，说明框只存活一帧，玩家观感就是"右键没有描述"。
## 所以这里钉住的新断言是 **release 不得清空 _detail_item**，而不是旧的
## "release_clears"——为了过旧断言而保留错误行为是明确不允许的。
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

	# ---- 1. 右键按下：设置说明项并进入拖动跟踪 ----
	_check("has_drag_state", src.contains("var _detail_dragging"))
	_check("press_sets_detail", src.contains("_detail_item = row_item"))
	_check("press_sets_dragging", src.contains("_detail_dragging = row_item >= 0"))

	# ---- 2. 松开右键：只停拖动跟踪，**不**清空说明项（本次修复的核心）----
	var release_at := src.find("MOUSE_BUTTON_RIGHT and not mouse.pressed")
	_check("release_branch_found", release_at >= 0)
	# 只取该分支本身：到下一个顶层 func 之前（避免把 _clear_detail 的代码算进来）。
	var release_end := src.find("\nfunc ", release_at) if release_at >= 0 else -1
	var release_block := src.substr(release_at, release_end - release_at) \
		if release_at >= 0 and release_end > release_at else ""
	_check("release_stops_dragging", release_block.contains("_detail_dragging = false"))
	# 松开右键只在"重复点同一行且没拖动"时才收起；其余情况必须保持说明框。
	var repeat_at := release_block.find("if _detail_repeat_press:")
	_check("release_has_repeat_guard", repeat_at >= 0)
	_check("release_keeps_detail",
		repeat_at >= 0 and release_block.find("_detail_item = -1") > repeat_at)

	# ---- 3. 清除时机：左键 / 同一行再次右键（松手且未拖动）/ 关闭菜单 ----
	_check("left_click_clears_detail",
		src.contains("_detail_item = -1\n\t\t\t_on_click(mouse.position)"))
	_check("has_repeat_press_flag", src.contains("var _detail_repeat_press"))
	_check("press_marks_repeat",
		src.contains("_detail_repeat_press = row_item >= 0 and row_item == _detail_item"))
	_check("drag_clears_repeat_mark",
		src.contains("_detail_repeat_press = false"))
	_check("release_hides_only_repeat", release_block.contains("if _detail_repeat_press:"))
	_check("has_clear_detail_helper", src.contains("func _clear_detail() -> void:"))
	# 关闭菜单的分支里清空（hide() 之后那段）
	var close_at := src.find("func close() -> void:")
	var close_block := src.substr(close_at, 900) if close_at >= 0 else ""
	_check("close_clears_detail", close_block.contains("_detail_item = -1"))

	# ---- 4. 拖动分支必须挂在 MouseMotion 且限定物品/装备页 ----
	_check("motion_checks_dragging",
		src.contains("if _detail_dragging and (_page == 2 or _page == 3):"))
	_check("motion_recomputes_row", src.contains("var drag_row := _row_at"))
	_check("motion_updates_detail", src.contains("_detail_item = drag_item"))
	_check("motion_refreshes", src.contains("_refresh_pages()"))
	var drag_at := src.find("if _detail_dragging and (_page == 2 or _page == 3):")
	_check("drag_branch_found", drag_at >= 0)
	var drag_block := src.substr(drag_at, 700) if drag_at >= 0 else ""
	_check("motion_returns_early", drag_block.contains("return"))
	_check("motion_skips_hover_in_drag",
		drag_block.find("return") < drag_block.find("_update_hover()")
			or not drag_block.contains("_update_hover()"))

	# ---- 5. 滑出列表区保持上一项 ----
	_check("keeps_item_outside", src.contains("if drag_row >= 0:"))

	# ---- 6. 非物品/装备页右键仍是关闭菜单 ----
	_check("other_pages_close", src.contains("else:\n\t\t\t\tclose()"))

	# ---- 7. 几何常量与 _row_at 的分支一致 ----
	_check("item_row_geometry", src.contains("(pos.y - 103) / 31"))
	_check("equip_row_geometry", src.contains("(pos.y - 83) / 31"))
	_check("item_row_bounds", src.contains("103 + 31 * 10"))
	_check("equip_row_bounds", src.contains("83 + 31 * 12"))

	# ---- 8. 说明框资源与尺寸（原版 Mu 158、372x113、行高 16）----
	var items_src := FileAccess.get_file_as_string(
		"res://features/ui/menu/GameMenuItemsPage.gd")
	_check("items_use_shared_detail", items_src.contains("_draw_item_description(_state.detail_item"))
	_check("extra_attribute_panel_removed", not items_src.contains("_draw_item_extra"))
	var page_src := FileAccess.get_file_as_string("res://features/ui/menu/GameMenuPage.gd")
	_check("shared_detail_uses_frame_158", page_src.contains("_blit(158, 252"))
	_check("shared_detail_wraps_at_16", page_src.contains("350, 16, MenuFont.palette(16)"))
	var equip_src := FileAccess.get_file_as_string(
		"res://features/ui/menu/GameMenuEquipmentPage.gd")
	_check("equipment_use_shared_detail", equip_src.contains("_draw_item_description(_state.detail_item"))
	_check("equipment_delta_tracks_selected_row", equip_src.contains("var selected_index := _state.equip_row"))
	# 常驻后列表可能被滚走，越界行不得把 Mu 158 面板画到列表外。
	_check("items_guard_visible_row", items_src.contains("row_index < mini(10, rows.size())"))
	_check("equipment_guard_visible_row", equip_src.contains("row_index < mini(12, rows.size())"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
