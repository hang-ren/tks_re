class_name GamepadControls
extends Node
## 手柄输入桥。
##
## 原版只有键鼠；重制版的地图移动、对话、菜单、商店和战斗已经各自建立在
## 键盘事件或 InputMap 动作之上。这里把手柄统一翻译成同一套输入：
##   · 左摇杆 / 十字键 → 方向键（带按住重复），地图移动则直接走 move_* 动作；
##   · A / B / X / Y / Start / Back / LB / RB → 原版键位；
##   · 小游戏是纯鼠标界面，启用手柄摇杆控制的虚拟指针（复用 Cur.JVG 光标）。
## 这样各界面无需理解手柄，键鼠手感也保持原样。

const STICK_DEADZONE := 0.42
const NAV_REPEAT_DELAY := 0.38
const NAV_REPEAT_INTERVAL := 0.09
const POINTER_SPEED := 260.0
const POINTER_DEADZONE := 0.35
## 合成键盘事件带此标记，供只接受手柄、但不改写原键盘语义的页面识别。
const GAMEPAD_EVENT_META := &"from_gamepad"

## 手柄按键 → 键盘按键。十字键不在这里，由 _process 的方向重复统一处理；
## 左右扳机在 _update_triggers 中映射为商店数量快捷键 [ / ]。
const BUTTON_KEYS := {
	JOY_BUTTON_A: KEY_ENTER,
	JOY_BUTTON_B: KEY_ESCAPE,
	JOY_BUTTON_X: KEY_BACKSPACE,
	JOY_BUTTON_Y: KEY_QUOTELEFT,
	JOY_BUTTON_BACK: KEY_ESCAPE,
	JOY_BUTTON_START: KEY_TAB,
	JOY_BUTTON_LEFT_SHOULDER: KEY_PAGEUP,
	JOY_BUTTON_RIGHT_SHOULDER: KEY_PAGEDOWN,
	JOY_BUTTON_RIGHT_STICK: KEY_SEMICOLON,
}

var _main: Node
var _device := 0
var _nav_dir := Vector2i.ZERO
var _nav_held := 0.0
var _nav_repeat_accum := 0.0
var _pointer_mode := false
var _pointer_pos := Vector2(320, 240)
var _pointer_cursor_was_active := false
var _last_input_pad := false
var _pushing_pointer := false
var _trigger_left := false
var _trigger_right := false

func configure(main: Node) -> void:
	_main = main

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)

func is_pointer_mode() -> bool:
	return _pointer_mode

func pointer_position() -> Vector2:
	return _pointer_pos

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		_last_input_pad = true
		if event.device >= 0:
			_device = event.device
		if _minigame_visible() and not _pointer_mode:
			_enter_pointer_mode()
		if _pointer_mode:
			if event.pressed:
				_handle_pointer_button(event.button_index)
		elif event.pressed:
			if _dpad_direction(event.button_index) != Vector2i.ZERO:
				# 十字键快速点按可能落在两帧之间，按下当帧先发一次，
				# _process 只负责按住后的重复。
				var direction := _read_nav_direction()
				if direction == Vector2i.ZERO:
					direction = _dpad_direction(event.button_index)
				if direction != Vector2i.ZERO:
					_nav_dir = direction
					_nav_held = 0.0
					_nav_repeat_accum = 0.0
					_pulse_nav(direction)
			var key := int(BUTTON_KEYS.get(event.button_index, KEY_NONE))
			if key != KEY_NONE:
				_pulse_key(key)
		# 手柄事件由桥统一消费，避免默认 ui_* 手柄绑定再导航一次。
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion:
		_last_input_pad = true
		if event.device >= 0:
			_device = event.device
		if _minigame_visible() and not _pointer_mode:
			_enter_pointer_mode()
		# 输入状态在事件进入 Input 时已经更新，地图的 Input.get_vector 不受影响；
		# 这里只阻止 GUI 对摇杆的默认方向导航。
		if not _pointer_mode:
			var direction := _read_nav_direction()
			if direction == Vector2i.ZERO and absf(event.axis_value) >= STICK_DEADZONE:
				if event.axis == JOY_AXIS_LEFT_X:
					direction = Vector2i(1 if event.axis_value > 0.0 else -1, 0)
				elif event.axis == JOY_AXIS_LEFT_Y:
					direction = Vector2i(0, 1 if event.axis_value > 0.0 else -1)
			if direction != Vector2i.ZERO and direction != _nav_dir:
				_nav_dir = direction
				_nav_held = 0.0
				_nav_repeat_accum = 0.0
				_pulse_nav(direction)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouse or event is InputEventScreenTouch \
			or event is InputEventScreenDrag:
		if not _pushing_pointer:
			_last_input_pad = false

