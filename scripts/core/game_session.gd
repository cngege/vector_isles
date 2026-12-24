extends RefCounted
## 跨场景共享的本局玩家名单（静态存储，场景切换后保持）。
## 由各场景通过 preload 引用，避免依赖自动加载/全局类名缓存。
## 十二阶段：增加联机对局信息（online/role/match_seed/local_slots/client_id）。
## 玩家字典：{kind, joy_device, name, color, local:bool, client_id:int, peer_id:int}

static var players: Array = []
static var online := false
static var role := "local"          # local / host / client
static var match_seed := 0
static var local_slots: Array = []   # 本机操控的玩家席位（离线=全部；主机=本机本地玩家；客户端=自己分配的席位）
static var client_id := 0            # 本机在联机大厅被分配的持久 ID（0 = 未分配/主机）
static var my_slot := -1             # 客户端自己的玩家席位


static func reset() -> void:
	players.clear()
	online = false
	role = "local"
	match_seed = 0
	local_slots.clear()
	client_id = 0
	my_slot = -1


static func add_player(kind: String, joy_device: int, display_name: String, color: Color, local: bool = true, p_client_id: int = 0, peer_id: int = 1) -> void:
	players.append({
		"kind": kind,
		"joy_device": joy_device,
		"name": display_name,
		"color": color,
		"local": local,
		"client_id": p_client_id,
		"peer_id": peer_id,
	})


## 十二阶段：由主菜单/集结（单机或联机）配置整局玩家名单。
static func configure_match(p_players: Array, seed_value: int, p_local_slots: Array, p_online: bool, p_role: String, p_client_id: int = 0, p_my_slot: int = -1) -> void:
	players.clear()
	for e in p_players:
		players.append({
			"kind": String(e.get("kind", "keyboard")),
			"joy_device": int(e.get("joy_device", -1)),
			"name": String(e.get("name", "")),
			"color": e.get("color", Color.WHITE),
			"local": bool(e.get("local", true)),
			"client_id": int(e.get("client_id", 0)),
			"peer_id": int(e.get("peer_id", 1)),
		})
	online = p_online
	role = p_role
	match_seed = seed_value
	local_slots = p_local_slots.duplicate()
	client_id = p_client_id
	my_slot = p_my_slot


static func is_local_slot(index: int) -> bool:
	if not online:
		return true
	return local_slots.has(index)


## 编辑器直接运行 game.tscn 时的调试名单（正式流程由集结界面写入）。
static func setup_debug(count: int) -> void:
	reset()
	var n: int = clampi(count, GameConst.MIN_PLAYERS, GameConst.MAX_PLAYERS)
	for i in range(n):
		players.append({
			"kind": "keyboard" if i == 0 else "gamepad",
			"joy_device": i - 1,
			"name": GameConst.player_name(i),
			"color": GameConst.player_color(i),
			"local": true,
			"client_id": 0,
			"peer_id": 1,
		})
	online = false
	role = "local"
	global_seed_reset()


static func global_seed_reset() -> void:
	match_seed = 0
	local_slots = []
	client_id = 0
	my_slot = -1
