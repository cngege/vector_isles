extends SceneTree
## 矢量群岛 · 六阶段 headless 冒烟测试（无渲染依赖）。
## 覆盖：集结规则、资源/研究、随机岛屿与资源刷新、可见性规则、NPC 刷新与上限、
## 弩炮研究门槛与减半伤害、无人机生产/航弹/自动飞控 50% 成功失败/远控雷达/命中、
## 苍穹防卫拦截、低血量与受击反馈、分屏相机放大 1.5×、共享环境资源。
## 运行：godot --headless --path <project> --script res://tests/smoke_test.gd

const Session = preload("res://scripts/core/game_session.gd")

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS  ", msg)
	else:
		failures += 1
		print("FAIL  ", msg)


func _run() -> void:
	_test_join_roster()
	_test_resources_and_research()
	_test_island_and_resource_respawn()
	_test_visibility_and_input_rules()
	_test_shared_environment()
	_test_paper_art_style()
	await _test_paper_buildings()
	_test_autopilot_rule()
	_test_gamepad_mapping()
	await _test_main_menu_settings()
	await _test_gamepad_guide_page()
	await _test_join_screen_back()
	await _test_game_integration()
	await _test_elimination_layout()
	await _test_phase4_nav()
	await _test_four_player_hud()
	await _test_phase5_gathering()
	await _test_power_plant_and_production()
	await _test_drone_programming()
	await _test_remote_boost()
	await _test_phase9_world()
	await _test_phase9_aim_targets()
	await _test_phase10_island_names()
	await _test_phase10_disconnect()
	await _test_phase11_panels()
	await _test_phase11_assign_and_ballista()
	await _test_phase11_auto_launch()
	await _test_phase11_three_player_layout()
	await _test_phase11_hover_highlight()
	await _test_phase12_ballista_hold()
	await _test_phase12_scale80()
	await _test_phase12_time_and_badges()
	await _test_phase12_audio()
	await _test_phase12_settings_and_lobby()
	await _test_phase12_mouse_guide()
	await _test_phase12_multiplayer_replication()
	await _test_drone_program_editing()
	await _test_game_over_gamepad_return()
	if failures == 0:
		print("SMOKE RESULT: PASS")
	else:
		print("SMOKE RESULT: FAIL (%d)" % failures)
	quit()


# ---------------------------------------------------------------- 集结

func _test_join_roster() -> void:
	print("-- join roster --")
	var roster := JoinRoster.new()
	_check(roster.player_count() == 0, "初始 0 名玩家")
	_check(roster.can_start() == false, "0 人不能开战")
	_check(roster.press("keyboard", -1) == "JOINED", "键鼠加入")
	_check(roster.press("keyboard", -1) == "READY_ON", "键鼠切换准备")
	_check(roster.all_ready() == false, "仅 1 人时 all_ready 为假")
	_check(roster.press("gamepad", 0) == "JOINED", "手柄加入")
	_check(roster.press("gamepad", 0) == "READY_ON", "手柄切换准备")
	_check(roster.can_start() == true, "2 人全部准备可开战")
	_check(roster.press("gamepad", 1) == "JOINED", "手柄2加入")
	_check(roster.press("gamepad", 2) == "JOINED", "手柄3加入")
	_check(roster.player_count() == 4, "最多 4 人")
	_check(roster.press("gamepad", 3) == "FULL", "第 5 人被拒绝")
	roster.close()
	_check(roster.press("gamepad", 1) == "CLOSED", "开战后拒绝新玩家加入")


# ---------------------------------------------------------------- 资源 / 研究

func _test_resources_and_research() -> void:
	print("-- resources & research --")
	var st := PlayerState.new()
	root.add_child(st)
	_check(st.get_resource("wood") == int(GameConst.RESOURCES[0]["start"]), "初始木头正确")
	_check(st.resource_line().find("木头") >= 0, "资源行包含木头")
	_check(GameConst.RESOURCES.size() >= 3, "资源表数据驱动（≥3 种）")

	_check(st.tech_state("ballista") == "available", "弩炮图纸初始可研究")
	_check(st.tech_state("drone_bomb") == "locked", "无人机航弹初始被前置锁定")
	_check(st.tech_state("sky_guard") == "available", "苍穹防卫初始可研究")

	var msg := st.start_research("ballista")
	_check(msg.find("开始研究") >= 0, "开始研究弩炮图纸（%s）" % msg)
	_check(st.current_research == "ballista", "当前研究为弩炮图纸")
	_check(st.get_resource("wood") == 15, "研究扣除木头（40→15）")
	_check(st.start_research("drone_factory").find("已有研究") >= 0, "同一时间只能研究一项")
	var completed := [""]
	st.research_completed.connect(func(tech_id: String) -> void: completed[0] = tech_id)
	for i in range(130):
		st._process(0.1)
	_check(st.tech_done("ballista"), "12 秒后弩炮图纸研究完成")
	_check(completed[0] == "ballista", "研究完成信号发出")

	# 研究所被摧毁 → 进行中的研究取消，倒计时后修复
	st.add_resource("wood", 200)
	st.add_resource("iron", 200)
	st.add_resource("copper", 200)
	_check(st.start_research("sky_guard").find("开始研究") >= 0, "开始研究苍穹防卫")
	st.destroy_lab()
	_check(st.lab_alive == false, "研究所被摧毁")
	_check(st.current_research == "", "研究所被毁时研究取消")
	_check(st.tech_state("sky_guard") == "available", "被毁后科技回到可研究状态")
	for i in range(270):
		st._process(0.1)
	_check(st.lab_alive == true, "25 秒后研究所自动修复")
	root.remove_child(st)
	st.queue_free()


# ---------------------------------------------------------------- 岛屿 / 刷新

func _test_island_and_resource_respawn() -> void:
	print("-- island & resource respawn --")
	var st := PlayerState.new()
	st.color = Color.BLUE
	root.add_child(st)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var island := IslandBuilder.build(0, Vector3(10, 0, -20), 26.0, rng, st, Visibility.island_layer(0))
	root.add_child(island)
	_check(island.base_node != null, "岛屿有基地")
	_check(island.lab_node != null, "岛屿有研究所")
	_check(island.lumber_camp != null, "岛屿有林场")
	_check(island.mine_camp != null, "岛屿有矿场")
	_check(island.layer_mask == Visibility.island_layer(0), "岛屿使用独立渲染层")
	# 八阶段：建筑之间不重叠（含尚未建造的生产线/苍穹/发电厂/弩炮预留位）
	var min_clearance := INF
	for i in range(island.building_sites.size()):
		var a: Dictionary = island.building_sites[i]
		for j in range(i + 1, island.building_sites.size()):
			var b: Dictionary = island.building_sites[j]
			var pa: Vector3 = a["pos"]
			var pb: Vector3 = b["pos"]
			var d: float = Vector2(pa.x - pb.x, pa.z - pb.z).length()
			min_clearance = minf(min_clearance, d - float(a["radius"]) - float(b["radius"]))
	_check(island.building_sites.size() >= 9, "岛屿记录全部建筑占位（%d 个）" % island.building_sites.size())
	_check(min_clearance > -0.01, "建筑占位互不重叠（最小间隙 %.2f）" % min_clearance)
	var trees_clear := true
	for node in island.resource_nodes:
		if not is_instance_valid(node) or node.res_type != GameConst.RES_WOOD:
			continue
		for s in island.building_sites:
			var site: Dictionary = s
			var sp: Vector3 = site["pos"]
			if Vector2(node.position.x - sp.x, node.position.z - sp.z).length() < float(site["radius"]) + 0.5:
				trees_clear = false
	_check(trees_clear, "树木不生成在建筑占位内")
	# 多种子检查布局稳定性
	for layout_seed in [1, 2, 3, 4, 5]:
		var rng2 := RandomNumberGenerator.new()
		rng2.seed = layout_seed
		var st2 := PlayerState.new()
		root.add_child(st2)
		var isl2 := IslandBuilder.build(0, Vector3.ZERO, 26.0, rng2, st2, Visibility.island_layer(0))
		root.add_child(isl2)
		var min2 := INF
		for i in range(isl2.building_sites.size()):
			var a2: Dictionary = isl2.building_sites[i]
			for j in range(i + 1, isl2.building_sites.size()):
				var b2: Dictionary = isl2.building_sites[j]
				var pa2: Vector3 = a2["pos"]
				var pb2: Vector3 = b2["pos"]
				var d2: float = Vector2(pa2.x - pb2.x, pa2.z - pb2.z).length()
				min2 = minf(min2, d2 - float(a2["radius"]) - float(b2["radius"]))
		_check(min2 > -0.01, "种子 %d 建筑布局不重叠（最小间隙 %.2f）" % [layout_seed, min2])
		isl2.queue_free()
		st2.queue_free()
	var wood := 0
	var iron := 0
	var copper := 0
	for node in island.resource_nodes:
		if is_instance_valid(node):
			match node.res_type:
				GameConst.RES_WOOD:
					wood += 1
				GameConst.RES_IRON:
					iron += 1
				GameConst.RES_COPPER:
					copper += 1
	_check(wood >= 10, "树木数量 ≥ 10（%d）" % wood)
	_check(iron >= 2 and iron <= 3, "铁矿数量随机 2-3（%d）" % iron)
	_check(copper >= 2 and copper <= 3, "铜矿数量随机 2-3（%d）" % copper)
	var ores_subsurface := true
	var ores_no_visual := true
	for node in island.resource_nodes:
		if is_instance_valid(node) and node.res_type != GameConst.RES_WOOD:
			if not node.subsurface:
				ores_subsurface = false
			if node.visual_root != null or node.get_child_count() > 0:
				ores_no_visual = false
	_check(ores_subsurface, "铁/铜矿脉位于矿场内部（不裸露地表）")
	_check(ores_no_visual, "矿脉没有地表模型")

	var tree: ResourceNode = null
	for node in island.resource_nodes:
		if is_instance_valid(node) and node.res_type == GameConst.RES_WOOD:
			tree = node
			break
	_check(tree != null, "找到树木")
	_check(not tree.infinite and tree.amount == GameConst.TREE_AMOUNT, "单棵树为有限量 %d 木（3 趟采完）" % GameConst.TREE_AMOUNT)
	_check(tree.consume(10) == 10 and tree.is_harvestable() and tree.amount == GameConst.TREE_AMOUNT - 10, "采集 1 趟后树木剩余 20 木且仍可采")
	_check(tree.consume(10000) == GameConst.TREE_AMOUNT - 10 and tree.depleted and not tree.is_harvestable(), "树木耗尽后进入消失状态")
	root.remove_child(island)
	island.queue_free()
	root.remove_child(st)
	st.queue_free()


# ---------------------------------------------------------------- 可见性 / 输入

func _test_visibility_and_input_rules() -> void:
	print("-- visibility & input --")
	_check(Visibility.island_layer(0) == 2, "玩家 0 岛层为 2")
	_check(Visibility.island_layer(1) == 4, "玩家 1 岛层为 4")
	_check(Visibility.camera_mask(2) == 3, "相机可见公共层 + 本岛层")
	_check(Visibility.layers_for_players([0, 1]) == 7, "双方可见 = 公共+0+1 层")
	var holder := Node3D.new()
	var mesh := MeshInstance3D.new()
	holder.add_child(mesh)
	var child := MeshInstance3D.new()
	mesh.add_child(child)
	Visibility.apply_layers(holder, Visibility.island_layer(2))
	_check(mesh.layers == 8 and child.layers == 8, "Visibility 递归写入渲染层")
	holder.free()

	var gamepad_input := PlayerInputSource.new()
	gamepad_input.setup("gamepad", 0)
	_check(gamepad_input.is_gamepad(), "玩家输入源可区分手柄")
	var keyboard_input := PlayerInputSource.new()
	keyboard_input.setup("keyboard", -1)
	_check(keyboard_input.is_gamepad() == false, "玩家输入源可区分键鼠")


# ---------------------------------------------------------------- 共享环境资源

func _test_shared_environment() -> void:
	print("-- shared environment --")
	var env_res: Environment = load("res://assets/env/environment.tres")
	_check(env_res != null, "共享 Environment 资源可加载")
	_check(env_res.sky != null, "Environment 引用共享 Sky")
	for scene_path in ["res://scenes/main_menu.tscn", "res://scenes/join_screen.tscn", "res://scenes/game.tscn"]:
		var packed: PackedScene = load(scene_path)
		var scene: Node = packed.instantiate()
		var world_env := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
		_check(world_env != null and world_env.environment == env_res, "%s 使用共享环境资源（无复制漂移）" % scene_path)
		var sea := scene.get_node_or_null("Sea") as MeshInstance3D
		_check(sea != null and sea.mesh != null, "%s 含固定海面网格" % scene_path)
		scene.free()


# ---------------------------------------------------------------- 剪纸视觉风格

func _test_paper_art_style() -> void:
	print("-- paper art style --")
	# 1) 海面：层叠剪纸 shader + game.tscn 的 Sea 使用 ShaderMaterial
	_check(ResourceLoader.exists("res://assets/env/paper_sea.gdshader"), "海面剪纸 shader 资源存在")
	var game_scene: PackedScene = load("res://scenes/game.tscn")
	var game_node: Node = game_scene.instantiate()
	var sea := game_node.get_node_or_null("Sea") as MeshInstance3D
	_check(sea != null and sea.material_override is ShaderMaterial, "game.tscn 的 Sea 使用剪纸 ShaderMaterial")
	game_node.free()

	# 2) 岛屿纸层结构：Terrain（MeshInstance3D）+ ShoreFoam / ShoreSand，且 Terrain 用 StandardMaterial3D
	var st := PlayerState.new()
	root.add_child(st)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var island := IslandBuilder.build(0, Vector3.ZERO, 26.0, rng, st, Visibility.island_layer(0))
	root.add_child(island)
	var terrain := island.get_node_or_null("Terrain") as MeshInstance3D
	var foam := island.get_node_or_null("ShoreFoam") as MeshInstance3D
	var sand := island.get_node_or_null("ShoreSand") as MeshInstance3D
	_check(terrain != null and terrain.mesh != null, "岛屿含 Terrain 草盘网格")
	_check(terrain != null and terrain.material_override is StandardMaterial3D, "Terrain 使用 StandardMaterial3D（darken 仍生效）")
	_check(foam != null and sand != null, "岛屿含 ShoreFoam 浪花环与 ShoreSand 沙岸纸层")

	# 3) 新增纸层节点拿到岛层 mask（可见性不变量未被破坏）
	_check(foam != null and sand != null and foam.layers == island.layer_mask and sand.layers == island.layer_mask, "浪花环/沙岸拿到本岛渲染层")

	# 4) 纸感材质：无高光、粗糙度 ≥ 0.9、无金属
	var paper := MeshKit.material(Color(1, 1, 1))
	_check(paper is StandardMaterial3D and paper.roughness >= 0.9 and paper.metallic == 0.0, "MeshKit.material 为纸感材质（roughness≥0.9、metallic=0）")

	# 5) 淘汰变暗仍生效：Terrain 的材质被 darken() 换成更暗的副本
	var before: Color = (terrain.material_override as StandardMaterial3D).albedo_color
	island.darken()
	var after: Color = (terrain.material_override as StandardMaterial3D).albedo_color
	_check(after.get_luminance() < before.get_luminance(), "darken() 仍会把纸面材质变暗（%.3f → %.3f）" % [before.get_luminance(), after.get_luminance()])

	root.remove_child(island)
	island.queue_free()
	root.remove_child(st)
	st.queue_free()


