extends SceneTree
## 十二阶段：局域网联机端到端自检【主机端】。
## 用法（两个终端 / 两个进程，先后启动）：
##   godot --headless --path <项目> --script res://tests/lan_selftest_host.gd
##   godot --headless --path <项目> --script res://tests/lan_selftest_client.gd
## 覆盖：集结页开启多人监听 → 本地玩家加入并准备 → 客户端加入（分配 ID）→ 客户端准备 → 倒计时开战 →
## 双端进入 game、主机本地/远程分屏控制权 → 主机建弩炮同步到客户端 → 客户端指令在主机执行（建弩炮 Lv1 / 聚集指派）→
## 客户端模拟断线并自动用同一 ID 重连 → 重连后继续指令（Lv2）与快照 → 主机返回主菜单 → 客户端回主菜单。
## 通过输出 [HOST] ... OK 行与退出码判定。仅用于手动/自动化联机验收，不并入 smoke_test。

const PORT := 34990
const Session = preload("res://scripts/core/game_session.gd")

var _had_settings := false
var _settings_bak := PackedByteArray()
var _flags := {"reconnected": false, "remote_joined": false}


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	print("[HOST] ", s)


func _wait_for(cond: Callable, timeout: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await create_timer(0.08).timeout
	return bool(cond.call())


func _chop_count(st: PlayerState) -> int:
	var n := 0
	for w in st.workers:
		if is_instance_valid(w) and w.is_chopping():
			n += 1
	return n


func _backup_settings() -> void:
	_had_settings = FileAccess.file_exists(GameSettings.SETTINGS_PATH)
	_settings_bak = FileAccess.get_file_as_bytes(GameSettings.SETTINGS_PATH) if _had_settings else PackedByteArray()


func _restore_settings() -> void:
	if _had_settings:
		var f := FileAccess.open(GameSettings.SETTINGS_PATH, FileAccess.WRITE)
		if f:
			f.store_buffer(_settings_bak)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.SETTINGS_PATH))


func _finish(code: int) -> void:
	_restore_settings()
	quit(code)


