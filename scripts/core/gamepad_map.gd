class_name GamepadMap
extends RefCounted
## 统一手柄物理按键语义。
## 标准 XInput 布局：A=南、B=东、X=西、Y=北。
## Nintendo Switch Pro 在 SDL/Godot 下按"物理位置"映射：物理 A 在东(button 1)、物理 B 在南(button 0)、
## 物理 X 在北(button 3)、物理 Y 在西(button 2)，因此逻辑 A/B、X/Y 需要交换。
## 检测基于 `Input.get_joy_name` / `Input.get_joy_info`，并提供 override 供测试。

const FACE_ACTIONS: Array = ["a", "b", "x", "y"]


static func is_nintendo(device: int) -> bool:
	if device < 0:
		return false
	# 未连接的手柄查询 get_joy_info 会触发引擎 ERROR，先过滤
	if not Input.get_connected_joypads().has(device):
		return false
	var info: Dictionary = Input.get_joy_info(device)
	# Nintendo 官方 Vendor ID = 0x057E（Switch Pro / Joy-Con 等）
	if info.has("vendor_id") and int(info["vendor_id"]) == 0x057E:
		return true
	var parts: Array = []
	parts.append(Input.get_joy_name(device))
	for key in ["name", "raw_name"]:
		if info.has(key):
			parts.append(String(info[key]))
	var text := " ".join(parts).to_lower()
	return text.contains("switch") or text.contains("nintendo") or text.contains("joy-con") or text.contains("pro controller")


## 逻辑动作 → Godot 原始 JOY_BUTTON_*。
## nintendo_override: null = 自动检测；true/false 强制（供测试/手动设置）。
static func button(device: int, action: String, nintendo_override: Variant = null) -> int:
	var nintendo := is_nintendo(device) if nintendo_override == null else bool(nintendo_override)
	match action:
		"a":
			return JOY_BUTTON_B if nintendo else JOY_BUTTON_A
		"b":
			return JOY_BUTTON_A if nintendo else JOY_BUTTON_B
		"x":
			return JOY_BUTTON_Y if nintendo else JOY_BUTTON_X
		"y":
			return JOY_BUTTON_X if nintendo else JOY_BUTTON_Y
		"start":
			return JOY_BUTTON_START
		"back":
			return JOY_BUTTON_BACK
	return -1


## 原始按键 → 逻辑动作（用于事件驱动的菜单确认/返回）。
static func logical_of(device: int, raw_button: int, nintendo_override: Variant = null) -> String:
	for action in FACE_ACTIONS:
		if button(device, action, nintendo_override) == raw_button:
			return String(action)
	if raw_button == JOY_BUTTON_START:
		return "start"
	if raw_button == JOY_BUTTON_BACK:
		return "back"
	return ""
