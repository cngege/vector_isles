class_name GameReplicator
extends RefCounted
## 第十二阶段 · 联机对局状态复制：主机权威快照的捕获（capture）与客户端应用（apply）。
##
## 仅由联机层（Net autoload）调用；本文件不依赖 Net，也不修改 GameManager：
##   主机每 ~0.1s：  var snap := replicator.capture(host_game)   # 纯值类型（Dictionary/Array/Vector3/Color/…），可走 RPC
##   客户端收到后：  replicator.apply(client_game, snap)         # 覆盖状态 + 补齐动态节点 + 淘汰/结算/弹道镜像
##
## 约束：
## - capture 纯读取主机，不修改任何对局状态；快照只含可 RPC 的值类型（不含 Object/Node/长字符串）。
## - apply 不调用任何主机模拟/奖励/随机/主机回调信号：不触发 PlayerState.eliminated / research_completed /
##   drone_produced，也不 emit finished；直接写字段 + 按主机现有表现方式补做 UI/视觉副作用。
## - apply 幂等（每 0.1s 重复调用、同一快照调用多次都安全：不会重复建节点/重复变暗/重复结算/重复弹窗）。
## - apply 会关闭客户端 PlayerState / Worker 镜像 / Drone 镜像的本地 _process（客户端不二次模拟：
##   冷却、研究、实验室修复、生产计时、NPC 寻路、无人机飞行全部以主机快照为准）。
## - GameReplicator 实例本身无状态：客户端镜像挂在 game / PlayerState 节点及其 meta 上，
##   因此每次 RPC 新建实例调用 apply 也安全。apply 需在 target game 的 _ready() 之后调用。
##
## 未覆盖（由联机层用 RPC 事件补充）：
## - “苍穹”拦截弹（Interceptor）实体；爆炸/受击闪屏/飘字/提示文字等瞬时特效。
## - 弩炮弩箭（Projectile）已以「无伤害回调」的镜像飞行（客户端自行播到达爆炸，不结算伤害），见 projectiles 段。
## 额外覆盖（超出最小清单、为观感补齐）：
## - 树木采集消耗/耗尽/主机补种（players[].trees 段）：客户端同步 amount/depleted 视觉，并按快照补建补种树；
## - display_name / island_name（防种子或名单漂移导致 HUD/结算岛名不一致；正常同 match_seed 本来就一致）。

const VERSION := 1

## 客户端节点上的内部 meta key（全部带 _game_replicator_ 前缀，避免与其它系统冲突）
const META_LEVEL := "_game_replicator_level"          # 动态设施（弩炮/发电厂）当前已建外观等级
const META_DARKENED := "_game_replicator_darkened"    # 岛屿已执行过一次 darken()
const META_LAYOUT_SIG := "_game_replicator_layout"    # 上次应用后的存活签名（用于判断是否需要重排分屏）
const META_PROJECTILES := "_game_replicator_projectiles"  # 客户端弩箭镜像数组

## Worker 快照条目（紧凑数组，最多 4×6=24 条）：
##   [0] global_position: Vector3    [1] rotation.y: float        [2] state: int（Worker.State）
##   [3] visible: bool               [4] target_mine: bool        [5] _bob_time: float
##   [6] _body.position.y: float（当前身体浮动高度）  [7] target_node 在 island.resource_nodes 的下标（-1=无）


# ================================================================ 主机：捕获快照

## 捕获主机权威快照。返回顶层字段：
##   version:int, elapsed_time:float, finished:bool, winner_index:int,
##   elimination_order:Array[int], settlement:bool（主机是否已显示结算浮层）,
##   players:Array[Dictionary]（与 game.players 同序）, projectiles:Array[Array]
func capture(game: Node) -> Dictionary:
	var players_snap: Array = []
	var game_players: Array = game.players if game != null else []
	for st in game_players:
		if st == null or not is_instance_valid(st):
			players_snap.append({})
		else:
			players_snap.append(_capture_player(st))
	var elim: Array = []
	for e in game.elimination_order:
		elim.append(int(e))
	return {
		"version": VERSION,
		"elapsed_time": float(game.elapsed_time),
		"finished": bool(game.finished),
		"winner_index": _winner_index(game),
		"elimination_order": elim,
		"settlement": bool(game.settlement_visible()) if game.has_method("settlement_visible") else false,
		"players": players_snap,
		"projectiles": _capture_projectiles(game),
	}


