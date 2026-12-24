class_name IslandBuilder
extends RefCounted
## 随机岛屿生成器：层叠剪纸（paper-cut）岛屿 + 建筑 + 资源节点。
## 岛屿本身按需求在对局开始时随机生成；天空盒/海面等固定元素放在编辑器场景中。
##
## 剪纸岛层结构（岛屿局部坐标，自下而上）：
##   y=-3.00 RockBase      2–3 层同心「纸岩」剪影圆盘（暗蓝灰，扇贝剪口），只露岛缘深色剪影
##   y=-0.55 ShoreFoam     浪花环：内圈 r*1.06 / 外圈 r*1.13，纸白 + 浅青两层扇贝波浪剪口
##   y=-0.22 ShoreSand     沙岸纸层（半径 r*1.0，奶油沙色，向下挤出 0.18 侧壁，外缘剪口波浪）
##   y= 0.00 Terrain       中心大草盘：顶面 y=0（建筑/树/单位照旧站在 y=0），外缘向下挤出 0.12
##   y=+0.01 GrassInnerA/B 2 圈同心草色纸环（r 0.30–0.62–0.86），每环垫深紫剪边
##   y=+0.02 PaperDetails  草丛 / 小花 / 圆石扁平小纸片（合并为单个网格）
## 中心 r<0.30r 保持空旷（基地在中心），纸层高度差只有 0.01 级别，不影响导航与建筑落位。

## 剪纸配色（与 docs/DESIGN.md「剪纸视觉风格」一致）
const C_ROCK_DARK := Color("#20323E")
const C_ROCK_MID := Color("#2C4450")
const C_ROCK_LIGHT := Color("#3A5560")
const C_SAND := Color("#E9D6A8")
const C_SAND_EDGE := Color("#C9B183")
const C_GRASS_DEEP := Color("#3E6B3E")
const C_GRASS_MID := Color("#5C8F4A")
const C_GRASS_LIGHT := Color("#7FAF5B")
const C_GRASS_BRIGHT := Color("#9CC96F")
## 主草盘底色：比深草略亮一档，纸层之间的色阶差靠草环体现（避免大草盘过暗压掉建筑）
const C_GRASS_BASE := Color("#467544")
const C_FOAM := Color("#EDF3E9")
const C_FOAM_INNER := Color("#9FD0CC")
const C_LEAF_DEEP := Color("#2F6B45")
const C_LEAF_MID := Color("#3F8354")
const C_LEAF_LIGHT := Color("#58A061")
const C_TRUNK := Color("#7A5230")
const C_FLOWER := Color("#F3D36B")

