extends Node
## 十二阶段：局域网联机管理器（autoload "Net"）。
const Session = preload("res://scripts/core/game_session.gd")
## - 主机权威：主机开 ENet 服务器、大厅/对局都由主机裁定；客户端发指令、收主机快照。
## - 大厅（集结页）：主机可随时被加入；远程加入者先获得持久 client_id（不自动准备，由本人确认准备）。
## - 断线重连：客户端保存 (client_id, host, port)；对局/大厅中断线后自动用同一 client_id 重连，
##   主机凭 client_id 找回原玩家席位并继续推送快照。
## - 对局：每台机器都创建全部玩家的分屏（本地受控玩家可操作，远程玩家只读、不显示手柄光标）。
## 本节点跨场景常驻；场景只通过本 API 与信号交互，不直接碰 ENet。

signal lobby_changed
signal match_started
signal joined_lobby(mode: String)        # 客户端进入大厅成功（mode: "lobby" / "game"）
signal connection_lost(reason: String)
signal reconnecting(attempt: int)
signal reconnected
signal connection_failed(reason: String)
signal rejected(reason: String)
signal status_changed(text: String)
signal game_closed

enum Role { NONE, HOST, CLIENT }

const PROTOCOL_VERSION := 12
const MAX_PLAYERS := 4
const DEFAULT_PORT := 24567
const SNAPSHOT_INTERVAL := 0.1
const RECONNECT_DELAY := 1.5
const CONNECT_TIMEOUT := 5.0
const IDENTITY_PATH := "user://net_identity.cfg"

var role: int = Role.NONE
var port := DEFAULT_PORT
var host_ip := ""
var listening := false
var my_client_id := 0
var my_slot := -1
var my_kind := "keyboard"
## 大厅状态（主机端权威；客户端收到广播后更新）：
## {players:[{slot, local, client_id, peer_id, kind, joy_device, ready, connected, name}], started, seed, in_game}
var lobby: Dictionary = {"players": [], "started": false, "seed": 0, "in_game": false}
var match_seed := 0
var session_players: Array = []
var local_slots: Array = []
var peer_to_slot: Dictionary = {}
var game_node: Node = null
var snapshot_tx_count := 0
var snapshot_rx_count := 0
var command_tx_count := 0
var command_rx_count := 0
var reconnect_attempts := 0
var last_reject := ""
var last_connection_error := ""

var _local_entries: Array = []
var _remotes: Array = []
var _remote_by_peer: Dictionary = {}
var _next_client_id := 1001
var _want_reconnect := false
var _auto_reconnect := false
var _connecting := false
var _lost_active := false
var _connect_timer := 0.0
var _reconnect_timer := 0.0
var _snapshot_accum := 0.0
var _hello_sent := false
var _saved: Dictionary = {}
var _pending_snapshot: Dictionary = {}
var _epoch := 0
var _drone_send_ms := 0
var _last_drone_vec := Vector2.ZERO
var _last_drone_boost := false
var _last_drone_sent_ms := 0
var _goto_pending := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_load_identity()


# ================================================================ 对外查询

func is_host() -> bool:
	return role == Role.HOST


func is_client() -> bool:
	return role == Role.CLIENT


func is_online() -> bool:
	return role != Role.NONE


func in_game() -> bool:
	return bool(lobby.get("in_game", false)) or game_node != null


func lobby_players() -> Array:
	return lobby.get("players", [])


func local_player_count() -> int:
	var c := 0
	for e in lobby.get("players", []):
		if bool(e.get("local", false)):
			c += 1
	return c


func remote_player_count() -> int:
	var c := 0
	for e in lobby.get("players", []):
		if not bool(e.get("local", false)):
			c += 1
	return c


func host_address_text() -> String:
	return "%s:%d" % [get_local_ip(), port]


func get_local_ip() -> String:
	var best := ""
	for addr in IP.get_local_addresses():
		var a := String(addr)
		if a.contains(":") or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			return a
		if best == "":
			best = a
	return best if best != "" else "127.0.0.1"


func saved_identity() -> Dictionary:
	_load_identity()
	return _saved.duplicate()


func saved_client_id() -> int:
	_load_identity()
	return int(_saved.get("client_id", 0))