## 结算胜者索引：
## - 正常淘汰：finished 时唯一存活者；
## - 全员同帧死亡（实际是逐个 take_damage 结算）：主机 `_on_player_eliminated` 在倒数第二名被淘汰时，
##   已按「当时唯一存活者」调用了 `_show_settlement(winner)`，之后再淘汰最后一人不会重开结算；
##   因此这里返回 elimination_order 的最后一名，使客户端结算画面与主机一致（而不是显示「同归于尽」）。
## - 其它情况（如 finished 被外部置 true 但没有淘汰记录）：-1 → 客户端 `_show_settlement(null)`「同归于尽」。
func _winner_index(game: Node) -> int:
	if not bool(game.finished):
		return -1
	var count: int = game.players.size()
	var alive: Array = []
	for i in range(count):
		if bool(game.players[i].alive):
			alive.append(i)
	if alive.size() == 1:
		return int(alive[0])
	if alive.is_empty():
		var order: Array = game.elimination_order
		if order.size() == count and not order.is_empty():
			var last: int = int(order[order.size() - 1])
			if last >= 0 and last < count:
				return last
	return -1


func _capture_player(st) -> Dictionary:
	var workers: Array = []
	for w in st.workers:
		if not is_instance_valid(w) or (w as Node).is_queued_for_deletion():
			continue
		workers.append(_pack_worker(st, w))
	return {
		# —— 身份显示名（正常联机两端 Session 一致；同步一份可防随机种子/名单漂移导致 HUD/结算岛名不一致）——
		"display_name": String(st.display_name),
		"island_name": String(st.island_name),
		# —— 资源 / 基地 / 统计 ——
		"resources": (st.resources as Dictionary).duplicate(),
		"base_hp": int(st.base_hp),
		"alive": bool(st.alive),
		"eliminated_at": float(st.eliminated_at),
		"drones_launched": int(st.drones_launched),
		"interceptors_fired": int(st.interceptors_fired),
		"damage_dealt": int(st.damage_dealt),
		"damage_taken": int(st.damage_taken),
		# —— 弩炮与瞄准 ——
		"ballista_level": int(st.ballista_level),
		"aim_bearing": float(st.aim_bearing),
		"aim_elevation": float(st.aim_elevation),
		"aim_initialized": bool(st.aim_initialized),
		"aim_reset": bool(st.aim_reset),
		"ballista_aim_offset": float(st.ballista_aim_offset),
		"cooldown": float(st.cooldown),
		# —— 发电厂 / 研究所 / 研究 ——
		"power_plant_level": int(st.power_plant_level),
		"lab_alive": bool(st.lab_alive),
		"lab_respawn_timer": float(st.lab_respawn_timer),
		"research": (st.research as Dictionary).duplicate(),
		"current_research": String(st.current_research),
		"research_elapsed": float(st.research_elapsed),
		# —— 无人机 / 生产 / 飞控 / 积木程序 ——
		"drone_ready": bool(st.drone_ready),
		"drone_bombs": int(st.drone_bombs),
		"drone_controller": String(st.drone_controller),
		"drone_auto_launch": bool(st.drone_auto_launch),
		"drone_production_timer": float(st.drone_production_timer),
		"drone_production_total": float(st.drone_production_total),
		"drone_production_stalled": bool(st.drone_production_stalled),
		"drone_production_fuel_acc": float(st.drone_production_fuel_acc),
		"drone_program": (st.drone_program as Dictionary).duplicate(true),
		"drone": _capture_drone(st),
		# —— 苍穹 / NPC 刷新计时 ——
		"sky_guard_cooldown": float(st.sky_guard_cooldown),
		"aa_ammo": int(st.aa_ammo),
		"aa_hint_timer": float(st.aa_hint_timer),
		"npc_spawn_timer": float(st.npc_spawn_timer),
		# —— 动态单位 / 资源树状态 ——
		"workers": workers,
		"trees": _capture_trees(st),
	}


## 树木（有限木头资源点）快照：主机采集会消耗 amount → 缩小/耗尽；存活树 ≤3 时主机 IslandBuilder 会追加补种新树。
## 不镜像的话客户端会一直显示满大小的初始树、看不到补种新树（NPC 却被快照带到新树位置）。
## 每条：[0] index（island.resource_nodes 下标）[1] amount:int [2] depleted:bool
##       [3] base_scale:Vector3 [4] visual_root.rotation.y:float [5] position（岛内局部坐标，补种时供客户端建树）
func _capture_trees(st) -> Array:
	var out: Array = []
	if st.island == null or not is_instance_valid(st.island):
		return out
	var nodes: Array = st.island.resource_nodes
	for idx in range(nodes.size()):
		var n = nodes[idx]
		if not is_instance_valid(n) or int(n.res_type) != GameConst.RES_WOOD or bool(n.subsurface):
			continue
		var rot_y := 0.0
		if n.visual_root != null and is_instance_valid(n.visual_root):
			rot_y = float((n.visual_root as Node3D).rotation.y)
		out.append([idx, int(n.amount), bool(n.depleted), n.base_scale, rot_y, n.position])
	return out


