class_name Buildings
extends RefCounted
## 岛屿建筑：基地、林场、矿场、研究所、无人机生产线发射塔、苍穹塔、弩炮。
## 五阶段：细化基地/研究所/无人机生产线/弩炮建模；所有建筑构建完成后统一写入本岛渲染层。

const WOOD := Color(0.396078, 0.294118, 0.196078)
const DARK_METAL := Color(0.22, 0.24, 0.27)
const LIGHT_METAL := Color(0.62, 0.66, 0.72)
const GLASS := Color(0.35, 0.72, 0.95)
const CONCRETE := Color(0.46, 0.48, 0.51)


static func add_base(island: Island, state: PlayerState) -> Node3D:
	var base := Node3D.new()
	base.name = "Base"
	var color: Color = state.color
	# 三层石质基座
	MeshKit.cylinder(base, 5.3, 5.8, 0.6, 16, Vector3(0, 0.3, 0), CONCRETE)
	MeshKit.cylinder(base, 4.9, 5.2, 0.45, 16, Vector3(0, 0.82, 0), CONCRETE.lightened(0.06))
	MeshKit.cylinder(base, 4.7, 4.75, 0.18, 16, Vector3(0, 1.12, 0), Color(0.52, 0.54, 0.57))
	# 基座外围矮墙 / 灯柱
	for i in range(12):
		var a: float = TAU * float(i) / 12.0
		var px: float = cos(a) * 4.55
		var pz: float = sin(a) * 4.55
		MeshKit.box(base, Vector3(0.5, 0.5, 0.5), Vector3(px, 1.45, pz), Color(0.38, 0.4, 0.43), Vector3(0, -rad_to_deg(a), 0))
		if i % 3 == 0:
			_glow_box(base, Vector3(0.16, 0.16, 0.16), Vector3(px, 1.78, pz), color)
	# 主楼与檐口
	MeshKit.box(base, Vector3(4.4, 3.6, 4.4), Vector3(0, 2.95, 0), Color(0.6, 0.56, 0.48))
	MeshKit.box(base, Vector3(4.9, 0.35, 4.9), Vector3(0, 4.85, 0), Color(0.23, 0.24, 0.26))
	MeshKit.box(base, Vector3(4.5, 0.22, 4.5), Vector3(0, 5.1, 0), color.darkened(0.1))
	# 四棱锥屋顶 + 顶灯
	MeshKit.cylinder(base, 0.0, 3.5, 1.9, 4, Vector3(0, 6.15, 0), color.darkened(0.22))
	MeshKit.cylinder(base, 0.0, 0.5, 0.7, 4, Vector3(0, 7.4, 0), color)
	_glow_sphere(base, 0.16, Vector3(0, 7.85, 0), Color(1.0, 0.9, 0.45))
	# 正面大门 + 台阶 + 门灯
	MeshKit.box(base, Vector3(1.4, 2.1, 0.18), Vector3(0, 2.05, 2.25), Color(0.16, 0.14, 0.12))
	MeshKit.box(base, Vector3(1.7, 0.16, 0.3), Vector3(0, 3.2, 2.27), color)
	for k in range(3):
		MeshKit.box(base, Vector3(2.4 - k * 0.5, 0.2, 0.5), Vector3(0, 1.3 - k * 0.18, 2.75 + k * 0.42), CONCRETE)
	for sx in [-1.1, 1.1]:
		_glow_box(base, Vector3(0.18, 0.4, 0.18), Vector3(sx, 2.5, 2.3), Color(1.0, 0.82, 0.4))
	# 四面窗带（两排）
	for side in range(4):
		var rot := float(side) * 90.0
		var rot_v := Vector3(0, rot, 0)
		for row in range(2):
			for col in range(3):
				var local_x: float = -1.35 + col * 1.35
				var pos: Vector3 = Vector3(local_x, 2.1 + row * 1.25, 2.21).rotated(Vector3.UP, deg_to_rad(rot))
				_glow_box(base, Vector3(0.55, 0.55, 0.12), pos, GLASS.darkened(0.15), rot_v)
	# 四角塔楼
	for cx in [-2.5, 2.5]:
		for cz in [-2.5, 2.5]:
			MeshKit.cylinder(base, 0.72, 0.82, 2.2, 8, Vector3(cx, 2.3, cz), CONCRETE.darkened(0.12))
			MeshKit.cylinder(base, 0.9, 0.9, 0.25, 8, Vector3(cx, 3.5, cz), color.darkened(0.15))
			MeshKit.cylinder(base, 0.0, 0.85, 0.8, 8, Vector3(cx, 4.0, cz), color)
			_glow_box(base, Vector3(0.2, 0.18, 0.2), Vector3(cx, 4.5, cz), Color(1, 0.85, 0.4))
	# 侧翼附属建筑
	MeshKit.box(base, Vector3(2.2, 1.8, 2.8), Vector3(3.5, 2.0, -2.2), Color(0.56, 0.52, 0.45))
	MeshKit.cylinder(base, 0.0, 1.8, 0.9, 4, Vector3(3.5, 3.35, -2.2), color.darkened(0.25))
	# 雷达碟 + 天线
	MeshKit.cylinder(base, 0.18, 0.24, 3.2, 6, Vector3(-3.4, 3.0, 3.2), DARK_METAL)
	var dish := MeshKit.cylinder(base, 1.3, 0.2, 0.35, 12, Vector3(-3.4, 4.8, 3.2), LIGHT_METAL)
	dish.rotation_degrees = Vector3(-35, 20, 0)
	_glow_sphere(base, 0.18, Vector3(-3.4, 4.5, 3.2), color)
	MeshKit.cylinder(base, 0.05, 0.05, 4.0, 4, Vector3(3.2, 4.0, 3.2), LIGHT_METAL)
	_glow_sphere(base, 0.13, Vector3(3.2, 6.05, 3.2), Color(1, 0.3, 0.25))
	# 旗帜
	MeshKit.cylinder(base, 0.06, 0.06, 5.0, 6, Vector3(0, 4.2, -2.8), LIGHT_METAL)
	MeshKit.box(base, Vector3(1.6, 1.0, 0.06), Vector3(0.85, 6.0, -2.8), color)
	# 物资箱
	for i in range(3):
		MeshKit.box(base, Vector3(0.7, 0.55, 0.7), Vector3(-1.2 + i * 0.9, 1.5, -3.6), WOOD.lightened(0.05 * i), Vector3(0, i * 17.0, 0))
	MeshKit.label3d(base, "基地", Vector3(0, 9.4, 0), color, 64)
	island.add_child(base)
	Visibility.apply_layers(base, island.layer_mask)
	return base


