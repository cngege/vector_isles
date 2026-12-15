extends Node
## 十阶段视觉验证：手柄断开时，在该玩家的分屏区域居中显示「玩家控制器已经断开」并持续小幅缩放。
## 2 人局：P1 键鼠不受影响，P2（手柄，debug joy_device=0）显示断连提示。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.6).timeout
	var p1: PlayerState = game.players[1]
	# 模拟 P2 手柄断开：走真实 Input 信号，只影响 P2 自己的显示区域
	Input.joy_connection_changed.emit(p1.joy_device, false)
