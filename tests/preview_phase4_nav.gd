extends Node
## 四阶段视觉验证：6 名 NPC 在同一资源点周围分散采集（寻路 + 槽位 + 互相排斥）。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	var p0 = game.players[0]
	while p0.workers.size() < GameConst.NPC_MAX:
		game._spawn_npc(0, true)
	var node = null
	var best := 100000.0
	for r in p0.island.resource_nodes:
		if not is_instance_valid(r) or not r.is_harvestable():
			continue
		if r.res_type != GameConst.RES_IRON:
			continue
		var d: float = p0.island.base_node.global_position.distance_to(r.global_position)
		if d < best:
			best = d
			node = r
	if node == null:
		for r in p0.island.resource_nodes:
			if is_instance_valid(r) and r.is_harvestable():
				node = r
				break
	if node != null:
		for w in p0.workers:
			if is_instance_valid(w):
				w.assign(node)
		game.rigs[0].focus = node.global_position
		game.rigs[0].focus_limit = 0.0
	game.rigs[0].zoom = 1.05
