extends Node
## 五阶段视觉验证：矿场内部采集（NPC 进入矿场后隐藏，矿脉不再裸露地表）。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	var p0: PlayerState = game.players[0]
	for w in p0.workers:
		if is_instance_valid(w):
			w.stop()
	while p0.workers.size() < 4:
		game._spawn_npc(0, true)
	var ore: ResourceNode = null
	for node in p0.island.resource_nodes:
		if is_instance_valid(node) and node.subsurface and node.is_harvestable():
			ore = node
			break
	if ore != null:
		for w in p0.workers:
			if is_instance_valid(w):
				w.assign(ore)
	var rig = game.rigs[0]
	rig.focus = p0.island.mine_camp.global_position
	rig.focus_limit = 0.0
	rig.zoom = 0.8