static func build(index: int, center: Vector3, radius: float, rng: RandomNumberGenerator, state: PlayerState, layer_mask: int) -> Island:
	var island := Island.new()
	island.name = "Island_%d" % index
	island.index = index
	island.radius = radius
	island.layer_mask = layer_mask
	island.owner_state = state
	island.position = center

	# 九阶段：形状种子（恰好消耗 2 次 rng，与之前 _add_terrain 的消耗顺序一致，地图随机序列不变）
	var seed_a: float = rng.randf_range(0.0, 10.0)
	var seed_b: float = rng.randf_range(0.0, 10.0)
	island.contour_seed_a = seed_a
	island.contour_seed_b = seed_b
	_add_terrain(island, radius, seed_a, seed_b)
	_add_rock_base(island, radius, seed_a, seed_b)
	_add_shore_foam(island, radius, seed_a, seed_b)
	_add_shore_sand(island, radius, seed_a, seed_b)
	island.base_node = Buildings.add_base(island, state)
	state.lab_node = Buildings.add_research_lab(island, state)

	# 八阶段：所有固定建筑（含未来才会出现的生产线/苍穹/发电厂/弩炮）先占位，
	# 林场/矿场再寻找不重叠的位置；避免矿场压在无人机生产线等建筑上。
	var sites: Array = _reserved_sites()
	var forest_pos := _pick_camp_position(sites, radius, rng, 0.0, 0.0)
	sites.append({"name": "lumber_camp", "pos": forest_pos, "radius": GameConst.SITE_RADIUS_CAMP})
	var mine_pref: float = atan2(forest_pos.z, forest_pos.x) + PI
	var mine_pos := _pick_camp_position(sites, radius, rng, mine_pref, 0.8)
	sites.append({"name": "mine_camp", "pos": mine_pos, "radius": GameConst.SITE_RADIUS_CAMP})
	island.building_sites = sites

	island.lumber_camp = Buildings.add_lumber_camp(island, forest_pos)
	island.mine_camp = Buildings.add_mine_camp(island, mine_pos)
	# 十二阶段：岛上固定设施视觉整体缩小 20%（只缩设施根节点；逻辑坐标/占位/导航/悬停半径不变）
	_apply_facility_scale(island)

	var tree_count: int = rng.randi_range(10, 15)
	for i in range(tree_count):
		var local := _find_tree_position(sites, forest_pos, radius, rng)
		island.resource_nodes.append(_add_tree(island, local, rng))

	# 五阶段：铁/铜等矿物不再裸露地表，作为矿场内部矿脉（subsurface，无地表模型）
	var iron_count: int = rng.randi_range(2, 3)
	for i in range(iron_count):
		var local := mine_pos + Vector3(rng.randf_range(-1.6, 1.6), 0.0, rng.randf_range(-1.6, 1.6))
		island.resource_nodes.append(_add_ore(island, local, GameConst.RES_IRON, rng))

	var copper_count: int = rng.randi_range(2, 3)
	for i in range(copper_count):
		var local := mine_pos + Vector3(rng.randf_range(-1.6, 1.6), 0.0, rng.randf_range(-1.6, 1.6))
		island.resource_nodes.append(_add_ore(island, local, GameConst.RES_COPPER, rng))

	# 岛面细节纸片放在建筑占位确定之后，才能避开建筑（纯视觉，消耗独立的伪随机，不动地图 rng）
	_add_paper_details(island, radius, sites, seed_a, seed_b)

	Visibility.apply_layers(island, layer_mask)
	# 导航网格（环形，中间基地挖空），供 NPC 寻路
	Buildings.add_navigation(island)
	# 地形使用顶点色 + 双面，不受统一材质影响
	var terrain := island.get_node_or_null("Terrain")
	if terrain:
		(terrain as MeshInstance3D).layers = layer_mask

	return island


## 十二阶段：岛上设施根节点统一视觉缩放 0.8（幂等赋值，不叠加）。
## 初始固定设施（基地/研究所/林场/矿场）落岛后在这里统一确认；动态设施（弩炮/发电厂/无人机发射塔/苍穹塔）
## 由 Buildings.add_* 及升级重建各自保持；只改 scale，不碰 position / 占位 / 悬停半径。
static func _apply_facility_scale(island: Island) -> void:
	for node in [island.base_node, island.lab_node, island.lumber_camp, island.mine_camp, island.drone_pad_node, island.sky_guard_node, island.power_plant_node]:
		if node != null and is_instance_valid(node):
			Buildings.apply_facility_scale(node)


# ---------------------------------------------------------------- 地形（剪纸草盘）

## 九阶段：恢复一阶段的「不规则岛屿形状」——所有纸层共用同一组低频起伏（±12%），扇贝剪口作为纸边保留。
## 中心大草盘 + 2 圈同心草色纸环；seed_a / seed_b 由 build() 统一消耗（保持地图随机序列不变）。
static func _add_terrain(island: Island, radius: float, seed_a: float, seed_b: float) -> void:
	var ink := MeshKit.PAPER_INK

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 主草盘：顶面 y=0，外缘向下挤出 0.12 的深色侧壁（剪纸的「纸厚」）
	MeshKit.add_disc(st, Vector3.ZERO, radius, 22, 0.020, seed_a, 0.12, C_GRASS_BASE, ink, 176, 1.0, seed_a, seed_b)

	# 两圈同心草色纸环：每环 = 同色系更深色剪边垫底（稍大）+ 草色纸环，抬 0.006–0.012 形成纸层台阶
	# 剪边用深绿/深草而不是纯深紫，避免俯视时草盘像画了黑线（深紫只留给岛缘纸厚侧壁）
	# 外环（草中色）
	MeshKit.add_ring(st, Vector3(0.0, 0.006, 0.0), radius * 0.875, radius * 0.60, 26, 0.016, seed_b, 0.0, C_GRASS_DEEP.darkened(0.35), C_GRASS_DEEP.darkened(0.35), 208, 1.0, seed_a, seed_b)
	MeshKit.add_ring(st, Vector3(0.0, 0.010, 0.0), radius * 0.862, radius * 0.60, 26, 0.016, seed_b, 0.010, C_GRASS_MID, C_GRASS_DEEP, 208, 1.0, seed_a, seed_b)
	# 内环（草浅色；内径 0.34r，中心 r<0.30r 留空给基地）
	MeshKit.add_ring(st, Vector3(0.0, 0.016, 0.0), radius * 0.632, radius * 0.33, 18, 0.020, seed_a * 1.7, 0.0, C_GRASS_MID.darkened(0.30), C_GRASS_MID.darkened(0.30), 144, 1.0, seed_a, seed_b)
	MeshKit.add_ring(st, Vector3(0.0, 0.020, 0.0), radius * 0.620, radius * 0.33, 18, 0.020, seed_a * 1.7, 0.010, C_GRASS_LIGHT, C_GRASS_MID, 144, 1.0, seed_a, seed_b)

	var terrain := MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = st.commit()
	terrain.material_override = MeshKit.paper_vertex_material()
	island.add_child(terrain)


