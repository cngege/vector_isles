extends Node
## 十一阶段补充视觉验证：光标悬停在可交互设施上时的金色描边高亮 + 地面光环 + 点击提示。
## 2 人局：左侧 P1 键鼠悬停自己的弩炮（相机对准弩炮）；右侧 P2 手柄圆形光标悬停在矿场（相机对准矿场）。
## 键鼠悬停由真实鼠标位置驱动，预览为稳定展示直接用 game.update_hover 指定；手柄走真实光标位置。

const Session = preload("res://scripts/core/game_session.gd")


func _ready() -> void:
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	# P1：研究并建造弩炮，相机对准弩炮，展示悬停高亮
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 200)
	p0.add_resource("iron", 200)
	p0.add_resource("copper", 200)
	game.build_ballista(0)
	var rig0: PlayerRig = game.rigs[0]
	rig0.set_process(false)
	rig0.hud.close_panel()
	var bpos: Vector3 = (p0.ballista_nodes[0] as Node3D).global_position
	rig0.focus = bpos
	rig0.focus_limit = 0.0
	rig0.zoom = 1.1
	rig0._update_camera()
	game.update_hover(0, bpos)
	# P2：手柄圆形光标移到矿场入口前（真实光标悬停路径），相机对准矿场
	var rig1: PlayerRig = game.rigs[1]
	rig1.hud.close_panel()
	rig1.focus = p1.island.mine_camp.global_position
	rig1.focus_limit = 0.0
	rig1.zoom = 1.0
	rig1.cursor_pos = p1.island.mine_camp.global_position + Vector3(0.6, 0.0, 1.4)