static func add_lumber_camp(island: Island, pos: Vector3) -> Node3D:
	var camp := Node3D.new()
	camp.name = "LumberCamp"
	camp.position = pos
	MeshKit.box(camp, Vector3(4.6, 2.2, 3.6), Vector3(0, 1.1, 0), Color(0.54902, 0.419608, 0.278431))
	MeshKit.cylinder(camp, 0.0, 3.3, 2.0, 4, Vector3(0, 3.2, 0), Color(0.321569, 0.239216, 0.156863))
	for i in range(3):
		var log_mesh := MeshKit.cylinder(camp, 0.18, 0.18, 4.2, 6, Vector3(3.4, 0.2, 0.9 - i * 0.7), Color(0.478431, 0.360784, 0.231373))
		log_mesh.rotation_degrees = Vector3(0, 0, 90)
	MeshKit.box(camp, Vector3(0.9, 0.9, 0.06), Vector3(-1.2, 1.4, 1.85), Color(0.35, 0.28, 0.18))
	MeshKit.cylinder(camp, 0.0, 1.1, 0.7, 6, Vector3(1.4, 2.5, -1.6), Color(0.3, 0.42, 0.22))
	MeshKit.label3d(camp, "林场", Vector3(0, 5.2, 0), Color(0.55, 0.9, 0.55), 64)
	island.add_child(camp)
	Visibility.apply_layers(camp, island.layer_mask)
	return camp