func _process(delta: float) -> void:
	_update_triggers()
	_update_pointer_mode()
	if _pointer_mode:
		_reset_nav()
		_update_pointer(delta)
		return
	_update_nav(delta)

func _update_triggers() -> void:
	var left := Input.get_joy_axis(_device, JOY_AXIS_TRIGGER_LEFT)
	var right := Input.get_joy_axis(_device, JOY_AXIS_TRIGGER_RIGHT)
	if left > 0.6 and not _trigger_left:
		_trigger_left = true
		_pulse_key(KEY_BRACKETLEFT)
	elif left < 0.35:
		_trigger_left = false
	if right > 0.6 and not _trigger_right:
		_trigger_right = true
		_pulse_key(KEY_BRACKETRIGHT)
	elif right < 0.35:
		_trigger_right = false

func _pulse_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		event.set_meta(GAMEPAD_EVENT_META, true)
		get_viewport().push_input(event, true)

func _pulse_nav(direction: Vector2i) -> void:
	if direction.x < 0:
		_pulse_key(KEY_LEFT)
	elif direction.x > 0:
		_pulse_key(KEY_RIGHT)
	elif direction.y < 0:
		_pulse_key(KEY_UP)
	elif direction.y > 0:
		_pulse_key(KEY_DOWN)

func _dpad_direction(button: JoyButton) -> Vector2i:
	match button:
		JOY_BUTTON_DPAD_LEFT: return Vector2i.LEFT
		JOY_BUTTON_DPAD_RIGHT: return Vector2i.RIGHT
		JOY_BUTTON_DPAD_UP: return Vector2i.UP
		JOY_BUTTON_DPAD_DOWN: return Vector2i.DOWN
	return Vector2i.ZERO

func _reset_nav() -> void:
	_nav_dir = Vector2i.ZERO
	_nav_held = 0.0
	_nav_repeat_accum = 0.0

func _update_nav(delta: float) -> void:
	var direction := _read_nav_direction()
	if direction == Vector2i.ZERO:
		_reset_nav()
		return
	if direction != _nav_dir:
		_nav_dir = direction
		_nav_held = 0.0
		_nav_repeat_accum = 0.0
		_pulse_nav(direction)
		return
	_nav_held += delta
	if _nav_held < NAV_REPEAT_DELAY:
		return
	_nav_repeat_accum += delta
	while _nav_repeat_accum >= NAV_REPEAT_INTERVAL:
		_nav_repeat_accum -= NAV_REPEAT_INTERVAL
		_pulse_nav(direction)