## Worker → 紧凑数组（字段含义见文件顶部注释）。
func _pack_worker(st, w) -> Array:
	var body_y := 0.55
	var body = w._body
	if body != null and is_instance_valid(body):
		body_y = float((body as Node3D).position.y)
	var target_idx := -1
	if w.target_node != null and is_instance_valid(w.target_node) and st.island != null:
		target_idx = st.island.resource_nodes.find(w.target_node)
	return [
		w.global_position,
		float(w.rotation.y),
		int(w.state),
		bool(w.visible),
		bool(w.target_mine),
		float(w._bob_time),
		body_y,
		target_idx,
	]


## 无人机 → 字典；主机没有在飞无人机（st.drone 为空/无效/已不 alive）时返回 {}。
func _capture_drone(st) -> Dictionary:
	var d = st.drone
	if d == null or not is_instance_valid(d) or not bool(d.alive):
		return {}
	return {
		"pos": d.global_position,
		"heading": d.heading,
		"rot_y": float(d.rotation.y),
		"controller": String(d.controller),
		"mode": String(d.mode),
		"bombs": int(d.bombs),
		"lost": bool(d.lost),
		"alive": bool(d.alive),
		"target_index": int(d.target_index),
		"boost": bool(d.boost),
		"elapsed": float(d.elapsed),
		"spin": float(d._spin),
		"target_point": d.target_point,
	}


## 弩炮弩箭 → 数组；客户端用真实 Projectile 做无伤害镜像（自行抛物线飞行，到达时自行播爆炸）。
## 每条：[from:Vector3, to:Vector3, elapsed:float, duration:float, arc_height:float, color:Color, layers:int]
func _capture_projectiles(game: Node) -> Array:
	var out: Array = []
	for p in game.projectiles:
		if not is_instance_valid(p) or (p as Node).is_queued_for_deletion():
			continue
		if bool(p.get("_hit_done")):
			continue
		var col := Color(1.0, 0.62, 0.2)
		var mesh = p.get("_mesh")
		if mesh != null and is_instance_valid(mesh) and mesh.material_override is StandardMaterial3D:
			col = (mesh.material_override as StandardMaterial3D).albedo_color
		out.append([p.from, p.to, float(p.elapsed), float(p.duration), float(p.arc_height), col, int(p.layers)])
	return out


# ================================================================ 客户端：应用快照

## 把主机快照应用到客户端 game：状态覆盖 → 动态设施 → Worker 对齐 → 无人机镜像 → 淘汰 UI → 弹道镜像 → 结算。
## 可每 0.1s 重复调用；幂等。
func apply(game: Node, snap: Dictionary) -> void:
	if game == null or not is_instance_valid(game) or snap == null or snap.is_empty():
		return
	var game_players: Array = game.players
	if game_players == null or game_players.is_empty():
		return
	var rows: Array = snap.get("players", [])
	var n: int = mini(rows.size(), game_players.size())

	# —— meta：先写 elapsed_time（结算画面「时长 %d 秒」与 HUD 时间显示会用）——
	game.elapsed_time = float(snap.get("elapsed_time", game.elapsed_time))
	var elim_order: Array = []
	for e in snap.get("elimination_order", []):
		elim_order.append(int(e))
	game.elimination_order = elim_order
	var is_finished: bool = bool(snap.get("finished", false))

	# —— 逐玩家：状态、设施、NPC、无人机 ——
	var eliminated_now: Array = []
	for i in range(n):
		var st = game_players[i]
		if st == null or not is_instance_valid(st):
			continue
		var row = rows[i]
		if not (row is Dictionary) or row.is_empty():
			continue
		var was_alive: bool = bool(st.alive)
		_apply_player_fields(st, row)
		if was_alive and not bool(st.alive):
			eliminated_now.append(i)
		_sync_trees(st, row.get("trees", []))
		_sync_buildings(st)
		_sync_workers(game, st, row.get("workers", []))
		_sync_drone(game, st, row.get("drone", {}))
		st.emit_changed()

	# —— 淘汰：只做 UI/视觉（不发 eliminated 信号、不结算奖励；主机回调里的奖励/提示由联机层 RPC 负责）——
	var any_eliminated_visual := false
	for i in range(n):
		var st2 = game_players[i]
		if st2 != null and is_instance_valid(st2) and not bool(st2.alive):
			_ensure_eliminated_ui(game, i)
			any_eliminated_visual = true

	# —— 分屏重排：与主机一致——仍有 ≥2 人存活时才 _apply_layout()；最后一人被淘汰时主机直接结算不重排 ——
	var alive_sig := ""
	for i in range(n):
		alive_sig += "1" if bool(game_players[i].alive) else "0"
	var prev_sig := String(game.get_meta(META_LAYOUT_SIG, ""))
	if alive_sig != prev_sig:
		game.set_meta(META_LAYOUT_SIG, alive_sig)
		if not is_finished and (not eliminated_now.is_empty() or any_eliminated_visual) and game.has_method("_apply_layout"):
			game._apply_layout()

	# —— 瞬态弹道镜像 + 结算 ——
	_apply_projectiles(game, snap.get("projectiles", []))
	_apply_finished(game, snap)


