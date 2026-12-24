extends Node3D
## 主菜单（三阶段改版）：左侧选项（开始 / 加入游戏 / 设置 / 退出）+ 右侧 Logo；
## 设置页（全屏 / 三人分屏 / 主音量 / 时间显示位置 / 联机默认端口与多人开关 + 手柄/键鼠按键介绍分页）持久化到 user://；
## 十二阶段：加入局域网游戏浮层（输入主机 IP / 端口 / 设备，分配持久联机 ID 供断线重连）。

const SETTINGS_PATH := GameSettings.SETTINGS_PATH
## 设置页分页标识
const PAGE_BASIC := "basic"
const PAGE_GAMEPAD := "gamepad"
const PAGE_MOUSE := "mouse"
## 面板尺寸：基础设置 700×680；手柄/键鼠按键介绍 1180×750（容纳 1080×460 图）。
## 三页共用同一顶边（中心锚点 offset_top=-375），切换时标题与分页按钮不上下跳动，只向下扩展。
const PANEL_HALF_BASIC := Vector2(350.0, 295.0)
const PANEL_HALF_GAMEPAD := Vector2(590.0, 375.0)
const PANEL_TOP := -375.0
const PANEL_BASIC_BOTTOM := 305.0
const PANEL_GAMEPAD_BOTTOM := 375.0
const TAB_LABELS := {"basic": "基础设置", "gamepad": "手柄按键介绍", "mouse": "键鼠按键介绍"}

@onready var camera: Camera3D = $Camera3D
@onready var start_button: Button = $UI/Root/LeftPanel/Margin/VBox/StartButton
@onready var join_button: Button = $UI/Root/LeftPanel/Margin/VBox/JoinGameButton
@onready var settings_button: Button = $UI/Root/LeftPanel/Margin/VBox/SettingsButton
@onready var quit_button: Button = $UI/Root/LeftPanel/Margin/VBox/QuitButton
@onready var settings_overlay: Control = $UI/Root/SettingsOverlay
@onready var center_panel: PanelContainer = $UI/Root/SettingsOverlay/CenterPanel
@onready var panel_vbox: VBoxContainer = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox
@onready var title_label: Label = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/Title
@onready var tab_basic_button: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/TabRow/TabBasicButton
@onready var tab_gamepad_button: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/TabRow/TabGamepadButton
@onready var tab_mouse_button: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/TabRow/TabMouseButton
@onready var video_row: HBoxContainer = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/VideoRow
@onready var three_row: HBoxContainer = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/ThreeRow
@onready var audio_row: HBoxContainer = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/AudioRow
@onready var time_row: HBoxContainer = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/TimeRow
@onready var net_row: HBoxContainer = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/NetRow
@onready var port_row: HBoxContainer = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/PortRow
@onready var hint_label: Label = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/Hint
@onready var gamepad_page: Control = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/GamepadPage
@onready var mouse_page: Control = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/MousePage
@onready var fullscreen_check: CheckButton = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/VideoRow/FullscreenCheck
@onready var three_layout_button: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/ThreeRow/ThreeLayoutButton
@onready var volume_slider: HSlider = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/AudioRow/VolumeSlider
@onready var volume_value: Label = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/AudioRow/ValueLabel
@onready var time_position_button: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/TimeRow/TimePositionButton
@onready var multiplayer_check: CheckButton = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/NetRow/MultiplayerCheck
@onready var port_minus_button: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/PortRow/PortMinusButton
@onready var port_edit: LineEdit = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/PortRow/PortEdit
@onready var port_plus_button: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/PortRow/PortPlusButton
@onready var settings_back: Button = $UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/BackButton
# 加入游戏浮层
@onready var join_overlay: Control = $UI/Root/JoinOverlay
@onready var join_ip_edit: LineEdit = $UI/Root/JoinOverlay/CenterPanel/Margin/VBox/IpRow/IpEdit
@onready var join_port_edit: LineEdit = $UI/Root/JoinOverlay/CenterPanel/Margin/VBox/PortRow/PortEdit
@onready var join_device_button: Button = $UI/Root/JoinOverlay/CenterPanel/Margin/VBox/DeviceRow/DeviceButton
@onready var join_info_label: Label = $UI/Root/JoinOverlay/CenterPanel/Margin/VBox/Info
@onready var join_status_label: Label = $UI/Root/JoinOverlay/CenterPanel/Margin/VBox/Status
@onready var join_confirm_button: Button = $UI/Root/JoinOverlay/CenterPanel/Margin/VBox/Buttons/JoinConfirmButton
@onready var join_cancel_button: Button = $UI/Root/JoinOverlay/CenterPanel/Margin/VBox/Buttons/JoinCancelButton