static func add_mine_camp(island: Island, pos: Vector3) -> Node3D:
	var camp := Node3D.new()
	camp.name = "MineCamp"
	camp.position = pos
	var wood := Color(0.396078, 0.294118, 0.196078)
	# 矿场主体 + 内部洞口（NPC 从这里进入地底）
	MeshKit.box(camp, Vector3(4.8, 0.5, 4.0), Vector3(0, 0.25, 0), Color(0.35, 0.33, 0.3))
	MeshKit.box(camp, Vector3(4.6, 2.6, 3.8), Vector3(0, 1.8, -0.2), Color(0.31, 0.29, 0.27))
	MeshKit.box(camp, Vector3(3.4, 2.2, 0.2), Vector3(0, 1.6, 1.75), Color(0.17, 0.16, 0.15))
	# 洞口木框与支撑
	MeshKit.box(camp, Vector3(0.35, 2.8, 0.5), Vector3(-1.8, 1.5, 1.8), wood)
	MeshKit.box(camp, Vector3(0.35, 2.8, 0.5), Vector3(1.8, 1.5, 1.8), wood)
	MeshKit.box(camp, Vector3(4.0, 0.35, 0.5), Vector3(0, 2.95, 1.8), wood)
	MeshKit.box(camp, Vector3(0.3, 2.8, 0.3), Vector3(0, 1.5, 1.65), wood.darkened(0.2), Vector3(0, 0, 8))
	# 矿车轨道 + 矿车
	MeshKit.box(camp, Vector3(0.18, 0.08, 3.2), Vector3(-0.55, 0.55, 2.9), DARK_METAL)
	MeshKit.box(camp, Vector3(0.18, 0.08, 3.2), Vector3(0.55, 0.55, 2.9), DARK_METAL)
	MeshKit.box(camp, Vector3(1.1, 0.7, 1.4), Vector3(0, 0.95, 3.6), DARK_METAL.lightened(0.1))
	for sx in [-0.55, 0.55]:
		MeshKit.cylinder(camp, 0.28, 0.28, 0.16, 8, Vector3(sx, 0.6, 2.95), Color(0.15, 0.15, 0.16), )
	# 矿灯
	_glow_box(camp, Vector3(0.2, 0.2, 0.2), Vector3(0, 2.7, 2.2), Color(1.0, 0.72, 0.35))
	# 煤堆/矿石堆（表现矿场但矿物不裸露可采集）
	for i in range(5):
		MeshKit.box(camp, Vector3(0.5, 0.5, 0.5), Vector3(-1.3 + i * 0.65, 0.75, -1.2 + (i % 2) * 0.5), Color(0.22, 0.22, 0.24), Vector3(0, i * 23.0, 10))
	MeshKit.label3d(camp, "矿场", Vector3(0, 4.5, 0), Color(1.0, 0.78, 0.4), 64)
	island.add_child(camp)
	Visibility.apply_layers(camp, island.layer_mask)
	return camp