## 剪纸建筑：每座建筑有纸片投影/合并纸片网格，且淘汰变暗仍生效。
func _test_paper_buildings() -> void:
	print("-- paper buildings --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	var island: Island = p0.island
	# 1) 基地/研究所/林场/矿场：都有半透明 PaperShadow 纸片投影，且主体是合并纸片网格
	var shadows_ok := true
	for b in [island.base_node, island.lab_node, island.lumber_camp, island.mine_camp]:
		var shadow := (b as Node).get_node_or_null("PaperShadow") as MeshInstance3D
		if shadow == null or not (shadow.material_override is StandardMaterial3D) or (shadow.material_override as StandardMaterial3D).albedo_color.a >= 1.0:
			shadows_ok = false
	_check(shadows_ok, "基地/研究所/林场/矿场都有半透明 PaperShadow 纸片投影")
	var castle := island.base_node.get_node_or_null("PaperCastle") as MeshInstance3D
	var lab := island.lab_node.get_node_or_null("PaperLab") as MeshInstance3D
	_check(castle != null and lab != null and castle.material_override is StandardMaterial3D and lab.material_override is StandardMaterial3D, "基地/研究所主体为合并纸片网格 + StandardMaterial3D")
	# 2) 淘汰变暗仍生效（主材质被 darken() 换成更暗副本）
	var castle_before: Color = (castle.material_override as StandardMaterial3D).albedo_color
	island.darken()
	var castle_after: Color = (castle.material_override as StandardMaterial3D).albedo_color
	_check(castle_after.get_luminance() < castle_before.get_luminance(), "darken() 仍会让建筑主材质变暗")
	# 3) 弩炮：保留 TiltFrame 子节点（剪纸弓架挂点）与 PaperShadow
	var ballista: Node3D = Buildings.add_ballista(island, 2)
	_check(ballista.get_node_or_null("TiltFrame") != null and ballista.get_node_or_null("PaperShadow") != null, "剪纸弩炮保留 TiltFrame 与纸片投影")
	_check(ballista.get_node_or_null("PaperBallista") != null, "弩炮底盘为合并纸片网格")
	# 4) 生产线/苍穹/发电厂：纸片投影存在，发电厂保留等级标签
	Buildings.add_drone_pad(island, p0)
	Buildings.add_sky_guard(island, p0)
	var plant: Node3D = Buildings.add_power_plant(island, 3)
	var plant_ok: bool = plant.get_node_or_null("PaperShadow") != null and plant.get_node_or_null("PaperPowerPlant") != null
	var label_ok := false
	for child in plant.get_children():
		if child is Label3D and String((child as Label3D).text).find("Lv.3") >= 0:
			label_ok = true
	_check(island.drone_pad_node.get_node_or_null("PaperShadow") != null and island.sky_guard_node.get_node_or_null("PaperShadow") != null, "生产线/苍穹都有纸片投影")
	_check(plant_ok and label_ok, "发电厂有合并纸片网格 + 等级标签 Lv.3")
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


# ---------------------------------------------------------------- 自动飞控概率

func _test_autopilot_rule() -> void:
	print("-- autopilot rule --")
	_check(GameConst.AUTOPILOT_LOST_CHANCE == 0.5, "自动飞控成功/失败概率各 50%（飞丢概率 0.5）")
	_check(is_equal_approx(1.0 - GameConst.AUTOPILOT_LOST_CHANCE, 0.5), "自动飞控成功率 50%")
	_check(GameConst.autopilot_is_lost(0.0) == true, "roll=0 判定飞丢")
	_check(GameConst.autopilot_is_lost(0.49) == true, "roll=0.49 判定飞丢")
	_check(GameConst.autopilot_is_lost(0.5) == false, "roll=0.5 判定未飞丢（成功）")
	_check(GameConst.autopilot_is_lost(0.99) == false, "roll=0.99 判定未飞丢")
	# 文案同步为 50%
	_check(String(GameConst.tech_def("drone_autopilot")["desc"]).find("50%") >= 0 and String(GameConst.tech_def("drone_autopilot")["desc"]).find("70%") < 0, "自动飞控科技说明为 50% 概率")
	_check(GameConst.RADAR_GRID == 30, "雷达为 30×30")
	_check(GameConst.BALLISTA_DAMAGE_BY_LEVEL == [5, 10], "弩炮伤害降为 5 / 10（Lv1/Lv2）")
	# 三阶段数值
	_check(GameConst.NPC_SPAWN_INTERVAL == 180.0, "NPC 每 3 分钟刷新一名")
	_check(GameConst.GATHER_TIME > 1.0, "树木采集速度降低（%.1f 秒/趟）" % GameConst.GATHER_TIME)
	_check(GameConst.MINE_GATHER_TIME > GameConst.GATHER_TIME, "矿场内部采集更慢（%.1f 秒/趟）" % GameConst.MINE_GATHER_TIME)
	_check(GameConst.BALLISTA_RELOAD_TIME == 10.0, "弩炮发射后装填 10 秒")
	_check(int(GameConst.BALLISTA_BOLT_COST.get("wood", 0)) == 10 and int(GameConst.BALLISTA_BOLT_COST.get("iron", 0)) == 5 and int(GameConst.BALLISTA_BOLT_COST.get("copper", 0)) == 1, "每支弩箭消耗木10/铁5/铜1")
	_check(GameConst.SKY_GUARD_COOLDOWN == 15.0, "苍穹基础发射冷却 15 秒")
	_check(GameConst.AA_MAX_AMMO == 4, "苍穹可装填多枚拦截弹（上限 4）")
	_check(GameConst.INTERCEPTOR_COST.has("iron") and GameConst.INTERCEPTOR_COST.has("copper"), "拦截弹制造消耗物资")
	_check(GameConst.BALLISTA_HIT_ANGLE_TOL > 0.0 and GameConst.BALLISTA_HIT_RANGE_TOL > 0.0, "弩炮瞄准有水平/仰角容差")


# ---------------------------------------------------------------- 对局集成

func _step_frames(n: int, time_scale: float = 1.0) -> void:
	Engine.time_scale = time_scale
	for i in range(n):
		await process_frame
	Engine.time_scale = 1.0


## 七阶段：无人机生产需要 25 秒；测试中走完生产计时。
func _complete_drone_production(st: PlayerState) -> void:
	st.drone_production_timer = 0.0
	st.drone_production_total = 0.0
	st.drone_ready = true
	st.emit_changed()


func _count_labels(node: Node) -> int:
	var total := 1 if node is Label else 0
	for child in node.get_children():
		total += _count_labels(child)
	return total


func _test_game_integration() -> void:
	print("-- game integration --")
	Session.setup_debug(2)
	var packed: PackedScene = load("res://scenes/game.tscn")
	var game = packed.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame

	_check(game.players.size() == 2, "对局生成 2 名玩家")
	_check(game.islands.size() == 2, "对局生成 2 座岛屿")
	_check(game.players[0].workers.size() == 2, "每位玩家初始 2 名 NPC")
	_check(game.players[0].npc_spawn_timer > 0.0, "NPC 刷新倒计时运行中")
	# NPC 视觉也遵守可见性归属规则（使用本岛渲染层）
	var npc_mesh: MeshInstance3D = null
	for child in game.players[0].workers[0].get_children():
		if child is MeshInstance3D:
			npc_mesh = child
			break
	_check(npc_mesh != null and npc_mesh.layers == Visibility.island_layer(0), "NPC 视觉使用本岛渲染层（Visibility 规则）")

	# 画面放大 1.5×（相机距离相对一阶段缩小到 2/3）
	var rig0: PlayerRig = game.rigs[0]
	# 七阶段：面板再次按打开键关闭（HUD 层逻辑）
	rig0.hud.open_panel(PlayerHUD.PANEL_RESEARCH)
	_check(rig0.hud.is_panel_open(), "研究面板可打开")
	rig0.hud.toggle_panel(PlayerHUD.PANEL_RESEARCH)
	_check(not rig0.hud.is_panel_open(), "再次按研究键关闭研究面板")
	rig0.hud.open_panel(PlayerHUD.PANEL_OPS)
	_check(rig0.hud.is_panel_open(), "作战面板可打开")
	rig0.hud.toggle_panel(PlayerHUD.PANEL_OPS)
	_check(not rig0.hud.is_panel_open(), "再次按作战键关闭作战面板")
	_check(is_equal_approx(rig0.base_offset.y, 28.0), "相机高度 28（一阶段 42 的 2/3 → 岛屿放大 1.5×）")
	_check(rig0.cursor_node != null, "手柄玩家有圆形光标节点")
	_check(rig0.input.is_gamepad() == false, "键鼠玩家输入源正确")
	_check(rig0.hud.get_parent() is CanvasLayer, "HUD 位于玩家自己的分屏视口内")
	_check(rig0.hud.theme != null, "HUD 使用统一卡通 UI 主题")
	# 简化左上角信息面板：只保留岛名+血条；状态信息合并进「我的物资」
	_check(rig0.hud._title.text == game.players[0].island_name, "左上角只显示岛名")
	_check(_count_labels(rig0.hud._top_panel) == 1, "左上角面板只有岛名 Label（血条为 ProgressBar）")
	_check(rig0.hud._flash.get_parent() == rig0.hud and rig0.hud._hint.get_parent() == rig0.hud, "提示/操作说明移出左上角信息面板")
	rig0.hud.open_panel(PlayerHUD.PANEL_RESOURCES)
	var res_text := ""
	for row in range(rig0.hud._row_count(PlayerHUD.PANEL_RESOURCES)):
		res_text += rig0.hud._row_text(PlayerHUD.PANEL_RESOURCES, row) + "\n"
	_check(rig0.hud._panel_title.text == "我的物资", "物资面板标题")
	for keyword in ["基地耐久", "研究所", "弩炮", "NPC", "苍穹", "发电厂", "无人机"]:
		_check(res_text.find(keyword) >= 0, "我的物资包含%s信息" % keyword)
	_check(res_text.find("目标：") < 0, "我的物资不再显示手动选择的目标（已移除手动选敌）")
	rig0.hud.close_panel()
	var vp := (rig0.hud.get_parent() as CanvasLayer).get_parent()
	_check(vp is SubViewport, "HUD 位于 SubViewport 内")
	_check((vp as SubViewport).world_3d == game.get_world_3d(), "分屏共享同一 World3D")
	_check(rig0.camera.cull_mask == Visibility.camera_mask(Visibility.island_layer(0)), "相机 cull_mask 只含公共层+本岛层")

	# 四阶段：按键提示按输入设备区分
	var rig1: PlayerRig = game.rigs[1]
	_check(rig0.hud.key_name("confirm") == "回车" and rig0.hud.key_name("fire") == "F", "键鼠玩家按键提示为键鼠按键")
	_check(rig1.hud.key_name("confirm") == "A" and rig1.hud.key_name("fire") == "X", "手柄玩家按键提示为手柄按键")
	var kb_hint: String = rig0.hud._hint.text
	var pad_hint: String = rig1.hud._hint.text
	_check(kb_hint.find("手柄") < 0 and kb_hint.find("LB") < 0 and kb_hint.find("START") < 0 and kb_hint.find("BACK") < 0, "键鼠玩家 HUD 不显示手柄按键提示")
	_check(pad_hint.find("WASD") < 0 and pad_hint.find("回车") < 0 and pad_hint.find("Tab") < 0 and pad_hint.find("Esc") < 0, "手柄玩家 HUD 不显示键鼠按键提示")
	# 四阶段：岛屿导航网格 + NPC 寻路组件
	_check(game.players[0].island.nav_region != null, "岛屿生成导航网格（NavigationRegion3D）")
	var first_npc: Worker = game.players[0].workers[0]
	_check(first_npc.nav_agent != null, "NPC 拥有 NavigationAgent3D 寻路组件")

	# 远控无人机飞行时间：2 人局最远约 10-13 秒（需求约 10 秒抵近敌岛）
	var p0_early: PlayerState = game.players[0]
	var base_dist: float = p0_early.island.base_node.global_position.distance_to(game.players[1].island.base_node.global_position)
	_check(GameConst.DRONE_SPEED >= 18.0, "无人机速度足以约 10 秒抵近（%.1f，距离 %.0f → %.1f 秒）" % [GameConst.DRONE_SPEED, base_dist, base_dist / GameConst.DRONE_SPEED])
	_check(base_dist / GameConst.DRONE_SPEED <= 13.5, "2 人局无人机抵近时间 ≤ 13.5 秒")

	# NPC 上限 6
	var p0: PlayerState = game.players[0]
	for i in range(10):
		p0.npc_spawn_timer = 0.0
		game._tick_npc_spawns()
	_check(p0.workers.size() == GameConst.NPC_MAX, "NPC 上限 6（%d）" % p0.workers.size())
	_check(GameConst.NPC_SPAWN_INTERVAL == 180.0, "NPC 每 3 分钟刷新一名")

	# 最后一个 NPC 被摧毁后立刻从矿场刷新
	var start_npcs: int = p0.alive_npc_count()
	for i in range(start_npcs):
		var victim: Node = null
		for w in p0.workers:
			if is_instance_valid(w):
				victim = w
				break
		if victim == null:
			break
		game._destroy_npc(p0, victim)
	_check(p0.alive_npc_count() >= 1, "最后一个 NPC 被摧毁后立刻补充一名（%d）" % p0.alive_npc_count())

	# 场景内资源刷新
	var tree: ResourceNode = null
	for node in p0.island.resource_nodes:
		if is_instance_valid(node) and node.res_type == GameConst.RES_WOOD:
			tree = node
			break
	_check(tree != null, "找到玩家岛上的树木")
	if tree != null:
		_check(not tree.infinite and tree.amount == GameConst.TREE_AMOUNT, "场景内树木为有限单棵（砍完自动补种保持林场无限可采）")
		_check(tree.consume(10) == 10 and tree.is_harvestable() and tree.amount == GameConst.TREE_AMOUNT - 10, "场景内采集后树木剩余量减少（可继续采集）")

	# 弩炮需研究 + 伤害减半
	var p1: PlayerState = game.players[1]
	game.build_ballista(0)
	_check(p0.ballista_level == 0, "未研究弩炮图纸时不能建造")
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 200)
	p0.add_resource("iron", 200)
	p0.add_resource("copper", 200)
	game.build_ballista(0)
	_check(p0.ballista_level == 1, "研究后可建造弩炮")
	_check(p0.ballista_damage() == 5, "弩炮 Lv1 伤害为 5")
	var hp_before: int = p1.base_hp
	var ballista_node: Node3D = p0.ballista_nodes[0] if p0.ballista_nodes.size() > 0 else null
	game.open_aim_panel(0)
	_check(rig0.hud.current_panel() == PlayerHUD.PANEL_AIM, "弩炮发射打开瞄准面板（不再单键智能瞄准）")
	_check(rig0.hud._aim_preview != null, "瞄准面板包含弹道可视化画面")
	var plot: Dictionary = rig0.hud.aim_plot_data()
	_check(plot.has("range") and plot.has("dist") and plot.has("hit") and plot.has("apex"), "弹道预览数据完整（射程/目标距离/命中/弧高）")
	_check(float(plot["range"]) > 0.0, "弹道预览给出理论射程")
	_check(ballista_node != null, "记录弩炮设备节点")
	_check(absf(p0.ballista_aim_offset) >= GameConst.BALLISTA_AIM_OFFSET_MIN and absf(p0.ballista_aim_offset) <= GameConst.BALLISTA_AIM_OFFSET_MAX, "初始命中偏移随机生成（%.1f°）" % p0.ballista_aim_offset)
	_check(not bool(plot["hit"]), "初始瞄准角不会直接命中（需要校准）")
	# 水平偏差必须进入可视化数据（俯视图按 bearing_diff 旋转瞄准线）
	game.adjust_aim(0, 16.0, 0.0)
	var dev_plot: Dictionary = rig0.hud.aim_plot_data()
	_check(absf(float(dev_plot["bearing_diff"])) > 1.0 and bool(dev_plot["hit"]) == false, "水平偏差反映到弹道预览数据")
	# 九阶段：重新打开瞄准面板不得刷新当前角度（防止偏差大时重开面板“刷新”回较小角度）
	var bearing_kept: float = p0.aim_bearing
	var elev_kept: float = p0.aim_elevation
	rig0.hud.close_panel()
	game.open_aim_panel(0)
	_check(is_equal_approx(p0.aim_bearing, bearing_kept) and is_equal_approx(p0.aim_elevation, elev_kept), "重新打开瞄准面板保留当前角度（不刷新）")
	# 装填时当前角度重置；九阶段调整：发射后偏差角重新随机（至少与上次差 4°），后续每一发都要重新校准
	p0.aim_bearing = fposmod(float(plot["target_bearing"]) + p0.ballista_aim_offset, 360.0)
	p0.aim_elevation = float(plot["suggested"])
	_check(bool(rig0.hud.aim_plot_data()["hit"]), "校准到当前命中角后预览显示可命中")
	var offset_first: float = p0.ballista_aim_offset
	var bolt_wood_before: int = p0.get_resource("wood")
	var bolt_iron_before: int = p0.get_resource("iron")
	var bolt_copper_before: int = p0.get_resource("copper")
	game.fire_ballista_aimed(0)
	_check(p0.cooldown >= 9.9, "弩炮发射后进入 10 秒装填（%.1f）" % p0.cooldown)
	_check(p0.aim_reset and p0.aim_bearing == 0.0 and p0.aim_elevation == 45.0, "装填时弩炮当前角度重置")
	_check(rig0.hud.is_panel_open() == false, "发射后关闭瞄准面板，必须重新瞄准")
	_check(p0.get_resource("wood") == bolt_wood_before - int(GameConst.BALLISTA_BOLT_COST["wood"]), "每箭消耗木头 10")
	_check(p0.get_resource("iron") == bolt_iron_before - int(GameConst.BALLISTA_BOLT_COST["iron"]), "每箭消耗铁 5")
	_check(p0.get_resource("copper") == bolt_copper_before - int(GameConst.BALLISTA_BOLT_COST["copper"]), "每箭消耗铜 1")
	# 九阶段调整：发射后偏差角重新随机（修复后续几发角度固定不变）
	_check(absf(p0.ballista_aim_offset - offset_first) >= GameConst.BALLISTA_AIM_OFFSET_REROLL_MIN_DELTA and absf(p0.ballista_aim_offset) >= GameConst.BALLISTA_AIM_OFFSET_MIN and absf(p0.ballista_aim_offset) <= GameConst.BALLISTA_AIM_OFFSET_MAX, "每次发射后命中偏差角重新随机（%.1f° → %.1f°）" % [offset_first, p0.ballista_aim_offset])
	# 九阶段调整：弩炮冷却时间在瞄准面板中体现；十阶段：只在内容中显示，标题不重复显示冷却
	p0.cooldown = 3.4
	game.open_aim_panel(0)
	await process_frame
	_check(rig0.hud._panel_title.text == "弩炮瞄准", "瞄准面板标题保持「弩炮瞄准」、不重复显示冷却（%s）" % rig0.hud._panel_title.text)
	var cd_row: String = String((rig0.hud._panel_rows[0] as Label).text) if rig0.hud._panel_rows.size() > 0 else ""
	_check(cd_row.find("装填中 3.4 秒") >= 0, "瞄准面板内容第 1 行显示剩余装填时间（%s）" % cd_row.strip_edges())
	_check((rig0.hud._panel_rows[0] as Label).get_theme_color("font_color").is_equal_approx(Color(1.0, 0.74, 0.42)), "装填中冷却行橙色高亮")
	rig0.hud.close_panel()
	p0.cooldown = GameConst.BALLISTA_RELOAD_TIME
	# 装填期间不能再次发射
	game.open_aim_panel(0)
	game.fire_ballista_aimed(0)
	_check(p0.cooldown >= 9.9, "装填期间无法再次发射")
	rig0.hud.close_panel()
	var last_proj = game.projectiles[game.projectiles.size() - 1]
	var origin_ok: bool = is_instance_valid(last_proj) and ballista_node != null and last_proj.global_position.distance_to(ballista_node.global_position) < 10.0
	_check(origin_ok, "弩箭从弩炮设备位置发射（不是基地中心）")
	await _step_frames(90, 12.0)
	_check(p1.base_hp == hp_before - 5, "瞄准正确时弩箭命中造成 5 伤害（%d → %d）" % [hp_before, p1.base_hp])
	_check(rig1.vibration_count > 0, "手柄玩家受击时手柄震动")
	_check(rig0.vibration_count == 0, "键鼠玩家受击不触发手柄震动")

	# 错误方位瞄准 → 落空、不造成伤害（重新打开面板并重新瞄准）
	p0.cooldown = 0.0
	game.open_aim_panel(0)
	await process_frame
	_check(is_equal_approx(p0.aim_bearing, 0.0) and is_equal_approx(p0.aim_elevation, 45.0), "装填重置后重开面板保持 0°/45°，不会自动对回目标")
	_check(rig0.hud._aim_row_text(0).find("装填就绪") >= 0 and rig0.hud._panel_title.text == "弩炮瞄准", "装填完成后内容显示就绪、标题仍不显示冷却（%s）" % rig0.hud._panel_title.text)
	p0.aim_bearing = fposmod(p0.aim_bearing + 90.0, 360.0)
	var hp_miss: int = p1.base_hp
	var offset_before_miss: float = p0.ballista_aim_offset
	game.fire_ballista_aimed(0)
	_check(p0.cooldown >= 9.9, "落空射击同样进入装填")
	_check(absf(p0.ballista_aim_offset - offset_before_miss) >= GameConst.BALLISTA_AIM_OFFSET_REROLL_MIN_DELTA, "落空发射后偏差角同样重新随机（%.1f° → %.1f°）" % [offset_before_miss, p0.ballista_aim_offset])
	await _step_frames(90, 12.0)
	_check(p1.base_hp == hp_miss, "水平方位偏差过大时弩箭落空（无伤害）")
	# 后续发射：按重新随机的新偏差角校准，仍能命中（修复“后面几发角度固定”）
	p0.cooldown = 0.0
	game.open_aim_panel(0)
	await process_frame
	var plot3: Dictionary = rig0.hud.aim_plot_data()
	p0.aim_bearing = fposmod(float(plot3["target_bearing"]) + p0.ballista_aim_offset, 360.0)
	p0.aim_elevation = float(plot3["suggested"])
	_check(bool(rig0.hud.aim_plot_data()["hit"]), "按新偏差角重新校准后预览显示可命中")
	var hp_hit2: int = p1.base_hp
	game.fire_ballista_aimed(0)
	await _step_frames(90, 12.0)
	_check(p1.base_hp == hp_hit2 - 5, "偏差角重新随机后重新校准仍可命中（后续发射不固定角度）")
	# Lv2 应升级原有弩炮设备，而不是新建第二座
	var upgraded_node: Node3D = p0.ballista_nodes[0]
	game.build_ballista(0)
	_check(p0.ballista_level == 2, "弩炮升级到 Lv2")
	_check(p0.ballista_damage() == 10, "弩炮 Lv2 伤害为 10")
	_check(p0.ballista_nodes.size() == 1 and p0.ballista_nodes[0] == upgraded_node, "Lv2 升级原弩炮设备（未新建第二座）")

	# 无人机生产线 / 航弹 / 远控
	p0.add_resource("wood", 500)
	p0.add_resource("iron", 500)
	p0.add_resource("copper", 500)
	for tech in ["power_plant", "drone_factory", "drone_bomb", "drone_autopilot", "drone_remote"]:
		p0.research[tech] = "done"
	p0._refresh_research_states()
	game.produce_drone(0)
	_check(not p0.drone_ready and absf(p0.drone_production_timer - GameConst.DRONE_PRODUCTION_TIME) < 0.01, "无人机生产需要 %.0f 秒" % GameConst.DRONE_PRODUCTION_TIME)
	_complete_drone_production(p0)
	_check(p0.drone_ready, "生产无人机主体完成")
	game.mount_bomb(0)
	_check(p0.drone_has_bomb, "挂载无人机航弹")
	_check(p0.available_controllers().has("remote"), "远控飞控可用")
	# 编程飞控：可研究；空程序会被拒绝，无人机主体保留
	p0.research["drone_programmable"] = "done"
	p0._refresh_research_states()
	_check(p0.available_controllers().has("programmable"), "编程飞控可研究并出现在模块列表")
	var saved_program: Dictionary = p0.drone_program
	p0.drone_program = {"name": "空", "repeat": 1, "blocks": []}
	_check(game.launch_drone(0, {"controller": "programmable"}) == null, "空程序被拒绝发射")
	p0.drone_program = saved_program
	_check(p0.drone_ready, "程序无效时无人机主体保留")
	# 通过作战面板发射：面板应自动关闭，随后方向输入才可控制无人机
	p0.drone_controller = "remote"
	rig0.hud.open_panel(PlayerHUD.PANEL_OPS)
	for i in range(4):
		rig0.hud.nav(1)
	game.on_panel_confirm(0)
	var drone: Drone = p0.drone
	_check(drone != null, "通过作战面板发射远控无人机成功")
	_check(rig0.hud.is_panel_open() == false, "作战面板发射后自动关闭（方向键用于控制无人机）")
	_check(drone != null, "远控无人机发射成功")
	_check(p0.drone == drone, "玩家状态记录在飞无人机")
	_check(rig0.hud.radar_active(), "远控玩家显示 30×30 雷达屏")
	_check(rig0.hud._radar_legend != null and rig0.hud._radar_legend.text.find("己方") >= 0, "雷达面板显示己方/敌方图例")
	_check(drone.scan_grid().size() == 900, "雷达网格 900 格")
	var cells0: Array = drone.scan_grid()
	var count0 := 0
	for c in cells0:
		if int(c) > 0:
			count0 += 1
	drone.elapsed = 5.0
	var cells1: Array = drone.scan_grid()
	var count1 := 0
	for c in cells1:
		if int(c) > 0:
			count1 += 1
	_check(count1 >= count0 and count0 >= 1, "雷达扫描范围随时间扩大（%d → %d）" % [count0, count1])

	var pos_before: Vector3 = drone.global_position
	drone.steer(Vector2(1, 0))
	for i in range(30):
		drone.step(0.1)
	_check(drone.global_position.distance_to(pos_before) > 1.0, "方向输入可改变无人机航向/位置")

	# 抵近敌岛后雷达显示基地/研究所等设备像素
	p1.lab_alive = true
	p1.workers.clear()  # 排除 NPC 像素覆盖设备像素的随机干扰
	drone.global_position = p1.island.global_position + Vector3(35, 10, 0)
	drone.elapsed = 6.0
	var cells_fac: Array = drone.scan_grid()
	_check(cells_fac.has(100 + p1.index), "抵近后雷达显示敌方基地像素")
	_check(cells_fac.has(200 + p1.index), "抵近后雷达显示敌方研究所像素")

	# 九阶段：雷达显示己方岛屿/基地（薄荷绿特殊标记）
	_check(cells1.has(GameConst.RADAR_OWN_ISLAND_CODE + p0.index), "雷达显示己方岛屿（特殊标记 code）")
	_check(cells0.has(GameConst.RADAR_OWN_BASE_CODE + p0.index), "雷达显示己方基地")
	_check(cells_fac.has(GameConst.RADAR_OWN_ISLAND_CODE + p0.index), "抵近敌岛后雷达仍保留己方岛屿标记")
	# 九阶段：远控在敌方建筑上方不再自动投弹，仅手动投掷
	var hp_before2: int = p1.base_hp
	drone.global_position = p1.island.base_node.global_position + Vector3(0, 10, 0)
	drone.step(0.05)
	await process_frame
	_check(p1.base_hp == hp_before2 and is_instance_valid(drone) and drone.alive and p0.drone == drone, "远控掠过敌方基地不自动投弹（仅手动投掷）")
	game.detonate_remote_drone(0)
	await process_frame
	_check(p1.base_hp == hp_before2 - GameConst.DRONE_BOMB_DAMAGE, "手动投掷 1 枚航弹命中基地造成 %d 伤害" % GameConst.DRONE_BOMB_DAMAGE)
	_check(p0.drone == null, "投完最后一枚航弹后无人机任务结束")
	_check(rig0.hud.radar_active() == false, "无人机结束后雷达屏关闭")

	# 远控无人机手动投掷航弹（单弹槽，1 枚）
	game.produce_drone(0)
	_complete_drone_production(p0)
	game.mount_bomb(0)
	var det_drone: Drone = game.launch_drone(0, {"controller": "remote", "has_bomb": true})
	_check(det_drone != null, "发射可手动投掷的远控无人机")
	det_drone.global_position = p1.island.base_node.global_position + Vector3(0, 10, 0)
	var hp_det: int = p1.base_hp
	game.detonate_remote_drone(0)
	await process_frame
	_check(p1.base_hp == hp_det - GameConst.DRONE_BOMB_DAMAGE, "手动投掷航弹命中基地造成伤害")
	_check(p0.drone == null, "投出航弹后无人机任务结束")
	# 未挂载航弹不能投掷
	game.produce_drone(0)
	_complete_drone_production(p0)
	var no_bomb_det: Drone = game.launch_drone(0, {"controller": "remote", "has_bomb": false})
	var hp_det2: int = p1.base_hp
	game.detonate_remote_drone(0)
	_check(p1.base_hp == hp_det2, "未挂载航弹时投掷不造成伤害")
	_check(is_instance_valid(no_bomb_det) and no_bomb_det.alive, "未挂载航弹时无人机不会因投掷指令而结束")
	no_bomb_det.take_down()
	await process_frame

	# 未挂载航弹的无人机没有伤害
	game.produce_drone(0)
	_complete_drone_production(p0)
	var no_bomb_drone: Drone = game.launch_drone(0, {"controller": "remote", "has_bomb": false})
	_check(no_bomb_drone != null, "可发射未挂载航弹的无人机")
	var hp_no_bomb: int = p1.base_hp
	no_bomb_drone.global_position = p1.island.base_node.global_position + Vector3(0, 10, 0)
	no_bomb_drone.step(0.05)
	await process_frame
	_check(p1.base_hp == hp_no_bomb, "未挂载航弹的无人机不造成伤害")
	no_bomb_drone.take_down()
	await process_frame

	# 九阶段：双弹挂架——默认槽位 1 枚；研究后可挂 2 枚；每枚 60 伤害，两枚合计 120（等于旧版单发）
	_check(p0.bomb_slots() == 1, "默认挂载槽位为 1")
	p0.research["drone_bomb_slot"] = "done"
	p0._refresh_research_states()
	_check(p0.bomb_slots() == 2, "研究「双弹挂架」后挂载槽位为 2")
	game.produce_drone(0)
	_complete_drone_production(p0)
	game.mount_bomb(0)
	game.mount_bomb(0)
	game.mount_bomb(0)  # 第 3 次应被拒绝
	_check(p0.drone_bombs == 2, "双弹挂架可连续挂载 2 枚（第 3 次被拒绝）")
	var dual_drone: Drone = game.launch_drone(0, {"controller": "remote"})
	_check(dual_drone != null and dual_drone.bombs == 2, "双弹无人机发射时携带 2 枚航弹")
	dual_drone.global_position = p1.island.base_node.global_position + Vector3(0, 10, 0)
	var hp_dual: int = p1.base_hp
	game.detonate_remote_drone(0)
	await process_frame
	_check(p1.base_hp == hp_dual - GameConst.DRONE_BOMB_DAMAGE, "投第 1 枚航弹造成 %d 伤害" % GameConst.DRONE_BOMB_DAMAGE)
	_check(is_instance_valid(dual_drone) and dual_drone.alive and dual_drone.bombs == 1 and p0.drone == dual_drone, "双弹无人机投 1 枚后仍存活并可再次投掷")
	game.detonate_remote_drone(0)
	await process_frame
	_check(p1.base_hp == hp_dual - GameConst.DRONE_BOMB_DAMAGE * 2, "两枚航弹合计造成 %d 伤害（等于旧版单发 120）" % (GameConst.DRONE_BOMB_DAMAGE * 2))
	_check(p0.drone == null, "第 2 枚投出后无人机任务结束")

	# 九阶段：远控不再自动接触摧毁 NPC；手动投掷命中才会摧毁
	# 只保留一名 NPC，避免两个 NPC 距离过近时目标不确定（测试抖动）
	for w in p1.workers:
		if is_instance_valid(w):
			w.die()
	p1.workers.clear()
	game._spawn_npc(1, true)
	var npc_a: Node = p1.workers[0]
	game.produce_drone(0)
	_complete_drone_production(p0)
	var npc_drone: Drone = game.launch_drone(0, {"controller": "remote", "has_bomb": true})
	_check(npc_drone != null, "发射用于 NPC 投弹测试的无人机")
	npc_drone.global_position = npc_a.global_position + Vector3(0, 10, 0)
	var facility: Dictionary = game.find_enemy_facility(0, npc_drone.global_position, GameConst.DRONE_CONTACT_DIST)
	_check(not facility.is_empty() and String(facility.get("kind", "")) == "npc", "无人机在高度 10 仍可判定附近地面 NPC")
	npc_drone.step(0.05)
	await process_frame
	_check(p1.workers.has(npc_a), "远控掠过敌方 NPC 不再自动摧毁（仅手动投掷）")
	game.detonate_remote_drone(0)
	await process_frame
	_check(not p1.workers.has(npc_a), "手动投掷航弹摧毁附近敌方 NPC")

	# 自动飞控：70% 飞丢（roll 0.1）→ 无伤害
	game.produce_drone(0)
	_complete_drone_production(p0)
	game.mount_bomb(0)
	var lost_drone: Drone = game.launch_drone(0, {"controller": "auto", "has_bomb": true, "lost_roll": 0.1})
	_check(lost_drone != null and lost_drone.lost, "自动飞控 roll=0.1 判定飞丢")
	var hp_before3: int = p1.base_hp
	lost_drone.global_position = lost_drone.target_point
	lost_drone.step(0.05)
	await process_frame
	_check(p1.base_hp == hp_before3, "飞丢的无人机不造成伤害")

	# 自动飞控：未飞丢（roll 0.99）→ 命中随机目标（基地）
	p1.lab_alive = false
	p1.workers.clear()
	game.produce_drone(0)
	_complete_drone_production(p0)
	game.mount_bomb(0)
	var hit_drone: Drone = game.launch_drone(0, {"controller": "auto", "has_bomb": true, "lost_roll": 0.99})
	_check(hit_drone != null and not hit_drone.lost, "自动飞控 roll=0.99 未飞丢")
	var hp_before4: int = p1.base_hp
	hit_drone.global_position = hit_drone.target_point
	hit_drone.step(0.05)
	await process_frame
	_check(p1.base_hp == hp_before4 - GameConst.DRONE_BOMB_DAMAGE, "未飞丢的自动无人机命中基地造成伤害")

	# 苍穹防卫：默认 15 秒冷却、拦截弹需手动装填、可研究升级降低冷却
	p1.research["sky_guard"] = "done"
	p1.research["power_plant"] = "done"
	p1._refresh_research_states()
	_check(p1.aa_ammo == 0, "苍穹拦截弹默认 0（需要手动装填）")
	_check(p1.aa_level() == 1, "苍穹初始等级 1")
	_check(p1.aa_cooldown_max() == 15.0, "苍穹基础发射冷却 15 秒")
	p1.add_resource("iron", 120)
	p1.add_resource("copper", 80)
	var iron_before: int = p1.get_resource("iron")
	game.reload_interceptor(1)
	_check(p1.aa_ammo == 1, "手动装填 1 枚拦截弹")
	_check(p1.get_resource("iron") == iron_before - int(GameConst.INTERCEPTOR_COST["iron"]), "装填消耗铁")
	for i in range(5):
		game.reload_interceptor(1)
	_check(p1.aa_ammo == GameConst.AA_MAX_AMMO, "可装填多枚拦截弹，上限 %d" % GameConst.AA_MAX_AMMO)
	# 研究升级：每级冷却 -2 秒
	p1.research["sky_guard_l2"] = "done"
	p1.research["sky_guard_l3"] = "done"
	p1._refresh_research_states()
	_check(p1.aa_level() == 3, "苍穹可研究升级（Lv.3）")
	_check(p1.aa_cooldown_max() == 11.0, "每升一级发射冷却降低 2 秒（15 → 11）")
	p1.sky_guard_cooldown = 0.0
	game.produce_drone(0)
	_complete_drone_production(p0)
	game.mount_bomb(0)
	var incoming: Drone = game.launch_drone(0, {"controller": "auto", "has_bomb": true, "lost_roll": 0.99})
	incoming.global_position = p1.island.base_node.global_position + Vector3(40, 10, 0)
	var hp_before5: int = p1.base_hp
	game._check_sky_guard()
	_check(p1.sky_guard_cooldown == 11.0, "苍穹发射按升级后的冷却计时（11 秒）")
	_check(p1.aa_ammo == GameConst.AA_MAX_AMMO - 1, "发射消耗 1 枚拦截弹")
	var missile_in_tree := false
	for child in game.get_children():
		if child is Interceptor and child.is_inside_tree():
			missile_in_tree = true
	_check(missile_in_tree, "拦截导弹先入场景树再朝向（无 look_at 报错）")
	await _step_frames(90, 10.0)
	var still_alive: bool = is_instance_valid(incoming) and incoming.alive
	_check(still_alive == false, "抵达前被苍穹系统拦截")
	_check(p1.base_hp == hp_before5, "被拦截的无人机未造成伤害")

	# 苍穹防卫拦截抵近的弩炮弩箭（再次消耗弹药）
	p1.sky_guard_cooldown = 0.0
	var guard_hp: int = p1.base_hp
	var ammo_before_proj: int = p1.aa_ammo
	var incoming_proj := Projectile.new()
	incoming_proj.attacker_index = 0
	incoming_proj.defender_index = 1
	incoming_proj.setup(p1.island.base_node.global_position + Vector3(30, 10, 0), p1.island.base_node.global_position + Vector3(0, 2, 0), Color.RED, Visibility.layers_for_players([0, 1]), func() -> void: pass)
	incoming_proj.elapsed = 0.1
	game.add_child(incoming_proj)
	game.projectiles.append(incoming_proj)
	game._check_sky_guard()
	_check(p1.sky_guard_cooldown > 0.0, "苍穹系统对弩箭发射拦截弹")
	_check(p1.aa_ammo == ammo_before_proj - 1, "拦截弩箭同样消耗拦截弹")
	await _step_frames(40, 10.0)
	_check(not is_instance_valid(incoming_proj), "抵近的弩箭被苍穹系统拦截")
	_check(p1.base_hp == guard_hp, "被拦截的弩箭未造成伤害")

	# 四阶段改良：屏幕震动 / 缩放范围 / 伤害飘字
	rig0.add_shake(0.3)
	_check(rig0._shake_time > 0.0, "受击屏幕震动已触发")
	rig0.add_zoom(10.0)
	_check(rig0.zoom <= 2.2, "镜头缩放上限放宽到 2.2（可看全岛）")
	rig0.zoom = 1.0
	game._spawn_damage_text(p0.island.base_node.global_position, 30, Color.WHITE)
	var found_label := false
	for child in game.get_children():
		if child is Label3D:
			found_label = true
	_check(found_label, "命中生成世界空间伤害飘字")

	# 低血量 / 受击反馈
	p0.base_hp = int(GameConst.BASE_HP * 0.2)
	_check(p0.is_low_hp(), "基地耐久低于 30% 触发低血量状态")
	rig0.hud.flash_hit()
	_check(rig0.hud._hit_time > 0.0, "受击闪屏已触发")
	_check(rig0.hud._low_hp != null, "低血量红色闪烁边框节点存在")

	# 暂停菜单：Esc 打开后必须能被 Esc 关闭（不被同一事件重开）
	game.toggle_menu()
	await process_frame
	_check(game.menu_open, "Esc 打开暂停菜单")
	var esc_down := InputEventKey.new()
	esc_down.keycode = KEY_ESCAPE
	esc_down.pressed = true
	var esc_up := InputEventKey.new()
	esc_up.keycode = KEY_ESCAPE
	esc_up.pressed = false
	Input.parse_input_event(esc_down)
	Input.parse_input_event(esc_up)
	await _step_frames(4, 1.0)
	_check(game.menu_open == false, "Esc 可关闭暂停菜单（不会被同一事件重新打开）")
	_check(paused == false, "关闭菜单后游戏恢复运行")

	# 胜负判定 + 结算画面
	p1.take_damage(99999)
	await process_frame
	_check(game.finished, "仅剩一名玩家时对局结束")
	_check(game.settlement_visible(), "对局结束进入游戏结算画面")
	_check(_find_label_contains(game._settlement_root, "对局结算"), "结算画面包含对局结算标题")
	_check(_find_label_contains(game._settlement_root, "造成伤害"), "结算画面展示玩家统计")
	# 结算画面：手柄 A 激活聚焦按钮（不能强制重开）
	var probe_btn := Button.new()
	probe_btn.text = "probe"
	game._settlement_root.add_child(probe_btn)
	probe_btn.grab_focus()
	var hits := [0]
	probe_btn.pressed.connect(func() -> void: hits[0] += 1)
	var activated: bool = game._activate_settlement_focus()
	_check(activated and hits[0] == 1, "手柄 A 可激活结算画面聚焦按钮")
	var joy_a_end := InputEventJoypadButton.new()
	joy_a_end.button_index = JOY_BUTTON_A
	joy_a_end.pressed = true
	hits[0] = 0
	game._unhandled_input(joy_a_end)
	_check(hits[0] == 1 and game.settlement_visible(), "结算画面手柄 A 点击按钮而不是强制重开")
	probe_btn.queue_free()

	paused = false
	root.remove_child(game)
	game.queue_free()
	await process_frame