static func _add_rock_base(island: Island, radius: float, seed_a: float, seed_b: float) -> void:
	var rock := MeshInstance3D.new()
	rock.name = "RockBase"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 3 层同心「纸岩」圆盘：半径 r*1.10 → r*1.06，自下而上逐层收小，只露出岛缘深色剪影
	MeshKit.add_disc(st, Vector3(0.0, -3.0, 0.0), radius * 1.10, 15, 0.030, 0.4, 1.4, C_ROCK_DARK, C_ROCK_DARK, 120, 1.0, seed_a, seed_b)
	MeshKit.add_disc(st, Vector3(0.0, -2.0, 0.0), radius * 1.075, 13, 0.026, 1.9, 1.2, C_ROCK_MID, C_ROCK_DARK, 104, 1.0, seed_a, seed_b)
	MeshKit.add_disc(st, Vector3(0.0, -1.1, 0.0), radius * 1.045, 11, 0.020, 3.1, 0.5, C_ROCK_LIGHT, C_ROCK_MID, 88, 1.0, seed_a, seed_b)
	rock.mesh = st.commit()
	rock.material_override = MeshKit.paper_vertex_material()
	island.add_child(rock)


## 浪花环：纸白 + 浅青两层扇贝波浪剪口，是「剪纸海浪」的关键。
## 两圈都贴着海面（y≈-1.0），从岛缘向外露出 1.5–2.5 个单位的扇贝浪口；形状跟随岛屿不规则轮廓。
static func _add_shore_foam(island: Island, radius: float, seed_a: float, seed_b: float) -> void:
	var foam := MeshInstance3D.new()
	foam.name = "ShoreFoam"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 外圈（r*1.13）浅青扇贝环：先垫一圈深色剪影
	MeshKit.add_ring(st, Vector3(0.0, -1.10, 0.0), radius * 1.160, radius * 1.00, 30, 0.034, 0.6, 0.0, MeshKit.PAPER_INK, MeshKit.PAPER_INK, 240, 1.0, seed_a, seed_b)
	MeshKit.add_ring(st, Vector3(0.0, -1.09, 0.0), radius * 1.135, radius * 1.00, 30, 0.034, 0.6, 0.0, C_FOAM_INNER, C_FOAM_INNER, 240, 1.0, seed_a, seed_b)
	# 内圈（r*1.06）纸白扇贝环：压在外圈之上，形成「两层纸浪」
	MeshKit.add_ring(st, Vector3(0.0, -1.06, 0.0), radius * 1.090, radius * 0.96, 26, 0.042, 2.2, 0.0, MeshKit.PAPER_INK, MeshKit.PAPER_INK, 208, 1.0, seed_a, seed_b)
	MeshKit.add_ring(st, Vector3(0.0, -1.05, 0.0), radius * 1.065, radius * 0.96, 26, 0.042, 2.2, 0.0, C_FOAM, C_FOAM, 208, 1.0, seed_a, seed_b)
	foam.mesh = st.commit()
	foam.material_override = MeshKit.paper_vertex_material()
	island.add_child(foam)


## 沙岸纸层：奶油沙色，外缘剪口波浪，向下挤出侧壁（暗沙边），压在浪花环之上；跟随不规则轮廓。
static func _add_shore_sand(island: Island, radius: float, seed_a: float, seed_b: float) -> void:
	var sand := MeshInstance3D.new()
	sand.name = "ShoreSand"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshKit.add_disc(st, Vector3(0.0, -0.62, 0.0), radius * 1.045, 24, 0.018, 1.2, 0.40, C_SAND, C_SAND_EDGE, 192, 1.0, seed_a, seed_b)
	sand.mesh = st.commit()
	sand.material_override = MeshKit.paper_vertex_material()
	island.add_child(sand)