static func add_research_lab(island: Island, state: PlayerState) -> Node3D:
	var lab := Node3D.new()
	lab.name = "ResearchLab"
	lab.position = GameConst.LAB_OFFSET
	var color: Color = state.color
	# 基座 + 圆台
	MeshKit.cylinder(lab, 3.9, 4.2, 0.5, 12, Vector3(0, 0.25, 0), CONCRETE)
	MeshKit.cylinder(lab, 3.6, 3.75, 0.25, 12, Vector3(0, 0.62, 0), CONCRETE.lightened(0.08))
	# 主体：白色实验楼 + 玻璃带
	MeshKit.box(lab, Vector3(5.0, 2.8, 4.2), Vector3(0, 2.0, 0), Color(0.84, 0.87, 0.91))
	MeshKit.box(lab, Vector3(5.2, 0.25, 4.4), Vector3(0, 3.5, 0), LIGHT_METAL)
	for side in range(4):
		var rot := float(side) * 90.0
		for k in range(3):
			var lx: float = -1.4 + k * 1.4
			var pos := Vector3(lx, 2.2, 2.12).rotated(Vector3.UP, deg_to_rad(rot))
			_glow_box(lab, Vector3(0.7, 1.0, 0.1), pos, Color(0.4, 0.78, 1.0, 1.0), Vector3(0, rot, 0))
	# 侧面弧形实验舱
	MeshKit.cylinder(lab, 1.6, 1.7, 2.2, 12, Vector3(3.0, 1.8, -1.4), Color(0.78, 0.82, 0.87))
	MeshKit.cylinder(lab, 0.0, 1.7, 1.0, 12, Vector3(3.0, 3.4, -1.4), LIGHT_METAL)
	# 中央圆顶 + 骨架 + 天线
	var dome := MeshKit.sphere(lab, 2.4, Vector3(0, 3.8, 0), Color(0.55, 0.8, 0.95))
	dome.scale = Vector3(1.0, 0.55, 1.0)
	for i in range(6):
		var a: float = TAU * float(i) / 6.0
		MeshKit.box(lab, Vector3(0.08, 0.08, 2.1), Vector3(0, 4.0, 0), LIGHT_METAL, Vector3(0, rad_to_deg(a), 25))
	MeshKit.cylinder(lab, 0.06, 0.06, 3.0, 6, Vector3(0, 5.6, 0), LIGHT_METAL)
	_glow_sphere(lab, 0.2, Vector3(0, 7.1, 0), color)
	# 雷达/通讯碟 + 管道 + 储罐
	MeshKit.cylinder(lab, 0.1, 0.14, 2.2, 6, Vector3(-2.5, 3.1, 1.8), DARK_METAL)
	var dish := MeshKit.cylinder(lab, 0.9, 0.15, 0.25, 10, Vector3(-2.5, 4.3, 1.8), LIGHT_METAL)
	dish.rotation_degrees = Vector3(-30, -25, 0)
	for i in range(2):
		MeshKit.cylinder(lab, 0.38, 0.38, 1.8, 10, Vector3(2.8 + i * 0.95, 1.25, 2.2), Color(0.7, 0.74, 0.8))
		MeshKit.cylinder(lab, 0.4, 0.4, 0.2, 10, Vector3(2.8 + i * 0.95, 2.2, 2.2), color)
		MeshKit.cylinder(lab, 0.1, 0.1, 2.4, 6, Vector3(2.8 + i * 0.95, 0.5, 1.6), LIGHT_METAL, )
	# 门与台阶
	MeshKit.box(lab, Vector3(1.3, 1.9, 0.16), Vector3(0, 1.5, 2.15), Color(0.18, 0.22, 0.26))
	MeshKit.box(lab, Vector3(1.5, 0.15, 0.25), Vector3(0, 2.55, 2.18), color)
	for k in range(2):
		MeshKit.box(lab, Vector3(2.0 - k * 0.4, 0.16, 0.4), Vector3(0, 0.85 - k * 0.16, 2.5 + k * 0.35), CONCRETE)
	# 顶部信号灯
	for sx in [-1.8, 1.8]:
		_glow_box(lab, Vector3(0.16, 0.16, 0.16), Vector3(sx, 3.75, 1.9), Color(1.0, 0.35, 0.3))
	MeshKit.label3d(lab, "研究所", Vector3(0, 8.4, 0), Color(0.55, 0.85, 1.0), 64)
	island.add_child(lab)
	Visibility.apply_layers(lab, island.layer_mask)
	state.lab_node = lab
	island.lab_node = lab
	return lab


