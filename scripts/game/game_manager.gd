extends Node3D
## 对局主控：分屏、随机岛屿、NPC 刷新、研究、弩炮/无人机/苍穹防卫、对局菜单。
## 固定环境（天空盒/海面/太阳）来自 game.tscn 与共享资源；岛屿与单位运行时生成。

@onready var island_root: Node3D = $IslandRoot
@onready var split_screen: Control = $SplitScreen
@onready var victory_layer: CanvasLayer = $VictoryLayer

const Session = preload("res://scripts/core/game_session.gd")

var players: Array = []
var islands: Array = []
var rigs: Array = []
var rng := RandomNumberGenerator.new()
var finished := false
var menu_open := false
var projectiles: Array = []
var elapsed_time := 0.0

var _pause_layer: CanvasLayer = null
var _settlement_root: Control = null
var _layout_root: Control = null
var _player_cells: Array = []
var elimination_order: Array = []
var _changing_scene := false
## 九阶段：采集飘字合并缓冲（key = "玩家:wood|mine"）
var _resource_gain_buffer: Dictionary = {}
## 十一阶段补充：每位玩家当前悬停高亮的可交互设施（key = 玩家索引，value = FacilityHighlight 或 null）
var _hover_highlights: Dictionary = {}
## 十阶段：本局已使用的岛屿名（生成时保证玩家之间不重名）
var _used_island_names: Dictionary = {}
## 十一阶段：三人分屏方案（equal_area = 等面积三列 / equal_size = 等尺寸居中 + 背景填充），来自设置
var three_player_layout := "equal_area"
## 十二阶段：联机对局状态（主机权威：host 运行模拟；client 只发指令并应用主机快照）
var net_client := false
var net_online := false
var _net: Node = null
## 十二阶段：全局时间显示浮层（已游玩时间 + 系统时间，位置由设置决定）
var _clock_overlay: Control = null
## 十二阶段：联机快照复制器（GameReplicator：主机 capture / 客户端 apply）
var _replicator: RefCounted = null
var _net_applying_hint := false
var _net_applying_fx := false


func _ready() -> void:
	if Session.players.is_empty():
		Session.setup_debug(int(ProjectSettings.get_setting("vector_isles/debug_player_count", 2)))
	var count: int = clampi(Session.players.size(), GameConst.MIN_PLAYERS, GameConst.MAX_PLAYERS)
	# 十二阶段：联机时主机/客户端使用同一 match_seed，保证岛屿/资源/树/初始 NPC 生成完全一致
	net_online = bool(Session.online) if "online" in Session else false
	net_client = net_online and String(Session.role) == "client"
	if net_online:
		rng.seed = int(Session.match_seed)
	else:
		rng.randomize()
	_used_island_names.clear()
	_resource_gain_buffer.clear()
	_hover_highlights.clear()
	# 十一阶段：读取主菜单设置中的三人分屏方案（缺省等面积三列）
	three_player_layout = GameSettings.get_three_player_layout()
	# 十阶段：监听手柄连接/断开，在该玩家的分屏区域显示/隐藏「玩家控制器已经断开」
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	var centers: Array = []
	var radii: Array = []
	var angle_offset: float = rng.randf_range(0.0, TAU)
	for i in range(count):
		var ang: float = angle_offset + TAU * float(i) / float(count) + rng.randf_range(-0.22, 0.22)
		var dist: float = 105.0 + rng.randf_range(0.0, 22.0)
		centers.append(Vector3(cos(ang) * dist, 0.0, sin(ang) * dist))
		# 九阶段：岛屿面积 ×1.5 → 半径 ×√1.5（约 29.4–36.7）
		radii.append(rng.randf_range(24.0, 30.0) * sqrt(GameConst.ISLAND_AREA_SCALE))
	_layout_root = Control.new()
	_layout_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split_screen.add_child(_layout_root)
	for i in range(count):
		var cell := Control.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_player_cells.append(cell)
		_create_player(i, centers[i], radii[i], cell)
	_apply_layout()
	for p in players:
		for k in range(GameConst.WORKER_COUNT):
			_spawn_npc(p.index, true)
		p.npc_spawn_timer = GameConst.NPC_SPAWN_INTERVAL
		rigs[p.index].hud.flash_hint("在研究所解锁模块，生产无人机，摧毁敌岛基地！")
	_setup_clock_overlay()
	_setup_audio()
	_setup_net_game()


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	var n := _get_net()
	if n != null and n.has_method("on_game_exit"):
		n.on_game_exit(self)


## 十二阶段：全局时间显示浮层（已游玩时间 + 系统时间；位置由设置 ui/time_display 决定）。
func _setup_clock_overlay() -> void:
	if not ResourceLoader.exists("res://scripts/game/game_clock_overlay.gd"):
		return
	var script = load("res://scripts/game/game_clock_overlay.gd")
	if script == null:
		return
	_clock_overlay = script.new()
	if _clock_overlay == null:
		return
	_clock_overlay.name = "ClockOverlay"
	add_child(_clock_overlay)
	_clock_overlay.set("game", self)


## 十二阶段：正式对局背景音乐（轻量；主菜单音乐由 main_menu 播放）。
func _setup_audio() -> void:
	if not ResourceLoader.exists("res://scripts/core/game_audio.gd"):
		return
	var script = load("res://scripts/core/game_audio.gd")
	if script == null:
		return
	var bgm = script.new()
	if bgm == null:
		return
	bgm.name = "GameAudio"
	add_child(bgm)
	if bgm.has_method("play_bgm"):
		bgm.play_bgm("game")


## 十二阶段：把本对局节点注册给 Net（主机定时快照 / 客户端应用快照 / 重连恢复）。
func _setup_net_game() -> void:
	var n := _get_net()
	if n == null:
		return
	if not net_online:
		return
	if n.has_method("attach_game"):
		n.attach_game(self)
	if net_client:
		if not n.connection_lost.is_connected(_on_net_connection_lost):
			n.connection_lost.connect(_on_net_connection_lost)
		if not n.reconnecting.is_connected(_on_net_reconnecting):
			n.reconnecting.connect(_on_net_reconnecting)
		if not n.reconnected.is_connected(_on_net_reconnected):
			n.reconnected.connect(_on_net_reconnected)


## 十阶段：手柄连接状态变化。某玩家使用的手柄断开时，只在该玩家的分屏区域显示断连提示；重连后隐藏。
func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if device < 0:
		return
	for p in players:
		if p == null or p.kind == "keyboard" or p.joy_device != device:
			continue
		if p.index >= 0 and p.index < rigs.size() and rigs[p.index] != null:
			rigs[p.index].hud.set_controller_disconnected(not connected)


# ---------------------------------------------------------------- 初始化

## 根据存活状态重建分屏布局：存活玩家占主区域，已结束玩家缩小到底部观战条。
## 十一阶段：三人存活时按设置选择「等面积三列」或「等尺寸居中 + 背景填充」。
func _apply_layout() -> void:
	if _layout_root == null:
		return
	# 布局重排后设施屏幕位置变化，先清掉所有悬停高亮（下一帧由各 PlayerRig 按新光标位置重新判定）
	for i in range(players.size()):
		clear_hover(i)
	for cell in _player_cells:
		var parent := (cell as Control).get_parent()
		if parent != null:
			parent.remove_child(cell)
	for child in _layout_root.get_children():
		child.free()
	var alive_cells: Array = []
	var dead_cells: Array = []
	for i in range(players.size()):
		if players[i].alive:
			alive_cells.append(_player_cells[i])
		else:
			dead_cells.append(_player_cells[i])
	for cell in _player_cells:
		var c := cell as Control
		# 重置锚点，避免从「等尺寸居中」的右列切回容器布局时残留锚点
		c.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 十一阶段：三人局「等尺寸居中」方案——未被画面覆盖的区域用深紫星光背景填充
	if dead_cells.is_empty() and alive_cells.size() == 3 and three_player_layout == GameSettings.THREE_EQUAL_SIZE:
		_add_three_centered_backdrop()
	if dead_cells.is_empty():
		var box := _make_player_box(alive_cells)
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_layout_root.add_child(box)
		return
	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_root.add_child(vbox)
	if not alive_cells.is_empty():
		var main := _make_player_box(alive_cells)
		main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		main.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(main)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 4)
	bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.custom_minimum_size = Vector2(0, 138)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for cell in dead_cells:
		bottom.add_child(cell)
	vbox.add_child(bottom)


## 十一阶段：三人分屏「等尺寸居中」时的空余区域背景（深紫星光，与 UI 风格一致）。
func _add_three_centered_backdrop() -> void:
	var bg := UIBackdrop.new()
	bg.name = "ThreeCenteredBackdrop"
	bg.bg_color = Color(0.105, 0.102, 0.160, 1.0)
	bg.star_color = Color(0.62, 0.86, 0.75, 0.20)
	bg.spacing = 58.0
	bg.star_radius = 10.0
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_root.add_child(bg)


func _make_player_box(cells: Array) -> Control:
	var n := cells.size()
	if n <= 0:
		return Control.new()
	if n == 1:
		return cells[0]
	if n == 2:
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 4)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for cell in cells:
			hbox.add_child(cell)
		return hbox
	if n == 3:
		if three_player_layout == GameSettings.THREE_EQUAL_SIZE:
			return _make_three_equal_size_box(cells)
		return _make_three_equal_area_box(cells)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for cell in cells:
		grid.add_child(cell)
	return grid


## 十一阶段方案一：三人等面积三列（宽高比与 2 人分屏不同，但三人画面面积尽量相同）。
func _make_three_equal_area_box(cells: Array) -> Control:
	var hbox := HBoxContainer.new()
	hbox.name = "ThreeEqualArea"
	hbox.add_theme_constant_override("separation", 4)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for cell in cells:
		hbox.add_child(cell)
	return hbox


## 十一阶段方案二：第三人画面与其他两人等大（宽高均相同），在右侧列垂直居中；
## 右侧上下空余区域由 _add_three_centered_backdrop 的星光背景填充。
func _make_three_equal_size_box(cells: Array) -> Control:
	var hbox := HBoxContainer.new()
	hbox.name = "ThreeEqualSize"
	hbox.add_theme_constant_override("separation", 4)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(cells[0])
	left.add_child(cells[1])
	hbox.add_child(left)
	var right := Control.new()
	right.name = "ThirdColumn"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(right)
	var cell3 := cells[2] as Control
	# 与左侧单人格子同宽同高：高度取右列 50%（-2 抵消左侧 4px 间隔的一半），垂直居中
	cell3.anchor_left = 0.0
	cell3.anchor_right = 1.0
	cell3.anchor_top = 0.25
	cell3.anchor_bottom = 0.75
	cell3.offset_left = 0.0
	cell3.offset_right = 0.0
	cell3.offset_top = 0.0
	cell3.offset_bottom = -2.0
	cell3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(cell3)
	return hbox


## 十一阶段：切换三人分屏方案并立即重建布局（同时写回设置）。
func set_three_player_layout(mode: String) -> void:
	if mode != GameSettings.THREE_EQUAL_AREA and mode != GameSettings.THREE_EQUAL_SIZE:
		return
	three_player_layout = mode
	GameSettings.set_three_player_layout(mode)
	_apply_layout()


