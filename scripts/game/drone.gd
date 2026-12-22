class_name Drone
extends Node3D
## 无人机：自动飞控（成功/失败各 50%）与远控飞控（30×30 雷达 + 手动转向）。
## 挂载航弹时命中才造成伤害；未挂载航弹则无伤害。

signal finished(drone)

var game: Node = null
var state: PlayerState = null
var controller := ""          # auto / remote / programmable
var mode := "auto"            # auto / remote
## 九阶段：挂载的航弹数量（默认 0–1；研究双弹挂架后 0–2）。每枚 60 伤害。
var bombs := 0
var has_bomb: bool:
	get:
		return bombs > 0
var lost := false
var alive := true

var heading := Vector3(0, 0, -1)
var speed := GameConst.DRONE_SPEED
var elapsed := 0.0
var target_index := -1
var target_point := Vector3.ZERO

## 七阶段：可编程飞控
var program_runner: DroneProgramRunner = null
var program_target := Vector3.ZERO
var has_program_target := false

var _steer := Vector2.ZERO
var _spin := 0.0
var _rotor: Node3D = null
## 手动远控加速（长按加速键）：只影响 remote 模式的前进速度，×4/3。
var boost := false


func setup(p_game: Node, p_state: PlayerState, p_controller: String, p_bombs: int, p_lost: bool, p_target_index: int, p_from: Vector3, p_target_point: Vector3) -> void:
	game = p_game
	state = p_state
	controller = p_controller
	bombs = p_bombs
	lost = p_lost
	target_index = p_target_index
	target_point = p_target_point
	match p_controller:
		"remote":
			mode = "remote"
		"programmable":
			mode = "programmable"
		_:
			mode = "auto"
	global_position = p_from
	var dir := Vector3(p_target_point.x - p_from.x, 0.0, p_target_point.z - p_from.z)
	if dir.length() > 0.1:
		heading = dir.normalized()
	_build_visual()
	visibility_setup()


func setup_program(program: DroneProgram) -> void:
	program_runner = DroneProgramRunner.new()
	program_runner.setup(self, program)


func visibility_setup() -> void:
	# 飞行器位于公共层：任何玩家在其视野范围内都能看到（海面之上不属于任何岛）
	Visibility.apply_layers(self, Visibility.PUBLIC_LAYER)


func _build_visual() -> void:
	var body := Node3D.new()
	add_child(body)
	_rotor = body
	var color := state.color if state else Color.WHITE
	MeshKit.box(body, Vector3(1.8, 0.5, 2.4), Vector3.ZERO, color.darkened(0.15))
	MeshKit.box(body, Vector3(4.4, 0.14, 0.8), Vector3(0, 0.1, 0.2), Color(0.3, 0.34, 0.4))
	MeshKit.sphere(body, 0.42, Vector3(0, 0.45, -0.2), Color(0.7, 0.85, 1.0))
	for i in range(4):
		var sx := -1.9 if i % 2 == 0 else 1.9
		var sz := -0.9 if i < 2 else 1.1
		var rotor := MeshKit.cylinder(body, 0.02, 0.02, 0.8, 4, Vector3(sx, 0.1, sz), Color(0.25, 0.28, 0.32))
		rotor.rotation_degrees = Vector3(90, 0, 0)
		var disc := MeshKit.cylinder(body, 1.0, 1.0, 0.04, 10, Vector3(sx, 0.3, sz), Color(0.85, 0.9, 1.0, 1.0))
		disc.material_override = MeshKit.emissive(Color(0.6, 0.75, 0.95), 0.6)
	if has_bomb:
		MeshKit.box(body, Vector3(0.6, 0.6, 1.2), Vector3(0, -0.5, 0), Color(0.9, 0.35, 0.2))
		MeshKit.label3d(body, "航弹" if bombs <= 1 else "航弹×%d" % bombs, Vector3(0, -1.2, 0), Color(1, 0.5, 0.3), 40)


## 九阶段：当前飞控的存活时间——手动远控 +50%（36 秒），自动/编程保持 24 秒。
func max_lifetime() -> float:
	if mode == "remote":
		return GameConst.DRONE_MAX_LIFETIME * GameConst.DRONE_REMOTE_LIFETIME_MULT
	return GameConst.DRONE_MAX_LIFETIME


func steer(dir: Vector2) -> void:
	_steer = dir


## 手动加速开关：由 PlayerRig 在 remote 模式下每帧根据加速键刷新。
func set_boost(value: bool) -> void:
	boost = value


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if not alive:
		return
	elapsed += delta
	if _rotor:
		_spin += delta * (36.0 if boost and mode == "remote" else 30.0)
		_rotor.rotation.y = _spin
	if mode == "remote":
		_step_remote(delta)
	elif mode == "programmable":
		_step_programmable(delta)
	else:
		_step_auto(delta)


## 七阶段：程序控制飞行；具体积木由 DroneProgramRunner 推进。
func _step_programmable(delta: float) -> void:
	if program_runner == null:
		_finish()
		return
	program_runner.tick(delta)
	if not alive:
		return
	if elapsed >= max_lifetime():
		finish_program()
		return
	if has_program_target:
		var flat_target := Vector3(program_target.x, global_position.y, program_target.z)
		if global_position.distance_to(flat_target) > 1.0:
			var dir := flat_target - global_position
			dir.y = 0.0
			if dir.length() > 0.001:
				heading = dir.normalized()
			_move(delta)
		else:
			_hover(delta)
	else:
		_hover(delta)


func _hover(_delta: float) -> void:
	global_position.y = GameConst.DRONE_ALTITUDE + sin(elapsed * 2.5) * 0.4
	rotation.y = atan2(heading.x, heading.z)


