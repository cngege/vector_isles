extends Node
## 十一阶段视觉验证：3 人分屏「等尺寸居中 + 背景填充」方案。
## 左列上下两名玩家（各占半高），右列第三名玩家与左列等大并垂直居中，右侧上下空余区域用深紫星光背景填充。
## 默认方案「等面积三列」可直接在 3 人局查看，或在主菜单 设置 → 三人分屏 切换。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(3)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	# 仅本预览强制切换，不写入用户设置
	game.three_player_layout = GameSettings.THREE_EQUAL_SIZE
	game._apply_layout()
