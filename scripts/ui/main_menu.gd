extends Node3D
## 主菜单（三阶段改版）：左侧选项 + 右侧 Logo；设置页（全屏 / 三人分屏 / 主音量）持久化到 user://。

const SETTINGS_PATH := GameSettings.SETTINGS_PATH

@onready var camera: Camera3D = $Camera3D
@onready var start_button: Button = $UI/Root/LeftPanel/Margin/VBox/StartButton
@onready var settings_button: Button = $UI/Root/LeftPanel/Margin/VBox/SettingsButton
@onready var quit_button: Button = $UI/Root/LeftPanel/Margin/VBox/QuitButton
@onready var settings_overlay: Control = $UI/Root/SettingsOverlay
@onready var fullscreen_check: CheckButton = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/VideoRow/FullscreenCheck
@onready var three_layout_button: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/ThreeRow/ThreeLayoutButton
@onready var volume_slider: HSlider = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/AudioRow/VolumeSlider
@onready var volume_value: Label = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/AudioRow/ValueLabel
@onready var settings_back: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/BackButton

var _t := 0.0
var _settings := {"fullscreen": false, "volume": 0.8, "three_player_layout": GameSettings.THREE_EQUAL_AREA}
var _input_ready_at := 0


func _ready() -> void:
	start_button.pressed.connect(_on_start_pressed)
	settings_button.pressed.connect(_open_settings)
	quit_button.pressed.connect(_on_quit_pressed)
	settings_back.pressed.connect(_close_settings)
	fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	three_layout_button.pressed.connect(_on_three_layout_pressed)
	volume_slider.value_changed.connect(_on_volume_changed)
	volume_slider.drag_ended.connect(_on_volume_drag_ended)
	_load_settings()
	_apply_settings()
	_sync_controls()
	settings_overlay.visible = false
	start_button.grab_focus()
	# 从对局返回主菜单时忽略同一按键的"余波"，避免 A 同时触发返回+开始游戏
	_input_ready_at = Time.get_ticks_msec() + 300


func _process(delta: float) -> void:
	_t += delta
	camera.position = Vector3(sin(_t * 0.12) * 6.0, 28.0, 64.0)
	camera.look_at(Vector3(0.0, 1.0, 0.0))


func _unhandled_input(event: InputEvent) -> void:
	if Time.get_ticks_msec() < _input_ready_at:
		return
	if event is InputEventJoypadButton and event.pressed:
		var logical := GamepadMap.logical_of(event.device, event.button_index)
		# 逻辑 A 确认（Switch Pro 物理 A 与 SDL 按钮交换由 GamepadMap 处理）
		if logical == "a":
			get_viewport().set_input_as_handled()
			_activate_focus()
			return
		if logical == "b":
			if settings_overlay.visible:
				get_viewport().set_input_as_handled()
				_close_settings()
			return
		if settings_overlay.visible and (event.button_index == JOY_BUTTON_DPAD_LEFT or event.button_index == JOY_BUTTON_DPAD_RIGHT):
			get_viewport().set_input_as_handled()
			_adjust_focused_slider(-1.0 if event.button_index == JOY_BUTTON_DPAD_LEFT else 1.0)
			return
	if not settings_overlay.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close_settings()


## 手柄 A 激活当前焦点控件（CheckButton 切换、Button 点击）。
func _activate_focus() -> void:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner == null:
		start_button.grab_focus()
		return
	if focus_owner is CheckButton:
		(focus_owner as CheckButton).button_pressed = not (focus_owner as CheckButton).button_pressed
	elif focus_owner is BaseButton:
		(focus_owner as BaseButton).pressed.emit()


func _adjust_focused_slider(dir: float) -> void:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is HSlider:
		var slider := focus_owner as HSlider
		slider.value = clampf(slider.value + dir * maxf(slider.step, 1.0), slider.min_value, slider.max_value)


func _on_start_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/join_screen.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()


func _open_settings() -> void:
	settings_overlay.visible = true
	_set_background_focus(false)
	fullscreen_check.grab_focus()


func _close_settings() -> void:
	settings_overlay.visible = false
	_set_background_focus(true)
	_save_settings()
	settings_button.grab_focus()


func _set_background_focus(enabled: bool) -> void:
	for btn in [start_button, settings_button, quit_button]:
		if btn != null:
			(btn as Button).focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE


# ---------------------------------------------------------------- 设置持久化

func _load_settings() -> void:
	_settings = GameSettings.load_all()


func _save_settings() -> void:
	GameSettings.save_all(_settings)


func _apply_settings() -> void:
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(_settings["fullscreen"]) else DisplayServer.WINDOW_MODE_WINDOWED
		DisplayServer.window_set_mode(mode)
	var vol: float = float(_settings["volume"])
	AudioServer.set_bus_mute(0, vol <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(vol, 0.001)))


func _sync_controls() -> void:
	fullscreen_check.button_pressed = bool(_settings["fullscreen"])
	_sync_three_layout_text()
	volume_slider.value = float(_settings["volume"]) * 100.0
	volume_value.text = "%d%%" % int(round(float(_settings["volume"]) * 100.0))


func _sync_three_layout_text() -> void:
	three_layout_button.text = "%s（点击切换）" % GameSettings.three_layout_label(String(_settings["three_player_layout"]))


func _on_fullscreen_toggled(enabled: bool) -> void:
	_settings["fullscreen"] = enabled
	_save_settings()
	_apply_settings()


## 在「等面积三列」与「等尺寸居中 + 背景填充」之间切换，立即保存并刷新按钮文本。
func _on_three_layout_pressed() -> void:
	var next_mode := GameSettings.THREE_EQUAL_SIZE if String(_settings["three_player_layout"]) == GameSettings.THREE_EQUAL_AREA else GameSettings.THREE_EQUAL_AREA
	_settings["three_player_layout"] = next_mode
	_save_settings()
	_sync_three_layout_text()


func _on_volume_changed(value: float) -> void:
	_settings["volume"] = clampf(value / 100.0, 0.0, 1.0)
	volume_value.text = "%d%%" % int(round(value))
	_apply_settings()


func _on_volume_drag_ended(_value_changed: bool) -> void:
	_save_settings()