func _create_player(index: int, center: Vector3, radius: float, cell: Control) -> void:
	var data: Dictionary = Session.players[index]
	var state := PlayerState.new()
	state.index = index
	state.display_name = String(data["name"])
	state.color = data["color"]
	state.kind = String(data["kind"])
	state.joy_device = int(data["joy_device"])
	# 七阶段：为发射者随机生成命中方位偏移（不显示给玩家，初始瞄准不会直接命中）；九阶段起每次发射后重新随机
	state.ballista_aim_offset = _roll_ballista_offset()
	# 十阶段：按颜色预置池随机选岛名，且本局玩家之间不重复（红方/蓝方不再同名）
	state.island_name = GameConst.pick_island_name(index, _used_island_names, rng)
	_used_island_names[state.island_name] = true
	add_child(state)
	players.append(state)

	var layer_mask: int = Visibility.island_layer(index)
	var island := IslandBuilder.build(index, center, radius, rng, state, layer_mask)
	island_root.add_child(island)
	state.island = island
	islands.append(island)

	state.eliminated.connect(_on_player_eliminated)
	state.research_completed.connect(_on_research_completed.bind(index))
	# 十一阶段：无人机主体生产完成 → 若「自动起飞」开启且飞控为自动，则自动发射
	state.drone_produced.connect(_on_drone_produced.bind(index))

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cell.add_child(svc)

	var vp := SubViewport.new()
	vp.world_3d = get_world_3d()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_2X
	vp.gui_disable_input = true
	svc.add_child(vp)

	var cam := Camera3D.new()
	cam.fov = 48.0
	cam.near = 0.5
	cam.far = 700.0
	cam.cull_mask = Visibility.camera_mask(layer_mask)
	vp.add_child(cam)
	cam.current = true

	var hud_layer := CanvasLayer.new()
	vp.add_child(hud_layer)
	var hud := PlayerHUD.new()
	hud_layer.add_child(hud)
	hud.setup(state, index)
	hud.game = self

	var rig := PlayerRig.new()
	rig.game = self
	rig.is_local_control = _slot_is_local(index)
	add_child(rig)
	rig.setup(state, cam, hud, svc, center, radius, self)
	rigs.append(rig)


## 十二阶段：该玩家席位是否由本机操控（离线全本地；联机主机=本地席位；客户端=自己分配的席位）。
func _slot_is_local(index: int) -> bool:
	if not net_online:
		return true
	if not Session.local_slots.is_empty():
		return Session.local_slots.has(index)
	return true


# ---------------------------------------------------------------- 输入（键鼠事件；手柄轮询在 PlayerRig）

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				_return_to_menu()
			elif event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				if settlement_visible():
					_restart_match()
				else:
					_return_to_menu()
		elif event is InputEventJoypadButton and event.pressed:
			var logical := GamepadMap.logical_of(event.device, event.button_index)
			if logical == "a":
				# 结算画面：优先点击当前聚焦按钮（手柄无法依赖 ui_accept 时也能返回主菜单）
				get_viewport().set_input_as_handled()
				if not _activate_settlement_focus():
					if settlement_visible():
						_restart_match()
					else:
						_return_to_menu()
			elif logical == "b" or logical == "start":
				get_viewport().set_input_as_handled()
				_return_to_menu()
		return
	if menu_open:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close_menu()
		return
	var kb := _keyboard_index()
	if kb < 0:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if rigs[kb].hud.is_panel_open():
			rigs[kb].hud.close_panel()
		else:
			toggle_menu()
		return
	if rigs[kb].hud.is_panel_open():
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_mouse_click_gather(kb, rigs[kb])
			MOUSE_BUTTON_WHEEL_UP:
				rigs[kb].add_zoom(-0.08)
			MOUSE_BUTTON_WHEEL_DOWN:
				rigs[kb].add_zoom(0.08)


func _keyboard_index() -> int:
	for i in range(players.size()):
		# 十二阶段：联机时只让本机受控玩家响应键鼠（远程玩家的分屏不接收本地输入）
		if i < rigs.size() and rigs[i] != null and not rigs[i].is_local_control:
			continue
		if String(players[i].kind) == "keyboard":
			return i
	return -1


func _mouse_click_gather(index: int, rig: PlayerRig) -> void:
	if rig.view_container == null or rig.view_container.size.x <= 1.0:
		return
	var local: Vector2 = rig.view_container.get_local_mouse_position()
	if not Rect2(Vector2.ZERO, rig.view_container.size).has_point(local):
		return
	var point: Vector3 = rig.ground_at(local)
	if not is_finite(point.x):
		return
	# 十二阶段：先按当前光标位置更新选中设施；弩炮由 PlayerRig 的短按/长按状态机处理（短按开面板 / 长按快发）
	update_hover(index, point)
	if hover_kind(index) == "ballista":
		return
	click_world(index, point)


## 十二阶段：世界点击统一入口（鼠标左键 / 手柄圆形光标 A）。
## 只有光标选中（悬停高亮）己方设施才生效：
##   - 弩炮：打开瞄准面板（短按）——长按快速发射由 PlayerRig 状态机在按住满时调用 quick_fire_ballista；
##   - 林场：指派 1 名 NPC 砍树；矿场：指派 1 名 NPC 挖矿（最近的铁/铜矿）；
##   - 空白处/未选中：不指派，仅提示。
func click_world(index: int, point: Vector3) -> void:
	if finished or menu_open:
		return
	if index < 0 or index >= players.size():
		return
	var st: PlayerState = players[index]
	if st == null or not st.alive or st.island == null:
		return
	update_hover(index, point)
	_activate_selected_facility(index)


## 根据当前悬停选中设施执行对应操作（click_world / 手柄 A 短按 共用）。
func _activate_selected_facility(index: int) -> void:
	var hk := hover_kind(index)
	if hk == "":
		_hint_gather_guide(index)
		return
	if hk == "ballista":
		open_aim_panel(index)
		return
	if net_client:
		if _delegate_cmd(index, "gather_camp", [index, hk]):
			return
	_order_gather_camp(index, hk)


## 十二阶段：林场/矿场选中后指派 1 名 NPC（砍树 / 挖矿）。
func _order_gather_camp(index: int, kind: String) -> void:
	if kind == "lumber":
		order_gather_nearest(index, GameConst.RES_WOOD)
	elif kind == "mine":
		order_gather_mine(index)


func _hint_gather_guide(index: int) -> void:
	if index < 0 or index >= rigs.size() or rigs[index] == null:
		return
	rigs[index].hud.flash_hint("将光标移到己方林场/矿场后点击指派；弩炮：单击瞄准、长按快速发射")


## 十二阶段：当前光标选中（高亮）的己方设施类型："" / "ballista" / "lumber" / "mine"。
func hover_kind(index: int) -> String:
	var hl := hover_facility(index)
	if hl == null or not is_instance_valid(hl):
		return ""
	var parent: Node = hl.get_parent()
	if parent == null or index < 0 or index >= players.size():
		return ""
	var st: PlayerState = players[index]
	if st == null or st.island == null:
		return ""
	if st.ballista_nodes.size() > 0 and st.ballista_nodes[st.ballista_nodes.size() - 1] == parent:
		return "ballista"
	if parent == st.island.lumber_camp:
		return "lumber"
	if parent == st.island.mine_camp:
		return "mine"
	return ""


func _try_click_ballista(index: int, point: Vector3) -> bool:
	var st: PlayerState = players[index]
	if st.ballista_level <= 0 or st.ballista_nodes.is_empty():
		return false
	var node = st.ballista_nodes[st.ballista_nodes.size() - 1]
	if not is_instance_valid(node):
		return false
	var pos: Vector3 = (node as Node3D).global_position
	if Vector2(point.x - pos.x, point.z - pos.z).length() <= GameConst.BALLISTA_CLICK_RADIUS:
		open_aim_panel(index)
		return true
	return false


# ---------------------------------------------------------------- 悬停高亮（十一阶段补充）

## 光标（键鼠鼠标 / 手柄圆形光标）世界地面点更新：判定该玩家自己的可交互设施（弩炮/林场/矿场），
## 只保留最近的一个高亮（金色描边 + 地面光环 + 点击提示）；移开/超出半径则清除。
func update_hover(index: int, point: Vector3) -> void:
	if finished or menu_open or index < 0 or index >= players.size():
		clear_hover(index)
		return
	var st: PlayerState = players[index]
	if st == null or not st.alive or st.island == null:
		clear_hover(index)
		return
	var best: FacilityHighlight = null
	var best_d := INF
	# 弩炮（已建造；升级重建后为新的 Highlight 子节点，按节点名实时取）
	if st.ballista_level > 0 and not st.ballista_nodes.is_empty():
		var bnode = st.ballista_nodes[st.ballista_nodes.size() - 1]
		if is_instance_valid(bnode):
			var d: float = _flat_dist((bnode as Node3D).global_position, point)
			if d <= GameConst.HOVER_RADIUS_BALLISTA and d < best_d:
				var hl := _facility_highlight(bnode)
				if hl != null:
					best = hl
					best_d = d
	# 林场 / 矿场
	var camps: Array = [
		[st.island.lumber_camp, GameConst.HOVER_RADIUS_LUMBER],
		[st.island.mine_camp, GameConst.HOVER_RADIUS_MINE],
	]
	for spec in camps:
		var camp = spec[0]
		var radius: float = float(spec[1])
		if camp == null or not is_instance_valid(camp):
			continue
		var dc: float = _flat_dist((camp as Node3D).global_position, point)
		if dc <= radius and dc < best_d:
			var hlc := _facility_highlight(camp)
			if hlc != null:
				best = hlc
				best_d = dc
	_set_hover(index, best)


## 清除某玩家的悬停高亮（光标移开/开面板/遥控/菜单/阵亡/布局重排时调用）。
func clear_hover(index: int) -> void:
	_set_hover(index, null)


func _set_hover(index: int, hl: FacilityHighlight) -> void:
	var cur = _hover_highlights.get(index, null)
	if cur == hl:
		return
	if cur != null and is_instance_valid(cur):
		(cur as FacilityHighlight).set_active(false)
	_hover_highlights[index] = hl
	if hl != null and is_instance_valid(hl):
		hl.set_active(true)


func _facility_highlight(node: Node) -> FacilityHighlight:
	if node == null or not is_instance_valid(node):
		return null
	return node.get_node_or_null("Highlight") as FacilityHighlight


## 测试/调试：当前该玩家正在高亮的设施（无则 null）。
func hover_facility(index: int) -> FacilityHighlight:
	var hl = _hover_highlights.get(index, null)
	if hl != null and is_instance_valid(hl):
		return hl as FacilityHighlight
	return null


# ---------------------------------------------------------------- 菜单 / 结束

func toggle_menu() -> void:
	if finished:
		return
	if menu_open:
		close_menu()
		return
	menu_open = true
	get_tree().paused = true
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 20
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)
	var menu := PauseMenu.new()
	_pause_layer.add_child(menu)
	menu.resume_requested.connect(close_menu)
	menu.exit_requested.connect(_return_to_menu)


func close_menu() -> void:
	menu_open = false
	get_tree().paused = false
	if _pause_layer != null:
		_pause_layer.queue_free()
		_pause_layer = null


func _return_to_menu() -> void:
	if _changing_scene:
		return
	_changing_scene = true
	get_tree().paused = false
	# 十二阶段：联机关闭连接（主机通知客户端一起回主菜单；客户端停止自动重连）
	var n := _get_net()
	if net_online and n != null and n.has_method("close_room"):
		n.close_room(true)
	Session.reset()
	# 延迟一帧切场景，避免在手柄事件分发/信号回调中途释放当前场景导致崩溃
	call_deferred("_change_scene", "res://scenes/main_menu.tscn")


func _change_scene(path: String) -> void:
	get_tree().change_scene_to_file(path)


# ---------------------------------------------------------------- 每帧调度

func _process(delta: float) -> void:
	if finished or menu_open:
		return
	# 十二阶段：联机客户端不跑模拟（由主机快照驱动：elapsed_time/状态/单位位置等）
	if net_client:
		return
	elapsed_time += delta
	_tick_npc_spawns()
	_check_sky_guard()
	_prune_projectiles()


