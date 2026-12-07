class_name Worker
extends Node3D
## NPC（采集单位）：NavigationAgent3D 寻路到资源点（分散站位），采集入账；可被无人机摧毁。
## 同一资源点被多个 NPC 采集时，按槽位环绕分布 + 互相排斥，避免模型重叠成"只显示一个"。

enum State { IDLE, MOVE, GATHER }

var owner_state: PlayerState = null
var island: Island = null
var game: Node = null
var target_node: ResourceNode = null
var nav_agent: NavigationAgent3D = null

var speed := GameConst.WORKER_SPEED
var state := State.IDLE
var gather_timer := 0.0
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
	state = State.MOVE
	_update_nav_target()


func stop() -> void:
	target_node = null
	state = State.IDLE


func die() -> void:
	if not _alive:
		return
	_alive = false
	set_process(false)
	if game != null:
		game.spawn_explosion(global_position + Vector3(0, 0.6, 0), owner_state.color if owner_state else Color.WHITE)
	queue_free()


## 每个 NPC 在同一资源点周围拥有独立槽位，避免全部挤在同一个点。
func slot_position() -> Vector3:
	if target_node == null or not is_instance_valid(target_node):
		return global_position
	var slot := 0
	var total := 1
	if owner_state != null:
		slot = owner_state.workers.find(self)
		if slot < 0:
			slot = 0
		total = maxi(owner_state.workers.size(), 1)
	var ang: float = TAU * float(slot) / float(total)
	var radius := 1.8
	var pos: Vector3 = target_node.global_position + Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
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
	if nav_agent != null and target_node != null and is_instance_valid(target_node):
		var slot := slot_position()
		nav_agent.target_position = Vector3(slot.x, 0.3, slot.z)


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


func _process(delta: float) -> void:
	match state:
		State.IDLE:
			_bob_time += delta
			if _body:
				_body.position.y = 0.55 + sin(_bob_time * 2.0) * 0.02
		State.MOVE:
			_tick_move(delta)
		State.GATHER:
			_tick_gather(delta)


func _tick_move(delta: float) -> void:
	if not is_instance_valid(target_node) or not target_node.is_harvestable():
		_find_next(-1)
		return
	var slot := slot_position()
	var next := slot
	var has_path := false
	# 有有效导航路径时沿路径走（绕过基地等障碍）；无路径时退化为直线移动
	if nav_agent != null:
		var path: PackedVector3Array = nav_agent.get_current_navigation_path()
		if path.size() > 1:
			var nav_next: Vector3 = nav_agent.get_next_path_position()
			if nav_next.distance_to(global_position) > 0.05:
				next = nav_next
				has_path = true
	var desired_dist := Vector2(slot.x - global_position.x, slot.z - global_position.z).length()
	if desired_dist <= 0.7:
		state = State.GATHER
		gather_timer = GameConst.GATHER_TIME
		return
	var dir := (next - global_position)
	dir.y = 0.0
	if dir.length() < 0.001:
		dir = (slot - global_position)
		dir.y = 0.0
	dir = dir.normalized()
	# 无导航路径时也不能让 NPC 直线穿过中央基地：贴近基地时改为沿外缘切向绕行
	if not has_path and island != null and island.base_node != null:
		var base: Vector3 = island.base_node.global_position
		var cur := global_position - base
		cur.y = 0.0
		var inner := 7.4
		if cur.length() < inner:
			# 已经在空洞内：先向外推
			dir = (dir + cur.normalized() * 1.5).normalized()
		else:
			var step: Vector3 = dir * speed * delta
			var cand := cur + Vector3(step.x, 0.0, step.z)
			if cand.length() < inner:
				var out: Vector3 = cur.normalized()
				var tangent := Vector3(-out.z, 0.0, out.x)
				var toward: Vector3 = slot - global_position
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


func _find_next(wanted_type: int) -> void:
	target_node = null
	if island == null:
		state = State.IDLE
		return
	var best: ResourceNode = null
	var best_dist := 100000.0
	for node in island.resource_nodes:
		if not is_instance_valid(node) or not node.is_harvestable():
			continue
		if wanted_type >= 0 and node.res_type != wanted_type:
			continue
		var d: float = global_position.distance_to(node.global_position)
		if d < best_dist:
			best_dist = d
			best = node
	if best == null:
		state = State.IDLE
	else:
		target_node = best
		state = State.MOVE
		_update_nav_target()