var _t := 0.0
var _settings := {"fullscreen": false, "volume": 0.8, "three_player_layout": GameSettings.THREE_EQUAL_AREA, "time_display": GameSettings.DEFAULT_TIME_DISPLAY, "multiplayer": GameSettings.DEFAULT_MULTIPLAYER, "port": GameSettings.DEFAULT_PORT}
var _input_ready_at := 0
## 当前设置分页：basic / gamepad / mouse
var _settings_page := PAGE_BASIC
## 加入游戏浮层状态
var _join_kind := "keyboard"
var _join_busy := false
var _bgm: Node = null


func _ready() -> void:
	start_button.pressed.connect(_on_start_pressed)
	join_button.pressed.connect(_open_join)
	settings_button.pressed.connect(_open_settings)
	quit_button.pressed.connect(_on_quit_pressed)
	settings_back.pressed.connect(_close_settings)
	fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	three_layout_button.pressed.connect(_on_three_layout_pressed)
	volume_slider.value_changed.connect(_on_volume_changed)
	volume_slider.drag_ended.connect(_on_volume_drag_ended)
	time_position_button.pressed.connect(_on_time_position_pressed)
	multiplayer_check.toggled.connect(_on_multiplayer_toggled)
	port_minus_button.pressed.connect(_on_port_step.bind(-1))
	port_plus_button.pressed.connect(_on_port_step.bind(1))
	port_edit.text_submitted.connect(_on_port_text_submitted)
	port_edit.focus_exited.connect(_on_port_focus_exited)
	tab_basic_button.pressed.connect(_on_tab_pressed.bind(PAGE_BASIC))
	tab_gamepad_button.pressed.connect(_on_tab_pressed.bind(PAGE_GAMEPAD))
	tab_mouse_button.pressed.connect(_on_tab_pressed.bind(PAGE_MOUSE))
	join_device_button.pressed.connect(_on_join_device_pressed)
	join_confirm_button.pressed.connect(_on_join_confirm_pressed)
	join_cancel_button.pressed.connect(_close_join)
	join_ip_edit.text_submitted.connect(_on_join_field_submitted)
	join_port_edit.text_submitted.connect(_on_join_field_submitted)
	_pad_line_edits()
	# 联机管理器信号（自动加载 Net 常驻）
	if Net != null:
		Net.connection_failed.connect(_on_net_connection_failed)
		Net.rejected.connect(_on_net_rejected)
		Net.joined_lobby.connect(_on_net_joined_lobby)
		Net.status_changed.connect(_on_net_status_changed)
	_load_settings()
	_apply_settings()
	_sync_controls()
	_switch_settings_page(PAGE_BASIC)
	settings_overlay.visible = false
	join_overlay.visible = false
	start_button.grab_focus()
	_setup_menu_bgm()
	# 从对局返回主菜单时忽略同一按键的"余波"，避免 A 同时触发返回+开始游戏
	_input_ready_at = Time.get_ticks_msec() + 300


## 十二阶段：给 LineEdit 的 stylebox 加左右内边距（默认主题 content_margin 为 0，文字贴边框/光标压首字）。
func _pad_line_edits() -> void:
	for le in [port_edit, join_ip_edit, join_port_edit]:
		if le == null:
			continue
		for style_name in ["normal", "focus", "read_only"]:
			var sb: StyleBox = le.get_theme_stylebox(style_name)
			if sb == null:
				continue
			var dup: StyleBox = sb.duplicate()
			dup.content_margin_left = 12.0
			dup.content_margin_right = 12.0
			dup.content_margin_top = 8.0
			dup.content_margin_bottom = 8.0
			le.add_theme_stylebox_override(style_name, dup)


