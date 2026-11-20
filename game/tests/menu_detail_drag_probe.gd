extends Node
## 物品/装备页「按住右键显示说明 + 上下滑动切换项 + 松手消失」。
##
## 原版交互（用户实测）：
##   在列表区域**按住右键** → 显示该行物品/装备的说明框；
##   保持按住并**上下滑动** → 切到指针所在行，说明框同步换内容；
##   松开右键 → 说明框消失。
##
## 旧实现只在右键**按下**那一刻取一次行，拖动时说明框不跟随，
## 只做了三分之一的交互。
##
## 说明：GameMenu 是 Control 派生的场景脚本，在裸 Node 探针里实例化会卡在
## 依赖的 autoload 初始化上，所以这里做**结构化断言**（读源码 + 校验几何常量），
## 行为验证走游戏内钩子（SANGUO_MENU_DETAIL 系列）。
## 断言不是"看起来像"，而是钉住每个分支的存在与顺序。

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

	# ---- 1. 拖动状态与三个动作 ----
	_check("has_drag_state", src.contains("var _detail_dragging"))
	_check("press_sets_dragging",
		src.contains("_detail_dragging = _detail_item >= 0"))
	_check("release_clears_dragging",
		src.contains("_detail_dragging = false"))
	_check("press_still_sets_detail",
		src.contains("_detail_item = _row_item(row) if row >= 0 else -1"))

	# ---- 2. 拖动分支必须挂在 MouseMotion 且限定物品/装备页 ----
	_check("motion_checks_dragging",
		src.contains("if _detail_dragging and (_page == 2 or _page == 3):"))
	_check("motion_recomputes_row", src.contains("var drag_row := _row_at"))
	_check("motion_updates_detail", src.contains("_detail_item = drag_item"))
	_check("motion_refreshes", src.contains("_refresh_pages()"))
	# 拖动期间提前 return，避免和 _hover/_update_hover 抢同一帧。
	# 判据：在拖动分支的代码块内出现 return（取拖动分支起点之后的片段来看）。
	var drag_at := src.find("if _detail_dragging and (_page == 2 or _page == 3):")
	_check("drag_branch_found", drag_at >= 0)
	var drag_block := src.substr(drag_at, 400) if drag_at >= 0 else ""
	_check("motion_returns_early", drag_block.contains("return"))
	_check("motion_skips_hover_in_drag",
		drag_block.find("return") < drag_block.find("_update_hover()")
			or not drag_block.contains("_update_hover()"))

	# ---- 3. 滑出列表区保持上一项 ----
	_check("keeps_item_outside", src.contains("if drag_row >= 0:"))

	# ---- 4. 非物品/装备页右键仍是关闭菜单 ----
	_check("other_pages_close", src.contains("else:\n\t\t\t\tclose()"))

	# ---- 5. 几何常量与 _row_at 的分支一致 ----
	# 物品页 row = (y-103)/31；装备页 row = (y-83)/31
	_check("item_row_geometry", src.contains("(pos.y - 103) / 31"))
	_check("equip_row_geometry", src.contains("(pos.y - 83) / 31"))
	_check("item_row_bounds", src.contains("103 + 31 * 10"))
	_check("equip_row_bounds", src.contains("83 + 31 * 12"))

	# ---- 6. 说明框资源与尺寸（原版 Mu 158、372x113、行高 16）----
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

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
