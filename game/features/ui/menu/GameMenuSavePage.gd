class_name GameMenuSavePage
extends GameMenuPage
## 存档/读档页：sub_41AB94 渲染 + sub_41B08C hover 高亮 + sub_41DC5C 命中检测 +
## sub_41CE10 交互（case 1/7）。绘制与点击共用下面同一份矩形常量，
## 避免"画在这里、点在那里"。

## 每页 3 行、行高 150（sub_41AB94 的行背景 273 按 150 递增）。
const ROW_H := 150
## sub_41DC5C：Y∈[150*row+127, 150*row+155]；
## X∈[452,515] = 存档/读档按钮，X∈[519,583] = 取消按钮，
## 516..518 是原版就不触发的间隙（1:1 保留）。
const ACTION_RECT := Rect2(452, 127, 64, 28)
const CANCEL_RECT := Rect2(519, 127, 65, 28)
## sub_41B08C L16/L18：帧 86、alpha 10，分别画在 (451, yb+128) / (519, yb+128)。
const HIGHLIGHT_FRAME := 86
const HIGHLIGHT_ALPHA := 10
## sub_41B08C L21/L22 绘制帧 21/22；sub_41CE10 命中 X∈[613,632]、
## 上箭头 Y∈[191,216]、下箭头 Y∈[242,266]。
const ARROW_UP_RECT := Rect2(613, 191, 20, 26)
const ARROW_DOWN_RECT := Rect2(613, 242, 20, 25)

## 把单行矩形平移到第 row 行（row=0..2）。
static func row_rect(source: Rect2, row: int) -> Rect2:
	return Rect2(source.position + Vector2(0, ROW_H * row), source.size)

static func action_rect(row: int) -> Rect2:
	return row_rect(ACTION_RECT, row)

static func cancel_rect(row: int) -> Rect2:
	return row_rect(CANCEL_RECT, row)

## 命中结果 {"kind": action|cancel|up|down, "row": 行号}；未命中返回空字典。
## 每页只有 3 行，第 4 行以后不再有按钮，所以 row 必须限制在 0..2。
static func hit_test(pos: Vector2) -> Dictionary:
	if ARROW_UP_RECT.has_point(pos):
		return {"kind": "up", "row": -1}
	if ARROW_DOWN_RECT.has_point(pos):
		return {"kind": "down", "row": -1}
	for row in 3:
		if action_rect(row).has_point(pos):
			return {"kind": "action", "row": row}
		if cancel_rect(row).has_point(pos):
			return {"kind": "cancel", "row": row}
	return {}

func _draw() -> void:
	if _state == null:
		return
	if _sprites != null and _sprites.handpainted != null:
		_draw_save_page_handpainted()
	else:
		_draw_save_page()

func _draw_save_page() -> void:
	if _sprites.save_background != null:
		self.draw_texture_rect(_sprites.save_background, Rect2(0, 0, 640, 480), false)
	_text("第%d页 共3页" % (_state.save_page + 1), 450, 10, 16)
	for row in 3:
		var slot := 3 * _state.save_page + row + 1
		var y := ROW_H * row
		_blit(273, 9, y + 40, 10.0 / 32.0)
		if GameState.has_save(slot):
			var summary := GameState.save_summary(slot)
			var data := _save_index(slot)
			var party: Array = data.get("party", [])
			for v in mini(6, party.size()):
				var member_id := int(party[v])
				if member_id < 0:
					break
				var frame := _portrait_frame(member_id)
				if frame >= 0:
					_portrait_blit_inline(frame, 71 * v + 16, y + 46)
				var levels: Array = data.get("levels", [])
				var level := int(levels[v]) if v < levels.size() else 1
				_text("Lv%2d" % level, 71 * v + 16, y + 110, 20)
			var stamp := int(data.get("time", 0))
			var datetime := Time.get_datetime_dict_from_unix_time(stamp)
			_text("%02d年%02d月%02d日" % [datetime.get("year", 0) % 100, datetime.get("month", 1), datetime.get("day", 1)], 450, y + 50, 16)
			_text("%02d:%02d:%02d" % [datetime.get("hour", 0), datetime.get("minute", 0), datetime.get("second", 0)], 450, y + 80, 16)
			_blit(206, 300, y + 125)
			_text(str(int(data.get("gold", 0))), 390, y + 135, 16)
			_text(String(summary.get("scene", "")), 20, y + 135, 16)
		else:
			_text("0", 390, y + 135, 16)
		# 原版按钮选中态是 Mu 帧 86 的半透明块，不是自绘矩形（sub_41B08C）。
		if action_rect(row).has_point(_state.hover):
			_panel(HIGHLIGHT_FRAME, 451, y + 128, HIGHLIGHT_ALPHA)
		elif cancel_rect(row).has_point(_state.hover):
			_panel(HIGHLIGHT_FRAME, 519, y + 128, HIGHLIGHT_ALPHA)
		_text("存档" if _state.save_mode == 2 else "读档", 460, y + 130, 16)
		_text("取消", 528, y + 130, 16)
	_blit(21, 613, 190)
	_blit(22, 613, 240)