## 十二阶段：主菜单背景音乐（轻快，循环；GameAudio 若存在则播放，否则忽略）。
func _setup_menu_bgm() -> void:
	if not ResourceLoader.exists("res://scripts/core/game_audio.gd"):
		return
	var script = load("res://scripts/core/game_audio.gd")
	if script == null:
		return
	_bgm = script.new()
	if _bgm == null:
		return
	_bgm.name = "MenuAudio"
	add_child(_bgm)
	if _bgm.has_method("play_bgm"):
		_bgm.play_bgm("menu")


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
			if join_overlay.visible:
				get_viewport().set_input_as_handled()
				_close_join()
				return
			if settings_overlay.visible:
				get_viewport().set_input_as_handled()
				_close_settings()
			return
		if join_overlay.visible and event.button_index == JOY_BUTTON_DPAD_LEFT or join_overlay.visible and event.button_index == JOY_BUTTON_DPAD_RIGHT:
			var fo: Control = get_viewport().gui_get_focus_owner()
			if fo == join_device_button:
				get_viewport().set_input_as_handled()
				_on_join_device_pressed()
			return
		if settings_overlay.visible and (event.button_index == JOY_BUTTON_DPAD_LEFT or event.button_index == JOY_BUTTON_DPAD_RIGHT):
			get_viewport().set_input_as_handled()
			var dir := -1.0 if event.button_index == JOY_BUTTON_DPAD_LEFT else 1.0
			var focus_owner: Control = get_viewport().gui_get_focus_owner()
			if focus_owner == tab_basic_button or focus_owner == tab_gamepad_button or focus_owner == tab_mouse_button:
				# 焦点在分页按钮上：十字键左右循环切换分页（基础 → 手柄 → 键鼠 → 基础）
				_step_settings_page(1 if dir > 0.0 else -1)
				_current_tab_button().grab_focus()
				return
			if focus_owner == time_position_button:
				get_viewport().set_input_as_handled()
				_on_time_position_pressed()
				return
			if focus_owner == multiplayer_check:
				get_viewport().set_input_as_handled()
				multiplayer_check.button_pressed = not multiplayer_check.button_pressed
				return
			if focus_owner == port_minus_button or focus_owner == port_plus_button or focus_owner == port_edit:
				get_viewport().set_input_as_handled()
				_on_port_step(1 if dir > 0.0 else -1)
				return
			_adjust_focused_slider(dir)
			return
	if join_overlay.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close_join()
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
	if Net != null and Net.is_online():
		Net.close_room(false)
	get_tree().change_scene_to_file("res://scenes/join_screen.tscn")


func _on_quit_pressed() -> void:
	if Net != null and Net.is_online():
		Net.close_room(false)
	get_tree().quit()


# ---------------------------------------------------------------- 加入局域网游戏浮层

func _open_join() -> void:
	if _join_busy:
		return
	join_overlay.visible = true
	_set_background_focus(false)
	var saved: Dictionary = Net.saved_identity() if Net != null else {}
	var saved_host := String(saved.get("host", ""))
	join_ip_edit.text = saved_host if saved_host != "" else "127.0.0.1"
	var saved_port: int = int(saved.get("port", 0))
	if saved_port >= 1024 and saved_port <= 65535:
		join_port_edit.text = str(saved_port)
	else:
		join_port_edit.text = str(int(_settings.get("port", GameSettings.DEFAULT_PORT)))
	_join_kind = "gamepad" if Input.get_connected_joypads().size() > 0 else "keyboard"
	_sync_join_controls()
	var saved_id: int = int(saved.get("client_id", 0))
	if saved_id > 0:
		join_info_label.text = "本机保存的联机 ID：%d（重连时自动使用；新加入会分配新 ID）。加入后未准备，进入大厅再确认准备。" % saved_id
	else:
		join_info_label.text = "加入后会分配一个联机 ID（加入后未准备，进入大厅再确认准备）。断线时会自动用同一 ID 重连找回席位。"
	join_status_label.text = ""
	join_status_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.52))
	join_confirm_button.disabled = false
	join_ip_edit.grab_focus()