func _detect_my_kind() -> String:
	if Input.get_connected_joypads().size() > 0:
		return "gamepad"
	return "keyboard"


# ================================================================ 身份持久化

func _load_identity() -> void:
	_saved = {}
	var cfg := ConfigFile.new()
	if cfg.load(IDENTITY_PATH) == OK:
		_saved = {
			"client_id": int(cfg.get_value("net", "client_id", 0)),
			"host": String(cfg.get_value("net", "host", "")),
			"port": int(cfg.get_value("net", "port", 0)),
		}


func _save_identity() -> void:
	var cfg := ConfigFile.new()
	cfg.load(IDENTITY_PATH)
	cfg.set_value("net", "client_id", my_client_id)
	cfg.set_value("net", "host", host_ip)
	cfg.set_value("net", "port", port)
	cfg.save(IDENTITY_PATH)
	_saved = {"client_id": my_client_id, "host": host_ip, "port": port}


# ================================================================ 生命周期 / 清理

func _reset_peer() -> void:
	_epoch += 1
	_auto_reconnect = false
	_want_reconnect = false
	_connecting = false
	_lost_active = false
	_hello_sent = false
	_connect_timer = 0.0
	_reconnect_timer = 0.0
	var p := multiplayer.multiplayer_peer
	if p != null:
		p.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	role = Role.NONE
	listening = false
	peer_to_slot.clear()
	_remote_by_peer.clear()
	_remotes.clear()
	_local_entries.clear()
	_next_client_id = 1001
	lobby = {"players": [], "started": false, "seed": 0, "in_game": false}
	session_players.clear()
	local_slots.clear()
	match_seed = 0
	my_client_id = 0
	my_slot = -1
	game_node = null
	_pending_snapshot = {}
	_goto_pending = false
	status_changed.emit("")


## 显式退出联机（返回主菜单/离开集结）：
## 主机：通知客户端关闭房间（客户端会自动回主菜单）；客户端：直接断开（不再自动重连）。
func close_room(notify: bool = true) -> void:
	if role == Role.HOST:
		var had_peers: bool = multiplayer.get_peers().size() > 0
		if notify and had_peers:
			_rpc_match_closed.rpc()
		var my_epoch := _epoch
		_auto_reconnect = false
		_want_reconnect = false
		if notify and had_peers:
			await get_tree().create_timer(0.18).timeout
		if _epoch == my_epoch:
			_reset_peer()
	else:
		if role == Role.CLIENT and _want_reconnect and not _auto_reconnect:
			pass
		_reset_peer()


func reset_all() -> void:
	_reset_peer()


# ================================================================ 主机：大厅

## 在集结页开启主机监听。返回 true 表示端口监听成功。
func host_lobby(p_port: int = -1) -> bool:
	_reset_peer()
	port = clampi(p_port if p_port > 0 else GameSettings.get_port(), 1024, 65535)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 16)
	if err != OK:
		last_reject = "无法监听端口 %d（可能被占用）" % port
		status_changed.emit(last_reject)
		return false
	multiplayer.multiplayer_peer = peer
	role = Role.HOST
	listening = true
	my_client_id = 0
	my_slot = -1
	_next_client_id = 1001
	peer_to_slot.clear()
	_remote_by_peer.clear()
	_remotes.clear()
	_local_entries.clear()
	match_seed = 0
	session_players.clear()
	local_slots.clear()
	game_node = null
	lobby = {"players": [], "started": false, "seed": 0, "in_game": false}
	status_changed.emit("已开启局域网主机：%s" % host_address_text())
	return true


## 主机集结页：同步本机本地玩家名单（[{kind, joy_device, ready}]）到大厅并广播。
func publish_local_players(entries: Array) -> void:
	if role != Role.HOST or in_game():
		return
	_local_entries.clear()
	for e in entries:
		_local_entries.append({"kind": String(e.get("kind", "keyboard")), "joy_device": int(e.get("joy_device", -1)), "ready": bool(e.get("ready", false))})
	_host_rebuild()


