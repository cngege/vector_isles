class_name Worker
extends Node3D
## NPC（采集单位）：NavigationAgent3D 寻路；树木地表采集，铁/铜等矿物在矿场内部采集。
## 同一资源点/矿场入口的 NPC 按槽位分布 + 互相排斥，避免模型重叠。
## 五阶段：矿物不再裸露地表，NPC 走到矿场入口后进入内部（暂时隐藏），同时采集所有矿脉类型。

enum State { IDLE, MOVE, GATHER, MINE_MOVE, MINE, MINE_EXIT }

var owner_state: PlayerState = null
var island: Island = null
var game: Node = null
var target_node: ResourceNode = null
var target_mine := false
var nav_agent: NavigationAgent3D = null

var speed := GameConst.WORKER_SPEED
var state := State.IDLE
var gather_timer := 0.0
var _idle_retry := 3.0
var _body: MeshInstance3D = null
var _bob_time := 0.0
var _alive := true


func setup(p_owner: PlayerState, p_island: Island, p_game: Node) -> void:
	owner_state = p_owner
	island = p_island
	game = p_game
	_build_visual()
	nav_agent = NavigationAgent3D.new()
	nav_agent.name = "NavAgent"
	nav_agent.path_desired_distance = 0.8
	nav_agent.target_desired_distance = 0.8
	nav_agent.radius = 0.5
	nav_agent.avoidance_enabled = false
	add_child(nav_agent)
	state = State.IDLE


func assign(node: ResourceNode) -> void:
	if node == null or not is_instance_valid(node) or not node.is_harvestable():
		return
	target_node = node
	target_mine = node.subsurface
	visible = true
	state = State.MINE_MOVE if target_mine else State.MOVE
	_update_nav_target()


func stop() -> void:
	target_node = null
	target_mine = false
	visible = true
	state = State.IDLE


func die() -> void:
	if not _alive:
		return
	_alive = false
	set_process(false)
	visible = true
	if game != null:
		game.spawn_explosion(global_position + Vector3(0, 0.6, 0), owner_state.color if owner_state else Color.WHITE)
	queue_free()


# ---------------------------------------------------------------- 位置 / 槽位

func _slot_angle_radius(radius_value: float) -> Vector3:
	var slot := 0
	var total := 1
	if owner_state != null:
		slot = owner_state.workers.find(self)
		if slot < 0:
			slot = 0
		total = maxi(owner_state.workers.size(), 1)
	var ang: float = TAU * float(slot) / float(total)
	return Vector3(cos(ang) * radius_value, 0.0, sin(ang) * radius_value)


## 矿场入口（矿场建筑正面一点），NPC 从这里进入/离开矿场内部。
func mine_entrance() -> Vector3:
	if island != null and island.mine_camp != null:
		return island.mine_camp.global_transform * Vector3(0.0, 0.0, 2.2)
	return island.base_node.global_position if island != null and island.base_node != null else global_position


func mine_slot() -> Vector3:
	var pos: Vector3 = mine_entrance() + _slot_angle_radius(1.15)
	pos.y = 0.3
	return pos


## 每个 NPC 在同一资源点周围拥有独立槽位，避免全部挤在同一个点。
func slot_position() -> Vector3:
	if target_mine:
		return mine_slot()
	if target_node == null or not is_instance_valid(target_node):
		return global_position
	var pos: Vector3 = target_node.global_position + _slot_angle_radius(1.8)
	# 槽位不能落在中央基地的导航空洞内（否则会直线穿进基地）
	if island != null and island.base_node != null:
		var base: Vector3 = island.base_node.global_position
		var rel := Vector2(pos.x - base.x, pos.z - base.z)
		if rel.length() < 8.2:
			if rel.length() < 0.001:
				rel = Vector2(0.0, 1.0)
			rel = rel.normalized() * 8.2
			pos = Vector3(base.x + rel.x, pos.y, base.z + rel.y)
	return pos


func _update_nav_target() -> void:
	if nav_agent != null:
		var slot := slot_position()
		nav_agent.target_position = Vector3(slot.x, 0.3, slot.z)


# ---------------------------------------------------------------- 视觉