func _close_join() -> void:
	if Net != null and Net.is_client() and _join_busy and not Net.is_online():
		Net.close_room(false)
	join_overlay.visible = false
	_join_busy = false
	join_confirm_button.disabled = false
	_set_background_focus(true)
	join_button.grab_focus()


func _sync_join_controls() -> void:
	join_device_button.text = "手柄（点击切换）" if _join_kind == "gamepad" else "键鼠（点击切换）"


func _on_join_device_pressed() -> void:
	_join_kind = "keyboard" if _join_kind == "gamepad" else "gamepad"
	_sync_join_controls()


func _on_join_field_submitted(_text: String) -> void:
	if join_overlay.visible and not _join_busy:
		_on_join_confirm_pressed()


func _on_join_confirm_pressed() -> void:
	if _join_busy:
		return
	var ip := join_ip_edit.text.strip_edges()
	if ip == "" or ip.contains(" "):
		_set_join_status("请输入有效的主机 IP 地址（例如 192.168.1.10 或 127.0.0.1）", true)
		join_ip_edit.grab_focus()
		return
	var fallback: int = int(_settings.get("port", GameSettings.DEFAULT_PORT))
	var port_val: int = GameSettings.parse_port(join_port_edit.text, fallback)
	join_port_edit.text = str(port_val)
	if Net == null:
		_set_join_status("联机管理器未加载", true)
		return
	_join_busy = true
	join_confirm_button.disabled = true
	_set_join_status("正在连接 %s:%d …" % [ip, port_val], false)
	Net.join_game(ip, port_val, _join_kind)


func _set_join_status(text: String, is_error: bool) -> void:
	join_status_label.text = text
	join_status_label.add_theme_color_override("font_color", Color(1.0, 0.50, 0.42) if is_error else Color(1.0, 0.84, 0.52))


func _on_net_connection_failed(reason: String) -> void:
	_join_busy = false
	join_confirm_button.disabled = false
	if join_overlay.visible:
		_set_join_status(reason, true)


func _on_net_rejected(reason: String) -> void:
	_join_busy = false
	join_confirm_button.disabled = false
	if join_overlay.visible:
		_set_join_status(reason, true)


func _on_net_joined_lobby(_mode: String) -> void:
	_join_busy = false


func _on_net_status_changed(text: String) -> void:
	if join_overlay.visible and _join_busy and text != "":
		_set_join_status(text, false)


# ---------------------------------------------------------------- 设置页

func _open_settings() -> void:
	settings_overlay.visible = true
	_set_background_focus(false)
	_switch_settings_page(PAGE_BASIC)
	fullscreen_check.grab_focus()


func _close_settings() -> void:
	settings_overlay.visible = false
	_set_background_focus(true)
	_save_settings()
	settings_button.grab_focus()


# ---------------------------------------------------------------- 设置分页（基础设置 / 手柄按键介绍 / 键鼠按键介绍）

func _on_tab_pressed(page: String) -> void:
	if _settings_page == page:
		return
	_switch_settings_page(page)


func _tab_order() -> Array:
	return [PAGE_BASIC, PAGE_GAMEPAD, PAGE_MOUSE]


func _step_settings_page(dir: int) -> void:
	var order := _tab_order()
	var idx: int = maxi(0, order.find(_settings_page))
	_switch_settings_page(String(order[posmod(idx + dir, order.size())]))


func _current_tab_button() -> Button:
	match _settings_page:
		PAGE_GAMEPAD:
			return tab_gamepad_button
		PAGE_MOUSE:
			return tab_mouse_button
	return tab_basic_button