## 覆盖一位玩家的 PlayerState 字段（不含 workers / drone / ballista_nodes / 设施节点）。
func _apply_player_fields(st, row: Dictionary) -> void:
	# 客户端不跑 PlayerState._process：否则冷却/研究/实验室修复/生产/自动起飞会二次推进并触发主机回调。
	if st.is_processing():
		st.set_process(false)
	# HUD 左上角岛名 / 结算统计行使用：与主机一致（真实联机同 match_seed 本来就一致，这里再兜一层）
	if row.has("display_name"):
		st.display_name = String(row.get("display_name"))
	if row.has("island_name"):
		st.island_name = String(row.get("island_name"))
	var res = row.get("resources", null)
	if res is Dictionary:
		st.resources = (res as Dictionary).duplicate()
	st.base_hp = int(row.get("base_hp", st.base_hp))
	st.alive = bool(row.get("alive", st.alive))
	st.eliminated_at = float(row.get("eliminated_at", st.eliminated_at))
	st.drones_launched = int(row.get("drones_launched", st.drones_launched))
	st.interceptors_fired = int(row.get("interceptors_fired", st.interceptors_fired))
	st.damage_dealt = int(row.get("damage_dealt", st.damage_dealt))
	st.damage_taken = int(row.get("damage_taken", st.damage_taken))
	st.ballista_level = int(row.get("ballista_level", st.ballista_level))
	st.aim_bearing = float(row.get("aim_bearing", st.aim_bearing))
	st.aim_elevation = float(row.get("aim_elevation", st.aim_elevation))
	st.aim_initialized = bool(row.get("aim_initialized", st.aim_initialized))
	st.aim_reset = bool(row.get("aim_reset", st.aim_reset))
	st.ballista_aim_offset = float(row.get("ballista_aim_offset", st.ballista_aim_offset))
	st.cooldown = float(row.get("cooldown", st.cooldown))
	st.power_plant_level = int(row.get("power_plant_level", st.power_plant_level))
	st.lab_alive = bool(row.get("lab_alive", st.lab_alive))
	st.lab_respawn_timer = float(row.get("lab_respawn_timer", st.lab_respawn_timer))
	var research = row.get("research", null)
	if research is Dictionary:
		st.research = (research as Dictionary).duplicate()
	st.current_research = String(row.get("current_research", st.current_research))
	st.research_elapsed = float(row.get("research_elapsed", st.research_elapsed))
	st.drone_ready = bool(row.get("drone_ready", st.drone_ready))
	st.drone_bombs = int(row.get("drone_bombs", st.drone_bombs))
	st.drone_controller = String(row.get("drone_controller", st.drone_controller))
	st.drone_auto_launch = bool(row.get("drone_auto_launch", st.drone_auto_launch))
	st.drone_production_timer = float(row.get("drone_production_timer", st.drone_production_timer))
	st.drone_production_total = float(row.get("drone_production_total", st.drone_production_total))
	st.drone_production_stalled = bool(row.get("drone_production_stalled", st.drone_production_stalled))
	st.drone_production_fuel_acc = float(row.get("drone_production_fuel_acc", st.drone_production_fuel_acc))
	var program = row.get("drone_program", null)
	if program is Dictionary:
		st.drone_program = (program as Dictionary).duplicate(true)
	st.sky_guard_cooldown = float(row.get("sky_guard_cooldown", st.sky_guard_cooldown))
	st.aa_ammo = int(row.get("aa_ammo", st.aa_ammo))
	st.aa_hint_timer = float(row.get("aa_hint_timer", st.aa_hint_timer))
	st.npc_spawn_timer = float(row.get("npc_spawn_timer", st.npc_spawn_timer))


# ---------------------------------------------------------------- 动态设施（研究所 / 生产线 / 苍穹 / 发电厂 / 弩炮）