func _draw_save_page_handpainted() -> void:
	_portrait_begin()
	_paint_nine("menu_sheet", Rect2(0, 0, 640, 480), 54)
	_paint_text("存 档" if _state.save_mode == 2 else "读 档",
		Vector2(30, 34), 20, HandpaintedUI.INK, "title", true)
	_paint_text("第%d页 共3页" % (_state.save_page + 1),
		Vector2(520, 34), 10, HandpaintedUI.INK_SOFT, "body")
	for row in 3:
		var slot := 3 * _state.save_page + row + 1
		var top := 52.0 + 150.0 * row
		_paint_card(Rect2(24, top, 592, 126))
		_paint_text("第%d格" % slot, Vector2(40, top + 23), 10,
			HandpaintedUI.INK_SOFT, "body")
		if GameState.has_save(slot):
			var data := _save_index(slot)
			var summary := GameState.save_summary(slot)
			var party: Array = data.get("party", [])
			var levels: Array = data.get("levels", [])
			for v in mini(6, party.size()):
				var member_id := int(party[v])
				if member_id < 0:
					break
				_paint_portrait(_portrait_frame(member_id),
					Rect2(54 + 70 * v, top + 38, 52, 52))
				var level := int(levels[v]) if v < levels.size() else 1
				_paint_text("Lv%d" % level,
					Vector2(54 + 70 * v, top + 104), 10,
					HandpaintedUI.INK_SOFT, "number")
			var stamp := int(data.get("time", 0))
			var datetime := Time.get_datetime_dict_from_unix_time(stamp)
			_paint_text("%02d年%02d月%02d日" % [
				datetime.get("year", 0) % 100,
				datetime.get("month", 1), datetime.get("day", 1)],
				Vector2(430, top + 40), 10, HandpaintedUI.INK_SOFT, "body")
			_paint_text("%02d:%02d:%02d" % [
				datetime.get("hour", 0), datetime.get("minute", 0),
				datetime.get("second", 0)],
				Vector2(430, top + 58), 10, HandpaintedUI.INK_SOFT, "number")
			_paint_text("银两 %d" % int(data.get("gold", 0)),
				Vector2(390, top + 82), 10, HandpaintedUI.CINNABAR, "number")
			_paint_text(String(summary.get("scene", "")),
				Vector2(54, top + 125), 10, HandpaintedUI.INK_SOFT, "body")
		else:
			_paint_text("尚无记录", Vector2(54, top + 78), 13,
				Color("#A58C70"), "title")

		var action_active := action_rect(row).has_point(_state.hover)
		var cancel_active := cancel_rect(row).has_point(_state.hover)
		_paint_paper_button(action_rect(row),
			"存档" if _state.save_mode == 2 else "读档",
			action_active, 10)
		_paint_paper_button(cancel_rect(row), "取消", cancel_active, 10)

	_paint_asset("shop_button_light", Rect2(608, 188, 24, 28))
	_paint_asset("shop_button_light", Rect2(608, 239, 24, 28))
	_paint_arrow(Vector2(620, 202), -1, _state.save_page > 0)
	_paint_arrow(Vector2(620, 253), 1, _state.save_page < 2)