func _host_rebuild() -> void:
	var out: Array = []
	var idx := 0
	for e in _local_entries:
		if idx >= MAX_PLAYERS:
			break
		out.append({
			"slot": idx,
			"local": true,
			"client_id": 0,
			"peer_id": 1,
			"kind": String(e.get("kind", "keyboard")),
			"joy_device": int(e.get("joy_device", -1)),
			"ready": bool(e.get("ready", false)),
			"connected": true,
			"name": "本地玩家",
		})
		idx += 1
	for r in _remotes:
		if idx >= MAX_PLAYERS:
			break
		var rr: Dictionary = (r as Dictionary).duplicate(true)
		rr["slot"] = idx
		out.append(rr)
		idx += 1
	lobby["players"] = out
	_broadcast_lobby()
	lobby_changed.emit()


func _broadcast_lobby() -> void:
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		_rpc_lobby_state.rpc(lobby)


func _find_remote_index(client_id: int) -> int:
	for i in range(_remotes.size()):
		if int((_remotes[i] as Dictionary).get("client_id", 0)) == client_id:
			return i
	return -1


func _find_remote_by_peer(peer_id: int) -> int:
	for i in range(_remotes.size()):
		if int((_remotes[i] as Dictionary).get("peer_id", 0)) == peer_id:
			return i
	return -1


# ================================================================ 主机：开始对局 / 快照

## 主机在集结页点击开战/全部准备完成：按大厅顺序生成整局玩家名单（本地玩家 + 远程玩家），
## 广播 start_match，然后切换 game 场景（客户端收到后同样切换）。
func host_start_match(p_seed: int = 0) -> bool:
	if role != Role.HOST:
		return false
	var entries: Array = lobby.get("players", [])
	if entries.size() < 2:
		return false
	session_players.clear()
	local_slots.clear()
	peer_to_slot.clear()
	for i in range(entries.size()):
		var e: Dictionary = entries[i]
		var local := bool(e.get("local", false))
		var info := {
			"kind": String(e.get("kind", "keyboard")),
			"joy_device": int(e.get("joy_device", -1)) if local else -1,
			"name": GameConst.player_name(i),
			"color": GameConst.player_color(i),
			"local": local,
			"client_id": int(e.get("client_id", 0)),
			"peer_id": int(e.get("peer_id", 1)) if local else int(e.get("peer_id", 0)),
		}
		session_players.append(info)
		if local:
			local_slots.append(i)
		elif int(info["peer_id"]) > 0:
			peer_to_slot[int(info["peer_id"])] = i
	var seed_val: int = p_seed if p_seed != 0 else (randi() & 0x7fffffff)
	match_seed = seed_val
	lobby["started"] = true
	lobby["in_game"] = true
	lobby["seed"] = seed_val
	lobby["players"] = session_players.duplicate(true)
	Session.configure_match(session_players, match_seed, local_slots, true, "host", 0, -1)
	if multiplayer.get_peers().size() > 0:
		_rpc_start_match.rpc({"players": session_players, "seed": match_seed, "version": PROTOCOL_VERSION})
	status_changed.emit("对局开始：%d 名玩家（本地 %d / 远程 %d）" % [session_players.size(), local_slots.size(), session_players.size() - local_slots.size()])
	match_started.emit()
	_goto_scene("res://scenes/game.tscn")
	return true


## 主机重开一局（结算后「再来一局」）：保留玩家与种子，广播客户端一起重载 game 场景。
func host_restart_match() -> void:
	if role != Role.HOST:
		return
	_auto_reconnect = false
	_want_reconnect = false
	if multiplayer.get_peers().size() > 0:
		_rpc_restart_match.rpc({"players": session_players, "seed": match_seed, "version": PROTOCOL_VERSION})
	Session.configure_match(session_players, match_seed, local_slots, true, "host", 0, -1)
	_goto_scene("res://scenes/game.tscn")


func _host_broadcast_snapshot() -> void:
	if role != Role.HOST or game_node == null or not is_instance_valid(game_node):
		return
	if not game_node.has_method("net_capture_snapshot"):
		return
	var snap: Dictionary = game_node.net_capture_snapshot()
	if snap.is_empty():
		return
	snapshot_tx_count += 1
	_rpc_snapshot.rpc(snap)