func _read_nav_direction() -> Vector2i:
	var x := 0
	var y := 0
	if Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_LEFT):
		x -= 1
	if Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_RIGHT):
		x += 1
	if Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_UP):
		y -= 1
	if Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_DOWN):
		y += 1
	if x != 0 or y != 0:
		# 十字键斜向时只取主轴，和菜单逐项移动的手感一致。
		return Vector2i(x if absi(x) >= absi(y) else 0, y if absi(y) > absi(x) else 0)
	var stick := Vector2(
		Input.get_joy_axis(_device, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(_device, JOY_AXIS_LEFT_Y))
	if stick.length() < STICK_DEADZONE:
		return Vector2i.ZERO
	if absf(stick.x) >= absf(stick.y):
		return Vector2i(1 if stick.x > 0.0 else -1, 0)
	return Vector2i(0, 1 if stick.y > 0.0 else -1)

func _update_pointer_mode() -> void:
	if _main == null or not is_instance_valid(_main):
		return
	var want_pointer := _minigame_visible() and _last_input_pad
	if want_pointer == _pointer_mode:
		if _pointer_mode:
			_apply_pointer()
		return
	if want_pointer:
		_enter_pointer_mode()
	else:
		_leave_pointer_mode()

func _minigame_visible() -> bool:
	return _main != null and is_instance_valid(_main) \
		and _main.minigame_ui != null and _main.minigame_ui.visible

func _enter_pointer_mode() -> void:
	if _pointer_mode:
		return
	_pointer_mode = true
	var cursor = _main.game_cursor
	if cursor == null:
		return
	_pointer_cursor_was_active = cursor.active
	cursor.set_active(true)
	var size := get_viewport().get_visible_rect().size
	_pointer_pos = size * 0.5
	_pointer_pos.x = clampf(_pointer_pos.x, 0.0, maxf(0.0, size.x - 1.0))
	_pointer_pos.y = clampf(_pointer_pos.y, 0.0, maxf(0.0, size.y - 1.0))
	cursor.set_override_screen(_pointer_pos)

func _leave_pointer_mode() -> void:
	if not _pointer_mode:
		return
	_pointer_mode = false
	var cursor = _main.game_cursor
	if cursor != null:
		cursor.clear_override_screen()
		cursor.set_active(_pointer_cursor_was_active)

func _apply_pointer() -> void:
	if _main == null or not is_instance_valid(_main):
		return
	var cursor = _main.game_cursor
	if cursor != null:
		cursor.set_override_screen(_pointer_pos)

func _update_pointer(delta: float) -> void:
	var stick := Vector2(
		Input.get_joy_axis(_device, JOY_AXIS_LEFT_X) + Input.get_joy_axis(_device, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(_device, JOY_AXIS_LEFT_Y) + Input.get_joy_axis(_device, JOY_AXIS_RIGHT_Y))
	if stick.length() > 1.0:
		stick = stick.normalized()
	var dpad := Vector2.ZERO
	if Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_LEFT):
		dpad.x -= 1.0
	if Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_RIGHT):
		dpad.x += 1.0
	if Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_UP):
		dpad.y -= 1.0
	if Input.is_joy_button_pressed(_device, JOY_BUTTON_DPAD_DOWN):
		dpad.y += 1.0
	var motion := stick if stick.length() >= POINTER_DEADZONE else dpad
	if motion != Vector2.ZERO:
		var step := motion * POINTER_SPEED * delta
		_pointer_pos += step
		var size := get_viewport().get_visible_rect().size
		_pointer_pos.x = clampf(_pointer_pos.x, 0.0, maxf(0.0, size.x - 1.0))
		_pointer_pos.y = clampf(_pointer_pos.y, 0.0, maxf(0.0, size.y - 1.0))
		_apply_pointer()
		_pushing_pointer = true
		_push_pointer_motion(step)
		_pushing_pointer = false

func _handle_pointer_button(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_A:
			_pointer_mouse_button(MOUSE_BUTTON_LEFT)
		JOY_BUTTON_B:
			_pointer_mouse_button(MOUSE_BUTTON_RIGHT)
		JOY_BUTTON_LEFT_SHOULDER:
			_pointer_mouse_button(MOUSE_BUTTON_WHEEL_UP)
		JOY_BUTTON_RIGHT_SHOULDER:
			_pointer_mouse_button(MOUSE_BUTTON_WHEEL_DOWN)
		JOY_BUTTON_BACK:
			_pulse_key(KEY_ESCAPE)

func _pointer_mouse_button(button: MouseButton) -> void:
	_pushing_pointer = true
	_push_pointer_motion(Vector2.ZERO)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.device = -1
		event.position = _pointer_pos
		event.global_position = _pointer_pos
		event.button_index = button
		event.pressed = pressed
		event.button_mask = 0
		if pressed and button == MOUSE_BUTTON_LEFT:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
		elif pressed and button == MOUSE_BUTTON_RIGHT:
			event.button_mask = MOUSE_BUTTON_MASK_RIGHT
		get_viewport().push_input(event, true)
	_pushing_pointer = false

func _push_pointer_motion(relative: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.device = -1
	motion.position = _pointer_pos
	motion.global_position = _pointer_pos
	motion.relative = relative
	get_viewport().push_input(motion, true)