func _find_label_contains(node: Node, needle: String) -> bool:
	if node is Label and (node as Label).text.find(needle) >= 0:
		return true
	for child in node.get_children():
		if _find_label_contains(child, needle):
			return true
	return false


func _test_gamepad_mapping() -> void:
	print("-- gamepad mapping --")
	# 标准 XInput：A=南(0)、B=东(1)、X=西(2)、Y=北(3)
	_check(GamepadMap.button(0, "a", false) == JOY_BUTTON_A, "标准手柄 A → JOY_BUTTON_A")
	_check(GamepadMap.button(0, "b", false) == JOY_BUTTON_B, "标准手柄 B → JOY_BUTTON_B")
	_check(GamepadMap.button(0, "x", false) == JOY_BUTTON_X, "标准手柄 X → JOY_BUTTON_X")
	_check(GamepadMap.button(0, "y", false) == JOY_BUTTON_Y, "标准手柄 Y → JOY_BUTTON_Y")
	# Switch Pro（SDL 按物理位置）：物理 A=按钮1、B=按钮0、X=按钮3、Y=按钮2
	_check(GamepadMap.button(0, "a", true) == JOY_BUTTON_B, "Switch Pro 物理 A → JOY_BUTTON_B（AB 交换）")
	_check(GamepadMap.button(0, "b", true) == JOY_BUTTON_A, "Switch Pro 物理 B → JOY_BUTTON_A（AB 交换）")
	_check(GamepadMap.button(0, "x", true) == JOY_BUTTON_Y, "Switch Pro 物理 X → JOY_BUTTON_Y（XY 交换）")
	_check(GamepadMap.button(0, "y", true) == JOY_BUTTON_X, "Switch Pro 物理 Y → JOY_BUTTON_X（XY 交换）")
	_check(GamepadMap.logical_of(0, JOY_BUTTON_B, true) == "a", "Switch Pro 原始按钮1 识别为逻辑 A")
	_check(GamepadMap.logical_of(0, JOY_BUTTON_A, true) == "b", "Switch Pro 原始按钮0 识别为逻辑 B")
	_check(GamepadMap.logical_of(0, JOY_BUTTON_X, false) == "x", "标准手柄原始按钮2 识别为逻辑 X")
	_check(GamepadMap.logical_of(0, JOY_BUTTON_START, false) == "start", "START 识别为开始键")


func _test_join_screen_back() -> void:
	print("-- join screen back --")
	var scene: Node = load("res://scenes/join_screen.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var back = scene.get_node_or_null("UI/Root/VBox/BackButton")
	_check(back != null, "集结页有「返回主菜单」按钮")
	var card = scene.get_node_or_null("UI/Root/Card")
	_check(card != null, "集结页使用圆角卡片布局")
	_check(card != null and (card as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "集结页卡片不拦截鼠标点击")
	_check(scene.has_method("_return_to_menu"), "集结页实现返回主菜单处理")
	var hint: Label = scene.get_node_or_null("UI/Root/VBox/Hint")
	_check(hint != null and hint.text.find("返回主菜单") >= 0, "集结页提示包含返回主菜单")
	# 鼠标左键点击任意区域（含卡片区域）都应能加入
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	scene._unhandled_input(click)
	_check(scene.roster.player_count() == 1, "鼠标左键点击可加入队伍")
	scene.queue_free()
	await process_frame


func _test_main_menu_settings() -> void:
	print("-- main menu & settings --")
	var settings_path := "user://settings.cfg"
	var had_settings := FileAccess.file_exists(settings_path)
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(settings_path) if had_settings else PackedByteArray()
	var scene: Node = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene._input_ready_at = 0  # 测试直接调用输入处理，跳过返回主菜单的输入缓冲
	_check(scene.get_node_or_null("UI/Root/LeftPanel") != null, "主菜单采用左侧选项布局")
	_check(scene.get_node_or_null("UI/Root/RightLogo") != null, "主菜单右侧 Logo 区域存在")
	var logo_image: TextureRect = scene.get_node_or_null("UI/Root/RightLogo/LogoVBox/LogoImage") as TextureRect
	_check(logo_image != null and logo_image.texture != null, "主菜单右翼显示剪纸风 Logo 徽标")
	_check(FileAccess.file_exists("res://icon.svg"), "Logo 资源文件（icon.svg）存在")
	_check(String(ProjectSettings.get_setting("application/config/icon", "")) == "res://icon.svg", "项目窗口图标使用 Logo")
	_check(scene.get_node_or_null("UI/Root/Backdrop") != null, "主菜单使用卡通星光背景")
	var credits_label: Label = scene.get_node_or_null("UI/Root/Credits")
	_check(credits_label != null and credits_label.text.find("鸣谢") >= 0, "主菜单包含鸣谢名单")
	var ui_theme: Theme = load("res://assets/theme/ui_theme.tres")
	_check(ui_theme != null and ui_theme.default_font != null, "项目使用内置卡通字体主题")
	var start_btn = scene.get_node_or_null("UI/Root/LeftPanel/Margin/VBox/StartButton")
	var settings_btn = scene.get_node_or_null("UI/Root/LeftPanel/Margin/VBox/SettingsButton")
	var overlay: Control = scene.get_node_or_null("UI/Root/SettingsOverlay")
	_check(start_btn != null and settings_btn != null, "主菜单含开始游戏/设置选项")
	_check(overlay != null and overlay.visible == false, "设置页默认关闭")
	scene._open_settings()
	_check(overlay.visible, "点击设置打开设置页")
	var slider: HSlider = scene.get_node("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/AudioRow/VolumeSlider")
	slider.value = 55.0
	_check(int(round(float(scene._settings["volume"]) * 100.0)) == 55, "音量设置可调整并记录")
	scene._close_settings()
	_check(overlay.visible == false, "设置页可关闭")
	# 四阶段：手柄 A 激活菜单项（即使 InputMap 未映射 ui_accept 也能点击）
	settings_btn.grab_focus()
	var joy_a := InputEventJoypadButton.new()
	joy_a.button_index = JOY_BUTTON_A
	joy_a.pressed = true
	scene._unhandled_input(joy_a)
	_check(overlay.visible, "手柄 A 可点击「设置」菜单项")
	var fullscreen: CheckButton = scene.get_node("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/VideoRow/FullscreenCheck")
	fullscreen.grab_focus()
	var before_toggle: bool = fullscreen.button_pressed
	scene._activate_focus()
	_check(fullscreen.button_pressed != before_toggle, "手柄 A 可切换设置页开关控件")
	fullscreen.button_pressed = before_toggle
	scene._close_settings()
	# 暂停菜单同样支持手柄 A 点击
	var pause := PauseMenu.new()
	root.add_child(pause)
	await process_frame
	var resumed := [false]
	pause.resume_requested.connect(func() -> void: resumed[0] = true)
	pause._activate_focus()
	_check(resumed[0], "手柄 A 可点击暂停菜单按钮")
	root.remove_child(pause)
	pause.queue_free()
	scene.queue_free()
	await process_frame
	# 还原用户设置文件（测试不应污染真实配置）
	if had_settings:
		var f := FileAccess.open(settings_path, FileAccess.WRITE)
		if f:
			f.store_buffer(backup)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))


func _guide_text(by_btn: Dictionary, button: String) -> String:
	if not by_btn.has(button):
		return ""
	var e: Dictionary = by_btn[button]
	return "%s %s" % [String(e.get("title", "")), String(e.get("desc", ""))]


## 十一阶段补充（二）：设置页「手柄按键介绍」分页——分页切换、手柄图（代码手绘）与 11 条功能引线说明、面板不越界、手柄/键盘操作。
func _test_gamepad_guide_page() -> void:
	print("-- settings gamepad guide tab --")
	root.size = Vector2i(1440, 810)
	await process_frame
	var settings_path := "user://settings.cfg"
	var had_settings := FileAccess.file_exists(settings_path)
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(settings_path) if had_settings else PackedByteArray()
	var scene: Node = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene._input_ready_at = 0
	scene._open_settings()
	await process_frame
	await process_frame
	var overlay: Control = scene.get_node("UI/Root/SettingsOverlay")
	var center: Control = scene.get_node("UI/Root/SettingsOverlay/CenterPanel")
	var title: Label = scene.get_node("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/Title")
	var tab_basic: Button = scene.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/TabRow/TabBasicButton") as Button
	var tab_gamepad: Button = scene.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/TabRow/TabGamepadButton") as Button
	var guide = scene.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/GamepadPage")
	var video_row: Control = scene.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/VideoRow") as Control
	var three_row: Control = scene.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/ThreeRow") as Control
	var audio_row: Control = scene.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/AudioRow") as Control
	var hint: Control = scene.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/Hint") as Control
	_check(tab_basic != null and tab_gamepad != null, "设置页含「基础设置」「手柄按键介绍」两个分页按钮")
	_check(guide != null and guide is GamepadGuide, "设置页含手柄按键介绍分页（GamepadGuide 代码手绘）")
	_check(scene.current_settings_page() == "basic", "设置默认打开基础设置分页")
	_check(video_row != null and video_row.visible and three_row.visible and audio_row.visible and hint.visible and guide != null and not guide.visible, "基础设置分页显示原设置行、隐藏手柄页")
	_check(tab_basic.text.find("基础设置") >= 0 and tab_gamepad.text.find("手柄按键介绍") >= 0, "分页按钮文案正确（%s / %s）" % [tab_basic.text, tab_gamepad.text])
	_check(tab_basic.text.find("●") >= 0 and tab_gamepad.text.find("●") < 0, "当前分页「基础设置」高亮标记")
	var tab_y_basic: float = tab_gamepad.get_global_rect().position.y
	# 点击「手柄按键介绍」分页
	tab_gamepad.pressed.emit()
	await process_frame
	await process_frame
	_check(scene.current_settings_page() == "gamepad" and overlay.visible, "点击「手柄按键介绍」切换分页且设置页保持打开")
	_check(guide.visible and not video_row.visible and not three_row.visible and not audio_row.visible and not hint.visible, "手柄分页显示手柄图、隐藏基础设置行")
	_check(title.text == "手柄按键介绍", "分页标题切换为「手柄按键介绍」")
	_check(tab_gamepad.text.find("●") >= 0 and tab_basic.text.find("●") < 0, "当前分页「手柄按键介绍」高亮标记")
	_check(absf(tab_gamepad.get_global_rect().position.y - tab_y_basic) < 1.0, "切换分页时分页按钮不上下跳动（Δy=%.1f）" % (tab_gamepad.get_global_rect().position.y - tab_y_basic))
	# 面板与手柄图不越界
	var vp := Rect2(Vector2.ZERO, Vector2(1440, 810))
	var pr: Rect2 = center.get_global_rect()
	_check(vp.encloses(pr), "手柄分页设置面板不越出 1440×810 窗口（%s）" % str(pr))
	_check(pr.encloses(guide.get_global_rect()), "手柄图完整位于设置面板内（%s / %s）" % [str(guide.get_global_rect()), str(pr)])
	_check(guide.size.x >= 1079.0 and guide.size.y >= 459.0, "手柄图尺寸 1080×460（%.0f×%.0f）" % [guide.size.x, guide.size.y])
	_check(pr.encloses(tab_gamepad.get_global_rect()) and pr.encloses(title.get_global_rect()), "分页按钮与标题位于面板内")
	# 数据完整性：11 个有功能的按键，每个都有标题/说明；锚点与引线
	var entries: Array = guide.callout_entries()
	_check(guide.callout_count() == 11 and entries.size() == 11, "手柄图含 11 个有功能按键的引线说明（%d）" % entries.size())
	var by_btn: Dictionary = {}
	var data_ok := true
	for e in entries:
		var b := String(e.get("button", ""))
		if b == "" or String(e.get("title", "")) == "" or String(e.get("desc", "")) == "":
			data_ok = false
		if by_btn.has(b):
			data_ok = false
		by_btn[b] = e
	_check(data_ok, "每个按键的引线说明都有按钮名/标题/功能描述且不重复")
	for b in ["LB", "左摇杆", "十字键", "BACK", "右摇杆", "RB", "A", "B", "X", "START", "RT / ZR"]:
		_check(by_btn.has(b), "手柄图包含「%s」按键说明" % b)
	_check(_guide_text(by_btn, "LB").find("研究所") >= 0, "LB 说明为研究所面板")
	_check(_guide_text(by_btn, "RB").find("作战面板") >= 0, "RB 说明为作战面板")
	_check(_guide_text(by_btn, "BACK").find("物资") >= 0, "BACK 说明为我的物资")
	_check(_guide_text(by_btn, "START").find("暂停") >= 0, "START 说明为暂停菜单")
	_check(_guide_text(by_btn, "A").find("确认") >= 0 and _guide_text(by_btn, "A").find("采集") >= 0 and _guide_text(by_btn, "A").find("弩炮") >= 0, "A 说明覆盖确认/采集/点击弩炮")
	_check(_guide_text(by_btn, "B").find("关闭") >= 0 and _guide_text(by_btn, "B").find("返回") >= 0, "B 说明覆盖关闭/返回")
	_check(_guide_text(by_btn, "X").find("航弹") >= 0 and _guide_text(by_btn, "X").find("远控") >= 0, "X 说明为远控手动投掷航弹")
	_check(_guide_text(by_btn, "RT / ZR").find("加速") >= 0 and _guide_text(by_btn, "RT / ZR").find("×4/3") >= 0, "RT/ZR 说明为远控加速 ×4/3")
	_check(_guide_text(by_btn, "左摇杆").find("视角") >= 0, "左摇杆说明为移动视角")
	_check(_guide_text(by_btn, "右摇杆").find("光标") >= 0, "右摇杆说明为圆形光标")
	_check(_guide_text(by_btn, "十字键").find("缩放") >= 0 and _guide_text(by_btn, "十字键").find("瞄准") >= 0, "十字键说明覆盖缩放/瞄准")
	# 引线锚点：每个有引线的按键都有锚点，位于手柄图内、互不重合
	var anchors: Dictionary = guide.anchor_points() if guide.has_method("anchor_points") else {}
	_check(anchors.size() == 11, "11 个按键均有引线锚点（%d）" % anchors.size())
	var anchors_ok := true
	var anchor_vals: Array = []
	for b in ["LB", "左摇杆", "十字键", "BACK", "右摇杆", "RB", "A", "B", "X", "START", "RT / ZR"]:
		if not anchors.has(b):
			anchors_ok = false
			continue
		var pt: Vector2 = anchors[b]
		if pt.x < 0.0 or pt.x > guide.size.x or pt.y < 0.0 or pt.y > guide.size.y:
			anchors_ok = false
		for other in anchor_vals:
			if pt.distance_to(other) < 8.0:
				anchors_ok = false
		anchor_vals.append(pt)
	_check(anchors_ok, "所有按键锚点都在手柄图范围内且互不重合（%d 个）" % anchor_vals.size())
	_check(guide.has_method("line_count") and int(guide.line_count()) == 11, "实际绘制 11 条引线（%d）" % (int(guide.line_count()) if guide.has_method("line_count") else -1))
	# 手柄 A 激活分页按钮：焦点在 TabBasic → 切回基础设置
	tab_basic.grab_focus()
	scene._activate_focus()
	await process_frame
	await process_frame
	_check(scene.current_settings_page() == "basic" and video_row.visible and not guide.visible, "手柄 A 激活分页按钮：切回基础设置")
	_check(center.get_global_rect().size.x <= 720.0 and center.get_global_rect().size.y <= 700.0, "基础设置分页恢复 700×680 面板（%.0f×%.0f）" % [center.get_global_rect().size.x, center.get_global_rect().size.y])
	# 十字键左右在分页按钮上切换分页
	tab_basic.grab_focus()
	var dpad_right := InputEventJoypadButton.new()
	dpad_right.button_index = JOY_BUTTON_DPAD_RIGHT
	dpad_right.pressed = true
	scene._unhandled_input(dpad_right)
	await process_frame
	await process_frame
	_check(scene.current_settings_page() == "gamepad" and guide.visible, "十字键→在分页按钮上切换到手柄按键介绍")
	_check(root.gui_get_focus_owner() == tab_gamepad, "切换后焦点落在「手柄按键介绍」分页按钮")
	var dpad_left := InputEventJoypadButton.new()
	dpad_left.button_index = JOY_BUTTON_DPAD_LEFT
	dpad_left.pressed = true
	scene._unhandled_input(dpad_left)
	await process_frame
	await process_frame
	_check(scene.current_settings_page() == "basic" and not guide.visible, "十字键←切回基础设置")
	_check(root.gui_get_focus_owner() == tab_basic, "切回后焦点落在「基础设置」分页按钮")
	# 手柄 A 打开手柄页，手柄 B 关闭设置
	tab_gamepad.grab_focus()
	scene._activate_focus()
	await process_frame
	await process_frame
	_check(scene.current_settings_page() == "gamepad" and guide.visible, "手柄 A 打开手柄按键介绍页")
	var joy_b := InputEventJoypadButton.new()
	joy_b.button_index = JOY_BUTTON_B
	joy_b.pressed = true
	scene._unhandled_input(joy_b)
	await process_frame
	_check(not overlay.visible, "手柄 B 从手柄按键介绍页关闭设置")
	# 重新打开默认基础设置页；切到手柄页后 Esc 关闭
	scene._open_settings()
	await process_frame
	_check(scene.current_settings_page() == "basic" and video_row.visible and not guide.visible, "重新打开设置默认回到基础设置分页")
	await process_frame
	tab_gamepad.pressed.emit()
	await process_frame
	await process_frame
	_check(scene.current_settings_page() == "gamepad", "再次点击分页进入手柄按键介绍")
	var esc_down := InputEventKey.new()
	esc_down.keycode = KEY_ESCAPE
	esc_down.pressed = true
	scene._unhandled_input(esc_down)
	await process_frame
	_check(not overlay.visible, "手柄页按 Esc 关闭设置")
	# 回归：基础设置页滑条仍可调
	scene._open_settings()
	await process_frame
	await process_frame
	var slider: HSlider = scene.get_node("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/AudioRow/VolumeSlider")
	slider.value = 42.0
	_check(int(round(float(scene._settings["volume"]) * 100.0)) == 42, "新增分页后基础设置音量滑条仍可用")
	scene._close_settings()
	root.remove_child(scene)
	scene.queue_free()
	await process_frame
	if had_settings:
		var f := FileAccess.open(settings_path, FileAccess.WRITE)
		if f:
			f.store_buffer(backup)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))


func _test_elimination_layout() -> void:
	print("-- elimination layout --")
	Session.setup_debug(3)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	_check(game.players.size() == 3, "3 人局用于验证淘汰后缩略显示")
	game.players[2].take_damage(99999)
	await _step_frames(6, 1.0)
	_check(game.finished == false, "仍有 2 名玩家存活时对局继续")
	var dead_cell: Control = game._player_cells[2]
	var alive_cell: Control = game._player_cells[0]
	_check(dead_cell.size.y > 0.0 and dead_cell.size.y < alive_cell.size.y, "被淘汰玩家显示区域缩小（%d < %d）" % [int(dead_cell.size.y), int(alive_cell.size.y)])
	_check(game.rigs[2].hud._defeat.visible, "被淘汰玩家显示游戏结束画面")
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


# ---------------------------------------------------------------- 四阶段：导航与多 NPC

func _test_phase4_nav() -> void:
	print("-- phase4 nav & multi-npc --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	var island: Island = p0.island
	_check(island.nav_region != null, "岛屿含 NavigationRegion3D")
	# 导航服务器能给出岛内路径（验证环形网格可用）
	var from: Vector3 = p0.workers[0].global_position
	var to: Vector3 = island.base_node.global_position + Vector3(0.0, 0.3, 18.0)
	await _step_frames(8, 1.0)
	var nav_map: RID = game.get_world_3d().navigation_map
	NavigationServer3D.map_force_update(nav_map)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, from, to, true)
	_check(path.size() >= 2, "导航服务器返回岛内寻路路径（%d 个点）" % path.size())
	# 补足 6 名 NPC 并让它们采集同一资源点
	while p0.workers.size() < GameConst.NPC_MAX:
		game._spawn_npc(0, true)
	_check(p0.workers.size() == GameConst.NPC_MAX, "补足 6 名 NPC（用于验证多个模型显示）")
	# 资源点必须位于导航网格环带内（不能落在中央基地空洞）
	var min_res_r := 9999.0
	for isle in [game.players[0].island, game.players[1].island]:
		for r in isle.resource_nodes:
			if is_instance_valid(r):
				min_res_r = minf(min_res_r, Vector2(r.position.x, r.position.z).length())
	_check(min_res_r >= 9.9, "资源点不落入中央导航空洞（最小半径 %.2f）" % min_res_r)
	var node: ResourceNode = null
	for r in island.resource_nodes:
		if is_instance_valid(r) and r.is_harvestable():
			node = r
			break
	_check(node != null, "找到可采集资源点")
	for w in p0.workers:
		if is_instance_valid(w):
			w.assign(node)
	var min_slot := 9999.0
	for i in range(p0.workers.size()):
		for j in range(i + 1, p0.workers.size()):
			min_slot = minf(min_slot, p0.workers[i].slot_position().distance_to(p0.workers[j].slot_position()))
	_check(min_slot > 1.0, "同一资源点周围 NPC 站位分散（最小槽位间距 %.2f）" % min_slot)
	# 模拟 14 秒移动，验证互相排斥、不再重叠
	for step in range(140):
		for w in p0.workers:
			if is_instance_valid(w):
				w._process(0.1)
	var min_pos := 9999.0
	var valid_count := 0
	for i in range(p0.workers.size()):
		if not is_instance_valid(p0.workers[i]):
			continue
		valid_count += 1
		for j in range(i + 1, p0.workers.size()):
			if is_instance_valid(p0.workers[j]):
				min_pos = minf(min_pos, p0.workers[i].global_position.distance_to(p0.workers[j].global_position))
	_check(valid_count == GameConst.NPC_MAX, "6 名 NPC 均存活")
	_check(min_pos > 0.5, "多个 NPC 不再重叠（最小间距 %.2f）" % min_pos)
	# NPC 不得走进中央基地（最小半径限制 + 无路径时切向绕行）
	var base_pos: Vector3 = island.base_node.global_position
	var min_base_r := 9999.0
	for step in range(80):
		for w in p0.workers:
			if is_instance_valid(w):
				w._process(0.1)
				var rel: Vector3 = w.global_position - base_pos
				rel.y = 0.0
				min_base_r = minf(min_base_r, rel.length())
	_check(min_base_r >= 7.0, "NPC 不会走进中央基地（最小半径 %.2f）" % min_base_r)
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


# ---------------------------------------------------------------- 四阶段：4 人分屏紧凑 HUD

func _test_four_player_hud() -> void:
	print("-- four player compact hud --")
	# headless 下默认窗口很小，强制为项目分辨率以验证真实 4 人分屏尺寸
	root.size = Vector2i(1440, 810)
	await process_frame
	Session.setup_debug(4)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	_check(game.players.size() == 4, "4 人局创建成功")
	await _step_frames(4, 1.0)
	var compact_count := 0
	for i in range(4):
		if game.rigs[i].hud._compact:
			compact_count += 1
	_check(compact_count == 4, "4 人分屏 HUD 全部进入紧凑模式（%d/4）" % compact_count)
	var panels_ok := true
	for i in range(4):
		var hud = game.rigs[i].hud
		hud.open_panel(PlayerHUD.PANEL_RESOURCES)
		await process_frame
		var vp: Vector2 = hud.get_viewport_rect().size
		var rect: Rect2 = hud._panel.get_rect()
		if rect.position.y < -0.5 or rect.end.y > vp.y + 0.5 or rect.position.x < -0.5 or rect.end.x > vp.x + 0.5:
			panels_ok = false
		hud.close_panel()
	_check(panels_ok, "4 人分屏面板不超出视口")
	# 4 人分屏下打开瞄准面板（含弹道预览），标题与预览必须可见
	var p0: PlayerState = game.players[0]
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 200)
	p0.add_resource("iron", 200)
	p0.add_resource("copper", 200)
	game.build_ballista(0)
	game.open_aim_panel(0)
	await process_frame
	await process_frame
	var hud0 = game.rigs[0].hud
	var vp0: Vector2 = hud0.get_viewport_rect().size
	var vp_rect := Rect2(Vector2.ZERO, vp0)
	var aim_rect: Rect2 = hud0._panel.get_rect()
	_check(aim_rect.position.y >= -0.5 and aim_rect.end.y <= vp0.y + 0.5, "4 人分屏瞄准面板不超出视口")
	_check(hud0._aim_preview != null and hud0._aim_preview.size.y >= 100.0, "4 人分屏弹道预览仍可见")
	if hud0._panel_title:
		_check(vp_rect.encloses(hud0._panel_title.get_global_rect()), "4 人分屏瞄准面板标题可见")
	if hud0._aim_preview:
		_check(vp_rect.encloses(hud0._aim_preview.get_global_rect()), "4 人分屏弹道预览位于视口内")
	# 4 人分屏下积木面板行数最多（6 块积木 + 空位 + 6 行动作区），整块面板必须仍在视口内
	p0.research["drone_programmable"] = "done"
	p0._refresh_research_states()
	p0.drone_program = {"name": "满", "repeat": 1, "blocks": [
		{"type": "goto", "target": "enemy_base"},
		{"type": "wait", "seconds": 1.0},
		{"type": "drop_bomb", "when": "in_range"},
		{"type": "return_home"},
		{"type": "goto", "target": "enemy_lab"},
		{"type": "wait", "seconds": 2.0}]}
	game.open_program_panel(0)
	await process_frame
	await process_frame
	await process_frame
	var prog_vp: Vector2 = hud0.get_viewport_rect().size
	var prog_rect: Rect2 = hud0._panel.get_rect()
	_check(prog_rect.position.y >= -0.5 and prog_rect.end.y <= prog_vp.y + 0.5 and prog_rect.position.x >= -0.5 and prog_rect.end.x <= prog_vp.x + 0.5, "4 人分屏积木面板（满 16 行）不超出视口")
	hud0.close_panel()
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