## 游戏节点（GameManager）注册/注销：Net 用它抓快照（主机）与应用快照（客户端）。
func attach_game(node: Node) -> void:
	game_node = node
	_snapshot_accum = 0.0
	_goto_pending = false
	if role == Role.HOST:
		lobby["in_game"] = true
		lobby["started"] = true
		lobby["seed"] = match_seed
	elif role == Role.CLIENT:
		_want_reconnect = true
		_auto_reconnect = true
		_lost_active = false
		_connecting = false
		reconnect_attempts = 0
		if not _pending_snapshot.is_empty() and node.has_method("net_apply_snapshot"):
			var s: Dictionary = _pending_snapshot
			_pending_snapshot = {}
			node.net_apply_snapshot(s)
	status_changed.emit("")


func on_game_exit(node: Node) -> void:
	if game_node == node:
		game_node = null


# ================================================================ 主机：指令执行

## 主机 RPC：客户端发来的游戏指令（仅接受该 peer 自己席位的指令）。
@rpc("any_peer", "call_remote", "reliable")
func _rpc_command(cmd: String, args: Array) -> void:
	if role != Role.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not peer_to_slot.has(sender):
		return
	var slot: int = int(peer_to_slot[sender])
	if game_node == null or not is_instance_valid(game_node):
		return
	if not game_node.has_method("net_execute_command"):
		return
	command_tx_count += 1
	command_rx_count += 1
	game_node.net_execute_command(slot, cmd, args)


## 客户端 → 主机：转发一条游戏指令。
func send_command(cmd: String, args: Array = []) -> void:
	if role != Role.CLIENT:
		return
	if not _peer_connected():
		return
	command_tx_count += 1
	_rpc_command.rpc(cmd, args)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_drone_input(vec: Vector2, boost: bool) -> void:
	if role != Role.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not peer_to_slot.has(sender):
		return
	var slot: int = int(peer_to_slot[sender])
	if game_node != null and is_instance_valid(game_node) and game_node.has_method("net_execute_drone_input"):
		game_node.net_execute_drone_input(slot, vec, boost)


## 客户端 → 主机：远控无人机转向/加速（PlayerRig 每帧调用；按变化+节流发送）。
func send_drone_input(vec: Vector2, boost: bool) -> void:
	if role != Role.CLIENT or not _peer_connected():
		return
	var now := Time.get_ticks_msec()
	var changed: bool = vec.distance_to(_last_drone_vec) > 0.05 or boost != _last_drone_boost
	if not changed and now - _last_drone_sent_ms < 120:
		return
	if now - _last_drone_sent_ms < 45 and not changed:
		return
	_last_drone_vec = vec
	_last_drone_boost = boost
	_last_drone_sent_ms = now
	_rpc_drone_input.rpc(vec, boost)


## 主机 → 全部客户端：HUD 提示文字（按玩家）。
func broadcast_hint(player_index: int, text: String) -> void:
	if role == Role.HOST and multiplayer.get_peers().size() > 0 and text != "":
		_rpc_hint.rpc(player_index, text)


## 主机 → 全部客户端：瞬时特效（爆炸等）。
func broadcast_fx(kind: String, data: Dictionary) -> void:
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		_rpc_fx.rpc(kind, data)


# ================================================================ 客户端：连接 / 重连

## 主菜单「加入游戏」：连接主机。成功后收到 welcome 会进入大厅（join_screen）或直接恢复对局。
func join_game(p_ip: String, p_port: int, p_kind: String = "") -> void:
	_reset_peer()
	host_ip = p_ip.strip_edges()
	port = clampi(p_port, 1024, 65535)
	role = Role.CLIENT
	my_kind = p_kind if p_kind != "" else _detect_my_kind()
	_auto_reconnect = false
	_want_reconnect = false
	_connecting = true
	_hello_sent = false
	_connect_timer = 0.0
	reconnect_attempts = 0
	last_reject = ""
	last_connection_error = ""
	_load_identity()
	_start_client_peer()


func _start_client_peer() -> void:
	if role != Role.CLIENT:
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host_ip, port)
	if err != OK:
		_connecting = false
		_on_connection_failed()
		return
	multiplayer.multiplayer_peer = peer
	_connecting = true
	_hello_sent = false
	_connect_timer = 0.0