func _tick_npc_spawns() -> void:
	for p in players:
		if not p.alive:
			continue
		if p.npc_spawn_timer <= 0.0:
			if p.alive_npc_count() < GameConst.NPC_MAX:
				_spawn_npc(p.index, false)
			p.npc_spawn_timer = GameConst.NPC_SPAWN_INTERVAL


func _spawn_npc(index: int, immediate: bool) -> void:
	var st: PlayerState = players[index]
	if st.island == null or not st.alive:
		return
	if st.alive_npc_count() >= GameConst.NPC_MAX:
		return
	var spawn_pos: Vector3
	if st.island.mine_camp != null:
		spawn_pos = st.island.mine_camp.global_position + Vector3(rng.randf_range(-2.5, 2.5), 0.3, rng.randf_range(-2.5, 2.5))
	else:
		spawn_pos = st.island.base_node.global_position + Vector3(rng.randf_range(-3, 3), 0.3, rng.randf_range(3, 5))
	var worker := Worker.new()
	worker.setup(st, st.island, self)
	worker.position = spawn_pos
	island_root.add_child(worker)
	st.add_worker(worker)
	Visibility.apply_layers(worker, st.island.layer_mask)
	# 自动指派最近的可采集资源点
	var best: ResourceNode = null
	var best_d := 24.0
	for node in st.island.resource_nodes:
		if not is_instance_valid(node) or not node.is_harvestable():
			continue
		var d: float = spawn_pos.distance_to(node.global_position)
		if d < best_d:
			best_d = d
			best = node
	if best != null:
		worker.assign(best)
	if not immediate:
		rigs[index].hud.flash_hint("矿场刷新了新 NPC（%s）" % st.npc_line())


func _prune_projectiles() -> void:
	var alive_list: Array = []
	for p in projectiles:
		if is_instance_valid(p):
			alive_list.append(p)
	projectiles = alive_list


# ---------------------------------------------------------------- 天空防卫

func _check_sky_guard() -> void:
	for defender in players:
		if not defender.alive or not defender.tech_done("sky_guard") or defender.sky_guard_cooldown > 0.0:
			continue
		# 八阶段：苍穹正常工作前提是研究出发电厂
		if not defender.tech_done("power_plant"):
			continue
		if defender.island == null or defender.island.base_node == null:
			continue
		var guard_pos: Vector3 = defender.island.base_node.global_position
		var target: Node3D = null
		var attacker_index := -1
		for attacker in players:
			if attacker.index == defender.index or target != null:
				continue
			var d = attacker.drone
			if d != null and is_instance_valid(d) and d.alive:
				if guard_pos.distance_to(d.global_position) <= GameConst.SKY_GUARD_RADIUS:
					target = d
					attacker_index = attacker.index
		if target == null:
			for proj in projectiles:
				if not is_instance_valid(proj):
					continue
				if proj.defender_index != defender.index:
					continue
				if guard_pos.distance_to(proj.global_position) <= GameConst.SKY_GUARD_RADIUS:
					target = proj
					attacker_index = proj.attacker_index
					break
		if target == null:
			continue
		if defender.aa_ammo <= 0:
			if defender.aa_hint_timer <= 0.0:
				defender.aa_hint_timer = 8.0
				rigs[defender.index].hud.flash_hint("苍穹拦截弹耗尽：作战面板可装填（铁10 铜5）")
			continue
		_fire_interceptor(defender, target, attacker_index)


func _fire_interceptor(defender: PlayerState, target: Node3D, attacker_index: int) -> void:
	defender.aa_ammo = maxi(0, defender.aa_ammo - 1)
	defender.interceptors_fired += 1
	defender.sky_guard_cooldown = defender.aa_cooldown_max()
	var layers := Visibility.layers_for_players([defender.index, attacker_index])
	var from: Vector3
	if defender.sky_guard_node != null and is_instance_valid(defender.sky_guard_node):
		from = defender.sky_guard_node.global_position + Vector3(0.0, 4.0, 0.0)
	else:
		from = defender.island.base_node.global_position + Vector3(0.0, 8.0, 0.0)
	Interceptor.launch(self, from, target, defender.color, layers, func() -> void:
		if not is_instance_valid(target):
			return
		if target is Drone:
			_drone_taken_down(target as Drone, defender.index)
		elif target is Projectile:
			(target as Projectile).intercept()
	)
	rigs[defender.index].hud.flash_hint("苍穹发射拦截弹（剩余 %d 枚，冷却 %.0f 秒）" % [defender.aa_ammo, defender.aa_cooldown_max()])


func _drone_taken_down(drone: Drone, defender_index: int) -> void:
	if drone == null or not drone.alive:
		return
	var pos: Vector3 = drone.global_position
	var attacker: PlayerState = drone.state
	Explosion.burst(self, pos, Color(0.7, 0.9, 1.0), Visibility.PUBLIC_LAYER, 1.3)
	drone.take_down()
	if attacker != null:
		rigs[attacker.index].hud.flash_hint("无人机被“苍穹”防卫系统拦截")
	if defender_index >= 0 and defender_index < players.size():
		rigs[defender_index].hud.flash_hint("苍穹拦截成功")


# ---------------------------------------------------------------- 玩家操作

## 十一阶段：每次点击只指派 1 名 NPC——优先闲置 NPC；没有闲置则从另一工种调拨 1 名
## （砍树 → 从挖矿调拨；挖矿 → 从砍树调拨）；若全部已在目标工种则不重复指派。
func order_gather(index: int, point: Vector3) -> void:
	if finished or menu_open:
		return
	var st: PlayerState = players[index]
	if not st.alive or st.island == null:
		return
	var best: ResourceNode = null
	var best_dist := 16.0
	for node in st.island.resource_nodes:
		if not is_instance_valid(node) or not node.is_harvestable():
			continue
		var d: float = Vector2(node.global_position.x - point.x, node.global_position.z - point.z).length()
		if d < best_dist:
			best_dist = d
			best = node
	if best == null:
		rigs[index].hud.flash_hint("这里附近没有可采集的资源")
		return
	var want_mine: bool = best.subsurface
	var pick: Worker = null
	var from_idle := false
	var best_d := INF
	# 1) 闲置 NPC 优先（无目标/未分配）
	for w in st.workers:
		if not is_instance_valid(w):
			continue
		if w.is_idle():
			var d: float = w.global_position.distance_to(best.global_position)
			if d < best_d:
				best_d = d
				pick = w
				from_idle = true
	# 2) 没有闲置：从另一工种调拨 1 名（砍树←挖矿 / 挖矿←砍树）
	if pick == null:
		for w in st.workers:
			if not is_instance_valid(w):
				continue
			var other_job: bool = w.is_chopping() if want_mine else w.is_mining()
			if other_job:
				var d2: float = w.global_position.distance_to(best.global_position)
				if d2 < best_d:
					best_d = d2
					pick = w
	if pick == null:
		rigs[index].hud.flash_hint("没有可调拨的 NPC：全部都在%s" % ("挖矿" if want_mine else "砍树"))
		return
	pick.assign(best)
	if want_mine:
		if from_idle:
			rigs[index].hud.flash_hint("已指派 1 名闲置 NPC 去挖矿（进入矿场，同时采集铁/铜）")
		else:
			rigs[index].hud.flash_hint("已从砍树调拨 1 名 NPC 去挖矿（进入矿场，同时采集铁/铜）")
	else:
		if from_idle:
			rigs[index].hud.flash_hint("已指派 1 名闲置 NPC 去砍树（%s）" % GameConst.resource_name(best.res_type))
		else:
			rigs[index].hud.flash_hint("已从挖矿调拨 1 名 NPC 去砍树（%s）" % GameConst.resource_name(best.res_type))


## 十二阶段：选中矿场 → 指派 1 名 NPC 挖矿（在最近的铁/铜矿脉中选离矿场最近的一处）。
func order_gather_mine(index: int) -> void:
	if _delegate_cmd(index, "gather_mine", [index]):
		return
	if finished or menu_open:
		return
	var st: PlayerState = players[index] if index >= 0 and index < players.size() else null
	if st == null or not st.alive or st.island == null:
		return
	var anchor: Vector3 = st.island.mine_camp.global_position if st.island.mine_camp != null else st.island.base_node.global_position
	var best: ResourceNode = null
	var best_d := 100000.0
	for node in st.island.resource_nodes:
		if not is_instance_valid(node) or not node.is_harvestable() or node.res_type == GameConst.RES_WOOD:
			continue
		var d: float = anchor.distance_to(node.global_position)
		if d < best_d:
			best_d = d
			best = node
	if best != null:
		order_gather(index, best.global_position)
	else:
		rigs[index].hud.flash_hint("没有可采集的矿石")


## 十二阶段：键盘 1/2/3 仅在光标选中对应营地时生效：
## 1 砍树（需选中林场）；2 挖铁 / 3 挖铜（需选中矿场）。返回是否生效。
func gather_shortcut(index: int, res_type: int) -> bool:
	if finished or menu_open:
		return false
	if index < 0 or index >= players.size() or players[index] == null or not players[index].alive:
		return false
	var hk := hover_kind(index)
	var ok: bool = (res_type == GameConst.RES_WOOD and hk == "lumber") or (res_type != GameConst.RES_WOOD and hk == "mine")
	if not ok:
		rigs[index].hud.flash_hint("先将光标移到己方%s上再按对应键" % ("林场" if res_type == GameConst.RES_WOOD else "矿场"))
		return false
	order_gather_nearest(index, res_type)
	return true


func order_gather_nearest(index: int, res_type: int) -> void:
	if _delegate_cmd(index, "gather_type", [index, res_type]):
		return
	if finished or menu_open:
		return
	var st: PlayerState = players[index] if index >= 0 and index < players.size() else null
	if st == null or st.island == null:
		return
	var best: ResourceNode = null
	var best_d := 100000.0
	for node in st.island.resource_nodes:
		if not is_instance_valid(node) or not node.is_harvestable() or node.res_type != res_type:
			continue
		var d: float = st.island.base_node.global_position.distance_to(node.global_position)
		if d < best_d:
			best_d = d
			best = node
	if best != null:
		order_gather(index, best.global_position)
	else:
		rigs[index].hud.flash_hint("没有可采集的%s" % GameConst.resource_name(res_type))


func build_ballista(index: int) -> void:
	if _delegate_cmd(index, "build_ballista", [index]):
		return
	if finished:
		return
	var st: PlayerState = players[index]
	if not st.alive:
		return
	if not st.tech_done("ballista"):
		rigs[index].hud.flash_hint("需先在研究所研究「弩炮图纸」")
		return
	if st.ballista_level >= GameConst.BALLISTA_MAX_LEVEL:
		rigs[index].hud.flash_hint("弩炮已经达到满级")
		return
	var cost: Dictionary = st.next_ballista_cost()
	if not st.can_afford(cost):
		rigs[index].hud.flash_hint("资源不足：需要 %s" % st.cost_text(cost))
		return
	st.spend(cost)
	var upgrading := st.ballista_level > 0
	st.ballista_level += 1
	if st.ballista_nodes.is_empty():
		var node := Buildings.add_ballista(st.island, st.ballista_level)
		st.ballista_nodes.append(node)
	else:
		# Lv2 是在原弩炮设备上升级，不再新建第二座弩炮
		Buildings.upgrade_ballista(st.ballista_nodes[0], st.island, st.ballista_level)
	st.emit_changed()
	if upgrading:
		rigs[index].hud.flash_hint("弩炮升级完成：Lv.%d（伤害 %d）" % [st.ballista_level, st.ballista_damage()])
	else:
		rigs[index].hud.flash_hint("弩炮建造完成：等级 %d（伤害 %d）" % [st.ballista_level, st.ballista_damage()])


