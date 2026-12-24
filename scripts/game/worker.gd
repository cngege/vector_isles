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


## 十一阶段：是否闲置（无目标、未分配工作）。
func is_idle() -> bool:
	return state == State.IDLE or target_node == null or not is_instance_valid(target_node)


## 十一阶段：当前是否在挖矿（前往矿场/矿场内/矿场出口）。
func is_mining() -> bool:
	return target_mine and not is_idle()


## 十一阶段：当前是否在砍树（前往树木/采集树木）。
func is_chopping() -> bool:
	return not target_mine and not is_idle()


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
		# 十二阶段：矿场根节点带视觉缩放 0.8，但入口逻辑坐标保持原值（不随视觉缩放）；
		# 因此只取朝向基（orthonormalized 去掉根节点 scale），数值与缩放前的 global_transform * (0,0,2.2) 完全一致。
		var xf: Transform3D = island.mine_camp.global_transform
		return xf.origin + xf.basis.orthonormalized() * Vector3(0.0, 0.0, 2.2)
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

## 竖立纸片多边形（面向 +Z，剪纸小人的正面）：pts 为「图形空间」(x 右, y 上, 脚底 y=0)，
## z 为层深（越大越靠镜头）。_process 每帧把 _body.position.y 写成 0.55±浮动，
## 所以这里统一把 y 减去 0.55，脚底才不会陷地 / 飘走。
func _paper_poly(st: SurfaceTool, pts: PackedVector2Array, z: float, color: Color) -> void:
	var area := 0.0
	for i in range(pts.size()):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		area += a.x * b.y - b.x * a.y
	var order := pts
	if area > 0.0:
		order = pts.duplicate()
		order.reverse()
	var n := Vector3(0.0, 0.0, 1.0)
	for i in range(1, order.size() - 1):
		var p0: Vector2 = order[0]
		var p1: Vector2 = order[i]
		var p2: Vector2 = order[i + 1]
		MeshKit._tri(st, Vector3(p0.x, p0.y - 0.55, z), Vector3(p1.x, p1.y - 0.55, z), Vector3(p2.x, p2.y - 0.55, z), n, color)


