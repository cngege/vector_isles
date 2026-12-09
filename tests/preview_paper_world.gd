extends Node
## 剪纸视觉验证用预览场景（开发辅助，不参与正式流程）：
## 2 人局，镜头拉远并把焦点移到岛缘，检查「纸岩 → 浪花环 → 沙岸 → 草盘 → 草环」的层叠关系。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.6).timeout
	var p0 = game.players[0]
	var rig = game.rigs[0]
	rig.focus = p0.island.global_position + Vector3(0.0, 0.0, p0.island.radius * 0.55)
	rig.focus_limit = 0.0
	rig.zoom = 1.5