## 切换设置分页：显示/隐藏对应内容、调整面板尺寸与标题，并刷新分页按钮高亮。
## 基础设置：700×680（全屏/三人分屏/主音量/时间位置/联机默认/端口）；手柄/键鼠：1180×750（容纳 1080×460 图）。
func _switch_settings_page(page: String) -> void:
	if not TAB_LABELS.has(page):
		return
	_settings_page = page
	var basic: bool = page == PAGE_BASIC
	var gamepad: bool = page == PAGE_GAMEPAD
	var mouse: bool = page == PAGE_MOUSE
	for row in [video_row, three_row, audio_row, time_row, net_row, port_row, hint_label]:
		if row != null:
			(row as Control).visible = basic
	if gamepad_page != null:
		gamepad_page.visible = gamepad
	if mouse_page != null:
		mouse_page.visible = mouse
	if title_label != null:
		title_label.text = "设置" if basic else String(TAB_LABELS[page])
	var half_w: float = PANEL_HALF_BASIC.x if basic else PANEL_HALF_GAMEPAD.x
	if center_panel != null:
		center_panel.offset_left = -half_w
		center_panel.offset_right = half_w
		center_panel.offset_top = PANEL_TOP
		center_panel.offset_bottom = PANEL_BASIC_BOTTOM if basic else PANEL_GAMEPAD_BOTTOM
	_update_tab_styles()


func _update_tab_styles() -> void:
	var active_col := Color(1.0, 0.90, 0.56)
	var inactive_col := Color(0.76, 0.82, 0.80)
	for pair in [[tab_basic_button, PAGE_BASIC], [tab_gamepad_button, PAGE_GAMEPAD], [tab_mouse_button, PAGE_MOUSE]]:
		var btn: Button = pair[0]
		if btn == null:
			continue
		var key := String(pair[1])
		var is_active: bool = _settings_page == key
		btn.text = ("● " if is_active else "") + String(TAB_LABELS[key])
		btn.add_theme_color_override("font_color", active_col if is_active else inactive_col)
		btn.add_theme_color_override("font_hover_color", active_col)
		btn.add_theme_color_override("font_focus_color", active_col)
		btn.modulate = Color(1.0, 1.0, 1.0, 1.0 if is_active else 0.86)


func current_settings_page() -> String:
	return _settings_page


func _set_background_focus(enabled: bool) -> void:
	for btn in [start_button, join_button, settings_button, quit_button]:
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
	_sync_time_display_text()
	multiplayer_check.button_pressed = bool(_settings.get("multiplayer", false))
	port_edit.text = str(int(_settings.get("port", GameSettings.DEFAULT_PORT)))


func _sync_three_layout_text() -> void:
	three_layout_button.text = "%s（点击切换）" % GameSettings.three_layout_label(String(_settings["three_player_layout"]))


func _sync_time_display_text() -> void:
	time_position_button.text = "%s（点击切换）" % GameSettings.time_display_label(String(_settings.get("time_display", GameSettings.DEFAULT_TIME_DISPLAY)))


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


## 时间显示位置：上方正中 → 左上 → 右上 → 左下 → 右下 → 上方正中（HUD 全局浮层实时读取设置）。
func _on_time_position_pressed() -> void:
	var next_mode := GameSettings.next_time_display(String(_settings.get("time_display", GameSettings.DEFAULT_TIME_DISPLAY)))
	_settings["time_display"] = next_mode
	_save_settings()
	_sync_time_display_text()


func _on_multiplayer_toggled(enabled: bool) -> void:
	_settings["multiplayer"] = enabled
	_save_settings()


func _on_port_step(dir: int) -> void:
	var cur: int = int(_settings.get("port", GameSettings.DEFAULT_PORT))
	var next_val: int = clampi(cur + dir, GameSettings.PORT_MIN, GameSettings.PORT_MAX)
	_settings["port"] = next_val
	port_edit.text = str(next_val)
	_save_settings()


func _on_port_text_submitted(text: String) -> void:
	_commit_port_text(text)


func _on_port_focus_exited() -> void:
	if port_edit != null and port_edit.is_inside_tree():
		_commit_port_text(port_edit.text)


func _commit_port_text(text: String) -> void:
	var cur: int = int(_settings.get("port", GameSettings.DEFAULT_PORT))
	var parsed: int = GameSettings.parse_port(text, cur)
	_settings["port"] = parsed
	port_edit.text = str(parsed)
	_save_settings()