func _close_peer_keep_role() -> void:
	var p := multiplayer.multiplayer_peer
	if p != null:
		p.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _peer_connected() -> bool:
	var p := multiplayer.multiplayer_peer
	if p == null:
		return false
	if p.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	if role == Role.CLIENT:
		return multiplayer.get_peers().size() > 0
	return true


func _on_connected_to_server() -> void:
	if role != Role.CLIENT:
		return
	_connecting = false
	_connect_timer = 0.0
	var cid := 0
	if String(_saved.get("host", "")) == host_ip and int(_saved.get("port", -1)) == port:
		cid = int(_saved.get("client_id", 0))
	_hello_sent = true
	_rpc_hello.rpc({"client_id": cid, "kind": my_kind, "version": PROTOCOL_VERSION})


func _on_connection_failed() -> void:
	if role != Role.CLIENT:
		return
	_connecting = false
	_hello_sent = false
	if _auto_reconnect and _want_reconnect:
		_close_peer_keep_role()
		_reconnect_timer = RECONNECT_DELAY
		return
	last_connection_error = "连接失败：请检查 IP/端口、主机是否开启多人模式与防火墙"
	connection_failed.emit(last_connection_error)
	_reset_peer()


func _on_server_disconnected() -> void:
	if role != Role.CLIENT:
		return
	_handle_client_lost("与主机的连接已断开")


func _handle_client_lost(reason: String) -> void:
	if role != Role.CLIENT or _lost_active:
		return
	_lost_active = true
	_connecting = false
	_hello_sent = false
	_close_peer_keep_role()
	connection_lost.emit(reason)
	if _auto_reconnect and _want_reconnect:
		_reconnect_timer = 0.25
		reconnect_attempts = 0
		status_changed.emit("连接中断，正在使用 ID %d 重连…" % my_client_id)
		reconnecting.emit(0)
	else:
		_lost_active = false
		_reset_peer()


## 客户端在大厅里切换准备（加入后默认未准备；由本人按键/点击切换）。
func client_set_ready(ready: bool) -> void:
	if role != Role.CLIENT:
		return
	if not _peer_connected():
		return
	_rpc_client_ready.rpc(my_client_id, ready)
	# 乐观更新本地大厅显示（主机随后会广播权威大厅状态）
	for e in lobby.get("players", []):
		if int((e as Dictionary).get("client_id", 0)) == my_client_id and not bool((e as Dictionary).get("local", false)):
			(e as Dictionary)["ready"] = ready
	lobby_changed.emit()


func client_toggle_ready() -> bool:
	for e in lobby.get("players", []):
		if int((e as Dictionary).get("client_id", 0)) == my_client_id and not bool((e as Dictionary).get("local", false)):
			var next: bool = not bool((e as Dictionary).get("ready", false))
			client_set_ready(next)
			return next
	client_set_ready(true)
	return true


## 客户端主动离开大厅/对局（返回主菜单）。
func client_leave_lobby() -> void:
	if role == Role.CLIENT and _peer_connected():
		_rpc_client_leave.rpc(my_client_id)
	_reset_peer()


# ================================================================ 大厅 RPC（主机处理）