func _build_visual() -> void:
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 0.9
	body.mesh = capsule
	body.material_override = MeshKit.material(owner_state.color, 0.0, 0.6)
	body.position = Vector3(0, 0.55, 0)
	add_child(body)
	_body = body

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	head.mesh = sphere
	head.material_override = MeshKit.material(Color(0.98, 0.86, 0.68))
	head.position = Vector3(0, 1.15, 0)
	add_child(head)

	# 头顶小标记，便于多人同屏时区分多个 NPC
	var marker := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.22
	cone.height = 0.35
	cone.radial_segments = 6
	marker.mesh = cone
	marker.material_override = MeshKit.emissive(owner_state.color, 0.8)
	marker.position = Vector3(0, 1.55, 0)
	add_child(marker)

	var tool := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.1, 0.45, 0.1)
	tool.mesh = box
	tool.material_override = MeshKit.material(Color(0.45, 0.32, 0.18))
	tool.position = Vector3(0.32, 0.8, 0)
	tool.rotation_degrees = Vector3(0, 0, -25)
	add_child(tool)


# ---------------------------------------------------------------- 每帧

func _process(delta: float) -> void:
	match state:
		State.IDLE:
			_bob_time += delta
			if _body:
				_body.position.y = 0.55 + sin(_bob_time * 2.0) * 0.02
			# 资源全部耗尽后定期重试，资源刷新/pvp 后自动恢复采集
			_idle_retry -= delta
			if _idle_retry <= 0.0:
				_idle_retry = 3.0
				_find_next(-1)
		State.MOVE, State.MINE_MOVE:
			_tick_move(delta)
		State.GATHER:
			_tick_gather(delta)
		State.MINE:
			_tick_mine(delta)
		State.MINE_EXIT:
			_tick_mine_exit(delta)


func _tick_move(delta: float) -> void:
	if target_mine:
		if not _any_mine_available():
			# 仅当确实在矿场内部时才传送到入口，避免走路途中瞬移
			if not visible:
				_exit_mine()
			visible = true
			_find_next(-1)
			return
		var mine_pos := mine_slot()
		if _move_toward(mine_pos, delta):
			global_position = Vector3(mine_pos.x, 0.3, mine_pos.z)
			visible = false
			state = State.MINE
			gather_timer = GameConst.MINE_GATHER_TIME
		return
	if not is_instance_valid(target_node) or not target_node.is_harvestable():
		_find_next(-1)
		return
	var slot := slot_position()
	if _move_toward(slot, delta):
		state = State.GATHER
		gather_timer = _gather_time_for(target_node)
		return


## 朝目标移动一帧；到达返回 true。优先使用导航路径，无路径时做基地外缘绕行。
func _move_toward(target_pos: Vector3, delta: float) -> bool:
	var desired_dist := Vector2(target_pos.x - global_position.x, target_pos.z - global_position.z).length()
	if desired_dist <= 0.7:
		return true
	var next := target_pos
	var has_path := false
	if nav_agent != null:
		var path: PackedVector3Array = nav_agent.get_current_navigation_path()
		if path.size() > 1:
			var nav_next: Vector3 = nav_agent.get_next_path_position()
			if nav_next.distance_to(global_position) > 0.05:
				next = nav_next
				has_path = true
	var dir := (next - global_position)
	dir.y = 0.0
	if dir.length() < 0.001:
		dir = (target_pos - global_position)
		dir.y = 0.0
	dir = dir.normalized()
	# 无导航路径时也不能让 NPC 直线穿过中央基地：贴近基地时改为沿外缘切向绕行
	if not has_path and island != null and island.base_node != null:
		var base: Vector3 = island.base_node.global_position
		var cur := global_position - base
		cur.y = 0.0
		var inner := 7.4
		if cur.length() < inner:
			dir = (dir + cur.normalized() * 1.5).normalized()
		else:
			var step: Vector3 = dir * speed * delta
			var cand := cur + Vector3(step.x, 0.0, step.z)
			if cand.length() < inner:
				var out: Vector3 = cur.normalized()
				var tangent := Vector3(-out.z, 0.0, out.x)
				var toward: Vector3 = target_pos - global_position
				toward.y = 0.0
				if tangent.dot(toward) < 0.0:
					tangent = -tangent
				dir = (tangent * 0.92 + out * 0.08).normalized()
	# 同岛 NPC 互相排斥，防止模型重叠
	var sep := Vector3.ZERO
	if owner_state != null:
		for other in owner_state.workers:
			if other == self or not is_instance_valid(other):
				continue
			var d: float = global_position.distance_to(other.global_position)
			if d > 0.001 and d < 1.5:
				sep += (global_position - other.global_position).normalized() * ((1.5 - d) / 1.5)
	if sep.length() > 0.01:
		dir = (dir + sep * 0.9).normalized()
	global_position += dir * speed * delta
	_bob_time += delta
	if _body:
		_body.position.y = 0.55 + sin(_bob_time * 10.0) * 0.05
	return false


