extends Node
## 四阶段视觉验证：4 人分屏紧凑 HUD + 瞄准面板（弹道预览）在 718×403 视口内可见。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(4)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.6).timeout
	var p0 = game.players[0]
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 200)
	p0.add_resource("iron", 200)
	p0.add_resource("copper", 200)
	game.build_ballista(0)
	game.open_aim_panel(0)