@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(payload: Dictionary) -> void:
	if role != Role.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	if int(payload.get("version", 0)) != PROTOCOL_VERSION:
		_rpc_rejected.rpc_id(sender, "版本不一致：请使用同一版本的游戏")
		return
	var want_cid: int = int(payload.get("client_id", 0))
	var kind := String(payload.get("kind", "keyboard"))
	if kind != "gamepad":
		kind = "keyboard"
	# ---- 对局进行中：仅允许凭原 client_id 找回原席位（断线重连）----
	if in_game() and session_players.size() > 0:
		var slot := -1
		for i in range(session_players.size()):
			var info: Dictionary = session_players[i]
			if not bool(info.get("local", false)) and int(info.get("client_id", 0)) == want_cid and want_cid > 0:
				slot = i
				break
		if slot < 0:
			_rpc_rejected.rpc_id(sender, "对局进行中：请使用原分配的联机 ID 重连")
			return
		var prev_peer: int = int(session_players[slot].get("peer_id", 0))
		if prev_peer > 0 and prev_peer != sender:
			peer_to_slot.erase(prev_peer)
		session_players[slot]["peer_id"] = sender
		session_players[slot]["kind"] = kind
		peer_to_slot[sender] = slot
		for e in lobby.get("players", []):
			if int((e as Dictionary).get("slot", -1)) == slot:
				(e as Dictionary)["peer_id"] = sender
				(e as Dictionary)["connected"] = true
				(e as Dictionary)["kind"] = kind
		_rpc_welcome.rpc_id(sender, {
			"ok": true,
			"mode": "game",
			"client_id": want_cid,
			"slot": slot,
			"players": session_players,
			"seed": match_seed,
			"lobby": lobby,
		})
		if game_node != null and is_instance_valid(game_node) and game_node.has_method("net_capture_snapshot"):
			_rpc_snapshot.rpc_id(sender, game_node.net_capture_snapshot())
		status_changed.emit("玩家 ID %d 已重连（席位 %d）" % [want_cid, slot + 1])
		return
	# ---- 大厅：可随时加入（加入后未准备，由本人再确认准备）----
	var existing := _find_remote_index(want_cid) if want_cid > 0 else -1
	var cid := want_cid
	if existing >= 0:
		# 用原 ID 回到大厅（同 ID 重连）：恢复原席位
		var entry: Dictionary = _remotes[existing]
		entry["peer_id"] = sender
		entry["kind"] = kind
		entry["connected"] = true
		entry["ready"] = false
		_remote_by_peer[sender] = cid
	else:
		if _local_entries.size() + _remotes.size() >= MAX_PLAYERS:
			_rpc_rejected.rpc_id(sender, "房间已满（最多 %d 人）" % MAX_PLAYERS)
			return
		if cid <= 0 or cid >= _next_client_id and _remote_used_id(cid):
			cid = _next_client_id
		if cid >= _next_client_id:
			_next_client_id = cid + 1
		_remotes.append({
			"slot": 0,
			"local": false,
			"client_id": cid,
			"peer_id": sender,
			"kind": kind,
			"joy_device": -1,
			"ready": false,
			"connected": true,
			"name": "远程玩家",
		})
		_remote_by_peer[sender] = cid
	_host_rebuild()
	_rpc_welcome.rpc_id(sender, {"ok": true, "mode": "lobby", "client_id": cid, "slot": -1, "lobby": lobby, "seed": 0})
	status_changed.emit("玩家 ID %d 已加入大厅（未准备）" % cid)


func _remote_used_id(cid: int) -> bool:
	return _find_remote_index(cid) >= 0


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_ready(client_id: int, ready: bool) -> void:
	if role != Role.HOST or in_game():
		return
	var sender := multiplayer.get_remote_sender_id()
	var idx := _find_remote_index(client_id)
	if idx < 0:
		return
	if int((_remotes[idx] as Dictionary).get("peer_id", 0)) != sender:
		return
	_remotes[idx]["ready"] = ready
	_host_rebuild()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_leave(client_id: int) -> void:
	if role != Role.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	var idx := _find_remote_index(client_id)
	if idx < 0:
		return
	if int((_remotes[idx] as Dictionary).get("peer_id", 0)) != sender:
		return
	if in_game():
		return
	_remotes.remove_at(idx)
	_remote_by_peer.erase(sender)
	_host_rebuild()


# ================================================================ 客户端收到的 RPC（authority = 主机）

