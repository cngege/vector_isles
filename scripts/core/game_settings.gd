class_name GameSettings
extends RefCounted
## 全局设置读写入口（主菜单与对局共用），持久化到 user://settings.cfg。
## 兼容旧配置键：video/fullscreen、audio/volume；十一阶段新增 video/three_player_layout。

const SETTINGS_PATH := "user://settings.cfg"
const THREE_EQUAL_AREA := "equal_area"
const THREE_EQUAL_SIZE := "equal_size"
const THREE_MODES: Array = [THREE_EQUAL_AREA, THREE_EQUAL_SIZE]

const DEFAULT_FULLSCREEN := false
const DEFAULT_VOLUME := 0.8
const DEFAULT_THREE_LAYOUT := THREE_EQUAL_AREA


## 读取全部设置；文件缺失/损坏或值非法时回退默认值。
static func load_all() -> Dictionary:
	var settings := {
		"fullscreen": DEFAULT_FULLSCREEN,
		"volume": DEFAULT_VOLUME,
		"three_player_layout": DEFAULT_THREE_LAYOUT,
	}
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return settings
	settings["fullscreen"] = bool(cfg.get_value("video", "fullscreen", DEFAULT_FULLSCREEN))
	settings["volume"] = clampf(float(cfg.get_value("audio", "volume", DEFAULT_VOLUME)), 0.0, 1.0)
	settings["three_player_layout"] = _normalize_layout(cfg.get_value("video", "three_player_layout", DEFAULT_THREE_LAYOUT))
	return settings


## 写入全部设置；未知/非法三人分屏布局归一为等面积三列。
static func save_all(settings: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "fullscreen", bool(settings.get("fullscreen", DEFAULT_FULLSCREEN)))
	cfg.set_value("audio", "volume", clampf(float(settings.get("volume", DEFAULT_VOLUME)), 0.0, 1.0))
	cfg.set_value("video", "three_player_layout", _normalize_layout(settings.get("three_player_layout", DEFAULT_THREE_LAYOUT)))
	cfg.save(SETTINGS_PATH)


## 读取三人分屏布局（对局侧入口），缺省/非法时返回 equal_area。
static func get_three_player_layout() -> String:
	return String(load_all()["three_player_layout"])


## 只修改三人分屏布局并保存，保留已有的全屏/音量配置。
static func set_three_player_layout(mode: String) -> void:
	var settings := load_all()
	settings["three_player_layout"] = _normalize_layout(mode)
	save_all(settings)


## 三人分屏布局的中文显示名。
static func three_layout_label(mode: String) -> String:
	if _normalize_layout(mode) == THREE_EQUAL_SIZE:
		return "等尺寸居中 + 背景填充"
	return "等面积三列"


static func _normalize_layout(value: Variant) -> String:
	var mode := String(value)
	return mode if THREE_MODES.has(mode) else THREE_EQUAL_AREA