## 依据快照已写入的 PlayerState 字段，把客户端岛屿上的动态设施补齐到与主机一致：
## - 研究所 lab_node.visible = lab_alive（主机 destroy_lab 隐藏、计时结束恢复显示，客户端照做）；
## - 研究完成动态建筑：drone_factory → add_drone_pad；sky_guard → add_sky_guard；
##   power_plant_level → add_power_plant / upgrade_power_plant；弩炮 → add_ballista / upgrade_ballista。
## 全部复用 Buildings 的现有函数（自带 Visibility.apply_layers 与 0.8 设施缩放），不重复造视觉。
func _sync_buildings(st) -> void:
	var island = st.island
	if island == null or not is_instance_valid(island):
		return

	# 1) 研究所：隐藏/显示（实验室计时器与恢复由快照驱动，不在客户端 tick）
	if st.lab_node != null and is_instance_valid(st.lab_node):
		(st.lab_node as Node3D).visible = bool(st.lab_alive)

	# 2) 无人机生产线发射塔 / 苍穹塔：研究完成后主机才动态创建
	if st.tech_done("drone_factory") and (st.drone_pad_node == null or not is_instance_valid(st.drone_pad_node)):
		Buildings.add_drone_pad(island, st)
	if st.tech_done("sky_guard") and (st.sky_guard_node == null or not is_instance_valid(st.sky_guard_node)):
		Buildings.add_sky_guard(island, st)

	# 3) 发电厂：随 power_plant / power_plant_l2 / power_plant_l3 创建 / 升级外观
	var target_pp: int = maxi(int(st.power_plant_level), 0)
	if target_pp > 0:
		var pp = island.power_plant_node
		if pp == null or not is_instance_valid(pp):
			pp = Buildings.add_power_plant(island, target_pp)
			island.power_plant_node = pp
			_set_built_level(pp, target_pp)
		else:
			if _built_level(pp) != target_pp:
				Buildings.upgrade_power_plant(pp, island, target_pp)
				_set_built_level(pp, target_pp)
		island.power_plant_level = target_pp

	# 4) 弩炮：Lv1 新建，Lv2 在原节点上重建外观（与主机 build_ballista 一致）
	_sync_ballista(st, island)


func _sync_ballista(st, island) -> void:
	var target: int = int(st.ballista_level)
	var nodes: Array = st.ballista_nodes
	if nodes == null:
		nodes = []
		st.ballista_nodes = nodes
	for k in range(nodes.size() - 1, -1, -1):
		if not is_instance_valid(nodes[k]) or (nodes[k] as Node).is_queued_for_deletion():
			nodes.remove_at(k)
	if target <= 0:
		# 正常不会有客户端弩炮被拆；为幂等/异常兜底清掉
		for b in nodes:
			if is_instance_valid(b):
				(b as Node).queue_free()
		nodes.clear()
		return
	if nodes.is_empty():
		var built_new: Node3D = Buildings.add_ballista(island, target)
		_set_built_level(built_new, target)
		nodes.append(built_new)
		return
	# 主机只有一座弩炮；多于 1 个的残留节点释放掉
	for k in range(nodes.size() - 1, 0, -1):
		if is_instance_valid(nodes[k]):
			(nodes[k] as Node).queue_free()
	if nodes.size() > 1:
		nodes.resize(1)
	var base: Node3D = nodes[0]
	var built: int = _built_level(base)
	if built != target:
		Buildings.upgrade_ballista(base, island, target)
		_set_built_level(base, target)


## 读取客户端动态设施「当前外观等级」：优先本模块写入的 meta；若节点是客户端本地逻辑建的（无 meta），
## 从节点名（Ballista_1 / PowerPlant_1）推断并记入 meta。
func _built_level(node: Node) -> int:
	if node.has_meta(META_LEVEL):
		return int(node.get_meta(META_LEVEL))
	var lv := 0
	var nm := String(node.name)
	var marker := nm.rfind("_")
	if marker >= 0:
		lv = int(nm.substr(marker + 1))
	node.set_meta(META_LEVEL, lv)
	return lv


func _set_built_level(node: Node, level: int) -> void:
	if node != null and is_instance_valid(node):
		node.set_meta(META_LEVEL, level)


# ---------------------------------------------------------------- 资源树（采集消耗 / 补种）镜像

## 同步客户端岛屿上的树木状态到主机快照：
## - 已存在的树：写 amount/depleted，耗尽 → 缩小到 0.01；被采一部分 → 按 0.35+0.65×比例 缩小（与 host ResourceNode._visual_scale_for 相同公式）；
## - 主机补种后新增的树（下标 == 客户端当前 resource_nodes.size()）：用 IslandBuilder._add_tree 建同位置/随机缩放/朝向的视觉并追加，
##   使 NPC 的 target_node 下标映射继续有效；不调用 consume / on_tree_depleted（不跑主机补种逻辑）。
## 种子不一致导致下标/类型对不上时直接跳过（正常联机两端同 match_seed，不会发生）。
func _sync_trees(st, list) -> void:
	var island = st.island
	if island == null or not is_instance_valid(island):
		return
	if not (list is Array):
		return
	var nodes: Array = island.resource_nodes
	for e in list:
		if not (e is Array) or e.size() < 6:
			continue
		var idx: int = int(e[0])
		var amount: int = int(e[1])
		var depleted: bool = bool(e[2])
		var base_scale: Vector3 = e[3]
		var rot_y: float = float(e[4])
		var local_pos: Vector3 = e[5]
		var node = null
		var created := false
		if idx >= 0 and idx < nodes.size():
			node = nodes[idx]
			if not is_instance_valid(node) or int(node.res_type) != GameConst.RES_WOOD or bool(node.subsurface):
				continue
		elif idx == nodes.size():
			node = _create_tree_mirror(island, local_pos, base_scale, rot_y)
			if node == null:
				continue
			nodes.append(node)
			created = true
		else:
			continue
		_apply_tree_state(node, amount, depleted, base_scale, rot_y, created)