@rpc("authority", "call_remote", "reliable")
func _rpc_welcome(payload: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	if not bool(payload.get("ok", false)):
		return
	my_client_id = int(payload.get("client_id", 0))
	_lost_active = false
	_connecting = false
	_connect_timer = 0.0
	reconnect_attempts = 0
	_auto_reconnect = true
	_want_reconnect = true
	last_reject = ""
	_save_identity()
	var mode := String(payload.get("mode", "lobby"))
	if mode == "game":
		var plist: Array = payload.get("players", [])
		var seed_val: int = int(payload.get("seed", 0))
		var slot: int = int(payload.get("slot", -1))
		match_seed = seed_val
		session_players = plist.duplicate(true)
		my_slot = slot
		local_slots = [slot]
		lobby = payload.get("lobby", lobby)
		lobby["in_game"] = true
		lobby["started"] = true
		lobby["seed"] = seed_val
		Session.configure_match(session_players, match_seed, local_slots, true, "client", my_client_id, my_slot)
		var in_game_scene: bool = get_tree().current_scene != null and String(get_tree().current_scene.scene_file_path) == "res://scenes/game.tscn"
		if in_game_scene and game_node != null and is_instance_valid(game_node) and game_node.get("players") != null and game_node.players.size() == session_players.size():
			# 对局中断线后重连回同一局：保留场景，继续收快照
			if game_node.has_method("net_on_reconnected"):
				game_node.net_on_reconnected()
			reconnected.emit()
			status_changed.emit("已重连（ID %d）" % my_client_id)
		else:
			joined_lobby.emit("game")
			if not _goto_pending:
				_goto_scene("res://scenes/game.tscn")
	elif mode == "lobby":
		lobby = payload.get("lobby", lobby)
		my_slot = -1
		match_seed = 0
		session_players.clear()
		local_slots.clear()
		var in_join: bool = get_tree().current_scene != null and String(get_tree().current_scene.scene_file_path) == "res://scenes/join_screen.tscn"
		joined_lobby.emit("lobby")
		lobby_changed.emit()
		if not in_join and not _goto_pending:
			_goto_scene("res://scenes/join_screen.tscn")
		status_changed.emit("已加入大厅 · 你的联机 ID：%d（未准备）" % my_client_id)
	else:
		_reset_peer()


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	if role != Role.CLIENT:
		return
	last_reject = reason
	last_connection_error = reason
	_auto_reconnect = false
	_want_reconnect = false
	_connecting = false
	rejected.emit(reason)
	_reset_peer()


@rpc("authority", "call_remote", "reliable")
func _rpc_lobby_state(new_lobby: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	lobby = new_lobby
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_start_match(payload: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	var plist: Array = payload.get("players", [])
	var seed_val: int = int(payload.get("seed", 0))
	var slot := -1
	for i in range(plist.size()):
		if int((plist[i] as Dictionary).get("client_id", 0)) == my_client_id and my_client_id > 0:
			slot = i
			break
	if slot < 0:
		return
	match_seed = seed_val
	session_players = plist.duplicate(true)
	my_slot = slot
	local_slots = [slot]
	lobby["started"] = true
	lobby["in_game"] = true
	lobby["seed"] = seed_val
	lobby["players"] = session_players.duplicate(true)
	_auto_reconnect = true
	_want_reconnect = true
	_lost_active = false
	_connecting = false
	reconnect_attempts = 0
	Session.configure_match(session_players, match_seed, local_slots, true, "client", my_client_id, my_slot)
	match_started.emit()
	if not _goto_pending:
		_goto_scene("res://scenes/game.tscn")


@rpc("authority", "call_remote", "reliable")
func _rpc_restart_match(payload: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	var plist: Array = payload.get("players", session_players)
	var seed_val: int = int(payload.get("seed", match_seed))
	session_players = plist.duplicate(true)
	match_seed = seed_val
	local_slots = [my_slot] if my_slot >= 0 else local_slots
	Session.configure_match(session_players, match_seed, local_slots, true, "client", my_client_id, my_slot)
	lobby["started"] = true
	lobby["in_game"] = true
	_auto_reconnect = true
	_want_reconnect = true
	_lost_active = false
	_connecting = false
	_pending_snapshot = {}
	_goto_scene("res://scenes/game.tscn")


@rpc("authority", "call_remote", "reliable")
func _rpc_match_closed() -> void:
	if role != Role.CLIENT:
		return
	_auto_reconnect = false
	_want_reconnect = false
	game_closed.emit()
	_reset_peer()
	Session.reset()
	if get_tree().current_scene == null or String(get_tree().current_scene.scene_file_path) != "res://scenes/main_menu.tscn":
		_goto_scene("res://scenes/main_menu.tscn")


@rpc("authority", "call_remote", "reliable")
func _rpc_snapshot(snap: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	snapshot_rx_count += 1
	if game_node != null and is_instance_valid(game_node) and game_node.has_method("net_apply_snapshot"):
		game_node.net_apply_snapshot(snap)
	else:
		_pending_snapshot = snap


@rpc("authority", "call_remote", "reliable")
func _rpc_hint(player_index: int, text: String) -> void:
	if role != Role.CLIENT:
		return
	if game_node != null and is_instance_valid(game_node) and game_node.has_method("net_apply_hint"):
		game_node.net_apply_hint(player_index, text)


@rpc("authority", "call_remote", "reliable")
func _rpc_fx(kind: String, data: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	if game_node != null and is_instance_valid(game_node) and game_node.has_method("net_apply_fx"):
		game_node.net_apply_fx(kind, data)


# ================================================================ 连接信号（主机）

func _on_peer_connected(peer_id: int) -> void:
	if role == Role.CLIENT:
		return
	# 主机：等待对方 _rpc_hello；peer_id 暂不映射席位
	if role == Role.HOST:
		status_changed.emit("有客户端连接（等待 hello）…")


func _on_peer_disconnected(peer_id: int) -> void:
	if role == Role.HOST:
		var slot: int = int(peer_to_slot.get(peer_id, -1))
		if slot >= 0:
			peer_to_slot.erase(peer_id)
			if in_game() and slot < session_players.size():
				# 对局中断线：保留玩家席位与 client_id，等待其用同一 ID 重连
				session_players[slot]["peer_id"] = 0
				for e in lobby.get("players", []):
					if int((e as Dictionary).get("slot", -1)) == slot:
						(e as Dictionary)["peer_id"] = 0
						(e as Dictionary)["connected"] = false
				status_changed.emit("玩家 ID %d 断线（保留席位等待重连）" % int(session_players[slot].get("client_id", 0)))
				lobby_changed.emit()
			return
		# 大厅阶段：移除退出的远程玩家
		var idx := _find_remote_by_peer(peer_id)
		if idx >= 0:
			var cid: int = int((_remotes[idx] as Dictionary).get("client_id", 0))
			_remotes.remove_at(idx)
			_remote_by_peer.erase(peer_id)
			if not in_game():
				_host_rebuild()
				status_changed.emit("玩家 ID %d 离开大厅" % cid)
		return
	if role == Role.CLIENT and peer_id == 1:
		_handle_client_lost("与主机的连接已断开")


# ================================================================ 每帧：快照广播 / 断线重连

func _process(delta: float) -> void:
	if role == Role.HOST:
		if game_node == null or not is_instance_valid(game_node):
			return
		if not in_game():
			return
		if multiplayer.get_peers().size() <= 0:
			return
		_snapshot_accum += delta
		if _snapshot_accum >= SNAPSHOT_INTERVAL:
			_snapshot_accum = 0.0
			_host_broadcast_snapshot()
		return
	if role != Role.CLIENT:
		return
	# 连接超时处理
	if _connecting:
		_connect_timer += delta
		if _connect_timer >= CONNECT_TIMEOUT:
			_connecting = false
			_close_peer_keep_role()
			if _auto_reconnect and _want_reconnect:
				_reconnect_timer = RECONNECT_DELAY
			else:
				last_connection_error = "连接超时：请检查 IP/端口与主机是否开启多人模式"
				connection_failed.emit(last_connection_error)
				_reset_peer()
		return
	# 断线自动重连（保留 role/lobby/game_node，用同一 client_id）
	if _auto_reconnect and _want_reconnect and not _peer_connected():
		_reconnect_timer -= delta
		if _reconnect_timer <= 0.0:
			reconnect_attempts += 1
			reconnecting.emit(reconnect_attempts)
			status_changed.emit("正在重连（第 %d 次）· ID %d" % [reconnect_attempts, my_client_id])
			_reconnect_timer = RECONNECT_DELAY
			_lost_active = true
			_start_client_peer()


func _goto_scene(path: String) -> void:
	if _goto_pending:
		return
	_goto_pending = true
	call_deferred("_do_goto_scene", path)


func _do_goto_scene(path: String) -> void:
	_goto_pending = false
	if get_tree() == null:
		return
	if get_tree().paused:
		get_tree().paused = false
	if get_tree().current_scene != null and String(get_tree().current_scene.scene_file_path) == path:
		return
	get_tree().change_scene_to_file(path)
