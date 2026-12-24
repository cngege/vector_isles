extends Node3D
## 集结 / 等待准备界面（十二阶段：支持局域网联机）。
## 主机：本地键鼠/手柄加入并准备；可在本页开启/关闭「多人联机（作为主机）」，开启后等待远程玩家加入。
## 客户端（从主菜单「加入游戏」连接成功）：本页显示主机大厅的所有玩家与准备状态；自己加入后默认未准备，
## 按 A / 空格 / 回车 / 鼠标左键切换准备；B/Esc 离开；主机开始对局时由 Net 自动切入 game 场景。
## 断线：客户端自动使用被分配的联机 ID 重连，重连成功继续本页/对局。对局开始后名单锁定。

const COUNTDOWN_SECONDS := 3.0
const Session = preload("res://scripts/core/game_session.gd")

@onready var camera: Camera3D = $Camera3D
@onready var slot_labels: Array = [
	$UI/Root/VBox/Slot1,
	$UI/Root/VBox/Slot2,
	$UI/Root/VBox/Slot3,
	$UI/Root/VBox/Slot4,
]
@onready var title_label: Label = $UI/Root/VBox/Title
@onready var subtitle_label: Label = $UI/Root/VBox/SubTitle
@onready var mp_row: HBoxContainer = $UI/Root/VBox/MpRow
@onready var multiplayer_check: CheckButton = $UI/Root/VBox/MpRow/MultiplayerCheck
@onready var mp_address: Label = $UI/Root/VBox/MpRow/MpAddress
@onready var net_info: Label = $UI/Root/VBox/NetInfo
@onready var status_label: Label = $UI/Root/VBox/Status
@onready var info_label: Label = $UI/Root/VBox/Info
@onready var hint_label: Label = $UI/Root/VBox/Hint
@onready var back_button: Button = $UI/Root/VBox/BackButton

var roster := JoinRoster.new()
var countdown := -1.0
var started := false
var _t := 0.0
## 联机状态
var _is_remote := false          # 客户端（远程加入者）
var _mp_hosting := false         # 主机正在监听
var _mp_enabled := false
var _syncing := false
var _note_text := ""
var _note_time := 0.0
var _net_status := ""
var _reconnecting_attempt := 0
var _leaving := false
var _bgm: Node = null


func _ready() -> void:
	roster = JoinRoster.new()
	back_button.pressed.connect(_return_to_menu)
	Is_remote_check()
	if Net != null:
		Net.lobby_changed.connect(_on_net_lobby_changed)
		Net.status_changed.connect(_on_net_status_changed)
		Net.connection_lost.connect(_on_net_connection_lost)
		Net.reconnecting.connect(_on_net_reconnecting)
		Net.reconnected.connect(_on_net_reconnected)
		Net.game_closed.connect(_on_net_game_closed)
	if not _is_remote:
		_mp_enabled = GameSettings.get_multiplayer_enabled()
		_syncing = true
		multiplayer_check.button_pressed = _mp_enabled
		_syncing = false
		multiplayer_check.toggled.connect(_on_multiplayer_toggled)
		if _mp_enabled:
			_start_mp_hosting()
		_refresh()
	else:
		mp_row.visible = false
		back_button.text = "离开大厅"
		title_label.text = "等待主机开始…"
		subtitle_label.text = "按 A / 空格 / 回车 / 鼠标左键 切换准备 · B / Esc 离开大厅"
		hint_label.text = "加入后默认未准备：按 A / 空格 / 回车 / 点击切换准备；全部准备后主机倒计时开战"
		_refresh_remote()
	_setup_bgm()
	countdown = -1.0


func Is_remote_check() -> void:
	_is_remote = Net != null and Net.is_client() and Net.is_online()


func _setup_bgm() -> void:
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


## 返回主菜单 / 离开大厅。
func _return_to_menu() -> void:
	if started or _leaving:
		return
	_leaving = true
	if Net != null:
		if _is_remote:
			Net.client_leave_lobby()
		elif _mp_hosting:
			Net.close_room(true)
	Session.reset()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _process(delta: float) -> void:
	_t += delta
	camera.position = Vector3(cos(_t * 0.1) * 5.0, 27.0, 63.0)
	camera.look_at(Vector3(0.0, 1.0, 0.0))
	if _note_time > 0.0:
		_note_time = maxf(0.0, _note_time - delta)
	if started:
		return
	if _is_remote:
		_refresh_remote()
		return
	_refresh()
	if _all_ready():
		if countdown < 0.0:
			countdown = COUNTDOWN_SECONDS
		countdown -= delta
		status_label.text = "全部准备完成！%d 秒后开战…" % maxi(1, ceili(countdown))
		if countdown <= 0.0:
			_start_game()
	else:
		countdown = -1.0