## 打开弩炮瞄准面板（九阶段：不再自动刷新角度——仅首次打开自动对准最近敌人，之后重开面板保留玩家当前角度）
func open_aim_panel(index: int) -> void:
	if finished:
		return
	if index < 0 or index >= players.size() or players[index] == null:
		return
	# 十二阶段：联机客户端打开瞄准面板 = 本地 HUD 打开瞄准面板 + 请求主机初始化/校验瞄准
	if net_client:
		if players[index].alive and players[index].ballista_level > 0:
			rigs[index].hud.open_panel(PlayerHUD.PANEL_AIM)
		if _delegate_cmd(index, "open_aim_panel", [index]):
			return
	var st: PlayerState = players[index]
	if not st.alive:
		return
	if st.ballista_level <= 0:
		_hint(index, "需要弩炮：按 Q 建造（需先研究弩炮图纸）", "需要弩炮：在作战面板（RB）建造（需先研究弩炮图纸）")
		return
	if _alive_enemy_indices(st).is_empty():
		rigs[index].hud.flash_hint("没有可攻击的目标")
		return
	if not st.aim_initialized:
		_init_aim_default(st)
	st.emit_changed()
	rigs[index].hud.open_panel(PlayerHUD.PANEL_AIM)
	_hint(index, "方向键调整方位/仰角（长按可快速调整）后按回车 发射", "十字键调整方位/仰角（长按可快速调整）后按 A 发射")


## 十二阶段：首次瞄准自动对准最近敌人（仅一次；之后保留玩家当前角度，避免重开面板刷新作弊）。
func _init_aim_default(st: PlayerState) -> void:
	var nearest := _nearest_enemy_index(st)
	if nearest >= 0:
		var target: PlayerState = players[nearest]
		var origin := _ballista_origin(st)
		var to_target: Vector3 = target.island.base_node.global_position - origin
		var dist := Vector2(to_target.x, to_target.z).length()
		st.aim_bearing = fposmod(rad_to_deg(atan2(to_target.x, to_target.z)), 360.0)
		st.aim_elevation = clampf(GameConst.ballista_elevation_for(dist), GameConst.BALLISTA_ELEVATION_MIN, GameConst.BALLISTA_ELEVATION_MAX)
	st.aim_initialized = true
	st.aim_reset = false


## 十二阶段：长按选中弩炮快速发射（不打开瞄准面板）。
## 未初始化瞄准时先自动对准最近敌人；随后走正常 fire_ballista_aimed（检查装填/资源/目标、随机偏移、进入装填）。
func quick_fire_ballista(index: int) -> void:
	if _delegate_cmd(index, "quick_fire_ballista", [index]):
		return
	if finished or menu_open:
		return
	if index < 0 or index >= players.size() or players[index] == null:
		return
	var st: PlayerState = players[index]
	if not st.alive:
		return
	if st.ballista_level <= 0:
		rigs[index].hud.flash_hint("需要弩炮：在作战面板（RB）建造")
		return
	if st.cooldown > 0.0:
		rigs[index].hud.flash_hint("弩炮装填中：%.1f 秒（每箭需重新瞄准）" % st.cooldown)
		return
	if _alive_enemy_indices(st).is_empty():
		rigs[index].hud.flash_hint("没有可攻击的目标")
		return
	if not st.aim_initialized:
		_init_aim_default(st)
	fire_ballista_aimed(index)


## 九阶段：弩炮多目标解算——每个存活敌人给出一组瞄准单位数据（距离/方位/偏差/命中）。
func ballista_solutions(index: int) -> Array:
	var st: PlayerState = players[index] if index >= 0 and index < players.size() else null
	if st == null or not st.alive:
		return []
	var origin := _ballista_origin(st)
	var out: Array = []
	for enemy_index in _alive_enemy_indices(st):
		var target: PlayerState = players[enemy_index]
		var sol := GameConst.ballista_aim_solution(st.aim_bearing, st.aim_elevation, st.ballista_aim_offset, origin, target.island.base_node.global_position)
		sol["index"] = enemy_index
		sol["player"] = target
		sol["name"] = target.display_name
		out.append(sol)
	return out


## 调整瞄准角度（dh：水平步进；de：仰角步进；单位=步进数）
func adjust_aim(index: int, dh: float, de: float) -> void:
	if _delegate_cmd(index, "adjust_aim", [index, dh, de]):
		return
	var st: PlayerState = players[index]
	if st == null or not st.alive or st.ballista_level <= 0:
		return
	st.aim_bearing = fposmod(st.aim_bearing + dh * GameConst.BALLISTA_AIM_STEP, 360.0)
	st.aim_elevation = clampf(st.aim_elevation + de * GameConst.BALLISTA_AIM_STEP, GameConst.BALLISTA_ELEVATION_MIN, GameConst.BALLISTA_ELEVATION_MAX)
	st.emit_changed()


func _ballista_origin(st: PlayerState) -> Vector3:
	if st.ballista_nodes.size() > 0:
		var node = st.ballista_nodes[st.ballista_nodes.size() - 1]
		if is_instance_valid(node):
			return (node as Node3D).global_position
	if st.island != null and st.island.base_node != null:
		return st.island.base_node.global_position
	return Vector3.ZERO


## 九阶段调整：随机生成命中方位偏移（±8–22°）；传入 previous 时保证与上一次至少相差 4°，避免后续几发角度“看起来没变”。
func _roll_ballista_offset(previous: float = 0.0) -> float:
	var sign_val: float = 1.0 if rng.randf() < 0.5 else -1.0
	var val: float = sign_val * rng.randf_range(GameConst.BALLISTA_AIM_OFFSET_MIN, GameConst.BALLISTA_AIM_OFFSET_MAX)
	var tries := 0
	while absf(val - previous) < GameConst.BALLISTA_AIM_OFFSET_REROLL_MIN_DELTA and tries < 16:
		sign_val = 1.0 if rng.randf() < 0.5 else -1.0
		val = sign_val * rng.randf_range(GameConst.BALLISTA_AIM_OFFSET_MIN, GameConst.BALLISTA_AIM_OFFSET_MAX)
		tries += 1
	return val


## 九阶段：按当前瞄准角发射弩箭——对所有存活敌人分别解算，命中满足容差的目标（多个命中取方位偏差最小者）。
func fire_ballista_aimed(index: int) -> void:
	if finished:
		return
	var st: PlayerState = players[index]
	if not st.alive:
		return
	if st.ballista_level <= 0:
		_hint(index, "需要弩炮：按 Q 建造（需先研究弩炮图纸）", "需要弩炮：在作战面板（RB）建造（需先研究弩炮图纸）")
		return
	if st.cooldown > 0.0:
		rigs[index].hud.flash_hint("弩炮装填中：%.1f 秒（每箭需重新瞄准）" % st.cooldown)
		return
	var sols := ballista_solutions(index)
	if sols.is_empty():
		rigs[index].hud.flash_hint("没有可攻击的目标")
		return
	if not st.can_afford(GameConst.BALLISTA_BOLT_COST):
		rigs[index].hud.flash_hint("弩箭不足：每箭需要 %s" % st.cost_text(GameConst.BALLISTA_BOLT_COST))
		return
	# 多目标解算：命中者里取方位偏差最小；未命中时取最近似目标仅用于落点/可见性
	var best_hit: Dictionary = {}
	var aim_ref: Dictionary = {}
	for sol in sols:
		var d: float = absf(float(sol["bearing_diff"]))
		if aim_ref.is_empty() or d < absf(float(aim_ref["bearing_diff"])):
			aim_ref = sol
		if bool(sol["hit"]) and (best_hit.is_empty() or d < absf(float(best_hit["bearing_diff"]))):
			best_hit = sol
	var hit: bool = not best_hit.is_empty()
	var target: PlayerState = (best_hit["player"] if hit else aim_ref["player"]) as PlayerState
	st.spend(GameConst.BALLISTA_BOLT_COST)
	# 从弩炮设备位置发射（修复：不再从基地中心飞出）
	var origin := _ballista_origin(st)
	var from: Vector3 = origin + Vector3(0.0, 5.5, 0.0)
	var range_now := GameConst.ballista_range_for(st.aim_elevation)
	var effective_bearing: float = st.aim_bearing - st.ballista_aim_offset
	var dir := Vector3(sin(deg_to_rad(effective_bearing)), 0.0, cos(deg_to_rad(effective_bearing)))
	var to: Vector3
	if hit:
		to = target.island.base_node.global_position + Vector3(0.0, 2.0, 0.0)
	else:
		to = Vector3(from.x + dir.x * range_now, 0.0, from.z + dir.z * range_now)
	var damage: int = st.ballista_damage()
	var layers := Visibility.layers_for_players([index, target.index])
	var arc := clampf(sin(deg_to_rad(st.aim_elevation)) * range_now * 0.45, 6.0, 70.0)
	var duration := clampf(1.4 + range_now / 160.0, 1.4, 3.4)
	st.cooldown = GameConst.BALLISTA_RELOAD_TIME
	# 装填时当前角度重置；九阶段调整：本次发射后偏差角重新随机，后续每一发都必须按新偏移重新校准
	st.aim_bearing = 0.0
	st.aim_elevation = 45.0
	st.aim_reset = true
	st.ballista_aim_offset = _roll_ballista_offset(st.ballista_aim_offset)
	st.emit_changed()
	# 五阶段：发射后关闭瞄准面板，装填期间需要重新打开并重新瞄准
	rigs[index].hud.close_panel()
	var shot_color := st.color if hit else Color(0.45, 0.7, 1.0)
	var projectile := Projectile.new()
	projectile.attacker_index = index
	projectile.defender_index = target.index
	projectile.damage = damage
	projectile.setup(from, to, shot_color, layers, func() -> void:
		if not hit or not target.alive:
			rigs[index].hud.flash_hint("弩箭落空（检查方位/仰角）")
			return
		target.take_damage(damage)
		st.damage_dealt += damage
		rigs[target.index].hud.flash_hit()
		rigs[target.index].add_shake(0.35)
		rigs[target.index].vibrate_hit()
		rigs[index].add_shake(0.1)
		_spawn_damage_text(target.island.base_node.global_position, damage, st.color, layers)
		rigs[target.index].hud.flash_hint("遭受%s弩炮攻击 -%d" % [st.display_name, damage])
		rigs[index].hud.flash_hint("命中%s基地 -%d" % [target.display_name, damage])
	, duration, arc)
	add_child(projectile)
	projectiles.append(projectile)
	if hit:
		rigs[index].hud.flash_hint("弩炮发射 → %s（装填 %.0f 秒，需按新偏差角重新校准）" % [target.display_name, GameConst.BALLISTA_RELOAD_TIME])
	else:
		rigs[index].hud.flash_hint("弩炮发射（落空，装填 %.0f 秒，偏差角已重新随机）" % GameConst.BALLISTA_RELOAD_TIME)


## 九阶段：存活敌人索引列表（用于弩炮多目标 / 自动飞控随机目标 / 编程飞控最近目标）。
func _alive_enemy_indices(st: PlayerState) -> Array:
	var list: Array = []
	for p in players:
		if p.index == st.index or not p.alive or p.island == null or p.island.base_node == null:
			continue
		list.append(p.index)
	return list


func _nearest_enemy_index(st: PlayerState) -> int:
	var best := -1
	var best_d := 100000.0
	for p in players:
		if p.index == st.index or not p.alive:
			continue
		var d: float = st.island.base_node.global_position.distance_to(p.island.base_node.global_position)
		if d < best_d:
			best_d = d
			best = p.index
	return best


## 九阶段：自动飞控起飞时随机选择一个存活敌人。
func _random_enemy_index(st: PlayerState) -> int:
	var list := _alive_enemy_indices(st)
	if list.is_empty():
		return -1
	return int(list[rng.randi_range(0, list.size() - 1)])


# ---------------------------------------------------------------- 研究 / 面板