## 岛面细节：草丛 / 小花 / 圆石扁平小纸片，合并为一个网格（1 个 draw call）。
## 位置在轮廓内 r 0.5–0.95 的环带内，避开建筑占位；使用独立的伪随机，不消耗地图 rng。
static func _add_paper_details(island: Island, radius: float, sites: Array, seed_a: float, seed_b: float) -> void:
	var detail := MeshInstance3D.new()
	detail.name = "PaperDetails"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var placed := 0
	for i in range(40):
		# 独立伪随机（黄金角 + 位置哈希），不触碰地图随机序列
		var ang: float = float(i) * 2.399963 + float(island.index) * 0.7
		var t: float = 0.5 + 0.45 * fposmod(float(i) * 0.618034 + 0.17, 1.0)
		# 跟随不规则轮廓：细节纸片落在轮廓半径以内，避免悬到海面上
		var outline: float = MeshKit.contour_factor(ang, 22, 0.020, seed_a, 1.0, seed_a, seed_b)
		var local := Vector3(cos(ang) * radius * t * outline, 0.0, sin(ang) * radius * t * outline)
		if _site_clearance(local, 0.8, sites, 0.4) < 0.0:
			continue
		placed += 1
		var kind: int = i % 5
		var y: float = 0.026
		match kind:
			0, 1:
				# 草丛：三根扇形排开的草叶纸片
				for k in range(3):
					var a: float = ang + float(k) * 0.5 - 0.5
					MeshKit.add_flat_leaf(st, local + Vector3(cos(a) * 0.16, y, sin(a) * 0.16), 0.62, 0.17, a, C_GRASS_BRIGHT if k == 1 else C_GRASS_MID)
			2:
				# 小花：暖黄圆片 + 深紫花心
				MeshKit.add_flat_ngon(st, local + Vector3(0.0, y, 0.0), 0.26, 6, ang, C_FLOWER)
				MeshKit.add_flat_ngon(st, local + Vector3(0.0, y + 0.004, 0.0), 0.10, 5, ang, MeshKit.PAPER_INK)
			3:
				# 圆石：暗紫灰五边形 + 浅色小石片
				MeshKit.add_flat_ngon(st, local + Vector3(0.0, y, 0.0), 0.42, 5, ang, C_ROCK_LIGHT)
				MeshKit.add_flat_ngon(st, local + Vector3(0.32, y, 0.14), 0.22, 5, ang + 0.6, C_ROCK_MID)
			_:
				# 深色小草丛（压在草环上形成剪影）
				for k in range(3):
					var a: float = ang + float(k) * 0.42 - 0.42
					MeshKit.add_flat_leaf(st, local + Vector3(cos(a) * 0.14, y, sin(a) * 0.14), 0.52, 0.14, a, C_GRASS_DEEP)
	if placed > 0:
		detail.mesh = st.commit()
		detail.material_override = MeshKit.paper_vertex_material()
		island.add_child(detail)
	else:
		detail.free()


# ---------------------------------------------------------------- 资源节点