# ---------------------------------------------------------------- 主机：多人开关

func _on_multiplayer_toggled(enabled: bool) -> void:
	if _syncing or _is_remote:
		return
	_mp_enabled = enabled
	if enabled:
		_start_mp_hosting()
	else:
		_stop_mp_hosting()
	_refresh()


func _start_mp_hosting() -> void:
	if Net == null:
		return
	var port_val: int = GameSettings.get_port()
	if Net.host_lobby(port_val):
		_mp_hosting = true
		mp_address.text = "局域网地址：%s（端口 %d）" % [Net.get_local_ip(), port_val]
		_net_status = ""
		_publish_local_roster()
	else:
		_mp_hosting = false
		_mp_enabled = false
		_syncing = true
		multiplayer_check.button_pressed = false
		_syncing = false
		mp_address.text = Net.last_reject if Net.last_reject != "" else "无法监听端口"
		_set_note("开启多人失败：%s" % mp_address.text, 4.0)


func _stop_mp_hosting() -> void:
	if Net != null and Net.is_host():
		Net.close_room(true)
	_mp_hosting = false
	mp_address.text = ""
	_net_status = ""


## 把本机本地玩家名单（JoinRoster）同步到 Net 大厅（合并远程玩家后广播）。
func _publish_local_roster() -> void:
	if _is_remote or not _mp_hosting or Net == null:
		return
	var entries: Array = []
	for e in roster.entries:
		entries.append({"kind": String(e["kind"]), "joy_device": int(e["joy_device"]), "ready": bool(e["ready"])})
	Net.publish_local_players(entries)


# ---------------------------------------------------------------- 输入

func _unhandled_input(event: InputEvent) -> void:
	if started:
		return
	if _is_remote:
		_handle_remote_input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				get_viewport().set_input_as_handled()
				_local_press("keyboard", -1)
			KEY_BACKSPACE:
				get_viewport().set_input_as_handled()
				if roster.leave("keyboard", -1):
					_on_local_roster_changed()
			KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				_return_to_menu()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_local_press("keyboard", -1)
	elif event is InputEventJoypadButton and event.pressed:
		var logical := GamepadMap.logical_of(event.device, event.button_index)
		if logical == "a":
			get_viewport().set_input_as_handled()
			_local_press("gamepad", event.device)
		elif logical == "b" or logical == "back":
			get_viewport().set_input_as_handled()
			if roster.leave("gamepad", event.device):
				_on_local_roster_changed()
			elif event.device < 0 or roster.entries.is_empty():
				_return_to_menu()
		elif logical == "start":
			get_viewport().set_input_as_handled()
			_return_to_menu()


func _local_press(kind: String, joy_device: int) -> void:
	# 主机开启多人时，总人数（本地+远程）上限 4：已满则拒绝新的本地玩家加入
	if _mp_hosting and not roster.has_device(kind, joy_device) and roster.entries.size() + Net.remote_player_count() >= GameConst.MAX_PLAYERS:
		_set_note("房间已满（最多 %d 人：本地 %d + 远程 %d）" % [GameConst.MAX_PLAYERS, roster.entries.size(), Net.remote_player_count()], 2.5)
		return
	var res := roster.press(kind, joy_device)
	if res == "FULL":
		_set_note("席位已满（最多 %d 人）" % GameConst.MAX_PLAYERS, 2.5)
		return
	_on_local_roster_changed()


func _on_local_roster_changed() -> void:
	countdown = -1.0
	if _mp_hosting:
		_publish_local_roster()
	_refresh()


func _handle_remote_input(event: InputEvent) -> void:
	# 客户端（远程加入者）：切换准备 / 离开大厅
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				get_viewport().set_input_as_handled()
				_remote_toggle_ready()
			KEY_BACKSPACE, KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				_return_to_menu()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_remote_toggle_ready()
	elif event is InputEventJoypadButton and event.pressed:
		var logical := GamepadMap.logical_of(event.device, event.button_index)
		if logical == "a":
			get_viewport().set_input_as_handled()
			_remote_toggle_ready()
		elif logical == "b" or logical == "back" or logical == "start":
			get_viewport().set_input_as_handled()
			_return_to_menu()