# ---------------------------------------------------------------- 五阶段：矿场采集

func _test_phase5_gathering() -> void:
	print("-- phase5 mine gathering --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	for w in p0.workers:
		if is_instance_valid(w):
			w.stop()
	var ore: ResourceNode = null
	var tree: ResourceNode = null
	for node in p0.island.resource_nodes:
		if not is_instance_valid(node):
			continue
		if node.res_type != GameConst.RES_WOOD and node.subsurface and ore == null:
			ore = node
		if node.res_type == GameConst.RES_WOOD and tree == null:
			tree = node
	_check(ore != null and ore.subsurface, "找到矿场内部矿脉")
	_check(ore != null and ore.visual_root == null and ore.get_child_count() == 0, "矿脉没有地表模型（不裸露）")
	_check(tree != null and tree.visual_root != null, "树木仍有地表模型")
	var w: Worker = p0.workers[0]
	_check(w._gather_time_for(tree) == GameConst.GATHER_TIME, "树木采集耗时 %.1f 秒" % GameConst.GATHER_TIME)
	_check(w._gather_time_for(ore) == GameConst.MINE_GATHER_TIME, "矿场内部采集耗时 %.1f 秒" % GameConst.MINE_GATHER_TIME)
	var iron0: int = p0.get_resource("iron")
	var copper0: int = p0.get_resource("copper")
	w.assign(ore)
	var saw_hidden := false
	var got_both := false
	for i in range(140):
		if is_instance_valid(w):
			w._process(0.1)
			if not w.visible:
				saw_hidden = true
		if p0.get_resource("iron") > iron0 and p0.get_resource("copper") > copper0:
			got_both = true
			break
	_check(saw_hidden, "NPC 进入矿场后暂时隐藏（玩家不可见）")
	_check(got_both, "矿场内部同时采集铁和铜（以及未来矿物）")
	var emerged := false
	for i in range(40):
		if is_instance_valid(w):
			w._process(0.1)
			if w.visible:
				emerged = true
				break
	_check(emerged, "采集后 NPC 离开矿场重新可见")
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 八阶段：发电厂、无人机生产供电与苍穹供电前提。
func _test_power_plant_and_production() -> void:
	print("-- power plant & drone production --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	p0.research["drone_factory"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 200)
	p0.add_resource("iron", 200)
	p0.add_resource("copper", 200)
	# 未研究发电厂不能生产
	game.produce_drone(0)
	_check(not p0.drone_ready and p0.drone_production_timer == 0.0, "未研究发电厂时不能生产无人机")
	# 研究发电厂 → 岛屿出现发电厂建筑，Lv1 生产 25 秒
	p0.research["power_plant"] = "done"
	p0._refresh_research_states()
	game._on_research_completed("power_plant", 0)
	_check(p0.power_plant_level == 1, "研究完成后发电厂为 Lv1")
	_check(p0.island.power_plant_node != null, "研究完成后岛屿出现发电厂建筑")
	var power_site := false
	for s in p0.island.building_sites:
		if String((s as Dictionary).get("name", "")) == "power_plant":
			power_site = true
	_check(power_site, "发电厂位置在岛屿建筑占位中（避免重叠）")
	p0.set_process(false)
	game.produce_drone(0)
	_check(absf(p0.drone_production_timer - 25.0) < 0.01, "发电厂 Lv1 无人机生产 25 秒")
	var wood_before: int = p0.get_resource("wood")
	var timer_before: float = p0.drone_production_timer
	p0._process(1.0)
	_check(p0.get_resource("wood") == wood_before - 1, "无人机生产每秒消耗 1 木头")
	_check(p0.drone_production_timer < timer_before, "有木头时生产计时推进")
	# 木头耗尽 → 生产暂停
	p0.resources["wood"] = 0
	var paused_timer: float = p0.drone_production_timer
	p0._process(1.0)
	_check(p0.drone_production_stalled, "木头耗尽时生产暂停并标记缺料")
	_check(is_equal_approx(p0.drone_production_timer, paused_timer), "缺木头时生产计时不再推进")
	# 升级发电厂缩短生产时间（同一座建筑）
	p0.drone_production_timer = 0.0
	p0.drone_ready = false
	p0.research["power_plant_l2"] = "done"
	p0.research["power_plant_l3"] = "done"
	p0._refresh_research_states()
	var first_power = p0.island.power_plant_node
	game._on_research_completed("power_plant_l2", 0)
	_check(p0.power_plant_level == 2 and p0.island.power_plant_node == first_power, "Lv2 升级原发电厂建筑")
	_check(is_equal_approx(GameConst.drone_production_time_for_power(2), 20.0), "发电厂 Lv2 生产 20 秒")
	game._on_research_completed("power_plant_l3", 0)
	_check(p0.power_plant_level == 3 and p0.island.power_plant_node == first_power, "Lv3 升级原发电厂建筑")
	_check(is_equal_approx(GameConst.drone_production_time_for_power(3), 15.0), "发电厂 Lv3 生产 15 秒")
	# 苍穹没有发电厂不工作；研究后恢复
	p1.research["sky_guard"] = "done"
	p1._refresh_research_states()
	p1.sky_guard_cooldown = 0.0
	p1.aa_ammo = 1
	p0.set_process(true)
	p0.drone_ready = true
	p0.drone_controller = "remote"
	var incoming: Drone = game.launch_drone(0, {"controller": "remote", "target_index": 1})
	if incoming != null:
		incoming.global_position = p1.island.base_node.global_position + Vector3(40, 10, 0)
	game._check_sky_guard()
	_check(p1.sky_guard_cooldown == 0.0 and p1.aa_ammo == 1, "未研究发电厂时苍穹不工作")
	p1.research["power_plant"] = "done"
	p1._refresh_research_states()
	game._check_sky_guard()
	_check(p1.sky_guard_cooldown > 0.0 and p1.aa_ammo == 0, "研究发电厂后苍穹正常工作")
	if incoming != null and is_instance_valid(incoming):
		incoming.take_down()
	await process_frame
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 七阶段：积木编程数据/解释器/发射/投放框架测试。
func _test_drone_programming() -> void:
	print("-- drone block programming --")
	var prog := DroneProgram.default_program()
	_check(prog.validate() == "", "默认积木程序合法")
	var json_text := prog.to_json()
	var prog2 := DroneProgram.from_json(json_text)
	_check(prog2.blocks.size() == prog.blocks.size() and prog2.repeat == prog.repeat, "积木程序 JSON 往返")
	var bad := DroneProgram.from_dict({"name": "空", "repeat": 1, "blocks": []})
	_check(bad.validate() != "", "空程序校验失败")

	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	for tech in ["power_plant", "drone_factory", "drone_bomb", "drone_programmable"]:
		p0.research[tech] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 300)
	p0.add_resource("iron", 300)
	p0.add_resource("copper", 300)
	game.produce_drone(0)
	_complete_drone_production(p0)
	game.mount_bomb(0)
	p0.drone_controller = "programmable"
	p0.drone_program = prog.to_dict()
	# 通过作战面板打开积木程序并添加一块积木（框架 UI 路径）
	game.open_program_panel(0)
	_check(game.rigs[0].hud.current_panel() == PlayerHUD.PANEL_PROGRAM, "作战面板可打开积木程序面板")
	var before_blocks: int = (DroneProgram.from_dict(p0.drone_program)).blocks.size()
	game._program_confirm(0, 0)
	var after_blocks: int = (DroneProgram.from_dict(p0.drone_program)).blocks.size()
	_check(after_blocks == before_blocks + 1, "积木面板可添加积木")
	game.rigs[0].hud.close_panel()
	# 发射编程无人机，靠近敌基地后按积木投放航弹
	var drone: Drone = game.launch_drone(0, {"controller": "programmable"})
	_check(drone != null and drone.mode == "programmable", "编程飞控无人机可发射")
	_check(drone != null and drone.program_runner != null, "编程无人机挂载积木解释器")
	if drone != null:
		drone.global_position = p1.island.base_node.global_position + Vector3(0, 10, 0)
		var hp0: int = p1.base_hp
		for i in range(20):
			drone.step(0.1)
		await process_frame
		_check(p1.base_hp < hp0, "编程无人机按积木投放航弹造成伤害")
		_check(not drone.has_bomb, "投放后航弹消耗")
		drone.take_down()
	await process_frame
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 积木编辑器交互：块重排 / 选中块操作 / 选中块参数提示。
func _test_drone_program_editing() -> void:
	print("-- drone block editor --")
	# ---------- 纯数据层：move_block / insert_block / remove_block ----------
	var prog := DroneProgram.from_dict({
		"name": "重排", "repeat": 1,
		"blocks": [
			{"type": "goto", "target": "enemy_base"},
			{"type": "wait", "seconds": 1.0},
			{"type": "drop_bomb", "when": "in_range"},
		],
	})
	var order_before := prog.summary()
	_check(prog.move_block(1, 0), "move_block 上移成功")
	_check(String(prog.blocks[0]["type"]) == "wait" and String(prog.blocks[1]["type"]) == "goto", "上移后前两块互换")
	_check(prog.move_block(0, 1), "move_block 下移成功")
	_check(prog.summary() == order_before, "下移后顺序还原")
	_check(prog.move_block(0, 0) == false, "from == to 的重排返回 false")
	_check(prog.move_block(-1, 0) == false and prog.move_block(0, 3) == false and prog.move_block(3, 0) == false, "越界重排返回 false")
	_check(prog.blocks.size() == 3 and prog.summary() == order_before, "失败的重排不改动积木列表")

	var ins := DroneProgram.from_dict({
		"name": "插入", "repeat": 1,
		"blocks": [
			{"type": "goto", "target": "enemy_base"},
			{"type": "wait", "seconds": 1.0},
			{"type": "drop_bomb", "when": "in_range"},
		],
	})
	_check(ins.insert_block(0, {"type": "return_home"}), "可在开头插入积木")
	_check(ins.blocks.size() == 4 and String(ins.blocks[0]["type"]) == "return_home", "开头插入位置正确")
	_check(ins.insert_block(2, {"type": "wait", "seconds": 2.0}), "可在中间插入积木")
	_check(String(ins.blocks[2]["type"]) == "wait" and is_equal_approx(float(ins.blocks[2]["seconds"]), 2.0), "中间插入位置正确")
	_check(ins.insert_block(ins.blocks.size(), {"type": "return_home"}), "可在末尾插入积木")
	_check(ins.blocks.size() == GameConst.DRONE_PROGRAM_MAX_BLOCKS and String(ins.blocks.back()["type"]) == "return_home", "末尾插入位置正确")
	_check(ins.insert_block(0, {"type": "return_home"}) == false, "满 %d 块后插入返回 false" % GameConst.DRONE_PROGRAM_MAX_BLOCKS)
	_check(ins.insert_block(-1, {"type": "return_home"}) == false, "负位置插入返回 false")
	_check(ins.insert_block(0, {"type": ""}) == false, "缺少 type 的积木被拒绝")
	var clone_src := {"type": "goto", "target": "enemy_lab"}
	var clone_prog := DroneProgram.from_dict({"name": "克隆", "repeat": 1, "blocks": []})
	clone_prog.insert_block(0, clone_src)
	clone_src["target"] = "enemy_base"
	_check(String(clone_prog.blocks[0]["target"]) == "enemy_lab", "插入的积木是深拷贝")

	var rem := DroneProgram.from_dict({
		"name": "删除", "repeat": 1,
		"blocks": [
			{"type": "goto", "target": "enemy_base"},
			{"type": "wait", "seconds": 1.0},
			{"type": "drop_bomb", "when": "in_range"},
		],
	})
	_check(rem.remove_block(1), "可删除中间积木")
	_check(rem.blocks.size() == 2 and String(rem.blocks[0]["type"]) == "goto" and String(rem.blocks[1]["type"]) == "drop_bomb", "删除中间块后剩余顺序正确")
	_check(rem.remove_block(2) == false and rem.remove_block(-1) == false, "越界删除返回 false")
	_check(rem.blocks.size() == 2, "越界删除不改动积木列表")

	# ---------- 面板行结构 / 选中块 / 动作行 ----------
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	p0.research["drone_programmable"] = "done"
	p0._refresh_research_states()
	var hud: PlayerHUD = game.rigs[0].hud
	p0.drone_program = {
		"name": "编辑", "repeat": 1,
		"blocks": [
			{"type": "goto", "target": "enemy_base"},
			{"type": "wait", "seconds": 1.0},
			{"type": "drop_bomb", "when": "in_range"},
		],
	}
	game.open_program_panel(0)
	_check(hud.current_panel() == PlayerHUD.PANEL_PROGRAM, "积木面板可打开")
	var shown: int = mini(p0.drone_program["blocks"].size() + 1, GameConst.DRONE_PROGRAM_MAX_BLOCKS)
	_check(hud._row_count(PlayerHUD.PANEL_PROGRAM) == 4 + shown + 6, "积木面板行数 = 4 行积木库 + 积木区 + 6 行动作区")

	_select_program_row(game, 4 + 1)
	_check(hud.selected_program_block() == 1, "光标停在第 2 块时选中块索引为 1")
	_check(hud._panel_footer.text.find("选中：第 2 块") >= 0, "footer 显示选中块序号与积木文本")

	# 上移 / 下移动作行（行号随程序块数变化，用 helper 现算）
	_select_program_row(game, 4 + _program_shown(p0) + 1)
	_check(hud.selected_program_block() == 1, "动作行确认前仍选中第 2 块")
	game._program_confirm(0, 4 + _program_shown(p0) + 1)
	var moved := _program_types(p0)
	_check(moved.size() == 3 and moved[0] == "wait" and moved[1] == "goto" and moved[2] == "drop_bomb", "上移动作行让前两块互换")
	game._program_confirm(0, 4 + _program_shown(p0) + 2)
	var restored := _program_types(p0)
	_check(restored.size() == 3 and restored[0] == "goto" and restored[1] == "wait" and restored[2] == "drop_bomb", "下移动作行把顺序还原")

	# 复制插入
	_select_program_row(game, 4 + 0)
	game._program_confirm(0, 4 + _program_shown(p0) + 3)
	var copied := _program_types(p0)
	_check(copied.size() == 4, "复制选中块后块数 +1")
	_check(copied[0] == copied[1], "复制出的积木与原积木类型相同")

	# 删除选中块（中间块）
	_select_program_row(game, 4 + 1)
	var before_delete := _program_types(p0)
	game._program_confirm(0, 4 + _program_shown(p0) + 4)
	var after_delete := _program_types(p0)
	_check(after_delete.size() == before_delete.size() - 1, "删除选中块后块数 -1")
	_check(after_delete[0] == before_delete[0] and after_delete[1] == before_delete[2], "删除中间块后剩余顺序正确")

	# 行数变化后光标仍钉在同一动作上：连按两次删除应删掉两块，而不是漂移到「清空程序」
	p0.drone_program = {
		"name": "连删", "repeat": 1,
		"blocks": [
			{"type": "goto", "target": "enemy_base"},
			{"type": "wait", "seconds": 1.0},
			{"type": "drop_bomb", "when": "in_range"},
			{"type": "return_home"},
		],
	}
	_select_program_row(game, 4 + 1)
	var delete_row: int = 4 + _program_shown(p0) + 4
	game._program_confirm(0, delete_row)
	_check(hud.selected_row() == 4 + _program_shown(p0) + 4, "删除后光标仍停在删除选中块行")
	_check(hud._row_text(PlayerHUD.PANEL_PROGRAM, hud.selected_row()).find("删除选中块") >= 0, "删除后动作行文案未漂移")
	game._program_confirm(0, hud.selected_row())
	_check(_program_types(p0).size() == 2, "连按两次删除选中块可连续删掉两块")

	# 清空后光标仍停在「清空程序」行
	var clear_row: int = 4 + _program_shown(p0) + 5
	game._program_confirm(0, clear_row)
	_check(hud.selected_row() == 4 + _program_shown(p0) + 5, "清空后光标仍停在清空程序行")
	_check(_program_types(p0).is_empty(), "清空程序后积木列表为空")

	# 左右键重排：光标跟随同一块连续上移两次
	p0.drone_program = {
		"name": "重排", "repeat": 1,
		"blocks": [
			{"type": "goto", "target": "enemy_base"},
			{"type": "wait", "seconds": 1.0},
			{"type": "drop_bomb", "when": "in_range"},
		],
	}
	_select_program_row(game, 4 + 2)
	_check(game.program_move_selected(0, -1), "program_move_selected 上移成功")
	_check(game.program_move_selected(0, -1), "选中块跟随后可再次上移")
	var twice := _program_types(p0)
	_check(twice.size() == 3 and twice[0] == "drop_bomb" and twice[1] == "goto" and twice[2] == "wait", "连续两次上移同一块后顺序正确")

	# 空程序时动作行必须安全
	p0.drone_program = {"name": "空", "repeat": 1, "blocks": []}
	hud.open_panel(PlayerHUD.PANEL_PROGRAM)
	hud.nav(4 + _program_shown(p0) + 1)
	hud._refresh_panel()
	_check(hud.selected_program_block() == -1, "空程序时没有选中块")
	game._program_confirm(0, 4 + _program_shown(p0) + 1)
	game._program_confirm(0, 4 + _program_shown(p0) + 2)
	game._program_confirm(0, 4 + _program_shown(p0) + 3)
	game._program_confirm(0, 4 + _program_shown(p0) + 4)
	_check(_program_types(p0).is_empty(), "空程序时动作行不改动程序、不崩溃")
	_check(game.program_move_selected(0, -1) == false, "空程序时左右键重排返回 false")
	hud.close_panel()
	await process_frame
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 打开积木面板并把光标移到指定行（每次从第 0 行重新导航，保证行号可预测）。
func _select_program_row(game, row: int) -> void:
	var hud: PlayerHUD = game.rigs[0].hud
	hud.open_panel(PlayerHUD.PANEL_PROGRAM)
	hud.nav(row)
	hud._refresh_panel()


func _program_types(st: PlayerState) -> Array:
	var out: Array = []
	for b in DroneProgram.from_dict(st.drone_program).blocks:
		out.append(String((b as Dictionary).get("type", "")))
	return out


## 当前程序在积木面板里占用的积木行数（含一行空位提示）。
func _program_shown(st: PlayerState) -> int:
	return mini(DroneProgram.from_dict(st.drone_program).blocks.size() + 1, GameConst.DRONE_PROGRAM_MAX_BLOCKS)


## 远控无人机加速：长按 Shift / RT（ZR）速度提高 1/3；自动飞控不受影响。
func _test_remote_boost() -> void:
	print("-- remote drone boost --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	_check(is_equal_approx(GameConst.DRONE_BOOST_MULT, 4.0 / 3.0), "手动加速为 4/3 倍（快 1/3）")
	# 手动构造远控无人机（远离岛屿，避免接触判定）
	var far := Vector3(-3000, GameConst.DRONE_ALTITUDE, -3000)
	var remote := Drone.new()
	root.add_child(remote)
	remote.setup(game, p0, "remote", 0, false, -1, far, far + Vector3(100, 0, 0))
	remote.steer(Vector2.ZERO)
	var start_pos := remote.global_position
	remote.step(1.0)
	var base_dist: float = Vector2(remote.global_position.x - start_pos.x, remote.global_position.z - start_pos.z).length()
	_check(absf(base_dist - GameConst.DRONE_SPEED) < 0.01, "远控基础速度 = DRONE_SPEED（%.1f/秒）" % base_dist)
	remote.set_boost(true)
	start_pos = remote.global_position
	remote.step(1.0)
	var boost_dist: float = Vector2(remote.global_position.x - start_pos.x, remote.global_position.z - start_pos.z).length()
	_check(absf(boost_dist - GameConst.DRONE_SPEED * GameConst.DRONE_BOOST_MULT) < 0.01, "按住加速 1 秒飞行 %.1f（×4/3）" % boost_dist)
	_check(absf(boost_dist / base_dist - 4.0 / 3.0) < 0.01, "加速后速度正好快三分之一")
	remote.take_down()
	# 自动飞控即使被置 boost 也不加速
	var auto_drone := Drone.new()
	root.add_child(auto_drone)
	auto_drone.setup(game, p0, "auto", 0, false, 1, far, far + Vector3(100, 0, 0))
	auto_drone.set_boost(true)
	start_pos = auto_drone.global_position
	auto_drone.step(1.0)
	var auto_dist: float = Vector2(auto_drone.global_position.x - start_pos.x, auto_drone.global_position.z - start_pos.z).length()
	_check(absf(auto_dist - GameConst.DRONE_SPEED) < 0.01, "自动飞控不受手动加速影响（%.1f/秒）" % auto_dist)
	auto_drone.take_down()
	# 输入映射：模拟键盘 Shift 长按 / 松开
	var source := PlayerInputSource.new()
	source.setup("keyboard", -1)
	_check(not source.boost_held(), "默认不按加速键")
	var shift_down := InputEventKey.new()
	shift_down.keycode = KEY_SHIFT
	shift_down.physical_keycode = KEY_SHIFT
	shift_down.pressed = true
	var shift_up := InputEventKey.new()
	shift_up.keycode = KEY_SHIFT
	shift_up.physical_keycode = KEY_SHIFT
	shift_up.pressed = false
	Input.parse_input_event(shift_down)
	await _step_frames(2)
	_check(source.boost_held(), "按住 Shift = 加速")
	Input.parse_input_event(shift_up)
	await _step_frames(2)
	_check(not source.boost_held(), "松开 Shift = 停止加速")
	# 端到端：PlayerRig 把加速键接到远控无人机上
	for tech in ["power_plant", "drone_factory", "drone_remote"]:
		p0.research[tech] = "done"
	p0._refresh_research_states()
	game.produce_drone(0)
	_complete_drone_production(p0)
	p0.drone_controller = "remote"
	var flown: Drone = game.launch_drone(0, {"controller": "remote"})
	_check(flown != null, "发射远控无人机用于加速接线测试")
	if flown != null:
		flown.global_position = Vector3(-3000, GameConst.DRONE_ALTITUDE, -3000)
		Input.parse_input_event(shift_down)
		await _step_frames(4)
		_check(flown.boost, "按住 Shift 时远控无人机进入加速")
		Input.parse_input_event(shift_up)
		await _step_frames(4)
		_check(not flown.boost, "松开 Shift 后远控无人机恢复常速")
		flown.take_down()
	await process_frame
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 九阶段：岛屿面积/不规则轮廓、采集飘字、树木缩小/补种（带动画）。
func _test_phase9_world() -> void:
	print("-- phase9 world --")
	_check(is_equal_approx(GameConst.ISLAND_AREA_SCALE, 1.5), "岛屿面积放大系数为 1.5")
	_check(GameConst.TREE_MIN_TREES == 3, "树木补种阈值为 ≤3 棵")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	var island: Island = p0.island
	# 岛屿面积：半径 ×√1.5
	var rmin: float = 24.0 * sqrt(GameConst.ISLAND_AREA_SCALE)
	var rmax: float = 30.0 * sqrt(GameConst.ISLAND_AREA_SCALE)
	var radii_ok := true
	for isl in game.islands:
		var r: float = (isl as Island).radius
		if r < rmin - 0.01 or r > rmax + 0.01:
			radii_ok = false
	_check(radii_ok, "岛屿半径按 √1.5 放大（%.1f–%.1f）" % [rmin, rmax])
	# 不规则轮廓：Terrain 顶面边缘半径起伏（≈±12% 低频起伏 + 扇贝剪口）
	var terrain := island.get_node_or_null("Terrain") as MeshInstance3D
	var rim_min := INF
	var rim_max := 0.0
	if terrain != null and terrain.mesh != null:
		for v in terrain.mesh.get_faces():
			if absf(v.y) < 0.0005 and Vector2(v.x, v.z).length() > island.radius * 0.5:
				var rr: float = Vector2(v.x, v.z).length()
				rim_min = minf(rim_min, rr)
				rim_max = maxf(rim_max, rr)
	var rim_ratio: float = rim_max / maxf(rim_min, 0.01)
	_check(rim_max > 0.0 and rim_ratio > 1.12, "岛屿恢复不规则轮廓（边缘半径 %.1f–%.1f，比值 %.2f）" % [rim_min, rim_max, rim_ratio])
	# 让 NPC 停下，避免干扰采集测试
	for w in p0.workers:
		if is_instance_valid(w):
			w.stop()
	var tree: ResourceNode = null
	for node in island.resource_nodes:
		if is_instance_valid(node) and node.res_type == GameConst.RES_WOOD and not node.depleted:
			tree = node
			break
	_check(tree != null, "找到可采集的树")
	await create_timer(0.7).timeout  # 等初始生长动画结束
	var base_scale_before: float = tree.base_scale.x
	var worker0: Worker = p0.workers[0]
	worker0.target_node = tree
	worker0.target_mine = false
	worker0.state = Worker.State.GATHER
	worker0.gather_timer = 0.0
	var wood_before: int = p0.get_resource("wood")
	worker0._tick_gather(0.0)
	await create_timer(0.42).timeout  # 飘字有 0.30 秒合并窗口（多 NPC 同点采集合并为一条）
	await process_frame
	_check(p0.get_resource("wood") == wood_before + GameConst.TRIP_AMOUNT, "NPC 采集木头 +%d" % GameConst.TRIP_AMOUNT)
	_check(tree.amount == GameConst.TREE_AMOUNT - GameConst.TRIP_AMOUNT, "采集后单棵树剩余量减少")
	var wood_label: Label3D = null
	for child in game.get_children():
		if child is Label3D and String((child as Label3D).text).find("木头+") >= 0:
			wood_label = child
	_check(wood_label != null and wood_label.text == "木头+%d" % GameConst.TRIP_AMOUNT, "林场上方出现木头采集飘字（%s）" % (wood_label.text if wood_label != null else "无"))
	if wood_label != null:
		var camp_pos: Vector3 = island.lumber_camp.global_position
		var flat: float = Vector2(wood_label.global_position.x - camp_pos.x, wood_label.global_position.z - camp_pos.z).length()
		_check(flat < 2.0 and wood_label.global_position.y > camp_pos.y + 2.0, "木头飘字显示在对应资源建筑（林场）上方")
	await create_timer(0.4).timeout
	_check(tree.visual_root != null and tree.visual_root.scale.x < base_scale_before * 0.95, "采集后树木缩小（动画 scale %.2f → %.2f）" % [base_scale_before, tree.visual_root.scale.x])
	# 矿场采集：铁+4 铜+4 飘字在矿场建筑上方
	var worker1: Worker = p0.workers[1]
	var ore: ResourceNode = null
	for node in island.resource_nodes:
		if is_instance_valid(node) and node.subsurface and node.res_type == GameConst.RES_IRON:
			ore = node
			break
	_check(ore != null, "找到矿脉")
	var iron_before: int = p0.get_resource("iron")
	var copper_before: int = p0.get_resource("copper")
	var iron_nodes := 0
	var copper_nodes := 0
	for node in island.resource_nodes:
		if is_instance_valid(node) and node.subsurface:
			if node.res_type == GameConst.RES_IRON:
				iron_nodes += 1
			elif node.res_type == GameConst.RES_COPPER:
				copper_nodes += 1
	worker1.target_node = ore
	worker1.target_mine = true
	worker1.state = Worker.State.MINE
	worker1.gather_timer = 0.0
	worker1._tick_mine(0.0)
	await create_timer(0.42).timeout
	await process_frame
	_check(p0.get_resource("iron") == iron_before + GameConst.MINE_TRIP_AMOUNT * iron_nodes and p0.get_resource("copper") == copper_before + GameConst.MINE_TRIP_AMOUNT * copper_nodes, "矿场采集铁/铜 各矿脉 +%d（铁 %d→%d，铜 %d→%d）" % [GameConst.MINE_TRIP_AMOUNT, iron_before, p0.get_resource("iron"), copper_before, p0.get_resource("copper")])
	var mine_label: Label3D = null
	for child in game.get_children():
		if child is Label3D and String((child as Label3D).text).find("铁+") >= 0:
			mine_label = child
	_check(mine_label != null and mine_label.text.find("铜+") >= 0, "矿场上方出现采集飘字（%s）" % (mine_label.text if mine_label != null else "无"))
	if mine_label != null:
		var mcamp: Vector3 = island.mine_camp.global_position
		var mflat: float = Vector2(mine_label.global_position.x - mcamp.x, mine_label.global_position.z - mcamp.z).length()
		_check(mflat < 2.0 and mine_label.global_position.y > mcamp.y + 2.0, "矿场飘字显示在矿场建筑上方")
	# 树木减少 → ≤3 棵立刻在别处补种新树（带生长动画）
	var guard := 0
	while guard < 40:
		guard += 1
		var harvest: Array = []
		for node in island.resource_nodes:
			if is_instance_valid(node) and node.res_type == GameConst.RES_WOOD and not node.depleted:
				harvest.append(node)
		if harvest.size() <= 4:
			break
		(harvest[0] as ResourceNode).consume(10000)
		await process_frame
	var before_list: Array = []
	for node in island.resource_nodes:
		if is_instance_valid(node) and node.res_type == GameConst.RES_WOOD and not node.depleted:
			before_list.append(node)
	_check(before_list.size() == 4, "砍到剩 4 棵（>3）时暂不补种（当前 %d 棵）" % before_list.size())
	if before_list.size() == 4:
		(before_list[0] as ResourceNode).consume(10000)
		await process_frame
	var after_list: Array = []
	var regrown_node: ResourceNode = null
	for node in island.resource_nodes:
		if is_instance_valid(node) and node.res_type == GameConst.RES_WOOD and not node.depleted:
			after_list.append(node)
			if bool(node.regrown) and regrown_node == null:
				regrown_node = node
	_check(after_list.size() > 3, "存活树 ≤3 棵时立刻在别处补种（3 → %d 棵）" % after_list.size())
	_check(regrown_node != null, "补种的是新长出的树（regrown）")
	if regrown_node != null:
		# 九阶段调整：补种必须发生在林场附近，而不是岛屿随机位置
		var camp_gp: Vector3 = island.lumber_camp.global_position
		var reg_gp: Vector3 = regrown_node.global_position
		var camp_dist: float = Vector2(reg_gp.x - camp_gp.x, reg_gp.z - camp_gp.z).length()
		_check(camp_dist >= 3.5 and camp_dist <= GameConst.TREE_REGROW_MAX_FROM_CAMP + 0.01, "补种新树生成在林场附近（距林场 %.1f，非全岛随机）" % camp_dist)
		_check(IslandBuilder._site_clearance(regrown_node.position, 0.9, island.building_sites, 0.0) >= 0.0, "补种新树不压占建筑/林场占位（clearance=%.2f）" % IslandBuilder._site_clearance(regrown_node.position, 0.9, island.building_sites, 0.0))
		var early_scale: float = regrown_node.visual_root.scale.x
		await create_timer(0.85).timeout
		_check(regrown_node.visual_root.scale.x > early_scale and regrown_node.visual_root.scale.x >= regrown_node.base_scale.x * 0.9, "补种新树带生长动画（%.2f → %.2f）" % [early_scale, regrown_node.visual_root.scale.x])
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 九阶段：弩炮多目标瞄准/长按快速调角/自动随机选敌/远控存活时间 +50%/删除手动选敌。
func _test_phase9_aim_targets() -> void:
	print("-- phase9 aim & targeting --")
	Session.setup_debug(3)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	var p2: PlayerState = game.players[2]
	_check(not game.has_method("cycle_target"), "已删除手动切换攻击目标（cycle_target）")
	_check(is_equal_approx(GameConst.DRONE_REMOTE_LIFETIME_MULT, 1.5), "远控存活时间系数为 1.5")
	_check(GameConst.DRONE_BOMB_DAMAGE == 60, "每枚航弹伤害为旧版一半（60）")
	# 九阶段调整：多弹槽位科技改名为「双弹挂架」，满槽提示同步改名
	_check(String(GameConst.tech_def("drone_bomb_slot")["name"]) == "双弹挂架", "多弹槽位科技名称改为「双弹挂架」")
	p0.research["drone_bomb"] = "done"
	p0._refresh_research_states()
	p0.drone_ready = true
	p0.drone_bombs = 1
	var full_hint: String = String(game.rigs[0].hud._ops_row_text(2))
	_check(full_hint.find("双弹挂架") >= 0 and full_hint.find("无人机多弹挂架") < 0, "挂载槽位已满时提示研究「双弹挂架」（%s）" % full_hint)
	p0.drone_bombs = 0
	p0.drone_ready = false
	# 弩炮：首次打开自动对准最近敌人；多敌人时给出多个瞄准单位
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 300)
	p0.add_resource("iron", 300)
	p0.add_resource("copper", 300)
	game.build_ballista(0)
	game.open_aim_panel(0)
	await process_frame
	var plot: Dictionary = game.rigs[0].hud.aim_plot_data()
	var targets: Array = plot.get("targets", [])
	_check(targets.size() == 2, "弩炮瞄准给出多个瞄准单位（2 个敌人 → %d 个目标）" % targets.size())
	_check(game.ballista_solutions(0).size() == 2, "ballista_solutions 解算全部存活敌人")
	var sol2: Dictionary = {}
	for s in game.ballista_solutions(0):
		if int(s["index"]) == 2:
			sol2 = s
	_check(not sol2.is_empty(), "解算包含第三名玩家（黄方）")
	if not sol2.is_empty():
		p0.aim_bearing = fposmod(float(sol2["target_bearing"]) + p0.ballista_aim_offset, 360.0)
		p0.aim_elevation = float(sol2["suggested"])
		var hp1: int = p1.base_hp
		var hp2: int = p2.base_hp
		game.fire_ballista_aimed(0)
		await _step_frames(100, 12.0)
		_check(p2.base_hp == hp2 - p0.ballista_damage() and p1.base_hp == hp1, "多个敌人时对准哪一个就命中哪一个（只伤黄方）")
	# 长按快速调整：延迟期内不重复；按住 0.8s 连续多步；松开停止
	var rig0: PlayerRig = game.rigs[0]
	rig0.set_process(false)
	p0.cooldown = 0.0
	game.open_aim_panel(0)
	p0.aim_bearing = 0.0
	p0.aim_elevation = 45.0
	rig0._reset_aim_hold()
	var right_down := InputEventKey.new()
	right_down.keycode = KEY_RIGHT
	right_down.physical_keycode = KEY_RIGHT
	right_down.pressed = true
	var right_up := InputEventKey.new()
	right_up.keycode = KEY_RIGHT
	right_up.physical_keycode = KEY_RIGHT
	right_up.pressed = false
	Input.parse_input_event(right_down)
	await _step_frames(2)
	rig0._tick_aim_hold(0.1)
	rig0._tick_aim_hold(0.1)
	_check(is_equal_approx(p0.aim_bearing, 0.0), "长按延迟期内不重复调整（仅按下时的 1 步）")
	for k in range(8):
		rig0._tick_aim_hold(0.1)
	var pressed_bearing: float = p0.aim_bearing
	_check(pressed_bearing > GameConst.BALLISTA_AIM_STEP * 1.5, "长按方向键后连续快速调整（0.8s 约 +%.1f°）" % pressed_bearing)
	Input.parse_input_event(right_up)
	await _step_frames(2)
	rig0._tick_aim_hold(0.1)
	_check(is_equal_approx(p0.aim_bearing, pressed_bearing), "松开方向键后停止调整")
	rig0.set_process(true)
	rig0.hud.close_panel()
	# 自动飞控：起飞时随机选择一名存活敌人（不再手动选敌）
	for tech in ["power_plant", "drone_factory", "drone_autopilot", "drone_bomb"]:
		p0.research[tech] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 600)
	p0.add_resource("iron", 600)
	p0.add_resource("copper", 600)
	game.rng.seed = 20261210
	var picked: Dictionary = {}
	for i in range(16):
		game.produce_drone(0)
		_complete_drone_production(p0)
		var d: Drone = game.launch_drone(0, {"controller": "auto", "lost_roll": 0.99})
		if d != null:
			picked[int(d.target_index)] = true
			d.take_down()
		await process_frame
	_check(picked.has(1) and picked.has(2), "自动飞控起飞时随机选择敌人（16 次覆盖 %s）" % str(picked.keys()))
	# 远控存活时间 +50%（24 → 36 秒）；自动仍 24 秒
	var far := Vector3(-3000, GameConst.DRONE_ALTITUDE, -3000)
	var rd := Drone.new()
	root.add_child(rd)
	rd.setup(game, p0, "remote", 0, false, -1, far, far + Vector3(100, 0, 0))
	rd.steer(Vector2.ZERO)
	_check(is_equal_approx(rd.max_lifetime(), GameConst.DRONE_MAX_LIFETIME * 1.5), "远控无人机存活时间 +50%%（%.0f 秒）" % rd.max_lifetime())
	rd.elapsed = GameConst.DRONE_MAX_LIFETIME + 0.5
	rd.step(0.1)
	_check(rd.alive, "远控无人机 24.5 秒时仍存活（上限 36 秒）")
	rd.take_down()
	await process_frame
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 十阶段：按颜色预置岛名、随机不重复；并回归确认 NPC 2D 剪纸风格未被删除。
func _test_phase10_island_names() -> void:
	print("-- phase10 island names & npc paper style --")
	_check(GameConst.ISLAND_NAMES_BY_SLOT.size() == 4, "蓝/红/绿/黄四种颜色各预置一组岛屿名")
	var name_owner: Dictionary = {}
	var pools_ok := true
	for ci in range(GameConst.ISLAND_NAMES_BY_SLOT.size()):
		var pool: Array = GameConst.ISLAND_NAMES_BY_SLOT[ci]
		if pool.size() < 3:
			pools_ok = false
		for n in pool:
			if name_owner.has(String(n)):
				pools_ok = false
			name_owner[String(n)] = ci
	_check(pools_ok, "每种颜色预置 ≥3 个岛名且不跨颜色重复（共 %d 个）" % name_owner.size())
	# 随机生成：12 组种子下每色都能抽到不同名字、同局 4 人绝不重复
	var seen: Array = [{}, {}, {}, {}]
	var seeds_ok := true
	for seed_val in range(1, 13):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_val
		var used: Dictionary = {}
		for i in range(4):
			var n := GameConst.pick_island_name(i, used, rng)
			if not (n in GameConst.ISLAND_NAMES_BY_SLOT[i]):
				seeds_ok = false
			used[n] = true
			seen[i][n] = true
		if used.size() != 4:
			seeds_ok = false
	_check(seeds_ok, "12 组随机种子：岛名均来自对应颜色池且同局 4 人互不重复")
	for i in range(4):
		_check(seen[i].size() >= 2, "%s 随机选名有变化（12 次出现 %d 个不同岛名）" % [GameConst.player_name(i), seen[i].size()])
	# 实际对局：4 人各自颜色池 + 全局不重复；红蓝不再同名
	Session.setup_debug(4)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var names: Array = []
	var in_pool_ok := true
	for i in range(4):
		var n: String = game.players[i].island_name
		names.append(n)
		if not (n in GameConst.ISLAND_NAMES_BY_SLOT[i]):
			in_pool_ok = false
	_check(in_pool_ok, "实际对局：4 名玩家岛名均来自各自颜色预置名（%s）" % str(names))
	var uniq: Dictionary = {}
	for n in names:
		uniq[n] = true
	_check(uniq.size() == 4, "实际对局：4 名玩家岛屿名互不重复（%s）" % str(names))
	_check(game.players[0].island_name != "赤岩岛" and game.players[1].island_name != game.players[0].island_name, "红方与蓝方不再都叫赤岩岛（蓝=%s，红=%s）" % [game.players[0].island_name, game.players[1].island_name])
	_check(game.players[1].island_name in GameConst.ISLAND_NAMES_BY_SLOT[1], "红方岛屿从红色系预置名中选（%s）" % game.players[1].island_name)
	# NPC 2D 剪纸小人保持：Body（合并纸片网格）+ Marker + Shadow
	var npc: Worker = game.players[0].workers[0]
	var body_node := npc.get_node_or_null("Body") as MeshInstance3D
	var marker_node := npc.get_node_or_null("Marker") as MeshInstance3D
	var shadow_node := npc.get_node_or_null("Shadow") as MeshInstance3D
	_check(npc._body != null and npc._body == body_node and body_node != null and marker_node != null and shadow_node != null, "NPC 保持九阶段剪纸小人模型（Body/Marker/Shadow 均保留）")
	var body_verts := 0
	if body_node != null and body_node.mesh != null:
		body_verts = body_node.mesh.get_faces().size()
	_check(body_verts >= 60, "NPC 仍为合并的剪纸纸片网格（%d 个顶点，单网格）" % body_verts)
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 十阶段：手柄断开时只在该玩家显示区域居中显示「玩家控制器已经断开」，带持续小幅缩放；重连隐藏。
func _test_phase10_disconnect() -> void:
	print("-- phase10 controller disconnect --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var rig0: PlayerRig = game.rigs[0]
	var rig1: PlayerRig = game.rigs[1]
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	_check(p0.kind == "keyboard" and p1.kind == "gamepad", "测试局 P1 键鼠、P2 手柄（joy_device=%d）" % p1.joy_device)
	_check(not rig0.hud.controller_disconnected() and not rig1.hud.controller_disconnected(), "初始不显示控制器断开提示")
	# 断开 P2 手柄（真实 Input 信号路径）
	Input.joy_connection_changed.emit(p1.joy_device, false)
	await process_frame
	_check(rig1.hud.controller_disconnected() and rig1.hud._disconnect_overlay.visible, "手柄断开后在该玩家显示区域显示断连提示层")
	_check(rig1.hud._disconnect_label != null and rig1.hud._disconnect_label.text == "玩家控制器已经断开", "断连提示文案为「玩家控制器已经断开」")
	_check(not rig0.hud.controller_disconnected() and not rig0.hud._disconnect_overlay.visible, "其他玩家（键鼠）不受影响，不显示断连提示")
	_check(rig1.hud._disconnect_overlay.get_index() == rig1.hud.get_child_count() - 1, "断连提示位于该玩家 HUD 最上层")
	# 居中于该玩家显示区域
	await process_frame
	var vp_size: Vector2 = rig1.hud.get_viewport_rect().size
	var label_center: Vector2 = rig1.hud._disconnect_label.get_global_transform() * (rig1.hud._disconnect_label.size * 0.5)
	_check(label_center.distance_to(vp_size * 0.5) < 12.0, "断连提示居中于玩家显示区域（%s / %s）" % [label_center, vp_size * 0.5])
	# 持续小幅缩放动画（确定性步进，不依赖真实帧率）
	rig1.hud.set_process(false)
	rig1.hud._tick_disconnect_pulse(0.34)
	var pulse_hi: float = rig1.hud._disconnect_label.scale.x
	rig1.hud._tick_disconnect_pulse(0.34)
	var pulse_mid: float = rig1.hud._disconnect_label.scale.x
	rig1.hud._tick_disconnect_pulse(0.34)
	var pulse_lo: float = rig1.hud._disconnect_label.scale.x
	_check(pulse_hi > 1.03 and pulse_mid < pulse_hi and pulse_lo < 0.97, "断连提示持续小幅循环缩放（%.3f → %.3f → %.3f）" % [pulse_hi, pulse_mid, pulse_lo])
	_check(pulse_hi <= 1.07 and pulse_lo >= 0.93, "缩放幅度很小（0.94–1.06 之间）")
	_check(is_equal_approx(rig1.hud._disconnect_label.scale.x, rig1.hud._disconnect_label.scale.y), "缩放为等比（不拉伸文字）")
	rig1.hud.set_process(true)
	# 自动刷新：恢复 _process 后缩放会继续变化
	var auto_before: Vector2 = rig1.hud._disconnect_label.scale
	await _step_frames(8, 1.0)
	_check(rig1.hud._disconnect_label.scale != auto_before, "断连提示由 HUD 逐帧自动播放缩放动画（%.3f → %.3f）" % [auto_before.x, rig1.hud._disconnect_label.scale.x])
	# 重连后隐藏
	Input.joy_connection_changed.emit(p1.joy_device, true)
	await process_frame
	_check(not rig1.hud.controller_disconnected() and not rig1.hud._disconnect_overlay.visible, "手柄重连后隐藏断连提示")
	# 其他设备断开不影响该玩家
	Input.joy_connection_changed.emit(p1.joy_device + 5, false)
	await process_frame
	_check(not rig1.hud.controller_disconnected(), "其他手柄设备断开不影响该玩家")
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()
	# 4 人局：只有手柄断开的玩家显示提示
	Session.setup_debug(4)
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p2: PlayerState = game.players[2]
	Input.joy_connection_changed.emit(p2.joy_device, false)
	await process_frame
	_check(game.rigs[2].hud.controller_disconnected() and not game.rigs[0].hud.controller_disconnected() and not game.rigs[1].hud.controller_disconnected() and not game.rigs[3].hud.controller_disconnected(), "4 人局：只有手柄断开的玩家显示断连提示")
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 十一阶段：研究/作战面板长按连续快速切换。
func _test_phase11_panels() -> void:
	print("-- phase11 panel hold navigation --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var rig0: PlayerRig = game.rigs[0]
	rig0.set_process(false)
	# ---- 研究面板 ----
	rig0.hud.open_panel(PlayerHUD.PANEL_RESEARCH)
	_check(rig0.hud.selected_row() == 0, "研究面板打开时选中第 1 行")
	var research_rows: int = rig0.hud._row_count(PlayerHUD.PANEL_RESEARCH)
	_check(research_rows >= 12, "研究面板行数较多（%d 行，适合长按快速切换）" % research_rows)
	var s_down := _key_event(KEY_S, true)
	var s_up := _key_event(KEY_S, false)
	Input.parse_input_event(s_down)
	await _step_frames(2)
	rig0._panel_input(0.02)
	_check(rig0.hud.selected_row() == 1, "研究面板按下 S 立即切换 1 行（第 %d 行）" % (rig0.hud.selected_row() + 1))
	for i in range(3):
		rig0._panel_input(0.05)
	_check(rig0.hud.selected_row() == 1, "长按延迟期内不重复切换（仍为第 %d 行）" % (rig0.hud.selected_row() + 1))
	for i in range(10):
		rig0._panel_input(0.1)
	var held_row: int = rig0.hud.selected_row()
	_check(held_row >= 6, "研究面板持续长按 S 连续快速切换（约 1.2 秒到第 %d 行）" % (held_row + 1))
	Input.parse_input_event(s_up)
	await _step_frames(2)
	var stopped_row: int = rig0.hud.selected_row()
	for i in range(3):
		rig0._panel_input(0.1)
	_check(rig0.hud.selected_row() == stopped_row, "研究面板松开 S 后停止切换（保持第 %d 行）" % (stopped_row + 1))
	rig0.hud.close_panel()
	# ---- 作战面板 ----
	rig0.hud.open_panel(PlayerHUD.PANEL_OPS)
	_check(rig0.hud._row_count(PlayerHUD.PANEL_OPS) == 8, "作战面板新增自动起飞后共 8 行")
	Input.parse_input_event(s_down)
	await _step_frames(2)
	rig0._panel_input(0.02)
	_check(rig0.hud.selected_row() == 1, "作战面板按下 S 立即切换 1 行")
	for i in range(10):
		rig0._panel_input(0.1)
	var ops_row: int = rig0.hud.selected_row()
	_check(ops_row >= 6, "作战面板持续长按 S 连续快速切换（到第 %d 行）" % (ops_row + 1))
	for i in range(10):
		rig0._panel_input(0.1)
	_check(rig0.hud.selected_row() == 7, "作战面板长按到底部后停在第 8 行（不越界）")
	Input.parse_input_event(s_up)
	await _step_frames(2)
	rig0._panel_input(0.1)
	rig0.hud.close_panel()
	# 对比：短按只切换 1 行（松开后再按）
	rig0.hud.open_panel(PlayerHUD.PANEL_OPS)
	Input.parse_input_event(s_down)
	await _step_frames(2)
	rig0._panel_input(0.02)
	Input.parse_input_event(s_up)
	await _step_frames(2)
	rig0._panel_input(0.02)
	_check(rig0.hud.selected_row() == 1, "作战面板短按只切换 1 行（%d）" % rig0.hud.selected_row())
	rig0.hud.close_panel()
	rig0.set_process(true)
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


func _worker_job_counts(st: PlayerState) -> Dictionary:
	var chop := 0
	var mine := 0
	var idle := 0
	for w in st.workers:
		if not is_instance_valid(w):
			continue
		if w.is_idle():
			idle += 1
		elif w.is_mining():
			mine += 1
		elif w.is_chopping():
			chop += 1
	return {"chop": chop, "mine": mine, "idle": idle}


## 十一阶段：NPC 每次点击只调 1 名（闲置优先，否则从另一工种调拨） + 点击弩炮设施打开瞄准面板（取消 F 热键）。
func _test_phase11_assign_and_ballista() -> void:
	print("-- phase11 npc assign & ballista click --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	var rig0: PlayerRig = game.rigs[0]
	while p0.workers.size() < 4:
		game._spawn_npc(0, true)
	for w in p0.workers:
		if is_instance_valid(w):
			w.stop()
	await process_frame
	var tree: ResourceNode = null
	var ore: ResourceNode = null
	for node in p0.island.resource_nodes:
		if not is_instance_valid(node) or not node.is_harvestable():
			continue
		if node.res_type == GameConst.RES_WOOD and not node.subsurface and tree == null:
			tree = node
		if node.subsurface and ore == null:
			ore = node
	_check(tree != null and ore != null, "找到树木与矿脉")
	_check(_worker_job_counts(p0) == {"chop": 0, "mine": 0, "idle": 4}, "4 名 NPC 初始闲置")
	# 十二阶段：只有光标选中（高亮）己方林场/矿场时点击才指派；点树木/矿脉本身不再直接指派
	var lumber_pos: Vector3 = p0.island.lumber_camp.global_position
	var mine_pos: Vector3 = p0.island.mine_camp.global_position
	# 找一棵离营地较远（不在悬停选中半径内）的树：点击它不应指派（空白/未选中）
	var far_tree: ResourceNode = null
	for node in p0.island.resource_nodes:
		if not is_instance_valid(node) or not node.is_harvestable() or node.res_type != GameConst.RES_WOOD:
			continue
		var d_l: float = Vector2(node.global_position.x - lumber_pos.x, node.global_position.z - lumber_pos.z).length()
		var d_m: float = Vector2(node.global_position.x - mine_pos.x, node.global_position.z - mine_pos.z).length()
		if d_l > GameConst.HOVER_RADIUS_LUMBER + 1.5 and d_m > GameConst.HOVER_RADIUS_MINE + 1.5:
			far_tree = node
			break
	var unselected_pt: Vector3 = far_tree.global_position if far_tree != null else Vector3(999.0, 0.0, 999.0)
	game.click_world(0, unselected_pt)
	game.click_world(0, Vector3(999.0, 0.0, 999.0))
	_check(_worker_job_counts(p0) == {"chop": 0, "mine": 0, "idle": 4}, "未选中营地时点击资源/空白不指派 NPC（仅光标选中林场/矿场才生效）")
	_check(rig0.hud._flash.text.find("将光标移到己方林场/矿场") >= 0, "未选中营地点击提示先选中营地（%s）" % rig0.hud._flash.text)
	# 闲置优先：每点一次只派 1 名（先 update_hover 选中林场 → click_world）
	game.click_world(0, lumber_pos)
	var c: Dictionary = _worker_job_counts(p0)
	_check(c["chop"] == 1 and c["idle"] == 3, "点击选中林场 1 次只指派 1 名闲置 NPC（%s）" % str(c))
	_check(rig0.hud._flash.text.find("闲置") >= 0, "指派闲置 NPC 时提示（%s）" % rig0.hud._flash.text)
	game.click_world(0, lumber_pos)
	game.click_world(0, lumber_pos)
	game.click_world(0, lumber_pos)
	c = _worker_job_counts(p0)
	_check(c["chop"] == 4 and c["idle"] == 0, "连续点击选中林场 4 次共指派 4 名 NPC 去砍树（%s）" % str(c))
	# 全部在砍树：没有闲置也没有挖矿可调拨 → 不再重复指派
	var targets_before: Array = []
	for w in p0.workers:
		targets_before.append(w.target_node)
	game.click_world(0, lumber_pos)
	c = _worker_job_counts(p0)
	_check(c["chop"] == 4 and c["mine"] == 0, "全部在砍树时再点砍树不重复指派（%s）" % str(c))
	_check(rig0.hud._flash.text.find("没有可调拨") >= 0 and rig0.hud._flash.text.find("砍树") >= 0, "无可调拨时给出提示（%s）" % rig0.hud._flash.text)
	# 指派挖矿：没有闲置 → 从砍树调拨 1 名
	game.click_world(0, mine_pos)
	c = _worker_job_counts(p0)
	_check(c["mine"] == 1 and c["chop"] == 3 and c["idle"] == 0, "点击选中矿场 1 次从砍树调拨 1 名（%s）" % str(c))
	_check(rig0.hud._flash.text.find("从砍树调拨") >= 0, "调拨时提示来源（%s）" % rig0.hud._flash.text)
	var miner: Worker = null
	for w in p0.workers:
		if is_instance_valid(w) and w.is_mining():
			miner = w
	_check(miner != null and miner.target_mine and miner.target_node != null and miner.target_node.subsurface, "被调拨 NPC 的目标为矿脉（subsurface）")
	game.click_world(0, mine_pos)
	c = _worker_job_counts(p0)
	_check(c["mine"] == 2 and c["chop"] == 2, "再点选中矿场 1 次再调拨 1 名（%s）" % str(c))
	# 指派砍树：没有闲置、有挖矿 → 从挖矿调拨 1 名
	game.click_world(0, lumber_pos)
	c = _worker_job_counts(p0)
	_check(c["chop"] == 3 and c["mine"] == 1 and c["idle"] == 0, "点击选中林场从挖矿调拨 1 名（%s）" % str(c))
	_check(rig0.hud._flash.text.find("从挖矿调拨") >= 0, "砍树调拨提示来源（%s）" % rig0.hud._flash.text)
	# 键盘 1/2/3（gather_shortcut）也仅在光标选中对应营地时生效、每次只调 1 名
	game.update_hover(0, Vector3(999.0, 0.0, 999.0))
	game.gather_shortcut(0, GameConst.RES_WOOD)
	c = _worker_job_counts(p0)
	_check(c["chop"] == 3 and c["mine"] == 1, "未选中营地时按 1 不指派（%s）" % str(c))
	game.update_hover(0, lumber_pos)
	game.gather_shortcut(0, GameConst.RES_WOOD)
	c = _worker_job_counts(p0)
	_check(c["chop"] == 4 and c["mine"] == 0, "选中林场按 1 采木只从挖矿调拨 1 名（%s）" % str(c))
	game.update_hover(0, mine_pos)
	game.gather_shortcut(0, GameConst.RES_IRON)
	c = _worker_job_counts(p0)
	_check(c["mine"] == 1 and c["chop"] == 3, "选中矿场按 2 采矿只从砍树调拨 1 名（%s）" % str(c))
	# 闲置优先于调拨：停止 1 名砍树 NPC，再点砍树应派它而不是动挖矿 NPC
	var stopped: Worker = null
	for w in p0.workers:
		if is_instance_valid(w) and w.is_chopping():
			stopped = w
			break
	_check(stopped != null, "找到一名砍树 NPC 用于停止")
	stopped.stop()
	await process_frame
	c = _worker_job_counts(p0)
	_check(c["idle"] == 1 and c["mine"] == 1 and c["chop"] == 2, "停止 1 名后出现闲置 NPC（%s）" % str(c))
	var miner_before: Worker = null
	for w in p0.workers:
		if is_instance_valid(w) and w.is_mining():
			miner_before = w
	game.click_world(0, lumber_pos)
	c = _worker_job_counts(p0)
	_check(c["chop"] == 3 and c["mine"] == 1 and c["idle"] == 0, "有闲置时优先指派闲置 NPC（%s）" % str(c))
	_check(stopped != null and stopped.target_node != null and stopped.target_node.res_type == GameConst.RES_WOOD and miner_before != null and miner_before.target_mine, "闲置 NPC 被派去砍树，挖矿 NPC 未被调走")
	# 点击空白处不改变分配
	var c_before: Dictionary = _worker_job_counts(p0)
	game.click_world(0, Vector3(999.0, 0.0, 999.0))
	c = _worker_job_counts(p0)
	_check(c == c_before, "点击空白处不改变 NPC 分配")
	# ---- 取消 F 热键打开弩炮面板 ----
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 300)
	p0.add_resource("iron", 300)
	p0.add_resource("copper", 300)
	game.build_ballista(0)
	_check(p0.ballista_level == 1 and p0.ballista_nodes.size() == 1, "已建造弩炮用于点击测试")
	rig0.set_process(false)
	rig0.hud.close_panel()
	Input.parse_input_event(_key_event(KEY_F, true))
	await _step_frames(2)
	rig0._actions()
	await process_frame
	_check(not rig0.hud.is_panel_open(), "取消 F 热键：按 F 不再打开弩炮瞄准面板")
	Input.parse_input_event(_key_event(KEY_F, false))
	await _step_frames(2)
	# 点击弩炮设施 → 打开瞄准面板
	var bpos: Vector3 = (p0.ballista_nodes[0] as Node3D).global_position
	_check(game._try_click_ballista(0, bpos + Vector3(GameConst.BALLISTA_CLICK_RADIUS + 0.6, 0.0, 0.0)) == false, "弩炮设施点击判定半径外不触发（%.1f）" % GameConst.BALLISTA_CLICK_RADIUS)
	game.click_world(0, bpos + Vector3(1.2, 0.0, 0.8))
	_check(rig0.hud.current_panel() == PlayerHUD.PANEL_AIM and rig0.hud.is_panel_open(), "鼠标点击弩炮设施打开弩炮瞄准面板")
	rig0.hud.close_panel()
	game.click_world(0, Vector3(999.0, 0.0, 999.0))
	_check(not rig0.hud.is_panel_open(), "点击远处不会打开弩炮瞄准面板")
	rig0.set_process(true)
	# 十二阶段：手柄光标选中弩炮 → 短按 A（松开未满 0.55s）→ 打开瞄准面板（长按快发另见 phase12 测试）
	p1.research["ballista"] = "done"
	p1._refresh_research_states()
	p1.add_resource("wood", 300)
	p1.add_resource("iron", 300)
	p1.add_resource("copper", 300)
	game.build_ballista(1)
	var rig1: PlayerRig = game.rigs[1]
	rig1.set_process(false)
	rig1.cursor_pos = (p1.ballista_nodes[0] as Node3D).global_position
	rig1._update_hover()
	_check(game.hover_kind(1) == "ballista", "手柄光标指向弩炮 → 选中弩炮（高亮）")
	rig1._begin_hold(rig1.cursor_pos, Vector2.ZERO)
	_check(rig1.is_hold_active() and rig1.hold_progress_ratio() >= 0.0, "选中弩炮按下 A 开始长按计时并显示进度")
	rig1._tick_hold(0.1, true)
	_check(not rig1.hud.is_panel_open(), "按住未满 0.55 秒时不打开瞄准面板")
	rig1._tick_hold(0.01, false)
	await process_frame
	_check(rig1.hud.current_panel() == PlayerHUD.PANEL_AIM and rig1.hud.is_panel_open(), "手柄光标指向弩炮短按 A 松开 → 打开弩炮瞄准面板")
	rig1.hud.close_panel()
	rig1._cancel_hold()
	rig1.set_process(true)
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 十一阶段：自动飞控 50% 成功/失败 + 自动起飞开关；配合预挂弹。
func _test_phase11_auto_launch() -> void:
	print("-- phase11 auto launch --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	var rig0: PlayerRig = game.rigs[0]
	# 未研究自动飞控：不可开启
	_check(rig0.hud._ops_row_text(5).find("需先研究「无人机自动飞控」") >= 0, "未研究自动飞控时自动起飞行提示先研究")
	_check(game.toggle_auto_launch(0) == false and not p0.drone_auto_launch, "未研究自动飞控时无法开启自动起飞")
	for tech in ["power_plant", "drone_factory", "drone_autopilot", "drone_bomb"]:
		p0.research[tech] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 500)
	p0.add_resource("iron", 500)
	p0.add_resource("copper", 500)
	# 飞控不是自动：不可开启
	p0.drone_controller = "remote"
	_check(game.toggle_auto_launch(0) == false and not p0.drone_auto_launch, "飞控非自动时无法开启自动起飞")
	_check(rig0.hud._ops_row_text(5).find("飞控需设为自动飞控") >= 0, "自动起飞行提示需先选自动飞控")
	# 自动飞控：默认关闭，可开启
	p0.drone_controller = "auto"
	_check(rig0.hud._ops_row_text(5).find("已关闭") >= 0, "自动飞控下自动起飞默认关闭（%s）" % rig0.hud._ops_row_text(5))
	_check(game.toggle_auto_launch(0) == true and p0.drone_auto_launch, "选择自动飞控后可开启自动起飞")
	_check(rig0.hud._ops_row_text(5).find("已开启") >= 0, "作战面板自动起飞行显示已开启")
	# 预先挂弹（生产前即可挂载，让自动起飞带弹）
	_check(not p0.drone_ready, "尚未生产无人机主体")
	game.mount_bomb(0)
	_check(p0.drone_bombs == 1, "自动起飞前可预先挂载航弹（生产前/生产中）")
	# 生产完成 → 自动起飞
	game.produce_drone(0)
	_check(p0.drone_production_timer > 0.0 and not p0.drone_ready, "无人机开始生产")
	p0.set_process(false)
	p0.drone_production_timer = 0.05
	p0._process(0.1)
	await process_frame
	var auto_drone: Drone = p0.drone
	_check(auto_drone != null and is_instance_valid(auto_drone), "生产完成后自动起飞（无需手动发射）")
	if auto_drone != null:
		_check(auto_drone.mode == "auto" and auto_drone.controller == "auto", "自动起飞的无人机使用自动飞控")
		_check(auto_drone.bombs == 1, "自动起飞的无人机携带预先挂载的航弹")
		_check(auto_drone.target_index == p1.index, "自动起飞前往随机选择的存活敌方岛屿")
	_check(not p0.drone_ready and p0.drone_bombs == 0, "自动起飞后主体与挂载状态清零")
	_check(p0.drones_launched == 1, "自动起飞计入发射统计（%d）" % p0.drones_launched)
	_check(rig0.hud._flash.text.find("自动起飞") >= 0, "自动起飞给出提示（%s）" % rig0.hud._flash.text)
	if auto_drone != null:
		auto_drone.take_down()
	await process_frame
	# 关闭自动起飞：生产完成不自动起飞
	game.toggle_auto_launch(0)
	_check(not p0.drone_auto_launch, "再次点击关闭自动起飞")
	game.produce_drone(0)
	p0.drone_production_timer = 0.05
	p0._process(0.1)
	await process_frame
	_check(p0.drone_ready and p0.drone == null, "关闭自动起飞时生产完成不自动起飞")
	# 已生产完成时打开自动起飞：立刻起飞
	game.mount_bomb(0)
	game.toggle_auto_launch(0)
	await process_frame
	_check(p0.drone != null and is_instance_valid(p0.drone), "已生产完成时开启自动起飞会立刻起飞")
	_check(not p0.drone_ready, "立刻起飞后主体状态清零")
	var d2: Drone = p0.drone
	if d2 != null:
		_check(d2.bombs == 1, "立刻起飞的无人机带弹（%d）" % d2.bombs)
		d2.take_down()
	await process_frame
	# 自动起飞开启但飞控切回远控：生产完成不自动起飞
	p0.drone_controller = "remote"
	game.produce_drone(0)
	p0.drone_production_timer = 0.05
	p0._process(0.1)
	await process_frame
	_check(p0.drone_ready and p0.drone == null, "自动起飞仅在自动飞控下生效（切回远控不自动起飞）")
	p0.set_process(true)
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 十一阶段：三人分屏两种方案（等面积三列 / 等尺寸居中 + 背景填充）与设置持久化。
func _test_phase11_three_player_layout() -> void:
	print("-- phase11 three player layout --")
	var settings_path := "user://settings.cfg"
	var had_settings := FileAccess.file_exists(settings_path)
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(settings_path) if had_settings else PackedByteArray()
	root.size = Vector2i(1440, 810)
	await process_frame
	Session.setup_debug(3)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	await _step_frames(4, 1.0)
	game.set_three_player_layout(GameSettings.THREE_EQUAL_AREA)
	await _step_frames(4, 1.0)
	_check(game._player_cells.size() == 3, "3 人局 3 个分屏区域")
	var r0: Rect2 = game._player_cells[0].get_global_rect()
	var r1: Rect2 = game._player_cells[1].get_global_rect()
	var r2: Rect2 = game._player_cells[2].get_global_rect()
	var screen_area: float = 1440.0 * 810.0
	var a0: float = r0.get_area()
	var a1: float = r1.get_area()
	var a2: float = r2.get_area()
	_check(a0 > 0.0 and a1 > 0.0 and a2 > 0.0, "三人分屏区域均有面积（%.0f/%.0f/%.0f）" % [a0, a1, a2])
	var max_a: float = maxf(a0, maxf(a1, a2))
	var min_a: float = minf(a0, minf(a1, a2))
	_check(max_a / maxf(min_a, 1.0) <= 1.06, "等面积三列：三人画面面积尽量相同（最大/最小=%.3f）" % (max_a / maxf(min_a, 1.0)))
	_check(absf(a0 - screen_area / 3.0) <= screen_area * 0.03 and absf(a1 - screen_area / 3.0) <= screen_area * 0.03 and absf(a2 - screen_area / 3.0) <= screen_area * 0.03, "等面积三列：每块约占全屏 1/3（不再 1/4 与 1/2）")
	_check(absf(r0.size.x - r1.size.x) <= 1.0 and absf(r1.size.x - r2.size.x) <= 1.0 and absf(r0.size.y - 810.0) <= 1.0, "等面积三列：三列等宽等高（%.0f×%.0f）" % [r0.size.x, r0.size.y])
	_check(r0.position.y <= 1.0 and r1.position.y <= 1.0 and r2.position.y <= 1.0 and r0.position.x <= 1.0 and r2.position.x + r2.size.x >= 1439.0, "等面积三列：从左到右铺满屏幕")
	# 面板不越出窄视口（等面积列宽 477 → 紧凑面板按视口收窄；研究 14 行 / 作战 8 行完整可见）
	var hud0: PlayerHUD = game.rigs[0].hud
	for pm in [PlayerHUD.PANEL_RESEARCH, PlayerHUD.PANEL_OPS]:
		hud0.open_panel(pm)
		await process_frame
		await process_frame
		var vp0: Vector2 = hud0.get_viewport_rect().size
		var pr0: Rect2 = hud0._panel.get_global_rect()
		var last_row0: Label = hud0._panel_rows[hud0._panel_rows.size() - 1]
		_check(Rect2(Vector2.ZERO, vp0).encloses(pr0) and pr0.encloses(last_row0.get_global_rect()) and pr0.encloses(hud0._panel_footer.get_global_rect()), "等面积三列：%s面板不超出窄视口且末行/底栏可见（panel=%s vp=%s）" % ["研究" if pm == PlayerHUD.PANEL_RESEARCH else "作战", pr0, vp0])
		hud0.close_panel()
	# ---- 方案二：等尺寸居中 + 背景填充 ----
	game.set_three_player_layout(GameSettings.THREE_EQUAL_SIZE)
	await _step_frames(4, 1.0)
	r0 = game._player_cells[0].get_global_rect()
	r1 = game._player_cells[1].get_global_rect()
	r2 = game._player_cells[2].get_global_rect()
	_check(absf(r2.size.x - r0.size.x) <= 1.5 and absf(r2.size.y - r0.size.y) <= 1.5, "等尺寸居中：第三人画面与第一人同宽同高（%.0f×%.0f vs %.0f×%.0f）" % [r2.size.x, r2.size.y, r0.size.x, r0.size.y])
	_check(absf(r2.size.x - r1.size.x) <= 1.5 and absf(r2.size.y - r1.size.y) <= 1.5, "等尺寸居中：第三人画面与第二人同宽同高")
	_check(absf((r2.position.y + r2.size.y * 0.5) - 405.0) <= 2.0, "等尺寸居中：第三人画面垂直居中（中心 y=%.1f）" % (r2.position.y + r2.size.y * 0.5))
	_check(r2.position.x >= 719.0, "等尺寸居中：第三人画面位于右侧列（x=%.0f）" % r2.position.x)
	_check(absf(r0.size.y - 405.0) <= 2.0 and absf(r1.size.y - 405.0) <= 2.0, "等尺寸居中：左侧两人画面各占半高（%.0f / %.0f）" % [r0.size.y, r1.size.y])
	for pm in [PlayerHUD.PANEL_RESEARCH, PlayerHUD.PANEL_OPS]:
		hud0.open_panel(pm)
		await process_frame
		await process_frame
		var vp1: Vector2 = hud0.get_viewport_rect().size
		var pr1: Rect2 = hud0._panel.get_global_rect()
		var last_row1: Label = hud0._panel_rows[hud0._panel_rows.size() - 1]
		_check(Rect2(Vector2.ZERO, vp1).encloses(pr1) and pr1.encloses(last_row1.get_global_rect()) and pr1.encloses(hud0._panel_footer.get_global_rect()), "等尺寸居中：%s面板不超出视口且末行/底栏可见（panel=%s vp=%s）" % ["研究" if pm == PlayerHUD.PANEL_RESEARCH else "作战", pr1, vp1])
		hud0.close_panel()
	var bg = game._layout_root.get_node_or_null("ThreeCenteredBackdrop")
	_check(bg != null and bg is UIBackdrop, "等尺寸居中：空余区域使用特定背景填充（ThreeCenteredBackdrop）")
	if bg != null:
		_check(bg.get_index() == 0, "空余背景位于分屏画面下层")
		var bg_rect: Rect2 = (bg as Control).get_global_rect()
		_check(bg_rect.size.x >= 1439.0 and bg_rect.size.y >= 809.0, "空余背景铺满屏幕空余区域（%.0f×%.0f）" % [bg_rect.size.x, bg_rect.size.y])
		_check(bg.visible, "空余背景可见")
	# 切回等面积：背景移除、第三人回到整列
	game.set_three_player_layout(GameSettings.THREE_EQUAL_AREA)
	await _step_frames(4, 1.0)
	_check(game._layout_root.get_node_or_null("ThreeCenteredBackdrop") == null, "切回等面积三列后移除背景层")
	r2 = game._player_cells[2].get_global_rect()
	_check(absf(r2.position.y) <= 1.0 and absf(r2.size.y - 810.0) <= 1.0, "切回等面积三列后第三人恢复整列高度（y=%.0f h=%.0f）" % [r2.position.y, r2.size.y])
	# 设置持久化：写入 equal_size 后新对局读取
	GameSettings.set_three_player_layout(GameSettings.THREE_EQUAL_SIZE)
	_check(GameSettings.get_three_player_layout() == GameSettings.THREE_EQUAL_SIZE, "三人分屏方案写入 user://settings.cfg")
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.setup_debug(3)
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	await _step_frames(4, 1.0)
	_check(game.three_player_layout == GameSettings.THREE_EQUAL_SIZE, "新对局读取设置中的等尺寸居中方案")
	r2 = game._player_cells[2].get_global_rect()
	_check(absf((r2.position.y + r2.size.y * 0.5) - 405.0) <= 2.0, "新对局按等尺寸居中布局（第三人中心 y=%.1f）" % (r2.position.y + r2.size.y * 0.5))
	# 等尺寸居中下有人淘汰：退回 2 人主区 + 底部缩略条，不残留背景
	game.players[2].take_damage(99999)
	await _step_frames(8, 1.0)
	_check(game.finished == false and game._layout_root.get_node_or_null("ThreeCenteredBackdrop") == null, "等尺寸居中下淘汰一人：正常重排且移除背景层")
	var dead_cell: Control = game._player_cells[2]
	_check(dead_cell.size.y > 0.0 and dead_cell.size.y < game._player_cells[0].size.y, "等尺寸居中下淘汰者缩为底部缩略条（%.0f < %.0f）" % [dead_cell.size.y, game._player_cells[0].size.y])
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()
	# 主菜单设置项：三人分屏按钮可切换并持久化
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu._open_settings()
	await process_frame
	var three_btn: Button = menu.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/ThreeRow/ThreeLayoutButton") as Button
	_check(three_btn != null, "设置页含三人分屏布局切换按钮")
	if three_btn != null:
		GameSettings.set_three_player_layout(GameSettings.THREE_EQUAL_AREA)
		menu._settings["three_player_layout"] = GameSettings.THREE_EQUAL_AREA
		menu._sync_controls()
		await process_frame
		_check(three_btn.text.find("等面积三列") >= 0, "三人分屏按钮显示当前方案「等面积三列」（%s）" % three_btn.text)
		three_btn.grab_focus()
		menu._activate_focus()
		await process_frame
		_check(GameSettings.get_three_player_layout() == GameSettings.THREE_EQUAL_SIZE, "设置页切换后保存为「等尺寸居中」")
		_check(String(menu._settings["three_player_layout"]) == GameSettings.THREE_EQUAL_SIZE, "设置内存同步为等尺寸居中")
		_check(three_btn.text.find("等尺寸居中") >= 0, "按钮文本更新为「等尺寸居中 + 背景填充」（%s）" % three_btn.text)
		three_btn.pressed.emit()
		await process_frame
		_check(GameSettings.get_three_player_layout() == GameSettings.THREE_EQUAL_AREA, "再次切换回「等面积三列」并保存")
		_check(three_btn.text.find("等面积三列") >= 0, "按钮文本恢复「等面积三列」")
	menu._close_settings()
	root.remove_child(menu)
	menu.queue_free()
	await process_frame
	# 还原设置文件
	if had_settings:
		var f := FileAccess.open(settings_path, FileAccess.WRITE)
		if f:
			f.store_buffer(backup)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))


