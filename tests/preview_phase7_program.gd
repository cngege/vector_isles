extends Node
## 七阶段视觉验证：无人机积木编程面板（框架）。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	var p0: PlayerState = game.players[0]
	for tech in ["drone_factory", "drone_bomb", "drone_programmable"]:
		p0.research[tech] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 300)
	p0.add_resource("iron", 300)
	p0.add_resource("copper", 300)
	game.produce_drone(0)
	p0.drone_production_timer = 0.0
	p0.drone_ready = true
	game.mount_bomb(0)
	p0.drone_controller = "programmable"
	# 默认程序 + 追加两块积木，展示编辑框架
	game.open_program_panel(0)
	game._program_confirm(0, 1)
	game._program_confirm(0, 0)
	game.rigs[0].hud.nav(4)
