extends "res://features/ui/minigames/MinigameBoard.gd"
## 十八啦，原版四骰与0/500/1000押注档。
## 原版 sub_429C20 注码0/500/1000；sub_42A5B0 骰面=MG_eighteen块1的48×53帧。

var _t3_player_funds := 3000
var _t3_dealer_funds := 3000
var _t3_bet := 500
var _t3_bet_buttons: Array = []

# The dice table is a fixed scene. Keep its stable controls as typed scene
# references so the board controller does not repeatedly resolve string paths.
@onready var _dealer_row: HBoxContainer = $DealerRow
@onready var _player_row: HBoxContainer = $PlayerRow
@onready var _dealer_total: Label = $DealerTotal
@onready var _player_total: Label = $PlayerTotal
@onready var _funds_label: Label = $Funds
@onready var _t3_roll_button: Button = $RollButton
@onready var _bet_button_0: Button = $T3BetButtons0
@onready var _bet_button_1: Button = $T3BetButtons1
@onready var _bet_button_2: Button = $T3BetButtons2

func initialize() -> void:
	title_text = "十 八 啦"
	hint_text = "四骰比点，大者胜。庄家与你各持 3000 文，输光为止。"
	_set_dice(_dealer_row, [1, 1, 1, 1])
	_set_dice(_player_row, [1, 1, 1, 1])
	_t3_bet_buttons = [_bet_button_0, _bet_button_1, _bet_button_2]
	for i in 3:
		var button: Button = _t3_bet_buttons[i]
		button.pressed.connect(_t3_select_bet.bind([0, 500, 1000][i]))
	_t3_roll_button.pressed.connect(_t3_roll_selected)
	_refresh_t3_funds()
	_t3_select_bet(500)

func _t3_select_bet(amount: int) -> void:
	if _failed:
		return
	_t3_bet = amount
	for i in 3:
		var chosen: bool = int([0, 500, 1000][i]) == amount
		_t3_bet_buttons[i].add_theme_stylebox_override("normal", _plate_style(0.16) if chosen else _plate_style(0.0))

func _t3_roll_selected() -> void:
	_t3_roll(_t3_bet)

func _t3_roll(bet: int) -> void:
	if _failed:
		return
	if bet > _t3_player_funds:
		status_text = "银钱不足。"
		return
	for button in _t3_bet_buttons:
		button.disabled = true
	_t3_roll_button.disabled = true
	var dealer: Array = []
	var player: Array = []
	for i in 4:
		dealer.append(randi_range(1, 6))
		player.append(randi_range(1, 6))
	_set_dice(_dealer_row, dealer)
	_set_dice(_player_row, player)
	var dealer_sum := 0
	var player_sum := 0
	for value in dealer:
		dealer_sum += int(value)
	for value in player:
		player_sum += int(value)
	_dealer_total.text = "合计 %d" % dealer_sum
	_player_total.text = "合计 %d" % player_sum
	if player_sum >= dealer_sum:
		_t3_dealer_funds -= bet
		status_text = "你赢了这一局！"
	else:
		_t3_player_funds -= bet
		status_text = "庄家赢了这一局。"
	_refresh_t3_funds()
	await get_tree().create_timer(0.9).timeout
	if _failed:
		return
	if _t3_dealer_funds <= 0:
		_dealer_total.text = "庄家败尽"
		succeed(1)
		return
	if _t3_player_funds < 500:
		_player_total.text = "你已无钱可押"
		await get_tree().create_timer(0.8).timeout
		finish(0)
		return
	if _t3_player_funds < 1000:
		_t3_bet_buttons[2].disabled = true
	# 每局结束重新开放注档，否则首次下注后全部按钮保持禁用、游戏卡死。
	for i in 3:
		var amount: int = [0, 500, 1000][i]
		_t3_bet_buttons[i].disabled = amount > _t3_player_funds
	_t3_roll_button.disabled = false

func _refresh_t3_funds() -> void:
	_funds_label.text = "你的银钱：%d　　庄家银钱：%d" % [_t3_player_funds, _t3_dealer_funds]

func _dice_face(value: int) -> Texture2D:
	return _mg_texture("MG_eighteen", 1, clampi(value, 1, 6) - 1)

func _plate_style(alpha: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 0.94, 0.72, alpha)
	style.border_color = Color(1.0, 0.92, 0.6, alpha * 2.2)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	return style

func _set_dice(row: HBoxContainer, values: Array) -> void:
	for i in mini(4, values.size()):
		var face: TextureRect = row.get_child(i).get_node("Face")
		var tex := _dice_face(int(values[i]))
		if tex != null:
			face.texture = tex