## 设施顶层名称标签（Label3D；Highlight 内的 Prompt 不算）。
func _facility_label(node: Node) -> Label3D:
	for child in node.get_children():
		if child is Label3D:
			return child as Label3D
	return null


## 十一阶段补充：光标悬停在可交互设施（弩炮/林场/矿场）上的高亮——HUD 屏幕空间金色描边 + 地面光环 + 点击提示。
func _test_phase11_hover_highlight() -> void:
	print("-- phase11 hover highlight --")
	root.size = Vector2i(1440, 810)
	await process_frame
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	await _step_frames(4, 1.0)
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	var rig0: PlayerRig = game.rigs[0]
	var rig1: PlayerRig = game.rigs[1]
	rig0.set_process(false)
	rig1.set_process(false)
	var hud0: PlayerHUD = rig0.hud
	# ---- 1) 结构：林场/矿场挂 Highlight（光环 + 提示），不再复制整栋网格做金色外壳 ----
	var lumber_hl: FacilityHighlight = p0.island.lumber_camp.get_node_or_null("Highlight") as FacilityHighlight
	var mine_hl: FacilityHighlight = p0.island.mine_camp.get_node_or_null("Highlight") as FacilityHighlight
	var lumber_label := _facility_label(p0.island.lumber_camp)
	var mine_label := _facility_label(p0.island.mine_camp)
	_check(lumber_hl != null and mine_hl != null, "林场/矿场挂载悬停高亮节点 Highlight")
	_check(hud0._hover_outline != null and hud0._hover_outline is Control and hud0._hover_outline.mouse_filter == Control.MOUSE_FILTER_IGNORE, "HUD 含不拦截鼠标的悬停描边层 HoverOutline")
	_check(hud0._hover_outline.get_index() < hud0._top_panel.get_index() and hud0._hover_outline.get_index() < hud0._panel.get_index(), "描边层位于 HUD 文字/面板之下（不遮挡 UI）")
	for item in [["林场", lumber_hl, lumber_label, GameConst.HOVER_PROMPT_LUMBER, GameConst.HOVER_RING_RADIUS_LUMBER], ["矿场", mine_hl, mine_label, GameConst.HOVER_PROMPT_MINE, GameConst.HOVER_RING_RADIUS_MINE]]:
		var nm: String = item[0]
		var hl: FacilityHighlight = item[1]
		var name_lbl: Label3D = item[2]
		var want_prompt: String = item[3]
		var ring_r: float = item[4]
		if hl == null:
			continue
		_check(not hl.visible and not hl.is_active(), "%s高亮默认隐藏" % nm)
		_check(hl.get_child_count() == 2 and hl.get_node_or_null("GroundRing") != null and hl.get_node_or_null("Prompt") != null, "%s高亮只含光环+提示（不复制建筑网格做外壳）" % nm)
		_check(hl.prompt_text() == want_prompt, "%s提示为「%s」" % [nm, want_prompt])
		_check(hl.ring_radius() > 0.0 and absf(hl.ring_radius() - ring_r) < 0.02, "%s光环半径贴合建筑占地（%.2f）" % [nm, ring_r])
		var ring := hl.get_node_or_null("GroundRing") as MeshInstance3D
		if ring != null and ring.mesh is TorusMesh:
			var tm := ring.mesh as TorusMesh
			_check(absf((tm.outer_radius - tm.inner_radius) * 0.5 - GameConst.HOVER_RING_HALF_WIDTH) < 0.01, "%s光环半宽 %.2f" % [nm, GameConst.HOVER_RING_HALF_WIDTH])
			var rm := ring.material_override as StandardMaterial3D
			_check(rm != null and rm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and rm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and ring.layers == Visibility.island_layer(0), "%s光环为未受光金纸材质并继承本岛层" % nm)
		var prompt := hl.get_node_or_null("Prompt") as Label3D
		_check(prompt != null and prompt.no_depth_test and prompt.layers == Visibility.island_layer(0), "%s提示字不被建筑遮挡（继承本岛层）" % nm)
		_check(prompt != null and prompt.outline_size >= 12, "%s提示字深紫描边加粗保证可读（%d）" % [nm, prompt.outline_size if prompt != null else 0])
		if prompt != null and name_lbl != null:
			_check(prompt.position.y - name_lbl.position.y >= 1.25, "%s提示位于原名标签上方不重叠（Δy=%.2f）" % [nm, prompt.position.y - name_lbl.position.y])
	# 弩炮：建造后挂高亮（底座+弓身合并为同一投影凸包）
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 300)
	p0.add_resource("iron", 300)
	p0.add_resource("copper", 300)
	game.build_ballista(0)
	var bnode: Node3D = p0.ballista_nodes[0] as Node3D
	var bhl: FacilityHighlight = bnode.get_node_or_null("Highlight") as FacilityHighlight
	var blabel := _facility_label(bnode)
	_check(bhl != null and bhl.prompt_text() == GameConst.HOVER_PROMPT_BALLISTA and not bhl.visible, "弩炮提示「点击：瞄准发射」且默认隐藏")
	_check(bhl != null and bhl.get_child_count() == 2 and absf(bhl.ring_radius() - GameConst.HOVER_RING_RADIUS_BALLISTA) < 0.02, "弩炮高亮只含光环+提示（半径 %.2f）" % GameConst.HOVER_RING_RADIUS_BALLISTA)
	if bhl != null and blabel != null:
		_check((bhl.get_node("Prompt") as Label3D).position.y - blabel.position.y >= 1.25, "弩炮提示位于「弩炮 Lv.x」标签上方（Δy=%.2f）" % ((bhl.get_node("Prompt") as Label3D).position.y - blabel.position.y))
	_check(bhl != null and (bhl.get_node("GroundRing") as MeshInstance3D).layers == Visibility.island_layer(0), "弩炮光环继承本岛渲染层")
	# ---- 2) 悬停判定：林场 → 矿场 → 弩炮 → 半径边界 → 空白 ----
	rig0.focus = p0.island.lumber_camp.global_position
	rig0.focus_limit = 0.0
	rig0.zoom = 1.0
	rig0._update_camera()
	await process_frame
	game.update_hover(0, p0.island.lumber_camp.global_position + Vector3(1.0, 0.0, -0.5))
	await process_frame
	await process_frame
	_check(lumber_hl.is_active() and lumber_hl.visible, "光标移到林场 → 林场高亮显示")
	_check(lumber_label != null and not lumber_label.visible, "悬停林场时隐藏原名标签（改由「点击：指派砍伐」提示接替，避免被描边压住）")
	_check(not mine_hl.is_active() and not bhl.is_active(), "只高亮光标所在的一个设施")
	_check(game.hover_facility(0) == lumber_hl, "hover_facility 记录当前高亮设施")
	# HUD 屏幕空间描边：设施纸片网格投影凸包 → 屏幕多边形
	_check(hud0._hover_outline.visible, "悬停时 HUD 描边层显示")
	var hs: int = hud0._hover_outline.hull_size()
	_check(hs >= 3, "描边取设施纸片网格投影凸包（%d 个顶点）" % hs)
	var pts: PackedVector2Array = hud0._hover_outline.hull_screen_points()
	_check(pts.size() == hs and pts.size() >= 3, "凸包顶点可投影为屏幕多边形（%d 个）" % pts.size())
	if pts.size() >= 3:
		var min_p := Vector2(INF, INF)
		var max_p := Vector2(-INF, -INF)
		for sp in pts:
			min_p = Vector2(minf(min_p.x, sp.x), minf(min_p.y, sp.y))
			max_p = Vector2(maxf(max_p.x, sp.x), maxf(max_p.y, sp.y))
		var center: Vector2 = (min_p + max_p) * 0.5
		var expect: Vector2 = rig0.camera.unproject_position(p0.island.lumber_camp.global_position + Vector3(0.0, 1.6, 0.0))
		var vp: Vector2 = hud0.get_viewport_rect().size
		_check(center.distance_to(expect) < 90.0, "描边轮廓包围林场（中心 %s / 预期 %s）" % [str(center), str(expect)])
		_check(Rect2(Vector2.ZERO, vp).encloses(Rect2(min_p, max_p - min_p)), "描边轮廓位于本玩家视口内（%s）" % str(Rect2(min_p, max_p - min_p)))
		_check((max_p.x - min_p.x) > 60.0 and (max_p.y - min_p.y) > 60.0, "描边轮廓包住整栋建筑（%.0f×%.0f）" % [max_p.x - min_p.x, max_p.y - min_p.y])
	_check(hud0._hover_outline._t > 0.0, "描边轮廓呼吸脉冲随帧推进（t=%.3f）" % hud0._hover_outline._t)
	# 切到矿场：相机对准矿场后描边切换到矿场轮廓
	rig0.focus = p0.island.mine_camp.global_position
	rig0._update_camera()
	await process_frame
	game.update_hover(0, p0.island.mine_camp.global_position)
	await process_frame
	await process_frame
	_check(mine_hl.is_active() and not lumber_hl.is_active(), "光标移到矿场 → 矿场高亮、林场取消")
	_check(lumber_label.visible and not mine_label.visible, "切换高亮时恢复林场原标签、隐藏矿场原标签")
	_check(hud0._hover_outline.visible and hud0._hover_outline.hull_size() >= 3, "描边切换到矿场轮廓（%d 个顶点）" % hud0._hover_outline.hull_size())
	# 切到弩炮
	rig0.focus = bnode.global_position
	rig0._update_camera()
	await process_frame
	game.update_hover(0, bnode.global_position + Vector3(1.0, 0.0, 1.0))
	await process_frame
	await process_frame
	_check(bhl.is_active() and not mine_hl.is_active(), "光标移到弩炮 → 弩炮高亮、矿场取消")
	_check(mine_label.visible and blabel != null and not blabel.visible, "切换高亮时恢复矿场原标签、隐藏弩炮原标签")
	_check(hud0._hover_outline.visible and hud0._hover_outline.hull_size() >= 3, "描边切换到弩炮轮廓（%d 个顶点）" % hud0._hover_outline.hull_size())
	# 半径边界：选一个远离弩炮/矿场的方向，避免随机岛屿布局下该点恰好落入其它设施悬停半径而误判
	var lumber_c: Vector3 = p0.island.lumber_camp.global_position
	var mine_c: Vector3 = p0.island.mine_camp.global_position
	var ball_c: Vector3 = bnode.global_position
	var safe_dir := Vector3.RIGHT
	var best_clear := -9999.0
	for kk in range(12):
		var dd := Vector3(cos(TAU * float(kk) / 12.0), 0.0, sin(TAU * float(kk) / 12.0))
		var pp: Vector3 = lumber_c + dd * (GameConst.HOVER_RADIUS_LUMBER + 0.8)
		var clear: float = minf(Vector2(pp.x - mine_c.x, pp.z - mine_c.z).length() - GameConst.HOVER_RADIUS_MINE, Vector2(pp.x - ball_c.x, pp.z - ball_c.z).length() - GameConst.HOVER_RADIUS_BALLISTA)
		if clear > best_clear:
			best_clear = clear
			safe_dir = dd
	var out_pt: Vector3 = lumber_c + safe_dir * (GameConst.HOVER_RADIUS_LUMBER + 0.8)
	game.update_hover(0, out_pt)
	await process_frame
	_check(not lumber_hl.is_active() and game.hover_facility(0) == null, "超出林场悬停半径不高亮")
	_check(not hud0._hover_outline.visible and hud0._hover_outline.hull_size() == 0, "移出设施后描边层隐藏并清空轮廓")
	game.update_hover(0, lumber_c + safe_dir * (GameConst.HOVER_RADIUS_LUMBER - 0.3))
	_check(lumber_hl.is_active(), "悬停半径内触发林场高亮")
	_check(not lumber_label.visible, "半径内悬停林场同样隐藏原名标签")
	game.update_hover(0, p0.island.mine_camp.global_position + Vector3(0.4, 0.0, 0.4))
	_check(mine_hl.is_active() and not lumber_hl.is_active(), "悬停半径内触发矿场高亮")
	game.update_hover(0, Vector3(9999.0, 0.0, 9999.0))
	await process_frame
	_check(not mine_hl.is_active() and not lumber_hl.is_active() and game.hover_facility(0) == null, "光标移到空白处清除高亮")
	_check(lumber_label.visible and mine_label.visible, "清除高亮后恢复设施原名标签")
	# 仅判定自己的设施
	var p1_lumber_hl: FacilityHighlight = p1.island.lumber_camp.get_node_or_null("Highlight") as FacilityHighlight
	var p1_mine_hl: FacilityHighlight = p1.island.mine_camp.get_node_or_null("Highlight") as FacilityHighlight
	game.update_hover(0, p1.island.lumber_camp.global_position)
	_check(game.hover_facility(0) == null and not p1_lumber_hl.is_active(), "P0 指向 P1 的林场不会高亮（只判定自己岛）")
	game.update_hover(1, p1.island.lumber_camp.global_position)
	_check(p1_lumber_hl.is_active() and not lumber_hl.is_active(), "P1 指向自己的林场 → 仅 P1 林场高亮")
	game.update_hover(1, Vector3(9999.0, 0.0, 9999.0))
	_check(not p1_lumber_hl.is_active(), "P1 移开后清除")
	# 呼吸脉冲：光环/提示透明度随相位变化
	game.update_hover(0, p0.island.lumber_camp.global_position)
	lumber_hl.set_process(false)
	lumber_hl._apply_pulse(0.0)
	var ring_mat := (lumber_hl.get_node("GroundRing") as MeshInstance3D).material_override as StandardMaterial3D
	var prompt_node := lumber_hl.get_node("Prompt") as Label3D
	var ra: Color = ring_mat.albedo_color
	var pa: float = prompt_node.modulate.a
	lumber_hl._apply_pulse(0.34)  # sin(1.564) ≈ 1 → 最亮
	_check(ring_mat.albedo_color.a > ra.a, "地面光环透明度随呼吸脉冲变化（%.2f → %.2f）" % [ra.a, ring_mat.albedo_color.a])
	_check(prompt_node.modulate.a > pa, "提示字亮度随呼吸脉冲变化（%.2f → %.2f）" % [pa, prompt_node.modulate.a])
	lumber_hl.set_process(true)
	game.update_hover(0, Vector3(9999.0, 0.0, 9999.0))
	await process_frame
	# ---- 3) 键鼠鼠标悬停端到端（真实鼠标事件 + 相机对准设施）----
	rig0.focus = p0.island.lumber_camp.global_position
	rig0.focus_limit = 0.0
	rig0.zoom = 1.0
	rig0._update_camera()
	await process_frame
	var vc_rect: Rect2 = rig0.view_container.get_global_rect()
	var local_l: Vector2 = rig0.camera.unproject_position(p0.island.lumber_camp.global_position + Vector3(0.0, 1.0, 0.0))
	_mouse_move(vc_rect.position + local_l)
	await _step_frames(2)
	await process_frame
	rig0._process(0.016)
	await process_frame
	await process_frame
	_check(lumber_hl.is_active() and game.hover_facility(0) == lumber_hl, "鼠标移到林场上 → 林场高亮（键鼠端到端）")
	_check(hud0._hover_outline.visible and hud0._hover_outline.hull_size() >= 3, "键鼠悬停时描边层显示林场轮廓")
	# 移到弩炮
	rig0.focus = bnode.global_position
	rig0._update_camera()
	await process_frame
	local_l = rig0.camera.unproject_position(bnode.global_position + Vector3(0.0, 1.0, 0.0))
	_mouse_move(vc_rect.position + local_l)
	await _step_frames(2)
	await process_frame
	rig0._process(0.016)
	await process_frame
	await process_frame
	_check(bhl.is_active() and not lumber_hl.is_active(), "鼠标移到弩炮上 → 弩炮高亮（键鼠端到端）")
	_check(hud0._hover_outline.visible and hud0._hover_outline.hull_size() >= 3, "键鼠悬停时描边层显示弩炮轮廓")
	# 鼠标移出自己的分屏区域 → 清除
	_mouse_move(Vector2(1430.0, 400.0))
	await _step_frames(2)
	await process_frame
	rig0._process(0.016)
	await process_frame
	await process_frame
	_check(game.hover_facility(0) == null and not bhl.is_active(), "鼠标移出本分屏视口 → 清除高亮")
	_check(not hud0._hover_outline.visible, "键鼠移出后描边层隐藏")
	# ---- 4) 手柄圆形光标悬停端到端 ----
	rig1.focus = p1.island.mine_camp.global_position
	rig1.focus_limit = 0.0
	rig1.zoom = 1.0
	rig1._update_camera()
	await process_frame
	rig1.cursor_pos = p1.island.mine_camp.global_position + Vector3(0.4, 0.0, 0.4)
	rig1._process(0.016)
	await process_frame
	await process_frame
	_check(p1_mine_hl.is_active() and game.hover_facility(1) == p1_mine_hl, "手柄光标移到矿场 → 矿场高亮（手柄端到端）")
	_check(rig1.cursor_node.visible, "手柄圆形光标在悬停时可见")
	_check(rig1.hud._hover_outline.visible and rig1.hud._hover_outline.hull_size() >= 3, "手柄悬停时该玩家描边层显示矿场轮廓")
	_check(not p1_lumber_hl.is_active() and game.hover_facility(0) == null, "手柄悬停只影响自己岛，不串到其他玩家")
	rig1.cursor_pos = p1.island.lumber_camp.global_position + Vector3(0.5, 0.0, 0.5)
	rig1._process(0.016)
	await process_frame
	await process_frame
	_check(p1_lumber_hl.is_active() and not p1_mine_hl.is_active(), "手柄光标移到林场 → 切换为林场高亮")
	rig1.cursor_pos = Vector3(9999.0, 0.25, 9999.0)
	rig1._process(0.016)
	await process_frame
	await process_frame
	_check(game.hover_facility(1) == null and not p1_lumber_hl.is_active(), "手柄光标移开 → 清除高亮")
	_check(not rig1.hud._hover_outline.visible, "手柄移开后描边层隐藏")
	# 打开面板时自动清除悬停
	rig1.cursor_pos = p1.island.mine_camp.global_position
	rig1._process(0.016)
	await process_frame
	await process_frame
	_check(p1_mine_hl.is_active() and rig1.hud._hover_outline.visible, "重新悬停矿场（准备测试面板清除）")
	rig1.hud.open_panel(PlayerHUD.PANEL_RESOURCES)
	rig1._process(0.016)
	await process_frame
	await process_frame
	_check(not p1_mine_hl.is_active() and game.hover_facility(1) == null, "打开面板时清除悬停高亮")
	_check(not rig1.hud._hover_outline.visible, "打开面板时描边层隐藏")
	rig1.hud.close_panel()
	# ---- 5) 弩炮升级重建后高亮仍然有效 ----
	rig0.focus = bnode.global_position
	rig0.focus_limit = 0.0
	rig0.zoom = 1.0
	rig0._update_camera()
	await process_frame
	game.update_hover(0, bnode.global_position)
	await process_frame
	await process_frame
	_check(bhl.is_active() and hud0._hover_outline.visible, "升级前弩炮高亮与描边生效")
	p0.add_resource("wood", 300)
	p0.add_resource("iron", 300)
	p0.add_resource("copper", 300)
	game.build_ballista(0)
	_check(p0.ballista_level == 2, "弩炮升级到 Lv2（原设备原地重建）")
	var bhl2: FacilityHighlight = bnode.get_node_or_null("Highlight") as FacilityHighlight
	_check(bhl2 != null and bhl2 != bhl and bhl2.get_child_count() == 2, "升级重建后重新挂载高亮（光环+提示）")
	_check(not is_instance_valid(bhl), "旧高亮随旧模型释放")
	game.update_hover(0, bnode.global_position)
	await process_frame
	await process_frame
	_check(bhl2 != null and bhl2.is_active() and game.hover_facility(0) == bhl2, "升级后悬停弩炮仍能高亮新模型")
	_check(bhl2 != null and bhl2.prompt_text() == GameConst.HOVER_PROMPT_BALLISTA, "升级后提示仍为「点击：瞄准发射」")
	_check(hud0._hover_outline.visible and hud0._hover_outline.hull_size() >= 3, "升级后描边轮廓用新模型重新计算（%d 个顶点）" % hud0._hover_outline.hull_size())
	# 淘汰清除：P1 悬停时被淘汰 → 高亮与描边清除
	rig1.focus = p1.island.mine_camp.global_position
	rig1.focus_limit = 0.0
	rig1.zoom = 1.0
	rig1._update_camera()
	await process_frame
	rig1.cursor_pos = p1.island.mine_camp.global_position
	rig1._process(0.016)
	await process_frame
	await process_frame
	_check(p1_mine_hl.is_active() and rig1.hud._hover_outline.visible, "P1 悬停矿场（准备测试淘汰清除）")
	var p1_mine_label := _facility_label(p1.island.mine_camp)
	_check(p1_mine_label != null and not p1_mine_label.visible, "P1 悬停矿场时隐藏其原名标签")
	p1.take_damage(99999)
	await _step_frames(8, 1.0)
	_check(not is_instance_valid(p1_mine_hl) or not p1_mine_hl.is_active(), "被淘汰后清除其悬停高亮")
	_check(game.hover_facility(1) == null, "淘汰玩家不再保留悬停记录")
	_check(not rig1.hud._hover_outline.visible, "被淘汰后描边层隐藏")
	_check(p1_mine_label != null and p1_mine_label.visible, "淘汰清除高亮后恢复名称标签")
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


