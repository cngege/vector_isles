class_name Buildings
extends RefCounted
## 岛屿建筑：基地、林场、矿场、研究所、无人机生产线发射塔、苍穹塔、弩炮。
## 五阶段：细化基地/研究所/无人机生产线/弩炮建模；所有建筑构建完成后统一写入本岛渲染层。

const WOOD := Color(0.396078, 0.294118, 0.196078)
const DARK_METAL := Color(0.22, 0.24, 0.27)
const LIGHT_METAL := Color(0.62, 0.66, 0.72)
const GLASS := Color(0.35, 0.72, 0.95)
const CONCRETE := Color(0.46, 0.48, 0.51)

# 基地 / 研究所的剪纸配色（与 MeshKit 的纸感材质、UI 主题深紫配套）
const C_PAPER_WALL := Color("#F3EBDC")   # 纸白墙
const C_PAPER_SIDE := Color("#D9CDB7")   # 侧墙 / 次层纸
const C_PAPER_METAL := Color("#8FA3B0")  # 纸金属
const C_GOLD := Color("#E9B949")         # 金
const C_WINDOW := Color("#8FD7E8")       # 窗纸片
const C_DOME_LIGHT := Color("#BFE3EA")   # 圆顶纸浅
const C_DOME_MID := Color("#8FBFCB")     # 圆顶纸中
const C_DOME_DEEP := Color("#6E9BA8")    # 圆顶纸深


# ---------------------------------------------------------------- 十二阶段：设施视觉缩放

