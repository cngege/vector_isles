class_name DroneProgramRunner
extends RefCounted
## 积木程序解释器：按 5Hz 推进积木，只调用 GameManager/Drone 的受限接口。
## 所有执行都有超时，保证程序一定结束（不会死循环/永久占用无人机）。

const TICK := 0.2
const GOTO_TIMEOUT := 7.0
const DROP_TIMEOUT := 6.0
const RETURN_TIMEOUT := 12.0

var drone: Drone = null
var program: DroneProgram = null
var repeat_left := 1
var block_index := 0
var runtime := 0.0
var done := false
var status := "待启动"

var _state := ""
var _wait_left := 0.0
var _block_timer := 0.0
var _block_started := false


func setup(p_drone: Drone, p_program: DroneProgram) -> void:
	drone = p_drone
	program = p_program
	repeat_left = maxi(program.repeat, 1)
	block_index = 0
	runtime = 0.0
	done = false
	_state = ""
	_block_started = false
	status = "准备执行"


func tick(delta: float) -> void:
	if done or drone == null or not is_instance_valid(drone) or not drone.alive:
		return
	runtime += delta
	if runtime >= GameConst.DRONE_PROGRAM_MAX_RUNTIME:
		_finish("程序超时")
		return
	if not _block_started:
		_start_block()
		return
	_block_timer -= delta
	match _state:
		"goto":
			status = "前往目标"
			if _target_reached():
				_next_block()
			elif _block_timer <= 0.0:
				_next_block()
		"wait":
			status = "悬停等待"
			_wait_left -= delta
			if _wait_left <= 0.0:
				_next_block()
		"drop":
			status = "投放航弹"
			if _try_drop():
				_next_block()
			elif not drone.has_bomb or _block_timer <= 0.0:
				_next_block()
		"return":
			status = "返航"
			if _target_reached():
				_finish("程序完成")
			elif _block_timer <= 0.0:
				_finish("程序完成")
		_:
			_next_block()


func _start_block() -> void:
	_block_started = true
	if program == null or block_index < 0 or block_index >= program.blocks.size():
		_finish("程序完成")
		return
	var b: Dictionary = program.blocks[block_index]
	var kind := String(b.get("type", ""))
	var game = drone.game
	var st: PlayerState = drone.state
	match kind:
		"goto":
			_state = "goto"
			var target_kind := String(b.get("target", "enemy_base"))
			var point: Vector3 = game.program_target_point(st.index, target_kind)
			drone.program_fly_to(point)
			# 超时按实际距离估算（DRONE_SPEED 20），避免远距离目标还没到就超时跳过
			var flat_dist: float = Vector2(drone.global_position.x - point.x, drone.global_position.z - point.z).length()
			_block_timer = clampf(flat_dist / maxf(GameConst.DRONE_SPEED, 1.0) + 4.0, 4.0, 20.0)
			status = "前往%s" % _target_label(target_kind)
		"wait":
			_state = "wait"
			_wait_left = clampf(float(b.get("seconds", 1.0)), 0.1, 5.0)
			_block_timer = _wait_left + 0.5
			drone.program_hover()
			status = "悬停等待 %.1f 秒" % _wait_left
		"drop_bomb":
			_state = "drop"
			_block_timer = DROP_TIMEOUT
			drone.program_hover()
			status = "准备投放"
		"return_home":
			_state = "return"
			if st.island != null and st.island.base_node != null:
				drone.program_fly_to(st.island.base_node.global_position)
				var home_dist: float = Vector2(drone.global_position.x - st.island.base_node.global_position.x, drone.global_position.z - st.island.base_node.global_position.z).length()
				_block_timer = clampf(home_dist / maxf(GameConst.DRONE_SPEED, 1.0) + 3.0, 3.0, 18.0)
			else:
				_block_timer = RETURN_TIMEOUT
			status = "返航"
		_:
			_next_block()


func _next_block() -> void:
	_block_started = false
	block_index += 1
	if block_index >= program.blocks.size():
		block_index = 0
		repeat_left -= 1
		if repeat_left <= 0:
			_finish("程序完成")
			return
	status = "下一块"


func _finish(reason: String) -> void:
	if done:
		return
	done = true
	status = reason
	drone.program_hover()
	drone.finish_program()


func _target_reached() -> bool:
	if not drone.has_program_target:
		return true
	var flat := Vector2(drone.global_position.x - drone.program_target.x, drone.global_position.z - drone.program_target.z).length()
	return flat < 9.0


func _try_drop() -> bool:
	var game = drone.game
	if game == null:
		return false
	var st: PlayerState = drone.state
	if not drone.has_bomb:
		return false
	var facility: Dictionary = game.find_enemy_facility(st.index, drone.global_position, GameConst.DRONE_CONTACT_DIST)
	if facility.is_empty():
		return false
	return game.program_drop_bomb(drone, facility)


static func _target_label(kind: String) -> String:
	var idx: int = GameConst.DRONE_BLOCKS[0]["targets"].find(kind)
	if idx < 0:
		return kind
	return String(GameConst.DRONE_BLOCKS[0]["target_names"][idx])