func start_research(index: int, tech_id: String) -> String:
	if finished:
		return "对局已结束"
	var st: PlayerState = players[index]
	if st == null or tech_id == "":
		return "未选择研究项目"
	var msg: String = st.start_research(tech_id)
	rigs[index].hud.flash_hint(msg)
	return msg


func on_panel_confirm(index: int) -> void:
	var hud: PlayerHUD = rigs[index].hud
	var mode := hud.current_panel()
	# 十二阶段：联机客户端把面板确认翻译成具体指令发给主机（主机的 HUD 没有远程玩家的选中项）
	if net_client:
		match mode:
			PlayerHUD.PANEL_RESEARCH:
				_delegate_cmd(index, "start_research", [index, hud.selected_tech_id()])
			PlayerHUD.PANEL_OPS:
				_delegate_cmd(index, "ops_confirm", [index, hud.selected_row()])
			PlayerHUD.PANEL_AIM:
				_delegate_cmd(index, "fire_ballista_aimed", [index])
			PlayerHUD.PANEL_PROGRAM:
				_delegate_cmd(index, "program_confirm", [index, hud.selected_row()])
		return
	if mode == PlayerHUD.PANEL_RESEARCH:
		start_research(index, hud.selected_tech_id())
	elif mode == PlayerHUD.PANEL_OPS:
		_ops_confirm(index, hud.selected_row())
	elif mode == PlayerHUD.PANEL_AIM:
		fire_ballista_aimed(index)
	elif mode == PlayerHUD.PANEL_PROGRAM:
		_program_confirm(index, hud.selected_row())


func _ops_confirm(index: int, row: int) -> void:
	match row:
		0:
			build_ballista(index)
		1:
			produce_drone(index)
		2:
			mount_bomb(index)
		3:
			cycle_drone_controller(index)
		4:
			launch_drone(index)
		5:
			# 十一阶段：自动起飞开/关（仅自动飞控）
			toggle_auto_launch(index)
		6:
			reload_interceptor(index)
		_:
			open_program_panel(index)


func open_program_panel(index: int) -> void:
	var st: PlayerState = players[index]
	if not st.alive:
		return
	if not st.tech_done("drone_programmable"):
		rigs[index].hud.flash_hint("需先研究「无人机编程飞控」")
		return
	rigs[index].hud.open_panel(PlayerHUD.PANEL_PROGRAM)
	rigs[index].hud.flash_hint("积木编程：上下选择 · 回车 添加/改参数 · 左右 重排 · B 关闭")


## 积木面板确认：前 4 行是积木库，其后是程序块，最后 6 行是动作区（循环/上移/下移/复制/删除/清空）。
func _program_confirm(index: int, row: int) -> void:
	var st: PlayerState = players[index]
	var hud: PlayerHUD = rigs[index].hud
	var prog := DroneProgram.from_dict(st.drone_program)
	var shown := mini(prog.blocks.size() + 1, GameConst.DRONE_PROGRAM_MAX_BLOCKS)
	var extra := -1
	if row < 4:
		if prog.blocks.size() >= GameConst.DRONE_PROGRAM_MAX_BLOCKS:
			hud.flash_hint("最多 %d 块积木" % GameConst.DRONE_PROGRAM_MAX_BLOCKS)
			return
		prog.blocks.append(_palette_block(row))
		hud.flash_hint("已添加积木：%s" % prog.block_text(prog.blocks.back()))
	elif row < 4 + shown:
		var idx := row - 4
		if idx < prog.blocks.size():
			_cycle_block_param(prog.blocks[idx])
	else:
		extra = row - (4 + shown)
		var at := hud.selected_program_block()
		# 动作区除「循环次数 / 清空」外都需要选中一块积木；空程序时只提示、不改动存档。
		if at < 0 and extra >= 1 and extra <= 4:
			hud.flash_hint("程序里还没有积木")
			return
		match extra:
			0:
				prog.repeat = (prog.repeat % GameConst.DRONE_PROGRAM_MAX_REPEAT) + 1
				hud.flash_hint("循环次数：%d" % prog.repeat)
			1:
				if prog.move_block(at, at - 1):
					hud.flash_hint("已上移第 %d 块积木" % (at + 1))
					hud.select_program_block(at - 1)
				else:
					hud.flash_hint("已经是最上面一块")
					return
			2:
				if prog.move_block(at, at + 1):
					hud.flash_hint("已下移第 %d 块积木" % (at + 1))
					hud.select_program_block(at + 1)
				else:
					hud.flash_hint("已经是最下面一块")
					return
			3:
				if prog.insert_block(at + 1, prog.blocks[at].duplicate(true)):
					hud.flash_hint("已复制第 %d 块积木" % (at + 1))
					hud.select_program_block(at + 1)
				else:
					hud.flash_hint("最多 %d 块积木" % GameConst.DRONE_PROGRAM_MAX_BLOCKS)
					return
			4:
				if prog.remove_block(at):
					hud.flash_hint("已删除第 %d 块积木" % (at + 1))
					hud.select_program_block(mini(at, prog.blocks.size() - 1))
				else:
					return
			5:
				prog.blocks.clear()
				prog.repeat = 1
				hud.flash_hint("已清空程序")
			_:
				# 行数已被别的路径改动（理论上不会出现）：不猜意图，直接不动。
				return
	st.drone_program = prog.to_dict()
	DroneProgram.save_for_player(index, prog)
	st.emit_changed()
	# 块数变化会让动作区整体上下移动；把光标重新钉回刚操作的同一行，避免误触「清空程序」。
	if extra >= 0:
		var shown_after := mini(prog.blocks.size() + 1, GameConst.DRONE_PROGRAM_MAX_BLOCKS)
		hud.set_panel_row(4 + shown_after + extra)


## 积木面板左右键：把当前选中块上移（dir=-1）/下移（dir=+1）。成功返回 true。
func program_move_selected(index: int, dir: int) -> bool:
	if _delegate_cmd(index, "program_move", [index, dir]):
		return true
	if finished:
		return false
	if index < 0 or index >= players.size() or index >= rigs.size():
		return false
	var st: PlayerState = players[index]
	if st == null or not st.alive:
		return false
	var hud: PlayerHUD = rigs[index].hud
	if hud.current_panel() != PlayerHUD.PANEL_PROGRAM:
		return false
	var at := hud.selected_program_block()
	if at < 0:
		hud.flash_hint("先选中一块积木")
		return false
	var prog := DroneProgram.from_dict(st.drone_program)
	if not prog.move_block(at, at + dir):
		hud.flash_hint("已经是最上面一块" if dir < 0 else "已经是最下面一块")
		return false
	st.drone_program = prog.to_dict()
	DroneProgram.save_for_player(index, prog)
	st.emit_changed()
	hud.select_program_block(at + dir)
	hud.flash_hint("已%s第 %d 块积木" % ["上移" if dir < 0 else "下移", at + 1])
	return true


func _palette_block(row: int) -> Dictionary:
	match row:
		0:
			return {"type": "goto", "target": "enemy_base"}
		1:
			return {"type": "wait", "seconds": 1.0}
		2:
			return {"type": "drop_bomb", "when": "in_range"}
		_:
			return {"type": "return_home"}


func _cycle_block_param(block: Dictionary) -> void:
	match String(block.get("type", "")):
		"goto":
			var goto_targets: Array = GameConst.DRONE_BLOCKS[0]["targets"]
			var goto_pos: int = goto_targets.find(String(block.get("target", "enemy_base")))
			block["target"] = goto_targets[(goto_pos + 1) % goto_targets.size()]
		"wait":
			var wait_values: Array = GameConst.DRONE_BLOCKS[1]["values"]
			var wait_pos: int = wait_values.find(float(block.get("seconds", 1.0)))
			block["seconds"] = wait_values[(wait_pos + 1) % wait_values.size()]
		"drop_bomb":
			var drop_whens: Array = GameConst.DRONE_BLOCKS[2]["whens"]
			var drop_pos: int = drop_whens.find(String(block.get("when", "in_range")))
			block["when"] = drop_whens[(drop_pos + 1) % drop_whens.size()]


## 程序积木使用的受限目标解析（不暴露场景节点）。
## 九阶段：取消手动选目标后，编程飞控暂按「最近的存活敌人」解析（后续大改时再扩展）。
func program_target_point(player_index: int, target_kind: String) -> Vector3:
	var st: PlayerState = players[player_index]
	var enemy_index := _nearest_enemy_index(st)
	if enemy_index < 0:
		return st.island.base_node.global_position
	var target: PlayerState = players[enemy_index]
	match target_kind:
		"enemy_lab":
			if target.lab_alive and target.lab_node != null and is_instance_valid(target.lab_node):
				return target.lab_node.global_position
			return target.island.base_node.global_position
		"enemy_npc":
			for w in target.workers:
				if is_instance_valid(w):
					return (w as Node3D).global_position
			return target.island.base_node.global_position
		_:
			return target.island.base_node.global_position


## 程序积木投放航弹：每次投放 1 枚（双弹挂架可分两次投放），返回是否成功投放。
func program_drop_bomb(drone: Drone, facility: Dictionary) -> bool:
	if drone == null or not is_instance_valid(drone) or not drone.alive or not drone.has_bomb:
		return false
	if facility.is_empty():
		return false
	var attacker: PlayerState = drone.state
	var target: PlayerState = facility["player"]
	var kind := String(facility["kind"])
	drone.bombs -= 1
	Explosion.burst(self, drone.global_position + Vector3(0, -8, 0), Color(1.0, 0.6, 0.2), Visibility.layers_for_players([attacker.index, target.index]), 1.5)
	_apply_bomb(attacker, target, kind, facility.get("node", null))
	rigs[attacker.index].hud.flash_hint("编程无人机投放航弹：命中%s的%s" % [target.display_name, _kind_name(kind)])
	return true


## 手动装填苍穹拦截弹（消耗铁/铜；可连续装填多枚）
func reload_interceptor(index: int) -> void:
	if finished:
		return
	var st: PlayerState = players[index]
	if st == null or not st.alive:
		return
	var msg: String = st.aa_reload()
	rigs[index].hud.flash_hint(msg)


func _on_power_plant_researched(player_index: int, level: int) -> void:
	var st: PlayerState = players[player_index]
	if st == null or st.island == null:
		return
	st.power_plant_level = level
	var node := st.island.power_plant_node
	if node == null or not is_instance_valid(node):
		node = Buildings.add_power_plant(st.island, level)
	else:
		Buildings.upgrade_power_plant(node, st.island, level)
	st.island.power_plant_node = node
	st.island.power_plant_level = level
	st.emit_changed()


func _on_research_completed(tech_id: String, player_index: int) -> void:
	var st: PlayerState = players[player_index]
	match tech_id:
		"drone_factory":
			Buildings.add_drone_pad(st.island, st)
		"sky_guard":
			Buildings.add_sky_guard(st.island, st)
		"power_plant":
			_on_power_plant_researched(player_index, 1)
		"power_plant_l2":
			_on_power_plant_researched(player_index, 2)
		"power_plant_l3":
			_on_power_plant_researched(player_index, 3)
	var def := GameConst.tech_def(tech_id)
	rigs[player_index].hud.flash_hint("研究完成：%s" % String(def.get("name", tech_id)))
	if tech_id == "sky_guard_l2" or tech_id == "sky_guard_l3" or tech_id == "sky_guard_l4":
		rigs[player_index].hud.flash_hint("苍穹升级完成：拦截冷却 %.0f 秒" % st.aa_cooldown_max())
	st.emit_changed()


# ---------------------------------------------------------------- 无人机

