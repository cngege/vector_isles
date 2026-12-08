extends Node
## 八阶段视觉验证：发电厂 Lv3 与岛屿建筑布局。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	var p0: PlayerState = game.players[0]
	p0.research["power_plant"] = "done"
	p0.research["power_plant_l2"] = "done"
	p0.research["power_plant_l3"] = "done"
	p0._refresh_research_states()
	game._on_research_completed("power_plant", 0)
	game._on_research_completed("power_plant_l2", 0)
	game._on_research_completed("power_plant_l3", 0)
	if p0.island.power_plant_node != null:
		var rig = game.rigs[0]
		rig.focus = (p0.island.power_plant_node as Node3D).global_position
		rig.focus_limit = 0.0
		rig.zoom = 0.8
