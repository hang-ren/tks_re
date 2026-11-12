extends "res://features/ui/minigames/MinigameBoard.gd"
## 八阵图，原版八阵目标数与40格随机池。
## 上半八角盘画布10..338/20..299；下半40格数字池按10×4铺在301..468。

const T2_TARGETS := [64, 37, 26, 28, 7, 39, 55, 52]

var _t2_pool: Array = []
var _t2_used: Array = []
var _t2_slots: Array = []
var _t2_grid: GridContainer
var _t2_selected := -1
var _t2_placed := 0

func initialize() -> void:
	title_text = "八 阵 图"
	hint_text = "先点下方数字，再点上方对应阵位。八阵归位即可破阵。"
	_t2_pool = T2_TARGETS.duplicate()
	var decoys: Array = []
	while decoys.size() < 32:
		var value := randi_range(1, 64)
		if not T2_TARGETS.has(value) and not decoys.has(value):
			decoys.append(value)
	_t2_pool.append_array(decoys)
	_t2_pool.shuffle()
	_t2_used = []
	for i in _t2_pool.size():
		_t2_used.append(false)

	for i in 8:
		var slot := get_node("T2Slots%d" % i) as Button
		slot.text = str(T2_TARGETS[i])
		slot.pressed.connect(_t2_slot_click.bind(i))
		_t2_slots.append(slot)
	_t2_grid = get_node("PoolGrid") as GridContainer
	for i in 40:
		var button := _t2_grid.get_child(i) as Button
		button.text = str(_t2_pool[i])
		button.pressed.connect(_t2_pool_click.bind(i))

func _t2_pool_click(index: int) -> void:
	if _failed or bool(_t2_used[index]):
		return
	_t2_selected = index
	status_text = "已选「%d」，请点击上方阵位。" % int(_t2_pool[index])
	for i in 40:
		var button: Button = _t2_grid.get_child(i)
		button.modulate = Color(1.25, 1.15, 0.75) if i == index else Color(1, 1, 1)

func _t2_slot_click(slot_index: int) -> void:
	if _failed or _t2_selected < 0:
		status_text = "请先在下方选择一个数字。"
		return
	if _t2_used[_t2_selected]:
		return
	var value := int(_t2_pool[_t2_selected])
	if value != int(T2_TARGETS[slot_index]):
		status_text = "阵位「%d」与此数不合。" % int(T2_TARGETS[slot_index])
		return
	_t2_used[_t2_selected] = true
	var pool_button: Button = _t2_grid.get_child(_t2_selected)
	pool_button.text = ""
	pool_button.disabled = true
	pool_button.modulate = Color(1, 1, 1)
	var slot_button: Button = _t2_slots[slot_index]
	slot_button.text = "%d ✓" % int(T2_TARGETS[slot_index])
	slot_button.disabled = true
	_t2_selected = -1
	_t2_placed += 1
	status_text = "已归位 %d / 8" % _t2_placed
	if _t2_placed >= 8:
		succeed(1)