func produce_drone(index: int) -> void:
	if finished:
		return
	var st: PlayerState = players[index]
	if not st.alive:
		return
	if not st.tech_done("drone_factory"):
		rigs[index].hud.flash_hint("需先研究「无人机生产线发射塔」")
		return
	# 八阶段：无人机生产必须已有发电厂供电
	if not st.tech_done("power_plant"):
		rigs[index].hud.flash_hint("需先研究「发电厂」为生产线供电")
		return
	if st.drone != null and is_instance_valid(st.drone):
		rigs[index].hud.flash_hint("已有一架无人机在执行任务")
		return
	if st.drone_ready:
		rigs[index].hud.flash_hint("无人机主体已经生产完成")
		return
	if st.drone_production_timer > 0.0:
		rigs[index].hud.flash_hint("无人机生产中：还需 %.0f 秒" % st.drone_production_timer)
		return
	if not st.can_afford(GameConst.DRONE_BODY_COST):
		rigs[index].hud.flash_hint("资源不足：需要 %s" % st.cost_text(GameConst.DRONE_BODY_COST))
		return
	st.spend(GameConst.DRONE_BODY_COST)
	st.drone_ready = false
	var duration: float = GameConst.drone_production_time_for_power(maxi(st.power_plant_level, 1))
	st.drone_production_total = duration
	st.drone_production_timer = duration
	st.drone_production_fuel_acc = 0.0
	st.drone_production_stalled = st.get_resource("wood") <= 0
	st.emit_changed()
	rigs[index].hud.flash_hint("无人机开始生产：%.0f 秒，发电厂每秒消耗 1 木头" % duration)


func mount_bomb(index: int) -> void:
	if finished:
		return
	var st: PlayerState = players[index]
	if not st.tech_done("drone_bomb"):
		rigs[index].hud.flash_hint("需先研究「无人机航弹」")
		return
	# 十一阶段：允许在生产前/生产中预先挂载（配合「自动起飞」：生产完成即自动升空，来不及临时挂弹）
	if st.drone != null and is_instance_valid(st.drone):
		rigs[index].hud.flash_hint("无人机执行中，任务结束后再挂载航弹")
		return
	var slots: int = st.bomb_slots()
	if st.drone_bombs >= slots:
		if slots < GameConst.DRONE_BOMB_SLOTS_DUAL and not st.tech_done("drone_bomb_slot"):
			rigs[index].hud.flash_hint("挂载槽位已满（%d/%d）· 研究「双弹挂架」可挂 2 枚" % [st.drone_bombs, slots])
		else:
			rigs[index].hud.flash_hint("挂载槽位已满（%d/%d）" % [st.drone_bombs, slots])
		return
	if not st.can_afford(GameConst.DRONE_BOMB_COST):
		rigs[index].hud.flash_hint("资源不足：需要 %s" % st.cost_text(GameConst.DRONE_BOMB_COST))
		return
	st.spend(GameConst.DRONE_BOMB_COST)
	st.drone_bombs += 1
	st.emit_changed()
	rigs[index].hud.flash_hint("已挂载航弹 %d/%d（每枚命中造成 %d 伤害）" % [st.drone_bombs, slots, GameConst.DRONE_BOMB_DAMAGE])


func cycle_drone_controller(index: int) -> void:
	if finished:
		return
	var st: PlayerState = players[index]
	var avail := st.available_controllers()
	if avail.is_empty():
		rigs[index].hud.flash_hint("需先研究飞控模块（自动/远控/编程）")
		return
	var pos: int = avail.find(st.drone_controller)
	pos = (pos + 1) % avail.size()
	st.drone_controller = String(avail[pos])
	st.emit_changed()
	rigs[index].hud.flash_hint("飞控模块：%s" % _controller_label(st.drone_controller))


## 十一阶段：切换「自动起飞」开关（仅自动飞控可用）。
## 开启后，无人机主体生产完成时自动发射飞向随机敌方岛屿；若当前已生产完成则立刻起飞。
func toggle_auto_launch(index: int) -> bool:
	if finished:
		return false
	var st: PlayerState = players[index]
	if st == null or not st.alive:
		return false
	if not st.tech_done("drone_autopilot"):
		rigs[index].hud.flash_hint("需先研究「无人机自动飞控」")
		return false
	if st.drone_controller != "auto":
		rigs[index].hud.flash_hint("自动起飞仅适用于自动飞控：请先把飞控模块切换为自动飞控")
		return false
	st.drone_auto_launch = not st.drone_auto_launch
	st.emit_changed()
	if st.drone_auto_launch:
		if st.drone_has_bomb:
			rigs[index].hud.flash_hint("自动起飞：已开启（生产完成后自动飞向敌方岛屿）")
		else:
			rigs[index].hud.flash_hint("自动起飞：已开启（当前未挂载航弹，可先挂载再开始生产）")
		# 已经生产好但还没起飞的无人机：开启后立刻自动起飞
		if st.drone_ready and st.drone_production_timer <= 0.0:
			_try_auto_launch(index)
	else:
		rigs[index].hud.flash_hint("自动起飞：已关闭（需手动发射）")
	return st.drone_auto_launch


## 十一阶段：无人机主体生产完成回调 → 触发自动起飞判定。
func _on_drone_produced(index: int) -> void:
	_try_auto_launch(index)


## 十一阶段：自动起飞判定——自动飞控 + 自动起飞开启 + 主体就绪 + 无在飞无人机 + 有存活敌人时自动发射。
func _try_auto_launch(index: int) -> Drone:
	if finished or index < 0 or index >= players.size():
		return null
	var st: PlayerState = players[index]
	if st == null or not st.alive:
		return null
	if not st.drone_auto_launch or st.drone_controller != "auto" or not st.tech_done("drone_autopilot"):
		return null
	if not st.drone_ready or st.drone_production_timer > 0.0:
		return null
	if st.drone != null and is_instance_valid(st.drone):
		return null
	if _alive_enemy_indices(st).is_empty():
		rigs[index].hud.flash_hint("自动起飞待命：当前没有可攻击的敌方目标")
		return null
	var launched := launch_drone(index, {"controller": "auto"})
	if launched != null:
		if launched.bombs <= 0:
			rigs[index].hud.flash_hint("自动起飞：无人机已升空（未挂载航弹，不会造成伤害）")
		else:
			rigs[index].hud.flash_hint("自动起飞：无人机已升空，飞向随机敌方岛屿")
	return launched


func _controller_label(controller: String) -> String:
	match controller:
		"auto":
			return "自动飞控（50% 飞丢）"
		"remote":
			return "远控飞控（雷达 30×30）"
		"programmable":
			return "编程飞控（积木）"
	return "无"


func launch_drone(index: int, override: Dictionary = {}) -> Drone:
	var st: PlayerState = players[index]
	if finished or not st.alive:
		return null
	if not st.tech_done("drone_factory"):
		rigs[index].hud.flash_hint("需先研究「无人机生产线发射塔」")
		return null
	if st.drone != null and is_instance_valid(st.drone):
		rigs[index].hud.flash_hint("已有一架无人机在执行任务")
		return null
	if st.drone_production_timer > 0.0:
		rigs[index].hud.flash_hint("无人机生产中：还需 %.0f 秒" % st.drone_production_timer)
		return null
	if not st.drone_ready:
		rigs[index].hud.flash_hint("请先生产无人机主体")
		return null
	var controller: String = String(override.get("controller", st.drone_controller))
	if controller == "":
		rigs[index].hud.flash_hint("请先选择飞控模块")
		return null
	var program: DroneProgram = null
	if controller == "programmable":
		var program_dict: Dictionary = override.get("program", st.drone_program)
		program = DroneProgram.from_dict(program_dict)
		var err := program.validate()
		if err != "":
			rigs[index].hud.flash_hint("程序无效：%s" % err)
			return null
	# 九阶段：挂载数量（测试可注入 bombs；兼容旧 has_bomb 注入 = 1 枚）
	var bombs: int = int(override.get("bombs", -1))
	if bombs < 0:
		if override.has("has_bomb"):
			bombs = 1 if bool(override.get("has_bomb")) else 0
		else:
			bombs = st.drone_bombs
	bombs = clampi(bombs, 0, st.bomb_slots())
	# 九阶段：目标由各攻击单位自行决定——自动飞控起飞时随机选择一名存活敌人；
	# 编程飞控暂按最近敌人；远控只校验存在敌人（目标仅用于初始朝向与旧测试注入）。
	var target_index := -1
	if override.has("target_index"):
		target_index = int(override.get("target_index"))
	elif controller == "auto":
		target_index = _random_enemy_index(st)
	else:
		target_index = _nearest_enemy_index(st)
	if target_index < 0 or target_index >= players.size():
		rigs[index].hud.flash_hint("没有可攻击的目标")
		return null
	var target: PlayerState = players[target_index]
	if not target.alive:
		rigs[index].hud.flash_hint("目标已被摧毁")
		return null
	var lost := false
	if controller == "auto":
		var roll: float = float(override.get("lost_roll", rng.randf()))
		lost = GameConst.autopilot_is_lost(roll)
	var from: Vector3
	if st.drone_pad_node != null and is_instance_valid(st.drone_pad_node):
		from = st.drone_pad_node.global_position + Vector3(0.0, 1.5, 0.0)
	else:
		from = st.island.base_node.global_position + Vector3(0.0, 8.0, 0.0)
	var target_point: Vector3 = target.island.base_node.global_position
	if lost:
		var offset := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
		if offset.length() < 0.1:
			offset = Vector3(1, 0, 0)
		target_point += offset.normalized() * GameConst.AUTOPILOT_LOST_OFFSET
	var drone := Drone.new()
	add_child(drone)
	drone.setup(self, st, controller, bombs, lost, target_index, from, target_point)
	if controller == "programmable" and program != null:
		drone.setup_program(program)
	drone.finished.connect(_on_drone_finished)
	st.drone = drone
	st.drone_ready = false
	st.drone_bombs = 0
	st.drones_launched += 1
	st.emit_changed()
	if controller == "remote":
		rigs[index].hud.show_radar(drone)
	# 发射后关闭面板，避免面板输入路由阻塞无人机方向控制
	rigs[index].hud.close_panel()
	var lost_text := "（自动飞控：成功/失败各 50%）" if controller == "auto" else ""
	if controller == "programmable" and program != null:
		rigs[index].hud.flash_hint("编程飞控已发射：%s" % program.summary())
	else:
		rigs[index].hud.flash_hint("无人机已发射：%s%s" % [_controller_label(controller), lost_text])
	return drone


func get_remote_drone(index: int) -> Drone:
	if index < 0 or index >= players.size():
		return null
	var st: PlayerState = players[index]
	if st.drone != null and is_instance_valid(st.drone) and st.drone.alive and st.drone.mode == "remote":
		return st.drone
	return null


## 十二阶段：远控无人机转向/加速。主机本地直接驱动；客户端发给主机（主机统一推进无人机）。
func steer_remote_drone(index: int, steer_vec: Vector2, boost: bool) -> void:
	if net_client:
		if _net != null and _net.has_method("send_drone_input"):
			_net.send_drone_input(steer_vec, boost)
		return
	var drone := get_remote_drone(index)
	if drone == null:
		return
	drone.steer(steer_vec)
	drone.set_boost(boost)


## 十二阶段：联机客户端指令转发（主机端 RPC 执行）。返回 true 表示已发送（调用方应立即 return）。
## args 约定：调用方统一在首位带本玩家 index（[index, ...参数]）；发送时剥掉首位，主机已由 peer→slot 确定席位。
func _delegate_cmd(index: int, cmd: String, args: Array = []) -> bool:
	if not net_client:
		return false
	if _net == null and has_node("/root/Net"):
		_net = get_node("/root/Net")
	if _net != null and _net.has_method("send_command"):
		var payload: Array = args.slice(1) if not args.is_empty() else []
		_net.send_command(cmd, payload)
		return true
	return false


func _get_net() -> Node:
	if _net == null and has_node("/root/Net"):
		_net = get_node("/root/Net")
	return _net