func program_fly_to(point: Vector3) -> void:
	program_target = point
	has_program_target = true


func program_hover() -> void:
	has_program_target = false


func finish_program() -> void:
	_finish()


func _step_remote(delta: float) -> void:
	if _steer.length() > 0.12:
		var desired := Vector3(_steer.x, 0.0, _steer.y)
		if desired.length() > 0.001:
			var cur_angle := atan2(heading.x, heading.z)
			var des_angle := atan2(desired.x, desired.z)
			var diff := wrapf(des_angle - cur_angle, -PI, PI)
			var step_angle := clampf(diff, -GameConst.DRONE_TURN_RATE * delta, GameConst.DRONE_TURN_RATE * delta)
			cur_angle += step_angle
			heading = Vector3(sin(cur_angle), 0.0, cos(cur_angle))
	_move(delta, GameConst.DRONE_BOOST_MULT if boost else 1.0)
	# 九阶段：手动远控存活时间 +50%（36 秒）；不再在敌方建筑上方自动投弹，必须手动投掷。
	if elapsed >= max_lifetime():
		_finish()
		return


func _step_auto(delta: float) -> void:
	var flat_target := Vector3(target_point.x, global_position.y, target_point.z)
	var dist: float = global_position.distance_to(flat_target)
	if dist > 0.5:
		var dir := (flat_target - global_position)
		dir.y = 0.0
		heading = dir.normalized()
	_move(delta)
	if dist < 10.0:
		game.on_auto_drone_arrived(self)
		_finish()
		return
	if elapsed >= max_lifetime():
		game.on_drone_lost_over_sea(self)
		_finish()


func _move(delta: float, speed_mult: float = 1.0) -> void:
	global_position += heading * speed * speed_mult * delta
	global_position.y = GameConst.DRONE_ALTITUDE + sin(elapsed * 2.5) * 0.4
	rotation.y = atan2(heading.x, heading.z)


func _finish() -> void:
	if not alive:
		return
	alive = false
	set_process(false)
	finished.emit(self)


## 被“苍穹”拦截：立即终止并通知管理器处理特效。
func take_down() -> void:
	if not alive:
		return
	alive = false
	set_process(false)
	finished.emit(self)


## 30×30 雷达扫描：0 海面；1+p 敌方岛屿；100+p 敌方基地；200+p 敌方研究所；300+p 敌方 NPC；
## 九阶段己方特殊标记：10+p 己方岛屿；110+p 己方基地；210+p 己方研究所；310+p 己方 NPC。
func scan_grid() -> Array:
	var n := GameConst.RADAR_GRID
	var cells: Array = []
	cells.resize(n * n)
	cells.fill(0)
	if game == null:
		return cells
	var half := int(n / 2.0)
	var cell_world := GameConst.RADAR_CELL_WORLD
	var time_factor: float = clampf(elapsed / GameConst.RADAR_SCAN_TIME, 0.0, 1.0)
	for p in game.players:
		if p.island == null:
			continue
		var is_own: bool = p.index == state.index
		if not is_own and not p.alive:
			continue
		var center: Vector3 = p.island.global_position
		var d: float = Vector2(center.x - global_position.x, center.z - global_position.z).length()
		var closeness: float = clampf(1.0 - d / 220.0, 0.15, 1.0)
		var r_cells: int = int(round(time_factor * closeness * 5.0))
		var gx: int = int(round((center.x - global_position.x) / cell_world)) + half
		var gy: int = int(round((center.z - global_position.z) / cell_world)) + half
		# 超出雷达窗口的岛屿在边缘显示方向像素（保证开局也能看到各岛位置）
		gx = clampi(gx, 0, n - 1)
		gy = clampi(gy, 0, n - 1)
		var code_island: int = (GameConst.RADAR_OWN_ISLAND_CODE + p.index) if is_own else (1 + p.index)
		var code_base: int = (GameConst.RADAR_OWN_BASE_CODE + p.index) if is_own else (100 + p.index)
		var code_lab: int = (GameConst.RADAR_OWN_LAB_CODE + p.index) if is_own else (200 + p.index)
		var code_npc: int = (GameConst.RADAR_OWN_NPC_CODE + p.index) if is_own else (300 + p.index)
		_paint_disc(cells, gx, gy, r_cells, code_island)
		if is_own or r_cells >= GameConst.RADAR_REVEAL_RADIUS:
			_paint(cells, gx, gy, code_base)
			if p.lab_alive:
				var lab_world: Vector3 = center + GameConst.LAB_OFFSET
				_paint_world(cells, lab_world, code_lab)
			for w in p.workers:
				if is_instance_valid(w) and w.visible:
					_paint_world(cells, w.global_position, code_npc)
	return cells


func _paint_world(cells: Array, world_pos: Vector3, code: int) -> void:
	var n := GameConst.RADAR_GRID
	var half := int(n / 2.0)
	var gx: int = int(round((world_pos.x - global_position.x) / GameConst.RADAR_CELL_WORLD)) + half
	var gy: int = int(round((world_pos.z - global_position.z) / GameConst.RADAR_CELL_WORLD)) + half
	_paint(cells, gx, gy, code)


func _paint(cells: Array, gx: int, gy: int, code: int) -> void:
	var n := GameConst.RADAR_GRID
	if gx < 0 or gy < 0 or gx >= n or gy >= n:
		return
	cells[gy * n + gx] = code


func _paint_disc(cells: Array, cx: int, cy: int, radius: int, code: int) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx * dx + dy * dy <= radius * radius:
				_paint(cells, cx + dx, cy + dy, code)