## 层叠剪纸树：扁平木色树干纸筒 + 3 片水平放置的波浪边纸片树冠（直径 2.2→1.6→1.0，逐层抬高）。
## 九阶段：单棵树 30 木（3 趟采完）——采集时逐次缩小、耗尽后消失；新树从很小放大长出（生长动画）。
## rng 消耗次数保持 2 次（先 scale、后 rotation.y），避免打乱地图随机序列。
static func _add_tree(island: Island, local: Vector3, rng: RandomNumberGenerator) -> ResourceNode:
	var node := ResourceNode.new()
	node.setup(GameConst.RES_WOOD, GameConst.TREE_AMOUNT, false, false)
	node.island = island
	node.position = local
	var visual := Node3D.new()
	visual.name = "Visual"
	node.add_child(visual)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ink := MeshKit.PAPER_INK
	# 树干：扁平木色纸筒（半径 0.11 ≈ 宽 0.22，高 1.9）
	MeshKit.add_tube(st, Vector3(0.0, 0.0, 0.0), 0.11, 1.9, 6, C_TRUNK, C_TRUNK.darkened(0.15))
	# 树冠：3 片水平波浪边纸片，深→浅交替；每片下面垫一圈稍大的深紫衬底（纸片投影/剪边）
	var radii: Array = [1.10, 0.80, 0.50]
	var heights: Array = [2.2, 2.9, 3.5]
	# 顶层用中色而非最浅色：受光叠加后最浅色会过亮发白，纸层色阶读不出来
	var colors: Array = [C_LEAF_DEEP, C_LEAF_MID, C_LEAF_MID.lightened(0.12)]
	for k in range(3):
		var y: float = heights[k]
		var r: float = radii[k]
		MeshKit.add_disc(st, Vector3(0.0, y - 0.02, 0.0), r + 0.09, 9 - k, 0.11, float(k) * 1.3, 0.02, ink, ink, 54)
		MeshKit.add_disc(st, Vector3(0.0, y, 0.0), r, 9 - k, 0.11, float(k) * 1.3, 0.05, colors[k], colors[k].darkened(0.25), 54)
	var mi := MeshInstance3D.new()
	mi.name = "PaperTree"
	mi.mesh = st.commit()
	mi.material_override = MeshKit.paper_vertex_material()
	visual.add_child(mi)

	var s: float = rng.randf_range(0.85, 1.3)
	node.base_scale = Vector3(s, s, s)
	visual.scale = Vector3(0.05, 0.05, 0.05)
	visual.rotation.y = rng.randf_range(0.0, TAU)
	node.visual_root = visual
	Visibility.apply_layers(node, island.layer_mask)
	island.add_child(node)
	# 九阶段：长出动画（新树/开局树都从很小长到基础缩放）
	node.play_grow()
	return node


## 九阶段：树木耗尽后调用——统计岛上存活树（未耗尽），≤ TREE_MIN_TREES 时立刻在林场附近补种新树（直到 >3 棵）。
## 这样林场/木头依旧不会枯竭，同时保留「树变少→新树长出」的可见过程。
static func on_tree_depleted(island: Island) -> void:
	if island == null:
		return
	var alive := 0
	for node in island.resource_nodes:
		if is_instance_valid(node) and node.res_type == GameConst.RES_WOOD and not node.depleted:
			alive += 1
	var spawned := 0
	while alive <= GameConst.TREE_MIN_TREES and spawned < 6:
		var pos := _pick_regrow_position(island)
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var tree := _add_tree(island, pos, rng)
		tree.regrown = true
		island.resource_nodes.append(tree)
		alive += 1
		spawned += 1


## 九阶段调整：补种的新树生成在林场附近（围绕林场 4.2–8.5；近处挤满时放宽到 11，绝不在全岛随机撒点）。
## 仍避开建筑占位与已有树木，并限制在岛屿轮廓内。
static func _pick_regrow_position(island: Island) -> Vector3:
	var radius: float = island.radius
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var sites: Array = island.building_sites
	# 林场节点位置（island 局部坐标）；缺失时退回岛屿外环
	var camp_pos := Vector3(radius * 0.55, 0.0, 0.0)
	if island.lumber_camp != null and is_instance_valid(island.lumber_camp):
		camp_pos = island.lumber_camp.position
	var best := _clamp_to_island(camp_pos + Vector3(4.5, 0.0, 2.5), radius * 0.78, 10.0)
	var best_clear := -INF
	for attempt in range(160):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(GameConst.TREE_REGROW_MIN_DIST, GameConst.TREE_REGROW_MAX_DIST) if attempt < 110 else rng.randf_range(GameConst.TREE_REGROW_MIN_DIST, GameConst.TREE_REGROW_FAR_DIST)
		var local := _clamp_to_island(camp_pos + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist), radius * 0.78, 10.0)
		# 岛缘夹紧后仍必须靠近林场（超过上限的候选直接丢弃，避免变相全岛随机）
		var camp_d: float = Vector2(local.x - camp_pos.x, local.z - camp_pos.z).length()
		if camp_d > GameConst.TREE_REGROW_MAX_FROM_CAMP:
			continue
		var clear: float = minf(_site_clearance(local, 0.9, sites, 0.0), camp_d - 3.8)
		for node in island.resource_nodes:
			if not is_instance_valid(node) or node.res_type != GameConst.RES_WOOD or node.depleted:
				continue
			var d: float = Vector2(node.position.x - local.x, node.position.z - local.z).length() - 2.6
			clear = minf(clear, d)
		if clear > best_clear:
			best_clear = clear
			best = local
		if clear >= 0.0:
			return local
	return best