func _gather_time_for(node: ResourceNode) -> float:
	if node == null:
		return GameConst.GATHER_TIME
	return GameConst.MINE_GATHER_TIME if node.subsurface else GameConst.GATHER_TIME


func _tick_gather(delta: float) -> void:
	gather_timer -= delta
	if gather_timer > 0.0:
		return
	if not is_instance_valid(target_node) or not target_node.is_harvestable():
		_find_next(target_node.res_type if is_instance_valid(target_node) else -1)
		return
	var got: int = target_node.consume(GameConst.TRIP_AMOUNT)
	if got > 0 and owner_state:
		owner_state.add_resource_by_index(target_node.res_type, got)
	if target_node.depleted:
		_find_next(target_node.res_type)
	else:
		state = State.MOVE


# ---------------------------------------------------------------- 矿场内部

func _any_mine_available() -> bool:
	if island == null:
		return false
	for node in island.resource_nodes:
		if is_instance_valid(node) and node.subsurface and node.is_harvestable():
			return true
	return false


func _tick_mine(delta: float) -> void:
	gather_timer -= delta
	if gather_timer > 0.0:
		return
	# 进入矿场内部期间同时采集所有矿脉类型（铁、铜，以及未来新增矿物）
	var gained := 0
	if island != null and owner_state != null:
		for node in island.resource_nodes:
			if not is_instance_valid(node) or not node.subsurface or not node.is_harvestable():
				continue
			var got: int = node.consume(GameConst.MINE_TRIP_AMOUNT)
			if got > 0:
				owner_state.add_resource_by_index(node.res_type, got)
				gained += got
	if gained <= 0:
		_exit_mine()
		_find_next(-1)
		return
	# 结束本次内部采集，回到矿场入口短暂现身
	_exit_mine()
	state = State.MINE_EXIT
	gather_timer = GameConst.MINE_EXIT_TIME


func _tick_mine_exit(delta: float) -> void:
	gather_timer -= delta
	if gather_timer > 0.0:
		return
	if _any_mine_available():
		state = State.MINE_MOVE
		_update_nav_target()
	else:
		_find_next(-1)


func _exit_mine() -> void:
	visible = true
	var slot := mine_slot()
	global_position = Vector3(slot.x, 0.3, slot.z)


func _find_next(wanted_type: int) -> void:
	target_node = null
	target_mine = false
	if island == null:
		state = State.IDLE
		return
	var best: ResourceNode = null
	var best_dist := 100000.0
	for node in island.resource_nodes:
		if not is_instance_valid(node) or not node.is_harvestable():
			continue
		if wanted_type >= 0:
			if wanted_type == GameConst.RES_WOOD:
				if node.subsurface:
					continue
			elif not node.subsurface:
				continue
		var d: float = global_position.distance_to(node.global_position)
		if d < best_dist:
			best_dist = d
			best = node
	# 指定类型耗尽后回退到任意可采集资源
	if best == null and wanted_type >= 0:
		for node in island.resource_nodes:
			if is_instance_valid(node) and node.is_harvestable():
				best = node
				break
	if best == null:
		state = State.IDLE
	else:
		target_node = best
		target_mine = best.subsurface
		visible = true
		state = State.MINE_MOVE if target_mine else State.MOVE
		_update_nav_target()