func _run() -> void:
	_backup_settings()
	# 仅测试：把设置写为「默认开启多人 + 监听 34990」，由集结页 _ready 自动开启主机监听。
	var cfg: Dictionary = GameSettings.load_all()
	cfg["multiplayer"] = true
	cfg["port"] = PORT
	GameSettings.save_all(cfg)
	change_scene_to_file("res://scenes/join_screen.tscn")
	await process_frame
	await process_frame
	await create_timer(0.5).timeout
	var js = current_scene
	if js == null or js.name != "JoinScreen":
		_log("FAIL join screen not loaded")
		_finish(1)
		return
	var net = root.get_node_or_null("Net")
	if net == null or not net.is_host() or not net.listening or net.port != PORT:
		_log("FAIL host not listening: %s" % (net.last_reject if net != null else "Net null"))
		_finish(1)
		return
	net.status_changed.connect(func(text: String) -> void:
		if text.find("已重连") >= 0:
			_flags["reconnected"] = true
		_log("STATUS " + text))
	_log("HOST_LISTENING port=%d ip=%s" % [net.port, net.get_local_ip()])
	# 主机本地键盘玩家：第一次加入，第二次准备
	js._local_press("keyboard", -1)
	await process_frame
	js._local_press("keyboard", -1)
	await process_frame
	_log("HOST_LOCAL_READY roster=%d" % js.roster.entries.size())
	# 等待远程客户端加入
	var got_remote: bool = await _wait_for(func() -> bool: return net.remote_player_count() >= 1, 25.0)
	if not got_remote:
		_log("FAIL remote client never joined")
		_finish(1)
		return
	var remote_entry: Dictionary = {}
	for e in net.lobby_players():
		if not bool(e.get("local", false)):
			remote_entry = e
	var remote_id: int = int(remote_entry.get("client_id", 0))
	_log("HOST_SEES_REMOTE id=%d kind=%s lobby=%d" % [remote_id, String(remote_entry.get("kind", "")), net.lobby_players().size()])
	var all_ready: bool = await _wait_for(func() -> bool:
		var pl: Array = net.lobby_players()
		if pl.size() < 2:
			return false
		for e in pl:
			if not bool(e.get("ready", false)):
				return false
		return true, 15.0)
	if not all_ready:
		_log("FAIL not all ready: %s" % str(net.lobby_players()))
		_finish(1)
		return
	_log("HOST_ALL_READY")
	var in_game: bool = await _wait_for(func() -> bool:
		return current_scene != null and String(current_scene.scene_file_path).ends_with("game.tscn") and current_scene.players.size() == 2, 12.0)
	if not in_game:
		_log("FAIL game scene not reached: %s" % (str(current_scene) if current_scene != null else "null"))
		_finish(1)
		return
	var game = current_scene
	await create_timer(0.8).timeout
	_log("HOST_IN_GAME players=%d local_slots=%s can_control=%s" % [game.players.size(), str(Session.local_slots), str([game.rigs[0].is_local_control, game.rigs[1].is_local_control])])
	if not game.rigs[0].is_local_control or game.rigs[1].is_local_control:
		_log("FAIL host control flags wrong")
		_finish(1)
		return
	# 测试便利：给远程玩家 P2 足够资源与弩炮科技（正常对局靠其自行研究）；让客户端能发建弩炮指令
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	p1.research["ballista"] = "done"
	p1._refresh_research_states()
	p1.add_resource("wood", 900)
	p1.add_resource("iron", 900)
	p1.add_resource("copper", 900)
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 500)
	p0.add_resource("iron", 500)
	p0.add_resource("copper", 500)
	# 测试便利：先让远程玩家现有 NPC 全部闲置，便于确定性验证「客户端选中林场 → 主机指派 1 名砍树」
	for w in p1.workers:
		if is_instance_valid(w):
			w.stop()
	await create_timer(0.3).timeout
	# 主机本地操作：建弩炮 Lv1（快照应同步到客户端）
	game.build_ballista(0)
	_log("HOST_BUILT_P0 level=%d" % p0.ballista_level)
	# 等待客户端指令：建 P2 弩炮 Lv1（command 1）与选中林场指派（command 2）
	var cmd_build: bool = await _wait_for(func() -> bool: return p1.ballista_level >= 1 and net.command_rx_count >= 1, 15.0)
	_log("HOST_RECV_BUILD %s p1_level=%d cmd_rx=%d" % ["OK" if cmd_build else "FAIL", p1.ballista_level, net.command_rx_count])
	if not cmd_build:
		_finish(1)
		return
	var cmd_gather: bool = await _wait_for(func() -> bool: return net.command_rx_count >= 2 and _chop_count(p1) >= 1, 12.0)
	await create_timer(0.4).timeout
	_log("HOST_RECV_GATHER %s cmd_rx=%d p1_chop=%d workers=%d" % ["OK" if cmd_gather else "FAIL", net.command_rx_count, _chop_count(p1), p1.workers.size()])
	if not cmd_gather:
		_finish(1)
		return
	# 等客户端先收到若干快照后模拟断线
	var snap_ok: bool = await _wait_for(func() -> bool: return net.snapshot_tx_count >= 12, 8.0)
	_log("HOST_SNAPSHOTS tx=%d" % net.snapshot_tx_count)
	var wait_reconn: bool = await _wait_for(func() -> bool: return bool(_flags["reconnected"]), 25.0)
	# 额外确认：同 client_id 仍占原席位（session_players[1]）且 peer 已重新映射
	await create_timer(0.5).timeout
	var seat_ok := false
	if net.session_players.size() == 2:
		seat_ok = int(net.session_players[1].get("client_id", 0)) == remote_id and int(net.session_players[1].get("peer_id", 0)) > 0
	_log("HOST_RECONNECT %s reconnected_flag=%s seat_ok=%s client_id=%d cmd_rx=%d" % ["OK" if wait_reconn and seat_ok else "FAIL", str(_flags["reconnected"]), str(seat_ok), remote_id, net.command_rx_count])
	if not (wait_reconn and seat_ok):
		_finish(1)
		return
	# 重连后客户端再发建弩炮 Lv2 指令：证明同一 ID 重连后仍可操作原席位
	var cmd_after: bool = await _wait_for(func() -> bool: return p1.ballista_level >= 2 and net.command_rx_count >= 3, 15.0)
	_log("HOST_CMD_AFTER_RECONNECT %s p1_level=%d cmd_rx=%d" % ["OK" if cmd_after else "FAIL", p1.ballista_level, net.command_rx_count])
	if not cmd_after:
		_finish(1)
		return
	# 主机返回主菜单（应通知客户端关闭房间一起回主菜单）
	await create_timer(0.5).timeout
	game._return_to_menu()
	var menu_ok: bool = await _wait_for(func() -> bool:
		return current_scene != null and String(current_scene.scene_file_path).ends_with("main_menu.tscn") and net.role == net.Role.NONE, 10.0)
	_log("HOST_RETURNED_MENU %s net_role=%d" % ["OK" if menu_ok else "FAIL", net.role])
	if menu_ok:
		_log("HOST_ALL_OK")
	await create_timer(1.0).timeout
	_finish(0 if menu_ok else 1)