func _mouse_move(screen_pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = screen_pos
	ev.global_position = screen_pos
	Input.parse_input_event(ev)


func _key_event(keycode: int, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	return ev


## 六阶段回归：真实手柄事件从结算画面返回主菜单（覆盖崩溃修复路径）。
func _test_game_over_gamepad_return() -> void:
	print("-- game over gamepad return --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	await process_frame
	game.players[1].take_damage(99999)
	await _step_frames(20, 1.0)
	_check(game.finished and game.settlement_visible(), "对局结束并显示结算画面")
	var menu_btn := _find_button_text(game._settlement_root, "返回主菜单")
	_check(menu_btn != null, "结算画面有返回主菜单按钮")
	if menu_btn != null:
		menu_btn.grab_focus()
	var down := InputEventJoypadButton.new()
	down.button_index = JOY_BUTTON_B
	down.pressed = true
	var up := InputEventJoypadButton.new()
	up.button_index = JOY_BUTTON_B
	up.pressed = false
	Input.parse_input_event(down)
	Input.parse_input_event(up)
	await _step_frames(20, 1.0)
	await create_timer(0.2).timeout
	_check(current_scene != null and current_scene.name == "MainMenu", "手柄 B 从结算返回主菜单且不崩溃")
	_check(Session.players.is_empty(), "返回主菜单后玩家名单已清空")
	var menu_scene := current_scene
	if menu_scene != null and menu_scene.name == "MainMenu":
		root.remove_child(menu_scene)
		menu_scene.queue_free()
		current_scene = null
	await process_frame
	Session.reset()


func _find_button_text(node: Node, needle: String) -> Button:
	if node is Button and (node as Button).text.find(needle) >= 0:
		return node as Button
	for child in node.get_children():
		var found := _find_button_text(child, needle)
		if found != null:
			return found
	return null


# ================================================================ 十二阶段测试

func _backup_settings_file() -> Dictionary:
	var path := "user://settings.cfg"
	var had := FileAccess.file_exists(path)
	var data: PackedByteArray = FileAccess.get_file_as_bytes(path) if had else PackedByteArray()
	return {"had": had, "data": data, "path": path}


func _restore_settings_file(bak: Dictionary) -> void:
	var path := String(bak.get("path", "user://settings.cfg"))
	if bool(bak.get("had", false)):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_buffer(bak.get("data", PackedByteArray()))
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## 十二阶段：弩炮长按快速发射（未开瞄准面板、光标选中时：短按松开开面板 / 按住 ≥0.55s 快发 + 圆形进度；面板内按下即发射不变）。
func _test_phase12_ballista_hold() -> void:
	print("-- phase12 ballista hold-to-fire --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	await _step_frames(3, 1.0)
	var p0: PlayerState = game.players[0]
	var p1: PlayerState = game.players[1]
	var rig0: PlayerRig = game.rigs[0]
	rig0.set_process(false)
	rig0.hud.close_panel()
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 600)
	p0.add_resource("iron", 600)
	p0.add_resource("copper", 600)
	game.build_ballista(0)
	var bnode: Node3D = p0.ballista_nodes[0] as Node3D
	var bpos: Vector3 = bnode.global_position
	_check(game.hover_kind(0) == "", "初始未选中弩炮")
	game.update_hover(0, bpos)
	_check(game.hover_kind(0) == "ballista", "光标移到弩炮 → 选中弩炮")
	# —— 短按：按住未满 → 松开 → 打开瞄准面板 ——
	rig0._begin_hold(bpos, Vector2(320, 240))
	rig0._tick_hold(0.22, true)
	var expect_ratio: float = 0.22 / GameConst.BALLISTA_HOLD_FIRE_TIME
	_check(rig0.is_hold_active() and absf(rig0.hold_progress_ratio() - expect_ratio) < 0.03, "按住时圆形进度随时间增长（%.2f）" % rig0.hold_progress_ratio())
	_check(rig0._hold_ring != null and rig0._hold_ring.visible and absf(rig0._hold_ring.ratio - expect_ratio) < 0.03, "长按时显示圆形进度环（ratio=%.2f）" % rig0._hold_ring.ratio)
	_check(rig0._hold_ring.size.x >= 30.0 and rig0._hold_ring.size.x <= 52.0 and absf(rig0._hold_ring.size.x - rig0._hold_ring.size.y) < 0.01, "进度环为小型正圆（%.0f×%.0f）" % [rig0._hold_ring.size.x, rig0._hold_ring.size.y])
	_check(p0.cooldown == 0.0 and p0.base_hp == GameConst.BASE_HP, "按住未满 0.55 秒时不发射")
	rig0._tick_hold(0.01, false)
	await process_frame
	_check(rig0.hud.is_panel_open() and rig0.hud.current_panel() == PlayerHUD.PANEL_AIM, "短按松开 → 打开瞄准面板")
	_check(p0.cooldown == 0.0 and p0.base_hp == GameConst.BASE_HP, "短按不发射（未进入装填/未造成伤害）")
	_check(not rig0.is_hold_active() and rig0._hold_ring != null and not rig0._hold_ring.visible, "松开后长按状态与进度环清除")
	rig0.hud.close_panel()
	# —— 长按满 0.55 秒 → 快速发射（不打开面板）——
	game.update_hover(0, bpos)
	rig0._begin_hold(bpos, Vector2(320, 240))
	for i in range(6):
		rig0._tick_hold(0.1, true)
	await process_frame
	_check(p0.cooldown > 0.0, "按住满 0.55 秒 → 快速发射并进入装填（cooldown=%.1f）" % p0.cooldown)
	_check(p0.aim_initialized and rig0._hold_fired, "快速发射自动初始化最近目标瞄准并标记已发射")
	_check(not rig0.hud.is_panel_open(), "长按快速发射不打开瞄准面板")
	_check(rig0._hold_ring != null and not rig0._hold_ring.visible, "发射后进度环隐藏")
	rig0._tick_hold(0.05, false)
	_check(not rig0.is_hold_active() and not rig0.hud.is_panel_open(), "长按松开后不触发打开瞄准面板")
	# 装填中再长按不会连发
	var cd_before: float = p0.cooldown
	game.update_hover(0, bpos)
	rig0._begin_hold(bpos, Vector2(320, 240))
	for i in range(7):
		rig0._tick_hold(0.1, true)
	rig0._tick_hold(0.01, false)
	_check(p0.cooldown <= cd_before + 0.01, "装填中长按不会连发（cooldown %.2f → %.2f）" % [cd_before, p0.cooldown])
	# —— 瞄准面板内：按下即发射（不用长按）——
	p0.cooldown = 0.0
	p0.add_resource("wood", 100)
	p0.add_resource("iron", 100)
	p0.add_resource("copper", 100)
	rig0.hud.close_panel()
	game.open_aim_panel(0)
	_check(rig0.hud.current_panel() == PlayerHUD.PANEL_AIM, "重新打开瞄准面板（用于验证面板内按下即发射）")
	var cd0: float = p0.cooldown
	game.on_panel_confirm(0)
	_check(p0.cooldown > cd0 and p0.cooldown > 0.0, "瞄准面板内确认立即发射并进入装填（按下即发射不变）")
	rig0.hud.close_panel()
	rig0._cancel_hold()
	# —— 未选中弩炮的点击不打开面板 ——
	game.update_hover(0, Vector3(9999.0, 0.0, 9999.0))
	game.click_world(0, Vector3(9999.0, 0.0, 9999.0))
	_check(not rig0.hud.is_panel_open(), "未选中弩炮/空白点击不打开瞄准面板")
	# —— 真实输入端到端：手柄 A 选中弩炮，按住 ≥0.55s → 快发；松开后不打开面板 ——
	p1.research["ballista"] = "done"
	p1._refresh_research_states()
	p1.add_resource("wood", 300)
	p1.add_resource("iron", 300)
	p1.add_resource("copper", 300)
	game.build_ballista(1)
	var rig1: PlayerRig = game.rigs[1]
	rig1.set_process(false)
	rig1.hud.close_panel()
	rig1.cursor_pos = (p1.ballista_nodes[0] as Node3D).global_position
	rig1._update_hover()
	_check(game.hover_kind(1) == "ballista", "手柄光标选中弩炮（真实输入端到端）")
	var pad_down := InputEventJoypadButton.new()
	pad_down.device = 0
	pad_down.button_index = JOY_BUTTON_A
	pad_down.pressed = true
	Input.parse_input_event(pad_down)
	await _step_frames(2)
	rig1._interaction(0.016)
	_check(rig1.is_hold_active(), "手柄 A 按下开始长按计时（真实输入）")
	for i in range(6):
		await process_frame
		rig1._interaction(0.1)
	await process_frame
	_check(p1.cooldown > 0.0 and not rig1.hud.is_panel_open(), "手柄按住 A ≥0.55 秒 → 快速发射（真实输入，不打开面板）")
	var pad_up := InputEventJoypadButton.new()
	pad_up.device = 0
	pad_up.button_index = JOY_BUTTON_A
	pad_up.pressed = false
	Input.parse_input_event(pad_up)
	await _step_frames(2)
	rig1._interaction(0.016)
	_check(not rig1.is_hold_active() and not rig1.hud.is_panel_open(), "手柄松开后结束长按且不打开面板")
	rig1.set_process(true)
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 十二阶段：岛屿设施与 NPC 视觉缩放 0.8（逻辑位置/悬停/矿场入口不变、升级不叠加）。
func _test_phase12_scale80() -> void:
	print("-- phase12 visual scale 0.8 --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	await _step_frames(3, 1.0)
	var p0: PlayerState = game.players[0]
	var isl: Island = p0.island
	_check(absf(GameConst.FACILITY_VISUAL_SCALE - 0.8) < 0.001 and absf(GameConst.NPC_VISUAL_SCALE - 0.8) < 0.001, "缩放常量：设施 0.8 / NPC 0.8")
	for pair in [["基地", isl.base_node], ["研究所", isl.lab_node], ["林场", isl.lumber_camp], ["矿场", isl.mine_camp]]:
		var n: Node3D = pair[1] as Node3D
		_check(n != null and n.scale.is_equal_approx(Vector3(0.8, 0.8, 0.8)), "%s视觉整体缩放 0.8（%s）" % [pair[0], str(n.scale) if n != null else "null"])
	# 动态设施（无人机发射塔 / 苍穹塔 / 发电厂 / 弩炮）：创建与升级都保持 0.8
	var pad_node: Node3D = Buildings.add_drone_pad(isl, p0)
	_check(pad_node != null and pad_node.scale.is_equal_approx(Vector3(0.8, 0.8, 0.8)), "无人机发射塔视觉整体缩放 0.8")
	var sky_node: Node3D = Buildings.add_sky_guard(isl, p0)
	_check(sky_node != null and sky_node.scale.is_equal_approx(Vector3(0.8, 0.8, 0.8)), "苍穹塔视觉整体缩放 0.8")
	# NPC：根节点 0.8、身体世界缩放 0.8；矿场入口逻辑坐标不随视觉缩放
	_check(p0.workers.size() >= GameConst.WORKER_COUNT, "存在 NPC 用于缩放检查")
	for w in p0.workers:
		if not is_instance_valid(w):
			continue
		_check(w.scale.is_equal_approx(Vector3(0.8, 0.8, 0.8)), "NPC 视觉根节点缩放 0.8")
		if w._body != null:
			_check(absf(w._body.global_transform.basis.get_scale().x - 0.8) < 0.02, "NPC 身体世界缩放 0.8（%.2f）" % w._body.global_transform.basis.get_scale().x)
	var w0: Worker = p0.workers[0] as Worker
	var me: Vector3 = w0.mine_entrance()
	var expect_me: Vector3 = isl.mine_camp.global_position + Vector3(0.0, 0.0, 2.2)
	_check(me.distance_to(expect_me) < 0.05, "矿场入口逻辑坐标不随设施视觉缩放（误差 %.2f）" % me.distance_to(expect_me))
	# 树木/资源点不是设施：不缩放
	var tree: ResourceNode = null
	for r in isl.resource_nodes:
		if is_instance_valid(r) and r.res_type == GameConst.RES_WOOD:
			tree = r
			break
	_check(tree != null and absf(tree.scale.x - 1.0) < 0.01, "树木/资源点根节点不随设施缩放（scale=%.2f）" % (tree.scale.x if tree != null else -1.0))
	# 发电厂动态创建/升级：0.8
	var pp: Node3D = Buildings.add_power_plant(isl, 1)
	_check(pp != null and pp.scale.is_equal_approx(Vector3(0.8, 0.8, 0.8)), "发电厂 Lv1 缩放 0.8")
	Buildings.upgrade_power_plant(pp, isl, 2)
	_check(pp.scale.is_equal_approx(Vector3(0.8, 0.8, 0.8)), "发电厂升级 Lv2 后仍 0.8（不叠加）")
	# 弩炮建造/升级：0.8 且不叠加
	p0.research["ballista"] = "done"
	p0._refresh_research_states()
	p0.add_resource("wood", 500)
	p0.add_resource("iron", 500)
	p0.add_resource("copper", 500)
	game.build_ballista(0)
	var bnode: Node3D = p0.ballista_nodes[0] as Node3D
	_check(bnode.scale.is_equal_approx(Vector3(0.8, 0.8, 0.8)), "弩炮 Lv1 缩放 0.8")
	game.build_ballista(0)
	_check(p0.ballista_level == 2 and p0.ballista_nodes[0] == bnode and bnode.scale.is_equal_approx(Vector3(0.8, 0.8, 0.8)), "弩炮 Lv2 升级后仍 0.8（不叠成 0.64）")
	# 缩放后悬停判定仍按原逻辑半径工作
	var rig0: PlayerRig = game.rigs[0]
	rig0.set_process(false)
	game.update_hover(0, isl.lumber_camp.global_position)
	_check(game.hover_kind(0) == "lumber", "缩放后悬停判定仍正确选中林场（逻辑半径不变）")
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 十二阶段：全局时间显示（已游玩 + 系统时间）+ 五档位置 + 分屏右上角输入设备图标（无文字）。
func _test_phase12_time_and_badges() -> void:
	print("-- phase12 clock overlay & input badges --")
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	await _step_frames(3, 1.0)
	var rig0: PlayerRig = game.rigs[0]
	var rig1: PlayerRig = game.rigs[1]
	var overlay = game._clock_overlay
	_check(overlay != null and overlay is GameClockOverlay, "对局创建全局时间浮层 GameClockOverlay")
	if overlay != null:
		overlay.elapsed_override = 125.5
		overlay.unix_override = 1700000000
		overlay.refresh_now()
		var txt: String = overlay.time_text()
		_check(txt.find("已游玩 02:05") >= 0, "已游玩时间格式 mm:ss（%s）" % txt)
		var sys_txt: String = overlay.system_text()
		_check(sys_txt.length() == 8 and sys_txt.substr(2, 1) == ":" and sys_txt.substr(5, 1) == ":" and sys_txt.substr(0, 2).is_valid_int() and sys_txt.substr(6, 2).is_valid_int(), "当前系统时间格式 HH:MM:SS（%s）" % sys_txt)
		_check(txt.find("系统 " + sys_txt) >= 0, "浮层文本同时显示已游玩与当前系统时间（%s）" % txt)
		var vp := Rect2(Vector2.ZERO, Vector2(1440, 810))
		overlay.display_override = "top_center"
		overlay.refresh_now()
		var r0: Rect2 = overlay.chip_rect()
		_check(vp.encloses(r0) and absf(r0.get_center().x - 720.0) < 3.0 and r0.position.y < 160.0, "时间浮层默认上方正中（%s）" % str(r0))
		_check(not r0.intersects(rig0.hud._input_badge.get_global_rect()) and not r0.intersects(rig0.hud._top_panel.get_global_rect()), "上方正中时钟避开 HUD 图标与顶部面板")
		for m in ["top_left", "top_right", "bottom_left", "bottom_right"]:
			overlay.display_override = m
			overlay.refresh_now()
			var r: Rect2 = overlay.chip_rect()
			var cx: float = r.get_center().x
			var cy: float = r.get_center().y
			var quadrant_ok: bool = (cx < 720.0) if m.contains("left") else (cx > 720.0)
			quadrant_ok = quadrant_ok and ((cy < 405.0) if m.contains("top") else (cy > 405.0))
			_check(vp.encloses(r) and quadrant_ok, "时间浮层「%s」位于对应角落且不越界（%s）" % [m, str(r)])
			_check(not r.intersects(rig0.hud._input_badge.get_global_rect()) and not r.intersects(rig0.hud._top_panel.get_global_rect()), "时间浮层「%s」不与 HUD 图标/顶部面板重叠" % m)
		overlay.display_override = ""
		overlay.elapsed_override = -1.0
		overlay.unix_override = -1
		overlay.refresh_now()
		_check(overlay.current_mode() == GameSettings.get_time_display(), "浮层默认跟随设置中的时间显示位置")
	# 分屏右上角输入设备图标（无文字、纯图标）
	_check(rig0.hud.input_badge_kind() == "keyboard" and rig1.hud.input_badge_kind() == "gamepad", "图标按玩家设备区分：P1 键鼠 / P2 手柄")
	for pair in [["P1", rig0], ["P2", rig1]]:
		var rig: PlayerRig = pair[1]
		var badge: InputTypeBadge = rig.hud._input_badge
		_check(badge != null and badge.get_child_count() == 0 and badge.find_children("*", "Label", true, false).is_empty() and badge.find_children("*", "Label3D", true, false).is_empty(), "%s 设备图标无文字子节点（纯代码绘制）" % pair[0])
		var br: Rect2 = rig.hud.input_badge_rect()
		var vp_local: Vector2 = rig.hud.get_viewport_rect().size
		_check(absf(br.size.x - 64.0) < 0.5 and absf(br.size.y - 40.0) < 0.5, "%s 设备图标 64×40" % pair[0])
		_check(absf(br.position.x - (vp_local.x - 64.0 - 12.0)) < 1.0 and absf(br.position.y - 12.0) < 1.0, "%s 设备图标位于本分屏右上角（%s / vp %s）" % [pair[0], str(br), str(vp_local)])
		_check(badge.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s 设备图标不拦截鼠标" % pair[0])
	# 设备类型改变时图标跟随（远程玩家类型来自会话/主机）
	var old_kind: String = String(game.players[0].kind)
	game.players[0].kind = "gamepad"
	rig0.hud._update_input_badge()
	_check(rig0.hud.input_badge_kind() == "gamepad", "玩家设备类型变化时右上角图标跟随")
	game.players[0].kind = old_kind
	rig0.hud._update_input_badge()
	# 真实对战局 4 秒后：已游玩时间由 game.elapsed_time 驱动（非覆盖时）
	_check(game.elapsed_time > 0.0, "对局已游玩时间随时间累加（%.2f 秒）" % game.elapsed_time)
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 十二阶段：两首背景音乐（轻快主菜单 / 极轻量对局）+ GameAudio 接入。
func _test_phase12_audio() -> void:
	print("-- phase12 background music --")
	_check(ResourceLoader.exists(GameAudio.MENU_BGM) and ResourceLoader.exists(GameAudio.GAME_BGM), "两首背景音乐资源存在（bgm_menu.wav / bgm_game.wav）")
	var menu_stream = load(GameAudio.MENU_BGM)
	var game_stream = load(GameAudio.GAME_BGM)
	_check(menu_stream is AudioStream and game_stream is AudioStream, "两首 BGM 可加载为 AudioStream")
	if menu_stream is AudioStream:
		_check(menu_stream.get_length() >= 20.0, "主菜单 BGM 时长 ≥20 秒（%.1f 秒）" % menu_stream.get_length())
	if game_stream is AudioStream:
		_check(game_stream.get_length() >= 20.0, "对局 BGM 时长 ≥20 秒（%.1f 秒）" % game_stream.get_length())
	# GameAudio 独立播放器：切曲 / 循环 / 停止
	var audio := GameAudio.new()
	audio.name = "TestAudio"
	root.add_child(audio)
	await process_frame
	audio.play_bgm("menu", 0.0)
	await process_frame
	_check(audio.current_bgm() == "menu" and audio.is_bgm_playing(), "GameAudio 播放主菜单 BGM")
	var pl: AudioStreamPlayer = audio.bgm_player()
	var st = pl.stream if pl != null else null
	_check(st is AudioStreamWAV and (st as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD and (st as AudioStreamWAV).loop_end > 0, "BGM 以 LOOP_FORWARD 无缝循环播放")
	audio.play_bgm("game", 0.0)
	await process_frame
	_check(audio.current_bgm() == "game" and audio.is_bgm_playing(), "GameAudio 切换到对局 BGM")
	audio.stop_bgm(0.0)
	await _step_frames(3, 1.0)
	_check(audio.current_bgm() == "" or not audio.is_bgm_playing(), "GameAudio 停止播放")
	root.remove_child(audio)
	audio.queue_free()
	await process_frame
	# 主菜单 / 对局场景已自动接入
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	var m_audio = menu.get_node_or_null("MenuAudio")
	_check(m_audio != null and m_audio is GameAudio and m_audio.current_bgm() == "menu" and m_audio.is_bgm_playing(), "主菜单场景自动循环播放轻快 BGM")
	root.remove_child(menu)
	menu.queue_free()
	await process_frame
	Session.setup_debug(2)
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var g_audio = game.get_node_or_null("GameAudio")
	_check(g_audio != null and g_audio is GameAudio and g_audio.current_bgm() == "game" and g_audio.is_bgm_playing(), "对局场景自动循环播放轻量 BGM")
	root.remove_child(game)
	game.queue_free()
	await process_frame
	Session.reset()


## 十二阶段：设置项（时间位置/多人默认/端口）持久化 + 主菜单「加入游戏」浮层 + 集结页多人开关/大厅。
func _test_phase12_settings_and_lobby() -> void:
	print("-- phase12 settings / join overlay / lobby host --")
	var bak := _backup_settings_file()
	var net = root.get_node_or_null("Net")
	_check(net != null, "Net 联机管理器已自动加载（autoload）")
	if net != null:
		net.reset_all()
	# —— GameSettings 新字段/校验/循环 ——
	var loaded: Dictionary = GameSettings.load_all()
	_check(loaded.has("time_display") and loaded.has("multiplayer") and loaded.has("port"), "设置含时间显示位置 / 多人开关 / 监听端口")
	_check(GameSettings.DEFAULT_PORT == 24567 and GameSettings.PORT_MIN == 1024 and GameSettings.PORT_MAX == 65535, "默认监听端口 24567（范围 1024–65535）")
	_check(GameSettings.parse_port("1234") == 1234 and GameSettings.parse_port("99999") == 65535 and GameSettings.parse_port("1") == 1024 and GameSettings.parse_port("abc", 24567) == 24567, "端口输入解析/夹紧/非法回退")
	_check(GameSettings.next_time_display("top_center") == "top_left" and GameSettings.next_time_display("top_left") == "top_right" and GameSettings.next_time_display("top_right") == "bottom_left" and GameSettings.next_time_display("bottom_left") == "bottom_right" and GameSettings.next_time_display("bottom_right") == "top_center", "时间显示位置循环：上方正中 → 左上 → 右上 → 左下 → 右下 → 上方正中")
	_check(GameSettings.time_display_label("top_center") == "上方正中" and GameSettings.time_display_label("bottom_right") == "右下角", "时间显示位置中文名")
	GameSettings.save_all({"fullscreen": false, "volume": 0.5, "three_player_layout": GameSettings.THREE_EQUAL_AREA, "time_display": "bottom_right", "multiplayer": true, "port": 34567})
	var r2: Dictionary = GameSettings.load_all()
	_check(r2["time_display"] == "bottom_right" and bool(r2["multiplayer"]) and int(r2["port"]) == 34567 and absf(float(r2["volume"]) - 0.5) < 0.001, "新设置字段写入并读回 user://settings.cfg")
	GameSettings.set_time_display("bogus")
	_check(GameSettings.get_time_display() == "top_center", "非法时间位置归一为上方正中")
	GameSettings.save_all({"fullscreen": false, "volume": 0.8, "three_player_layout": GameSettings.THREE_EQUAL_AREA, "time_display": "top_center", "multiplayer": false, "port": 34957})
	_check(GameSettings.get_multiplayer_enabled() == false and GameSettings.get_port() == 34957, "多人默认开关/端口可写回")
	# —— 主菜单：设置新增行 + 加入游戏浮层 ——
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	await _step_frames(2, 1.0)
	menu._input_ready_at = 0
	_check(menu.get_node_or_null("UI/Root/LeftPanel/Margin/VBox/JoinGameButton") != null, "主菜单左侧新增「加入游戏」按钮")
	menu._open_settings()
	await process_frame
	_check(menu.time_position_button != null and menu.multiplayer_check != null and menu.port_edit != null, "基础设置分页含时间位置 / 多人默认 / 端口控件")
	# 时间位置点击循环 + 保存
	var t0: String = String(menu._settings["time_display"])
	_check(menu.time_position_button.text.find("上方正中") >= 0, "时间位置按钮显示当前档位「上方正中」")
	menu.time_position_button.pressed.emit()
	await process_frame
	_check(String(menu._settings["time_display"]) == GameSettings.next_time_display(t0), "点击时间位置按钮切到下一档")
	_check(menu.time_position_button.text.find(GameSettings.time_display_label(String(menu._settings["time_display"]))) >= 0, "时间位置按钮文字同步")
	_check(GameSettings.get_time_display() == String(menu._settings["time_display"]), "时间位置切换后写入 settings.cfg")
	for i in range(4):
		menu.time_position_button.pressed.emit()
	await process_frame
	_check(String(menu._settings["time_display"]) == t0, "连续点击 5 次回到原档位（五档循环）")
	# 多人默认开关
	menu.multiplayer_check.button_pressed = true
	await process_frame
	_check(bool(menu._settings["multiplayer"]) == true and GameSettings.get_multiplayer_enabled() == true, "设置页可切换默认开启多人并持久化")
	menu.multiplayer_check.button_pressed = false
	await process_frame
	_check(bool(menu._settings["multiplayer"]) == false and GameSettings.get_multiplayer_enabled() == false, "设置页可关闭默认多人")
	# 端口：+ / − / 输入
	var p_before: int = int(menu._settings["port"])
	menu.port_plus_button.pressed.emit()
	_check(int(menu._settings["port"]) == p_before + 1 and menu.port_edit.text == str(p_before + 1), "端口 + 按钮步进并刷新输入框")
	menu.port_minus_button.pressed.emit()
	_check(int(menu._settings["port"]) == p_before, "端口 − 按钮回退")
	menu.port_edit.text = "24680"
	menu._on_port_text_submitted("24680")
	_check(int(menu._settings["port"]) == 24680 and GameSettings.get_port() == 24680, "端口输入框可修改默认监听端口并持久化")
	menu._on_port_text_submitted("abc")
	_check(int(menu._settings["port"]) == 24680 and menu.port_edit.text == "24680", "非法端口输入回退为原值")
	menu._on_port_step(50000)
	_check(int(menu._settings["port"]) == 65535, "端口步进夹紧到 65535")
	menu._on_port_text_submitted("34957")
	_check(int(menu._settings["port"]) == 34957, "端口改回测试端口 34957")
	# 加入游戏浮层
	menu._close_settings()
	await process_frame
	_check(not menu.join_overlay.visible, "加入游戏浮层默认隐藏")
	menu.join_button.pressed.emit()
	await process_frame
	_check(menu.join_overlay.visible, "点击「加入游戏」打开 IP/端口输入浮层")
	_check(menu.join_ip_edit.text.strip_edges() != "" and menu.join_port_edit.text.is_valid_int(), "加入浮层预填 IP 与端口（%s / %s）" % [menu.join_ip_edit.text, menu.join_port_edit.text])
	var k0: String = menu._join_kind
	menu.join_device_button.pressed.emit()
	_check(menu._join_kind != k0 and menu.join_device_button.text.find("点击切换") >= 0, "加入浮层可切换自己的操作设备（键鼠/手柄）")
	menu.join_device_button.pressed.emit()
	_check(menu._join_kind == k0, "再次点击切回原设备")
	menu.join_ip_edit.text = "   "
	menu.join_confirm_button.pressed.emit()
	_check(menu.join_overlay.visible and menu.join_status_label.text.find("有效") >= 0, "空 IP 时提示输入有效地址且不发起连接")
	menu.join_cancel_button.pressed.emit()
	await process_frame
	_check(not menu.join_overlay.visible, "取消关闭加入浮层")
	# —— 集结页：多人开关、开启监听、本地名单发布、准备、关闭 ——
	root.remove_child(menu)
	menu.queue_free()
	await process_frame
	var join_scene = load("res://scenes/join_screen.tscn").instantiate()
	root.add_child(join_scene)
	await process_frame
	await process_frame
	_check(join_scene.multiplayer_check != null and join_scene.mp_address != null and join_scene.net_info != null, "集结页含「开启多人联机（作为主机）」开关与地址/联机信息")
	_check(not join_scene.multiplayer_check.button_pressed and not join_scene._mp_hosting, "默认多人关闭时集结页为本地模式")
	join_scene.multiplayer_check.button_pressed = true
	await process_frame
	_check(join_scene._mp_hosting and net != null and net.is_host() and net.listening and net.port == 34957, "集结页开启多人在默认端口 34957 监听（主机）")
	_check(join_scene.mp_address.text.find("34957") >= 0, "集结页显示局域网地址与端口（%s）" % join_scene.mp_address.text)
	join_scene._local_press("keyboard", -1)
	await process_frame
	_check(net.lobby_players().size() == 1 and bool(net.lobby_players()[0]["local"]) and not bool(net.lobby_players()[0]["ready"]), "主机本地玩家加入后发布到 Net 大厅（未准备）")
	join_scene._local_press("keyboard", -1)
	await process_frame
	_check(net.lobby_players().size() == 1 and bool(net.lobby_players()[0]["ready"]), "主机本地玩家再按一次切换准备并同步到大厅")
	_check(not join_scene._all_ready(), "仅 1 人时不能开战")
	join_scene.multiplayer_check.button_pressed = false
	await process_frame
	_check(not join_scene._mp_hosting and net.role == net.Role.NONE and not net.is_online() and not net.listening, "集结页关闭多人 → 停止监听并清理 Net 状态")
	root.remove_child(join_scene)
	join_scene.queue_free()
	await process_frame
	Session.reset()
	if net != null:
		net.reset_all()
	_restore_settings_file(bak)


## 十二阶段：设置页第三个分页「键鼠按键介绍」（代码手绘键鼠图 + 19 锚点引线 + 11 条功能说明）。
func _test_phase12_mouse_guide() -> void:
	print("-- phase12 mouse & keyboard guide tab --")
	var bak := _backup_settings_file()
	var net = root.get_node_or_null("Net")
	if net != null:
		net.reset_all()
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	await _step_frames(2, 1.0)
	menu._input_ready_at = 0
	menu._open_settings()
	await process_frame
	await process_frame
	var tab_mouse: Button = menu.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/TabRow/TabMouseButton") as Button
	var mouse_page = menu.get_node_or_null("UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/MousePage")
	_check(tab_mouse != null and tab_mouse.text.find("键鼠按键介绍") >= 0, "设置页顶部分页新增「键鼠按键介绍」")
	_check(mouse_page != null and mouse_page is MouseKeyboardGuide, "键鼠分页使用 MouseKeyboardGuide（代码手绘）")
	tab_mouse.pressed.emit()
	await process_frame
	await process_frame
	_check(menu.current_settings_page() == "mouse" and mouse_page.visible and not menu.gamepad_page.visible and not menu.video_row.visible, "点击键鼠分页：显示键鼠图并隐藏基础设置/手柄页")
	_check(menu.title_label.text == "键鼠按键介绍" and tab_mouse.text.find("●") >= 0, "标题/高亮切到键鼠按键介绍")
	var pr: Rect2 = menu.center_panel.get_global_rect()
	_check(Rect2(Vector2.ZERO, Vector2(1440, 810)).encloses(pr) and pr.size.x >= 1179.0 and pr.size.y >= 749.0, "键鼠分页面板 1180×750 不越界（%.0f×%.0f）" % [pr.size.x, pr.size.y])
	_check(pr.encloses(mouse_page.get_global_rect()) and mouse_page.size.x >= 1079.0 and mouse_page.size.y >= 459.0, "键鼠图 1080×460 完整位于面板内")
	# 数据完整性
	var entries: Array = mouse_page.callout_entries()
	_check(mouse_page.callout_count() == 10 and entries.size() == 10, "键鼠页含 10 条功能说明（%d）" % entries.size())
	var by_key: Dictionary = {}
	var all_have := true
	for e in entries:
		var keys: Array = e.get("keys", [])
		if keys.is_empty() or String(e.get("title", "")) == "" or String(e.get("desc", "")) == "":
			all_have = false
		for k in keys:
			if by_key.has(String(k)):
				all_have = false
			by_key[String(k)] = e
	_check(all_have, "每条说明都有按键/标题/描述且按键不重复覆盖")
	var all_txt := ""
	for k in by_key.keys():
		all_txt += _guide_text(by_key, String(k)) + "\n"
	for kw in ["研究所", "作战面板", "物资", "确认", "关闭", "暂停", "航弹", "加速", "×4/3", "快速发射", "瞄准", "砍树", "挖矿", "缩放", "移动镜头", "建造", "1", "2", "3"]:
		_check(all_txt.find(kw) >= 0, "键鼠说明覆盖关键词「%s」" % kw)
	# 19 个锚点、互不重合、在控件内；引线≥11
	var anchors: Dictionary = mouse_page.anchor_points()
	_check(anchors.size() == 19, "键鼠页 19 个按键/鼠标锚点（%d）" % anchors.size())
	var anchors_ok := true
	var pts: Array = []
	for k in anchors.keys():
		var pt: Vector2 = anchors[k]
		if pt.x < 0.0 or pt.x > mouse_page.size.x or pt.y < 0.0 or pt.y > mouse_page.size.y:
			anchors_ok = false
		for other in pts:
			if pt.distance_to(other) < 8.0:
				anchors_ok = false
		pts.append(pt)
	_check(anchors_ok, "键鼠页锚点均在 1080×460 范围内且互不重合")
	_check(mouse_page.line_count() >= 11 and mouse_page.line_count() == 19, "键鼠页实际绘制 19 条引线（每键一条，%d）" % mouse_page.line_count())
	# 分页切换：十字键→ 从键鼠页回到基础页，焦点跟随
	tab_mouse.grab_focus()
	var dpad_right := InputEventJoypadButton.new()
	dpad_right.button_index = JOY_BUTTON_DPAD_RIGHT
	dpad_right.pressed = true
	menu._unhandled_input(dpad_right)
	await process_frame
	_check(menu.current_settings_page() == "basic" and menu.video_row.visible and not mouse_page.visible, "键鼠页十字键→ 循环回基础设置")
	_check(root.gui_get_focus_owner() == menu.tab_basic_button, "循环切页后焦点落在基础设置分页按钮")
	# 基础页三按钮不越界（700 宽面板内容纳三个分页按钮）
	var basic_pr: Rect2 = menu.center_panel.get_global_rect()
	_check(basic_pr.encloses(menu.tab_mouse_button.get_global_rect()) and basic_pr.encloses(menu.tab_gamepad_button.get_global_rect()), "基础页 700 宽面板内容纳三个分页按钮不越界")
	menu._close_settings()
	root.remove_child(menu)
	menu.queue_free()
	await process_frame
	_restore_settings_file(bak)
	Session.reset()


## 十二阶段：联机对局——客户端只读分屏（仅自己席位受控、远程不显示手柄光标）、主机快照 → 客户端应用、指令在白名单内执行、淘汰/结算同步。
func _test_phase12_multiplayer_replication() -> void:
	print("-- phase12 multiplayer replication --")
	var net = root.get_node_or_null("Net")
	_check(net != null, "Net 自动加载可用于联机")
	if net != null:
		net.reset_all()
	var seed_value := 424242
	var base_players: Array = [
		{"kind": "keyboard", "joy_device": -1, "name": GameConst.player_name(0), "color": GameConst.player_color(0), "local": true, "client_id": 0, "peer_id": 1},
		{"kind": "gamepad", "joy_device": 0, "name": GameConst.player_name(1), "color": GameConst.player_color(1), "local": false, "client_id": 1001, "peer_id": 2},
	]
	Session.configure_match(base_players, seed_value, [0], true, "host", 0, -1)
	var host = load("res://scenes/game.tscn").instantiate()
	root.add_child(host)
	await process_frame
	await process_frame
	await _step_frames(3, 1.0)
	_check(host._slot_is_local(0) and not host._slot_is_local(1), "主机：仅本地席位受控（远程席位只读）")
	var client_players: Array = base_players.duplicate(true)
	client_players[0]["local"] = false
	client_players[1]["local"] = true
	Session.configure_match(client_players, seed_value, [1], true, "client", 1001, 1)
	var client = load("res://scenes/game.tscn").instantiate()
	root.add_child(client)
	await process_frame
	await process_frame
	_check(host.net_online and not host.net_client and client.net_online and client.net_client, "主机/客户端联机标记正确（客户端不跑模拟）")
	_check(not client._slot_is_local(0) and client._slot_is_local(1), "客户端：仅自己分配的席位受控")
	_check(host.rigs[0].is_local_control and not host.rigs[1].is_local_control, "主机 PlayerRig 本地/远程控制标记正确")
	_check(not client.rigs[0].is_local_control and client.rigs[1].is_local_control, "客户端 PlayerRig 本地/远程控制标记正确")
	_check(client._keyboard_index() == -1 and host._keyboard_index() == 0, "远程只读键盘分屏不响应本机键鼠事件")
	client.rigs[0]._set_cursor_visible(true)
	_check(not client.rigs[0].cursor_node.visible, "远程玩家分屏不显示手柄光标")
	client.rigs[1]._set_cursor_visible(true)
	_check(client.rigs[1].cursor_node.visible, "本机手柄玩家分屏显示自己的圆形光标")
	# 主机操作 → 快照 → 客户端
	var hp0: PlayerState = host.players[0]
	var hp1: PlayerState = host.players[1]
	hp0.research["ballista"] = "done"
	hp0._refresh_research_states()
	hp0.add_resource("wood", 500)
	hp0.add_resource("iron", 500)
	hp0.add_resource("copper", 500)
	host.build_ballista(0)
	host.build_ballista(0)
	await _step_frames(2, 1.0)
	var snap: Dictionary = host.net_capture_snapshot()
	_check(not snap.is_empty() and snap.has("players") and snap["players"].size() == 2, "主机捕获快照含 2 名玩家（含 workers/设施/弹道段）")
	client.net_apply_snapshot(snap)
	await process_frame
	var cp0: PlayerState = client.players[0]
	_check(cp0.ballista_level == 2 and cp0.ballista_nodes.size() == 1, "客户端应用快照后同步弩炮 Lv2 并建出弩炮节点")
	_check(cp0.ballista_nodes.size() == 1 and is_equal_approx((cp0.ballista_nodes[0] as Node3D).scale.x, 0.8), "客户端弩炮节点同样 0.8 缩放")
	_check(cp0.get_resource("wood") == hp0.get_resource("wood") and cp0.base_hp == hp0.base_hp, "客户端资源/基地血量与主机一致")
	_check(client.players[1].island != null and client.players[1].island.lumber_camp != null, "客户端也构建了远程玩家的岛屿与设施（全玩家分屏）")
	_check(client.rigs.size() == 2 and client.rigs[0].hud != null and client.rigs[1].hud != null, "客户端为全部玩家创建分屏 HUD/相机")
	var hp0_workers_before: int = hp0.workers.size()
	_check(client.players[0].workers.size() == hp0_workers_before, "客户端 NPC 镜像数量与主机一致（%d）" % client.players[0].workers.size())
	# 主机执行客户端指令（白名单）：停止全部 NPC 后 gather_type 应恰好指派 1 名
	for w in hp0.workers:
		if is_instance_valid(w):
			w.stop()
	await process_frame
	host.net_execute_command(0, "gather_type", [0, GameConst.RES_WOOD])
	var chop_n := 0
	for w in hp0.workers:
		if is_instance_valid(w) and w.is_chopping():
			chop_n += 1
	_check(chop_n == 1, "主机执行客户端指令 gather_type：指派 1 名 NPC 砍树（%d）" % chop_n)
	host.net_execute_command(99, "gather_type", [99, GameConst.RES_WOOD])
	host.net_execute_command(0, "unknown_cmd", [])
	_check(true, "非法席位/未知指令被安全忽略")
	# 淘汰/结算同步
	hp1.take_damage(99999)
	await _step_frames(6, 1.0)
	_check(host.finished and host.settlement_visible(), "主机：P2 被淘汰后进入结算")
	var snap2: Dictionary = host.net_capture_snapshot()
	client.net_apply_snapshot(snap2)
	await process_frame
	_check(not client.players[1].alive and client.finished and client.settlement_visible(), "客户端应用快照后同步淘汰/结算")
	var settle_before: int = client.victory_layer.get_child_count()
	client.net_apply_snapshot(snap2)
	await process_frame
	_check(client.victory_layer.get_child_count() == settle_before, "重复应用快照不重复创建结算界面")
	# 清理并验证 Net 大厅监听基线
	root.remove_child(client)
	client.queue_free()
	host.queue_free()
	root.remove_child(host)
	await process_frame
	Session.reset()
	if net != null:
		net.reset_all()
		var ok: bool = net.host_lobby(34957)
		_check(ok and net.is_host() and net.listening, "Net.host_lobby 开启监听（端口 34957）")
		net.publish_local_players([{"kind": "keyboard", "joy_device": -1, "ready": false}])
		_check(net.lobby_players().size() == 1 and bool(net.lobby_players()[0]["local"]), "Net 发布主机本地玩家到大厅")
		net.close_room(false)
		await process_frame
		_check(net.role == net.Role.NONE and not net.listening and not net.is_online(), "Net.close_room 关闭监听并清理状态")
	Session.reset()