static func add_drone_pad(island: Island, state: PlayerState) -> Node3D:
	var pad := Node3D.new()
	pad.name = "DronePad"
	pad.position = GameConst.PAD_OFFSET
	var color: Color = state.color
	# 发射平台 + 着陆环
	MeshKit.cylinder(pad, 4.0, 4.4, 0.5, 14, Vector3(0, 0.25, 0), Color(0.3, 0.32, 0.36))
	MeshKit.cylinder(pad, 3.5, 3.5, 0.14, 16, Vector3(0, 0.57, 0), color.darkened(0.3))
	MeshKit.cylinder(pad, 2.4, 2.4, 0.08, 16, Vector3(0, 0.66, 0), Color(0.16, 0.18, 0.22))
	for i in range(4):
		var a: float = TAU * (float(i) / 4.0 + 0.125)
		var p := Vector3(cos(a) * 3.0, 0.7, sin(a) * 3.0)
		_glow_box(pad, Vector3(0.24, 0.18, 0.24), p, Color(0.4, 1.0, 0.55))
	# 平台十字标线
	MeshKit.box(pad, Vector3(3.2, 0.05, 0.28), Vector3(0, 0.68, 0), color.lightened(0.2))
	MeshKit.box(pad, Vector3(0.28, 0.05, 3.2), Vector3(0, 0.68, 0), color.lightened(0.2))
	# 龙门吊
	for sx in [-2.6, 2.6]:
		MeshKit.box(pad, Vector3(0.35, 4.0, 0.35), Vector3(sx, 2.6, -2.8), LIGHT_METAL)
	MeshKit.box(pad, Vector3(5.9, 0.35, 0.4), Vector3(0, 4.65, -2.8), color.darkened(0.15))
	MeshKit.box(pad, Vector3(0.9, 0.35, 0.8), Vector3(0.8, 4.3, -2.8), DARK_METAL)
	MeshKit.cylinder(pad, 0.04, 0.04, 1.6, 4, Vector3(0.8, 3.5, -2.8), Color(0.75, 0.7, 0.3))
	# 控制塔
	MeshKit.cylinder(pad, 0.8, 0.95, 2.4, 8, Vector3(3.6, 1.9, -3.4), CONCRETE)
	MeshKit.box(pad, Vector3(1.8, 1.2, 1.6), Vector3(3.6, 3.6, -3.4), Color(0.5, 0.55, 0.62))
	_glow_box(pad, Vector3(1.6, 0.4, 0.1), Vector3(3.6, 3.65, -2.61), Color(0.4, 0.9, 1.0))
	MeshKit.cylinder(pad, 0.05, 0.05, 1.4, 4, Vector3(3.6, 4.9, -3.4), LIGHT_METAL)
	_glow_sphere(pad, 0.12, Vector3(3.6, 5.65, -3.4), Color(1, 0.3, 0.25))
	# 燃料罐
	for i in range(2):
		MeshKit.cylinder(pad, 0.5, 0.5, 1.6, 10, Vector3(-3.2 + i * 1.1, 1.3, -3.2), LIGHT_METAL)
		MeshKit.cylinder(pad, 0.52, 0.52, 0.2, 10, Vector3(-3.2 + i * 1.1, 2.15, -3.2), color)
	# 无人机挂架 + 两架待发无人机
	MeshKit.box(pad, Vector3(2.2, 0.2, 0.8), Vector3(0, 1.3, -1.5), DARK_METAL)
	for k in range(2):
		var dx: float = -0.55 + k * 1.1
		MeshKit.box(pad, Vector3(0.55, 0.18, 0.9), Vector3(dx, 1.55, -1.5), color.darkened(0.05))
		for r in range(2):
			MeshKit.cylinder(pad, 0.03, 0.03, 0.5, 4, Vector3(dx, 1.72, -1.5 + (-0.45 + r * 0.9)), Color(0.8, 0.82, 0.86))
	# 补给箱
	for i in range(2):
		MeshKit.box(pad, Vector3(0.7, 0.6, 0.7), Vector3(-2.4 + i * 0.9, 0.9, 2.8), WOOD.lightened(0.08), Vector3(0, i * 21, 0))
	MeshKit.label3d(pad, "无人机生产线", Vector3(0, 6.3, 0), color, 56)
	island.add_child(pad)
	Visibility.apply_layers(pad, island.layer_mask)
	state.drone_pad_node = pad
	island.drone_pad_node = pad
	return pad


