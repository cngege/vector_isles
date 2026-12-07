extends Node
## 三阶段视觉验证：弩炮瞄准面板（解锁弩炮 → 建造 → 打开瞄准面板）。

func _ready() -> void:
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	var p0 = game.players[0]
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 300)
	p0.add_resource("iron", 300)
	p0.add_resource("copper", 300)
	game.build_ballista(0)
	game.open_aim_panel(0)
	# 展示水平偏差在可视化中的表现（俯视图瞄准线偏离目标 8°）
	game.adjust_aim(0, 4.0, 0.0)
