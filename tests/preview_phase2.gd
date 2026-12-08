extends Node
## 二阶段视觉验证用预览场景（开发辅助，不参与正式流程）。
## 运行后：给 P0 解锁全部科技并建造完成建筑；1.5 秒后发射远控无人机；
## 2.5 秒时在 P1 基地制造一次爆炸 + 受击闪屏；P1 保持低血量（红色闪烁边框）。

func _ready() -> void:
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.4).timeout
	var p0 = game.players[0]
	var p1 = game.players[1]
	for tech in ["ballista", "drone_factory", "drone_bomb", "drone_autopilot", "drone_remote", "sky_guard"]:
		p0.research[tech] = "done"
	p0._refresh_research_states()
	game._on_research_completed("drone_factory", 0)
	game._on_research_completed("sky_guard", 0)
	p0.add_resource("wood", 300)
	p0.add_resource("iron", 300)
	p0.add_resource("copper", 300)
	game.build_ballista(0)
	p1.base_hp = 120
	print("P1 low hp=", p1.is_low_hp(), " border_size=", game.rigs[1].hud._low_hp.size, " visible=", game.rigs[1].hud._low_hp.visible)
	await get_tree().create_timer(1.1).timeout
	game.produce_drone(0)
	# 预览场景跳过 25 秒生产计时，直接完成（正式玩法需等待）
	p0.drone_production_timer = 0.0
	p0.drone_ready = true
	game.mount_bomb(0)
	game.launch_drone(0, {"controller": "remote", "has_bomb": true})
	await get_tree().create_timer(1.0).timeout
	Explosion.burst(game, p1.island.base_node.global_position + Vector3(0, 2.5, 0), Color(1.0, 0.6, 0.2), Visibility.layers_for_players([0, 1]), 1.6)
	game.rigs[1].hud.flash_hit()