static func _add_ore(island: Island, local: Vector3, res_type: int, _rng: RandomNumberGenerator) -> ResourceNode:
	var node := ResourceNode.new()
	node.setup(res_type, GameConst.ORE_AMOUNT, true, true)
	node.island = island
	node.position = local
	# 矿脉位于矿场内部：无地表模型，玩家不可见；NPC 进入矿场后采集
	Visibility.apply_layers(node, island.layer_mask)
	island.add_child(node)
	return node


# ---------------------------------------------------------------- 建筑占位 / 防重叠

## 固定建筑（含尚未建造的生产线/苍穹/发电厂/弩炮）预留占位，林场与矿场避让。
static func _reserved_sites() -> Array:
	var sites: Array = [
		{"name": "base", "pos": Vector3.ZERO, "radius": GameConst.SITE_RADIUS_BASE},
		{"name": "lab", "pos": GameConst.LAB_OFFSET, "radius": GameConst.SITE_RADIUS_LAB},
		{"name": "drone_pad", "pos": GameConst.PAD_OFFSET, "radius": GameConst.SITE_RADIUS_PAD},
		{"name": "sky_guard", "pos": GameConst.SKY_GUARD_OFFSET, "radius": GameConst.SITE_RADIUS_SKY},
		{"name": "power_plant", "pos": GameConst.POWER_PLANT_OFFSET, "radius": GameConst.SITE_RADIUS_POWER},
	]
	for i in range(GameConst.BALLISTA_OFFSETS.size()):
		sites.append({"name": "ballista_%d" % i, "pos": GameConst.BALLISTA_OFFSETS[i], "radius": GameConst.SITE_RADIUS_BALLISTA})
	return sites


## 在岛屿外环寻找一个与既有建筑保持间距的林场/矿场位置。
static func _pick_camp_position(sites: Array, radius: float, rng: RandomNumberGenerator, preferred_angle: float, angle_spread: float) -> Vector3:
	var best := Vector3(radius * 0.58, 0.0, 0.0)
	var best_clearance := -INF
	for attempt in range(150):
		var ang: float
		if attempt < 80 and angle_spread > 0.0:
			ang = preferred_angle + rng.randf_range(-angle_spread, angle_spread)
		else:
			ang = rng.randf_range(0.0, TAU)
		var dist: float = radius * rng.randf_range(0.5, 0.7)
		var pos := Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		pos = _clamp_to_island(pos, radius * 0.78, 9.0)
		var clearance: float = _site_clearance(pos, GameConst.SITE_RADIUS_CAMP, sites, 0.9)
		if clearance > best_clearance:
			best_clearance = clearance
			best = pos
		if clearance >= 0.0:
			return pos
	return best


static func _find_tree_position(sites: Array, forest_pos: Vector3, radius: float, rng: RandomNumberGenerator) -> Vector3:
	var best := _clamp_to_island(forest_pos + Vector3(4.5, 0.0, 2.5), radius * 0.78, 10.0)
	var best_clearance := -INF
	for attempt in range(24):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(1.5, 8.5)
		var local := _clamp_to_island(forest_pos + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist), radius * 0.78, 10.0)
		var clearance: float = _site_clearance(local, 0.9, sites, 0.0)
		if clearance > best_clearance:
			best_clearance = clearance
			best = local
		if clearance >= 0.0:
			return local
	return best


static func _site_clearance(local: Vector3, footprint_radius: float, sites: Array, margin: float) -> float:
	var best := INF
	for s in sites:
		var site: Dictionary = s
		var p: Vector3 = site["pos"]
		var d: float = Vector2(local.x - p.x, local.z - p.z).length()
		best = minf(best, d - float(site["radius"]) - footprint_radius - margin)
	return best


# ---------------------------------------------------------------- 工具

static func _clamp_to_island(local: Vector3, max_r: float, min_r: float = 0.0) -> Vector3:
	var flat := Vector2(local.x, local.z)
	if flat.length() > max_r:
		flat = flat.normalized() * max_r
	elif flat.length() < min_r:
		if flat.length() < 0.001:
			flat = Vector2(1.0, 0.0)
		flat = flat.normalized() * min_r
	return Vector3(flat.x, 0.0, flat.y)
