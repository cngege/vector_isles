extends Node
## 五阶段视觉验证：细化后的基地 / 研究所 / 无人机生产线 / 弩炮模型（每隔 1.6 秒切换镜头）。

const Session = preload("res://scripts/core/game_session.gd")

var game: Node = null
var p0: PlayerState = null
var t := 0.0
var stage := -1


func _ready() -> void:
	Session.setup_debug(2)
	game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	p0 = game.players[0]
	for tech in ["ballista", "drone_factory", "sky_guard"]:
		p0.research[tech] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 500)
	p0.add_resource("iron", 500)
	p0.add_resource("copper", 500)
	game.build_ballista(0)
	Buildings.add_drone_pad(p0.island, p0)
	Buildings.add_sky_guard(p0.island, p0)
	_focus(p0.island.base_node)


func _process(delta: float) -> void:
	if game == null or p0 == null:
		return
	t += delta
	var new_stage := int(t / 1.6)
	if new_stage == stage:
		return
	stage = new_stage
	match stage:
		1:
			_focus(p0.island.lab_node)
		2:
			_focus(p0.island.drone_pad_node)
		3:
			_focus(p0.ballista_nodes[0] if p0.ballista_nodes.size() > 0 else p0.island.base_node)
		4:
			_focus(p0.island.sky_guard_node)


func _focus(node: Node3D) -> void:
	if node == null or game.rigs.is_empty():
		return
	var rig = game.rigs[0]
	rig.focus = (node as Node3D).global_position
	rig.focus_limit = 0.0
	rig.zoom = 0.8
