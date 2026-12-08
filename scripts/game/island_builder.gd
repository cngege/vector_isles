class_name IslandBuilder
extends RefCounted
## 随机岛屿生成器：低多边形地形 + 建筑 + 资源节点。
## 岛屿本身按需求在对局开始时随机生成；天空盒/海面等固定元素放在编辑器场景中。

static func build(index: int, center: Vector3, radius: float, rng: RandomNumberGenerator, state: PlayerState, layer_mask: int) -> Island:
	var island := Island.new()
	island.name = "Island_%d" % index
	island.index = index
	island.radius = radius
	island.layer_mask = layer_mask
	island.owner_state = state
	island.position = center

	_add_terrain(island, radius, rng)
	_add_rock_base(island, radius)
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

	Visibility.apply_layers(island, layer_mask)
	# 导航网格（环形，中间基地挖空），供 NPC 寻路
	Buildings.add_navigation(island)
	# 地形使用顶点色 + 双面，不受统一材质影响
	var terrain := island.get_node_or_null("Terrain")
	if terrain:
		(terrain as MeshInstance3D).layers = layer_mask

	return island


# ---------------------------------------------------------------- 地形

static func _add_terrain(island: Island, radius: float, rng: RandomNumberGenerator) -> void:
	var rings := 7
	var segs := 48
	var seed_a: float = rng.randf_range(0.0, 10.0)
	var seed_b: float = rng.randf_range(0.0, 10.0)
	var grass := Color(0.223529, 0.462745, 0.254902)
	var sand := Color(0.780392, 0.72549, 0.529412)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var ring_pts: Array = []
	var ring_cols: Array = []
	for r in range(1, rings + 1):
		var t: float = float(r) / float(rings)
		var row_pts: Array = []
		var row_cols: Array = []
		for s in range(segs):
			var ang: float = TAU * float(s) / float(segs)
			var wobble: float = 1.0 + 0.075 * sin(ang * 3.0 + seed_a) + 0.045 * sin(ang * 7.0 + seed_b)
			var rad: float = radius * t * wobble
			var height: float = 0.55 * sin(t * PI) * (0.65 + 0.35 * sin(ang * 2.0 + seed_a))
			row_pts.append(Vector3(cos(ang) * rad, height, sin(ang) * rad))
			var mix_k: float = clampf((0.9 - t) / 0.18, 0.0, 1.0)
			row_cols.append(sand.lerp(grass, mix_k))
		ring_pts.append(row_pts)
		ring_cols.append(row_cols)

	for s in range(segs):
		var s2: int = (s + 1) % segs
		_tri(st, Vector3.ZERO, grass, ring_pts[0][s], ring_cols[0][s], ring_pts[0][s2], ring_cols[0][s2])
	for r in range(rings - 1):
		for s in range(segs):
			var s2: int = (s + 1) % segs
			_tri(st, ring_pts[r][s], ring_cols[r][s], ring_pts[r + 1][s2], ring_cols[r + 1][s2], ring_pts[r][s2], ring_cols[r][s2])
			_tri(st, ring_pts[r][s], ring_cols[r][s], ring_pts[r + 1][s], ring_cols[r + 1][s], ring_pts[r + 1][s2], ring_cols[r + 1][s2])

	var terrain := MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.95
	terrain.material_override = mat
	island.add_child(terrain)


static func _tri(st: SurfaceTool, a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_normal(Vector3.UP)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_normal(Vector3.UP)
	st.set_color(cc)
	st.add_vertex(c)


static func _add_rock_base(island: Island, radius: float) -> void:
	var rock := MeshInstance3D.new()
	rock.name = "RockBase"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.98
	cyl.bottom_radius = radius * 0.5
	cyl.height = 14.0
	cyl.radial_segments = 32
	rock.mesh = cyl
	rock.material_override = MeshKit.material(Color(0.145098, 0.176471, 0.211765), 0.0, 0.95)
	rock.position = Vector3(0.0, -7.0, 0.0)
	island.add_child(rock)


# ---------------------------------------------------------------- 资源节点

static func _add_tree(island: Island, local: Vector3, rng: RandomNumberGenerator) -> ResourceNode:
	var node := ResourceNode.new()
	node.setup(GameConst.RES_WOOD, GameConst.TREE_AMOUNT, false, true)
	node.island = island
	node.position = local
	var visual := Node3D.new()
	visual.name = "Visual"
	node.add_child(visual)
	MeshKit.cylinder(visual, 0.16, 0.26, 2.0, 6, Vector3(0, 1.0, 0), Color(0.352941, 0.247059, 0.156863))
	var leaf_base := Color(0.145098, 0.431373, 0.203922)
	for k in range(3):
		var rad: float = 1.55 - k * 0.35
		MeshKit.cylinder(visual, 0.0, rad, 1.7, 7, Vector3(0, 2.35 + k * 0.95, 0), leaf_base.lightened(k * 0.06))
	var s: float = rng.randf_range(0.85, 1.3)
	visual.scale = Vector3(s, s, s)
	visual.rotation.y = rng.randf_range(0.0, TAU)
	node.visual_root = visual
	Visibility.apply_layers(node, island.layer_mask)
	island.add_child(node)
	return node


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
	var best := _clamp_to_island(forest_pos + Vector3(4.5, 0.0, 2.5), radius * 0.82, 10.0)
	var best_clearance := -INF
	for attempt in range(24):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(1.5, 8.5)
		var local := _clamp_to_island(forest_pos + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist), radius * 0.82, 10.0)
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