func _remote_toggle_ready() -> void:
	if Net == null or not Net.is_client():
		return
	if Net.reconnect_attempts > 0 or not Net._peer_connected():
		_set_note("连接中断，正在自动重连…", 2.0)
		return
	var now_ready: bool = Net.client_toggle_ready()
	_set_note("已准备" if now_ready else "已取消准备", 1.5)
	_refresh_remote()


# ---------------------------------------------------------------- 刷新（主机 / 离线）

func _all_ready() -> bool:
	if _mp_hosting and Net != null:
		var plist: Array = Net.lobby_players()
		if plist.size() < 2:
			return false
		for e in plist:
			if not bool((e as Dictionary).get("ready", false)):
				return false
		return true
	return roster.all_ready()


func _display_entries_host() -> Array:
	if _mp_hosting and Net != null:
		return Net.lobby_players()
	var out: Array = []
	for e in roster.entries:
		out.append({"local": true, "kind": String(e["kind"]), "joy_device": int(e["joy_device"]), "ready": bool(e["ready"]), "client_id": 0, "connected": true})
	return out


func _refresh() -> void:
	if _is_remote:
		_refresh_remote()
		return
	var entries: Array = _display_entries_host()
	for i in range(slot_labels.size()):
		var label: Label = slot_labels[i]
		if i < entries.size():
			var e: Dictionary = entries[i]
			var kind_text := "键鼠" if String(e.get("kind", "keyboard")) == "keyboard" else "手柄"
			var ready_text := "已准备" if bool(e.get("ready", false)) else "未准备"
			if bool(e.get("local", false)):
				label.text = "P%d    %s    %s" % [i + 1, kind_text, ready_text]
			else:
				var conn_text := "" if bool(e.get("connected", true)) else " · 断线重连中"
				label.text = "P%d    远程 玩家ID %d（%s）    %s%s" % [i + 1, int(e.get("client_id", 0)), kind_text, ready_text, conn_text]
			label.modulate = GameConst.player_color(i)
		else:
			label.text = "P%d    —— 等待加入 ——" % (i + 1)
			label.modulate = Color(0.58, 0.64, 0.72, 0.85)
	var connected_pads: int = Input.get_connected_joypads().size()
	if _mp_hosting:
		info_label.text = "已连接手柄：%d  ·  本地 %d 席 + 远程 %d 席  ·  最多 %d 人（远程玩家从主菜单「加入游戏」加入）" % [connected_pads, roster.entries.size(), Net.remote_player_count(), GameConst.MAX_PLAYERS]
		net_info.text = "局域网联机已开启 · 远程玩家 %d 席" % Net.remote_player_count()
		subtitle_label.text = "本地：空格 / 回车 / 鼠标左键 / 手柄 A 加入并切换准备（新加入默认未准备）"
	else:
		info_label.text = "已连接手柄：%d  ·  键鼠 1 席  ·  最多 4 人" % connected_pads
		net_info.text = ""
		subtitle_label.text = "键鼠：空格 / 回车 / 鼠标左键     手柄：A 键"
	if _note_time > 0.0 and _note_text != "":
		status_label.text = _note_text
		status_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.48))
		return
	status_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.52, 1))
	if entries.size() < GameConst.MIN_PLAYERS:
		if _mp_hosting:
			status_label.text = "等待更多玩家加入…（本地 %d + 远程 %d / 至少 %d 人）" % [roster.entries.size(), Net.remote_player_count(), GameConst.MIN_PLAYERS]
		else:
			status_label.text = "至少需要 %d 名玩家才能开战（当前 %d 名）" % [GameConst.MIN_PLAYERS, entries.size()]
	elif not _all_ready():
		var rc := 0
		for e in entries:
			if bool((e as Dictionary).get("ready", false)):
				rc += 1
		status_label.text = "等待所有玩家准备…（%d / %d 已准备）" % [rc, entries.size()]
		if _mp_hosting:
			status_label.text += " · 远程玩家请按 A 准备"
	else:
		status_label.text = "全部准备完成！"


func _set_note(text: String, duration: float = 3.0) -> void:
	_note_text = text
	_note_time = duration


# ---------------------------------------------------------------- 刷新（客户端 / 远程加入者）

