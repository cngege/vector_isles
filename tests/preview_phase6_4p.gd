extends Node
## 六阶段视觉验证：4 人分屏 HUD（新 UI 风格，不打开面板）。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(4)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
