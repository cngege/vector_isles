class_name ResourceNode
extends Node3D
## 可采集资源：树（木头，地表）/ 铁矿 / 铜矿（五阶段起位于矿场内部，玩家不可见）。
## 九阶段：树木为有限量（3 趟采完）——采集时逐次缩小、耗尽后消失；存活树 ≤3 时由 IslandBuilder 立刻在别处补种新树。
## 矿脉仍为无限可采（infinite=true，不参与缩小/刷新逻辑）。

var res_type := GameConst.RES_WOOD
var amount := 30
var max_amount := 30
var visual_root: Node3D = null
var depleted := false
var respawn_timer := 0.0
var island: Island = null
## true = 矿场内部矿脉：不生成地表模型，NPC 进入矿场后采集
var subsurface := false
## 八阶段：矿场资源无限可采（树木改为「有限单棵 + 自动补种」，仍保证岛上永远有木头可采）
var infinite := false
## 九阶段：树木视觉基础缩放（_add_tree 随机 s），缩小/生长动画在它之上按比例变化
var base_scale := Vector3.ONE
## 九阶段：是否由自动补种长出的新树（测试/调试）
var regrown := false

var _visual_tween: Tween = null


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


func _visual_scale_for(a: int) -> Vector3:
	var ratio: float = clampf(float(a) / float(maxi(max_amount, 1)), 0.0, 1.0)
	var s: float = 0.35 + 0.65 * ratio
	return base_scale * s


func _update_visual() -> void:
	if visual_root == null:
		return
	_animate_visual_scale(_visual_scale_for(amount), GameConst.TREE_SHRINK_TIME)


func _animate_visual_scale(target: Vector3, duration: float) -> void:
	if visual_root == null:
		return
	if _visual_tween != null and _visual_tween.is_valid():
		_visual_tween.kill()
	_visual_tween = create_tween()
	_visual_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_visual_tween.tween_property(visual_root, "scale", target, maxf(duration, 0.01))


## 九阶段：新树生长动画（从很小放大到基础缩放）。
func play_grow() -> void:
	if visual_root == null:
		return
	if _visual_tween != null and _visual_tween.is_valid():
		_visual_tween.kill()
	visual_root.scale = Vector3(0.05, 0.05, 0.05)
	_visual_tween = create_tween()
	_visual_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_visual_tween.tween_property(visual_root, "scale", base_scale, GameConst.TREE_GROW_TIME)


func _deplete() -> void:
	depleted = true
	if res_type == GameConst.RES_WOOD:
		# 九阶段：树木耗尽——缩小消失；由 IslandBuilder 检查存活树数量并在别处补种新树
		if visual_root != null:
			if _visual_tween != null and _visual_tween.is_valid():
				_visual_tween.kill()
			_visual_tween = create_tween()
			_visual_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
			_visual_tween.tween_property(visual_root, "scale", Vector3(0.01, 0.01, 0.01), GameConst.TREE_DEPLETE_TIME)
		IslandBuilder.on_tree_depleted(island)
		return
	respawn_timer = GameConst.RESOURCE_RESPAWN_TIME
	set_process(true)
	if visual_root != null:
		_animate_visual_scale(Vector3(0.01, 0.01, 0.01), 0.3)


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
		visual_root.scale = base_scale
		if _visual_tween != null and _visual_tween.is_valid():
			_visual_tween.kill()
		_visual_tween = create_tween()
		_visual_tween.tween_property(visual_root, "scale", base_scale, 0.3)


func is_harvestable() -> bool:
	return not depleted and amount > 0