## 竖立纸片弧形（整圆 / 半圆 / 扇形）：center 为图形空间圆心，a0→a1 为弧度范围。
func _paper_arc(st: SurfaceTool, center: Vector2, rx: float, ry: float, a0: float, a1: float, sides: int, z: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(sides + 1):
		var ang: float = lerpf(a0, a1, float(i) / float(sides))
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	_paper_poly(st, pts, z, color)


func _build_visual() -> void:
	# 十二阶段：NPC 视觉整体缩小 20%——只缩 Worker 根节点，Body/Marker/Shadow 随之一起缩放。
	# 逻辑坐标 / 槽位 / 寻路半径不变；_body 浮动动画只写 position.y，不会重置本 scale，面向也不变。
	scale = Vector3.ONE * GameConst.NPC_VISUAL_SCALE
	var color: Color = owner_state.color if owner_state != null else Color(0.30, 0.62, 0.92)
	var ink := MeshKit.PAPER_INK
	var skin := Color(0.96, 0.90, 0.80)   # 浅色纸头
	var wood := Color(0.62, 0.43, 0.25)   # 木色斧柄
	var metal := Color(0.68, 0.76, 0.82)  # 纸金属斧头

	# 旋转矩形（手臂 / 斧柄）：c 为中心，hw/hh 为半宽半高，ang 为绕 Z 的倾角
	var quad := func(c: Vector2, hw: float, hh: float, ang: float) -> PackedVector2Array:
		var ax := Vector2(cos(ang), sin(ang)) * hw
		var ay := Vector2(-sin(ang), cos(ang)) * hh
		return PackedVector2Array([c - ax - ay, c + ax - ay, c + ax + ay, c - ax + ay])

	# 整个纸人 = 1 个合并网格（顶点色平涂 + 纸感材质），1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1) 深紫衬底：比彩色纸片略大一圈，垫在最后当剪边
	_paper_poly(st, PackedVector2Array([Vector2(-0.37, 0.04), Vector2(0.37, 0.04), Vector2(0.31, 0.78), Vector2(-0.31, 0.78)]), -0.05, ink)
	_paper_arc(st, Vector2(0, 0.98), 0.31, 0.31, 0.0, TAU, 16, -0.05, ink)
	_paper_poly(st, PackedVector2Array([Vector2(-0.42, 1.02), Vector2(0.42, 1.02), Vector2(0.42, 1.17), Vector2(-0.42, 1.17)]), -0.05, ink)
	_paper_arc(st, Vector2(0, 1.12), 0.31, 0.25, 0.0, PI, 10, -0.05, ink)
	_paper_poly(st, quad.call(Vector2(-0.32, 0.52), 0.10, 0.21, deg_to_rad(8.0)), -0.04, ink)
	_paper_poly(st, quad.call(Vector2(0.33, 0.60), 0.10, 0.21, deg_to_rad(-25.0)), -0.04, ink)
	_paper_poly(st, quad.call(Vector2(0.41, 0.80), 0.07, 0.44, deg_to_rad(-6.0)), -0.03, ink)
	_paper_poly(st, PackedVector2Array([Vector2(0.35, 0.99), Vector2(0.34, 1.21), Vector2(0.66, 1.28), Vector2(0.66, 0.94)]), -0.03, ink)

	# 2) 深色纸片脚
	_paper_poly(st, PackedVector2Array([Vector2(-0.29, 0.0), Vector2(-0.07, 0.0), Vector2(-0.07, 0.14), Vector2(-0.29, 0.14)]), 0.05, ink)
	_paper_poly(st, PackedVector2Array([Vector2(0.07, 0.0), Vector2(0.29, 0.0), Vector2(0.29, 0.14), Vector2(0.07, 0.14)]), 0.05, ink)

	# 3) 身体：玩家色纸片 + 加深下摆 + 提亮围裙（三层叠纸）
	_paper_poly(st, PackedVector2Array([Vector2(-0.31, 0.10), Vector2(0.31, 0.10), Vector2(0.25, 0.74), Vector2(-0.25, 0.74)]), 0.0, color)
	_paper_poly(st, PackedVector2Array([Vector2(-0.31, 0.10), Vector2(0.31, 0.10), Vector2(0.285, 0.36), Vector2(-0.285, 0.36)]), 0.02, color.darkened(0.22))
	_paper_poly(st, PackedVector2Array([Vector2(-0.16, 0.20), Vector2(0.16, 0.20), Vector2(0.13, 0.62), Vector2(-0.13, 0.62)]), 0.03, color.lightened(0.30))

	# 4) 手臂（玩家色加深）+ 浅色小手
	_paper_poly(st, quad.call(Vector2(-0.32, 0.52), 0.065, 0.17, deg_to_rad(8.0)), 0.02, color.darkened(0.12))
	_paper_poly(st, quad.call(Vector2(0.33, 0.60), 0.065, 0.17, deg_to_rad(-25.0)), 0.02, color.darkened(0.12))
	_paper_arc(st, Vector2(-0.35, 0.34), 0.065, 0.065, 0.0, TAU, 8, 0.04, skin)

	# 5) 头：浅色圆纸片 + 深紫小眼睛
	_paper_arc(st, Vector2(0, 0.98), 0.25, 0.25, 0.0, TAU, 16, 0.03, skin)
	_paper_arc(st, Vector2(-0.09, 0.95), 0.035, 0.045, 0.0, TAU, 6, 0.06, ink)
	_paper_arc(st, Vector2(0.09, 0.95), 0.035, 0.045, 0.0, TAU, 6, 0.06, ink)

	# 6) 帽子：玩家色加深帽檐 + 半圆帽顶
	_paper_poly(st, PackedVector2Array([Vector2(-0.37, 1.05), Vector2(0.37, 1.05), Vector2(0.37, 1.14), Vector2(-0.37, 1.14)]), 0.07, color.darkened(0.32))
	_paper_arc(st, Vector2(0, 1.11), 0.25, 0.20, 0.0, PI, 10, 0.06, color.darkened(0.12))

	# 7) 工具：木色斧柄 + 纸金属斧头（右手握着，握手的纸片压在斧柄前）
	_paper_poly(st, quad.call(Vector2(0.41, 0.80), 0.035, 0.42, deg_to_rad(-6.0)), 0.08, wood)
	_paper_poly(st, PackedVector2Array([Vector2(0.38, 1.03), Vector2(0.37, 1.18), Vector2(0.62, 1.24), Vector2(0.62, 0.98)]), 0.09, metal)
	_paper_arc(st, Vector2(0.40, 0.46), 0.065, 0.065, 0.0, TAU, 8, 0.10, skin)

	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = st.commit()
	body.material_override = MeshKit.paper_vertex_material()
	body.position = Vector3(0, 0.55, 0)
	add_child(body)
	_body = body

	# 头顶小标记，便于多人同屏时区分多个 NPC（不随身体浮动）
	var marker := MeshInstance3D.new()
	marker.name = "Marker"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.17
	cone.bottom_radius = 0.0
	cone.height = 0.28
	cone.radial_segments = 4
	cone.rings = 1
	marker.mesh = cone
	marker.material_override = MeshKit.emissive(color, 0.8)
	marker.position = Vector3(0, 1.60, 0)
	add_child(marker)

	# 脚下深紫纸影：贴地薄圆片，不随身体浮动
	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.44
	disc.bottom_radius = 0.44
	disc.height = 0.01
	disc.radial_segments = 20
	disc.rings = 1
	shadow.mesh = disc
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.albedo_color = Color(ink, 0.28)
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shadow_mat.roughness = 1.0
	shadow_mat.metallic = 0.0
	shadow_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	shadow.material_override = shadow_mat
	shadow.position = Vector3(0, 0.04, 0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)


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
		# 十一阶段：目标被其他 NPC 采完时保持原工种（砍树继续找树，不擅自改去挖矿）
		var wanted: int = target_node.res_type if is_instance_valid(target_node) else -1
		_find_next(wanted)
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
		# 九阶段：在对应资源建筑（林场/矿场）上方飘字
		if game != null and game.has_method("spawn_resource_gain"):
			var res_id := String(GameConst.RESOURCES[target_node.res_type]["id"])
			game.spawn_resource_gain(owner_state.index, {res_id: got})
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
	var gains: Dictionary = {}
	if island != null and owner_state != null:
		for node in island.resource_nodes:
			if not is_instance_valid(node) or not node.subsurface or not node.is_harvestable():
				continue
			var got: int = node.consume(GameConst.MINE_TRIP_AMOUNT)
			if got > 0:
				owner_state.add_resource_by_index(node.res_type, got)
				gained += got
				var res_id := String(GameConst.RESOURCES[node.res_type]["id"])
				gains[res_id] = int(gains.get(res_id, 0)) + got
	if gained <= 0:
		_exit_mine()
		_find_next(-1)
		return
	# 九阶段：矿场上方飘字（铁+4 铜+4 等）
	if game != null and game.has_method("spawn_resource_gain"):
		game.spawn_resource_gain(owner_state.index, gains)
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