## 客户端补种树视觉：只复用 IslandBuilder._add_tree（节点/网格/图层/生长 tween），不触发 on_tree_depleted。
func _create_tree_mirror(island, local_pos: Vector3, base_scale: Vector3, rot_y: float):
	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash([local_pos, base_scale]))
	var tree = IslandBuilder._add_tree(island, local_pos, rng)
	if tree == null or not is_instance_valid(tree):
		return null
	tree.regrown = true
	tree.set_process(false)
	if tree._visual_tween != null and tree._visual_tween.is_valid():
		tree._visual_tween.kill()
	return tree


func _apply_tree_state(node, amount: int, depleted: bool, base_scale: Vector3, rot_y: float, created: bool) -> void:
	if not is_instance_valid(node):
		return
	var prev_amount: int = int(node.amount)
	var prev_depleted: bool = bool(node.depleted)
	node.set_process(false)
	node.amount = amount
	node.depleted = depleted
	node.base_scale = base_scale
	var visual = node.visual_root
	if visual == null or not is_instance_valid(visual):
		return
	(visual as Node3D).rotation.y = rot_y
	var target: Vector3 = Vector3(0.01, 0.01, 0.01)
	if not depleted:
		var ratio: float = clampf(float(amount) / float(maxi(int(node.max_amount), 1)), 0.0, 1.0)
		target = base_scale * (0.35 + 0.65 * ratio)
	if created:
		# 新补建的树直接落到快照对应的大小（不播生长动画——主机那棵可能早已长成）
		(visual as Node3D).scale = target
		return
	if prev_depleted == depleted and prev_amount == amount:
		return
	if node._visual_tween != null and node._visual_tween.is_valid():
		node._visual_tween.kill()
	if depleted:
		node._animate_visual_scale(Vector3(0.01, 0.01, 0.01), GameConst.TREE_DEPLETE_TIME)
	else:
		node._animate_visual_scale(target, GameConst.TREE_SHRINK_TIME)


# ---------------------------------------------------------------- Worker（NPC）镜像

## 按快照条目数对齐客户端 st.workers：缺 → 新建 Worker 镜像（同主机 _spawn_npc 的挂载方式），多 → 释放。
## 客户端镜像不跑寻路/采集：set_process(false)，位置/朝向/状态/可见性/身体浮动完全由快照驱动。
func _sync_workers(game: Node, st, list) -> void:
	if st.island == null or not is_instance_valid(st.island) or game.island_root == null:
		return
	var cur: Array = st.workers
	if cur == null:
		cur = []
		st.workers = cur
	# 1) 清理无效残留
	for k in range(cur.size() - 1, -1, -1):
		var w0 = cur[k]
		if not is_instance_valid(w0) or (w0 as Node).is_queued_for_deletion():
			cur.remove_at(k)
	if not (list is Array):
		list = []
	# 2) 多则移除（从尾部删；槽位顺序保持与主机 st.workers 索引一致）
	while cur.size() > list.size():
		var extra = cur.pop_back()
		if is_instance_valid(extra):
			if (extra as Node).is_processing():
				extra.set_process(false)
			(extra as Node).queue_free()
	# 3) 缺则创建镜像（与主机 _spawn_npc 相同的挂载/图层/引用顺序）。
	# 注意：cur 就是 st.workers 本体，st.add_worker(w) 已把 w 追加进位，不要再 cur.append(w)（否则重复）。
	while cur.size() < list.size():
		var w := Worker.new()
		w.setup(st, st.island, game)
		game.island_root.add_child(w)
		st.add_worker(w)
		Visibility.apply_layers(w, st.island.layer_mask)
		w.set_process(false)
	# 4) 写入位置/状态/外观
	for i in range(list.size()):
		var w1 = cur[i]
		if not is_instance_valid(w1):
			continue
		_apply_worker(w1, list[i])