func _refresh_remote() -> void:
	if Net == null:
		return
	var entries: Array = Net.lobby_players()
	var my_id: int = int(Net.my_client_id)
	var my_ready := false
	for i in range(slot_labels.size()):
		var label: Label = slot_labels[i]
		if i < entries.size():
			var e: Dictionary = entries[i]
			var kind_text := "手柄" if String(e.get("kind", "keyboard")) == "gamepad" else "键鼠"
			var ready_text := "已准备" if bool(e.get("ready", false)) else "未准备"
			var owner_text := "你" if int(e.get("client_id", 0)) == my_id and not bool(e.get("local", false)) else ("主机" if bool(e.get("local", false)) else "远程")
			if int(e.get("client_id", 0)) == my_id and not bool(e.get("local", false)):
				my_ready = bool(e.get("ready", false))
			var conn_text := "" if bool(e.get("connected", true)) else " · 断线"
			label.text = "P%d    %s（%s）   %s    %s%s" % [i + 1, owner_text, kind_text, ready_text, ("ID %d" % int(e.get("client_id", 0))) if not bool(e.get("local", false)) else "本地", conn_text]
			label.modulate = GameConst.player_color(i)
		else:
			label.text = "P%d    —— 等待加入 ——" % (i + 1)
			label.modulate = Color(0.58, 0.64, 0.72, 0.85)
	net_info.text = "已连接主机 %s:%d · 你的联机 ID：%d（断线重连自动使用）" % [Net.host_ip, Net.port, my_id]
	info_label.text = "你是 P%d（%s） · 加入后默认未准备，请按 A / 空格 / 回车 / 点击切换准备" % [Net.my_slot + 1 if Net.my_slot >= 0 else 0, "手柄" if Net.my_kind == "gamepad" else "键鼠"]
	back_button.text = "离开大厅"
	title_label.text = "等待主机开始…" if my_id > 0 else "正在加入大厅…"
	var reconnecting: bool = Net.role == 2 and (Net._connecting or Net.reconnect_attempts > 0 or Net._lost_active or not Net._peer_connected())
	if _note_time > 0.0 and _note_text != "" and not reconnecting:
		status_label.text = _note_text
		status_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.48))
		return
	if reconnecting:
		status_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.48))
		status_label.text = "连接中断，正在用 ID %d 自动重连（第 %d 次）…" % [my_id, maxi(1, Net.reconnect_attempts)]
		return
	status_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.52, 1))
	var total: int = entries.size()
	var ready_count := 0
	for e in entries:
		if bool((e as Dictionary).get("ready", false)):
			ready_count += 1
	if total < GameConst.MIN_PLAYERS:
		status_label.text = "等待更多玩家加入…（当前 %d / 至少 %d 人）" % [total, GameConst.MIN_PLAYERS]
	elif ready_count < total:
		status_label.text = "等待准备…（%d / %d）%s" % [ready_count, total, " · 按 A / 空格 / 回车 / 点击切换" if not my_ready else " · 已准备，等待其他人"]
	else:
		status_label.text = "全部准备完成！等待主机开始对局…"


# ---------------------------------------------------------------- Net 信号

func _on_net_lobby_changed() -> void:
	_reconnecting_attempt = 0
	if _is_remote:
		_refresh_remote()
	else:
		_refresh()


func _on_net_status_changed(text: String) -> void:
	_net_status = text
	if _is_remote and text != "":
		net_info.text = text


func _on_net_connection_lost(reason: String) -> void:
	if _is_remote:
		_set_note("联机中断：%s — 正在用 ID %d 自动重连…" % [reason, Net.my_client_id], 2.0)


func _on_net_reconnecting(attempt: int) -> void:
	if _is_remote:
		_reconnecting_attempt = attempt


func _on_net_reconnected() -> void:
	_reconnecting_attempt = 0
	_set_note("已重新连接大厅（ID %d）" % Net.my_client_id, 2.0)


func _on_net_game_closed() -> void:
	# Net 会自行重置并切回主菜单；这里仅防重复返回
	_leaving = true


# ---------------------------------------------------------------- 开战

func _start_game() -> void:
	if started:
		return
	started = true
	countdown = -1.0
	roster.close()
	if _mp_hosting and Net != null:
		# 最后一次同步本地名单，然后主机生成整局 Session 并广播 start_match；客户端收到后自动进 game。
		_publish_local_roster()
		if Net.host_start_match():
			return
		started = false
		_set_note("开战失败：房间不足 2 人或连接异常", 3.0)
		return
	Session.reset()
	for i in range(roster.entries.size()):
		var e: Dictionary = roster.entries[i]
		Session.add_player(
			String(e["kind"]),
			int(e["joy_device"]),
			GameConst.player_name(i),
			GameConst.player_color(i)
		)
	get_tree().change_scene_to_file("res://scenes/game.tscn")
