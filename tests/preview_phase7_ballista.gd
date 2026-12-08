extends Node
## 七阶段视觉验证：Lv2 弩炮是在原设备上升级后的外观（不新建第二座）。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	var p0: PlayerState = game.players[0]
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 300)
	p0.add_resource("iron", 300)
	p0.add_resource("copper", 300)
	game.build_ballista(0)
	game.build_ballista(0)
	if p0.ballista_nodes.size() > 0:
		var rig = game.rigs[0]
		rig.focus = (p0.ballista_nodes[0] as Node3D).global_position
		rig.focus_limit = 0.0
		rig.zoom = 0.8
