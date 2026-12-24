class_name GameSettings
extends RefCounted
## 全局设置读写入口（主菜单与对局共用），持久化到 user://settings.cfg。
## 兼容旧配置键：video/fullscreen、audio/volume；十一阶段新增 video/three_player_layout；
## 十二阶段新增 ui/time_display（时间显示位置）与 network/multiplayer、network/port（局域网联机）。

const SETTINGS_PATH := "user://settings.cfg"
const THREE_EQUAL_AREA := "equal_area"
const THREE_EQUAL_SIZE := "equal_size"
const THREE_MODES: Array = [THREE_EQUAL_AREA, THREE_EQUAL_SIZE]
## 时间显示位置：上方正中（默认）或四个角落
const TIME_TOP_CENTER := "top_center"
const TIME_TOP_LEFT := "top_left"
const TIME_TOP_RIGHT := "top_right"
const TIME_BOTTOM_LEFT := "bottom_left"
const TIME_BOTTOM_RIGHT := "bottom_right"
const TIME_DISPLAY_MODES: Array = [TIME_TOP_CENTER, TIME_TOP_LEFT, TIME_TOP_RIGHT, TIME_BOTTOM_LEFT, TIME_BOTTOM_RIGHT]

const DEFAULT_FULLSCREEN := false
const DEFAULT_VOLUME := 0.8
const DEFAULT_THREE_LAYOUT := THREE_EQUAL_AREA
const DEFAULT_TIME_DISPLAY := TIME_TOP_CENTER
const DEFAULT_MULTIPLAYER := false
const DEFAULT_PORT := 24567
const PORT_MIN := 1024
const PORT_MAX := 65535


## 读取全部设置；文件缺失/损坏或值非法时回退默认值。
static func load_all() -> Dictionary:
	var settings := {
		"fullscreen": DEFAULT_FULLSCREEN,
		"volume": DEFAULT_VOLUME,
		"three_player_layout": DEFAULT_THREE_LAYOUT,
		"time_display": DEFAULT_TIME_DISPLAY,
		"multiplayer": DEFAULT_MULTIPLAYER,
		"port": DEFAULT_PORT,
	}
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return settings
	settings["fullscreen"] = bool(cfg.get_value("video", "fullscreen", DEFAULT_FULLSCREEN))
	settings["volume"] = clampf(float(cfg.get_value("audio", "volume", DEFAULT_VOLUME)), 0.0, 1.0)
	settings["three_player_layout"] = _normalize_layout(cfg.get_value("video", "three_player_layout", DEFAULT_THREE_LAYOUT))
	settings["time_display"] = _normalize_time_display(cfg.get_value("ui", "time_display", DEFAULT_TIME_DISPLAY))
	settings["multiplayer"] = bool(cfg.get_value("network", "multiplayer", DEFAULT_MULTIPLAYER))
	settings["port"] = _normalize_port(cfg.get_value("network", "port", DEFAULT_PORT))
	return settings


## 写入全部设置；未知/非法值归一化（三人分屏→等面积三列；时间位置→上方正中；端口→默认/区间夹紧）。
static func save_all(settings: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "fullscreen", bool(settings.get("fullscreen", DEFAULT_FULLSCREEN)))
	cfg.set_value("audio", "volume", clampf(float(settings.get("volume", DEFAULT_VOLUME)), 0.0, 1.0))
	cfg.set_value("video", "three_player_layout", _normalize_layout(settings.get("three_player_layout", DEFAULT_THREE_LAYOUT)))
	cfg.set_value("ui", "time_display", _normalize_time_display(settings.get("time_display", DEFAULT_TIME_DISPLAY)))
	cfg.set_value("network", "multiplayer", bool(settings.get("multiplayer", DEFAULT_MULTIPLAYER)))
	cfg.set_value("network", "port", _normalize_port(settings.get("port", DEFAULT_PORT)))
	cfg.save(SETTINGS_PATH)


## 读取三人分屏布局（对局侧入口），缺省/非法时返回 equal_area。
static func get_three_player_layout() -> String:
	return String(load_all()["three_player_layout"])


## 只修改三人分屏布局并保存，保留已有的全屏/音量/时间/联机配置。
static func set_three_player_layout(mode: String) -> void:
	var settings := load_all()
	settings["three_player_layout"] = _normalize_layout(mode)
	save_all(settings)


## 三人分屏布局的中文显示名。
static func three_layout_label(mode: String) -> String:
	if _normalize_layout(mode) == THREE_EQUAL_SIZE:
		return "等尺寸居中 + 背景填充"
	return "等面积三列"


## 十二阶段：时间显示位置（主菜单设置页 / HUD / GameClockOverlay 共用）。
static func get_time_display() -> String:
	return String(load_all()["time_display"])


static func set_time_display(mode: String) -> void:
	var settings := load_all()
	settings["time_display"] = _normalize_time_display(mode)
	save_all(settings)


static func time_display_label(mode: String) -> String:
	match _normalize_time_display(mode):
		TIME_TOP_LEFT:
			return "左上角"
		TIME_TOP_RIGHT:
			return "右上角"
		TIME_BOTTOM_LEFT:
			return "左下角"
		TIME_BOTTOM_RIGHT:
			return "右下角"
	return "上方正中"


## 循环下一档（设置页按钮点击切换：上方正中 → 左上 → 右上 → 左下 → 右下 → 上方正中）。
static func next_time_display(mode: String) -> String:
	var idx: int = TIME_DISPLAY_MODES.find(_normalize_time_display(mode))
	return String(TIME_DISPLAY_MODES[(idx + 1) % TIME_DISPLAY_MODES.size()])


## 十二阶段：多人联机默认开关/默认监听端口。
static func get_multiplayer_enabled() -> bool:
	return bool(load_all()["multiplayer"])


static func get_port() -> int:
	return int(load_all()["port"])


static func set_multiplayer_enabled(enabled: bool) -> void:
	var settings := load_all()
	settings["multiplayer"] = enabled
	save_all(settings)


static func set_port(value: int) -> void:
	var settings := load_all()
	settings["port"] = _normalize_port(value)
	save_all(settings)


## 校验端口输入字符串（非数字/越界时回退默认端口）。
static func parse_port(text: String, fallback: int = DEFAULT_PORT) -> int:
	var t := text.strip_edges()
	if not t.is_valid_int():
		return fallback
	return clampi(int(t), PORT_MIN, PORT_MAX)


static func _normalize_layout(value: Variant) -> String:
	var mode := String(value)
	return mode if THREE_MODES.has(mode) else THREE_EQUAL_AREA


static func _normalize_time_display(value: Variant) -> String:
	var mode := String(value)
	return mode if TIME_DISPLAY_MODES.has(mode) else DEFAULT_TIME_DISPLAY


static func _normalize_port(value: Variant) -> int:
	var p: int = int(value)
	if p < PORT_MIN or p > PORT_MAX:
		return DEFAULT_PORT
	return p