## Worker 快照条目 → 客户端镜像。字段顺序见文件顶部注释。
func _apply_worker(w, e) -> void:
	if not (e is Array) or e.size() < 7:
		return
	if w.is_processing():
		w.set_process(false)
	w.global_position = e[0]
	w.rotation.y = float(e[1])
	w.state = int(e[2])
	w.visible = bool(e[3])
	w.target_mine = bool(e[4])
	w._bob_time = float(e[5])
	var body = w._body
	if body != null and is_instance_valid(body):
		(body as Node3D).position.y = float(e[6])
	# 目标资源点只作镜像参考（客户端不模拟，不会 consume）；补种树已由 _sync_trees 补建，下标与主机一致
	w.target_node = null
	if e.size() > 7:
		var ti: int = int(e[7])
		if ti >= 0 and w.island != null and ti < w.island.resource_nodes.size():
			var node = w.island.resource_nodes[ti]
			if is_instance_valid(node) and bool(node.subsurface) == bool(e[4]):
				w.target_node = node


# ---------------------------------------------------------------- 无人机镜像

## 依据快照维护每位玩家唯一的镜像 Drone（父节点/挂载方式与主机 launch_drone 相同：game.add_child + setup）。
## 镜像 set_process(false)，global_position/rotation/heading/elapsed/bombs/boost 等由快照覆盖；
## 客户端 PlayerRig 对镜像的 steer/set_boost 调用会被联机层转发给主机（不驱动镜像自身）。
func _sync_drone(game: Node, st, row) -> void:
	var cur = st.drone
	if cur != null and (not is_instance_valid(cur) or not (cur is Drone)):
		cur = null
		if st.drone != null:
			st.drone = null
	if not (row is Dictionary) or (row as Dictionary).is_empty():
		if cur != null:
			st.drone = null
			cur.set_process(false)
			cur.queue_free()
		_hide_radar_if_stale(game, st, cur)
		return
	var d: Dictionary = row
	if cur == null:
		var mirror := Drone.new()
		# 与主机 launch_drone 相同：先 add_child 再 setup（setup 里 _build_visual + visibility_setup 公共层）
		game.add_child(mirror)
		mirror.setup(
			game, st,
			String(d.get("controller", "auto")),
			int(d.get("bombs", 0)),
			bool(d.get("lost", false)),
			int(d.get("target_index", -1)),
			d.get("pos", Vector3.ZERO),
			d.get("target_point", Vector3.ZERO)
		)
		mirror.set_process(false)
		st.drone = mirror
		cur = mirror
	if cur.is_processing():
		cur.set_process(false)
	cur.global_position = d.get("pos", cur.global_position)
	cur.heading = d.get("heading", cur.heading)
	cur.rotation.y = float(d.get("rot_y", cur.rotation.y))
	cur.controller = String(d.get("controller", cur.controller))
	cur.mode = String(d.get("mode", cur.mode))
	cur.bombs = int(d.get("bombs", cur.bombs))
	cur.lost = bool(d.get("lost", cur.lost))
	cur.alive = bool(d.get("alive", true))
	cur.target_index = int(d.get("target_index", cur.target_index))
	cur.boost = bool(d.get("boost", false))
	cur.elapsed = float(d.get("elapsed", cur.elapsed))
	cur._spin = float(d.get("spin", cur._spin))
	if cur._rotor != null and is_instance_valid(cur._rotor):
		(cur._rotor as Node3D).rotation.y = cur._spin
	_sync_radar(game, st, cur)


## 主机 launch_drone() 在远控无人机升空时调用 hud.show_radar(drone)；客户端镜像同样为该玩家分屏打开雷达。
func _sync_radar(game: Node, st, drone) -> void:
	if drone == null or not is_instance_valid(drone) or String(drone.mode) != "remote" or not bool(drone.alive):
		return
	var hud = _hud_of(game, st)
	if hud == null:
		return
	if not hud.radar_active() or hud._radar_drone != drone:
		hud.show_radar(drone)


## 快照说没有无人机时：若雷达仍指着已释放/失效的旧镜像，则收起（对应主机 _on_drone_finished 的 hide_radar）。
func _hide_radar_if_stale(game: Node, st, freed) -> void:
	var hud = _hud_of(game, st)
	if hud == null or not hud.radar_active():
		return
	var rd = hud._radar_drone
	if rd == null or not is_instance_valid(rd) or rd == freed or rd == st.drone or (rd is Node and (rd as Node).is_queued_for_deletion()):
		hud.hide_radar()


func _hud_of(game: Node, st):
	var rigs: Array = game.rigs
	var idx: int = int(st.index)
	if idx < 0 or idx >= rigs.size():
		return null
	var rig = rigs[idx]
	if rig == null or not is_instance_valid(rig) or rig.hud == null:
		return null
	return rig.hud


# ---------------------------------------------------------------- 淘汰 / 结算