## 九阶段：远控无人机手动投掷航弹——每次按键投 1 枚；附近有敌方设施则结算，否则落空爆炸。
## 投完最后一枚后无人机结束任务；还有剩余航弹时继续飞行（可再次投掷）。
func detonate_remote_drone(index: int) -> void:
	if _delegate_cmd(index, "detonate_remote", [index]):
		return
	if finished:
		return
	var st: PlayerState = players[index]
	if st == null or not st.alive:
		return
	var drone := get_remote_drone(index)
	if drone == null:
		rigs[index].hud.flash_hint("当前没有可投弹的远控无人机")
		return
	if not drone.has_bomb:
		rigs[index].hud.flash_hint("无人机未挂载航弹，无法投掷")
		return
	var facility := find_enemy_facility(index, drone.global_position, GameConst.DRONE_DETONATE_RADIUS)
	var msg := ""
	if facility.is_empty():
		Explosion.burst(self, drone.global_position + Vector3(0, -8, 0), Color(1.0, 0.6, 0.2), Visibility.PUBLIC_LAYER, 1.2)
		msg = "手动投掷航弹：附近没有敌方目标"
	else:
		var target: PlayerState = facility["player"]
		Explosion.burst(self, drone.global_position + Vector3(0, -8, 0), Color(1.0, 0.6, 0.2), Visibility.layers_for_players([index, target.index]), 1.5)
		_apply_bomb(st, target, String(facility["kind"]), facility.get("node", null))
		msg = "手动投掷航弹：命中%s的%s" % [target.display_name, _kind_name(String(facility["kind"]))]
	drone.bombs -= 1
	if drone.bombs <= 0:
		drone.take_down()
	else:
		msg += "（还剩 %d 枚 · %s 继续投掷）" % [drone.bombs, rigs[index].hud.key_name("detonate")]
	rigs[index].hud.flash_hint(msg)


func _on_drone_finished(drone: Drone) -> void:
	if not is_instance_valid(drone):
		return
	var owner_state: PlayerState = drone.state
	if owner_state != null and owner_state.drone == drone:
		owner_state.drone = null
		owner_state.emit_changed()
		if drone.mode == "remote":
			rigs[owner_state.index].hud.hide_radar()
	drone.queue_free()


func on_auto_drone_arrived(drone: Drone) -> void:
	var st: PlayerState = drone.state
	if drone.lost:
		Explosion.burst(self, drone.global_position + Vector3(0, -8, 0), st.color, Visibility.layers_for_players([st.index]), 1.2)
		rigs[st.index].hud.flash_hint("自动飞控无人机飞丢了，未抵达敌岛上空")
		return
	if drone.target_index < 0 or drone.target_index >= players.size():
		return
	var target: PlayerState = players[drone.target_index]
	if not target.alive:
		rigs[st.index].hud.flash_hint("目标已被摧毁，无人机自毁")
		return
	Explosion.burst(self, drone.global_position + Vector3(0, -8, 0), Color(1.0, 0.6, 0.2), Visibility.layers_for_players([st.index, target.index]), 1.5)
	var roll := rng.randf()
	var kind := "base"
	if roll < 0.55:
		kind = "base"
	elif roll < 0.8 and target.lab_alive:
		kind = "lab"
	elif target.alive_npc_count() > 0:
		kind = "npc"
	else:
		kind = "base"
	if not drone.has_bomb:
		rigs[st.index].hud.flash_hint("无人机未挂载航弹，抵达但未造成伤害")
		return
	# 自动飞控抵达后一次投下全部剩余航弹（单枚 60，双弹 120）
	var drop_count: int = maxi(drone.bombs, 1)
	drone.bombs = 0
	_apply_bomb(st, target, kind, null, drop_count)
	rigs[st.index].hud.flash_hint("自动无人机命中%s的%s（%d 枚航弹）" % [target.display_name, _kind_name(kind), drop_count])


func on_drone_lost_over_sea(drone: Drone) -> void:
	Explosion.burst(self, drone.global_position + Vector3(0, -8, 0), drone.state.color, Visibility.PUBLIC_LAYER, 1.0)
	rigs[drone.state.index].hud.flash_hint("无人机在海上失联")


## 九阶段：航弹结算——bomb_count 枚航弹；基地按 60×枚数扣血，研究所/ NPC 仍按单次摧毁（统计按枚数累计）。
func _apply_bomb(attacker: PlayerState, target: PlayerState, kind: String, node: Node = null, bomb_count: int = 1) -> void:
	var bombs: int = maxi(bomb_count, 1)
	match kind:
		"base":
			var dmg: int = GameConst.DRONE_BOMB_DAMAGE * bombs
			target.take_damage(dmg)
			if attacker != null:
				attacker.damage_dealt += dmg
			rigs[target.index].hud.flash_hit()
			rigs[target.index].add_shake(0.45)
			rigs[target.index].vibrate_hit()
			_spawn_damage_text(target.island.base_node.global_position, dmg, Color(1.0, 0.72, 0.3), Visibility.PUBLIC_LAYER)
			rigs[target.index].hud.flash_hint("遭受无人机航弹 -%d" % dmg)
		"lab":
			target.destroy_lab()
			var lab_score: int = 60 * bombs
			if attacker != null:
				attacker.damage_dealt += lab_score
			rigs[target.index].hud.flash_hit()
			rigs[target.index].add_shake(0.4)
			rigs[target.index].vibrate_hit()
			_spawn_damage_text(target.island.base_node.global_position + Vector3(0, 2, 0), lab_score, Color(1.0, 0.72, 0.3), Visibility.PUBLIC_LAYER)
			rigs[target.index].hud.flash_hint("研究所被无人机摧毁！")
		"npc":
			if attacker != null:
				attacker.damage_dealt += 30 * bombs
			rigs[target.index].vibrate_hit()
			var npc: Node = node if node != null and is_instance_valid(node) else null
			if npc == null:
				for w in target.workers:
					if is_instance_valid(w):
						npc = w
						break
			if npc != null:
				_destroy_npc(target, npc)


func _destroy_npc(target: PlayerState, npc: Node) -> void:
	target.remove_worker(npc)
	if is_instance_valid(npc):
		npc.die()
	rigs[target.index].hud.flash_hint("NPC 被摧毁")
	if target.alive_npc_count() == 0 and target.alive:
		_spawn_npc(target.index, true)
		rigs[target.index].hud.flash_hint("最后一个 NPC 被摧毁，矿场立刻补充一名")


func _kind_name(kind: String) -> String:
	match kind:
		"base":
			return "基地"
		"lab":
			return "研究所"
		"npc":
			return "NPC"
	return kind


func find_enemy_facility(player_index: int, world_pos: Vector3, radius: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for p in players:
		if p.index == player_index or not p.alive or p.island == null:
			continue
		if p.island.base_node != null:
			var d: float = _flat_dist(p.island.base_node.global_position, world_pos)
			if d <= radius + 5.0 and d < best_d:
				best_d = d
				best = {"player": p, "kind": "base", "node": p.island.base_node}
		if p.lab_alive and p.lab_node != null and is_instance_valid(p.lab_node):
			var dl: float = _flat_dist(p.lab_node.global_position, world_pos)
			if dl <= radius + 4.0 and dl < best_d:
				best_d = dl
				best = {"player": p, "kind": "lab", "node": p.lab_node}
		for w in p.workers:
			if not is_instance_valid(w):
				continue
			var dw: float = _flat_dist(w.global_position, world_pos)
			if dw <= radius and dw < best_d:
				best_d = dw
				best = {"player": p, "kind": "npc", "node": w}
	return best


## 无人机在高度 10 飞行，碰撞判定使用水平面距离，避免垂直偏差导致永远无法接触地面单位。
func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---------------------------------------------------------------- 通用特效 / 胜负

func spawn_explosion(pos: Vector3, color: Color) -> void:
	Explosion.burst(self, pos, color, Visibility.PUBLIC_LAYER, 1.0)
	# 十二阶段：联机主机广播爆炸特效给客户端
	if net_online and not net_client and not _net_applying_fx:
		var n := _get_net()
		if n != null and n.has_method("broadcast_fx"):
			n.broadcast_fx("explosion", {"pos": pos, "color": color})


## 按玩家输入设备发送提示（键鼠玩家只看到键鼠提示，手柄玩家只看到手柄提示）。
func _hint(index: int, kb_text: String, pad_text: String) -> void:
	if index < 0 or index >= players.size():
		return
	var txt := kb_text if players[index].kind == "keyboard" else pad_text
	rigs[index].hud.flash_hint(txt)


## 世界空间飘字（伤害数字）
func _spawn_damage_text(pos: Vector3, amount: int, color: Color, layers: int = Visibility.PUBLIC_LAYER) -> void:
	var lbl := Label3D.new()
	lbl.text = "-%d" % amount
	lbl.font_size = 56
	lbl.pixel_size = 0.02
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = color
	lbl.outline_size = 8
	lbl.layers = layers
	add_child(lbl)
	lbl.global_position = pos + Vector3(0.0, 2.6, 0.0)
	var tween := create_tween()
	tween.tween_property(lbl, "global_position", lbl.global_position + Vector3(0.0, 4.0, 0.0), 0.9)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 0.9)
	tween.tween_callback(lbl.queue_free)


## 九阶段：采集飘字通用实现（向上飘 + 淡出，可按玩家色/资源色着色）。
func _spawn_resource_label(pos: Vector3, text: String, color: Color, layers: int) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 52
	lbl.pixel_size = 0.02
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = color
	lbl.outline_size = 10
	lbl.outline_modulate = MeshKit.PAPER_INK
	lbl.layers = layers
	add_child(lbl)
	lbl.global_position = pos
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(lbl, "global_position", lbl.global_position + Vector3(0.0, 3.6, 0.0), 1.0)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 1.0).set_delay(0.25)
	tween.tween_callback(lbl.queue_free)
	return lbl


## 九阶段：采集资源飘字——在对应资源建筑（林场/矿场）上方显示「木头+10 / 铁+8 铜+8」。
## 同一建筑 0.15 秒内的多次采集合并成一条（多个 NPC 同时进出矿场不重叠刷屏）。
func spawn_resource_gain(index: int, gains: Dictionary) -> void:
	if index < 0 or index >= players.size():
		return
	var st: PlayerState = players[index]
	if st == null or st.island == null or gains.is_empty():
		return
	var is_wood_only: bool = gains.has("wood") and not gains.has("iron") and not gains.has("copper")
	var key := "%d:%s" % [index, "wood" if is_wood_only else "mine"]
	var buf: Dictionary = _resource_gain_buffer.get(key, {})
	if buf.is_empty():
		buf = {"gains": {}, "token": 0, "is_wood": is_wood_only}
	for r in GameConst.RESOURCES:
		var id := String(r["id"])
		if gains.has(id) and int(gains[id]) > 0:
			buf["gains"][id] = int(buf["gains"].get(id, 0)) + int(gains[id])
	buf["token"] = int(buf["token"]) + 1
	buf["is_wood"] = is_wood_only
	_resource_gain_buffer[key] = buf
	var token: int = int(buf["token"])
	get_tree().create_timer(GameConst.RESOURCE_FLOAT_MERGE_TIME).timeout.connect(_flush_resource_gain.bind(key, token), CONNECT_ONE_SHOT)