static func add_sky_guard(island: Island, state: PlayerState) -> Node3D:
	var tower := Node3D.new()
	tower.name = "SkyGuard"
	tower.position = GameConst.SKY_GUARD_OFFSET
	MeshKit.cylinder(tower, 2.2, 2.6, 1.2, 10, Vector3(0, 0.6, 0), Color(0.42, 0.45, 0.5))
	MeshKit.box(tower, Vector3(2.6, 2.2, 2.6), Vector3(0, 2.3, 0), Color(0.55, 0.58, 0.64))
	MeshKit.cylinder(tower, 0.0, 1.6, 1.4, 6, Vector3(0, 4.0, 0), Color(0.7, 0.74, 0.8))
	# 拦截弹发射管
	MeshKit.box(tower, Vector3(3.6, 0.5, 0.9), Vector3(0, 4.3, 0), Color(0.35, 0.38, 0.44), Vector3(0, 0, 0))
	for i in range(2):
		var tube := MeshKit.cylinder(tower, 0.24, 0.24, 2.4, 8, Vector3(-0.9 + i * 1.8, 5.6, 0.5), Color(0.3, 0.32, 0.36))
		tube.rotation_degrees = Vector3(-20, 0, 0)
	MeshKit.box(tower, Vector3(0.7, 0.5, 0.2), Vector3(0, 4.8, -1.1), state.color)
	for i in range(2):
		_glow_sphere(tower, 0.1, Vector3(-0.9 + i * 1.8, 6.8, 0.5), Color(1, 0.4, 0.3))
	MeshKit.label3d(tower, "苍穹", Vector3(0, 7.4, 0), Color(1.0, 0.55, 0.45), 56)
	island.add_child(tower)
	Visibility.apply_layers(tower, island.layer_mask)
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
	var color: Color = island.owner_state.color if island.owner_state else Color.WHITE
	var metal := Color(0.42, 0.44, 0.47)
	# 底座平台
	MeshKit.cylinder(ballista, 2.5, 2.8, 0.5, 10, Vector3(0, 0.25, 0), CONCRETE)
	MeshKit.cylinder(ballista, 2.2, 2.3, 0.2, 10, Vector3(0, 0.6, 0), WOOD.darkened(0.05))
	# 车轮（左右各一）
	for sx in [-1.55, 1.55]:
		var wheel := MeshKit.cylinder(ballista, 0.85, 0.85, 0.28, 14, Vector3(sx, 0.95, 0), Color(0.28, 0.22, 0.16))
		wheel.rotation_degrees = Vector3(0, 0, 90)
		for i in range(6):
			var a: float = TAU * float(i) / 6.0
			MeshKit.box(ballista, Vector3(0.08, 1.55, 0.1), Vector3(sx, 0.95, 0), WOOD.darkened(0.1), Vector3(rad_to_deg(a), 0, 90))
		MeshKit.cylinder(ballista, 0.18, 0.18, 0.4, 8, Vector3(sx, 0.95, 0), Color(0.2, 0.2, 0.22), )
	# 车架与转向台
	MeshKit.box(ballista, Vector3(2.8, 0.55, 3.6), Vector3(0, 1.1, 0.1), Color(0.46, 0.35, 0.24))
	MeshKit.box(ballista, Vector3(2.2, 0.35, 1.6), Vector3(0, 1.45, 1.35), WOOD.lightened(0.08))
	MeshKit.cylinder(ballista, 1.25, 1.35, 0.45, 12, Vector3(0, 1.55, -0.05), metal)
	# 弩炮主体：两根弓臂 + 扭力束 + 弦
	var tilt := Node3D.new()
	tilt.name = "TiltFrame"
	tilt.position = Vector3(0, 2.1, -0.15)
	tilt.rotation_degrees = Vector3(-18, 0, 0)
	ballista.add_child(tilt)
	MeshKit.box(tilt, Vector3(2.6, 0.35, 0.4), Vector3(0, 0, 0), WOOD.lightened(0.1))
	MeshKit.box(tilt, Vector3(0.42, 0.45, 4.2), Vector3(0, 0.05, 0.8), Color(0.5, 0.38, 0.25))
	# 弓臂（左右上扬）
	for side in [-1.0, 1.0]:
		var arm := MeshKit.cylinder(tilt, 0.12, 0.2, 2.6, 8, Vector3(side * 1.35, 0.35, 0.9), Color(0.55, 0.42, 0.28))
		arm.rotation_degrees = Vector3(0, 0, side * 38.0)
		for k in range(2):
			MeshKit.cylinder(tilt, 0.22, 0.22, 0.3, 10, Vector3(side * (1.0 + k * 0.55), 0.1, 0.9), Color(0.32, 0.28, 0.22))
			MeshKit.cylinder(tilt, 0.24, 0.24, 0.4, 8, Vector3(side * (1.0 + k * 0.55), 0.1, 0.55), metal)
	# 弦
	MeshKit.cylinder(tilt, 0.025, 0.025, 4.4, 4, Vector3(0, 0.55, 1.6), Color(0.85, 0.82, 0.72), )
	# 弩箭与箭槽
	MeshKit.box(tilt, Vector3(0.16, 0.12, 3.4), Vector3(0, 0.32, 1.6), Color(0.45, 0.33, 0.2))
	MeshKit.box(tilt, Vector3(0.1, 0.1, 0.5), Vector3(0, 0.32, 3.2), LIGHT_METAL)
	# 绞盘 + 摇柄
	MeshKit.cylinder(ballista, 0.28, 0.28, 1.9, 10, Vector3(0, 1.95, -1.6), WOOD.darkened(0.1))
	MeshKit.box(ballista, Vector3(0.06, 0.5, 0.06), Vector3(0.7, 2.15, -1.6), LIGHT_METAL)
	MeshKit.sphere(ballista, 0.12, Vector3(0.7, 2.45, -1.6), color)
	# 护盾/阵营色饰板
	MeshKit.box(ballista, Vector3(2.3, 0.7, 0.12), Vector3(0, 1.75, 1.85), color.darkened(0.1))
	MeshKit.box(ballista, Vector3(0.5, 0.5, 0.5), Vector3(-1.15, 1.35, 1.5), WOOD.lightened(0.05))
	# 轮挡/支腿
	for sx in [-1.1, 1.1]:
		MeshKit.box(ballista, Vector3(0.2, 0.9, 0.2), Vector3(sx, 1.05, -1.55), WOOD.darkened(0.2), Vector3(12, 0, 0))
	# 小旗
	MeshKit.cylinder(ballista, 0.04, 0.04, 2.0, 4, Vector3(1.35, 2.6, -1.3), LIGHT_METAL)
	MeshKit.box(ballista, Vector3(0.7, 0.42, 0.04), Vector3(1.7, 3.35, -1.3), color)
	# Lv2：加固护甲、金色饰环、双绞盘（视觉升级，不新增设备）
	if level >= 2:
		MeshKit.box(ballista, Vector3(2.9, 0.25, 0.2), Vector3(0, 1.1, 1.95), color.lightened(0.25))
		MeshKit.box(ballista, Vector3(0.2, 1.5, 0.2), Vector3(-2.0, 1.65, 0.2), color.lightened(0.15), Vector3(0, 0, -12))
		MeshKit.box(ballista, Vector3(0.2, 1.5, 0.2), Vector3(2.0, 1.65, 0.2), color.lightened(0.15), Vector3(0, 0, 12))
		for side in [-1.0, 1.0]:
			MeshKit.cylinder(ballista, 0.32, 0.32, 0.16, 10, Vector3(side * 1.55, 0.95, 0), Color(0.92, 0.74, 0.28))
		MeshKit.box(ballista, Vector3(3.2, 0.2, 0.3), Vector3(0, 1.65, -0.9), Color(0.92, 0.74, 0.28))
	MeshKit.label3d(ballista, "弩炮 Lv.%d" % level, Vector3(0, 4.6, 0), color, 48)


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
	var color: Color = island.owner_state.color if island.owner_state else Color.WHITE
	var metal := Color(0.44, 0.47, 0.5)
	MeshKit.cylinder(parent, 4.2, 4.6, 0.5, 12, Vector3.ZERO, CONCRETE)
	# 主厂房
	MeshKit.box(parent, Vector3(5.6, 2.4, 4.2), Vector3(0, 1.45, 0), Color(0.48, 0.44, 0.4))
	MeshKit.box(parent, Vector3(6.0, 0.3, 4.6), Vector3(0, 2.75, 0), color.darkened(0.15))
	# 窗户 / 发光窗带
	for sx in [-1.8, 0.0, 1.8]:
		MeshKit.box(parent, Vector3(1.1, 0.55, 0.08), Vector3(sx, 1.55, 2.12), Color(0.55, 0.9, 1.0))
	# 烟囱（等级越高越多）
	var chimneys := 1 + mini(level - 1, 2)
	for i in range(chimneys):
		var cx: float = -1.6 + float(i) * 1.6
		MeshKit.cylinder(parent, 0.42, 0.5, 3.4 + level * 0.5, 8, Vector3(cx, 3.4, -1.1), Color(0.36, 0.35, 0.34))
		MeshKit.cylinder(parent, 0.52, 0.52, 0.18, 8, Vector3(cx, 5.1 + level * 0.25, -1.1), Color(0.25, 0.24, 0.23))
		MeshKit.sphere(parent, 0.22, Vector3(cx, 5.3 + level * 0.25, -1.1), Color(1.0, 0.55, 0.25)).material_override = MeshKit.emissive(Color(1.0, 0.55, 0.25), 1.8)
	# 涡轮/发电机（等级越高越多）
	for i in range(level + 1):
		var tx: float = -2.0 + float(i) * 2.0
		MeshKit.cylinder(parent, 0.7, 0.7, 0.9, 10, Vector3(tx, 1.0, 2.3), metal)
		MeshKit.cylinder(parent, 0.35, 0.35, 1.1, 8, Vector3(tx, 1.0, 2.3), color.lightened(0.2))
	# 电线杆 + 输电线
	MeshKit.cylinder(parent, 0.09, 0.12, 3.0, 6, Vector3(-3.5, 1.5, 2.5), LIGHT_METAL)
	MeshKit.box(parent, Vector3(1.6, 0.08, 0.08), Vector3(-3.5, 2.9, 2.5), LIGHT_METAL)
	MeshKit.box(parent, Vector3(1.4, 0.06, 0.06), Vector3(-2.8, 2.5, 2.5), Color(0.18, 0.2, 0.22))
	# 等级指示灯
	for i in range(level):
		MeshKit.sphere(parent, 0.16, Vector3(2.4, 3.0 + i * 0.3, 2.0), color).material_override = MeshKit.emissive(color, 1.7)
	MeshKit.label3d(parent, "发电厂 Lv.%d" % level, Vector3(0, 6.2 + level * 0.25, 0), color, 48)


# ---------------------------------------------------------------- 细节点缀工具

static func _glow_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshKit.box(parent, size, pos, color, rot)
	mi.material_override = MeshKit.emissive(color, 1.6)
	return mi


static func _glow_sphere(parent: Node3D, radius_value: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshKit.sphere(parent, radius_value, pos, color)
	mi.material_override = MeshKit.emissive(color, 1.8)
	return mi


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
