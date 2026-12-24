extends SceneTree
## 十二阶段：局域网联机端到端自检【客户端】。
## 需先启动主机：godot --headless --path <项目> --script res://tests/lan_selftest_host.gd
## 再启动本脚本：godot --headless --path <项目> --script res://tests/lan_selftest_client.gd
## 覆盖：主菜单「加入游戏」浮层输入 IP/端口 → 连接大厅（分配 ID、默认未准备）→ 准备 → 进入对局 →
## 远程玩家分屏只读 / 本机席位受控 → 主机快照同步弩炮 → 本机指令（建弩炮 Lv1 / 选中林场指派）→
## 模拟断线自动用同一 ID 重连 → 重连后指令（Lv2）成功 → 主机关房回主菜单。

const PORT := 34990
const Session = preload("res://scripts/core/game_session.gd")

var _flags := {"reconnected": false}
var _client_id := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	print("[CLIENT] ", s)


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


func _run() -> void:
	var net = root.get_node_or_null("Net")
	if net == null:
		_log("FAIL Net null")
		quit(1)
		return
	net.reconnected.connect(func() -> void:
		_flags["reconnected"] = true
		_log("SIGNAL reconnected"))
	# —— 主菜单「加入游戏」：输入 IP / 端口 → 加入 ——
	change_scene_to_file("res://scenes/main_menu.tscn")
	await process_frame
	await process_frame
	await create_timer(0.3).timeout
	var menu = current_scene
	if menu == null or menu.name != "MainMenu":
		_log("FAIL main menu not loaded")
		quit(1)
		return
	menu._input_ready_at = 0
	menu._open_join()
	await process_frame
	if not menu.join_overlay.visible:
		_log("FAIL join overlay not visible")
		quit(1)
		return
	menu.join_ip_edit.text = "127.0.0.1"
	menu.join_port_edit.text = str(PORT)
	if menu._join_kind != "keyboard":
		menu._on_join_device_pressed()
	menu._on_join_confirm_pressed()
	_log("CLIENT_CONNECTING 127.0.0.1:%d" % PORT)
	var in_lobby: bool = await _wait_for(func() -> bool:
		return net.is_client() and net.my_client_id > 0 and current_scene != null and String(current_scene.scene_file_path).ends_with("join_screen.tscn"), 15.0)
	if not in_lobby:
		_log("FAIL join lobby: err=%s reject=%s role=%d" % [net.last_connection_error, net.last_reject, net.role])
		quit(1)
		return
	await create_timer(0.4).timeout
	var js = current_scene
	_client_id = int(net.my_client_id)
	_log("CLIENT_IN_LOBBY id=%d slot=%d remote_ui=%s mp_row_visible=%s players=%d" % [_client_id, net.my_slot, str(js._is_remote), str(js.mp_row.visible), net.lobby_players().size()])
	if not js._is_remote or js.mp_row.visible or _client_id <= 0:
		_log("FAIL lobby ui/id")
		quit(1)
		return
	# 等主机本地玩家也加入后，切换准备
	await _wait_for(func() -> bool: return net.lobby_players().size() >= 2, 12.0)
	js._remote_toggle_ready()
	_log("CLIENT_TOGGLED_READY")
	var in_game: bool = await _wait_for(func() -> bool:
		return current_scene != null and String(current_scene.scene_file_path).ends_with("game.tscn") and current_scene.players.size() == 2, 14.0)
	if not in_game:
		_log("FAIL game scene not reached: %s" % (str(current_scene) if current_scene != null else "null"))
		quit(1)
		return
	var game = current_scene
	await create_timer(0.8).timeout
	_log("CLIENT_IN_GAME players=%d local_slots=%s control=%s my_slot=%d" % [game.players.size(), str(Session.local_slots), str([game.rigs[0].is_local_control, game.rigs[1].is_local_control]), Session.my_slot])
	if Session.local_slots != [1] or game.rigs[0].is_local_control or not game.rigs[1].is_local_control:
		_log("FAIL client control flags")
		quit(1)
		return
	# 1) 主机快照：P1（主机玩家）弩炮 Lv1 同步到客户端
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	var p0_synced: bool = await _wait_for(func() -> bool: return p0.ballista_level >= 1 and p0.ballista_nodes.size() >= 1, 14.0)
	_log("CLIENT_P0_BALLISTA_SYNC %s level=%d" % ["OK" if p0_synced else "FAIL", p0.ballista_level])
	if not p0_synced:
		quit(1)
		return
	# 2) 客户端指令：给 P2 建弩炮 Lv1（客户端本地无模拟，必须由主机执行并快照回来）
	var can_build: bool = await _wait_for(func() -> bool: return p1.tech_done("ballista") and p1.get_resource("wood") >= 100, 10.0)
	game.build_ballista(1)
	var built: bool = await _wait_for(func() -> bool: return p1.ballista_level >= 1 and p1.ballista_nodes.size() >= 1, 14.0)
	_log("CLIENT_CMD_BUILD_OK %s level=%d" % ["OK" if built else "FAIL", p1.ballista_level])
	if not (can_build and built):
		quit(1)
		return
	# 3) 客户端指令：光标选中自己的林场后点击 → 主机指派 1 名 NPC 砍树（等待快照把 NPC 镜像同步为砍树状态）
	var camp: Vector3 = p1.island.lumber_camp.global_position
	game.update_hover(1, camp)
	var hk: String = game.hover_kind(1)
	var chop_before: int = _chop_count(p1)
	game.click_world(1, camp)
	var gathered: bool = await _wait_for(func() -> bool:
		return net.command_tx_count >= 2 and _chop_count(p1) > chop_before, 12.0)
	await create_timer(0.4).timeout
	_log("CLIENT_CMD_GATHER %s hover=%s chop %d -> %d tx=%d" % ["OK" if gathered and hk == "lumber" else "FAIL", hk, chop_before, _chop_count(p1), net.command_tx_count])
	if not (gathered and hk == "lumber"):
		quit(1)
		return
	# 等收到足够快照后模拟一次断线（用真实自动重连路径：同一保存的 client_id 重连）
	await _wait_for(func() -> bool: return net.snapshot_rx_count >= 10, 8.0)
	var rx_before: int = net.snapshot_rx_count
	var cmd_before: int = net.command_tx_count
	_log("CLIENT_SIMULATE_DROP rx=%d id=%d" % [rx_before, _client_id])
	net._handle_client_lost("模拟断线测试")
	var back: bool = await _wait_for(func() -> bool:
		return bool(_flags["reconnected"]) and net.snapshot_rx_count > rx_before + 2 and not net._lost_active and net.my_client_id == _client_id, 28.0)
	_log("CLIENT_RECONNECT %s id=%d same_scene=%s rx=%d" % ["OK" if back else "FAIL", net.my_client_id, str(current_scene == game), net.snapshot_rx_count])
	if not back:
		quit(1)
		return
	await create_timer(0.4).timeout
	# 重连后继续用同一席位发指令：建 P2 弩炮 Lv2 → 主机执行并快照回客户端
	if p1.get_resource("wood") < 100:
		_log("WARN p1 resources low after reconnect: %d" % p1.get_resource("wood"))
	game.build_ballista(1)
	var built2: bool = await _wait_for(func() -> bool: return p1.ballista_level >= 2 and net.command_tx_count > cmd_before, 16.0)
	_log("CLIENT_CMD_AFTER_RECONNECT %s level=%d tx=%d" % ["OK" if built2 else "FAIL", p1.ballista_level, net.command_tx_count])
	if not built2:
		quit(1)
		return
	# 4) 主机返回主菜单 → 客户端收到 match_closed 自动回主菜单并断线状态清理
	var closed: bool = await _wait_for(func() -> bool:
		return current_scene != null and String(current_scene.scene_file_path).ends_with("main_menu.tscn") and net.role == net.Role.NONE and not net.is_online(), 16.0)
	_log("CLIENT_MATCH_CLOSED %s net_role=%d scene=%s" % ["OK" if closed else "FAIL", net.role, str(current_scene.scene_file_path) if current_scene != null else "null"])
	if closed:
		_log("CLIENT_ALL_OK")
	await create_timer(0.5).timeout
	quit(0 if closed else 1)