func _flush_resource_gain(key: String, token: int) -> void:
	# 十二阶段：对局节点已离树（测试清理/返回主菜单）时不再生成飘字（SceneTree 定时器可能晚于节点移除触发）
	if not is_inside_tree():
		return
	var buf: Dictionary = _resource_gain_buffer.get(key, {})
	if buf.is_empty() or int(buf.get("token", -1)) != token:
		return
	_resource_gain_buffer.erase(key)
	var index: int = int(String(key).split(":")[0])
	if index < 0 or index >= players.size():
		return
	var st: PlayerState = players[index]
	if st == null or st.island == null:
		return
	var parts: Array = []
	for r in GameConst.RESOURCES:
		var id := String(r["id"])
		if buf["gains"].has(id) and int(buf["gains"][id]) > 0:
			parts.append("%s+%d" % [String(r["name"]), int(buf["gains"][id])])
	if parts.is_empty():
		return
	var text := "  ".join(parts)
	var is_wood_only: bool = bool(buf.get("is_wood", false))
	var camp: Node3D = st.island.lumber_camp if is_wood_only else st.island.mine_camp
	var base_pos: Vector3 = st.island.base_node.global_position if st.island.base_node != null else Vector3.ZERO
	var anchor: Vector3 = (camp.global_position if camp != null and is_instance_valid(camp) else base_pos) + Vector3(0.0, 7.2 if is_wood_only else 6.8, 0.0)
	var color := Color(1.0, 0.88, 0.52) if is_wood_only else Color(1.0, 0.86, 0.55)
	_spawn_resource_label(anchor, text, color, Visibility.owner_layers(index))


func _on_player_eliminated(st: PlayerState) -> void:
	st.eliminated_at = elapsed_time
	elimination_order.append(st.index)
	if st.drone != null and is_instance_valid(st.drone):
		st.drone.take_down()
	for w in st.workers:
		if is_instance_valid(w):
			w.die()
	st.workers.clear()
	if st.island:
		st.island.darken()
	rigs[st.index].hud.show_defeated()
	rigs[st.index].hud.hide_radar()
	rigs[st.index].hud.enter_spectator_mode()
	clear_hover(st.index)
	var alive: Array = []
	for p in players:
		if p.alive:
			alive.append(p)
	if alive.size() <= 1 and not finished:
		finished = true
		_show_settlement(alive[0] if alive.size() == 1 else null)
	else:
		# 仍有 ≥2 名玩家存活：缩小被淘汰玩家的显示区域（底部缩略条 + 游戏结束画面）
		_apply_layout()


func settlement_visible() -> bool:
	return _settlement_root != null and is_instance_valid(_settlement_root)


## 手柄 A 在结算画面激活当前聚焦按钮；返回是否成功激活。
func _activate_settlement_focus() -> bool:
	if not settlement_visible():
		return false
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is BaseButton:
		(focus_owner as BaseButton).pressed.emit()
		return true
	return false


func _show_settlement(winner: PlayerState) -> void:
	_settlement_root = Control.new()
	_settlement_root.theme = load("res://assets/theme/ui_theme.tres")
	_settlement_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settlement_root.mouse_filter = Control.MOUSE_FILTER_STOP
	victory_layer.add_child(_settlement_root)

	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.09, 0.13, 0.78)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settlement_root.add_child(bg)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIStyle.panel_style())
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -700.0
	card.offset_top = -360.0
	card.offset_right = 700.0
	card.offset_bottom = 360.0
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_settlement_root.add_child(card)

	var vb := VBoxContainer.new()
	vb.anchor_left = 0.5
	vb.anchor_top = 0.5
	vb.anchor_right = 0.5
	vb.anchor_bottom = 0.5
	vb.offset_left = -660.0
	vb.offset_top = -330.0
	vb.offset_right = 660.0
	vb.offset_bottom = 330.0
	vb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	vb.grow_vertical = Control.GROW_DIRECTION_BOTH
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	_settlement_root.add_child(vb)

	var title := Label.new()
	if winner:
		title.text = "%s 胜利！" % winner.display_name
		title.add_theme_color_override("font_color", winner.color)
	else:
		title.text = "同归于尽"
	title.add_theme_font_size_override("font_size", 62)
	title.add_theme_color_override("font_outline_color", Color(0.20, 0.23, 0.28))
	title.add_theme_constant_override("outline_size", 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "对局结算 · 时长 %d 秒" % int(round(elapsed_time))
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", UIStyle.MINT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)

	var stats_panel := PanelContainer.new()
	stats_panel.add_theme_stylebox_override("panel", UIStyle.flat_panel(UIStyle.PANEL_DARK, 0.92))
	stats_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(stats_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	stats_panel.add_child(margin)
	var stats_vb := VBoxContainer.new()
	stats_vb.add_theme_constant_override("separation", 6)
	margin.add_child(stats_vb)
	for p in players:
		var result := "胜利"
		if not p.alive:
			result = "淘汰"
		elif winner == null or p != winner:
			result = "失败"
		var line := Label.new()
		line.add_theme_font_size_override("font_size", 17)
		line.add_theme_color_override("font_color", p.color.lightened(0.25))
		line.text = "%s（%s）  %s   基地 %d/%d   木%d 铁%d 铜%d   研究%d  NPC%d  弩炮Lv%d  无人机%d  苍穹拦截%d  造成伤害%d" % [
			p.display_name, p.island_name, result, p.base_hp, GameConst.BASE_HP,
			p.get_resource("wood"), p.get_resource("iron"), p.get_resource("copper"),
			p.research_done_count(), p.alive_npc_count(), p.ballista_level,
			p.drones_launched, p.interceptors_fired, p.damage_dealt,
		]
		stats_vb.add_child(line)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	vb.add_child(buttons)
	var restart_btn := Button.new()
	restart_btn.text = "再来一局"
	restart_btn.custom_minimum_size = Vector2(240, 58)
	restart_btn.add_theme_font_size_override("font_size", 24)
	restart_btn.pressed.connect(_restart_match)
	buttons.add_child(restart_btn)
	if net_online and net_client:
		restart_btn.text = "等待主机重开…"
		restart_btn.disabled = true
	var menu_btn := Button.new()
	menu_btn.text = "返回主菜单"
	menu_btn.custom_minimum_size = Vector2(240, 58)
	menu_btn.add_theme_font_size_override("font_size", 24)
	menu_btn.pressed.connect(_return_to_menu)
	buttons.add_child(menu_btn)
	if restart_btn.disabled:
		menu_btn.grab_focus()
	else:
		restart_btn.grab_focus()

	var hint := Label.new()
	hint.text = "回车 / 手柄 A：激活当前按钮（默认「再来一局」）    ·    Esc / 手柄 B：返回主菜单"
	hint.add_theme_font_size_override("font_size", 16)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", UIStyle.TEXT_DIM)
	vb.add_child(hint)

	var credits := Label.new()
	credits.text = "鸣谢：UI 风格参考 ModuleCode / GodotGameUI · 字体 ZCOOL KuaiLe（SIL OFL）· Godot Engine"
	credits.add_theme_font_size_override("font_size", 13)
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credits.add_theme_color_override("font_color", Color(0.70, 0.80, 0.75, 0.85))
	vb.add_child(credits)


func _restart_match() -> void:
	if _changing_scene:
		return
	if net_online:
		var n := _get_net()
		if net_client:
			# 客户端不自行重开：等主机结算后按「再来一局」广播重开；或返回主菜单
			_return_to_menu()
			return
		if n != null and n.has_method("host_restart_match"):
			_changing_scene = true
			get_tree().paused = false
			n.host_restart_match()
			return
	_changing_scene = true
	get_tree().paused = false
	call_deferred("_change_scene", "res://scenes/game.tscn")


# ================================================================ 十二阶段：联机快照 / 指令 / 提示 / 特效

func _ensure_replicator() -> RefCounted:
	if _replicator != null:
		return _replicator
	if ResourceLoader.exists("res://scripts/net/game_replicator.gd"):
		var script = load("res://scripts/net/game_replicator.gd")
		if script != null:
			_replicator = script.new()
	return _replicator


## 主机：抓取整局快照（由 Net 每 0.1s 广播）。
func net_capture_snapshot() -> Dictionary:
	var rep = _ensure_replicator()
	if rep == null or not rep.has_method("capture"):
		return {}
	return rep.capture(self)


## 客户端：应用主机快照（状态、NPC/弩炮/无人机、淘汰与结算）。
func net_apply_snapshot(snap: Dictionary) -> void:
	var rep = _ensure_replicator()
	if rep == null or not rep.has_method("apply"):
		return
	rep.apply(self, snap)


## 主机：执行来自客户端（其自己席位）的指令（白名单）。
func net_execute_command(slot: int, cmd: String, args: Array) -> void:
	if net_client or slot < 0 or slot >= players.size() or players[slot] == null:
		return
	if finished:
		return
	match cmd:
		"build_ballista":
			build_ballista(slot)
		"open_aim_panel":
			open_aim_panel(slot)
		"adjust_aim":
			if args.size() >= 2:
				adjust_aim(slot, float(args[0]), float(args[1]))
		"fire_ballista_aimed":
			fire_ballista_aimed(slot)
		"quick_fire_ballista":
			quick_fire_ballista(slot)
		"gather_camp":
			if args.size() >= 1:
				_order_gather_camp(slot, String(args[0]))
		"gather_type":
			if args.size() >= 1:
				order_gather_nearest(slot, int(args[0]))
		"gather_mine":
			order_gather_mine(slot)
		"start_research":
			if args.size() >= 1:
				start_research(slot, String(args[0]))
		"ops_confirm":
			if args.size() >= 1:
				_ops_confirm(slot, int(args[0]))
		"program_confirm":
			if args.size() >= 1:
				_program_confirm(slot, int(args[0]))
		"program_move":
			if args.size() >= 1:
				program_move_selected(slot, int(args[0]))
		"detonate_remote":
			detonate_remote_drone(slot)


## 主机：应用远程客户端发来的远控无人机转向/加速。
func net_execute_drone_input(slot: int, vec: Vector2, boost: bool) -> void:
	if net_client:
		return
	var d := get_remote_drone(slot)
	if d == null:
		return
	d.steer(vec)
	d.set_boost(boost)


## 客户端：显示主机广播的 HUD 提示（不再次广播，避免回环）。
func net_apply_hint(index: int, text: String) -> void:
	if index < 0 or index >= rigs.size() or rigs[index] == null:
		return
	_net_applying_hint = true
	rigs[index].hud.flash_hint(text)
	_net_applying_hint = false


## 主机 HUD 提示统一出口：本机产生的提示广播给全部客户端（远程玩家分屏也能看到自己的提示）。
func _net_on_hint(index: int, text: String) -> void:
	if not net_online or net_client or _net_applying_hint:
		return
	var n := _get_net()
	if n != null and n.has_method("broadcast_hint"):
		n.broadcast_hint(index, text)


## 客户端：瞬时特效（爆炸）。
func net_apply_fx(kind: String, data: Dictionary) -> void:
	if kind == "explosion":
		_net_applying_fx = true
		spawn_explosion(data.get("pos", Vector3.ZERO), data.get("color", Color(1, 0.7, 0.3)))
		_net_applying_fx = false


## 客户端：重连回同一局后调用（清掉重连提示）。
func net_on_reconnected() -> void:
	_net_applying_hint = true
	for i in range(players.size()):
		if i < rigs.size() and rigs[i] != null and rigs[i].is_local_control:
			rigs[i].hud.flash_hint("已重新连接主机（ID %d），继续对局" % Session.client_id)
	_net_applying_hint = false


func _on_net_connection_lost(reason: String) -> void:
	for i in range(players.size()):
		if i < rigs.size() and rigs[i] != null and rigs[i].is_local_control:
			rigs[i].hud.flash_hint("联机中断：%s — 正在用 ID %d 自动重连…" % [reason, Session.client_id])


func _on_net_reconnecting(attempt: int) -> void:
	if attempt <= 0:
		return
	for i in range(players.size()):
		if i < rigs.size() and rigs[i] != null and rigs[i].is_local_control:
			rigs[i].hud.flash_hint("断线重连中（第 %d 次）· ID %d…" % [attempt, Session.client_id])


func _on_net_reconnected() -> void:
	net_on_reconnected()
