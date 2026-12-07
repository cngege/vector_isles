extends Node
## 三阶段视觉验证：3 人局中淘汰一名玩家 → 其视口缩小为观战条并显示游戏结束画面。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(3)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	game.players[2].take_damage(99999)