## 把已淘汰玩家的客户端表现补齐到主机 `_on_player_eliminated` 的效果（幂等）：
## 岛屿只变暗一次；HUD 进入观战（隐藏顶栏/雷达/面板 + 显示「游戏已结束」）；清除悬停高亮。
## 不调用 st.eliminated.emit()、不触发奖励/提示/worker.die 爆炸等主机逻辑；workers 已被快照清空/回收。
func _ensure_eliminated_ui(game: Node, index: int) -> void:
	var players: Array = game.players
	if index < 0 or index >= players.size():
		return
	var st = players[index]
	if st.island != null and is_instance_valid(st.island) and not bool(st.island.get_meta(META_DARKENED, false)):
		st.island.darken()
		st.island.set_meta(META_DARKENED, true)
	var hud = _hud_of(game, st)
	if hud != null:
		if not bool(hud._spectator_mode):
			# 顺序与主机 _on_player_eliminated 一致
			hud.show_defeated()
			hud.hide_radar()
			hud.enter_spectator_mode()
		elif hud._defeat != null and not hud._defeat.visible:
			hud.show_defeated()
	if game.has_method("clear_hover"):
		game.clear_hover(index)


## finished 快照 → 客户端置 finished 并只弹一次结算（`settlement_visible()` 防重；不重新创建）。
## 结算内容直接从已同步的 PlayerState 读取（base_hp/资源/研究数/NPC数/弩炮/无人机/伤害统计已全部覆盖）。
func _apply_finished(game: Node, snap: Dictionary) -> void:
	if not bool(snap.get("finished", false)):
		return
	if not bool(game.finished):
		game.finished = true
	if game.has_method("settlement_visible") and bool(game.settlement_visible()):
		return
	if not game.has_method("_show_settlement"):
		return
	var win: int = int(snap.get("winner_index", -1))
	var winner = null
	if win >= 0 and win < game.players.size():
		winner = game.players[win]
	game._show_settlement(winner)


# ---------------------------------------------------------------- 弩箭（Projectile）镜像

## 客户端用真实 Projectile（on_hit = 空 Callable → 到达只播爆炸、不结算伤害）做弹道镜像：
## 镜像开启 _process 自行按抛物线飞行；每次快照校正 elapsed/位置（与主机同步），到达后自行 Explosion + 释放。
## 镜像只存在 replicator 的 game meta 列表里，不写入 game.projectiles（避免客户端误跑主机弹道/拦截逻辑）。
func _apply_projectiles(game: Node, list) -> void:
	var mirrors: Array = game.get_meta(META_PROJECTILES, [])
	if not (mirrors is Array):
		mirrors = []
	if not (list is Array):
		list = []
	# 清理已自毁/失效的镜像
	for k in range(mirrors.size() - 1, -1, -1):
		var m0 = mirrors[k]
		if not is_instance_valid(m0) or (m0 as Node).is_queued_for_deletion():
			mirrors.remove_at(k)
	for i in range(list.size()):
		var e = list[i]
		if not (e is Array) or e.size() < 7:
			continue
		var from: Vector3 = e[0]
		var to: Vector3 = e[1]
		var elapsed: float = float(e[2])
		var dur: float = maxf(float(e[3]), 0.001)
		var arc: float = float(e[4])
		var col: Color = e[5]
		var layers: int = int(e[6])
		var mirror = null
		if i < mirrors.size():
			mirror = mirrors[i]
		if mirror != null and is_instance_valid(mirror) and not (mirror as Node).is_queued_for_deletion():
			# 同一发弹：from/to/时长/弧度/渲染层一致；否则（索引错位到了另一发）重建
			var same: bool = (
				(mirror.from as Vector3).distance_to(from) < 0.02
				and (mirror.to as Vector3).distance_to(to) < 0.02
				and absf(float(mirror.duration) - dur) < 0.02
				and absf(float(mirror.arc_height) - arc) < 0.02
				and int(mirror.layers) == layers
			)
			if not same:
				mirror.queue_free()
				mirrors.remove_at(i)
				mirror = null
		else:
			if i < mirrors.size():
				mirrors.remove_at(i)
			mirror = null
		if mirror == null:
			mirror = Projectile.new()
			mirror.setup(from, to, col, layers, Callable(), dur, arc)
			game.add_child(mirror)
			mirror.set_process(true)
			mirrors.insert(i, mirror)
		# 对齐主机进度：镜像下一帧起自行 _process 飞行；快照只校正 elapsed/位置/渲染层。
		mirror.elapsed = elapsed
		mirror.layers = layers
		mirror.on_hit = Callable()
		var t: float = clampf(elapsed / dur, 0.0, 1.0)
		mirror.position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * arc
	# 快照里已消失（到达/被拦截/被清理）的镜像释放
	while mirrors.size() > list.size():
		var extra = mirrors.pop_back()
		if is_instance_valid(extra):
			(extra as Node).queue_free()
	game.set_meta(META_PROJECTILES, mirrors)
