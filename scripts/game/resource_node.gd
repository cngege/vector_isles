class_name ResourceNode
extends Node3D
## 可采集资源：树（木头，地表）/ 铁矿 / 铜矿（五阶段起位于矿场内部，玩家不可见）。
## 采集耗尽后进入刷新倒计时，到点重新长出。

var res_type := GameConst.RES_WOOD
var amount := 30
var max_amount := 30
var visual_root: Node3D = null
var depleted := false
var respawn_timer := 0.0
var island: Island = null
## true = 矿场内部矿脉：不生成地表模型，NPC 进入矿场后采集
var subsurface := false
## 八阶段：林场/矿场资源无限可采（采集速度仍受 GATHER_TIME / MINE_GATHER_TIME 限制）
var infinite := false


func setup(type: int, total: int, p_subsurface: bool = false, p_infinite: bool = false) -> void:
	res_type = type
	amount = total
	max_amount = total
	subsurface = p_subsurface
	infinite = p_infinite
	set_process(false)


func consume(request: int) -> int:
	if depleted:
		return 0
	if infinite:
		return request
	var got: int = mini(request, amount)
	amount -= got
	_update_visual()
	if amount <= 0:
		_deplete()
	return got


func _update_visual() -> void:
	if visual_root == null:
		return
	var ratio: float = clampf(float(amount) / float(max_amount), 0.0, 1.0)
	var s: float = 0.35 + 0.65 * ratio
	visual_root.scale = Vector3(s, s, s)


func _deplete() -> void:
	depleted = true
	respawn_timer = GameConst.RESOURCE_RESPAWN_TIME
	set_process(true)
	if visual_root != null:
		var tween := create_tween()
		tween.tween_property(visual_root, "scale", Vector3(0.01, 0.01, 0.01), 0.3)


func _process(delta: float) -> void:
	if not depleted:
		set_process(false)
		return
	respawn_timer -= delta
	if respawn_timer <= 0.0:
		_respawn()


func _respawn() -> void:
	depleted = false
	amount = max_amount
	set_process(false)
	if visual_root != null:
		visual_root.scale = Vector3.ONE
		var tween := create_tween()
		tween.tween_property(visual_root, "scale", Vector3.ONE, 0.3)


func is_harvestable() -> bool:
	return not depleted and amount > 0