## 十二阶段：把设施根节点视觉整体缩放设为 0.8（幂等赋值，不乘算——升级重建 children 后仍为 0.8，不会叠成 0.64）。
## 只改 scale：设施 position / 占位 / 点击与悬停判定半径保持原值；子网格、标签、纸片投影与 Highlight（光环/提示）随根节点一起缩放。
## 每个 add_* / _build_* 入口都会调用：覆盖初始固定设施，以及弩炮/发电厂/无人机发射塔/苍穹塔的动态创建与升级重建。
static func apply_facility_scale(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.scale = Vector3.ONE * GameConst.FACILITY_VISUAL_SCALE


static func add_base(island: Island, state: PlayerState) -> Node3D:
	var base := Node3D.new()
	base.name = "Base"
	var color: Color = state.color
	var ink := MeshKit.PAPER_INK
	_add_paper_shadow(base, 6.2)
	# 整个城堡 = 1 个合并纸片网格（底板 / 墙体 / 屋顶纸层 / 剪边 / 窗片 / 旗串），1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# —— 平台：3 层错位纸盘（纸白 → 侧墙色 → 纸金属），每层下面垫深紫剪边 ——
	_paper_disc(st, Vector3(0, 0.60, 0), 5.65, 18, 0.020, 0.0, 0.60, C_PAPER_WALL, C_PAPER_SIDE.darkened(0.22))
	_paper_disc(st, Vector3(0, 1.00, 0), 5.15, 16, 0.018, 1.1, 0.40, C_PAPER_SIDE, C_PAPER_SIDE.darkened(0.28))
	_paper_disc(st, Vector3(0, 1.22, 0), 4.75, 16, 0.016, 0.3, 0.22, C_PAPER_METAL, C_PAPER_METAL.darkened(0.25))
	# —— 主楼：纸白墙体 + 墙脚腰线纸带（深 18%，外扩 0.07 当剪边）——
	_paper_box(st, Vector3(0, 2.995, 0), Vector3(4.7, 3.55, 4.7), C_PAPER_SIDE, C_PAPER_WALL)
	_paper_box(st, Vector3(0, 1.76, 0), Vector3(4.84, 0.42, 4.84), C_PAPER_SIDE.darkened(0.18), C_PAPER_SIDE.darkened(0.30))
	# —— 檐口：2 层错位纸片（下层深 20% 外扩 0.12 当剪边，上层玩家色）——
	_paper_box(st, Vector3(0, 4.87, 0), Vector3(5.10, 0.20, 5.10), ink, ink)
	_paper_box(st, Vector3(0, 5.07, 0), Vector3(4.86, 0.20, 4.86), color.darkened(0.2), color.darkened(0.35))
	# —— 四坡屋顶：单层陡峭玩家色纸锥（层叠裙边），45° 俯视下能读出金字塔剪影 ——
	_paper_cone(st, Vector3(0, 5.17, 0), 2.62 * 1.4142, 0.45, 4, PI * 0.25, ink)
	_paper_cone(st, Vector3(0, 5.29, 0), 2.38 * 1.4142, 3.20, 4, PI * 0.25, color)
	# 屋顶顶冠：金色小方台 + 玩家色尖顶
	_paper_box(st, Vector3(0, 8.58, 0), Vector3(0.60, 0.14, 0.60), C_GOLD, C_GOLD.darkened(0.25))
	_paper_cone(st, Vector3(0, 8.65, 0), 0.42 * 1.4142, 0.55, 4, PI * 0.25, color)
	# —— 四角塔楼：纸筒身 + 2 层错位锥顶（玩家色），剪影一眼可辨「城堡」——
	for cx in [-2.75, 2.75]:
		for cz in [-2.75, 2.75]:
			var c := Vector3(cx, 1.22, cz)
			MeshKit.add_tube(st, c, 0.86, 2.55, 10, C_PAPER_SIDE, C_PAPER_SIDE.darkened(0.2))
			_paper_disc(st, c + Vector3(0, 2.72, 0), 1.12, 10, 0.02, 0.0, 0.14, ink, ink)
			_paper_disc(st, c + Vector3(0, 2.86, 0), 1.02, 10, 0.02, 0.5, 0.14, color.darkened(0.2), color.darkened(0.35))
			_paper_cone(st, c + Vector3(0, 2.98, 0), 1.08, 0.30, 10, 0.0, ink)
			_paper_cone(st, c + Vector3(0, 3.06, 0), 0.94, 1.22, 10, 0.0, color)
	# —— 正面大门：深紫门洞纸片 + 玩家色门楣 + 2 层台阶 ——
	_paper_card(st, Vector3(0, 1.22, 2.37), 1.5, 2.15, 0.0, ink)
	_paper_card(st, Vector3(0, 1.22, 2.41), 1.2, 1.85, 0.0, C_PAPER_SIDE.darkened(0.35))
	_paper_card(st, Vector3(0, 3.37, 2.40), 1.9, 0.34, 0.0, color)
	_paper_card(st, Vector3(0, 3.71, 2.42), 1.7, 0.14, 0.0, ink)
	_paper_box(st, Vector3(0, 1.11, 5.05), Vector3(2.4, 0.22, 0.7), C_PAPER_WALL, C_PAPER_SIDE)
	_paper_box(st, Vector3(0, 0.80, 5.55), Vector3(2.8, 0.40, 0.6), C_PAPER_SIDE, C_PAPER_SIDE.darkened(0.28))
	# —— 窗：扁平小纸片（每面 2 排 × 2 片，窗色 #8FD7E8），深紫窗框纸片垫底 ——
	for side in range(4):
		for row in range(2):
			for col in [-1, 1]:
				var p := Vector3(col * 1.25, 2.35 + row * 1.15, 2.37).rotated(Vector3.UP, deg_to_rad(float(side) * 90.0))
				_paper_card(st, p, 0.74, 0.74, float(side) * 90.0, ink)
				_paper_card(st, p + Vector3(0, 0.06, 0.03).rotated(Vector3.UP, deg_to_rad(float(side) * 90.0)), 0.62, 0.62, float(side) * 90.0, C_WINDOW)
	# —— 剪纸三角旗串：正面檐口下的三角小旗（玩家色 / 金色交替）——
	for i in range(7):
		var t: float = float(i) / 6.0
		var fx: float = lerpf(-1.7, 1.7, t)
		var fy: float = 4.75 - sin(t * PI) * 0.30
		_paper_card(st, Vector3(fx, fy - 0.55, 2.58), 0.50, 0.55, 0.0, color if i % 2 == 0 else C_GOLD, true)
	# —— 旗杆 + 大旗（玩家色），剪影标记 ——
	_paper_card(st, Vector3(0, 8.72, -0.02), 0.12, 1.00, 0.0, C_PAPER_METAL)
	_paper_card(st, Vector3(0.58, 9.18, -0.03), 1.10, 0.56, 0.0, color)
	_paper_card(st, Vector3(0.58, 9.09, -0.05), 1.10, 0.10, 0.0, C_GOLD)
	var castle := MeshInstance3D.new()
	castle.name = "PaperCastle"
	castle.mesh = st.commit()
	castle.material_override = MeshKit.paper_vertex_material()
	base.add_child(castle)
	# —— 发光件（少量，energy 1.2–1.6）：塔楼灯 4 + 门灯 2 + 顶灯 1 ——
	for cx in [-2.75, 2.75]:
		for cz in [-2.75, 2.75]:
			_glow_box(base, Vector3(0.2, 0.2, 0.2), Vector3(cx, 3.6, cz), Color(1.0, 0.85, 0.45))
	for sx in [-1.25, 1.25]:
		_glow_box(base, Vector3(0.16, 0.34, 0.1), Vector3(sx, 2.75, 2.44), Color(1.0, 0.82, 0.4))
	var top_lamp := _glow_sphere(base, 0.17, Vector3(0, 9.28, 0), Color(1.0, 0.9, 0.45))
	top_lamp.material_override = MeshKit.emissive(Color(1.0, 0.9, 0.45), 1.4)
	MeshKit.label3d(base, "基地", Vector3(0, 10.3, 0), color, 64)
	island.add_child(base)
	Visibility.apply_layers(base, island.layer_mask)
	apply_facility_scale(base)
	return base


static func add_lumber_camp(island: Island, pos: Vector3) -> Node3D:
	var camp := Node3D.new()
	camp.name = "LumberCamp"
	camp.position = pos
	var ink := MeshKit.PAPER_INK
	var wood := Color("#A9744F")        # 木色
	var wood_dark := Color("#7C5436")   # 深木 / 屋顶
	var leaf := Color("#6FA35A")        # 草绿纸
	_add_paper_shadow(camp, 3.5)
	# 整个林场 = 1 个合并纸片网格（草垫 / 木屋 / 屋顶纸层 / 圆木堆 / 纸树 / 剪边），1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# —— 草垫：2 层错位纸盘（纸侧色 → 草绿），每层下面垫深紫剪边 ——
	_paper_disc(st, Vector3(0, 0.14, 0), 3.25, 14, 0.020, 0.0, 0.14, C_PAPER_SIDE, C_PAPER_SIDE.darkened(0.25))
	_paper_disc(st, Vector3(0, 0.22, 0), 2.88, 14, 0.018, 0.7, 0.08, leaf.lightened(0.22), leaf.darkened(0.2))
	# —— 木屋：木色墙体 + 深紫墙脚剪边 + 深木腰线纸带 ——
	_paper_box(st, Vector3(-0.5, 1.24, -0.3), Vector3(3.30, 2.04, 2.80), wood, wood.lightened(0.12))
	_paper_box(st, Vector3(-0.5, 0.36, -0.3), Vector3(3.50, 0.28, 3.00), ink, ink)
	_paper_box(st, Vector3(-0.5, 0.65, -0.3), Vector3(3.40, 0.30, 2.90), wood_dark, wood_dark.darkened(0.2))
	# —— 四坡屋顶：深木主纸片 + 深紫衬底裙边 + 上层浅木小尖顶 ——
	_paper_cone(st, Vector3(-0.5, 2.22, -0.3), 2.15 * 1.4142, 0.40, 4, PI * 0.25, ink)
	_paper_cone(st, Vector3(-0.5, 2.34, -0.3), 1.98 * 1.4142, 1.55, 4, PI * 0.25, wood_dark)
	_paper_cone(st, Vector3(-0.5, 3.25, -0.3), 1.10 * 1.4142, 0.95, 4, PI * 0.25, wood_dark.lightened(0.18))
	# —— 正面门洞 + 两扇窗纸片（深紫框垫底）——
	_paper_card(st, Vector3(-0.5, 0.22, 1.12), 1.10, 1.55, 0.0, ink)
	_paper_card(st, Vector3(-0.5, 0.22, 1.15), 0.86, 1.32, 0.0, wood_dark.darkened(0.25))
	for wx in [-1.55, 0.55]:
		_paper_card(st, Vector3(wx, 1.18, 1.12), 0.72, 0.72, 0.0, ink)
		_paper_card(st, Vector3(wx, 1.24, 1.15), 0.60, 0.60, 0.0, C_WINDOW)
	# —— 圆木堆：3 根横向纸卷（品字堆叠，两端露出年轮浅色纸片）——
	_paper_log(st, Vector3(2.05, 0.54, 0.20), 0.32, 3.0, Vector3(0, 0, 1), wood, C_PAPER_WALL)
	_paper_log(st, Vector3(2.72, 0.54, 0.20), 0.32, 3.0, Vector3(0, 0, 1), wood.lightened(0.08), C_PAPER_WALL)
	_paper_log(st, Vector3(2.38, 1.09, 0.20), 0.32, 3.0, Vector3(0, 0, 1), wood_dark.lightened(0.1), C_PAPER_WALL)
	# —— 屋后纸树：纸筒树干 + 2 层锥形树冠（草绿 + 深紫衬底）——
	for t in [Vector3(-1.95, 0.22, -2.35), Vector3(0.85, 0.22, -2.50)]:
		MeshKit.add_tube(st, t, 0.16, 0.70, 6, wood_dark, wood_dark)
		_paper_cone(st, t + Vector3(0, 0.62, 0), 0.86, 1.15, 6, 0.0, ink)
		_paper_cone(st, t + Vector3(0, 0.72, 0), 0.74, 1.20, 6, 0.0, leaf)
		_paper_cone(st, t + Vector3(0, 1.42, 0), 0.56, 1.00, 6, 0.5, leaf.lightened(0.16))
	var hut := MeshInstance3D.new()
	hut.name = "PaperLumberCamp"
	hut.mesh = st.commit()
	hut.material_override = MeshKit.paper_vertex_material()
	camp.add_child(hut)
	MeshKit.label3d(camp, "林场", Vector3(0, 5.2, 0), Color(0.55, 0.9, 0.55), 64)
	# 十一阶段补充：光标悬停高亮（金色描边 + 地面光环 + 点击提示）
	_attach_highlight(camp, GameConst.HOVER_PROMPT_LUMBER, 6.55, GameConst.HOVER_RING_RADIUS_LUMBER)
	island.add_child(camp)
	Visibility.apply_layers(camp, island.layer_mask)
	apply_facility_scale(camp)
	return camp


static func add_mine_camp(island: Island, pos: Vector3) -> Node3D:
	var camp := Node3D.new()
	camp.name = "MineCamp"
	camp.position = pos
	var ink := MeshKit.PAPER_INK
	var wood := Color("#A9744F")        # 木色
	var wood_dark := Color("#7C5436")   # 深木
	var stone := Color("#8B8E99")       # 纸石
	var coal := Color("#3B3A45")        # 煤
	_add_paper_shadow(camp, 3.6)
	# 整个矿场 = 1 个合并纸片网格（石垫 / 洞口木框 / 矿车轨道 / 煤堆 / 剪边），1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# —— 石垫：2 层错位纸盘（纸金属 → 纸石），每层下面垫深紫剪边 ——
	_paper_disc(st, Vector3(0, 0.14, 0), 3.40, 16, 0.020, 0.0, 0.14, C_PAPER_METAL, C_PAPER_METAL.darkened(0.28))
	_paper_disc(st, Vector3(0, 0.22, 0), 3.00, 16, 0.018, 0.8, 0.08, stone.lightened(0.25), stone.darkened(0.2))
	# —— 山体：纸石大方块 + 深紫墙脚剪边 + 后排石阶纸层 ——
	_paper_box(st, Vector3(0, 1.70, -0.95), Vector3(4.60, 2.96, 2.46), stone.lightened(0.10), stone.lightened(0.24))
	_paper_box(st, Vector3(0, 0.36, -0.95), Vector3(4.80, 0.28, 2.66), ink, ink)
	_paper_box(st, Vector3(0, 3.34, -1.20), Vector3(3.30, 0.34, 1.70), stone.darkened(0.04), stone.lightened(0.22))
	_paper_box(st, Vector3(0, 0.70, -0.95), Vector3(4.70, 0.34, 2.56), stone.darkened(0.22), stone.darkened(0.35))
	# —— 洞口：深紫洞纸片 + 洞口木框（左右立柱 + 横梁 + 斜撑）——
	_paper_card(st, Vector3(0, 0.22, 0.30), 2.44, 2.30, 0.0, ink)
	_paper_card(st, Vector3(0, 0.22, 0.33), 2.16, 2.08, 0.0, ink.lightened(0.06))
	_paper_box(st, Vector3(-1.30, 1.44, 0.42), Vector3(0.46, 2.44, 0.46), wood_dark, wood)
	_paper_box(st, Vector3(1.30, 1.44, 0.42), Vector3(0.46, 2.44, 0.46), wood_dark, wood)
	_paper_box(st, Vector3(0, 2.80, 0.42), Vector3(3.36, 0.40, 0.54), wood, wood.darkened(0.15))
	_paper_box(st, Vector3(0, 1.40, 0.36), Vector3(0.26, 2.30, 0.24), wood_dark.darkened(0.2), wood_dark)
	# —— 矿车轨道（两根深紫纸条）+ 枕木纸片 ——
	_paper_box(st, Vector3(-0.52, 0.30, 1.75), Vector3(0.16, 0.14, 2.60), ink, ink)
	_paper_box(st, Vector3(0.52, 0.30, 1.75), Vector3(0.16, 0.14, 2.60), ink, ink)
	for i in range(3):
		_paper_box(st, Vector3(0, 0.25, 0.85 + i * 0.80), Vector3(1.50, 0.06, 0.24), wood_dark, wood_dark)
	# —— 矿车：纸金属车斗 + 金色纸带 + 深紫车轮纸片 ——
	_paper_box(st, Vector3(0, 0.84, 2.05), Vector3(1.12, 0.72, 1.16), C_PAPER_METAL, C_PAPER_METAL.lightened(0.15))
	_paper_box(st, Vector3(0, 0.40, 2.05), Vector3(1.24, 0.14, 1.28), ink, ink)
	_paper_box(st, Vector3(0, 0.62, 2.05), Vector3(1.18, 0.16, 1.22), C_GOLD, C_GOLD.darkened(0.25))
	for sx in [-0.66, 0.66]:
		_paper_card(st, Vector3(sx, 0.30, 2.05), 0.46, 0.46, 90.0, ink)
	# —— 煤堆：层叠多边形煤纸片（深 → 浅两层）——
	_paper_cone(st, Vector3(-1.75, 0.22, 1.55), 1.00, 0.86, 6, 0.0, ink)
	_paper_cone(st, Vector3(-1.75, 0.30, 1.55), 0.88, 0.92, 6, 0.0, coal)
	_paper_cone(st, Vector3(-1.72, 0.74, 1.52), 0.54, 0.62, 6, 0.6, coal.lightened(0.22))
	_paper_cone(st, Vector3(-0.95, 0.22, 2.25), 0.62, 0.52, 5, 0.3, coal.darkened(0.15))
	_paper_cone(st, Vector3(1.80, 0.22, 1.70), 0.70, 0.60, 6, 0.4, coal.lightened(0.10))
	var mine := MeshInstance3D.new()
	mine.name = "PaperMineCamp"
	mine.mesh = st.commit()
	mine.material_override = MeshKit.paper_vertex_material()
	camp.add_child(mine)
	# —— 矿灯（发光件，energy 1.2–1.6）：横梁下挂灯 ——
	_glow_box(camp, Vector3(0.2, 0.2, 0.2), Vector3(0, 2.5, 0.62), Color(1.0, 0.72, 0.35))
	MeshKit.label3d(camp, "矿场", Vector3(0, 4.5, 0), Color(1.0, 0.78, 0.4), 64)
	# 十一阶段补充：光标悬停高亮（金色描边 + 地面光环 + 点击提示）
	_attach_highlight(camp, GameConst.HOVER_PROMPT_MINE, 5.85, GameConst.HOVER_RING_RADIUS_MINE)
	island.add_child(camp)
	Visibility.apply_layers(camp, island.layer_mask)
	apply_facility_scale(camp)
	return camp


static func add_research_lab(island: Island, state: PlayerState) -> Node3D:
	var lab := Node3D.new()
	lab.name = "ResearchLab"
	lab.position = GameConst.LAB_OFFSET
	var color: Color = state.color
	var ink := MeshKit.PAPER_INK
	_add_paper_shadow(lab, 4.7)
	# 整个圆顶实验楼 = 1 个合并纸片网格，1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# —— 平台：2 层错位纸盘（纸白 + 纸金属），带深紫剪边 ——
	_paper_disc(st, Vector3(0, 0.52, 0), 4.20, 16, 0.020, 0.0, 0.52, C_PAPER_WALL, C_PAPER_SIDE.darkened(0.22))
	_paper_disc(st, Vector3(0, 0.86, 0), 3.72, 14, 0.018, 0.8, 0.34, C_PAPER_METAL, C_PAPER_METAL.darkened(0.25))
	# —— 主体：纸白实验楼（16 边纸筒身，立面读作圆角楼体）+ 腰线纸带 ——
	MeshKit.add_tube(st, Vector3(0, 0.86, 0), 2.95, 2.55, 16, C_PAPER_WALL, C_PAPER_SIDE)
	_paper_disc(st, Vector3(0, 1.52, 0), 3.04, 16, 0.012, 0.4, 0.40, C_PAPER_SIDE.darkened(0.18), C_PAPER_SIDE.darkened(0.30))
	# —— 檐口：3 层错位纸片（下层深 20% 外扩 0.12 当剪边，上层玩家色）——
	_paper_disc(st, Vector3(0, 3.52, 0), 3.42, 18, 0.020, 0.2, 0.18, ink, ink)
	_paper_disc(st, Vector3(0, 3.70, 0), 3.24, 18, 0.020, 1.2, 0.18, color.darkened(0.2), color.darkened(0.35))
	_paper_disc(st, Vector3(0, 3.86, 0), 3.02, 18, 0.020, 2.0, 0.16, color, color.darkened(0.28))
	# —— 圆顶：3 层同心纸盘逐层收小抬升（剪纸穹顶），顶冠金色 + 玩家色尖顶 ——
	_paper_disc(st, Vector3(0, 4.28, 0), 2.50, 14, 0.024, 0.0, 0.34, ink, ink)
	_paper_disc(st, Vector3(0, 4.42, 0), 2.32, 14, 0.024, 0.6, 0.34, C_DOME_LIGHT, C_DOME_MID)
	_paper_disc(st, Vector3(0, 4.90, 0), 1.74, 12, 0.026, 1.4, 0.34, ink, ink)
	_paper_disc(st, Vector3(0, 5.04, 0), 1.58, 12, 0.026, 2.0, 0.34, C_DOME_MID, C_DOME_DEEP)
	_paper_disc(st, Vector3(0, 5.50, 0), 1.00, 10, 0.028, 0.3, 0.30, ink, ink)
	_paper_disc(st, Vector3(0, 5.62, 0), 0.86, 10, 0.028, 0.9, 0.30, C_DOME_LIGHT, C_DOME_MID)
	_paper_disc(st, Vector3(0, 6.02, 0), 0.42, 8, 0.03, 0.0, 0.20, C_GOLD, C_GOLD.darkened(0.25))
	_paper_cone(st, Vector3(0, 6.20, 0), 0.28, 0.72, 8, 0.0, color)
	# —— 侧面弧形实验舱：纸筒 + 2 层错位小圆顶（玩家色 + 圆顶色）——
	var pod := Vector3(3.05, 0.86, -1.35)
	MeshKit.add_tube(st, pod, 1.55, 1.95, 12, C_PAPER_SIDE, C_PAPER_SIDE.darkened(0.2))
	_paper_disc(st, pod + Vector3(0, 2.02, 0), 1.82, 12, 0.02, 0.0, 0.14, ink, ink)
	_paper_disc(st, pod + Vector3(0, 2.16, 0), 1.68, 12, 0.02, 0.7, 0.14, color.darkened(0.2), color.darkened(0.35))
	_paper_disc(st, pod + Vector3(0, 2.42, 0), 1.14, 10, 0.026, 1.3, 0.26, ink, ink)
	_paper_disc(st, pod + Vector3(0, 2.54, 0), 1.00, 10, 0.026, 1.9, 0.26, C_DOME_LIGHT, C_DOME_MID)
	# —— 窗：扁平小纸片（8 面 × 1 片，窗色 #8FD7E8），深紫窗框垫底 ——
	for i in range(8):
		var a: float = TAU * float(i) / 8.0 + TAU / 16.0
		var rot_deg: float = -rad_to_deg(a) + 90.0
		var n := Vector3(cos(a), 0.0, sin(a))
		_paper_card(st, Vector3(0, 2.45, 0) + n * 2.93, 0.96, 1.16, rot_deg, ink)
		_paper_card(st, Vector3(0, 2.52, 0) + n * 2.97, 0.80, 1.00, rot_deg, C_WINDOW)
	# —— 门：深紫门洞纸片 + 玩家色门楣 + 2 层台阶 ——
	_paper_card(st, Vector3(0, 0.86, 3.00), 1.4, 1.9, 0.0, ink)
	_paper_card(st, Vector3(0, 0.86, 3.04), 1.1, 1.62, 0.0, C_PAPER_SIDE.darkened(0.35))
	_paper_card(st, Vector3(0, 2.76, 3.03), 1.8, 0.30, 0.0, color)
	_paper_box(st, Vector3(0, 0.75, 3.62), Vector3(2.2, 0.22, 0.7), C_PAPER_WALL, C_PAPER_SIDE)
	_paper_box(st, Vector3(0, 0.46, 4.12), Vector3(2.6, 0.40, 0.6), C_PAPER_SIDE, C_PAPER_SIDE.darkened(0.28))
	# —— 天线杆 + 通讯碟（纸金属扁片）——
	_paper_card(st, Vector3(-2.55, 0.86, 1.85), 0.18, 3.05, 0.0, C_PAPER_METAL)
	_paper_card(st, Vector3(-2.55, 3.86, 1.88), 1.6, 0.16, 0.0, C_PAPER_METAL.lightened(0.18))
	var dome_mesh := MeshInstance3D.new()
	dome_mesh.name = "PaperLab"
	dome_mesh.mesh = st.commit()
	dome_mesh.material_override = MeshKit.paper_vertex_material()
	lab.add_child(dome_mesh)
	# —— 发光件（少量，energy 1.2–1.6）：顶部信号灯 2 + 天线顶灯 1 + 圆顶尖灯 1 ——
	for sx in [-1.9, 1.9]:
		_glow_box(lab, Vector3(0.16, 0.16, 0.16), Vector3(sx, 4.12, 2.1), Color(1.0, 0.42, 0.35))
	var ant_lamp := _glow_sphere(lab, 0.17, Vector3(-2.55, 4.14, 1.85), color)
	ant_lamp.material_override = MeshKit.emissive(color, 1.4)
	var top_lamp := _glow_sphere(lab, 0.20, Vector3(0, 7.02, 0), color)
	top_lamp.material_override = MeshKit.emissive(color, 1.4)
	MeshKit.label3d(lab, "研究所", Vector3(0, 8.4, 0), Color(0.55, 0.85, 1.0), 64)
	island.add_child(lab)
	Visibility.apply_layers(lab, island.layer_mask)
	apply_facility_scale(lab)
	state.lab_node = lab
	island.lab_node = lab
	return lab


static func add_drone_pad(island: Island, state: PlayerState) -> Node3D:
	var pad := Node3D.new()
	pad.name = "DronePad"
	pad.position = GameConst.PAD_OFFSET
	var color: Color = state.color
	var ink := MeshKit.PAPER_INK
	_add_paper_shadow(pad, 4.9)
	# 整个发射塔 = 1 个合并纸片网格（平台 / 龙门吊 / 控制塔 / 燃料罐 / 无人机 / 补给箱），1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# —— 发射平台：纸金属底盘 + 玩家色着陆环（深紫剪边垫底）+ 深色内盘 ——
	_paper_disc(st, Vector3(0, 0.60, 0), 4.30, 18, 0.020, 0.0, 0.60, C_PAPER_METAL, C_PAPER_METAL.darkened(0.25))
	MeshKit.add_ring(st, Vector3(0, 0.69, 0), 3.80, 2.40, 16, 0.018, 0.8, 0.03, ink, ink, 96)
	MeshKit.add_ring(st, Vector3(0, 0.72, 0), 3.66, 2.54, 16, 0.018, 0.8, 0.09, color, color.darkened(0.30), 96)
	_paper_disc(st, Vector3(0, 0.68, 0), 2.52, 12, 0.014, 0.4, 0.08, Color(0.30, 0.32, 0.40), ink)
	# —— 十字标线：两条平铺的纸白纸带（深紫衬底当剪边）——
	_paper_box(st, Vector3(0, 0.730, 0), Vector3(3.90, 0.04, 0.62), ink, ink)
	_paper_box(st, Vector3(0, 0.730, 0), Vector3(0.62, 0.04, 3.90), ink, ink)
	_paper_box(st, Vector3(0, 0.760, 0), Vector3(3.70, 0.05, 0.42), C_PAPER_WALL.darkened(0.12), C_PAPER_WALL)
	_paper_box(st, Vector3(0, 0.760, 0), Vector3(0.42, 0.05, 3.70), C_PAPER_WALL.darkened(0.12), C_PAPER_WALL)
	_paper_disc(st, Vector3(0, 0.80, 0), 0.52, 8, 0.03, 0.0, 0.05, C_GOLD, C_GOLD.darkened(0.25))
	# —— 龙门吊：两根纸柱（纸白柱身 + 纸金属柱脚）+ 玩家色横梁 + 小车 / 吊索 / 金色吊钩 ——
	for sx in [-2.5, 2.5]:
		_paper_disc(st, Vector3(sx, 0.74, -2.9), 0.52, 8, 0.02, 0.0, 0.14, C_PAPER_WALL, C_PAPER_SIDE)
		_paper_box(st, Vector3(sx, 2.75, -2.9), Vector3(0.46, 4.10, 0.46), C_PAPER_SIDE, C_PAPER_WALL)
		_paper_box(st, Vector3(sx, 1.32, -2.9), Vector3(0.62, 0.66, 0.62), C_PAPER_METAL, C_PAPER_METAL.lightened(0.10))
	_paper_box(st, Vector3(0, 4.88, -2.9), Vector3(6.10, 0.16, 0.64), ink, ink)
	_paper_box(st, Vector3(0, 5.06, -2.9), Vector3(5.84, 0.38, 0.50), color.darkened(0.20), color)
	_paper_box(st, Vector3(0.9, 4.64, -2.9), Vector3(1.0, 0.36, 0.84), C_PAPER_METAL, C_PAPER_METAL.lightened(0.12))
	_paper_card(st, Vector3(0.9, 3.36, -2.9), 0.10, 1.12, 0.0, C_GOLD.darkened(0.18))
	_paper_card(st, Vector3(0.9, 3.04, -2.9), 0.48, 0.34, 0.0, C_GOLD)
	# —— 控制塔：纸筒塔身 + 纸白塔台 + 玩家色两层檐口 + 窗纸片 + 天线杆 ——
	var tw := Vector3(3.5, 0.0, -3.2)
	_paper_disc(st, tw + Vector3(0, 0.42, 0), 1.05, 10, 0.02, 0.0, 0.42, C_PAPER_SIDE, C_PAPER_SIDE.darkened(0.28))
	MeshKit.add_tube(st, tw + Vector3(0, 0.42, 0), 0.80, 3.0, 10, C_PAPER_WALL, C_PAPER_SIDE)
	_paper_disc(st, tw + Vector3(0, 1.40, 0), 0.88, 10, 0.012, 0.4, 0.30, C_PAPER_SIDE.darkened(0.18), C_PAPER_SIDE.darkened(0.30))
	_paper_box(st, tw + Vector3(0, 3.98, 0), Vector3(1.90, 1.10, 1.70), C_PAPER_SIDE, C_PAPER_WALL)
	_paper_disc(st, tw + Vector3(0, 4.55, 0), 1.26, 12, 0.02, 0.0, 0.12, ink, ink)
	_paper_disc(st, tw + Vector3(0, 4.68, 0), 1.14, 12, 0.02, 0.7, 0.14, color.darkened(0.20), color.darkened(0.35))
	_paper_disc(st, tw + Vector3(0, 4.84, 0), 0.62, 8, 0.03, 0.0, 0.16, C_PAPER_METAL, C_PAPER_METAL.darkened(0.25))
	_paper_card(st, tw + Vector3(0, 3.72, 0.86), 1.62, 0.64, 0.0, ink)
	_paper_card(st, tw + Vector3(0, 3.78, 0.89), 1.42, 0.50, 0.0, C_WINDOW)
	_paper_card(st, tw + Vector3(0.96, 3.72, 0), 1.42, 0.64, 90.0, ink)
	_paper_card(st, tw + Vector3(0.99, 3.78, 0), 1.24, 0.50, 90.0, C_WINDOW)
	_paper_card(st, tw + Vector3(0, 4.92, 0), 0.12, 1.15, 0.0, C_PAPER_METAL)
	# —— 燃料罐：纸筒 + 玩家色箍 + 纸金属罐顶 ——
	for i in range(2):
		var tk := Vector3(-3.55, 0.60, 0.30 + i * 1.15)
		MeshKit.add_tube(st, tk, 0.55, 1.70, 10, C_PAPER_WALL, C_PAPER_SIDE)
		MeshKit.add_tube(st, tk + Vector3(0, 1.05, 0), 0.60, 0.24, 10, color, color.darkened(0.30))
		_paper_disc(st, tk + Vector3(0, 1.78, 0), 0.50, 8, 0.02, 0.0, 0.10, C_PAPER_METAL.lightened(0.10), C_PAPER_METAL.darkened(0.25))
	# —— 无人机挂架 + 两架待发无人机纸片 ——
	for sx in [-1.0, 1.0]:
		_paper_box(st, Vector3(sx, 1.10, -1.9), Vector3(0.16, 0.84, 0.16), C_PAPER_METAL, C_PAPER_METAL.lightened(0.10))
	_paper_box(st, Vector3(0, 1.56, -1.9), Vector3(2.40, 0.14, 0.96), C_PAPER_SIDE.darkened(0.18), C_PAPER_SIDE)
	for k in range(2):
		var dx: float = -0.62 + k * 1.24
		_paper_box(st, Vector3(dx, 1.75, -1.9), Vector3(0.66, 0.24, 1.00), color.darkened(0.10), color)
		for rx in [-0.44, 0.44]:
			for rz in [-0.40, 0.40]:
				MeshKit.add_disc(st, Vector3(dx + rx, 1.93, -1.9 + rz), 0.27, 6, 0.02, 0.0, 0.05, C_PAPER_WALL, ink, 18)
	# —— 补给箱：木色纸箱 + 纸白箱盖 ——
	for i in range(2):
		var cb := Vector3(-2.50 + i * 0.95, 0.60, 2.70 + i * 0.30)
		_paper_box(st, cb + Vector3(0, 0.40, 0), Vector3(0.80, 0.80, 0.80), WOOD.lightened(0.06), WOOD.lightened(0.18))
		_paper_box(st, cb + Vector3(0, 0.83, 0), Vector3(0.90, 0.08, 0.90), C_PAPER_WALL.darkened(0.08), C_PAPER_WALL)
	var tower_mesh := MeshInstance3D.new()
	tower_mesh.name = "PaperDronePad"
	tower_mesh.mesh = st.commit()
	tower_mesh.material_override = MeshKit.paper_vertex_material()
	pad.add_child(tower_mesh)
	# —— 发光件（少量，energy 1.3）：4 个绿色角灯 + 塔台窗带 + 塔顶红灯 ——
	for i in range(4):
		var a: float = TAU * (float(i) / 4.0 + 0.125)
		var p := Vector3(cos(a) * 3.1, 0.90, sin(a) * 3.1)
		_glow_box(pad, Vector3(0.40, 0.26, 0.40), p, Color(0.4, 1.0, 0.55)).material_override = MeshKit.emissive(Color(0.4, 1.0, 0.55), 1.3)
	_glow_box(pad, Vector3(1.30, 0.34, 0.08), tw + Vector3(0, 4.04, 0.93), Color(0.45, 0.92, 1.0)).material_override = MeshKit.emissive(Color(0.45, 0.92, 1.0), 1.3)
	_glow_sphere(pad, 0.13, tw + Vector3(0, 6.12, 0), Color(1.0, 0.35, 0.28)).material_override = MeshKit.emissive(Color(1.0, 0.35, 0.28), 1.4)
	MeshKit.label3d(pad, "无人机生产线", Vector3(0, 6.3, 0), color, 56)
	island.add_child(pad)
	Visibility.apply_layers(pad, island.layer_mask)
	apply_facility_scale(pad)
	state.drone_pad_node = pad
	island.drone_pad_node = pad
	return pad


static func add_sky_guard(island: Island, state: PlayerState) -> Node3D:
	var tower := Node3D.new()
	tower.name = "SkyGuard"
	tower.position = GameConst.SKY_GUARD_OFFSET
	var color: Color = state.color
	var ink := MeshKit.PAPER_INK
	_add_paper_shadow(tower, 3.1)
	# 整个苍穹塔 = 1 个合并纸片网格（塔基纸盘 / 纸筒塔身 / 转塔 / 双发射管 / 剪边），1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# —— 塔基：2 层错位纸盘（纸金属 → 纸白），每层下面垫深紫剪边 ——
	_paper_disc(st, Vector3(0, 0.50, 0), 2.75, 14, 0.020, 0.0, 0.50, C_PAPER_METAL, C_PAPER_METAL.darkened(0.28))
	_paper_disc(st, Vector3(0, 0.86, 0), 2.32, 14, 0.018, 0.7, 0.30, C_PAPER_WALL, C_PAPER_SIDE.darkened(0.25))
	# —— 塔身：纸筒 + 腰线纸环 + 玩家色识别环 ——
	MeshKit.add_tube(st, Vector3(0, 0.86, 0), 1.52, 1.90, 12, C_PAPER_SIDE, C_PAPER_SIDE.darkened(0.2))
	_paper_disc(st, Vector3(0, 1.30, 0), 1.66, 12, 0.02, 0.0, 0.20, ink, ink)
	_paper_disc(st, Vector3(0, 1.42, 0), 1.58, 12, 0.02, 0.5, 0.12, color, color.darkened(0.3))
	_paper_disc(st, Vector3(0, 2.76, 0), 1.92, 12, 0.02, 0.0, 0.22, ink, ink)
	_paper_disc(st, Vector3(0, 2.90, 0), 1.78, 12, 0.02, 0.5, 0.14, C_PAPER_METAL, C_PAPER_METAL.darkened(0.28))
	# —— 雷达罩：纸白转塔 + 玩家色锥顶 + 深紫衬底裙边 ——
	MeshKit.add_tube(st, Vector3(0, 2.90, 0), 1.18, 1.20, 10, C_PAPER_WALL, C_PAPER_SIDE)
	_paper_cone(st, Vector3(0, 4.06, 0), 1.52, 0.42, 10, 0.0, ink)
	_paper_cone(st, Vector3(0, 4.16, 0), 1.36, 1.15, 10, 0.0, color)
	_paper_cone(st, Vector3(0, 4.78, 0), 0.72, 0.70, 10, 0.5, color.lightened(0.18))
	# —— 双发射管：左右各一组斜置纸筒（纸金属管身 + 深紫管口环 + 金色箍）——
	for sx in [-1.0, 1.0]:
		var b := Vector3(sx * 1.05, 3.55, 0.10)
		var dir := Vector3(0.0, 0.94, 0.34).normalized()
		_paper_rod(st, b, dir, 0.30, 2.70, 8, ink, ink)
		_paper_rod(st, b + dir * 0.05, dir, 0.24, 2.62, 8, C_PAPER_METAL, C_PAPER_METAL.lightened(0.18))
		_paper_rod(st, b + dir * 0.70, dir, 0.31, 0.26, 8, C_GOLD, C_GOLD.darkened(0.2))
		_paper_rod(st, b + dir * 2.58, dir, 0.30, 0.16, 8, ink, ink)
	# —— 正面观察窗纸片（深紫框垫底）——
	_paper_card(st, Vector3(0, 3.22, 1.19), 0.78, 0.60, 0.0, ink)
	_paper_card(st, Vector3(0, 3.28, 1.22), 0.64, 0.48, 0.0, C_WINDOW)
	var tower_mesh := MeshInstance3D.new()
	tower_mesh.name = "PaperSkyGuard"
	tower_mesh.mesh = st.commit()
	tower_mesh.material_override = MeshKit.paper_vertex_material()
	tower.add_child(tower_mesh)
	# —— 发光件（energy 1.2–1.6）：双管口红色指示灯 ——
	for sx in [-1.0, 1.0]:
		var tip := Vector3(sx * 1.05, 3.55, 0.10) + Vector3(0.0, 0.94, 0.34).normalized() * 2.82
		_glow_sphere(tower, 0.12, tip, Color(1, 0.4, 0.3)).material_override = MeshKit.emissive(Color(1.0, 0.4, 0.3), 1.4)
	MeshKit.label3d(tower, "苍穹", Vector3(0, 7.4, 0), Color(1.0, 0.55, 0.45), 56)
	island.add_child(tower)
	Visibility.apply_layers(tower, island.layer_mask)
	apply_facility_scale(tower)
	state.sky_guard_node = tower
	island.sky_guard_node = tower
	return tower


static func add_ballista(island: Island, level: int) -> Node3D:
	var positions: Array = GameConst.BALLISTA_OFFSETS
	var ballista := Node3D.new()
	ballista.name = "Ballista_%d" % level
	ballista.position = positions[clampi(level - 1, 0, positions.size() - 1)]
	_build_ballista(ballista, island, level)
	island.add_child(ballista)
	Visibility.apply_layers(ballista, island.layer_mask)
	return ballista


## 升级已有弩炮设备：清除旧模型，在原地重建 Lv2 外观（不新建第二座弩炮）。
static func upgrade_ballista(ballista: Node3D, island: Island, level: int) -> void:
	if ballista == null or not is_instance_valid(ballista):
		return
	for child in ballista.get_children():
		child.free()
	ballista.name = "Ballista_%d" % level
	_build_ballista(ballista, island, level)
	Visibility.apply_layers(ballista, island.layer_mask)


static func _build_ballista(ballista: Node3D, island: Island, level: int) -> void:
	# 十二阶段：首次建造（add_ballista）与 Lv2 升级重建（upgrade_ballista）都经过这里。
	# 幂等赋值根节点 scale：升级只 free 旧 children，根节点保持 0.8，不会叠成 0.64；TiltFrame/Highlight/标签一并继承。
	apply_facility_scale(ballista)
	var color: Color = island.owner_state.color if island.owner_state else Color.WHITE
	var wood := Color("#B27B4E")
	var wood_dark := Color("#7C5436")
	var metal := C_PAPER_METAL
	var ink := MeshKit.PAPER_INK
	_add_paper_shadow(ballista, 3.2)
	# 弩车底盘 / 车轮 / 绞盘 / 护盾 = 1 个合并纸片网格（1 draw call）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# —— 底盘：2 层错位纸盘（纸金属 + 木色炮床）——
	_paper_disc(st, Vector3(0, 0.30, 0), 2.72, 12, 0.018, 0.0, 0.30, C_PAPER_METAL, C_PAPER_METAL.darkened(0.28))
	_paper_disc(st, Vector3(0, 0.58, 0), 2.30, 10, 0.016, 0.7, 0.20, Color("#B27B4E"), Color("#7C5436"))
	# —— 车架：木色纸箱 + 深木腰线 ——
	_paper_box(st, Vector3(0, 1.10, 0.10), Vector3(2.70, 0.52, 3.40), wood_dark, wood)
	_paper_box(st, Vector3(0, 1.38, 0.62), Vector3(2.86, 0.16, 2.20), wood_dark.darkened(0.18), wood_dark)
	# —— 大车轮（左右各一）：纸筒轮体 + 轮辐纸片 + 纸金属轮毂 ——
	for sx in [-1.62, 1.62]:
		var wc := Vector3(sx, 0.94, 0.0)
		# 纸片车轮：外圈木色轮缘 + 两面纸白轮盘 + 深木轮辐
		_paper_rod(st, wc - Vector3(0.16, 0.0, 0.0), Vector3.RIGHT, 0.88, 0.32, 16, wood_dark, C_PAPER_WALL, C_PAPER_WALL)
		for k in range(6):
			var a: float = TAU * float(k) / 6.0 + 0.26
			var spoke_dir := Vector3(0.0, cos(a), sin(a))
			_paper_rod(st, wc + Vector3(0.17, 0.0, 0.0) + spoke_dir * 0.10, spoke_dir, 0.055, 0.74, 5, wood, wood_dark)
		_paper_rod(st, wc - Vector3(0.20, 0.0, 0.0), Vector3.RIGHT, 0.17, 0.40, 8, metal, metal.lightened(0.15))
		# Lv2：车轮金色饰环（6 段纸金弧）
		if level >= 2:
			for k in range(6):
				var ga: float = TAU * float(k) / 6.0 + 0.52
				var gdir := Vector3(0.0, cos(ga), sin(ga))
				_paper_rod(st, wc + Vector3(0.22, 0.0, 0.0) + gdir * 0.80, gdir, 0.075, 0.50, 5, C_GOLD, C_GOLD.lightened(0.16))
	# —— 转向台：纸金属圆盘（TiltFrame 坐在上面）——
	_paper_disc(st, Vector3(0, 1.62, -0.05), 1.30, 10, 0.020, 0.3, 0.26, C_PAPER_METAL, metal.darkened(0.30))
	# —— 尾部绞盘：纸筒卷轴 + 摇柄纸片 ——
	_paper_rod(st, Vector3(-0.95, 1.88, -1.55), Vector3.RIGHT, 0.27, 1.90, 10, wood_dark, wood)
	_paper_rod(st, Vector3(0.62, 1.88, -1.55), Vector3.UP, 0.06, 0.62, 5, C_PAPER_METAL, C_PAPER_METAL.lightened(0.1))
	_paper_disc(st, Vector3(0.62, 2.52, -1.55), 0.15, 6, 0.02, 0.0, 0.10, color, color.darkened(0.2))
	# —— 正面护盾：玩家色纸片 + 深紫衬底 + 金色铆钉纸片 ——
	_paper_card(st, Vector3(0, 1.38, 1.82), 2.46, 0.82, 0.0, ink)
	_paper_card(st, Vector3(0, 1.46, 1.86), 2.24, 0.64, 0.0, color.darkened(0.10))
	for sx in [-0.85, 0.0, 0.85]:
		_paper_disc(st, Vector3(sx, 1.78, 1.90), 0.09, 4, 0.02, 0.0, 0.03, C_GOLD, C_GOLD.darkened(0.2))
	# —— 车尾支腿 ——
	for sx in [-1.05, 1.05]:
		_paper_box(st, Vector3(sx, 1.02, -1.62), Vector3(0.22, 0.95, 0.22), wood_dark.darkened(0.15), wood_dark)
	# Lv2：侧护甲纸片 + 金色横梁
	if level >= 2:
		for sx in [-1.42, 1.42]:
			_paper_card(st, Vector3(sx, 0.78, 0.10), 3.10, 0.86, 90.0, color.lightened(0.15))
			_paper_card(st, Vector3(sx + 0.04, 0.86, 0.10), 2.80, 0.60, 90.0, color)
		_paper_box(st, Vector3(0, 1.68, -0.95), Vector3(3.10, 0.16, 0.24), C_GOLD.darkened(0.15), C_GOLD)
	# —— 小旗：旗杆纸线 + 玩家色三角纸旗 ——
	_paper_rod(st, Vector3(1.42, 1.90, -1.30), Vector3.UP, 0.05, 2.10, 5, C_PAPER_METAL, C_PAPER_METAL)
	_paper_card(st, Vector3(1.42, 3.30, -1.30), 0.78, 0.50, 0.0, color, true)
	var chassis := MeshInstance3D.new()
	chassis.name = "PaperBallista"
	chassis.mesh = st.commit()
	chassis.material_override = MeshKit.paper_vertex_material()
	ballista.add_child(chassis)

	# —— 弩炮主体：TiltFrame 内再合并一个网格（前倾 -18°，保留节点名）——
	var tilt := Node3D.new()
	tilt.name = "TiltFrame"
	tilt.position = Vector3(0, 2.1, -0.15)
	tilt.rotation_degrees = Vector3(-18, 0, 0)
	ballista.add_child(tilt)
	var ts := SurfaceTool.new()
	ts.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 炮床 + 箭槽
	_paper_box(ts, Vector3(0, 0.10, 0.70), Vector3(2.40, 0.30, 3.60), wood_dark, wood)
	_paper_box(ts, Vector3(0, 0.28, 1.55), Vector3(0.40, 0.14, 3.10), wood_dark.darkened(0.2), wood_dark)
	# 两根弓臂：粗壮纸木棒，左右上扬
	for side in [-1.0, 1.0]:
		var arm_dir := Vector3(side * 0.88, 0.42, 0.10).normalized()
		_paper_rod(ts, Vector3(side * 0.55, 0.22, 0.72), arm_dir, 0.175, 2.10, 7, wood, wood.lightened(0.18))
		# 弓臂尖端：纸金属箍 + 扭力束纸筒
		var arm_tip: Vector3 = Vector3(side * 0.55, 0.22, 0.72) + arm_dir * 1.92
		_paper_rod(ts, arm_tip, Vector3.UP, 0.20, 0.36, 8, wood_dark, metal)
		# Lv2：弓臂金色箍
		if level >= 2:
			_paper_rod(ts, Vector3(side * 0.55, 0.22, 0.72) + arm_dir * 1.05, arm_dir, 0.175, 0.26, 7, C_GOLD, C_GOLD.lightened(0.15))
	# 弓弦（纸白细线，跨在两根弓臂之间）
	_paper_rod(ts, Vector3(-1.62, 0.62, 1.52), Vector3.RIGHT, 0.028, 3.24, 5, C_PAPER_WALL, C_PAPER_WALL)
	# 弩箭：木色箭杆 + 纸金属箭头 + 三角纸箭羽
	_paper_rod(ts, Vector3(0, 0.42, 0.05), Vector3.FORWARD * -1.0, 0.065, 3.10, 6, wood_dark, wood)
	_paper_rod(ts, Vector3(0, 0.42, 3.05), Vector3.FORWARD * -1.0, 0.09, 0.42, 6, metal, metal.lightened(0.2))
	_paper_card(ts, Vector3(-0.10, 0.40, 0.45), 0.30, 0.22, 30.0, C_PAPER_WALL)
	_paper_card(ts, Vector3(0.10, 0.40, 0.45), 0.30, 0.22, -30.0, C_PAPER_WALL)
	var tilt_mesh := MeshInstance3D.new()
	tilt_mesh.name = "PaperBow"
	tilt_mesh.mesh = ts.commit()
	tilt_mesh.material_override = MeshKit.paper_vertex_material()
	tilt.add_child(tilt_mesh)
	MeshKit.label3d(ballista, "弩炮 Lv.%d" % level, Vector3(0, 4.6, 0), color, 48)
	# 十一阶段补充：光标悬停高亮（金色描边 + 地面光环 + 点击提示）；升级重建时随旧模型一起重建
	_attach_highlight(ballista, GameConst.HOVER_PROMPT_BALLISTA, 6.35, GameConst.HOVER_RING_RADIUS_BALLISTA)


# ---------------------------------------------------------------- 发电厂（八阶段）

static func add_power_plant(island: Island, level: int) -> Node3D:
	var node := Node3D.new()
	node.name = "PowerPlant_%d" % level
	node.position = GameConst.POWER_PLANT_OFFSET
	_build_power_plant(node, island, level)
	island.add_child(node)
	Visibility.apply_layers(node, island.layer_mask)
	return node


static func upgrade_power_plant(node: Node3D, island: Island, level: int) -> void:
	if node == null or not is_instance_valid(node):
		return
	for child in node.get_children():
		child.free()
	node.name = "PowerPlant_%d" % level
	_build_power_plant(node, island, level)
	Visibility.apply_layers(node, island.layer_mask)


static func _build_power_plant(parent: Node3D, island: Island, level: int) -> void:
	# 十二阶段：首次建造与 Lv1→L2→L3 升级（重建 children）都经过这里；幂等赋值根节点 scale，避免叠加缩放。
	apply_facility_scale(parent)
	var color: Color = island.owner_state.color if island.owner_state else Color.WHITE
	var ink := MeshKit.PAPER_INK
	_add_paper_shadow(parent, 4.9)
	# 整个发电厂 = 1 个合并纸片网格（厂房 / 烟囱 / 烟圈 / 涡轮 / 电线杆），1 draw call
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# —— 纸基座：2 层错位纸盘（纸白 + 纸金属）——
	_paper_disc(st, Vector3(0, 0.56, 0), 4.50, 18, 0.020, 0.0, 0.56, C_PAPER_WALL, C_PAPER_SIDE.darkened(0.22))
	_paper_disc(st, Vector3(0, 0.80, 0), 4.06, 14, 0.018, 0.8, 0.24, C_PAPER_METAL, C_PAPER_METAL.darkened(0.25))
	# —— 主厂房：纸白墙体 + 墙脚腰线 + 玩家色檐口纸带（2 层错位）+ 纸金属屋顶 ——
	_paper_box(st, Vector3(0, 2.02, -0.4), Vector3(5.6, 2.40, 4.0), C_PAPER_SIDE, C_PAPER_WALL)
	_paper_box(st, Vector3(0, 0.98, -0.4), Vector3(5.76, 0.40, 4.16), C_PAPER_SIDE.darkened(0.18), C_PAPER_SIDE.darkened(0.30))
	_paper_box(st, Vector3(0, 3.30, -0.4), Vector3(6.10, 0.16, 4.50), ink, ink)
	_paper_box(st, Vector3(0, 3.46, -0.4), Vector3(5.96, 0.26, 4.36), color.darkened(0.20), color)
	_paper_box(st, Vector3(0, 3.64, -0.4), Vector3(5.40, 0.16, 3.80), C_PAPER_SIDE, C_PAPER_WALL)
	_paper_box(st, Vector3(0, 3.76, -0.4), Vector3(4.20, 0.12, 2.60), C_PAPER_METAL, C_PAPER_METAL.lightened(0.14))
	# —— 窗：扁平小纸片（正面 3 片 + 侧面 2 片），深紫窗框垫底 ——
	for sx in [-1.8, 0.0, 1.8]:
		_paper_card(st, Vector3(sx, 1.60, 1.61), 1.24, 0.76, 0.0, ink)
		_paper_card(st, Vector3(sx, 1.68, 1.64), 1.04, 0.58, 0.0, C_WINDOW)
	for sz in [-1.3, 0.5]:
		_paper_card(st, Vector3(2.81, 1.60, sz), 1.10, 0.76, 90.0, ink)
		_paper_card(st, Vector3(2.84, 1.68, sz), 0.90, 0.58, 90.0, C_WINDOW)
		_paper_card(st, Vector3(-2.81, 1.60, sz), 1.10, 0.76, -90.0, ink)
		_paper_card(st, Vector3(-2.84, 1.68, sz), 0.90, 0.58, -90.0, C_WINDOW)
	# —— 烟囱（等级越高越多）：纸筒 + 玩家色箍 + 纸金属帽檐 ——
	var chimneys := 1 + mini(level - 1, 2)
	for i in range(chimneys):
		var cx: float = -1.6 + float(i) * 1.6
		var ch := Vector3(cx, 3.70, -1.2)
		var ch_h: float = 1.70 + level * 0.40
		MeshKit.add_tube(st, ch, 0.46, ch_h, 10, C_PAPER_WALL, C_PAPER_SIDE)
		MeshKit.add_tube(st, ch + Vector3(0, ch_h * 0.50, 0), 0.51, 0.24, 10, color, color.darkened(0.30))
		_paper_disc(st, ch + Vector3(0, ch_h + 0.10, 0), 0.60, 8, 0.02, 0.0, 0.14, ink, ink)
		_paper_disc(st, ch + Vector3(0, ch_h + 0.18, 0), 0.50, 8, 0.02, 0.5, 0.08, C_PAPER_METAL.lightened(0.08), C_PAPER_METAL.darkened(0.25))
		# 扁平纸烟圈：2–3 片白色纸片逐层放大抬高，纯视觉
		for s in range(2):
			var sy: float = ch_h + 0.56 + s * 0.42
			var sr: float = 0.42 + s * 0.18
			MeshKit.add_ring(st, ch + Vector3(0.10 * s, sy, 0.0), sr, sr * 0.52, 8, 0.03, float(s), 0.05, Color(1, 1, 1, 1), C_PAPER_SIDE, 36)
	# —— 涡轮 / 发电机（等级越高越多）：纸筒 + 玩家色箍 + 纸金属端盖 ——
	for i in range(level + 1):
		var tx: float = -2.0 + float(i) * 2.0
		var tb := Vector3(tx, 0.80, 2.55)
		MeshKit.add_tube(st, tb, 0.62, 0.92, 10, C_PAPER_METAL, C_PAPER_METAL.darkened(0.25))
		MeshKit.add_tube(st, tb + Vector3(0, 0.30, 0), 0.66, 0.26, 10, color, color.darkened(0.30))
		_paper_disc(st, tb + Vector3(0, 1.02, 0), 0.40, 8, 0.02, 0.0, 0.12, C_PAPER_WALL, C_PAPER_SIDE)
	# —— 电线杆 + 纸电线 ——
	_paper_disc(st, Vector3(-3.55, 0.74, 2.05), 0.36, 8, 0.02, 0.0, 0.14, C_PAPER_SIDE, C_PAPER_SIDE.darkened(0.28))
	_paper_box(st, Vector3(-3.55, 2.20, 2.05), Vector3(0.22, 2.90, 0.22), WOOD, WOOD.lightened(0.12))
	_paper_box(st, Vector3(-3.55, 3.62, 2.05), Vector3(1.50, 0.12, 0.16), WOOD.darkened(0.10), WOOD.lightened(0.10))
	_paper_card(st, Vector3(-3.05, 3.52, 2.05), 2.10, 0.07, 0.0, ink)
	_paper_card(st, Vector3(-4.05, 3.52, 2.05), 0.80, 0.07, 0.0, ink)
	var plant_mesh := MeshInstance3D.new()
	plant_mesh.name = "PaperPowerPlant"
	plant_mesh.mesh = st.commit()
	plant_mesh.material_override = MeshKit.paper_vertex_material()
	parent.add_child(plant_mesh)
	# —— 等级指示灯：level 个，金色 / 玩家色发光（energy 1.2–1.5）——
	for i in range(level):
		var lamp_color: Color = C_GOLD if i % 2 == 0 else color
		var lamp := _glow_sphere(parent, 0.17, Vector3(2.55, 3.95 + i * 0.34, 1.55), lamp_color)
		lamp.material_override = MeshKit.emissive(lamp_color, 1.4)
	MeshKit.label3d(parent, "发电厂 Lv.%d" % level, Vector3(0, 7.6 + level * 0.30, 0), color, 48)


# ---------------------------------------------------------------- 细节点缀工具

## 十一阶段补充：给可交互设施（弩炮/林场/矿场）挂悬停高亮子节点 "Highlight"（默认隐藏）。
## 必须在设施入岛并 Visibility.apply_layers 之前调用，保证描边/光环/提示继承本岛渲染层。
static func _attach_highlight(building: Node3D, prompt_text: String, prompt_y: float, ring_radius: float) -> FacilityHighlight:
	var hl := FacilityHighlight.new()
	building.add_child(hl)
	hl.setup(building, prompt_text, prompt_y, ring_radius)
	return hl


static func _glow_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshKit.box(parent, size, pos, color, rot)
	mi.material_override = MeshKit.emissive(color, 1.6)
	return mi


static func _glow_sphere(parent: Node3D, radius_value: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshKit.sphere(parent, radius_value, pos, color)
	mi.material_override = MeshKit.emissive(color, 1.8)
	return mi


# ---------------------------------------------------------------- 基地 / 研究所剪纸辅助
# 约定：全部写进同一个 SurfaceTool（顶点色平涂 + 纸感材质），一座建筑 = 1 draw call。
# 绕序沿用 MeshKit 的剪纸约定：顶面俯视顺时针（法线朝上），侧壁正面朝外。

## 建筑底部纸片投影：深紫半透明圆片，贴地（y=0.035），纯视觉，不参与任何逻辑。
static func _add_paper_shadow(parent: Node3D, radius: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "PaperShadow"
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.004
	disc.radial_segments = 40
	disc.rings = 1
	mi.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(MeshKit.PAPER_INK, 0.20)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mi.material_override = mat
	mi.position = Vector3(0, 0.035, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## 纸片圆盘：深紫剪边垫底（稍大、略低）+ 彩色纸片（扇贝剪口），自带向下挤出的纸厚侧壁。
static func _paper_disc(st: SurfaceTool, center: Vector3, radius: float, lobes: int, amp: float, phase: float, thick: float, top_color: Color, side_color: Color) -> void:
	var ink := MeshKit.PAPER_INK
	MeshKit.add_disc(st, center + Vector3(0, -0.03, 0), radius + 0.11, lobes, amp, phase, 0.03, ink, ink, max(lobes * 6, 36))
	MeshKit.add_disc(st, center, radius, lobes, amp, phase, thick, top_color, side_color, max(lobes * 6, 36))


## 纸片方块（墙 / 檐口 / 台阶）：center 为几何中心，size 为全尺寸；顶面用 top_color，四壁用 side_color。
static func _paper_box(st: SurfaceTool, center: Vector3, size: Vector3, side_color: Color, top_color: Color) -> void:
	var hx: float = size.x * 0.5
	var hz: float = size.z * 0.5
	var y0: float = center.y - size.y * 0.5
	var c0 := Vector3(center.x - hx, y0, center.z - hz)
	var c1 := Vector3(center.x + hx, y0, center.z - hz)
	var c2 := Vector3(center.x + hx, y0, center.z + hz)
	var c3 := Vector3(center.x - hx, y0, center.z + hz)
	var up := Vector3(0.0, size.y, 0.0)
	MeshKit._quad(st, c3, c2, c2 + up, c3 + up, Vector3(0, 0, 1), side_color)
	MeshKit._quad(st, c1, c0, c0 + up, c1 + up, Vector3(0, 0, -1), side_color)
	MeshKit._quad(st, c2, c1, c1 + up, c2 + up, Vector3(1, 0, 0), side_color)
	MeshKit._quad(st, c0, c3, c3 + up, c0 + up, Vector3(-1, 0, 0), side_color)
	MeshKit._quad(st, c0 + up, c3 + up, c2 + up, c1 + up, Vector3.UP, top_color)


## 纸片锥顶 / 四坡屋顶：base 为底面中心，sides=4 且 phase=PI/4 时为正四棱锥（屋顶）。
static func _paper_cone(st: SurfaceTool, base: Vector3, radius: float, height: float, sides: int, phase: float, color: Color) -> void:
	var apex := base + Vector3(0.0, height, 0.0)
	for i in range(sides):
		var a0: float = phase + TAU * float(i) / float(sides)
		var a1: float = phase + TAU * float(i + 1) / float(sides)
		var p0 := base + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := base + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		var mid: float = (a0 + a1) * 0.5
		var outward := Vector3(cos(mid), 0.0, sin(mid))
		var n := (p1 - apex).cross(p0 - apex).normalized()
		if n.dot(outward) < 0.0:
			n = -n
		MeshKit._tri(st, p1, apex, p0, n, color)


## 竖立小纸片（门洞 / 窗 / 旗 / 牌）：base 为底边中心，rot_deg 绕 Y 旋转，pointed=true 时为倒三角旗。
static func _paper_card(st: SurfaceTool, base: Vector3, width: float, height: float, rot_deg: float, color: Color, pointed: bool = false) -> void:
	var a: float = deg_to_rad(rot_deg)
	var right := Vector3(cos(a), 0.0, -sin(a))
	var n := Vector3(sin(a), 0.0, cos(a))
	var p0 := base - right * width * 0.5
	var p1 := base + right * width * 0.5
	if pointed:
		var tip := base + Vector3(0.0, -height, 0.0)
		MeshKit._tri(st, p0 + Vector3(0, height, 0), tip, p1 + Vector3(0, height, 0), n, color)
	else:
		MeshKit._quad(st, p0, p1, p1 + Vector3(0.0, height, 0.0), p0 + Vector3(0.0, height, 0.0), n, color)


## 任意朝向的纸卷 / 纸筒（发射管 / 圆木）：base 为底面中心，dir 为轴向，sides 为截面边数。
## 侧壁平涂 side_color，顶端盖 top_color；bottom_color 缺省（r<0）时取侧壁色加深。
static func _paper_rod(st: SurfaceTool, base: Vector3, dir: Vector3, radius: float, length: float, sides: int, side_color: Color, top_color: Color, bottom_color: Color = Color(-1.0, -1.0, -1.0)) -> void:
	var d: Vector3 = dir.normalized()
	var ref: Vector3 = Vector3.UP if absf(d.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var u: Vector3 = d.cross(ref).normalized()
	var v: Vector3 = d.cross(u).normalized()
	var top: Vector3 = base + d * length
	var cap_bottom: Color = bottom_color if bottom_color.r >= 0.0 else side_color.darkened(0.25)
	for i in range(sides):
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var o0: Vector3 = u * cos(a0) + v * sin(a0)
		var o1: Vector3 = u * cos(a1) + v * sin(a1)
		var mid: float = (a0 + a1) * 0.5
		var n: Vector3 = (u * cos(mid) + v * sin(mid)).normalized()
		MeshKit._quad(st, base + o0 * radius, top + o0 * radius, top + o1 * radius, base + o1 * radius, n, side_color)
		MeshKit._tri(st, top, top + o0 * radius, top + o1 * radius, d, top_color)
		MeshKit._tri(st, base, base + o1 * radius, base + o0 * radius, -d, cap_bottom)


## 横卧的圆木：center 为木身中心，axis 为木身轴向，两端露出年轮浅色纸片。
static func _paper_log(st: SurfaceTool, center: Vector3, radius: float, length: float, axis: Vector3, side_color: Color, cap_color: Color) -> void:
	var d: Vector3 = axis.normalized()
	_paper_rod(st, center - d * length * 0.5, d, radius, length, 8, side_color, cap_color, cap_color.darkened(0.12))


## 为岛屿生成环形导航网格（中间挖空 = 基地平台），供 NPC 使用 NavigationAgent3D 寻路。
static func add_navigation(island: Island) -> void:
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	var navmesh := NavigationMesh.new()
	navmesh.agent_radius = 0.6
	navmesh.cell_size = 0.5
	navmesh.cell_height = 0.25
	var inner := 7.0
	var outer: float = island.radius * 0.86
	var segs := 24
	var verts := PackedVector3Array()
	var polys: Array = []
	for i in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var base := verts.size()
		verts.append(Vector3(cos(a0) * inner, 0.3, sin(a0) * inner))
		verts.append(Vector3(cos(a0) * outer, 0.3, sin(a0) * outer))
		verts.append(Vector3(cos(a1) * inner, 0.3, sin(a1) * inner))
		verts.append(Vector3(cos(a1) * outer, 0.3, sin(a1) * outer))
		polys.append(PackedInt32Array([base, base + 1, base + 3]))
		polys.append(PackedInt32Array([base, base + 3, base + 2]))
	navmesh.vertices = verts
	for poly in polys:
		navmesh.add_polygon(poly)
	region.navigation_mesh = navmesh
	island.add_child(region)
	island.nav_region = region
