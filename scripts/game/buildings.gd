class_name Buildings
extends RefCounted
## 岛屿建筑：基地、林场、矿场、研究所、无人机生产线发射塔、苍穹防卫塔、弩炮。
## 所有建筑构建完成后统一写入本岛渲染层（Visibility 单一所有者规则）。

static func add_base(island: Island, state: PlayerState) -> Node3D:
	var base := Node3D.new()
	base.name = "Base"
	MeshKit.cylinder(base, 5.2, 5.6, 1.0, 12, Vector3(0, 0.5, 0), Color(0.56, 0.55, 0.52))
	MeshKit.box(base, Vector3(6.0, 4.0, 6.0), Vector3(0, 3.0, 0), Color(0.635294, 0.560784, 0.470588))
	MeshKit.cylinder(base, 0.0, 4.6, 2.6, 4, Vector3(0, 6.3, 0), state.color)
	MeshKit.cylinder(base, 0.08, 0.08, 5.2, 6, Vector3(3.4, 7.0, 3.4), Color(0.85, 0.85, 0.85))
	MeshKit.box(base, Vector3(2.0, 1.1, 0.1), Vector3(4.4, 9.2, 3.4), state.color)
	MeshKit.label3d(base, "基地", Vector3(0, 10.0, 0), state.color, 64)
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
	MeshKit.label3d(camp, "林场", Vector3(0, 5.2, 0), Color(0.55, 0.9, 0.55), 64)
	island.add_child(camp)
	Visibility.apply_layers(camp, island.layer_mask)
	return camp


static func add_mine_camp(island: Island, pos: Vector3) -> Node3D:
	var camp := Node3D.new()
	camp.name = "MineCamp"
	camp.position = pos
	var wood := Color(0.396078, 0.294118, 0.196078)
	MeshKit.box(camp, Vector3(4.4, 0.4, 3.6), Vector3(0, 0.2, 0), Color(0.35, 0.33, 0.3))
	MeshKit.box(camp, Vector3(0.4, 3.4, 0.4), Vector3(-2.0, 1.7, 1.5), wood)
	MeshKit.box(camp, Vector3(0.4, 3.4, 0.4), Vector3(2.0, 1.7, 1.5), wood)
	MeshKit.box(camp, Vector3(4.6, 0.4, 0.4), Vector3(0, 3.5, 1.5), wood)
	MeshKit.box(camp, Vector3(3.2, 0.4, 3.2), Vector3(0, 0.45, -0.4), Color(0.24, 0.24, 0.26))
	for i in range(4):
		var p := Vector3(-1.2 + i * 0.75, 0.75 + (i % 2) * 0.35, -0.4 + (i % 2) * 0.6)
		MeshKit.box(camp, Vector3(0.55, 0.55, 0.55), p, Color(0.45, 0.47, 0.5), Vector3(0, i * 22.0, 12))
	MeshKit.label3d(camp, "矿场", Vector3(0, 5.0, 0), Color(1.0, 0.78, 0.4), 64)
	island.add_child(camp)
	Visibility.apply_layers(camp, island.layer_mask)
	return camp


static func add_research_lab(island: Island, state: PlayerState) -> Node3D:
	var lab := Node3D.new()
	lab.name = "ResearchLab"
	lab.position = GameConst.LAB_OFFSET
	MeshKit.cylinder(lab, 3.4, 3.8, 0.6, 10, Vector3(0, 0.3, 0), Color(0.5, 0.52, 0.55))
	MeshKit.box(lab, Vector3(5.0, 2.8, 4.6), Vector3(0, 2.0, 0), Color(0.82, 0.86, 0.9))
	var dome := MeshKit.sphere(lab, 2.6, Vector3(0, 3.4, 0), Color(0.55, 0.8, 0.95))
	dome.scale = Vector3(1.0, 0.55, 1.0)
	MeshKit.cylinder(lab, 0.06, 0.06, 3.2, 6, Vector3(1.6, 4.9, 0), Color(0.8, 0.8, 0.85))
	MeshKit.sphere(lab, 0.35, Vector3(1.6, 6.6, 0), Color(0.4, 0.9, 1.0))
	MeshKit.box(lab, Vector3(1.4, 0.9, 0.4), Vector3(0, 1.6, 2.35), state.color)
	MeshKit.label3d(lab, "研究所", Vector3(0, 7.6, 0), Color(0.55, 0.85, 1.0), 64)
	island.add_child(lab)
	Visibility.apply_layers(lab, island.layer_mask)
	state.lab_node = lab
	island.lab_node = lab
	return lab


static func add_drone_pad(island: Island, state: PlayerState) -> Node3D:
	var pad := Node3D.new()
	pad.name = "DronePad"
	pad.position = GameConst.PAD_OFFSET
	MeshKit.cylinder(pad, 4.2, 4.6, 0.5, 12, Vector3(0, 0.25, 0), Color(0.32, 0.34, 0.38))
	MeshKit.cylinder(pad, 3.6, 3.6, 0.12, 14, Vector3(0, 0.55, 0), state.color.darkened(0.25))
	MeshKit.cylinder(pad, 0.5, 0.7, 4.2, 8, Vector3(3.4, 2.1, -3.0), Color(0.5, 0.54, 0.6))
	MeshKit.box(pad, Vector3(2.4, 1.6, 2.0), Vector3(3.4, 5.0, -3.0), Color(0.55, 0.6, 0.68))
	MeshKit.box(pad, Vector3(1.8, 0.2, 0.9), Vector3(3.4, 5.9, -3.0), state.color)
	MeshKit.label3d(pad, "无人机生产线", Vector3(0, 5.4, 0), state.color, 56)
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
	MeshKit.label3d(tower, "苍穹", Vector3(0, 7.4, 0), Color(1.0, 0.55, 0.45), 56)
	island.add_child(tower)
	Visibility.apply_layers(tower, island.layer_mask)
	state.sky_guard_node = tower
	island.sky_guard_node = tower
	return tower


static func add_ballista(island: Island, level: int) -> Node3D:
	var positions: Array = GameConst.BALLISTA_OFFSETS
	var pos: Vector3 = positions[clampi(level - 1, 0, positions.size() - 1)]
	var tower := Node3D.new()
	tower.name = "Ballista_%d" % level
	tower.position = pos
	var color: Color = island.owner_state.color if island.owner_state else Color.WHITE
	MeshKit.cylinder(tower, 2.6, 3.2, 1.2, 8, Vector3(0, 0.6, 0), Color(0.42, 0.36, 0.3))
	MeshKit.box(tower, Vector3(1.0, 2.4, 1.0), Vector3(0, 2.4, 0), Color(0.5, 0.4, 0.28))
	MeshKit.cylinder(tower, 0.18, 0.22, 3.6, 6, Vector3(0, 4.2, 0), color)
	MeshKit.box(tower, Vector3(3.4, 0.32, 0.32), Vector3(0, 5.2, 0), Color(0.35, 0.28, 0.2))
	MeshKit.box(tower, Vector3(1.2, 0.9, 0.4), Vector3(0, 5.9, 0), color)
	island.add_child(tower)
	Visibility.apply_layers(tower, island.layer_mask)
	return tower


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
