extends Node
## 三阶段视觉验证：对局结束 → 游戏结算画面（胜利方 + 玩家统计）。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	game.players[0].add_resource("wood", 200)
	game.players[0].add_resource("iron", 150)
	game.players[0].add_resource("copper", 120)
	game.players[0].research["ballista"] = "done"
	game.players[0]._refresh_research_states()
	game.build_ballista(0)
	game.players[1].take_damage(99999)
