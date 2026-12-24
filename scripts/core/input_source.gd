class_name PlayerInputSource
extends RefCounted
## 玩家输入源抽象：键鼠 / 手柄，向游戏逻辑提供统一动作语义。
## 键鼠的鼠标点击与滚轮由 GameManager 以事件方式处理，本类负责轮询类输入。
## 未来 AI / 网络玩家可实现同一输入接口（阶段二设计审查要求的扩展接缝）。

const DEADZONE := 0.22

var kind := "keyboard"
var joy_device := -1

var _prev: Dictionary = {}
var _prev_nav_up := false
var _prev_nav_down := false
var _prev_nav_left := false
var _prev_nav_right := false


func setup(p_kind: String, p_joy_device: int) -> void:
	kind = p_kind
	joy_device = p_joy_device


func is_gamepad() -> bool:
	return kind == "gamepad"


func pan_vector() -> Vector2:
	var v := Vector2.ZERO
	if kind == "keyboard":
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			v.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			v.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			v.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			v.y += 1.0
	else:
		v = Vector2(Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_X), Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_Y))
		if v.length() < DEADZONE:
			v = Vector2.ZERO
	return v


## 无人机遥控 / 手柄圆形光标用的方向输入。
func steer_vector() -> Vector2:
	if kind == "gamepad":
		var stick := Vector2(Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_X), Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_Y))
		if stick.length() >= DEADZONE:
			return stick
		var dpad := Vector2.ZERO
		if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_LEFT):
			dpad.x -= 1.0
		if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_RIGHT):
			dpad.x += 1.0
		if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_UP):
			dpad.y -= 1.0
		if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_DOWN):
			dpad.y += 1.0
		return dpad
	return pan_vector()


func cursor_vector() -> Vector2:
	if kind != "gamepad":
		return Vector2.ZERO
	var v := Vector2(Input.get_joy_axis(joy_device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(joy_device, JOY_AXIS_RIGHT_Y))
	if v.length() < DEADZONE:
		return Vector2.ZERO
	return v


func zoom_delta(delta: float) -> float:
	if kind != "gamepad":
		return 0.0
	if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_UP):
		return -0.9 * delta
	if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_DOWN):
		return 0.9 * delta
	return 0.0


func nav_vector() -> Vector2i:
	var up := false
	var down := false
	if kind == "keyboard":
		up = Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
		down = Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	else:
		up = Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_UP) or Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_Y) < -0.55
		down = Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_DOWN) or Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_Y) > 0.55
	var result := Vector2i.ZERO
	if up and not _prev_nav_up:
		result.y -= 1
	if down and not _prev_nav_down:
		result.y += 1
	_prev_nav_up = up
	_prev_nav_down = down
	return result


## 面板内水平导航（弩炮瞄准面板调整水平角；菜单/面板左右调整）
func nav_horizontal() -> int:
	var left := false
	var right := false
	if kind == "keyboard":
		left = Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
		right = Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	else:
		left = Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_LEFT) or Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_X) < -0.55
		right = Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_RIGHT) or Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_X) > 0.55
	var result := 0
	if left and not _prev_nav_left:
		result -= 1
	if right and not _prev_nav_right:
		result += 1
	_prev_nav_left = left
	_prev_nav_right = right
	return result


## 手动远控加速键：键盘 Shift（左右均可）/ 手柄右扳机（RT / Switch Pro 的 ZR）按住即加速。
## 只有远控飞控会读取它（自动/编程飞控飞行速度不变）。
func boost_held() -> bool:
	if kind == "keyboard":
		return Input.is_key_pressed(KEY_SHIFT)
	return Input.get_joy_axis(joy_device, JOY_AXIS_TRIGGER_RIGHT) > 0.4


## 九阶段：弩炮瞄准长按输入（持续按住状态，非边沿）。返回 (水平, 垂直)：左/上 = -1，右/下 = +1。
func aim_hold_vector() -> Vector2i:
	return nav_hold_vector()


## 十一阶段：面板长按导航输入（持续按住状态，非边沿）。返回 (水平, 垂直)：左/上 = -1，右/下 = +1。
## 键盘：W/S/↑/↓（垂直）与 A/D/←/→（水平）；手柄：十字键或左摇杆。
func nav_hold_vector() -> Vector2i:
	var side := 0
	var vert := 0
	if kind == "keyboard":
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			side -= 1
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			side += 1
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			vert -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			vert += 1
	else:
		var ax := Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_X)
		var ay := Input.get_joy_axis(joy_device, JOY_AXIS_LEFT_Y)
		if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_LEFT) or ax < -0.55:
			side -= 1
		if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_RIGHT) or ax > 0.55:
			side += 1
		if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_UP) or ay < -0.55:
			vert -= 1
		if Input.is_joy_button_pressed(joy_device, JOY_BUTTON_DPAD_DOWN) or ay > 0.55:
			vert += 1
	return Vector2i(side, vert)


## 十二阶段：持续按住状态（供弩炮长按快速发射计时；与 just() 的边沿检测区分）。
func is_down(action: String) -> bool:
	return _action_down(action)


func just(action: String) -> bool:
	var down := _action_down(action)
	var prev := bool(_prev.get(action, false))
	_prev[action] = down
	return down and not prev


func _action_down(action: String) -> bool:
	if kind == "keyboard":
		match action:
			"build":
				return Input.is_key_pressed(KEY_Q)
			"fire":
				return Input.is_key_pressed(KEY_F)
			"cycle":
				return Input.is_key_pressed(KEY_E)
			"panel_research":
				return Input.is_key_pressed(KEY_R)
			"panel_ops":
				return Input.is_key_pressed(KEY_T)
			"panel_resources":
				return Input.is_key_pressed(KEY_TAB)
			"gather_wood":
				return Input.is_key_pressed(KEY_1)
			"gather_iron":
				return Input.is_key_pressed(KEY_2)
			"gather_copper":
				return Input.is_key_pressed(KEY_3)
			"confirm":
				return Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER) or Input.is_key_pressed(KEY_SPACE)
			"close":
				return Input.is_key_pressed(KEY_BACKSPACE)
		return false
	match action:
		"gather", "confirm":
			return Input.is_joy_button_pressed(joy_device, GamepadMap.button(joy_device, "a"))
		"close":
			return Input.is_joy_button_pressed(joy_device, GamepadMap.button(joy_device, "b"))
		"fire":
			return Input.is_joy_button_pressed(joy_device, GamepadMap.button(joy_device, "x"))
		"cycle":
			return Input.is_joy_button_pressed(joy_device, GamepadMap.button(joy_device, "y"))
		"panel_research":
			return Input.is_joy_button_pressed(joy_device, JOY_BUTTON_LEFT_SHOULDER)
		"panel_ops":
			return Input.is_joy_button_pressed(joy_device, JOY_BUTTON_RIGHT_SHOULDER)
		"panel_resources":
			return Input.is_joy_button_pressed(joy_device, JOY_BUTTON_BACK)
		"menu":
			return Input.is_joy_button_pressed(joy_device, JOY_BUTTON_START)
	return false
